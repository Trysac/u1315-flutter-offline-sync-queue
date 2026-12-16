import 'operation_order.dart';
import 'operation_store.dart';
import 'sync_error.dart';
import 'sync_limits.dart';
import 'sync_operation.dart';
import 'validation.dart';

/// In-memory [OperationStore] with a bounded number of entries.
final class InMemoryOperationStore implements OperationStore {
  /// Creates a store holding at most [maxEntries] operations.
  ///
  /// When a new operation would exceed the limit, the oldest operation is
  /// evicted.
  InMemoryOperationStore({this.maxEntries = maxQueueOperations}) {
    if (maxEntries < 1 || maxEntries > maxQueueOperations) {
      throw InvalidOperationError('maxEntries must be between 1 and $maxQueueOperations');
    }
  }

  /// Maximum number of operations kept in memory.
  final int maxEntries;

  final Map<String, SyncOperation> _operations = <String, SyncOperation>{};

  @override
  Future<List<SyncOperation>> loadAll() {
    final operations = _operations.values.toList();
    operations.sort(compareOperations);
    return Future<List<SyncOperation>>.value(List<SyncOperation>.unmodifiable(operations));
  }

  @override
  Future<void> save(SyncOperation operation) {
    _operations[operation.id] = operation;
    if (_operations.length > maxEntries) {
      final oldest = _operations.values.reduce(
        (SyncOperation a, SyncOperation b) => compareOperations(a, b) <= 0 ? a : b,
      );
      _operations.remove(oldest.id);
    }
    return Future<void>.value();
  }

  @override
  Future<void> delete(String id) async {
    validateOperationId(id);
    _operations.remove(id);
  }
}
