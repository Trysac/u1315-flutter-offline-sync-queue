# flutter-offline-sync-queue

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/Trysac/u1315-flutter-offline-sync-queue/actions/workflows/ci.yml/badge.svg)](https://github.com/Trysac/u1315-flutter-offline-sync-queue/actions/workflows/ci.yml)

Offline sync queue for Flutter apps that persists operations, retries with backoff and resolves conflicts by strategy

## Problem

Mobile apps lose user actions when offline or when a request fails. This package stores those actions as `SyncOperation` values through an `OperationStore`, replays due operations through a `SyncExecutor` with an injected `Clock` and an exponential `RetryPolicy`, and applies a `ConflictStrategy` when the executor throws `SyncConflictException`.

## Install

The package is not published on pub.dev. Depend on a release tag:

```yaml
dependencies:
  trysac_flutter_offline_sync_queue:
    git:
      url: https://github.com/Trysac/u1315-flutter-offline-sync-queue.git
      ref: v0.1.0
```

Requires Dart 3.14 or newer. Runtime dependencies: none outside the Dart SDK.

## Usage

```dart
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

Future<void> main() async {
  final queue = OfflineSyncQueue(store: InMemoryOperationStore(), executor: CallbackSyncExecutor((_) async {}), clock: ManualClock(DateTime.utc(2024)));
  await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: {'title': 'Offline note'});
  final result = await queue.replay();
  print('replayed ${result.succeeded} operation(s)');
}
```

## Public API

The public library is `package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart`.

- `OfflineSyncQueue(store:, executor:, clock:, retryPolicy:, conflictStrategy:, maxOperations:)` — keeps queued `SyncOperation` values, exposes `enqueue`, `load`, `replay`, `operations`, `length` and `nextWakeUp`.
- `OperationStore` — storage contract with `save`, `loadAll` and `delete`; implementations are `InMemoryOperationStore(maxEntries:)` and `FileOperationStore(directory, maxEntries:, maxFileBytes:)`.
- `SyncExecutor` — execution contract with `execute(SyncOperation)`; `CallbackSyncExecutor` adapts a callback.
- `Clock` — time source; `SystemClock` returns the current UTC instant, `ManualClock(start)` starts at the Unix epoch in UTC by default and exposes `advance(Duration)`.
- `RetryPolicy(initialDelay:, multiplier:, maxDelay:, maxAttempts:)` — computes a 1-based exponential delay with `delayForAttempt(int)`.
- `SyncOperation` — immutable operation with `id`, `operationType`, `payload`, `createdAt`, `attempts`, `nextAttemptAt`, `lastErrorCode` and `status`; supports `toJson`, `fromJson`, `isDue`, `scheduledRetry` and `retryWithPayload`.
- `SyncOperationStatus` — `pending` and `failed`.
- `ConflictStrategy` — `ClientWinsStrategy` (`client-wins`), `ServerWinsStrategy` (`server-wins`) and `CustomMergeStrategy` (`custom-merge`); each returns `RetryWithPayload` or `DiscardOperation`.
- `ReplayResult` — `attempted`, `succeeded`, `failed`, `retried`, `discarded` and `isEmpty`.
- `normalize(String)` — trims surrounding whitespace and lower-cases ASCII letters only; keeps inner whitespace.

Limits and options:

- `OfflineSyncQueue.maxOperations` must be between 1 and `maxQueueOperations`; `replay(maxOperations:)` must be between 1 and `maxReplayBatch`.
- Operation identifiers must be non-empty, must not contain path traversal such as `../` and must not exceed `maxOperationIdLength`.
- `operationType` must match the library pattern, for example `notes.create`; `bad type` is rejected.
- `attempts` must be between 0 and `maxRetryAttempts`; a `failed` operation cannot carry `nextAttemptAt`.
- Payloads must be JSON objects with string keys. Cyclic values, `DateTime` values, non-finite numbers, values deeper than `maxJsonDepth`, strings longer than `maxJsonStringLength` and payloads over the payload size limit are rejected.
- `RetryPolicy.multiplier` is between 1 and 10; `maxDelay` cannot be before `initialDelay` and is at most one day; `maxAttempts` is between 1 and `maxRetryAttempts`.
- `FileOperationStore.maxFileBytes` is between 1 and 4 MiB; stored files are named `<id>.json`; non-JSON files and `.tmp` files are ignored.
- `SyncConflictException.serverVersion` must be non-empty when supplied, and `serverPayload` is frozen and validated like an operation payload.

Errors:

- `InvalidOperationError`: invalid configuration, identifier, operation type, attempt, status combination, JSON shape or serialized operation.
- `PayloadTooLargeError`: an operation, conflict or merged payload exceeds the payload size limit.
- `StorageError`: file-store I/O failure, oversized stored file, invalid UTF-8, malformed or too-deep JSON, or invalid stored operation.
- `QueueFullError`: enqueue or load would exceed `maxOperations`.
- `QueueBusyError`: `load`, `replay` or `enqueue` is called while a load or replay is running.
- `SyncConflictException`: executor-reported conflict with `code` `conflict`, a frozen `serverPayload` and an optional `serverVersion`.
- `BlankInputError`: `normalize` received blank non-empty input, with message `input is blank`; empty input throws `ArgumentError`.

## How to verify

```sh
dart pub get
dart test
```

## Documentation

- [Architecture](docs/ARCHITECTURE.md) and [decisions](docs/decisions/)
- [Testing](docs/TESTING.md) and [security](docs/SECURITY.md)
- [Project record](docs/PROJECT.md) and [stack](docs/STACK.md)
- [Changelog](CHANGELOG.md) and [contributing guide](CONTRIBUTING.md)

Security notes: [docs/SECURITY.md](docs/SECURITY.md).

## License

[MIT](LICENSE) (c) 2026 Miguel Gomez
