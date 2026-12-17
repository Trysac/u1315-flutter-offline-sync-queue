# Persist operations behind an injectable store and drive retries from an injected clock

Status: accepted (generated, pending human review)

## Context

Mobile applications lose user actions when offline or when a request fails. The queue must survive restarts, retry with exponential backoff deterministically in tests, and resolve server conflicts with a configurable strategy.

## Decision

Model each user action as an immutable SyncOperation and persist it through an OperationStore interface. Provide bounded in-memory and atomic file-backed stores. Keep retry scheduling pure: RetryPolicy computes delays and SyncOperation stores nextAttemptAt from an injected Clock, so tests advance a ManualClock instead of sleeping. Represent conflicts as SyncConflictException and let a ConflictStrategy return either RetryWithPayload or DiscardOperation. Validate every payload with named byte, string, key and depth limits and freeze it.

## Consequences

Replay is at-least-once and callers schedule the next wake-up from nextWakeUp. The file store writes one JSON file per operation and caps directory inspection. Queues reject concurrent replay, enqueue and load with QueueBusyError, and cap their operation count instead of silently dropping user actions.
