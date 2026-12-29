// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSNamespacedState} from 'src/KSNamespacedState.sol';
import {ExternalStateManagement} from 'src/base/ExternalStateManagement.sol';
import {IKSNamespacedState} from 'src/interfaces/IKSNamespacedState.sol';
import {KSPause} from 'src/libraries/KSPause.sol';

contract PausableMock is ExternalStateManagement {
  constructor(IKSNamespacedState store) ExternalStateManagement(store, 'Mock') {}

  function run() external view whenNotPaused {}
}

contract KSPauseTest is Test {
  using KSPause for IKSNamespacedState;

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
    store.setGuardian(namespace, guardian, true);
  }

  function test_guardianPauses_adminUnpauses() public {
    mock.run();

    vm.prank(guardian);
    store.pause(namespace);
    assertTrue(mock.paused());
    vm.expectRevert(ExternalStateManagement.EnforcedPause.selector);
    mock.run();

    _expectUnauthorized(guardian);
    this.unpauseAs(guardian);
    assertTrue(mock.paused());

    vm.prank(admin);
    store.unpause(namespace);
    assertFalse(mock.paused());
    mock.run();
  }

  function test_setGuardian_remove() public {
    vm.prank(admin);
    store.setGuardian(namespace, guardian, false);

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
    store.pause(namespace);
  }

  function unpauseAs(address account) external {
    vm.prank(account);
    store.unpause(namespace);
  }

  function setGuardianAs(address account, address newGuardian) external {
    vm.prank(account);
    store.setGuardian(namespace, newGuardian, true);
  }

  function _expectUnauthorized(address account) internal {
    vm.expectRevert(
      abi.encodeWithSelector(
        IKSNamespacedState.NamespaceUnauthorizedAccount.selector, namespace, account
      )
    );
  }
}
