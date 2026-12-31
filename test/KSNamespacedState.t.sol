// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSNamespacedState} from 'src/KSNamespacedState.sol';
import {ICommon} from 'src/interfaces/ICommon.sol';
import {IKSNamespacedState} from 'src/interfaces/IKSNamespacedState.sol';
import {KSNamespacedStateLib} from 'src/libraries/KSNamespacedStateLib.sol';

import {Ownable} from 'openzeppelin-contracts/contracts/access/Ownable.sol';

contract KSNamespacedStateTest is Test {
  KSNamespacedState store;

  address owner = makeAddr('owner');
  address mike = makeAddr('mike'); // admin of SIGNER
  address cuong = makeAddr('cuong'); // clearer of SIGNER
  address alice = makeAddr('alice');

  bytes32 constant SIGNER = keccak256('Executor.signer');
  bytes32 constant CONFIG = keccak256('Executor.config');
  bytes32 constant KEY = keccak256('key');
  bytes32 constant ONE = bytes32(uint256(1));

  IKSNamespacedState.Permission constant NONE = IKSNamespacedState.Permission.NONE;
  IKSNamespacedState.Permission constant SET = IKSNamespacedState.Permission.SET;
  IKSNamespacedState.Permission constant CLEAR = IKSNamespacedState.Permission.CLEAR;
  IKSNamespacedState.Permission constant SET_AND_CLEAR =
  IKSNamespacedState.Permission.SET_AND_CLEAR;

  function setUp() public {
    store = new KSNamespacedState(owner);
    vm.prank(owner);
    store.setNamespaceAdmin(SIGNER, mike, true);
    vm.prank(mike);
    store.setPermission(SIGNER, cuong, CLEAR);
  }

  // ==================== access ====================

  function test_setNamespaceAdmin() public {
    vm.expectEmit(address(store));
    emit IKSNamespacedState.NamespaceAdminUpdated(SIGNER, alice, true);
    vm.prank(owner);
    store.setNamespaceAdmin(SIGNER, alice, true);
    assertTrue(store.isNamespaceAdmin(SIGNER, alice));
    assertFalse(store.isNamespaceAdmin(CONFIG, alice));

    vm.expectEmit(address(store));
    emit IKSNamespacedState.NamespaceAdminUpdated(SIGNER, alice, false);
    vm.prank(owner);
    store.setNamespaceAdmin(SIGNER, alice, false);
    assertFalse(store.isNamespaceAdmin(SIGNER, alice));
  }

  /// @dev Not even by an admin of the namespace, for itself or for others
  function test_setNamespaceAdmin_revertsNotOwner(address account, bool enabled) public {
    _expectNotOwner(mike);
    vm.prank(mike);
    store.setNamespaceAdmin(SIGNER, account, enabled);
  }

  /// @dev Removing an admin leaves the permissions it gave
  function test_setNamespaceAdmin_remove() public {
    vm.prank(owner);
    store.setNamespaceAdmin(SIGNER, mike, false);

    _expectCannotWrite(mike, SIGNER, ONE);
    _expectUnauthorized(SIGNER, mike);
    vm.prank(mike);
    store.setPermission(SIGNER, alice, SET);
    assertTrue(store.permissionOf(SIGNER, cuong) == CLEAR);
  }

  /// @dev Whatever the account gave itself, in that namespace only
  function test_revokeAccess() public {
    vm.prank(owner);
    store.setPermission(CONFIG, mike, SET);
    vm.prank(mike);
    store.setPermission(SIGNER, mike, SET_AND_CLEAR);

    vm.expectEmit(address(store));
    emit IKSNamespacedState.NamespaceAdminUpdated(SIGNER, mike, false);
    vm.expectEmit(address(store));
    emit IKSNamespacedState.PermissionUpdated(SIGNER, mike, NONE);
    vm.prank(owner);
    store.revokeAccess(SIGNER, mike);

    assertFalse(store.isNamespaceAdmin(SIGNER, mike));
    assertTrue(store.permissionOf(SIGNER, mike) == NONE);
    assertTrue(store.permissionOf(CONFIG, mike) == SET);
    _expectCannotWrite(mike, SIGNER, ONE);
    _expectCannotWrite(mike, SIGNER, 0);
  }

  function test_revokeAccess_revertsNotOwner() public {
    _expectNotOwner(mike);
    vm.prank(mike);
    store.revokeAccess(SIGNER, cuong);
  }

  /// @dev The previous owner keeps its access until the new one accepts
  function test_transferOwnership_twoSteps() public {
    vm.prank(owner);
    store.transferOwnership(alice);
    vm.prank(owner);
    store.setNamespaceAdmin(CONFIG, mike, true);
    _expectNotOwner(alice);
    vm.prank(alice);
    store.setNamespaceAdmin(CONFIG, mike, false);

    vm.prank(alice);
    store.acceptOwnership();
    assertEq(store.owner(), alice);
    _expectNotOwner(owner);
    vm.prank(owner);
    store.setNamespaceAdmin(CONFIG, mike, false);
    _expectCannotWrite(owner, CONFIG, ONE);
    vm.prank(alice);
    store.setNamespaceAdmin(CONFIG, mike, false);
  }

  function test_renounceOwnership_reverts() public {
    vm.expectRevert(IKSNamespacedState.RenounceOwnershipDisabled.selector);
    vm.prank(owner);
    store.renounceOwnership();
  }

  function test_setPermission(uint8 value, bool byOwner) public {
    IKSNamespacedState.Permission permission = _toPermission(value);
    vm.expectEmit(address(store));
    emit IKSNamespacedState.PermissionUpdated(SIGNER, cuong, permission);
    vm.prank(byOwner ? owner : mike);
    store.setPermission(SIGNER, cuong, permission);
    assertTrue(store.permissionOf(SIGNER, cuong) == permission);
    assertTrue(store.permissionOf(CONFIG, cuong) == NONE);
  }

  /// @dev An admin has no access to the other namespaces
  function test_setPermission_revertsInOtherNamespace() public {
    _expectUnauthorized(CONFIG, mike);
    vm.prank(mike);
    store.setPermission(CONFIG, mike, SET);
  }

  /// @dev No permission allows to give permissions
  function test_setPermission_revertsNotAdmin(uint8 own) public {
    vm.prank(owner);
    store.setPermission(SIGNER, alice, _toPermission(own));
    _expectUnauthorized(SIGNER, alice);
    vm.prank(alice);
    store.setPermission(SIGNER, alice, SET_AND_CLEAR);
  }

  // ==================== write ====================

  function test_setState(uint8 permission, bool isAdmin, bytes32 key, bytes32 value) public {
    vm.assume(value != 0);
    IKSNamespacedState.Permission own = _toPermission(permission);
    vm.startPrank(owner);
    store.setPermission(SIGNER, alice, own);
    store.setNamespaceAdmin(SIGNER, alice, isAdmin);
    store.setState(SIGNER, key, ONE);
    vm.stopPrank();

    bool canSet = isAdmin || own == SET || own == SET_AND_CLEAR;
    bool canClear = isAdmin || own == CLEAR || own == SET_AND_CLEAR;

    _setStateAs(alice, key, value, canSet);
    assertEq(store.getState(SIGNER, key), canSet ? value : ONE);
    _setStateAs(alice, key, 0, canClear);
    assertEq(store.getState(SIGNER, key) == 0, canClear);

    // in that namespace only
    _expectCannotWrite(alice, CONFIG, value);
    _expectCannotWrite(alice, CONFIG, 0);
  }

  function test_setState_byOwner(bytes32 namespace, bytes32 key, bytes32 value) public {
    vm.prank(owner);
    store.setState(namespace, key, value);
    assertEq(store.getState(namespace, key), value);
  }

  // ==================== batch ====================

  function test_setStates(address[] memory signers) public {
    bytes32[] memory keys = new bytes32[](signers.length);
    bytes32[] memory values = new bytes32[](signers.length);
    for (uint256 i = 0; i < signers.length; i++) {
      keys[i] = KSNamespacedStateLib.toKey(signers[i]);
      values[i] = ONE;
    }

    vm.prank(mike);
    store.setStates(SIGNER, keys, values);
    assertEq(store.getStates(SIGNER, keys), values);

    vm.prank(cuong);
    store.setStates(SIGNER, keys, new bytes32[](signers.length));
    assertEq(store.getStates(SIGNER, keys), new bytes32[](signers.length));
  }

  /// @dev Replacing a signer in one call takes SET_AND_CLEAR or an admin
  function test_setStates_replace() public {
    bytes32[] memory keys = new bytes32[](2);
    keys[0] = KSNamespacedStateLib.toKey(makeAddr('phu'));
    keys[1] = KSNamespacedStateLib.toKey(makeAddr('kip'));
    bytes32[] memory values = new bytes32[](2);
    values[1] = ONE;

    _expectUnauthorized(SIGNER, cuong);
    vm.prank(cuong);
    store.setStates(SIGNER, keys, values);

    vm.prank(mike);
    store.setStates(SIGNER, keys, values);
    assertEq(store.getStates(SIGNER, keys), values);
  }

  function test_setStates_revertsMismatchedLengths() public {
    vm.expectRevert(ICommon.MismatchedArrayLengths.selector);
    vm.prank(mike);
    store.setStates(SIGNER, new bytes32[](1), new bytes32[](2));
  }

  // ==================== helpers ====================

  function _toPermission(uint8 value) internal pure returns (IKSNamespacedState.Permission) {
    return IKSNamespacedState.Permission(value % 4);
  }

  function _setStateAs(address account, bytes32 key, bytes32 value, bool allowed) internal {
    if (allowed) {
      vm.expectEmit(address(store));
      emit IKSNamespacedState.StateUpdated(SIGNER, key, value);
    } else {
      _expectUnauthorized(SIGNER, account);
    }
    vm.prank(account);
    store.setState(SIGNER, key, value);
  }

  function _expectCannotWrite(address account, bytes32 namespace, bytes32 value) internal {
    _expectUnauthorized(namespace, account);
    vm.prank(account);
    store.setState(namespace, KEY, value);
  }

  function _expectUnauthorized(bytes32 namespace, address account) internal {
    vm.expectRevert(
      abi.encodeWithSelector(
        IKSNamespacedState.NamespaceUnauthorizedAccount.selector, namespace, account
      )
    );
  }

  function _expectNotOwner(address account) internal {
    vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, account));
  }
}
