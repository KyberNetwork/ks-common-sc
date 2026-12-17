// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import './Base.s.sol';
import 'src/KSStateManager.sol';

contract DeployStateManagerScript is BaseScript {
  string salt = '';

  function run() public {
    if (bytes(salt).length == 0) {
      revert('salt is required');
    }
    salt = string.concat('KSStateManager_', salt);

    address initialAdmin = _readAddress('admin');

    vm.startBroadcast();
    (address stateManager,) = _create3Deploy(
      keccak256(abi.encodePacked(salt)),
      abi.encodePacked(type(KSStateManager).creationCode, abi.encode(initialAdmin))
    );
    vm.stopBroadcast();

    _writeAddress('state-manager', stateManager);

    emit DeployContract('KSStateManager', stateManager);
  }
}
