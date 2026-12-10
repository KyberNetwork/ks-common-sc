// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IAccessManager} from 'openzeppelin-contracts/contracts/access/manager/IAccessManager.sol';

/// @title IKSAccessManager
/// @notice Central access manager for KyberSwap contracts
interface IKSAccessManager is IAccessManager {
  /// @notice Thrown when trying to close the manager itself via {closeTarget}
  error KSAccessManagerCannotCloseSelf();

  /// @notice Close a target immediately in an emergency
  /// @dev Restricted to {GUARDIAN_ROLE} by default, without any target admin delay.
  /// Re-opening the target is only possible through {setTargetClosed}, which is restricted to the
  /// admins and subject to the target admin delay.
  /// @param target The target to close
  function closeTarget(address target) external;
}
