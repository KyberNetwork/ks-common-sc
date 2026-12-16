// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSAccessRegistry} from 'src/KSAccessRegistry.sol';
import {IKSAccessRegistry} from 'src/interfaces/IKSAccessRegistry.sol';

import {AccessManaged} from 'openzeppelin-contracts/contracts/access/manager/AccessManaged.sol';
import {IAccessManaged} from 'openzeppelin-contracts/contracts/access/manager/IAccessManaged.sol';
import {IAccessManager} from 'openzeppelin-contracts/contracts/access/manager/IAccessManager.sol';

contract ManagedMock is AccessManaged {
  uint256 public value;

  constructor(address registry) AccessManaged(registry) {}

  function setValue(uint256 newValue) external restricted {
    value = newValue;
  }
}

contract KSAccessRegistryTest is Test {
  KSAccessRegistry registry;
  ManagedMock target;

  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');
  address operator = makeAddr('operator');
  address alice = makeAddr('alice');

  uint32 constant EXPIRATION = 3 days;
  uint32 constant MIN_SETBACK = 1 days;

  /// @dev Example of a role configured by the admin after deployment
  uint64 constant OPERATOR_ROLE = 100;

  uint64 ADMIN_ROLE;
  uint64 GUARDIAN_ROLE;

  function setUp() public {
    registry = new KSAccessRegistry(admin, EXPIRATION, MIN_SETBACK, _list(guardian));
    target = new ManagedMock(address(registry));

    ADMIN_ROLE = registry.ADMIN_ROLE();
    GUARDIAN_ROLE = registry.GUARDIAN_ROLE();

    bytes4[] memory selectors = new bytes4[](1);
    selectors[0] = ManagedMock.setValue.selector;

    vm.startPrank(admin);
    registry.setTargetFunctionRole(address(target), selectors, OPERATOR_ROLE);
    registry.setRoleGuardian(OPERATOR_ROLE, GUARDIAN_ROLE);
    registry.grantRole(OPERATOR_ROLE, operator, 0);
    vm.stopPrank();
  }

  function test_constructor() public view {
    (bool isAdmin, uint32 delay) = registry.hasRole(ADMIN_ROLE, admin);
    assertTrue(isAdmin);
    assertEq(delay, 0);

    assertEq(registry.expiration(), EXPIRATION);
    assertEq(registry.minSetback(), MIN_SETBACK);

    _assertMembers(registry, GUARDIAN_ROLE, _list(guardian));
  }

  function test_constructor_emitsLabel() public {
    vm.expectEmit();
    emit IAccessManager.RoleLabel(1, 'GUARDIAN_ROLE');
    _deploy(admin, EXPIRATION, MIN_SETBACK);
  }

  function test_constructor_revertsZeroAdmin() public {
    vm.expectRevert(
      abi.encodeWithSelector(IAccessManager.AccessManagerInvalidInitialAdmin.selector, address(0))
    );
    _deploy(address(0), EXPIRATION, MIN_SETBACK);
  }

  /// forge-config: default.fuzz.runs = 20
  function test_constructor_customValues(uint32 expiration, uint32 minSetback) public {
    KSAccessRegistry m = _deploy(admin, expiration, minSetback);
    assertEq(m.expiration(), expiration);
    assertEq(m.minSetback(), minSetback);
  }

  function test_constructor_initialGuardians(address[] memory guardians) public {
    KSAccessRegistry m = new KSAccessRegistry(admin, EXPIRATION, MIN_SETBACK, guardians);
    _assertMembers(m, GUARDIAN_ROLE, guardians);
  }

  // ==================== setTargetClosed ====================

  function test_setTargetClosed_byGuardian() public {
    vm.prank(operator);
    target.setValue(1);

    vm.expectEmit(address(registry));
    emit IAccessManager.TargetClosed(address(target), true);
    vm.prank(guardian);
    registry.setTargetClosed(address(target), true);
    assertTrue(registry.isTargetClosed(address(target)));

    vm.prank(operator);
    vm.expectRevert(
      abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, operator)
    );
    target.setValue(2);

    // Only admins can re-open
    _expectNotAdmin(guardian);
    vm.prank(guardian);
    registry.setTargetClosed(address(target), false);

    vm.prank(admin);
    registry.setTargetClosed(address(target), false);

    vm.prank(operator);
    target.setValue(2);
    assertEq(target.value(), 2);
  }

  function test_setTargetClosed_byAdmin() public {
    vm.prank(admin);
    registry.setTargetClosed(address(target), true);
    assertTrue(registry.isTargetClosed(address(target)));
  }

  function test_setTargetClosed_onlyGuardianIgnoresTargetAdminDelay() public {
    vm.prank(admin);
    registry.setTargetAdminDelay(address(target), 3 days);
    skip(registry.minSetback());

    // Admin has to schedule and wait for the target admin delay
    bytes memory data = abi.encodeCall(IAccessManager.setTargetClosed, (address(target), true));
    bytes32 id = registry.hashOperation(admin, address(registry), data);
    vm.prank(admin);
    vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerNotScheduled.selector, id));
    registry.setTargetClosed(address(target), true);

    // Guardian closes immediately
    vm.prank(guardian);
    registry.setTargetClosed(address(target), true);
    assertTrue(registry.isTargetClosed(address(target)));

    // Scheduling still works for admins, both directly and through {execute}
    data = abi.encodeCall(IAccessManager.setTargetClosed, (address(target), false));
    vm.prank(admin);
    registry.schedule(address(registry), data, 0);
    skip(3 days);
    vm.prank(admin);
    registry.setTargetClosed(address(target), false);
    assertFalse(registry.isTargetClosed(address(target)));

    data = abi.encodeCall(IAccessManager.setTargetClosed, (address(target), true));
    vm.prank(admin);
    registry.schedule(address(registry), data, 0);
    skip(3 days);
    vm.prank(admin);
    registry.execute(address(registry), data);
    assertTrue(registry.isTargetClosed(address(target)));
  }

  function test_setTargetClosed_revertsUnauthorized(address caller, bool closed) public {
    vm.assume(caller != guardian && caller != admin && caller != address(registry));

    _expectNotAdmin(caller);
    vm.prank(caller);
    registry.setTargetClosed(address(target), closed);
  }

  function test_setTargetClosed_revertsGuardianWithExecutionDelay() public {
    address slowGuardian = makeAddr('slowGuardian');
    vm.prank(admin);
    registry.grantRole(GUARDIAN_ROLE, slowGuardian, 1 days);

    _expectNotAdmin(slowGuardian);
    vm.prank(slowGuardian);
    registry.setTargetClosed(address(target), true);
  }

  function test_setTargetClosed_byGuardianViaMulticall() public {
    address other = makeAddr('other');
    bytes[] memory calls = new bytes[](2);
    calls[0] = abi.encodeCall(IAccessManager.setTargetClosed, (address(target), true));
    calls[1] = abi.encodeCall(IAccessManager.setTargetClosed, (other, true));

    vm.prank(guardian);
    registry.multicall(calls);
    assertTrue(registry.isTargetClosed(address(target)));
    assertTrue(registry.isTargetClosed(other));
  }

  /// @dev Closing the registry itself must not lock the admins out
  function test_setTargetClosed_selfDoesNotLockAdmin() public {
    vm.prank(guardian);
    registry.setTargetClosed(address(registry), true);

    vm.startPrank(admin);
    registry.grantRole(OPERATOR_ROLE, makeAddr('newOperator'), 0);
    registry.setTargetClosed(address(registry), false);
    vm.stopPrank();
    assertFalse(registry.isTargetClosed(address(registry)));
  }

  // ==================== admin ====================

  function test_transferAdmin_viaMulticall() public {
    address newAdmin = makeAddr('newAdmin');

    bytes[] memory calls = new bytes[](2);
    calls[0] = abi.encodeCall(IAccessManager.grantRole, (ADMIN_ROLE, newAdmin, 0));
    calls[1] = abi.encodeCall(IAccessManager.revokeRole, (ADMIN_ROLE, admin));

    vm.prank(admin);
    registry.multicall(calls);

    (bool oldIsAdmin,) = registry.hasRole(ADMIN_ROLE, admin);
    (bool newIsAdmin,) = registry.hasRole(ADMIN_ROLE, newAdmin);
    assertFalse(oldIsAdmin);
    assertTrue(newIsAdmin);
  }

  // ==================== default values ====================

  function test_expiration() public {
    address slowOperator = makeAddr('slowOperator');
    vm.prank(admin);
    registry.grantRole(OPERATOR_ROLE, slowOperator, 1 days);

    bytes memory data = abi.encodeCall(ManagedMock.setValue, (42));

    // Executable until the end of the expiration window
    vm.prank(slowOperator);
    registry.schedule(address(target), data, 0);
    skip(1 days + EXPIRATION - 1);
    vm.prank(slowOperator);
    registry.execute(address(target), data);
    assertEq(target.value(), 42);

    // Expired once the window has passed
    vm.prank(slowOperator);
    (bytes32 id,) = registry.schedule(address(target), data, 0);
    skip(1 days + EXPIRATION);
    assertEq(registry.getSchedule(id), 0);
    vm.prank(slowOperator);
    vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerExpired.selector, id));
    registry.execute(address(target), data);
  }

  function test_minSetback() public {
    vm.prank(admin);
    registry.setGrantDelay(OPERATOR_ROLE, 2 hours);

    skip(MIN_SETBACK - 1);
    assertEq(registry.getRoleGrantDelay(OPERATOR_ROLE), 0);

    skip(1);
    assertEq(registry.getRoleGrantDelay(OPERATOR_ROLE), 2 hours);

    vm.prank(admin);
    registry.setTargetAdminDelay(address(target), 2 hours);

    skip(MIN_SETBACK - 1);
    assertEq(registry.getTargetAdminDelay(address(target)), 0);

    skip(1);
    assertEq(registry.getTargetAdminDelay(address(target)), 2 hours);
  }

  // ==================== guardian cancel ====================

  function test_guardianCancelsOperatorOperation() public {
    address slowOperator = makeAddr('slowOperator');
    vm.prank(admin);
    registry.grantRole(OPERATOR_ROLE, slowOperator, 1 days);

    bytes memory data = abi.encodeCall(ManagedMock.setValue, (42));

    vm.prank(slowOperator);
    (bytes32 id,) = registry.schedule(address(target), data, 0);

    vm.prank(guardian);
    registry.cancel(slowOperator, address(target), data);
    assertEq(registry.getSchedule(id), 0);

    skip(1 days);
    vm.prank(slowOperator);
    vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerNotScheduled.selector, id));
    registry.execute(address(target), data);
  }

  // ==================== helpers ====================

  function _deploy(address initialAdmin, uint32 initialExpiration, uint32 initialMinSetback)
    internal
    returns (KSAccessRegistry)
  {
    return
      new KSAccessRegistry(initialAdmin, initialExpiration, initialMinSetback, new address[](0));
  }

  function _expectNotAdmin(address account) internal {
    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessManager.AccessManagerUnauthorizedAccount.selector, account, ADMIN_ROLE
      )
    );
  }

  function _list(address account) internal pure returns (address[] memory accounts) {
    accounts = new address[](1);
    accounts[0] = account;
  }

  function _assertMembers(KSAccessRegistry m, uint64 roleId, address[] memory accounts)
    internal
    view
  {
    for (uint256 i = 0; i < accounts.length; i++) {
      (bool isMember, uint32 delay) = m.hasRole(roleId, accounts[i]);
      assertTrue(isMember);
      assertEq(delay, 0);
    }
  }
}
