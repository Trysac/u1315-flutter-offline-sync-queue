# Project record

## Objective

Offline sync queue for Flutter apps that persists operations, retries with backoff and resolves conflicts by strategy.

## Scope

- Persist operations across restarts through the `OperationStore` interface, with `InMemoryOperationStore` and `FileOperationStore`.
- Retry failed operations with exponential backoff driven by `RetryPolicy` and a `Clock`; tests use `ManualClock`.
- Resolve `SyncConflictException` with `ClientWinsStrategy`, `ServerWinsStrategy` or `CustomMergeStrategy`.
- Provide `OfflineSyncQueue` with enqueue, load and bounded replay, plus `ReplayResult`.
- Include the `docs` example that shows queued operations while offline and their replay.

## Out of scope

- Flutter widgets or screens; the example is documentation, not a UI package.
- Network transport, server endpoints, authentication and authorization.
- Encryption or access control for stored files; `FileOperationStore` writes plain JSON files.
- Multi-process or multi-isolate coordination.
- Publishing to a package registry; metadata and dry runs are prepared, no upload is performed.

## Timeline

| Date | Event |
|---|---|
| 2026 | Repository created from the factory utility template. |

## Effort metrics

Measured values only; a value that has not been measured stays "pending measurement".

| Metric | Value |
|---|---|
| Tokens (input / output) | 1314783 / 129944 |
| Hours (human) | pending measurement |
| Cost (USD) | 0.3262 |

## Factory run u1315 (measured from API usage)

| Date (UTC) | Phase | Model | Batch | Input | Output | Cache write | Cache read | Cost (USD) |
|---|---|---|---|---|---|---|---|---|
| 2026-12-16 | generation | deepseek-v4.1-flash-1017 | yes | 2613 | 90710 | 0 | 1408 | 0.1096 |
| 2026-12-16 | fix-1 | glm-5.3 | no | 46533 | 1656 | 0 | 123456 | 0.1045 |
| 2026-12-16 | audit | deepseek-v4.1-flash-1017 | no | 186420 | 24605 | 0 | 936320 | 0.0911 |
| 2026-12-16 | docs | deepseek-v4.1-flash-1017 | no | 18033 | 12973 | 0 | 0 | 0.0210 |

Total: $0.3262. Prices: huawei line, as measured by its adapter. Providers serve the current version of each model id, so the date tells which version answered; versions, launch stages and price sources per line are in the factory's model register (docs/MODELS.md).

### Run summary

| Field | Value |
|---|---|
| Configuration | config-3 |
| Generation model | deepseek-v4.1-flash-1017 |
| Generation effort | high |
| Fix rounds | 1 |
| Elapsed (queue to ready) | 509.6 min |

| Round | Gate results |
|---|---|
| 0 | format ok, lint failed |
| 1 | format ok, lint ok, semgrep ok, tests ok, docs ok, secrets ok, audit ok, osv ok |
