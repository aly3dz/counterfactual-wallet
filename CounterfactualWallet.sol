// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title CREATE2 address helper
/// @notice Computes deterministic contract addresses for the wallet factory.
library Create2Address {
    /// @notice Returns the CREATE2 address for a deployer, salt, and init code hash.
    /// @param deployer Address that executes CREATE2.
    /// @param salt User supplied salt.
    /// @param initCodeHash Keccak256 hash of the creation code plus constructor arguments.
    /// @return predicted Deterministic address.
    function compute(
        address deployer,
        bytes32 salt,
        bytes32 initCodeHash
    ) internal pure returns (address predicted) {
        predicted = address(
            uint160(
                uint256(
                    keccak256(
                        abi.encodePacked(bytes1(0xff), deployer, salt, initCodeHash)
                    )
                )
            )
        );
    }
}

/// @title Counterfactual wallet
/// @notice Minimal wallet deployed by the factory and controlled by one owner.
contract Wallet {
    /// @notice Owner allowed to execute calls from this wallet.
    address public immutable owner;

    /// @notice Factory that deployed this wallet.
    address public immutable factory;

    error CallFailed(bytes returnData);
    error EmptyBatch();
    error LengthMismatch();
    error NotOwner();
    error ZeroAddress();

    /// @notice Emitted after a successful single call.
    event Executed(address indexed target, uint256 value, bytes data);

    /// @notice Emitted after a successful batch call.
    event BatchExecuted(uint256 calls);

    /// @notice Creates a wallet for `owner_` deployed by `factory_`.
    /// @param owner_ Wallet owner.
    /// @param factory_ Factory address.
    constructor(address owner_, address factory_) {
        if (owner_ == address(0) || factory_ == address(0)) revert ZeroAddress();
        owner = owner_;
        factory = factory_;
    }

    /// @notice Accepts native value for the wallet.
    receive() external payable {}

    /// @notice Executes one call as the owner.
    /// @param target Destination contract or account.
    /// @param value Native value to send.
    /// @param data Calldata forwarded to the target.
    /// @return returnData Raw return data from the call.
    function execute(
        address target,
        uint256 value,
        bytes calldata data
    ) external returns (bytes memory returnData) {
        if (msg.sender != owner) revert NotOwner();
        if (target == address(0)) revert ZeroAddress();
        bytes memory callData = data;
        (bool ok, bytes memory result) = target.call{value: value}(callData);
        if (!ok) revert CallFailed(result);
        emit Executed(target, value, callData);
        return result;
    }

    /// @notice Executes a batch of calls as the owner.
    /// @param targets Destination addresses.
    /// @param values Native values to send.
    /// @param payloads Calldata forwarded to each target.
    function executeBatch(
        address[] calldata targets,
        uint256[] calldata values,
        bytes[] calldata payloads
    ) external {
        if (msg.sender != owner) revert NotOwner();
        uint256 length = targets.length;
        if (length == 0) revert EmptyBatch();
        if (length != values.length || length != payloads.length) revert LengthMismatch();
        for (uint256 i = 0; i < length; i++) {
            address target = targets[i];
            if (target == address(0)) revert ZeroAddress();
            bytes memory payload = payloads[i];
            (bool ok, bytes memory result) = target.call{value: values[i]}(payload);
            if (!ok) revert CallFailed(result);
            emit Executed(target, values[i], payload);
        }
        emit BatchExecuted(length);
    }
}
