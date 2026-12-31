// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSNamespacedState} from 'src/KSNamespacedState.sol';
import {NamespacedBase} from 'src/base/NamespacedBase.sol';
import {NamespacedPausable} from 'src/base/NamespacedPausable.sol';
import {NamespacedRescuable} from 'src/base/NamespacedRescuable.sol';
import {IKSNamespacedState} from 'src/interfaces/IKSNamespacedState.sol';
import {KSNamespacedStateLib} from 'src/libraries/KSNamespacedStateLib.sol';

import {ERC20} from 'openzeppelin-contracts/contracts/token/ERC20/ERC20.sol';

/// @dev Inherits both, to check that they can be combined
contract RescuableMock is NamespacedPausable, NamespacedRescuable {
  constructor(IKSNamespacedState store)
    NamespacedBase(store)
    NamespacedPausable('Mock')
    NamespacedRescuable('Mock')
  {}
}

contract TokenMock is ERC20('Token', 'TKN') {
  constructor(address to) {
    _mint(to, 100);
  }
}

contract NamespacedRescuableTest is Test {
  using KSNamespacedStateLib for IKSNamespacedState;
  using KSNamespacedStateLib for address;

  IKSNamespacedState store;
  RescuableMock mock;
  TokenMock token;

  address owner = makeAddr('owner');
  address rescuer = makeAddr('rescuer');
  address recipient = makeAddr('recipient');

  function setUp() public {
    store = new KSNamespacedState(owner);
    mock = new RescuableMock(store);
    token = new TokenMock(address(mock));

    bytes32 namespace = mock.RESCUER_NAMESPACE();
    vm.prank(owner);
    store.writeBool(namespace, rescuer.toKey(), true);
  }

  function test_namespaces() public view {
    assertEq(mock.PAUSE_NAMESPACE(), keccak256('Mock.pause'));
    assertEq(mock.RESCUER_NAMESPACE(), keccak256('Mock.rescuer'));
  }

  function test_rescueERC20s() public {
    _rescue(rescuer, 30);
    assertEq(token.balanceOf(recipient), 30);

    // Zero rescues the whole balance
    _rescue(rescuer, 0);
    assertEq(token.balanceOf(recipient), 100);
  }

  function test_rescueERC20s_revertsNotRescuer() public {
    bytes memory error = abi.encodeWithSelector(
      NamespacedBase.UnauthorizedAccount.selector, mock.RESCUER_NAMESPACE(), owner
    );
    vm.expectRevert(error);
    _rescue(owner, 0);
  }

  function _rescue(address caller, uint256 amount) internal {
    address[] memory tokens = new address[](1);
    tokens[0] = address(token);
    uint256[] memory amounts = new uint256[](1);
    amounts[0] = amount;

    vm.prank(caller);
    mock.rescueERC20s(tokens, amounts, recipient);
  }
}
