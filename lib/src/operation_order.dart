import 'sync_operation.dart';

/// Orders [a] and [b] by creation time, falling back to the operation id.
int compareOperations(SyncOperation a, SyncOperation b) {
  final byCreatedAt = a.createdAt.compareTo(b.createdAt);
  return byCreatedAt != 0 ? byCreatedAt : a.id.compareTo(b.id);
}
