// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ManagementBase} from './base/ManagementBase.sol';
import {IKSExternalState} from './interfaces/IKSExternalState.sol';

/// @title KSExternalState
/// @notice External state store for KyberSwap contracts
/// @dev State is kept outside the contracts using it, so it outlives each of them. It is grouped by
/// contract type, and a contract can use several, for instance to give each group its own writer. A
/// group is written by the holders of its writer role, see {setStateWriter}, and read by anyone.
/// Roles are managed by {ManagementBase}, without any delay. They are not scoped to a contract type:
/// a role meant for one contract needs an identifier of its own.
contract KSExternalState is ManagementBase, IKSExternalState {
  /// @inheritdoc IKSExternalState
  mapping(bytes32 contractType => bytes32 role) public stateWriters;

  mapping(bytes32 contractType => mapping(bytes32 key => bytes32 value)) private _states;

  /// @param initialAdmin The initial default admin
  constructor(address initialAdmin) ManagementBase(0, initialAdmin) {}

  /// @inheritdoc IKSExternalState
  function setStateWriter(bytes32 contractType, bytes32 role)
    external
    onlyRole(DEFAULT_ADMIN_ROLE)
  {
    emit StateWriterChanged(contractType, stateWriters[contractType], role);
    stateWriters[contractType] = role;
  }

  /// @inheritdoc IKSExternalState
  function setState(bytes32 contractType, bytes32 key, bytes32 value)
    external
    onlyRoleOrDefaultAdmin(stateWriters[contractType])
  {
    _setState(contractType, key, value);
  }

  /// @inheritdoc IKSExternalState
  function setStates(bytes32 contractType, bytes32[] calldata keys, bytes32[] calldata values)
    external
    onlyRoleOrDefaultAdmin(stateWriters[contractType])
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
