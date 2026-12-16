import 'dart:convert';
import 'dart:io';

import 'operation_order.dart';
import 'operation_store.dart';
import 'sync_error.dart';
import 'sync_limits.dart';
import 'sync_operation.dart';
import 'validation.dart';

/// File-backed [OperationStore] writing one JSON file per operation.
///
/// Writes are atomic: the operation is encoded into a temporary file and then
/// renamed into place. File names are derived from validated operation ids.
final class FileOperationStore implements OperationStore {
  /// Creates a store rooted at [directory].
  FileOperationStore(
    this.directory, {
    this.maxEntries = maxQueueOperations,
    this.maxFileBytes = maxSerializedOperationBytes,
  }) {
    if (maxEntries < 1 || maxEntries > maxQueueOperations) {
      throw InvalidOperationError('maxEntries must be between 1 and $maxQueueOperations');
    }
    if (maxFileBytes < 1024 || maxFileBytes > 4 * 1024 * 1024) {
      throw InvalidOperationError('maxFileBytes must be between 1024 and 4194304');
    }
  }

  /// Directory holding the operation files.
  final Directory directory;

  /// Maximum number of operations loaded from disk.
  final int maxEntries;

  /// Maximum size of one operation file in bytes.
  final int maxFileBytes;

  @override
  Future<List<SyncOperation>> loadAll() async {
    if (!_directoryExists()) {
      return const <SyncOperation>[];
    }
    final files = await _listOperationFiles();
    final operations = <SyncOperation>[];
    for (final file in files) {
      operations.add(await _readOperation(file));
    }
    operations.sort(compareOperations);
    if (operations.length > maxEntries) {
      return List<SyncOperation>.unmodifiable(operations.sublist(operations.length - maxEntries));
    }
    return List<SyncOperation>.unmodifiable(operations);
  }

  @override
  Future<void> save(SyncOperation operation) async {
    final List<int> bytes;
    try {
      bytes = utf8.encode(jsonEncode(operation.toJson()));
    } on JsonUnsupportedObjectError {
      throw StorageError('serialized operation is not JSON encodable');
    }
    if (bytes.length > maxFileBytes) {
      throw StorageError('serialized operation exceeds the size limit');
    }
    try {
      await directory.create(recursive: true);
      final target = _fileFor(operation.id);
      final temp = File('${target.path}.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      await _replace(temp, target);
    } on FileSystemException {
      throw StorageError('could not persist the operation');
    }
  }

  @override
  Future<void> delete(String id) async {
    final file = _fileFor(id);
    try {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } on FileSystemException {
      throw StorageError('could not delete the operation');
    }
  }

  File _fileFor(String id) {
    validateOperationId(id);
    return File(directory.uri.resolve('$id.json').toFilePath());
  }

  Future<void> _replace(File temp, File target) async {
    try {
      await temp.rename(target.path);
    } on FileSystemException {
      if (target.existsSync()) {
        target.deleteSync();
      }
      await temp.rename(target.path);
    }
  }

  bool _directoryExists() {
    try {
      return directory.existsSync();
    } on FileSystemException {
      throw StorageError('could not inspect the operation directory');
    }
  }

  Future<List<File>> _listOperationFiles() async {
    final files = <File>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.json')) {
          files.add(entity);
          if (files.length >= maxEntries * 2) {
            break;
          }
        }
      }
    } on FileSystemException {
      throw StorageError('could not list the operation directory');
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  Future<SyncOperation> _readOperation(File file) async {
    final length = await _lengthOf(file);
    if (length > maxFileBytes) {
      throw StorageError('stored operation exceeds the size limit');
    }
    final bytes = await _bytesOf(file);
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw StorageError('stored operation is not valid UTF-8');
    }
    try {
      checkJsonTextDepth(text);
    } on SyncQueueError catch (error) {
      throw StorageError('stored operation is invalid: ${error.code}');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw StorageError('stored operation is not valid JSON');
    }
    try {
      return SyncOperation.fromJson(decoded);
    } on SyncQueueError catch (error) {
      throw StorageError('stored operation is invalid: ${error.code}');
    }
  }

  Future<int> _lengthOf(File file) async {
    try {
      return await file.length();
    } on FileSystemException {
      throw StorageError('could not read a stored operation');
    }
  }

  Future<List<int>> _bytesOf(File file) async {
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      throw StorageError('could not read a stored operation');
    }
  }
}
