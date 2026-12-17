# Security notes

## Threat model

### Defended

- **Path traversal through operation identifiers**: `SyncOperation` rejects empty identifiers, identifiers containing `../` and identifiers longer than `maxOperationIdLength`; `FileOperationStore` uses the validated id as `<id>.json` and rejects invalid identifiers on `delete`.
- **Oversized stored files**: `FileOperationStore.maxFileBytes` is bounded at 4 MiB; stored files above the configured limit throw `StorageError`, and saving an operation whose JSON exceeds the limit also throws `StorageError`.
- **Malformed JSON and invalid UTF-8**: the file store rejects invalid UTF-8, unbalanced JSON, JSON deeper than `maxJsonDepth`, invalid JSON text and JSON that is not a valid `SyncOperation` with `StorageError`.
- **Oversized operation and conflict payloads**: payloads over the payload size limit throw `PayloadTooLargeError`; strings longer than `maxJsonStringLength` and values deeper than `maxJsonDepth` throw `InvalidOperationError`.
- **Unsafe JSON values**: cyclic structures, `DateTime` values and non-finite numbers are rejected when a `SyncOperation` is created.
- **Queue growth**: `OfflineSyncQueue.maxOperations` is bounded by `maxQueueOperations`; `replay` is bounded by `maxReplayBatch`; `FileOperationStore.maxEntries` and `InMemoryOperationStore.maxEntries` are bounded by `maxQueueOperations`.
- **Duplicate work**: duplicate operation ids are rejected at `enqueue` and at `load`; concurrent `load`, `replay` and `enqueue` throw `QueueBusyError`.
- **Error-code injection**: recorded error codes come from typed `SyncQueueError.code` values and fall back to `executor-error` for unknown or unsafe codes.
- **Conflict payload integrity**: `SyncConflictException` freezes `serverPayload`, validates its size, and requires a non-empty `serverVersion` when supplied; `RetryWithPayload` validates its payload.
- **Process execution and network access**: the package has no runtime dependencies outside the Dart SDK, does not use `dart:mirrors`, does not build shell command lines and does not call the network.

### Not defended

- **Confidentiality at rest**: `FileOperationStore` writes plain JSON files; payloads are not encrypted.
- **Access control**: the package does not set or check file permissions; anyone with access to the store directory can read, modify or delete the files.
- **Tamper detection**: there is no signature or message authentication code over stored JSON; a syntactically valid modified file is accepted as a `SyncOperation`.
- **Secure deletion**: `FileOperationStore.delete` removes the file but does not overwrite storage media.
- **Concurrent writers**: the file store has no lock or transaction; separate isolates or processes writing to the same directory can race.
- **Aggregate directory size**: individual files are size-checked, but a directory containing many JSON files can still consume I/O while `loadAll` enumerates and limits entries.
- **Trusted callbacks**: `SyncExecutor`, `CallbackSyncExecutor` and `CustomMergeStrategy` run caller-provided code with the payloads and have no sandbox.
- **Memory disclosure**: payload values remain in Dart memory and are not zeroed after use.
- **Server trust**: conflict resolution trusts `serverPayload` supplied by the executor; the package does not authenticate the remote system.

## Publishing

Releases are git tags; publishing on pub.dev needs a verified publisher account, whose credentials are never stored in the repository.

To report a vulnerability, see [SECURITY.md](../SECURITY.md).
