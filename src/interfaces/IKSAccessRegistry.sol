// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IAccessManager} from 'openzeppelin-contracts/contracts/access/manager/IAccessManager.sol';

/// @title IKSAccessRegistry
/// @notice Central access manager and state store for KyberSwap contracts
interface IKSAccessRegistry is IAccessManager {
  /// @notice Emitted when a value is written to the state of a role
  /// @param roleId The role owning the state
  /// @param slot The slot written to
  /// @param value The new value
  event StateUpdated(uint64 indexed roleId, bytes32 indexed slot, bytes32 value);

  /// @notice Thrown when `account` is not allowed to write to the state of `roleId`
  error KSAccessRegistryUnauthorizedWriter(address account, uint64 roleId);

  /// @notice Write a value to the state of a role
  /// @dev The state belongs to the role, not to the caller: a new version of a contract keeps the
  /// state of the previous one once it is granted the role.
  /// Restricted to members of `roleId` without execution delay, {PUBLIC_ROLE} being excluded. Not
  /// affected by {setTargetClosed}: revoke the role to prevent a contract from writing.
  /// WARNING: Never grant such a role to a contract that can be made to perform arbitrary calls
  /// (e.g. a forwarder or a router), since anyone could then write to the state through it.
  /// @param roleId The role owning the state
  /// @param slot The slot to write to
  /// @param value The value to write
  function setState(uint64 roleId, bytes32 slot, bytes32 value) external;

  /// @notice Batch version of {setState}
  /// @param roleId The role owning the state
  /// @param slots The slots to write to
  /// @param values The values to write
  function setStates(uint64 roleId, bytes32[] calldata slots, bytes32[] calldata values) external;

  /// @notice Read a value from the state of a role
  /// @param roleId The role owning the state
  /// @param slot The slot to read from
  /// @return The value, zero if it was never written
  function getState(uint64 roleId, bytes32 slot) external view returns (bytes32);

  /// @notice Batch version of {getState}
  /// @param roleId The role owning the state
  /// @param slots The slots to read from
  /// @return values The values, in the same order as `slots`
  function getStates(uint64 roleId, bytes32[] calldata slots)
    external
    view
    returns (bytes32[] memory values);
}
