// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ManagementBase} from './base/ManagementBase.sol';
import {IKSExternalState} from './interfaces/IKSExternalState.sol';

/// @title KSExternalState
/// @notice External state store for KyberSwap contracts
/// @dev State is stored per contract type: every contract of a type reads and writes the same state,
/// which therefore outlives each of them. The contracts of a type are the holders of the role whose
/// identifier is that type.
/// Roles are managed by {ManagementBase}, without any delay.
contract KSExternalState is ManagementBase, IKSExternalState {
  mapping(bytes32 contractType => mapping(bytes32 key => bytes32 value)) private _states;

  /// @param initialAdmin The initial default admin
  constructor(address initialAdmin) ManagementBase(0, initialAdmin) {}

  /// @inheritdoc IKSExternalState
  function setState(bytes32 contractType, bytes32 key, bytes32 value)
    external
    onlyRoleOrDefaultAdmin(contractType)
  {
    _setState(contractType, key, value);
  }

  /// @inheritdoc IKSExternalState
  function setStates(bytes32 contractType, bytes32[] calldata keys, bytes32[] calldata values)
    external
    onlyRoleOrDefaultAdmin(contractType)
    checkLengths(keys.length, values.length)
  {
    for (uint256 i = 0; i < keys.length; i++) {
      _setState(contractType, keys[i], values[i]);
    }
  }

  /// @inheritdoc IKSExternalState
  function getState(bytes32 contractType, bytes32 key) external view returns (bytes32) {
    return _states[contractType][key];
  }

  /// @inheritdoc IKSExternalState
  function getStates(bytes32 contractType, bytes32[] calldata keys)
    external
    view
    returns (bytes32[] memory values)
  {
    values = new bytes32[](keys.length);
    for (uint256 i = 0; i < keys.length; i++) {
      values[i] = _states[contractType][keys[i]];
    }
  }

  /// @dev See {setState}, without access restriction
  function _setState(bytes32 contractType, bytes32 key, bytes32 value) internal {
    _states[contractType][key] = value;
    emit StateUpdated(contractType, key, value);
  }
}
