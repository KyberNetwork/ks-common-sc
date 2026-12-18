// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSStateManager} from 'src/KSStateManager.sol';
import {IKSStateManager} from 'src/interfaces/IKSStateManager.sol';
import {IManagementBase} from 'src/interfaces/IManagementBase.sol';
import {KSState} from 'src/libraries/KSState.sol';
import {KSStateRoles} from 'src/libraries/KSStateRoles.sol';

/// @dev A contract that keeps its operators in {KSStateManager}, managed by the admin of its type
contract RolesMock {
  using KSStateRoles for IKSStateManager;

  bytes32 constant OPERATOR_ROLE = keccak256('ks.mock.OPERATOR_ROLE');

  IKSStateManager immutable STORE;
  bytes32 immutable CONTRACT_TYPE;

  uint256 public actions;

  modifier onlyAdmin() {
    STORE.checkAdmin(CONTRACT_TYPE, msg.sender);
    _;
  }

  modifier onlyStateRole(bytes32 role) {
    STORE.checkRole(CONTRACT_TYPE, role, msg.sender);
    _;
  }

  constructor(IKSStateManager store, bytes32 contractType) {
    STORE = store;
    CONTRACT_TYPE = contractType;
  }

  function setAdmin(address account) external onlyAdmin {
    STORE.setAdmin(CONTRACT_TYPE, account);
  }

  function admin() external view returns (address) {
    return STORE.getAdmin(CONTRACT_TYPE);
  }

  function grantOperator(address account) external onlyAdmin {
    STORE.grantRole(CONTRACT_TYPE, OPERATOR_ROLE, account);
  }

  function revokeOperator(address account) external onlyAdmin {
    STORE.revokeRole(CONTRACT_TYPE, OPERATOR_ROLE, account);
  }

  function grantOperators(address[] calldata accounts) external onlyAdmin {
    STORE.grantRoles(CONTRACT_TYPE, OPERATOR_ROLE, accounts);
  }

  function revokeOperators(address[] calldata accounts) external onlyAdmin {
    STORE.revokeRoles(CONTRACT_TYPE, OPERATOR_ROLE, accounts);
  }

  function isOperator(address account) external view returns (bool) {
    return STORE.hasRole(CONTRACT_TYPE, OPERATOR_ROLE, account);
  }

  function operatorAction() external onlyStateRole(OPERATOR_ROLE) {
    ++actions;
  }
}

contract KSStateRolesTest is Test {
  KSStateManager manager;
  RolesMock v1;
  RolesMock v2;

  address admin = makeAddr('admin');
  address typeAdmin = makeAddr('typeAdmin');
  address newAdmin = makeAddr('newAdmin');

  bytes32 constant CONTRACT_TYPE = keccak256('ks.mock');
  bytes32 constant OTHER_TYPE = keccak256('ks.other');
  bytes32 constant OPERATOR_ROLE = keccak256('ks.mock.OPERATOR_ROLE');

  function setUp() public {
    manager = new KSStateManager(admin);
    v1 = new RolesMock(manager, CONTRACT_TYPE);
    v2 = new RolesMock(manager, CONTRACT_TYPE);

    vm.startPrank(admin);
    manager.grantRole(CONTRACT_TYPE, address(v1));
    manager.setState(CONTRACT_TYPE, KSStateRoles.ADMIN_KEY, bytes32(uint256(uint160(typeAdmin))));
    vm.stopPrank();
  }

  // ==================== grant / revoke ====================

  function test_grantRole(address account) public {
    bytes32 key = KSStateRoles.roleKey(OPERATOR_ROLE, account);

    vm.expectEmit(address(manager));
    emit IKSStateManager.StateUpdated(CONTRACT_TYPE, key, bytes32(uint256(1)));
    vm.expectEmit(address(v1));
    emit KSStateRoles.StateRoleUpdated(CONTRACT_TYPE, OPERATOR_ROLE, account, true);
    vm.prank(typeAdmin);
    v1.grantOperator(account);

    assertTrue(v1.isOperator(account));
    assertEq(manager.getState(CONTRACT_TYPE, key), bytes32(uint256(1)));
    // a role kept as state is not a role of the store
    assertFalse(manager.hasRole(OPERATOR_ROLE, account));
  }

  function test_revokeRole(address account) public {
    vm.startPrank(typeAdmin);
    v1.grantOperator(account);

    vm.expectEmit(address(v1));
    emit KSStateRoles.StateRoleUpdated(CONTRACT_TYPE, OPERATOR_ROLE, account, false);
    v1.revokeOperator(account);
    vm.stopPrank();

    assertFalse(v1.isOperator(account));
    assertEq(manager.getState(CONTRACT_TYPE, KSStateRoles.roleKey(OPERATOR_ROLE, account)), 0);
  }

  function test_grantRoles_revokeRoles(address[] memory accounts) public {
    vm.assume(accounts.length > 0);

    for (uint256 i; i < accounts.length; ++i) {
      vm.expectEmit(address(v1));
      emit KSStateRoles.StateRoleUpdated(CONTRACT_TYPE, OPERATOR_ROLE, accounts[i], true);
    }
    vm.prank(typeAdmin);
    v1.grantOperators(accounts);
    for (uint256 i; i < accounts.length; ++i) {
      assertTrue(v1.isOperator(accounts[i]));
    }

    vm.prank(typeAdmin);
    v1.revokeOperators(accounts);
    for (uint256 i; i < accounts.length; ++i) {
      assertFalse(v1.isOperator(accounts[i]));
    }
  }

  function test_grantRole_revertsWithoutStoreAccess(address account) public {
    // v2 is of the same type but has not been granted it in the store: it can read, not write
    bytes32[] memory neededRoles = new bytes32[](2);
    neededRoles[0] = CONTRACT_TYPE;
    vm.expectRevert(
      abi.encodeWithSelector(IManagementBase.UnauthorizedAccount.selector, address(v2), neededRoles)
    );
    vm.prank(typeAdmin);
    v2.grantOperator(account);
  }

  function test_grantRole_revertsNotAdmin(address caller, address account) public {
    vm.assume(caller != typeAdmin);
    vm.expectRevert(
      abi.encodeWithSelector(KSStateRoles.StateAdminUnauthorizedAccount.selector, caller)
    );
    vm.prank(caller);
    v1.grantOperator(account);
  }

  function test_grantRole_revertsStoreAdmin(address account) public {
    // the store's admin is not the admin of the type: it can only reset it through the store
    vm.expectRevert(
      abi.encodeWithSelector(KSStateRoles.StateAdminUnauthorizedAccount.selector, admin)
    );
    vm.prank(admin);
    v1.grantOperator(account);
  }

  // ==================== admin ====================

  function test_admin() public view {
    assertEq(v1.admin(), typeAdmin);
    // the admin belongs to the type, not to the contract
    assertEq(v2.admin(), typeAdmin);
  }

  function test_setAdmin(address account) public {
    vm.assume(account != typeAdmin);

    vm.expectEmit(address(manager));
    emit IKSStateManager.StateUpdated(
      CONTRACT_TYPE, KSStateRoles.ADMIN_KEY, bytes32(uint256(uint160(newAdmin)))
    );
    vm.expectEmit(address(v1));
    emit KSStateRoles.StateAdminUpdated(CONTRACT_TYPE, newAdmin);
    vm.prank(typeAdmin);
    v1.setAdmin(newAdmin);
    assertEq(v1.admin(), newAdmin);

    vm.expectRevert(
      abi.encodeWithSelector(KSStateRoles.StateAdminUnauthorizedAccount.selector, typeAdmin)
    );
    vm.prank(typeAdmin);
    v1.grantOperator(account);

    vm.prank(newAdmin);
    v1.grantOperator(account);
    assertTrue(v1.isOperator(account));
  }

  function test_setAdmin_revertsNotAdmin(address caller) public {
    vm.assume(caller != typeAdmin);
    vm.expectRevert(
      abi.encodeWithSelector(KSStateRoles.StateAdminUnauthorizedAccount.selector, caller)
    );
    vm.prank(caller);
    v1.setAdmin(caller);
  }

  function test_storeAdminResetsAdmin() public {
    // recovery: the store's admin can always replace the admin of a type
    vm.prank(admin);
    manager.setState(CONTRACT_TYPE, KSStateRoles.ADMIN_KEY, bytes32(uint256(uint160(newAdmin))));
    assertEq(v1.admin(), newAdmin);
  }

  function test_adminIsolatedByType() public {
    RolesMock other = new RolesMock(manager, OTHER_TYPE);
    assertEq(other.admin(), address(0));
  }

  // ==================== checkRole ====================

  function test_checkRole(address operator) public {
    vm.prank(typeAdmin);
    v1.grantOperator(operator);

    vm.prank(operator);
    v1.operatorAction();
    assertEq(v1.actions(), 1);
  }

  function test_checkRole_revertsUnauthorized(address caller) public {
    vm.expectRevert(
      abi.encodeWithSelector(
        KSStateRoles.StateRoleUnauthorizedAccount.selector, caller, OPERATOR_ROLE
      )
    );
    vm.prank(caller);
    v1.operatorAction();
  }

  function test_checkRole_revertsAfterRevoke(address operator) public {
    vm.startPrank(typeAdmin);
    v1.grantOperator(operator);
    v1.revokeOperator(operator);
    vm.stopPrank();

    vm.expectRevert(
      abi.encodeWithSelector(
        KSStateRoles.StateRoleUnauthorizedAccount.selector, operator, OPERATOR_ROLE
      )
    );
    vm.prank(operator);
    v1.operatorAction();
  }

  // ==================== state semantics ====================

  function test_rolesOutliveContract(address operator) public {
    vm.prank(typeAdmin);
    v1.grantOperator(operator);

    // v2 replaces v1: the operators come with the contract type
    vm.startPrank(admin);
    manager.grantRole(CONTRACT_TYPE, address(v2));
    manager.revokeRole(CONTRACT_TYPE, address(v1));
    vm.stopPrank();

    assertTrue(v2.isOperator(operator));
    vm.prank(operator);
    v2.operatorAction();
    assertEq(v2.actions(), 1);
  }

  function test_rolesIsolatedByType(address operator) public {
    RolesMock other = new RolesMock(manager, OTHER_TYPE);
    vm.prank(typeAdmin);
    v1.grantOperator(operator);

    assertFalse(other.isOperator(operator));
  }

  function test_storeAdminSetsRoleDirectly(address operator) public {
    vm.prank(admin);
    manager.setState(
      CONTRACT_TYPE, KSStateRoles.roleKey(OPERATOR_ROLE, operator), bytes32(uint256(1))
    );

    assertTrue(v1.isOperator(operator));
  }

  function test_roleKey_differsFromDeriveKey(bytes32 role, address account) public pure {
    assertNotEq(KSStateRoles.roleKey(role, account), KSState.deriveKey(role, account));
  }
}
