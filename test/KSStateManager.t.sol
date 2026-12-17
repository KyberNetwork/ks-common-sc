// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSStateManager} from 'src/KSStateManager.sol';
import {KSRoles} from 'src/libraries/KSRoles.sol';

import {
  IAccessControlDefaultAdminRules
} from 'openzeppelin-contracts/contracts/access/extensions/IAccessControlDefaultAdminRules.sol';

/// @dev Role management itself is covered by the tests of {ManagementBase}
contract KSStateManagerTest is Test {
  KSStateManager manager;

  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');
  address alice = makeAddr('alice');

  bytes32 constant ADMIN_ROLE = 0x00;
  bytes32 constant CONTRACT_TYPE = keccak256('ks.mock');
  bytes32 constant KEY = keccak256('key');

  function setUp() public {
    manager = new KSStateManager(admin);
  }

  function test_constructor() public view {
    assertEq(manager.defaultAdmin(), admin);
    assertEq(manager.defaultAdminDelay(), 0);
  }

  function test_constructor_revertsZeroAdmin() public {
    vm.expectRevert(
      abi.encodeWithSelector(
        IAccessControlDefaultAdminRules.AccessControlInvalidDefaultAdmin.selector, address(0)
      )
    );
    new KSStateManager(address(0));
  }

  function test_transferOwnership_movesStateAccess() public {
    vm.prank(admin);
    manager.transferOwnership(alice);
    assertEq(manager.defaultAdmin(), alice);

    vm.prank(admin);
    vm.expectRevert();
    manager.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));

    vm.prank(alice);
    manager.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    assertEq(uint256(manager.getState(CONTRACT_TYPE, KEY)), 1);
  }

  /// @dev Guardians set as revoker can cut a contract off from the state, but not write to it
  function test_guardianAsRevoker() public {
    vm.startPrank(admin);
    manager.grantRole(CONTRACT_TYPE, alice);
    manager.grantRole(KSRoles.GUARDIAN_ROLE, guardian);
    manager.setRoleRevoker(CONTRACT_TYPE, KSRoles.GUARDIAN_ROLE);
    vm.stopPrank();

    vm.startPrank(guardian);
    manager.revokeRole(CONTRACT_TYPE, alice);
    vm.expectRevert();
    manager.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
    vm.stopPrank();

    vm.prank(alice);
    vm.expectRevert();
    manager.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
  }
}
