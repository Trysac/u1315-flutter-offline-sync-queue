import 'sync_operation.dart';

/// Persistence boundary for queued operations.
abstract interface class OperationStore {
  /// Loads every stored operation in creation order.
  Future<List<SyncOperation>> loadAll();

  /// Inserts or replaces [operation].
  Future<void> save(SyncOperation operation);

  /// Removes the operation with [id], if present.
  Future<void> delete(String id);
}
