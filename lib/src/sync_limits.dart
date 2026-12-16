/// Named limits enforced by the offline sync queue.
library;

/// Maximum length of an operation identifier.
const int maxOperationIdLength = 128;

/// Maximum length of an operation type.
const int maxOperationTypeLength = 128;

/// Maximum UTF-8 size of a JSON payload in bytes.
const int maxOperationPayloadBytes = 64 * 1024;

/// Maximum nesting depth of a JSON value.
const int maxJsonDepth = 16;

/// Maximum length of a single JSON string or object key.
const int maxJsonStringLength = 16 * 1024;

/// Maximum number of operations held by a queue or a store.
const int maxQueueOperations = 1000;

/// Maximum number of retry attempts accepted by a retry policy.
const int maxRetryAttempts = 100;

/// Maximum number of operations replayed in a single call.
const int maxReplayBatch = 100;

/// Maximum size of a serialized operation stored on disk in bytes.
const int maxSerializedOperationBytes = 128 * 1024;
