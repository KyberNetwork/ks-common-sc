// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Common} from './base/Common.sol';
import {IKSAccessRegistry} from './interfaces/IKSAccessRegistry.sol';

import {AccessManager} from 'openzeppelin-contracts/contracts/access/manager/AccessManager.sol';
import {IAccessManager} from 'openzeppelin-contracts/contracts/access/manager/IAccessManager.sol';

/// @title KSAccessRegistry
/// @notice Central access manager and state store for KyberSwap contracts, built on OpenZeppelin's {AccessManager}
/// @dev Additions on top of {AccessManager}:
/// - A predefined, labeled guardian role
/// - {setTargetClosed}: guardians can also close a target, immediately, whereas admins are subject to
///   the target admin delay
/// - {setState}: lets contracts store state under a role they hold, so that it outlives them and can
///   be shared between them
/// - {expiration} and {minSetback} are set at deployment instead of being hardcoded
contract KSAccessRegistry is AccessManager, Common, IKSAccessRegistry {
  /// @notice Role for the guardians: closing targets in an emergency
  /// @dev To also let them cancel the scheduled operations of a role, set them as its guardian with
  /// {setRoleGuardian}
  uint64 public constant GUARDIAN_ROLE = 1;

  uint32 private immutable _EXPIRATION;
  uint32 private immutable _MIN_SETBACK;

  mapping(uint64 roleId => mapping(bytes32 slot => bytes32 value)) private _states;

  /// @param initialAdmin The initial admin, active immediately and without execution delay
  /// @param initialExpiration Time window after its timepoint during which a scheduled operation
  /// can be executed (OpenZeppelin default: 1 week)
  /// @param initialMinSetback Minimum time before a change of grant delay or target admin delay
  /// takes effect (OpenZeppelin default: 5 days)
  /// @param initialGuardians Accounts granted {GUARDIAN_ROLE}, active immediately and without
  /// execution delay
  constructor(
    address initialAdmin,
    uint32 initialExpiration,
    uint32 initialMinSetback,
    address[] memory initialGuardians
  ) AccessManager(initialAdmin) {
    _EXPIRATION = initialExpiration;
    _MIN_SETBACK = initialMinSetback;

    emit RoleLabel(GUARDIAN_ROLE, 'GUARDIAN_ROLE');

    for (uint256 i = 0; i < initialGuardians.length; i++) {
      _grantRole(GUARDIAN_ROLE, initialGuardians[i], 0, 0);
    }
  }

  /// @inheritdoc AccessManager
  function expiration()
    public
    view
    virtual
    override(AccessManager, IAccessManager)
    returns (uint32)
  {
    return _EXPIRATION;
  }

  /// @inheritdoc AccessManager
  function minSetback()
    public
    view
    virtual
    override(AccessManager, IAccessManager)
    returns (uint32)
  {
    return _MIN_SETBACK;
  }

  /// @inheritdoc AccessManager
  /// @dev Guardians without execution delay can close a target immediately, bypassing the target admin
  /// delay. Any other call, including re-opening a target, is restricted to the admins.
  function setTargetClosed(address target, bool closed)
    public
    virtual
    override(AccessManager, IAccessManager)
  {
    if (closed) {
      (bool isGuardian, uint32 executionDelay) = hasRole(GUARDIAN_ROLE, _msgSender());
      if (isGuardian && executionDelay == 0) {
        _setTargetClosed(target, true);
        return;
      }
    }

    super.setTargetClosed(target, closed);
  }

  /// @inheritdoc IKSAccessRegistry
  function setState(uint64 roleId, bytes32 slot, bytes32 value) public virtual {
    _checkStateWriter(roleId);
    _setState(roleId, slot, value);
  }

  /// @inheritdoc IKSAccessRegistry
  function setStates(uint64 roleId, bytes32[] calldata slots, bytes32[] calldata values)
    public
    virtual
    checkLengths(slots.length, values.length)
  {
    _checkStateWriter(roleId);
    for (uint256 i = 0; i < slots.length; i++) {
      _setState(roleId, slots[i], values[i]);
    }
  }

  /// @inheritdoc IKSAccessRegistry
  function getState(uint64 roleId, bytes32 slot) public view virtual returns (bytes32) {
    return _states[roleId][slot];
  }

  /// @inheritdoc IKSAccessRegistry
  function getStates(uint64 roleId, bytes32[] calldata slots)
    public
    view
    virtual
    returns (bytes32[] memory values)
  {
    values = new bytes32[](slots.length);
    for (uint256 i = 0; i < slots.length; i++) {
      values[i] = _states[roleId][slots[i]];
    }
  }

  /// @dev Writes to the state of `roleId`. Internal function without access restriction.
  function _setState(uint64 roleId, bytes32 slot, bytes32 value) internal {
    _states[roleId][slot] = value;
    emit StateUpdated(roleId, slot, value);
  }

  /// @dev Reverts if the caller cannot write to the state of `roleId`. Members with an execution
  /// delay are rejected rather than having their delay ignored, and {PUBLIC_ROLE} is rejected since
  /// every account is a member of it.
  function _checkStateWriter(uint64 roleId) internal view {
    (bool isMember, uint32 executionDelay) = hasRole(roleId, _msgSender());
    require(
      isMember && executionDelay == 0 && roleId != PUBLIC_ROLE,
      KSAccessRegistryUnauthorizedWriter(_msgSender(), roleId)
    );
  }
}
