import 'dart:io';

import 'package:test/test.dart';
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

final DateTime _now = DateTime.utc(2024, 1, 1);

SyncOperation _operation(String id, {DateTime? createdAt, Map<String, Object?>? payload}) {
  return SyncOperation(
    id: id,
    operationType: 'notes.create',
    payload: payload ?? <String, Object?>{'title': 'Offline note'},
    createdAt: createdAt ?? _now,
  );
}

void main() {
  group('InMemoryOperationStore', () {
    test('saves, loads and deletes operations', () async {
      final store = InMemoryOperationStore();
      final operation = _operation('op-1');
      await store.save(operation);
      expect(await store.loadAll(), hasLength(1));
      await store.delete('op-1');
      expect(await store.loadAll(), isEmpty);
      await store.delete('missing');
    });

    test('evicts the oldest entry when full', () async {
      final store = InMemoryOperationStore(maxEntries: 2);
      await store.save(_operation('a', createdAt: DateTime.utc(2024, 1, 1)));
      await store.save(_operation('b', createdAt: DateTime.utc(2024, 1, 2)));
      await store.save(_operation('c', createdAt: DateTime.utc(2024, 1, 3)));
      final loaded = await store.loadAll();
      expect(loaded.map((operation) => operation.id), <String>['b', 'c']);
    });

    test('replacing an operation does not evict another entry', () async {
      final store = InMemoryOperationStore(maxEntries: 2);
      await store.save(_operation('a'));
      await store.save(_operation('b'));
      await store.save(_operation('a', payload: <String, Object?>{'title': 'updated'}));
      final loaded = await store.loadAll();
      expect(loaded, hasLength(2));
      expect(loaded.firstWhere((operation) => operation.id == 'a').payload, <String, Object?>{'title': 'updated'});
    });

    test('deletes by validated identifier', () async {
      final store = InMemoryOperationStore();
      await expectLater(store.delete('../op'), throwsA(isA<InvalidOperationError>()));
    });

    test('rejects invalid maxEntries', () {
      expect(() => InMemoryOperationStore(maxEntries: 0), throwsA(isA<InvalidOperationError>()));
      expect(() => InMemoryOperationStore(maxEntries: maxQueueOperations + 1), throwsA(isA<InvalidOperationError>()));
    });
  });

  group('FileOperationStore', () {
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('sync_queue_store_');
    });

    tearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    test('saves, loads and deletes operations', () async {
      final store = FileOperationStore(directory);
      await store.save(_operation('op-1'));

      final names = <String>[];
      await for (final entity in directory.list()) {
        names.add(entity.path.split(Platform.pathSeparator).last);
      }
      expect(names, <String>['op-1.json']);

      final loaded = await store.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.id, 'op-1');
      expect(loaded.single.payload, <String, Object?>{'title': 'Offline note'});

      await store.delete('op-1');
      expect(await store.loadAll(), isEmpty);
      await store.delete('missing');
    });

    test('persists operations across store instances', () async {
      await FileOperationStore(directory).save(_operation('op-1'));
      final loaded = await FileOperationStore(directory).loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.id, 'op-1');
    });

    test('returns an empty list for a missing directory', () async {
      final store = FileOperationStore(Directory('${directory.path}${Platform.pathSeparator}missing'));
      expect(await store.loadAll(), isEmpty);
    });

    test('ignores non-JSON and temporary files', () async {
      await File('${directory.path}/notes.txt').writeAsString('ignore me');
      await File('${directory.path}/op-1.json.tmp').writeAsString('{}');
      final store = FileOperationStore(directory);
      expect(await store.loadAll(), isEmpty);
    });

    test('loads at most maxEntries, keeping the newest', () async {
      final store = FileOperationStore(directory);
      await store.save(_operation('a', createdAt: DateTime.utc(2024, 1, 1)));
      await store.save(_operation('b', createdAt: DateTime.utc(2024, 1, 2)));
      await store.save(_operation('c', createdAt: DateTime.utc(2024, 1, 3)));
      final limited = FileOperationStore(directory, maxEntries: 2);
      final loaded = await limited.loadAll();
      expect(loaded.map((operation) => operation.id), <String>['b', 'c']);
    });

    test('rejects an oversized stored file', () async {
      final store = FileOperationStore(directory, maxFileBytes: 1024);
      await File('${directory.path}/bad.json').writeAsString('x' * 2048);
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));
    });

    test('rejects invalid UTF-8', () async {
      final store = FileOperationStore(directory);
      await File('${directory.path}/bad.json').writeAsBytes(<int>[0xFF, 0xFE]);
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));
    });

    test('rejects unbalanced and too-deep JSON', () async {
      final store = FileOperationStore(directory);
      await File('${directory.path}/bad.json').writeAsString('{');
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));

      await File('${directory.path}/deep.json').writeAsString('${'[' * 30}0${']' * 30}');
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));
    });

    test('rejects invalid JSON text and invalid operation objects', () async {
      final store = FileOperationStore(directory);
      await File('${directory.path}/bad.json').writeAsString('{"id":}');
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));

      await File('${directory.path}/bad.json').writeAsString('{}');
      await expectLater(store.loadAll(), throwsA(isA<StorageError>()));
    });

    test('rejects an operation that exceeds maxFileBytes', () async {
      final store = FileOperationStore(directory, maxFileBytes: 1024);
      final operation = _operation('op-1', payload: <String, Object?>{'text': 'x' * 2000});
      await expectLater(store.save(operation), throwsA(isA<StorageError>()));
    });

    test('reports a blocked directory as a storage error', () async {
      final blocker = File('${directory.path}/blocked');
      await blocker.writeAsString('file');
      final store = FileOperationStore(Directory(blocker.path));
      await expectLater(store.save(_operation('op-1')), throwsA(isA<StorageError>()));
    });

    test('rejects invalid configuration and identifiers', () async {
      expect(() => FileOperationStore(directory, maxEntries: 0), throwsA(isA<InvalidOperationError>()));
      expect(
        () => FileOperationStore(directory, maxEntries: maxQueueOperations + 1),
        throwsA(isA<InvalidOperationError>()),
      );
      expect(() => FileOperationStore(directory, maxFileBytes: 0), throwsA(isA<InvalidOperationError>()));
      expect(
        () => FileOperationStore(directory, maxFileBytes: 4 * 1024 * 1024 + 1),
        throwsA(isA<InvalidOperationError>()),
      );
      final store = FileOperationStore(directory);
      await expectLater(store.delete('../op'), throwsA(isA<InvalidOperationError>()));
    });
  });
}
