// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSNamespacedState} from 'src/KSNamespacedState.sol';
import {NamespacedBase} from 'src/base/NamespacedBase.sol';
import {NamespacedPausable} from 'src/base/NamespacedPausable.sol';
import {IKSNamespacedState} from 'src/interfaces/IKSNamespacedState.sol';
import {KSNamespacedPauseLib} from 'src/libraries/KSNamespacedPauseLib.sol';

string constant NAME = 'Mock';

contract PausableMock is NamespacedPausable {
  constructor(IKSNamespacedState store) NamespacedBase(store) NamespacedPausable(NAME) {}

  function run() external view whenNotPaused {}
}

contract KSNamespacedPauseLibTest is Test {
  using KSNamespacedPauseLib for IKSNamespacedState;

  IKSNamespacedState store;
  PausableMock mock;
  bytes32 namespace;

  address owner = makeAddr('owner');
  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');

  function setUp() public {
    store = new KSNamespacedState(owner);
    mock = new PausableMock(store);
    namespace = mock.PAUSE_NAMESPACE();

    vm.prank(owner);
    store.setNamespaceAdmin(namespace, admin, true);
    vm.prank(admin);
    store.setGuardian(NAME, guardian, true);
  }

  function test_guardianPauses_adminUnpauses() public {
    mock.run();

    vm.prank(guardian);
    store.pause(NAME);
    assertTrue(mock.paused());
    assertTrue(store.isPaused(NAME));
    vm.expectRevert(NamespacedPausable.EnforcedPause.selector);
    mock.run();

    _expectUnauthorized(guardian);
    this.unpauseAs(guardian);
    assertTrue(mock.paused());

    vm.prank(admin);
    store.unpause(NAME);
    assertFalse(mock.paused());
    mock.run();
  }

  function test_setGuardian_remove() public {
    vm.prank(admin);
    store.setGuardian(NAME, guardian, false);

    _expectUnauthorized(guardian);
    this.pauseAs(guardian);
    assertFalse(mock.paused());
  }

  function test_setGuardian_revertsNotAdmin() public {
    _expectUnauthorized(guardian);
    this.setGuardianAs(guardian, makeAddr('other'));
  }

  // External, so that `vm.expectRevert` applies to the whole call

  function pauseAs(address account) external {
    vm.prank(account);
    store.pause(NAME);
  }

  function unpauseAs(address account) external {
    vm.prank(account);
    store.unpause(NAME);
  }

  function setGuardianAs(address account, address newGuardian) external {
    vm.prank(account);
    store.setGuardian(NAME, newGuardian, true);
  }

  function _expectUnauthorized(address account) internal {
    vm.expectRevert(
      abi.encodeWithSelector(
        IKSNamespacedState.NamespaceUnauthorizedAccount.selector, namespace, account
      )
    );
  }
}
