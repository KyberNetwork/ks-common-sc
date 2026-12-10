// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import './Base.s.sol';
import 'src/KSAccessManager.sol';

import 'openzeppelin-contracts/contracts/utils/math/SafeCast.sol';

contract DeployAccessManagerScript is BaseScript {
  using SafeCast for uint256;

  string salt = '';

  function run() public {
    if (bytes(salt).length == 0) {
      revert('salt is required');
    }
    salt = string.concat('KSAccessManager_', salt);

    address initialAdmin = _readAddress('admin');
    uint32 initialExpiration = _readUint('expiration').toUint32();
    uint32 initialMinSetback = _readUint('min-setback').toUint32();
    address[] memory initialOperators = _readAddressArray('operators');
    address[] memory initialGuardians = _readAddressArray('guardians');
    address[] memory initialRescuers = _readAddressArray('rescuers');

    vm.startBroadcast();
    address accessManager = _create3Deploy(
      keccak256(abi.encodePacked(salt)),
      abi.encodePacked(
        type(KSAccessManager).creationCode,
        abi.encode(
          initialAdmin,
          initialExpiration,
          initialMinSetback,
          initialOperators,
          initialGuardians,
          initialRescuers
        )
      )
    );
    vm.stopBroadcast();

    _writeAddress('access-manager', accessManager);

    emit DeployContract('KSAccessManager', accessManager);
  }
}
