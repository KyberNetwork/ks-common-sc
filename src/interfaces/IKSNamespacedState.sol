// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/// @title IKSNamespacedState
/// @notice External state store for KyberSwap contracts, split into namespaces
/// @dev By convention, a namespace is keccak256('<ContractName>.<storageName>'), e.g.
/// keccak256('Executor.signer') or keccak256('Executor.pause'). The store does not enforce it.
interface IKSNamespacedState {
  /// @notice What an account can write in a namespace
  /// @dev SET is for non-zero values, e.g. add signers, and CLEAR for zero, e.g. remove signers
  enum Permission {
    NONE,
    SET,
    CLEAR,
    SET_AND_CLEAR
  }

  /// @notice Thrown when an account has no access to do so in a namespace
  error NamespaceUnauthorizedAccount(bytes32 namespace, address account);

  /// @notice Thrown when the owner tries to renounce its ownership
  error RenounceOwnershipDisabled();

  /// @notice Emitted when an admin of a namespace is added or removed
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  /// @param enabled Whether the account is now an admin
  event NamespaceAdminUpdated(bytes32 indexed namespace, address indexed account, bool enabled);

  /// @notice Emitted when the permission of an account in a namespace is set
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  /// @param permission The new permission
  event PermissionUpdated(
    bytes32 indexed namespace, address indexed account, Permission permission
  );

  /// @notice Emitted when a value is written
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param key The key written to
  /// @param value The new value
  event StateUpdated(bytes32 indexed namespace, bytes32 indexed key, bytes32 value);

  /// @notice Add or remove an admin of a namespace, who can write any value and set permissions in it
  /// @dev Restricted to the owner. Removing an admin keeps the permissions it gave, and its own
  /// if it was also given one, see {revokeAccess}.
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  /// @param enabled True to add, false to remove
  function setNamespaceAdmin(bytes32 namespace, address account, bool enabled) external;

  /// @notice Whether an account is an admin of a namespace
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  function isNamespaceAdmin(bytes32 namespace, address account) external view returns (bool);

  /// @notice Set what an account can write in a namespace, replacing its previous permission
  /// @dev Restricted to the admins of the namespace and to the owner
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  /// @param permission The new permission, NONE to remove it
  function setPermission(bytes32 namespace, address account, Permission permission) external;

  /// @notice Remove all the access of an account to a namespace, both as an admin and its permission
  /// @dev Restricted to the owner. The permissions that the account gave to others are kept.
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  function revokeAccess(bytes32 namespace, address account) external;

  /// @notice What an account can write in a namespace, regardless of it being an admin
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param account The account
  function permissionOf(bytes32 namespace, address account) external view returns (Permission);

  /// @notice Write a value
  /// @dev Restricted to the accounts whose permission allows `value`, to the admins of the namespace
  /// and to the owner.
  /// WARNING: Never give a permission to a contract that can be made to perform arbitrary calls
  /// (e.g. a forwarder or a router), since anyone could then write to the state through it.
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param key The key to write to, e.g. an account or the name of a variable
  /// @param value The value to write
  function setState(bytes32 namespace, bytes32 key, bytes32 value) external;

  /// @notice Batch version of {setState}
  /// @dev Reverts unless the caller can write every value: mixing zero and non-zero values takes
  /// SET_AND_CLEAR or an admin
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param keys The keys to write to
  /// @param values The values to write
  function setStates(bytes32 namespace, bytes32[] calldata keys, bytes32[] calldata values) external;

  /// @notice Read a value
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param key The key to read from
  /// @return The value, zero if it was never written
  function getState(bytes32 namespace, bytes32 key) external view returns (bytes32);

  /// @notice Batch version of {getState}
  /// @param namespace A group of values, e.g. keccak256('Executor.signer')
  /// @param keys The keys to read from
  /// @return values The values, in the same order as `keys`
  function getStates(bytes32 namespace, bytes32[] calldata keys)
    external
    view
    returns (bytes32[] memory values);
}
