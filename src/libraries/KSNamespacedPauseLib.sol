// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';
import {KSNamespacedStateLib} from './KSNamespacedStateLib.sol';

/// @title KSNamespacedPauseLib
/// @notice Pause a contract through {KSNamespacedState}, and manage who can, e.g. in a script
/// @dev `name` is the name given to the constructor of {NamespacedPausable}, e.g. 'Executor'. The
/// store checks the access of the account that calls these functions.
library KSNamespacedPauseLib {
  using KSNamespacedStateLib for IKSNamespacedState;

  /// @notice The key of the paused flag in the pause namespace
  bytes32 internal constant PAUSED_KEY = keccak256('paused');

  /// @notice The suffix added to the name of a contract to get its pause namespace
  string internal constant PAUSE_SUFFIX = '.pause';

  /// @notice The pause namespace of a contract, e.g. keccak256('Executor.pause')
  function pauseNamespace(string memory name) internal pure returns (bytes32) {
    return keccak256(bytes(string.concat(name, PAUSE_SUFFIX)));
  }

  /// @notice Pause, as a guardian, an admin of the namespace or the owner of the store
  function pause(IKSNamespacedState store, string memory name) internal {
    store.writeBool(pauseNamespace(name), PAUSED_KEY, true);
  }

  /// @notice Unpause, as an admin of the namespace or the owner of the store
  function unpause(IKSNamespacedState store, string memory name) internal {
    store.writeBool(pauseNamespace(name), PAUSED_KEY, false);
  }

  /// @notice Add or remove a guardian, as an admin of the namespace or the owner of the store
  /// @dev A guardian has the permission to `SET` only, so it can pause but not unpause. Replaces
  /// any other permission of `account` in the namespace.
  function setGuardian(IKSNamespacedState store, string memory name, address account, bool enabled)
    internal
  {
    store.setPermission(
      pauseNamespace(name),
      account,
      enabled ? IKSNamespacedState.Permission.SET : IKSNamespacedState.Permission.NONE
    );
  }

  /// @notice Whether the paused flag is set
  function isPaused(IKSNamespacedState store, string memory name) internal view returns (bool) {
    return store.readBool(pauseNamespace(name), PAUSED_KEY);
  }
}
