// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSAccessRegistry} from 'src/KSAccessRegistry.sol';
import {KSGenericForwarder} from 'src/KSGenericForwarder.sol';
import {ICommon} from 'src/interfaces/ICommon.sol';
import {IKSAccessRegistry} from 'src/interfaces/IKSAccessRegistry.sol';
import {KSState} from 'src/libraries/KSState.sol';

contract StatefulMock {
  using KSState for IKSAccessRegistry;
  using KSState for bytes32;

  bytes32 constant FEE_SLOT = keccak256('ks.mock.fee');
  bytes32 constant TREASURY_SLOT = keccak256('ks.mock.treasury');
  bytes32 constant WHITELIST_SLOT = keccak256('ks.mock.whitelist');

  IKSAccessRegistry immutable STORE;
  uint64 immutable ROLE;

  constructor(IKSAccessRegistry store, uint64 roleId) {
    STORE = store;
    ROLE = roleId;
  }

  function setFee(uint256 fee_) external {
    STORE.writeUint256(ROLE, FEE_SLOT, fee_);
  }

  function setTreasury(address treasury_) external {
    STORE.writeAddress(ROLE, TREASURY_SLOT, treasury_);
  }

  function setWhitelisted(address account, bool whitelisted) external {
    STORE.writeBool(ROLE, WHITELIST_SLOT.deriveSlot(account), whitelisted);
  }

  function fee() external view returns (uint256) {
    return STORE.readUint256(ROLE, FEE_SLOT);
  }

  function treasury() external view returns (address) {
    return STORE.readAddress(ROLE, TREASURY_SLOT);
  }

  function isWhitelisted(address account) external view returns (bool) {
    return STORE.readBool(ROLE, WHITELIST_SLOT.deriveSlot(account));
  }
}

contract KSStateTest is Test {
  KSAccessRegistry registry;
  StatefulMock v1;
  StatefulMock v2;

  address admin = makeAddr('admin');
  address guardian = makeAddr('guardian');
  address writer = makeAddr('writer');

  uint64 constant STATE_ROLE = 1000;
  uint64 constant OTHER_STATE_ROLE = 1001;
  bytes32 constant SLOT = keccak256('slot');

  function setUp() public {
    address[] memory guardians = new address[](1);
    guardians[0] = guardian;
    registry = new KSAccessRegistry(admin, 3 days, 1 days, guardians);
    v1 = new StatefulMock(registry, STATE_ROLE);
    v2 = new StatefulMock(registry, STATE_ROLE);

    _grant(STATE_ROLE, address(v1), 0);
    _grant(STATE_ROLE, writer, 0);
  }

  // ==================== setState ====================

  function test_setState(bytes32 slot, bytes32 value) public {
    vm.expectEmit(address(registry));
    emit IKSAccessRegistry.StateUpdated(STATE_ROLE, slot, value);
    vm.prank(writer);
    registry.setState(STATE_ROLE, slot, value);

    assertEq(registry.getState(STATE_ROLE, slot), value);
    // States of other roles are isolated
    assertEq(registry.getState(OTHER_STATE_ROLE, slot), 0);
  }

  function test_setState_revertsUnauthorized(address caller) public {
    vm.assume(caller != writer && caller != address(v1));
    _expectUnauthorized(caller, STATE_ROLE);
    vm.prank(caller);
    registry.setState(STATE_ROLE, SLOT, bytes32(uint256(1)));
  }

  function test_setState_revertsOtherRole() public {
    _expectUnauthorized(writer, OTHER_STATE_ROLE);
    vm.prank(writer);
    registry.setState(OTHER_STATE_ROLE, SLOT, bytes32(uint256(1)));
  }

  function test_setState_revertsPublicRole() public {
    uint64 publicRole = registry.PUBLIC_ROLE();
    _expectUnauthorized(writer, publicRole);
    vm.prank(writer);
    registry.setState(publicRole, SLOT, bytes32(uint256(1)));
  }

  function test_setState_revertsExecutionDelay() public {
    address slowWriter = makeAddr('slowWriter');
    _grant(STATE_ROLE, slowWriter, 1 days);

    _expectUnauthorized(slowWriter, STATE_ROLE);
    vm.prank(slowWriter);
    registry.setState(STATE_ROLE, SLOT, bytes32(uint256(1)));
  }

  function test_setState_respectsGrantDelay() public {
    vm.prank(admin);
    registry.setGrantDelay(STATE_ROLE, 2 days);
    skip(registry.minSetback());
    _grant(STATE_ROLE, address(v2), 0);

    skip(2 days - 1);
    _expectUnauthorized(address(v2), STATE_ROLE);
    v2.setFee(1);

    skip(1);
    v2.setFee(1);
    assertEq(v2.fee(), 1);
  }

  function test_setState_worksWhenTargetClosed() public {
    vm.prank(guardian);
    registry.setTargetClosed(address(v1), true);

    v1.setFee(1);
    assertEq(v1.fee(), 1);
  }

  // ==================== batch ====================

  function test_setStates(bytes32[] memory values) public {
    bytes32[] memory slots = new bytes32[](values.length);
    for (uint256 i = 0; i < values.length; i++) {
      slots[i] = bytes32(i);
      vm.expectEmit(address(registry));
      emit IKSAccessRegistry.StateUpdated(STATE_ROLE, slots[i], values[i]);
    }

    vm.prank(writer);
    registry.setStates(STATE_ROLE, slots, values);
    assertEq(registry.getStates(STATE_ROLE, slots), values);
  }

  function test_setStates_revertsUnauthorized() public {
    _expectUnauthorized(address(this), STATE_ROLE);
    registry.setStates(STATE_ROLE, new bytes32[](1), new bytes32[](1));
  }

  function test_setStates_revertsMismatchedLengths() public {
    vm.expectRevert(ICommon.MismatchedArrayLengths.selector);
    vm.prank(writer);
    registry.setStates(STATE_ROLE, new bytes32[](1), new bytes32[](2));
  }

  // ==================== usage ====================

  function test_library(uint256 fee, address treasury, address account, address other) public {
    vm.assume(account != other);

    v1.setFee(fee);
    v1.setTreasury(treasury);
    v1.setWhitelisted(account, true);

    assertEq(v1.fee(), fee);
    assertEq(v1.treasury(), treasury);
    assertTrue(v1.isWhitelisted(account));
    assertFalse(v1.isWhitelisted(other));

    v1.setWhitelisted(account, false);
    assertFalse(v1.isWhitelisted(account));
  }

  function test_library_deriveSlot(address key) public pure {
    assertEq(
      KSState.deriveSlot(SLOT, key), KSState.deriveSlot(SLOT, bytes32(uint256(uint160(key))))
    );
  }

  function test_stateOutlivesContract() public {
    v1.setFee(42);

    _grant(STATE_ROLE, address(v2), 0);
    vm.prank(admin);
    registry.revokeRole(STATE_ROLE, address(v1));

    assertEq(v2.fee(), 42);
    v2.setFee(43);
    assertEq(v2.fee(), 43);

    _expectUnauthorized(address(v1), STATE_ROLE);
    v1.setFee(44);
  }

  /// @dev Documents why the role must not be granted to contracts performing arbitrary calls
  function test_arbitraryCallerExposesState() public {
    KSGenericForwarder forwarder = new KSGenericForwarder();
    _grant(STATE_ROLE, address(forwarder), 0);

    vm.prank(makeAddr('attacker'));
    forwarder.forward(
      address(registry),
      abi.encodeCall(IKSAccessRegistry.setState, (STATE_ROLE, SLOT, bytes32(uint256(666))))
    );
    assertEq(uint256(registry.getState(STATE_ROLE, SLOT)), 666);
  }

  // ==================== helpers ====================

  function _grant(uint64 roleId, address account, uint32 executionDelay) internal {
    vm.prank(admin);
    registry.grantRole(roleId, account, executionDelay);
  }

  function _expectUnauthorized(address account, uint64 roleId) internal {
    vm.expectRevert(
      abi.encodeWithSelector(
        IKSAccessRegistry.KSAccessRegistryUnauthorizedWriter.selector, account, roleId
      )
    );
  }
}
