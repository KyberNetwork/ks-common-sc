// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import './Base.s.sol';
import 'src/KSAccessRegistry.sol';

import 'openzeppelin-contracts/contracts/utils/math/SafeCast.sol';

contract DeployAccessRegistryScript is BaseScript {
  using SafeCast for uint256;

  string salt = '';

  function run() public {
    if (bytes(salt).length == 0) {
      revert('salt is required');
    }
    salt = string.concat('KSAccessRegistry_', salt);

    address initialAdmin = _readAddress('admin');
    uint32 initialExpiration = _readUint('expiration').toUint32();
    uint32 initialMinSetback = _readUint('min-setback').toUint32();
    address[] memory initialGuardians = _readAddressArray('guardians');

    vm.startBroadcast();
    (address accessRegistry,) = _create3Deploy(
      keccak256(abi.encodePacked(salt)),
      abi.encodePacked(
        type(KSAccessRegistry).creationCode,
        abi.encode(initialAdmin, initialExpiration, initialMinSetback, initialGuardians)
      )
    );
    vm.stopBroadcast();

    _writeAddress('access-registry', accessRegistry);

    emit DeployContract('KSAccessRegistry', accessRegistry);
  }
}
