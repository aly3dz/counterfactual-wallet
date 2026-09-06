# counterfactual-wallet

A small Solidity factory for counterfactual wallets. The factory predicts a wallet address with CREATE2 and only deploys the wallet when `deploy(salt)` is called.

## Why it exists

- Keep wallet addresses stable before deployment.
- Let a user or app pre-fund the predicted address.
- Deploy from the factory when the first action is needed.

## What it does

- `addressOf(salt)` returns the caller's predicted wallet address.
- `deploy(salt)` creates the wallet for the caller.
- `addressOfFor(owner, salt)` handles an explicit owner.
- `batchAddressOf` and `deployBatch` support small batches.
- `Wallet.execute` and `Wallet.executeBatch` forward calls as the wallet owner.

## Quick start

```solidity
CounterfactualWallet factory = CounterfactualWallet(0x...);
bytes32 salt = keccak256(abi.encodePacked(uint256(1)));
address predicted = factory.addressOf(salt);
factory.deploy(salt);
```

## Notes and limits

- The wallet owner is the caller of `deploy`.
- The factory does not upgrade wallets or change deployed bytecode.
- Batch size is capped by `maxBatchSize`, default 50 and adjustable by the admin.
- `execute` reverts with the target return data when the call fails.
- Salt choice is left to the caller; use unique salts per owner.

## Checks

```bash
solc --bin --abi CounterfactualWallet.sol
```

See `tests/README.md` for manual smoke checks.
