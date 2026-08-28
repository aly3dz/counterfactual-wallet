# Manual smoke checks

The repository has no test framework dependency. Use a local chain or a scratch script.

1. Deploy `CounterfactualWallet` with `maxBatchSize = 3`.
2. Predict `addressOf(keccak256(abi.encodePacked(uint256(1))))`.
3. Send native value to the predicted address.
4. Call `deploy` with the same salt from the same account.
5. Confirm the wallet balance is unchanged.
6. Call `execute` on a simple target from the wallet owner.
7. Confirm a non-owner call reverts with `NotOwner`.
8. Call `deployBatch` with four salts and confirm `BatchTooLarge`.

Expected duplicate deploy error: `AlreadyDeployed(address)`.
