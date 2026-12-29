// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';
import {KSState} from './KSState.sol';

/// @title KSPause
/// @notice Pause a contract through {KSNamespacedState}, and manage who can, e.g. in a script
/// @dev `namespace` is the `PAUSE_NAMESPACE` of the contract, see {ExternalStateManagement}. The
/// store checks the access of the account that calls these functions.
library KSPause {
  using KSState for IKSNamespacedState;

  /// @notice The key of the paused flag in the pause namespace
  bytes32 internal constant PAUSED_KEY = keccak256('paused');

  /// @notice Pause, as a guardian, an admin of the namespace or the owner of the store
  function pause(IKSNamespacedState store, bytes32 namespace) internal {
    store.writeBool(namespace, PAUSED_KEY, true);
  }

  /// @notice Unpause, as an admin of the namespace or the owner of the store
  function unpause(IKSNamespacedState store, bytes32 namespace) internal {
    store.writeBool(namespace, PAUSED_KEY, false);
  }

  /// @notice Add or remove a guardian, as an admin of the namespace or the owner of the store
  /// @dev A guardian has the permission to `SET` only, so it can pause but not unpause. Replaces
  /// any other permission of `account` in the namespace.
  function setGuardian(IKSNamespacedState store, bytes32 namespace, address account, bool enabled)
    internal
  {
    store.setPermission(
      namespace,
      account,
      enabled ? IKSNamespacedState.Permission.SET : IKSNamespacedState.Permission.NONE
    );
  }

  /// @notice Whether the paused flag is set
  function isPaused(IKSNamespacedState store, bytes32 namespace) internal view returns (bool) {
    return store.readBool(namespace, PAUSED_KEY);
  }
}
