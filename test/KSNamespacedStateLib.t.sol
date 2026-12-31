// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import 'forge-std/Test.sol';

import {KSGenericForwarder} from 'src/KSGenericForwarder.sol';
import {KSNamespacedState} from 'src/KSNamespacedState.sol';
import {IKSNamespacedState} from 'src/interfaces/IKSNamespacedState.sol';
import {KSNamespacedStateLib} from 'src/libraries/KSNamespacedStateLib.sol';

contract StatefulMock {
  using KSNamespacedStateLib for IKSNamespacedState;
  using KSNamespacedStateLib for bytes32;

  bytes32 constant FEE_KEY = keccak256('ks.mock.fee');
  bytes32 constant TREASURY_KEY = keccak256('ks.mock.treasury');
  bytes32 constant WHITELIST_KEY = keccak256('ks.mock.whitelist');

  IKSNamespacedState immutable STORE;
  bytes32 immutable NAMESPACE;

  constructor(IKSNamespacedState store, bytes32 namespace) {
    STORE = store;
    NAMESPACE = namespace;
  }

  function setFee(uint256 fee_) external {
    STORE.writeUint256(NAMESPACE, FEE_KEY, fee_);
  }

  function setTreasury(address treasury_) external {
    STORE.writeAddress(NAMESPACE, TREASURY_KEY, treasury_);
  }

  function setWhitelisted(address account, bool whitelisted) external {
    STORE.writeBool(NAMESPACE, WHITELIST_KEY.deriveKey(account), whitelisted);
  }

  function fee() external view returns (uint256) {
    return STORE.readUint256(NAMESPACE, FEE_KEY);
  }

  function treasury() external view returns (address) {
    return STORE.readAddress(NAMESPACE, TREASURY_KEY);
  }

  function isWhitelisted(address account) external view returns (bool) {
    return STORE.readBool(NAMESPACE, WHITELIST_KEY.deriveKey(account));
  }
}

/// @dev Access to the store itself is covered by the tests of {KSNamespacedState}
contract KSNamespacedStateLibTest is Test {
  KSNamespacedState store;
  StatefulMock v1;
  StatefulMock v2;

  address owner = makeAddr('owner');

  bytes32 constant NAMESPACE = keccak256('ks.mock');
  bytes32 constant KEY = keccak256('key');

  function setUp() public {
    store = new KSNamespacedState(owner);
    v1 = new StatefulMock(store, NAMESPACE);
    v2 = new StatefulMock(store, NAMESPACE);
    _allow(address(v1));
  }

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

  function test_library_deriveKey(address key) public pure {
    assertEq(
      KSNamespacedStateLib.deriveKey(KEY, key),
      KSNamespacedStateLib.deriveKey(KEY, KSNamespacedStateLib.toKey(key))
    );
  }

  function test_stateOutlivesContract() public {
    v1.setFee(42);

    _allow(address(v2));
    vm.prank(owner);
    store.revokeAccess(NAMESPACE, address(v1));

    assertEq(v2.fee(), 42);
    v2.setFee(43);
    assertEq(v2.fee(), 43);

    vm.expectRevert(
      abi.encodeWithSelector(
        IKSNamespacedState.NamespaceUnauthorizedAccount.selector, NAMESPACE, address(v1)
      )
    );
    v1.setFee(44);
  }

  /// @dev Documents why permissions must not be given to contracts performing arbitrary calls
  function test_arbitraryCallerExposesState() public {
    KSGenericForwarder forwarder = new KSGenericForwarder();
    _allow(address(forwarder));

    vm.prank(makeAddr('attacker'));
    forwarder.forward(
      address(store),
      abi.encodeCall(IKSNamespacedState.setState, (NAMESPACE, KEY, bytes32(uint256(666))))
    );
    assertEq(uint256(store.getState(NAMESPACE, KEY)), 666);
  }

  function _allow(address account) internal {
    vm.prank(owner);
    store.setPermission(NAMESPACE, account, IKSNamespacedState.Permission.SET_AND_CLEAR);
  }
}
