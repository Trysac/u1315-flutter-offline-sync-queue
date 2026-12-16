import 'sync_executor.dart';
import 'sync_operation.dart';

/// A [SyncExecutor] that delegates to a callback.
final class CallbackSyncExecutor implements SyncExecutor {
  /// Creates an executor from [callback].
  const CallbackSyncExecutor(this.callback);

  /// Callback invoked for each operation.
  final Future<void> Function(SyncOperation operation) callback;

  @override
  Future<void> execute(SyncOperation operation) => callback(operation);
}
