// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSAccessRegistry} from '../interfaces/IKSAccessRegistry.sol';

/// @title KSState
/// @notice Typed access to the state stored in {KSAccessRegistry}
/// @dev Keep the address of the store in a dedicated immutable instead of reading it from
/// {AccessManaged-authority}: after {AccessManager-updateAuthority}, the latter points to another
/// manager, in which the state is empty.
library KSState {
  /// @notice Derive the slot of a mapping entry
  /// @param baseSlot The slot of the mapping
  /// @param key The key of the entry
  function deriveSlot(bytes32 baseSlot, bytes32 key) internal pure returns (bytes32) {
    return keccak256(abi.encode(key, baseSlot));
  }

  /// @notice Same as above, for mappings keyed by address
  function deriveSlot(bytes32 baseSlot, address key) internal pure returns (bytes32) {
    return keccak256(abi.encode(key, baseSlot));
  }

  function readUint256(IKSAccessRegistry store, uint64 roleId, bytes32 slot)
    internal
    view
    returns (uint256)
  {
    return uint256(store.getState(roleId, slot));
  }

  function readAddress(IKSAccessRegistry store, uint64 roleId, bytes32 slot)
    internal
    view
    returns (address)
  {
    return address(uint160(uint256(store.getState(roleId, slot))));
  }

  function readBool(IKSAccessRegistry store, uint64 roleId, bytes32 slot)
    internal
    view
    returns (bool)
  {
    return store.getState(roleId, slot) != bytes32(0);
  }

  function writeUint256(IKSAccessRegistry store, uint64 roleId, bytes32 slot, uint256 value)
    internal
  {
    store.setState(roleId, slot, bytes32(value));
  }

  function writeAddress(IKSAccessRegistry store, uint64 roleId, bytes32 slot, address value)
    internal
  {
    store.setState(roleId, slot, bytes32(uint256(uint160(value))));
  }

  function writeBool(IKSAccessRegistry store, uint64 roleId, bytes32 slot, bool value) internal {
    store.setState(roleId, slot, bytes32(uint256(value ? 1 : 0)));
  }
}
