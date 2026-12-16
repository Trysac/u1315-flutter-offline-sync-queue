# Architecture

## Purpose

The Dart package `trysac_flutter_offline_sync_queue` is a small, dependency-free library: Offline sync queue for Flutter apps that persists operations, retries with backoff and resolves conflicts by strategy

## Shape

```text
caller code --> import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart' (lib/trysac_flutter_offline_sync_queue.dart)
                    |
                    +-- export 'src/...' (lib/src/)
                          +-- top-level functions and classes; no I/O, no global mutable state
                          +-- private helpers (`_name`, or files the public library does not export)
```

- **Public API**: every declaration exported by `lib/trysac_flutter_offline_sync_queue.dart`. Files of `lib/src/`
  that it does not export, and names starting with `_`, may change without a major version.
- **Errors**: invalid input throws an `ArgumentError` subclass of the library (such as
  `BlankInputError`) documented in the `///` comment. The library never prints, exits or changes
  global state.
- **Side effects**: none. If a feature needs I/O, accept a `Stream`, a `String` or a small
  interface instead of opening files, and record the choice in an ADR.

## Quality contract

`scripts/check.dart` is the single definition of the gates; `fabrica.json` tells the factory and
CI how to run it. See [TESTING.md](TESTING.md).

## Decisions

Architecture decisions are recorded in [decisions/](decisions/) as numbered ADRs.
