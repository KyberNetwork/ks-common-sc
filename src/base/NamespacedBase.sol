// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';
import {KSNamespacedStateLib} from '../libraries/KSNamespacedStateLib.sol';

/**
 * @title NamespacedBase
 * @notice Base of the contracts that keep all their state in `KSNamespacedState`.
 * @dev Only reads `STORE`, so it must not be given any access there. The names of its
 * namespaces start with the name of the contract, since every contract shares the store. In the
 * namespace of a list, such as the rescuers, the key is the account and a non-zero value lists it.
 */
abstract contract NamespacedBase {
  using KSNamespacedStateLib for IKSNamespacedState;
  using KSNamespacedStateLib for address;

  /// @notice Thrown when an account is not in the list of `namespace`, e.g. the rescuers.
  error UnauthorizedAccount(bytes32 namespace, address account);

  /// @notice The store of the contract's state.
  IKSNamespacedState public immutable STORE;

  /// @param store The store of the contract's state.
  constructor(IKSNamespacedState store) {
    STORE = store;
  }

  /// @dev Reverts with `UnauthorizedAccount` unless `account` is in the list of `namespace`.
  function _checkAuthorized(bytes32 namespace, address account) internal view {
    if (!STORE.readBool(namespace, account.toKey())) {
      revert UnauthorizedAccount(namespace, account);
    }
  }
}
