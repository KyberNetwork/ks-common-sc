// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IManagementBase} from './IManagementBase.sol';

import {IAccessControl} from 'openzeppelin-contracts/contracts/access/IAccessControl.sol';

/// @title IKSExternalState
/// @notice External state store for KyberSwap contracts
interface IKSExternalState is IAccessControl, IManagementBase {
  /// @notice Emitted when a value is written to the state of a contract type
  /// @param contractType The contract type owning the state
  /// @param key The key written to
  /// @param value The new value
  event StateUpdated(bytes32 indexed contractType, bytes32 indexed key, bytes32 value);

  /// @notice Write a value to the state of a contract type
  /// @dev Restricted to the contracts of that type, i.e. the holders of the role `contractType`, and
  /// to the default admin, who can write to the state of any type.
  /// WARNING: Never grant such a role to a contract that can be made to perform arbitrary calls
  /// (e.g. a forwarder or a router), since anyone could then write to the state through it.
  /// @param contractType The contract type owning the state
  /// @param key The key to write to
  /// @param value The value to write
  function setState(bytes32 contractType, bytes32 key, bytes32 value) external;

  /// @notice Batch version of {setState}
  /// @param contractType The contract type owning the state
  /// @param keys The keys to write to
  /// @param values The values to write
  function setStates(bytes32 contractType, bytes32[] calldata keys, bytes32[] calldata values)
    external;

  /// @notice Read a value from the state of a contract type
  /// @param contractType The contract type owning the state
  /// @param key The key to read from
  /// @return The value, zero if it was never written
  function getState(bytes32 contractType, bytes32 key) external view returns (bytes32);

  /// @notice Batch version of {getState}
  /// @param contractType The contract type owning the state
  /// @param keys The keys to read from
  /// @return values The values, in the same order as `keys`
  function getStates(bytes32 contractType, bytes32[] calldata keys)
    external
    view
    returns (bytes32[] memory values);
}
