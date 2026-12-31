// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IManagementRescuable} from '../interfaces/IManagementRescuable.sol';
import {TokenHelper} from '../libraries/token/TokenHelper.sol';
import {Common} from './Common.sol';
import {NamespacedBase} from './NamespacedBase.sol';

import {IERC1155} from 'openzeppelin-contracts/contracts/token/ERC1155/IERC1155.sol';
import {IERC721} from 'openzeppelin-contracts/contracts/token/ERC721/IERC721.sol';

/**
 * @title NamespacedRescuable
 * @notice Rescue for a contract that keeps all its state in `KSNamespacedState`.
 */
abstract contract NamespacedRescuable is NamespacedBase, IManagementRescuable, Common {
  using TokenHelper for address;

  /// @notice The namespace of the accounts that can rescue tokens.
  bytes32 public immutable RESCUER_NAMESPACE;

  /// @param name The name of the contract, shared by its versions.
  constructor(string memory name) {
    RESCUER_NAMESPACE = keccak256(bytes(string.concat(name, '.rescuer')));
  }

  /// @notice Reverts unless the caller is a rescuer.
  modifier onlyRescuer() {
    _checkAuthorized(RESCUER_NAMESPACE, msg.sender);
    _;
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
}
