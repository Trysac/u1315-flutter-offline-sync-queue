# Testing

## Running

```sh
dart test
```

Run one file with `dart test test/sync_queue_test.dart`.

## Policy

- Tests import the public library through `package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart` and exercise exported declarations.
- Time-dependent tests use `ManualClock` instead of the wall clock; `SystemClock` is checked only for returning a UTC instant.
- File-store tests create a temporary directory in `setUp` or with `Directory.systemTemp.createTemp` and delete it in `tearDown` or with `addTearDown`.
- Property tests use `package:kiri_check` with `property`, `forAll` and the fixed seed `20260101`, so every run checks the same generated inputs and shrinks failures.
- Tests use no network and no external service; the queue example simulates offline and online states with a local callback.
- Assertions cover returned values, stored state, thrown error types and, where relevant, error messages and error codes.

## Tiers

All tests currently live in `test/` and run in the local `dart test` suite. No test is tagged `conformance` and no test requires an external tool or download.

## Layout

Tests live in `test/` as `test/<name>_test.dart`. Current files:

- `clock_test.dart` — `ManualClock` default epoch, UTC normalization, `advance`, rejection of negative durations, and `SystemClock` returning UTC.
- `conflict_test.dart` — `SyncConflictException` frozen payload, size and version validation; `RetryWithPayload` validation; `ClientWinsStrategy`, `ServerWinsStrategy` and `CustomMergeStrategy`, including validation of the merged payload.
- `operation_store_test.dart` — `InMemoryOperationStore` save/load/delete, oldest-entry eviction, replacement without eviction, identifier and `maxEntries` validation; `FileOperationStore` file naming, persistence across instances, missing directory, ignored non-JSON and `.tmp` files, newest-entry limiting, oversized files, invalid UTF-8, unbalanced and too-deep JSON, invalid JSON and operation objects, oversized saves, blocked directories, and configuration/identifier validation.
- `retry_policy_test.dart` — exponential delays, multiplier use, `maxDelay` cap, large attempt counts, zero initial delay, attempt range checks and configuration validation.
- `sync_operation_test.dart` — immutable and frozen payloads, UTC `createdAt`, identifier/type/attempt/error-code validation, rejected `failed` plus `nextAttemptAt`, payload size/depth/string limits, cyclic and unsupported JSON values, non-finite numbers, JSON round trip, invalid serialized operations, due checks, exponential backoff, retry with resolved payload, and `toString` not leaking payloads.
- `sync_queue_test.dart` — persistence across restarts with in-memory and file stores, backoff with `ManualClock`, enqueue and duplicate/full handling, sorted immutable `operations`, replay deletion, batch limits, invalid replay and queue configuration, empty replay, all three conflict strategies, conflict-resolution failure, typed and fallback error codes, concurrent `replay`/`enqueue`/`load` rejection (`QueueBusyError`), duplicate and over-limit loads, `CallbackSyncExecutor`, and the offline-to-online replay example.
- `text_test.dart` — `normalize` trimming and ASCII lower-casing, inner whitespace, `BlankInputError` for blank input and `ArgumentError` for empty input.
- `text_properties_test.dart` — `normalize` idempotence, no surrounding whitespace and no ASCII upper-case letters, with a fixed seed.
