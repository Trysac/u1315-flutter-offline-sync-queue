import 'sync_operation.dart';

/// Performs the remote side of one queued operation.
abstract interface class SyncExecutor {
  /// Executes [operation].
  ///
  /// Throw a `SyncConflictException` when the server reports a conflict. Any
  /// other error is retried according to the queue's retry policy.
  Future<void> execute(SyncOperation operation);
}
