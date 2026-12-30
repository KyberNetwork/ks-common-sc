// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';

/// @title KSNamespacedStateLib
/// @notice Typed access to the state stored in {KSNamespacedState}
library KSNamespacedStateLib {
  /// @notice Derive the key of a mapping entry
  /// @param baseKey The key of the mapping
  /// @param entry The entry of the mapping
  function deriveKey(bytes32 baseKey, bytes32 entry) internal pure returns (bytes32) {
    return keccak256(abi.encode(entry, baseKey));
  }

  /// @notice Same as above, for mappings keyed by address
  function deriveKey(bytes32 baseKey, address entry) internal pure returns (bytes32) {
    return keccak256(abi.encode(entry, baseKey));
  }

  /// @notice The key of an account in a namespace, e.g. in keccak256('Executor.guardian')
  function toKey(address account) internal pure returns (bytes32) {
    return bytes32(uint256(uint160(account)));
  }

  function readUint256(IKSNamespacedState store, bytes32 namespace, bytes32 key)
    internal
    view
    returns (uint256)
  {
    return uint256(store.getState(namespace, key));
  }

  function readAddress(IKSNamespacedState store, bytes32 namespace, bytes32 key)
    internal
    view
    returns (address)
  {
    return address(uint160(uint256(store.getState(namespace, key))));
  }

  function readBool(IKSNamespacedState store, bytes32 namespace, bytes32 key)
    internal
    view
    returns (bool)
  {
    return store.getState(namespace, key) != bytes32(0);
  }

  function writeUint256(IKSNamespacedState store, bytes32 namespace, bytes32 key, uint256 value)
    internal
  {
    store.setState(namespace, key, bytes32(value));
  }

  function writeAddress(IKSNamespacedState store, bytes32 namespace, bytes32 key, address value)
    internal
  {
    store.setState(namespace, key, bytes32(uint256(uint160(value))));
  }

  function writeBool(IKSNamespacedState store, bytes32 namespace, bytes32 key, bool value)
    internal
  {
    store.setState(namespace, key, bytes32(uint256(value ? 1 : 0)));
  }
}
