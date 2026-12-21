// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSExternalState} from '../interfaces/IKSExternalState.sol';

/// @title KSState
/// @notice Typed access to the state stored in {KSExternalState}
library KSState {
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

  function readUint256(IKSExternalState store, bytes32 contractType, bytes32 key)
    internal
    view
    returns (uint256)
  {
    return uint256(store.getState(contractType, key));
  }

  function readAddress(IKSExternalState store, bytes32 contractType, bytes32 key)
    internal
    view
    returns (address)
  {
    return address(uint160(uint256(store.getState(contractType, key))));
  }

  function readBool(IKSExternalState store, bytes32 contractType, bytes32 key)
    internal
    view
    returns (bool)
  {
    return store.getState(contractType, key) != bytes32(0);
  }

  function writeUint256(IKSExternalState store, bytes32 contractType, bytes32 key, uint256 value)
    internal
  {
    store.setState(contractType, key, bytes32(value));
  }

  function writeAddress(IKSExternalState store, bytes32 contractType, bytes32 key, address value)
    internal
  {
    store.setState(contractType, key, bytes32(uint256(uint160(value))));
  }

  function writeBool(IKSExternalState store, bytes32 contractType, bytes32 key, bool value)
    internal
  {
    store.setState(contractType, key, bytes32(uint256(value ? 1 : 0)));
  }
}
