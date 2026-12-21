// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSExternalState} from 'src/KSExternalState.sol';
import {KSRoles} from 'src/libraries/KSRoles.sol';

import {
  IAccessControlDefaultAdminRules
} from 'openzeppelin-contracts/contracts/access/extensions/IAccessControlDefaultAdminRules.sol';

/// @dev Role management itself is covered by the tests of {ManagementBase}
contract KSExternalStateTest is Test {
  KSExternalState store;

  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');
  address alice = makeAddr('alice');

  bytes32 constant ADMIN_ROLE = 0x00;
  bytes32 constant CONTRACT_TYPE = keccak256('ks.mock');
  bytes32 constant KEY = keccak256('key');

  function setUp() public {
    store = new KSExternalState(admin);
  }

  function test_constructor() public view {
    assertEq(store.defaultAdmin(), admin);
    assertEq(store.defaultAdminDelay(), 0);
  }

  function test_constructor_revertsZeroAdmin() public {
    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessControlDefaultAdminRules.AccessControlInvalidDefaultAdmin.selector, address(0)
      )
    );
    new KSExternalState(address(0));
  }

  function test_transferOwnership_movesStateAccess() public {
    vm.prank(admin);
    store.transferOwnership(alice);
    assertEq(store.defaultAdmin(), alice);

    vm.prank(admin);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));

    vm.prank(alice);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    assertEq(uint256(store.getState(CONTRACT_TYPE, KEY)), 1);
  }

  /// @dev Guardians set as revoker can cut a contract off from the state, but not write to it
  function test_guardianAsRevoker() public {
    vm.startPrank(admin);
    store.grantRole(CONTRACT_TYPE, alice);
    store.grantRole(KSRoles.GUARDIAN_ROLE, guardian);
    store.setRoleRevoker(CONTRACT_TYPE, KSRoles.GUARDIAN_ROLE);
    vm.stopPrank();

    vm.startPrank(guardian);
    store.revokeRole(CONTRACT_TYPE, alice);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    vm.stopPrank();

    vm.prank(alice);
    vm.expectRevert();
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
  }
}
