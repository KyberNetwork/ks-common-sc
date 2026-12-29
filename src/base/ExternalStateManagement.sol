// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IKSNamespacedState} from '../interfaces/IKSNamespacedState.sol';
import {IManagementRescuable} from '../interfaces/IManagementRescuable.sol';
import {KSPause} from '../libraries/KSPause.sol';
import {KSState} from '../libraries/KSState.sol';
import {TokenHelper} from '../libraries/token/TokenHelper.sol';
import {Common} from './Common.sol';

import {IERC1155} from 'openzeppelin-contracts/contracts/token/ERC1155/IERC1155.sol';
import {IERC721} from 'openzeppelin-contracts/contracts/token/ERC721/IERC721.sol';

/**
 * @title ExternalStateManagement
 * @notice Pause check, account lists and rescue for a contract that keeps all its state in
 * `KSNamespacedState`.
 * @dev Only reads `STORE`, so it must not be given any access there. The names of its
 * namespaces start with the name of the contract, since every contract shares the store. In the
 * namespace of a list, such as the rescuers, the key is the account and a non-zero value lists it.
 */
abstract contract ExternalStateManagement is IManagementRescuable, Common {
  using KSPause for IKSNamespacedState;
  using KSState for IKSNamespacedState;
  using KSState for address;
  using TokenHelper for address;

  /// @notice Thrown when the contract is paused.
  error EnforcedPause();

  /// @notice Thrown when an account is not in the list of `namespace`, e.g. the rescuers.
  error UnauthorizedAccount(bytes32 namespace, address account);

  /// @notice The key of the paused flag in `PAUSE_NAMESPACE`.
  bytes32 public constant PAUSED_KEY = KSPause.PAUSED_KEY;

  /// @notice The store of the contract's state.
  IKSNamespacedState public immutable STORE;

  /// @notice The namespace of the paused flag. `SET` allows to pause, and `CLEAR` to unpause.
  /// @dev Holds nothing else, since a permission covers every key of its namespace.
  bytes32 public immutable PAUSE_NAMESPACE;

  /// @notice The namespace of the accounts that can rescue tokens.
  bytes32 public immutable RESCUER_NAMESPACE;

  /**
   * @param store The store of the contract's state.
   * @param name The name of the contract, shared by its versions.
   */
  constructor(IKSNamespacedState store, string memory name) {
    STORE = store;
    PAUSE_NAMESPACE = keccak256(bytes(string.concat(name, '.pause')));
    RESCUER_NAMESPACE = keccak256(bytes(string.concat(name, '.rescuer')));
  }

  /// @notice Reverts when the contract is paused.
  modifier whenNotPaused() {
    if (paused()) revert EnforcedPause();
    _;
  }

  /// @notice Reverts unless the caller is a rescuer.
  modifier onlyRescuer() {
    _checkAuthorized(RESCUER_NAMESPACE, msg.sender);
    _;
  }

  /**
   * @notice Whether the contract is paused.
   * @return Whether the contract is paused.
   */
  function paused() public view returns (bool) {
    return STORE.isPaused(PAUSE_NAMESPACE);
  }

  /// @inheritdoc IManagementRescuable
  function rescueERC20s(address[] calldata tokens, uint256[] memory amounts, address recipient)
    external
    onlyRescuer
    checkAddress(recipient)
    checkLengths(tokens.length, amounts.length)
  {
    for (uint256 i = 0; i < tokens.length; i++) {
      if (amounts[i] == 0) amounts[i] = tokens[i].selfBalance();
      tokens[i].safeTransfer(recipient, amounts[i]);
    }

    emit RescueERC20s(tokens, amounts, recipient);
  }

  /// @inheritdoc IManagementRescuable
  function rescueERC721s(IERC721[] calldata tokens, uint256[] calldata tokenIds, address recipient)
    external
    onlyRescuer
    checkAddress(recipient)
    checkLengths(tokens.length, tokenIds.length)
  {
    for (uint256 i = 0; i < tokens.length; i++) {
      tokens[i].safeTransferFrom(address(this), recipient, tokenIds[i]);
    }

    emit RescueERC721s(tokens, tokenIds, recipient);
  }

  /// @inheritdoc IManagementRescuable
  function rescueERC1155s(
    IERC1155[] calldata tokens,
    uint256[] calldata tokenIds,
    uint256[] calldata amounts,
    bytes[] calldata datas,
    address recipient
  )
    external
    onlyRescuer
    checkAddress(recipient)
    checkLengths(tokens.length, tokenIds.length)
    checkLengths(tokens.length, amounts.length)
    checkLengths(tokens.length, datas.length)
  {
    for (uint256 i = 0; i < tokens.length; i++) {
      uint256 amount = amounts[i];
      if (amount == 0) amount = tokens[i].balanceOf(address(this), tokenIds[i]);
      tokens[i].safeTransferFrom(address(this), recipient, tokenIds[i], amount, datas[i]);
    }

    emit RescueERC1155s(tokens, tokenIds, amounts, recipient);
  }

  /// @dev Reverts with `UnauthorizedAccount` unless `account` is in the list of `namespace`.
  function _checkAuthorized(bytes32 namespace, address account) internal view {
    if (!STORE.readBool(namespace, account.toKey())) {
      revert UnauthorizedAccount(namespace, account);
    }
  }
}
