// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSExternalState} from '../interfaces/IKSExternalState.sol';

/// @title KSStateRoles
/// @notice Roles of a contract type, stored as state in {KSExternalState}
/// @dev The roles of {KSExternalState} itself (`store.hasRole`) only decide which contracts may write the
/// state of a contract type. A contract that wants its own roles (operators, guardians, ...) keeps
/// them here instead, so that they are shared by every contract of its type and outlive each of them.
/// Each contract type also has an admin, stored as state too, that the calling contract can require
/// with {checkAdmin} to grant and revoke its roles. The store's admin sets the first one with
/// `store.setState(contractType, ADMIN_KEY, bytes32(uint256(uint160(admin))))`, and can always reset it
/// the same way, or set a role directly with `store.setState(contractType, roleKey(role, account), 1)`.
library KSStateRoles {
  /// @notice The state key that records the admin of a contract type
  bytes32 internal constant ADMIN_KEY = keccak256('KSStateRoles.admin');

  /// @notice Thrown by {checkRole} when an account does not have a role
  error StateRoleUnauthorizedAccount(address account, bytes32 role);

  /// @notice Thrown by {checkAdmin} when an account is not the admin of a contract type
  error StateAdminUnauthorizedAccount(address account);

  /// @notice Emitted by the calling contract when the admin of a contract type is set through this library
  event StateAdminUpdated(bytes32 indexed contractType, address indexed admin);

  /// @notice Emitted by the calling contract when a role is granted or revoked through this library
  /// @dev {KSExternalState} only emits `StateUpdated` with the hashed key, from which the role and the
  /// account cannot be read back: this event makes them indexable
  event StateRoleUpdated(
    bytes32 indexed contractType, bytes32 indexed role, address indexed account, bool granted
  );

  /// @notice The state key that records whether `account` has `role`
  /// @dev Its preimage is 96 bytes long, so it never equals a key derived with `KSState.deriveKey` (64 bytes)
  function roleKey(bytes32 role, address account) internal pure returns (bytes32) {
    return keccak256(abi.encode(account, role, keccak256('KSStateRoles')));
  }

  /// @notice Whether `account` has `role` in `contractType`
  function hasRole(IKSExternalState store, bytes32 contractType, bytes32 role, address account)
    internal
    view
    returns (bool)
  {
    return store.getState(contractType, roleKey(role, account)) != bytes32(0);
  }

  /// @notice Revert with {StateRoleUnauthorizedAccount} unless `account` has `role` in `contractType`
  function checkRole(IKSExternalState store, bytes32 contractType, bytes32 role, address account)
    internal
    view
  {
    if (!hasRole(store, contractType, role, account)) {
      revert StateRoleUnauthorizedAccount(account, role);
    }
  }

  /// @notice The admin of `contractType`
  function getAdmin(IKSExternalState store, bytes32 contractType) internal view returns (address) {
    return address(uint160(uint256(store.getState(contractType, ADMIN_KEY))));
  }

  /// @notice Revert with {StateAdminUnauthorizedAccount} unless `account` is the admin of `contractType`
  function checkAdmin(IKSExternalState store, bytes32 contractType, address account) internal view {
    if (account != getAdmin(store, contractType)) {
      revert StateAdminUnauthorizedAccount(account);
    }
  }

  /// @notice Set the admin of `contractType`; the zero address leaves it without admin
  /// @dev The calling contract must be allowed to write the state of `contractType`
  function setAdmin(IKSExternalState store, bytes32 contractType, address admin) internal {
    store.setState(contractType, ADMIN_KEY, bytes32(uint256(uint160(admin))));
    emit StateAdminUpdated(contractType, admin);
  }

  /// @notice Grant `role` to `account` in `contractType`
  /// @dev The calling contract must be allowed to write the state of `contractType`
  function grantRole(IKSExternalState store, bytes32 contractType, bytes32 role, address account)
    internal
  {
    _setRole(store, contractType, role, account, true);
  }

  /// @notice Revoke `role` from `account` in `contractType`
  /// @dev The calling contract must be allowed to write the state of `contractType`
  function revokeRole(IKSExternalState store, bytes32 contractType, bytes32 role, address account)
    internal
  {
    _setRole(store, contractType, role, account, false);
  }

  /// @notice Grant `role` to every account of `accounts` in `contractType`, in one call to the store
  function grantRoles(
    IKSExternalState store,
    bytes32 contractType,
    bytes32 role,
    address[] memory accounts
  ) internal {
    _setRoles(store, contractType, role, accounts, true);
  }

  /// @notice Revoke `role` from every account of `accounts` in `contractType`, in one call to the store
  function revokeRoles(
    IKSExternalState store,
    bytes32 contractType,
    bytes32 role,
    address[] memory accounts
  ) internal {
    _setRoles(store, contractType, role, accounts, false);
  }

  function _setRole(
    IKSExternalState store,
    bytes32 contractType,
    bytes32 role,
    address account,
    bool granted
  ) private {
    store.setState(contractType, roleKey(role, account), _toState(granted));
    emit StateRoleUpdated(contractType, role, account, granted);
  }

  function _setRoles(
    IKSExternalState store,
    bytes32 contractType,
    bytes32 role,
    address[] memory accounts,
    bool granted
  ) private {
    bytes32[] memory keys = new bytes32[](accounts.length);
    bytes32[] memory values = new bytes32[](accounts.length);
    bytes32 value = _toState(granted);
    for (uint256 i; i < accounts.length; ++i) {
      keys[i] = roleKey(role, accounts[i]);
      values[i] = value;
    }
    store.setStates(contractType, keys, values);
    for (uint256 i; i < accounts.length; ++i) {
      emit StateRoleUpdated(contractType, role, accounts[i], granted);
    }
  }

  function _toState(bool granted) private pure returns (bytes32) {
    return bytes32(uint256(granted ? 1 : 0));
  }
}
