# Architecture

## Purpose

The Dart package `trysac_flutter_offline_sync_queue` is a dependency-free library: Offline sync queue for Flutter apps that persists operations, retries with backoff and resolves conflicts by strategy.

## Shape

```text
caller code --> OfflineSyncQueue
                    |
                    +-- OperationStore: InMemoryOperationStore | FileOperationStore
                    +-- SyncExecutor: CallbackSyncExecutor
                    +-- Clock: SystemClock | ManualClock
                    +-- RetryPolicy
                    +-- ConflictStrategy: ClientWinsStrategy | ServerWinsStrategy | CustomMergeStrategy
                    +-- SyncOperation / ReplayResult
```

- **`OfflineSyncQueue`** owns the in-memory list, validates configuration, enqueues `SyncOperation` values, loads them from an `OperationStore`, and replays due operations through a `SyncExecutor`.
- **`OperationStore`** persists operations. `InMemoryOperationStore` keeps a bounded map and evicts the oldest created operation; `FileOperationStore` writes one `<id>.json` file per operation, ignores non-JSON and `.tmp` files, and validates file size, UTF-8, JSON depth and operation shape.
- **`SyncExecutor`** performs one operation. `CallbackSyncExecutor` adapts a caller callback. A thrown `SyncConflictException` is passed to the configured `ConflictStrategy`; other failures schedule a retry through `RetryPolicy`.
- **`Clock`** supplies UTC instants. `SystemClock` reads the system clock; `ManualClock` starts at the Unix epoch by default, normalizes to UTC and advances explicitly.
- **`SyncOperation`** is immutable, freezes its payload, validates JSON limits, serializes with `toJson` and restores with `fromJson`. `scheduledRetry` records attempts and the next due time; `retryWithPayload` applies a conflict resolution payload.
- **`RetryPolicy`** computes exponential delays, capped by `maxDelay`, for attempts from 1 to `maxAttempts`.
- **`ReplayResult`** reports `attempted`, `succeeded`, `failed`, `retried`, `discarded` and `isEmpty` for one replay batch.

- **Public API**: every declaration exported by `lib/trysac_flutter_offline_sync_queue.dart`. Files of `lib/src/` that it does not export, and names starting with `_`, may change without a major version.
- **Errors**: invalid input throws a documented `SyncQueueError` subtype such as `InvalidOperationError`, `PayloadTooLargeError`, `StorageError`, `QueueFullError`, `QueueBusyError` or `BlankInputError`. The library never prints, exits or changes global state.
- **Side effects**: the library itself performs no network I/O. `FileOperationStore` performs file I/O only through the directory passed by the caller.

## Quality contract

The public API is tested through `test/sync_queue_test.dart`, `test/sync_operation_test.dart`, `test/operation_store_test.dart`, `test/conflict_test.dart`, `test/retry_policy_test.dart`, `test/clock_test.dart`, `test/text_test.dart` and `test/text_properties_test.dart`. See [TESTING.md](TESTING.md).

## Decisions

Architecture decisions are recorded in [decisions/](decisions/) as numbered ADRs.
