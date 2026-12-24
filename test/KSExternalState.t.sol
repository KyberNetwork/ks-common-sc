// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSExternalState} from 'src/KSExternalState.sol';
import {IKSExternalState} from 'src/interfaces/IKSExternalState.sol';
import {IManagementBase} from 'src/interfaces/IManagementBase.sol';
import {KSRoles} from 'src/libraries/KSRoles.sol';

import {IAccessControl} from 'openzeppelin-contracts/contracts/access/IAccessControl.sol';
import {
  IAccessControlDefaultAdminRules
} from 'openzeppelin-contracts/contracts/access/extensions/IAccessControlDefaultAdminRules.sol';

/// @dev Role management itself is covered by the tests of {ManagementBase}
contract KSExternalStateTest is Test {
  KSExternalState store;

  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');
  address alice = makeAddr('alice');

  bytes32 constant ADMIN_ROLE = 0x00;
  bytes32 constant CONTRACT_TYPE = keccak256('ks.mock');
  bytes32 constant OTHER_TYPE = keccak256('ks.other');
  bytes32 constant WRITER_ROLE = keccak256('ks.mock.WRITER_ROLE');
  bytes32 constant SIGNER_ROLE = keccak256('ks.mock.SIGNER_ROLE');
  bytes32 constant KEY = keccak256('key');
  bytes32 constant OTHER_KEY = keccak256('otherKey');

  function setUp() public {
    store = new KSExternalState(admin);
  }

  function test_constructor() public view {
    assertEq(store.defaultAdmin(), admin);
    assertEq(store.defaultAdminDelay(), 0);
  }

  function test_constructor_revertsZeroAdmin() public {
    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessControlDefaultAdminRules.AccessControlInvalidDefaultAdmin.selector, address(0)
      )
    );
    new KSExternalState(address(0));
  }

  function test_transferOwnership_movesStateAccess() public {
    vm.prank(admin);
    store.transferOwnership(alice);
    assertEq(store.defaultAdmin(), alice);

    vm.prank(admin);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));

    vm.prank(alice);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    assertEq(uint256(store.getState(CONTRACT_TYPE, KEY)), 1);
  }

  /// @dev Guardians set as revoker can cut a contract off from the state, but not write to it
  function test_guardianAsRevoker() public {
    vm.startPrank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, WRITER_ROLE);
    store.grantRole(WRITER_ROLE, alice);
    store.grantRole(KSRoles.GUARDIAN_ROLE, guardian);
    store.setRoleRevoker(WRITER_ROLE, KSRoles.GUARDIAN_ROLE);
    vm.stopPrank();

    vm.startPrank(guardian);
    store.revokeRole(WRITER_ROLE, alice);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    vm.stopPrank();

    vm.prank(alice);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
  }

  // ==================== state writers ====================

  function test_setStateWriter() public {
    vm.expectEmit(address(store));
    emit IKSExternalState.StateWriterChanged(CONTRACT_TYPE, KEY, 0, WRITER_ROLE);
    vm.startPrank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, WRITER_ROLE);
    store.grantRole(WRITER_ROLE, alice);
    vm.stopPrank();
    assertEq(store.stateWriters(CONTRACT_TYPE, KEY), WRITER_ROLE);

    vm.prank(alice);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    assertEq(store.getState(CONTRACT_TYPE, KEY), bytes32(uint256(1)));

    // neither the other keys of the contract type nor the same key of another one
    _expectCannotWrite(alice, CONTRACT_TYPE, OTHER_KEY, 0);
    _expectCannotWrite(alice, OTHER_TYPE, KEY, 0);

    // unset: the holders keep the role, but only the default admin can write
    vm.prank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, 0);
    assertTrue(store.hasRole(WRITER_ROLE, alice));
    _expectCannotWrite(alice, CONTRACT_TYPE, KEY, 0);
    vm.prank(admin);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(2)));
  }

  /// @dev Two keys of a contract, each written by its own role
  function test_setStateWriter_perKey() public {
    vm.startPrank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, KSRoles.GUARDIAN_ROLE);
    store.setStateWriter(CONTRACT_TYPE, OTHER_KEY, WRITER_ROLE);
    store.grantRole(KSRoles.GUARDIAN_ROLE, guardian);
    store.grantRole(WRITER_ROLE, alice);
    vm.stopPrank();

    vm.prank(guardian);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    vm.prank(alice);
    store.setState(CONTRACT_TYPE, OTHER_KEY, bytes32(uint256(2)));
    assertEq(store.getState(CONTRACT_TYPE, KEY), bytes32(uint256(1)));
    assertEq(store.getState(CONTRACT_TYPE, OTHER_KEY), bytes32(uint256(2)));

    _expectCannotWrite(guardian, CONTRACT_TYPE, OTHER_KEY, WRITER_ROLE);
    _expectCannotWrite(alice, CONTRACT_TYPE, KEY, KSRoles.GUARDIAN_ROLE);
  }

  /// @dev Neither a writer nor a guardian can change who writes
  function test_setStateWriter_revertsNotAdmin(address caller) public {
    vm.assume(caller != admin);
    vm.startPrank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, WRITER_ROLE);
    store.grantRole(WRITER_ROLE, caller);
    store.grantRole(KSRoles.GUARDIAN_ROLE, caller);
    vm.stopPrank();

    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessControl.AccessControlUnauthorizedAccount.selector, caller, ADMIN_ROLE
      )
    );
    vm.prank(caller);
    store.setStateWriter(CONTRACT_TYPE, KEY, KSRoles.GUARDIAN_ROLE);
  }

  /// @dev Even when a role and a contract type or a key have the same identifier
  function test_role_givesNoWriteAccessByItself(bytes32 id) public {
    vm.assume(id != ADMIN_ROLE);
    vm.prank(admin);
    store.grantRole(id, alice);
    _expectCannotWrite(alice, id, id, 0);
  }

  /// @dev A role that contracts read with `hasRole`: guardians can revoke it, but not grant it
  function test_guardianRevokesSigner() public {
    vm.startPrank(admin);
    store.grantRole(SIGNER_ROLE, alice);
    store.grantRole(KSRoles.GUARDIAN_ROLE, guardian);
    store.setRoleRevoker(SIGNER_ROLE, KSRoles.GUARDIAN_ROLE);
    vm.stopPrank();

    vm.prank(guardian);
    store.revokeRole(SIGNER_ROLE, alice);
    assertFalse(store.hasRole(SIGNER_ROLE, alice));

    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessControl.AccessControlUnauthorizedAccount.selector, guardian, ADMIN_ROLE
      )
    );
    vm.prank(guardian);
    store.grantRole(SIGNER_ROLE, guardian);
  }

  function _expectCannotWrite(
    address account,
    bytes32 contractType,
    bytes32 key,
    bytes32 writerRole
  ) internal {
    bytes32[] memory neededRoles = new bytes32[](2);
    neededRoles[0] = writerRole; // neededRoles[1] is the default admin role, i.e. zero
    vm.expectRevert(
      abi.encodeWithSelector(IManagementBase.UnauthorizedAccount.selector, account, neededRoles)
    );
    vm.prank(account);
    store.setState(contractType, key, bytes32(uint256(1)));
  }
}
