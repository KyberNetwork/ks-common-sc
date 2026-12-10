// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IKSAccessManager} from './interfaces/IKSAccessManager.sol';

import {AccessManager} from 'openzeppelin-contracts/contracts/access/manager/AccessManager.sol';
import {IAccessManager} from 'openzeppelin-contracts/contracts/access/manager/IAccessManager.sol';

/// @title KSAccessManager
/// @notice Central access manager for KyberSwap contracts, built on OpenZeppelin's {AccessManager}
/// @dev Additions on top of {AccessManager}:
/// - Predefined, labeled KyberSwap roles (operator, guardian, rescuer)
/// - {closeTarget}: lets guardians close a target immediately in an emergency, whereas
///   {setTargetClosed} is admin-only and subject to the target admin delay
/// - {expiration} and {minSetback} are set at deployment instead of being hardcoded
contract KSAccessManager is AccessManager, IKSAccessManager {
  /// @notice Role for the operators
  uint64 public constant OPERATOR_ROLE = 1;

  /// @notice Role for the guardians: emergency actions and cancellation of scheduled operations
  uint64 public constant GUARDIAN_ROLE = 2;

  /// @notice Role for the rescuers
  uint64 public constant RESCUER_ROLE = 3;

  uint32 private immutable _EXPIRATION;
  uint32 private immutable _MIN_SETBACK;

  /// @param initialAdmin The initial admin, active immediately and without execution delay
  /// @param initialExpiration Time window after its timepoint during which a scheduled operation
  /// can be executed (OpenZeppelin default: 1 week)
  /// @param initialMinSetback Minimum time before a change of grant delay or target admin delay
  /// takes effect (OpenZeppelin default: 5 days)
  /// @param initialOperators Accounts granted {OPERATOR_ROLE}, active immediately and without
  /// execution delay
  /// @param initialGuardians Accounts granted {GUARDIAN_ROLE}, active immediately and without
  /// execution delay
  /// @param initialRescuers Accounts granted {RESCUER_ROLE}, active immediately and without
  /// execution delay
  constructor(
    address initialAdmin,
    uint32 initialExpiration,
    uint32 initialMinSetback,
    address[] memory initialOperators,
    address[] memory initialGuardians,
    address[] memory initialRescuers
  ) AccessManager(initialAdmin) {
    _EXPIRATION = initialExpiration;
    _MIN_SETBACK = initialMinSetback;

    emit RoleLabel(OPERATOR_ROLE, 'OPERATOR_ROLE');
    emit RoleLabel(GUARDIAN_ROLE, 'GUARDIAN_ROLE');
    emit RoleLabel(RESCUER_ROLE, 'RESCUER_ROLE');

    // Guardians can cancel scheduled operations of operators and rescuers
    _setRoleGuardian(OPERATOR_ROLE, GUARDIAN_ROLE);
    _setRoleGuardian(RESCUER_ROLE, GUARDIAN_ROLE);

    // Guardians can close targets immediately
    _setTargetFunctionRole(address(this), IKSAccessManager.closeTarget.selector, GUARDIAN_ROLE);

    _grantRoles(OPERATOR_ROLE, initialOperators);
    _grantRoles(GUARDIAN_ROLE, initialGuardians);
    _grantRoles(RESCUER_ROLE, initialRescuers);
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

  /// @inheritdoc IKSAccessManager
  function closeTarget(address target) public virtual onlyAuthorized {
    require(target != address(this), KSAccessManagerCannotCloseSelf());
    _setTargetClosed(target, true);
  }

  /// @dev Grants `roleId` to `accounts`, active immediately and without execution delay
  function _grantRoles(uint64 roleId, address[] memory accounts) internal {
    for (uint256 i = 0; i < accounts.length; i++) {
      _grantRole(roleId, accounts[i], 0, 0);
    }
  }
}
