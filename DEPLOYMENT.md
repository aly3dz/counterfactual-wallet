# Deployment checklist

1. Compile the contract with solc 0.8.20 or newer.
2. Choose an initial batch limit between 1 and 200.
3. Deploy `CounterfactualWallet` with the chosen limit.
4. Record the factory address and the deployment block.
5. Call `addressOf(salt)` before funding a predicted wallet.
6. Call `deploy(salt)` from the same account that will own the wallet.
7. Verify `walletOf(owner, salt)` matches the predicted address.
8. Run a small `execute` call from the wallet owner.

## Manual compile check

```bash
solc --bin --abi CounterfactualWallet.sol
```

## Post-deployment checks

- The factory admin is the expected account.
- `maxBatchSize` is non-zero.
- A duplicate `deploy(salt)` reverts with `AlreadyDeployed`.
- A batch above `maxBatchSize` reverts with `BatchTooLarge`.
