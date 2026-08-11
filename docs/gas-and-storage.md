# Gas and storage notes

The factory keeps the per-owner mapping small and leaves wallet state inside each wallet.

## CREATE2 cost

- CREATE2 has a fixed hash cost plus the normal contract creation cost.
- The factory hashes `type(Wallet).creationCode` with the owner and factory address for every prediction.
- `addressOfFor` is a view function and does not write storage.
- `deploy` writes one `walletOf` entry and emits one event.

## Batch helpers

- `deployBatch` loops over salts and performs one CREATE2 per wallet.
- `batchAddressOf` only reads and does not consume persistent storage.
- The batch limit prevents accidental unbounded loops.
- Default deployment uses `maxBatchSize = 50`; the admin can set 1..200.

## Wallet storage

- `owner` and `factory` are immutable and stored in bytecode.
- Wallet balance is held by the wallet address, not by the factory.
- `execute` and `executeBatch` forward value and calldata without extra storage writes.
