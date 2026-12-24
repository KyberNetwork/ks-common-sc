// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSExternalState} from 'src/KSExternalState.sol';
import {KSGenericForwarder} from 'src/KSGenericForwarder.sol';
import {ICommon} from 'src/interfaces/ICommon.sol';
import {IKSExternalState} from 'src/interfaces/IKSExternalState.sol';
import {IManagementBase} from 'src/interfaces/IManagementBase.sol';
import {KSState} from 'src/libraries/KSState.sol';

contract StatefulMock {
  using KSState for IKSExternalState;
  using KSState for bytes32;

  bytes32 constant FEE_KEY = keccak256('ks.mock.fee');
  bytes32 constant TREASURY_KEY = keccak256('ks.mock.treasury');
  bytes32 constant WHITELIST_KEY = keccak256('ks.mock.whitelist');

  IKSExternalState immutable STORE;
  bytes32 immutable CONTRACT_TYPE;

  constructor(IKSExternalState store, bytes32 contractType) {
    STORE = store;
    CONTRACT_TYPE = contractType;
  }

  function setFee(uint256 fee_) external {
    STORE.writeUint256(CONTRACT_TYPE, FEE_KEY, fee_);
  }

  function setTreasury(address treasury_) external {
    STORE.writeAddress(CONTRACT_TYPE, TREASURY_KEY, treasury_);
  }

  function setWhitelisted(address account, bool whitelisted) external {
    STORE.writeBool(CONTRACT_TYPE, WHITELIST_KEY.deriveKey(account), whitelisted);
  }

  function fee() external view returns (uint256) {
    return STORE.readUint256(CONTRACT_TYPE, FEE_KEY);
  }

  function treasury() external view returns (address) {
    return STORE.readAddress(CONTRACT_TYPE, TREASURY_KEY);
  }

  function isWhitelisted(address account) external view returns (bool) {
    return STORE.readBool(CONTRACT_TYPE, WHITELIST_KEY.deriveKey(account));
  }
}

contract KSStateTest is Test {
  KSExternalState store;
  StatefulMock v1;
  StatefulMock v2;

  address admin = makeAddr('admin');
  address writer = makeAddr('writer');

  bytes32 constant CONTRACT_TYPE = keccak256('ks.mock');
  bytes32 constant OTHER_TYPE = keccak256('ks.other');
  bytes32 constant WRITER_ROLE = keccak256('ks.mock.WRITER_ROLE');
  bytes32 constant KEY = keccak256('key');

  function setUp() public {
    store = new KSExternalState(admin);
    v1 = new StatefulMock(store, CONTRACT_TYPE);
    v2 = new StatefulMock(store, CONTRACT_TYPE);

    vm.prank(admin);
    store.setStateWriter(CONTRACT_TYPE, KEY, WRITER_ROLE);
    _setWriter(keccak256('ks.mock.fee'));
    _setWriter(keccak256('ks.mock.treasury'));
    _grant(WRITER_ROLE, address(v1));
    _grant(WRITER_ROLE, writer);
  }

  // ==================== setState ====================

  function test_setState(bytes32 key, bytes32 value) public {
    _setWriter(key);
    vm.expectEmit(address(store));
    emit IKSExternalState.StateUpdated(CONTRACT_TYPE, key, value);
    vm.prank(writer);
    store.setState(CONTRACT_TYPE, key, value);

    assertEq(store.getState(CONTRACT_TYPE, key), value);
    // States of other contract types are isolated
    assertEq(store.getState(OTHER_TYPE, key), 0);
  }

  function test_setState_revertsUnauthorized(address caller) public {
    vm.assume(caller != writer && caller != admin && caller != address(v1));
    _expectUnauthorized(caller, WRITER_ROLE);
    vm.prank(caller);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
  }

  function test_setState_revertsOtherType() public {
    // the writer role is set for KEY in CONTRACT_TYPE only
    _expectUnauthorized(writer, 0);
    vm.prank(writer);
    store.setState(OTHER_TYPE, KEY, bytes32(uint256(1)));
  }

  function test_setState_byAdminOnAnyType(bytes32 contractType, bytes32 key, bytes32 value) public {
    vm.prank(admin);
    store.setState(contractType, key, value);
    assertEq(store.getState(contractType, key), value);
  }

  function test_setState_revertsAfterRevoke() public {
    vm.prank(admin);
    store.revokeRole(WRITER_ROLE, writer);

    _expectUnauthorized(writer, WRITER_ROLE);
    vm.prank(writer);
    store.setState(CONTRACT_TYPE, KEY, bytes32(uint256(1)));
  }

  // ==================== batch ====================

  function test_setStates(bytes32[] memory values) public {
    bytes32[] memory keys = new bytes32[](values.length);
    for (uint256 i = 0; i < values.length; i++) {
      keys[i] = bytes32(i);
      _setWriter(keys[i]);
    }
    for (uint256 i = 0; i < values.length; i++) {
      vm.expectEmit(address(store));
      emit IKSExternalState.StateUpdated(CONTRACT_TYPE, keys[i], values[i]);
    }

    vm.prank(writer);
    store.setStates(CONTRACT_TYPE, keys, values);
    assertEq(store.getStates(CONTRACT_TYPE, keys), values);
  }

  /// @dev One key that the caller cannot write to reverts the whole batch
  function test_setStates_revertsUnauthorized() public {
    bytes32[] memory keys = new bytes32[](2);
    keys[0] = KEY;
    keys[1] = keccak256('otherKey');

    _expectUnauthorized(writer, 0);
    vm.prank(writer);
    store.setStates(CONTRACT_TYPE, keys, new bytes32[](2));
  }

  function test_setStates_revertsMismatchedLengths() public {
    vm.expectRevert(ICommon.MismatchedArrayLengths.selector);
    vm.prank(writer);
    store.setStates(CONTRACT_TYPE, new bytes32[](1), new bytes32[](2));
  }

  // ==================== usage ====================

  function test_library(uint256 fee, address treasury, address account, address other) public {
    vm.assume(account != other);
    // an entry of a mapping is a key of its own
    _setWriter(KSState.deriveKey(keccak256('ks.mock.whitelist'), account));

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

  function test_library_deriveKey(address key) public pure {
    assertEq(KSState.deriveKey(KEY, key), KSState.deriveKey(KEY, bytes32(uint256(uint160(key)))));
  }

  function test_stateOutlivesContract() public {
    v1.setFee(42);

    _grant(WRITER_ROLE, address(v2));
    vm.prank(admin);
    store.revokeRole(WRITER_ROLE, address(v1));

    assertEq(v2.fee(), 42);
    v2.setFee(43);
    assertEq(v2.fee(), 43);

    _expectUnauthorized(address(v1), WRITER_ROLE);
    v1.setFee(44);
  }

  /// @dev Documents why the role must not be granted to contracts performing arbitrary calls
  function test_arbitraryCallerExposesState() public {
    KSGenericForwarder forwarder = new KSGenericForwarder();
    _grant(WRITER_ROLE, address(forwarder));

    vm.prank(makeAddr('attacker'));
    forwarder.forward(
      address(store),
      abi.encodeCall(IKSExternalState.setState, (CONTRACT_TYPE, KEY, bytes32(uint256(666))))
    );
    assertEq(uint256(store.getState(CONTRACT_TYPE, KEY)), 666);
  }

  // ==================== helpers ====================

  function _setWriter(bytes32 key) internal {
    vm.prank(admin);
    store.setStateWriter(CONTRACT_TYPE, key, WRITER_ROLE);
  }

  function _grant(bytes32 role, address account) internal {
    vm.prank(admin);
    store.grantRole(role, account);
  }

  function _expectUnauthorized(address account, bytes32 role) internal {
    bytes32[] memory neededRoles = new bytes32[](2);
    neededRoles[0] = role; // neededRoles[1] is the default admin role, i.e. zero
    vm.expectRevert(
      abi.encodeWithSelector(IManagementBase.UnauthorizedAccount.selector, account, neededRoles)
    );
  }
}
