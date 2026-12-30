// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';
import {KSNamespacedPauseLib} from '../libraries/KSNamespacedPauseLib.sol';
import {KSNamespacedStateLib} from '../libraries/KSNamespacedStateLib.sol';
import {NamespacedBase} from './NamespacedBase.sol';

/**
 * @title NamespacedPausable
 * @notice Pause check for a contract that keeps all its state in `KSNamespacedState`.
 * @dev Paused and unpaused directly in the store, see {KSNamespacedPauseLib}.
 */
abstract contract NamespacedPausable is NamespacedBase {
  using KSNamespacedStateLib for IKSNamespacedState;

  /// @notice Thrown when the contract is paused.
  error EnforcedPause();

  /// @notice The key of the paused flag in `PAUSE_NAMESPACE`.
  bytes32 public constant PAUSED_KEY = KSNamespacedPauseLib.PAUSED_KEY;

  /// @notice The namespace of the paused flag. `SET` allows to pause, and `CLEAR` to unpause.
  /// @dev Holds nothing else, since a permission covers every key of its namespace.
  bytes32 public immutable PAUSE_NAMESPACE;

  /// @param name The name of the contract, shared by its versions.
  constructor(string memory name) {
    PAUSE_NAMESPACE = KSNamespacedPauseLib.pauseNamespace(name);
  }

  /// @notice Reverts when the contract is paused.
  modifier whenNotPaused() {
    if (paused()) revert EnforcedPause();
    _;
  }

  /**
   * @notice Whether the contract is paused.
   */
  function paused() public view returns (bool) {
    return STORE.readBool(PAUSE_NAMESPACE, PAUSED_KEY);
  }
}
