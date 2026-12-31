// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import './Base.s.sol';
import 'src/KSNamespacedState.sol';

contract DeployNamespacedStateScript is BaseScript {
  string salt = '';

  function run() public {
    if (bytes(salt).length == 0) {
      revert('salt is required');
    }
    salt = string.concat('KSNamespacedState_', salt);

    address initialOwner = _readAddress('admin');

    vm.startBroadcast();
    (address namespacedState,) = _create3Deploy(
      keccak256(abi.encodePacked(salt)),
      abi.encodePacked(type(KSNamespacedState).creationCode, abi.encode(initialOwner))
    );
    vm.stopBroadcast();

    _writeAddress('namespaced-state', namespacedState);

    emit DeployContract('KSNamespacedState', namespacedState);
  }
}
