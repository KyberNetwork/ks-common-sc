// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Common} from './base/Common.sol';
import {IKSNamespacedState} from './interfaces/IKSNamespacedState.sol';

import {Ownable, Ownable2Step} from 'openzeppelin-contracts/contracts/access/Ownable2Step.sol';

/// @title KSNamespacedState
/// @notice External state store for KyberSwap contracts, split into namespaces
/// @dev A namespace is a group of values, e.g. keccak256('Executor.signer'), and a key is one value of
/// the group, e.g. an account. Anyone can read. Writing is managed on three levels:
/// - the owner has full access to every namespace, and appoints the namespace admins
/// - a namespace admin has full access to its namespace, and gives permissions in it
/// - other accounts write what their {Permission} allows
contract KSNamespacedState is Ownable2Step, Common, IKSNamespacedState {
  /// @inheritdoc IKSNamespacedState
  mapping(bytes32 namespace => mapping(address account => bool)) public isNamespaceAdmin;

  /// @inheritdoc IKSNamespacedState
  mapping(bytes32 namespace => mapping(address account => Permission)) public permissionOf;

  mapping(bytes32 namespace => mapping(bytes32 key => bytes32 value)) private _states;

  /// @param initialOwner The initial owner
  constructor(address initialOwner) Ownable(initialOwner) {}

  modifier onlyFullAccess(bytes32 namespace) {
    if (!_hasFullAccess(namespace)) revert NamespaceUnauthorizedAccount(namespace, _msgSender());
    _;
  }

  /// @inheritdoc IKSNamespacedState
  function setNamespaceAdmin(bytes32 namespace, address account, bool enabled) external onlyOwner {
    _setNamespaceAdmin(namespace, account, enabled);
  }

  /// @inheritdoc IKSNamespacedState
  function revokeAccess(bytes32 namespace, address account) external onlyOwner {
    _setNamespaceAdmin(namespace, account, false);
    _setPermission(namespace, account, Permission.NONE);
  }

  /// @inheritdoc IKSNamespacedState
  function setPermission(bytes32 namespace, address account, Permission permission)
    external
    onlyFullAccess(namespace)
  {
    _setPermission(namespace, account, permission);
  }

  /// @notice Disabled: without an owner, no one could remove a namespace admin
  function renounceOwnership() public pure override {
    revert RenounceOwnershipDisabled();
  }

  /// @inheritdoc IKSNamespacedState
  function setState(bytes32 namespace, bytes32 key, bytes32 value) external {
    _setState(namespace, key, value);
  }

  /// @inheritdoc IKSNamespacedState
  function setStates(bytes32 namespace, bytes32[] calldata keys, bytes32[] calldata values)
    external
    checkLengths(keys.length, values.length)
  {
    for (uint256 i = 0; i < keys.length; i++) {
      _setState(namespace, keys[i], values[i]);
    }
  }

  /// @inheritdoc IKSNamespacedState
  function getState(bytes32 namespace, bytes32 key) external view returns (bytes32) {
    return _states[namespace][key];
  }

  /// @inheritdoc IKSNamespacedState
  function getStates(bytes32 namespace, bytes32[] calldata keys)
    external
    view
    returns (bytes32[] memory values)
  {
    values = new bytes32[](keys.length);
    for (uint256 i = 0; i < keys.length; i++) {
      values[i] = _states[namespace][keys[i]];
    }
  }

  function _setNamespaceAdmin(bytes32 namespace, address account, bool enabled) internal {
    isNamespaceAdmin[namespace][account] = enabled;
    emit NamespaceAdminUpdated(namespace, account, enabled);
  }

  function _setPermission(bytes32 namespace, address account, Permission permission) internal {
    permissionOf[namespace][account] = permission;
    emit PermissionUpdated(namespace, account, permission);
  }

  function _setState(bytes32 namespace, bytes32 key, bytes32 value) internal {
    bool allowed = value == 0 ? _canClear(namespace) : _canSet(namespace);
    if (!allowed && !_hasFullAccess(namespace)) {
      revert NamespaceUnauthorizedAccount(namespace, _msgSender());
    }

    _states[namespace][key] = value;
    emit StateUpdated(namespace, key, value);
  }

  function _canSet(bytes32 namespace) internal view returns (bool) {
    Permission permission = permissionOf[namespace][_msgSender()];
    return permission == Permission.SET || permission == Permission.SET_AND_CLEAR;
  }

  function _canClear(bytes32 namespace) internal view returns (bool) {
    Permission permission = permissionOf[namespace][_msgSender()];
    return permission == Permission.CLEAR || permission == Permission.SET_AND_CLEAR;
  }

  function _hasFullAccess(bytes32 namespace) internal view returns (bool) {
    return isNamespaceAdmin[namespace][_msgSender()] || _msgSender() == owner();
  }
}
