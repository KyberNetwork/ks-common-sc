// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IManagementBase} from './IManagementBase.sol';

import {IAccessControl} from 'openzeppelin-contracts/contracts/access/IAccessControl.sol';

/// @title IKSExternalState
/// @notice External state store for KyberSwap contracts
interface IKSExternalState is IAccessControl, IManagementBase {
  /// @notice Emitted when a value is written to the state of a contract type
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key written to
  /// @param value The new value
  event StateUpdated(bytes32 indexed contractType, bytes32 indexed key, bytes32 value);

  /// @notice Emitted when the writer role of a key is changed
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key of the value
  /// @param previousRole The previous writer role
  /// @param newRole The new writer role
  event StateWriterChanged(
    bytes32 indexed contractType, bytes32 indexed key, bytes32 previousRole, bytes32 indexed newRole
  );

  /// @notice Set the role whose holders can write to a key of a contract type
  /// @dev Restricted to the default admin
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key of the value
  /// @param role The writer role, zero to leave the default admin only
  function setStateWriter(bytes32 contractType, bytes32 key, bytes32 role) external;

  /// @notice The role whose holders can write to a key of a contract type
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key of the value
  /// @return The writer role, zero when only the default admin can write
  function stateWriters(bytes32 contractType, bytes32 key) external view returns (bytes32);

  /// @notice Write a value to the state of a contract type
  /// @dev Restricted to the holders of the writer role of `key` in `contractType`, and to the default
  /// admin, who can write to any key.
  /// WARNING: Never grant such a role to a contract that can be made to perform arbitrary calls
  /// (e.g. a forwarder or a router), since anyone could then write to the state through it.
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key to write to
  /// @param value The value to write
  function setState(bytes32 contractType, bytes32 key, bytes32 value) external;

  /// @notice Batch version of {setState}
  /// @dev Reverts unless the caller can write to every key
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param keys The keys to write to
  /// @param values The values to write
  function setStates(bytes32 contractType, bytes32[] calldata keys, bytes32[] calldata values)
    external;

  /// @notice Read a value from the state of a contract type
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param key The key to read from
  /// @return The value, zero if it was never written
  function getState(bytes32 contractType, bytes32 key) external view returns (bytes32);

  /// @notice Batch version of {getState}
  /// @param contractType The name of the contract using the state, e.g. keccak256('A')
  /// @param keys The keys to read from
  /// @return values The values, in the same order as `keys`
  function getStates(bytes32 contractType, bytes32[] calldata keys)
    external
    view
    returns (bytes32[] memory values);
}
