// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import './Base.s.sol';
import 'src/KSExternalState.sol';

contract DeployExternalStateScript is BaseScript {
  string salt = '';

  function run() public {
    if (bytes(salt).length == 0) {
      revert('salt is required');
    }
    salt = string.concat('KSExternalState_', salt);

    address initialAdmin = _readAddress('admin');

    vm.startBroadcast();
    (address externalState,) = _create3Deploy(
      keccak256(abi.encodePacked(salt)),
      abi.encodePacked(type(KSExternalState).creationCode, abi.encode(initialAdmin))
    );
    vm.stopBroadcast();

    _writeAddress('external-state', externalState);

    emit DeployContract('KSExternalState', externalState);
  }
}
