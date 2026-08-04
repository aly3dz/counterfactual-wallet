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

/// @title Counterfactual wallet factory
/// @notice Predicts Wallet addresses with CREATE2 and deploys them on demand.
contract CounterfactualWallet {
    /// @notice Admin allowed to update the batch limit.
    address public immutable admin;

    /// @notice Maximum number of items accepted by batch helpers.
    uint256 public maxBatchSize;

    /// @notice Wallet address for an owner and salt.
    mapping(address => mapping(bytes32 => address)) public walletOf;

    error AlreadyDeployed(address wallet);
    error BatchTooLarge(uint256 length, uint256 maximum);
    error DeploymentMismatch(address predicted, address actual);
    error EmptyBatch();
    error InvalidBatchSize(uint256 size);
    error NotAdmin();
    error ZeroAddress();

    /// @notice Emitted after a wallet is deployed.
    event WalletDeployed(address indexed owner, bytes32 indexed salt, address wallet);

    /// @notice Emitted after the batch limit changes.
    event MaxBatchSizeUpdated(uint256 previousSize, uint256 newSize);

    /// @notice Sets the initial batch limit and the admin.
    /// @param initialMaxBatchSize Initial maximum batch size.
    constructor(uint256 initialMaxBatchSize) {
        admin = msg.sender;
        _setMaxBatchSize(initialMaxBatchSize);
    }

    /// @notice Returns the CREATE2 address for `salt` owned by the caller.
    /// @param salt Salt used for the wallet.
    /// @return Predicted wallet address.
    function addressOf(bytes32 salt) external view returns (address) {
        return addressOfFor(msg.sender, salt);
    }

    /// @notice Returns the CREATE2 address for an explicit owner and salt.
    /// @param owner Wallet owner.
    /// @param salt Salt used for the wallet.
    /// @return Predicted wallet address.
    function addressOfFor(address owner, bytes32 salt) public view returns (address) {
        if (owner == address(0)) revert ZeroAddress();
        return Create2Address.compute(address(this), salt, keccak256(_walletInitCode(owner)));
    }

    /// @notice Deploys a wallet for the caller if it does not exist yet.
    /// @param salt Salt used for the wallet.
    /// @return wallet Deployed wallet address.
    function deploy(bytes32 salt) external returns (address wallet) {
        wallet = _deploy(msg.sender, salt);
    }

    /// @notice Deploys a batch of wallets for the caller.
    /// @param salts Salts used for the wallets.
    /// @return wallets Deployed wallet addresses.
    function deployBatch(bytes32[] calldata salts) external returns (address[] memory wallets) {
        uint256 length = salts.length;
        if (length == 0) revert EmptyBatch();
        if (length > maxBatchSize) revert BatchTooLarge(length, maxBatchSize);
        wallets = new address[](length);
        for (uint256 i = 0; i < length; i++) {
            wallets[i] = _deploy(msg.sender, salts[i]);
        }
    }

    /// @notice Returns whether a caller-owned wallet exists for `salt`.
    /// @param salt Salt used for the wallet.
    /// @return True when code exists at the predicted address.
    function isDeployed(bytes32 salt) external view returns (bool) {
        return addressOfFor(msg.sender, salt).code.length != 0;
    }

    /// @notice Returns predicted addresses for a batch of salts and an owner.
    /// @param owner Wallet owner.
    /// @param salts Salts used for the wallets.
    /// @return addresses Predicted wallet addresses.
    function batchAddressOf(
        address owner,
        bytes32[] calldata salts
    ) external view returns (address[] memory addresses) {
        uint256 length = salts.length;
        if (length == 0) revert EmptyBatch();
        if (length > maxBatchSize) revert BatchTooLarge(length, maxBatchSize);
        addresses = new address[](length);
        for (uint256 i = 0; i < length; i++) {
            addresses[i] = addressOfFor(owner, salts[i]);
        }
    }

    /// @notice Updates the maximum batch size.
    /// @param newSize New maximum size between 1 and 200.
    function setMaxBatchSize(uint256 newSize) external {
        if (msg.sender != admin) revert NotAdmin();
        _setMaxBatchSize(newSize);
    }

    /// @notice Deploys one wallet and checks the predicted address.
    /// @param owner Wallet owner.
    /// @param salt Salt used for the wallet.
    /// @return wallet Deployed wallet address.
    function _deploy(address owner, bytes32 salt) internal returns (address wallet) {
        if (owner == address(0)) revert ZeroAddress();
        address predicted = addressOfFor(owner, salt);
        if (predicted.code.length != 0) revert AlreadyDeployed(predicted);
        wallet = address(new Wallet{salt: salt}(owner, address(this)));
        if (wallet != predicted) revert DeploymentMismatch(predicted, wallet);
        walletOf[owner][salt] = wallet;
        emit WalletDeployed(owner, salt, wallet);
    }

    /// @notice Validates and stores the batch limit.
    /// @param newSize New maximum size between 1 and 200.
    function _setMaxBatchSize(uint256 newSize) internal {
        if (newSize == 0 || newSize > 200) revert InvalidBatchSize(newSize);
        uint256 previous = maxBatchSize;
        maxBatchSize = newSize;
        emit MaxBatchSizeUpdated(previous, newSize);
    }

    /// @notice Builds the Wallet creation code for an owner.
    /// @param owner Wallet owner.
    /// @return Creation code with constructor arguments.
    function _walletInitCode(address owner) internal view returns (bytes memory) {
        return abi.encodePacked(type(Wallet).creationCode, abi.encode(owner, address(this)));
    }
}
