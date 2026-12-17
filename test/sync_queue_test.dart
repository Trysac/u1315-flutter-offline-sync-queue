import 'dart:async';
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

Future<void> _succeed(SyncOperation _) => Future<void>.value();

final class _RecordingExecutor implements SyncExecutor {
  _RecordingExecutor(this.handler);

  final Future<void> Function(SyncOperation operation) handler;
  final List<SyncOperation> calls = <SyncOperation>[];

  @override
  Future<void> execute(SyncOperation operation) {
    calls.add(operation);
    return handler(operation);
  }
}

final class _ListStore implements OperationStore {
  _ListStore(this.operations);

  final List<SyncOperation> operations;

  @override
  Future<List<SyncOperation>> loadAll() => Future<List<SyncOperation>>.value(operations);

  @override
  Future<void> save(SyncOperation operation) => Future<void>.value();

  @override
  Future<void> delete(String id) => Future<void>.value();
}

final class _BlockingStore implements OperationStore {
  _BlockingStore(this.started, this.release);

  final Completer<void> started;
  final Completer<void> release;

  @override
  Future<List<SyncOperation>> loadAll() async {
    started.complete();
    await release.future;
    return const <SyncOperation>[];
  }

  @override
  Future<void> save(SyncOperation operation) => Future<void>.value();

  @override
  Future<void> delete(String id) => Future<void>.value();
}

final class _BadCodeError extends SyncQueueError {
  _BadCodeError() : super('BAD CODE', 'bad');
}

void main() {
  group('Operations persist across restarts through a storage interface (in-memory and file implementations)', () {
    test('restores queued operations from an in-memory store', () async {
      final store = InMemoryOperationStore();
      final first = OfflineSyncQueue(store: store, executor: _RecordingExecutor(_succeed), clock: ManualClock(_now));
      await first.enqueue(
        id: 'op-1',
        operationType: 'notes.create',
        payload: <String, Object?>{'title': 'Offline note'},
      );

      final second = OfflineSyncQueue(store: store, executor: _RecordingExecutor(_succeed), clock: ManualClock(_now));
      await second.load();
      expect(second.length, 1);
      expect(second.operations.single.id, 'op-1');
    });

    test('restores queued operations from a file store', () async {
      final directory = await Directory.systemTemp.createTemp('sync_queue_restart_');
      addTearDown(() {
        if (directory.existsSync()) {
          directory.deleteSync(recursive: true);
        }
      });

      final first = OfflineSyncQueue(
        store: FileOperationStore(directory),
        executor: _RecordingExecutor(_succeed),
        clock: ManualClock(_now),
      );
      await first.enqueue(
        id: 'op-1',
        operationType: 'notes.create',
        payload: <String, Object?>{'title': 'Offline note'},
      );

      final executed = <String>[];
      final secondStore = FileOperationStore(directory);
      final second = OfflineSyncQueue(
        store: secondStore,
        executor: _RecordingExecutor((operation) {
          executed.add(operation.id);
          return Future<void>.value();
        }),
        clock: ManualClock(_now),
      );
      await second.load();
      expect(second.length, 1);

      final result = await second.replay();
      expect(result.succeeded, 1);
      expect(executed, <String>['op-1']);
      expect(await secondStore.loadAll(), isEmpty);
    });
  });

  group('Retry with exponential backoff; tests use a fake clock', () {
    test('schedules 1s, 2s and 4s delays and stops when the budget is spent', () async {
      final clock = ManualClock(_now);
      final store = InMemoryOperationStore();
      var calls = 0;
      final queue = OfflineSyncQueue(
        store: store,
        executor: _RecordingExecutor((_) {
          calls++;
          return Future<void>.error(StateError('offline'));
        }),
        clock: clock,
        retryPolicy: RetryPolicy(
          initialDelay: const Duration(seconds: 1),
          multiplier: 2,
          maxDelay: const Duration(seconds: 10),
          maxAttempts: 3,
        ),
      );
      await queue.enqueue(
        id: 'op-1',
        operationType: 'notes.create',
        payload: <String, Object?>{'title': 'Offline note'},
      );

      final first = await queue.replay();
      expect(first.retried, 1);
      var stored = (await store.loadAll()).single;
      expect(stored.attempts, 1);
      expect(stored.nextAttemptAt, _now.add(const Duration(seconds: 1)));
      expect(clock.now(), _now);
      expect(queue.nextWakeUp, _now.add(const Duration(seconds: 1)));

      expect((await queue.replay()).attempted, 0);
      clock.advance(const Duration(seconds: 1));
      final second = await queue.replay();
      expect(second.retried, 1);
      stored = (await store.loadAll()).single;
      expect(stored.attempts, 2);
      expect(stored.nextAttemptAt, _now.add(const Duration(seconds: 3)));

      clock.advance(const Duration(seconds: 1));
      expect((await queue.replay()).attempted, 0);
      clock.advance(const Duration(seconds: 1));
      final third = await queue.replay();
      expect(third.exhausted, 1);
      stored = (await store.loadAll()).single;
      expect(stored.attempts, 3);
      expect(stored.status, SyncOperationStatus.failed);
      expect(stored.nextAttemptAt, isNull);
      expect(queue.nextWakeUp, isNull);
      expect(calls, 3);
    });
  });

  test('enqueues and persists an operation', () async {
    final store = InMemoryOperationStore();
    final queue = OfflineSyncQueue(store: store, executor: _RecordingExecutor(_succeed), clock: ManualClock(_now));
    final operation = await queue.enqueue(
      id: 'op-1',
      operationType: 'notes.create',
      payload: <String, Object?>{'title': 'Offline note'},
    );
    expect(operation.id, 'op-1');
    expect(queue.length, 1);
    expect(queue.nextWakeUp, _now);
    expect(await store.loadAll(), hasLength(1));
  });

  test('rejects a duplicate operation id', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
    await expectLater(
      queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{}),
      throwsA(isA<InvalidOperationError>()),
    );
  });

  test('rejects an operation when the queue is full', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
      maxOperations: 1,
    );
    await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
    await expectLater(
      queue.enqueue(id: 'op-2', operationType: 'notes.create', payload: <String, Object?>{}),
      throwsA(isA<QueueFullError>()),
    );
  });

  test('sorts operations and returns an immutable list', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    await queue.enqueue(id: 'b', operationType: 'notes.create', payload: <String, Object?>{});
    await queue.enqueue(id: 'a', operationType: 'notes.create', payload: <String, Object?>{});
    expect(queue.operations.map((operation) => operation.id), <String>['a', 'b']);
    expect(() => queue.operations.add(_operation('c')), throwsUnsupportedError);
  });

  test('replays due operations and deletes them from the store', () async {
    final store = InMemoryOperationStore();
    final executed = <String>[];
    final queue = OfflineSyncQueue(
      store: store,
      executor: _RecordingExecutor((operation) {
        executed.add(operation.id);
        return Future<void>.value();
      }),
      clock: ManualClock(_now),
    );
    await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
    await queue.enqueue(id: 'op-2', operationType: 'notes.create', payload: <String, Object?>{});

    final result = await queue.replay();
    expect(result.attempted, 2);
    expect(result.succeeded, 2);
    expect(result.isEmpty, isFalse);
    expect(result.failed, 0);
    expect(queue.length, 0);
    expect(executed, <String>['op-1', 'op-2']);
    expect(await store.loadAll(), isEmpty);
  });

  test('respects the replay batch limit', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    for (final id in <String>['op-1', 'op-2', 'op-3']) {
      await queue.enqueue(id: id, operationType: 'notes.create', payload: <String, Object?>{});
    }
    final first = await queue.replay(maxOperations: 2);
    expect(first.attempted, 2);
    expect(queue.length, 1);
    final second = await queue.replay();
    expect(second.attempted, 1);
  });

  test('rejects invalid replay limits', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    await expectLater(queue.replay(maxOperations: 0), throwsA(isA<InvalidOperationError>()));
    await expectLater(queue.replay(maxOperations: maxReplayBatch + 1), throwsA(isA<InvalidOperationError>()));
  });

  test('rejects an invalid queue size configuration', () {
    expect(
      () => OfflineSyncQueue(
        store: InMemoryOperationStore(),
        executor: _RecordingExecutor(_succeed),
        clock: ManualClock(_now),
        maxOperations: 0,
      ),
      throwsA(isA<InvalidOperationError>()),
    );
    expect(
      () => OfflineSyncQueue(
        store: InMemoryOperationStore(),
        executor: _RecordingExecutor(_succeed),
        clock: ManualClock(_now),
        maxOperations: maxQueueOperations + 1,
      ),
      throwsA(isA<InvalidOperationError>()),
    );
  });

  test('reports an empty replay result when nothing is due', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    final result = await queue.replay();
    expect(result.isEmpty, isTrue);
    expect(result.failed, 0);
    expect(queue.nextWakeUp, isNull);
  });

  group('Conflict strategies (client wins, server wins, custom merge) each tested', () {
    test('client wins retries the client payload', () async {
      final clock = ManualClock(_now);
      var firstAttempt = true;
      final executor = _RecordingExecutor((operation) {
        if (firstAttempt) {
          firstAttempt = false;
          return Future<void>.error(SyncConflictException(serverPayload: <String, Object?>{'title': 'Server title'}));
        }
        return Future<void>.value();
      });
      final store = InMemoryOperationStore();
      final queue = OfflineSyncQueue(
        store: store,
        executor: executor,
        clock: clock,
        conflictStrategy: const ClientWinsStrategy(),
      );
      await queue.enqueue(
        id: 'op-1',
        operationType: 'notes.update',
        payload: <String, Object?>{'title': 'Client title'},
      );

      final first = await queue.replay();
      expect(first.retried, 1);
      expect(queue.operations.single.payload, <String, Object?>{'title': 'Client title'});
      expect(queue.operations.single.lastErrorCode, 'conflict');

      clock.advance(const Duration(seconds: 1));
      final second = await queue.replay();
      expect(second.succeeded, 1);
      expect(executor.calls.last.payload, <String, Object?>{'title': 'Client title'});
      expect(await store.loadAll(), isEmpty);
    });

    test('server wins discards the local operation', () async {
      var calls = 0;
      final executor = _RecordingExecutor((_) {
        calls++;
        return Future<void>.error(SyncConflictException(serverPayload: <String, Object?>{'title': 'Server title'}));
      });
      final store = InMemoryOperationStore();
      final queue = OfflineSyncQueue(
        store: store,
        executor: executor,
        clock: ManualClock(_now),
        conflictStrategy: const ServerWinsStrategy(),
      );
      await queue.enqueue(
        id: 'op-1',
        operationType: 'notes.update',
        payload: <String, Object?>{'title': 'Client title'},
      );

      final result = await queue.replay();
      expect(result.discarded, 1);
      expect(queue.length, 0);
      expect(await store.loadAll(), isEmpty);
      expect(calls, 1);
    });

    test('custom merge sends the merged payload', () async {
      final clock = ManualClock(_now);
      var firstAttempt = true;
      Map<String, Object?>? lastPayload;
      final executor = _RecordingExecutor((operation) {
        if (firstAttempt) {
          firstAttempt = false;
          return Future<void>.error(SyncConflictException(serverPayload: <String, Object?>{'title': 'Server'}));
        }
        lastPayload = operation.payload;
        return Future<void>.value();
      });
      final strategy = CustomMergeStrategy(
        (client, server) => <String, Object?>{'title': '${client['title']} + ${server['title']}'},
      );
      final queue = OfflineSyncQueue(
        store: InMemoryOperationStore(),
        executor: executor,
        clock: clock,
        conflictStrategy: strategy,
      );
      await queue.enqueue(id: 'op-1', operationType: 'notes.update', payload: <String, Object?>{'title': 'Client'});

      await queue.replay();
      clock.advance(const Duration(seconds: 1));
      final result = await queue.replay();
      expect(result.succeeded, 1);
      expect(lastPayload, <String, Object?>{'title': 'Client + Server'});
    });

    test('a failing merge is recorded as a retryable failure', () async {
      final strategy = CustomMergeStrategy((client, server) => throw StateError('merge failed'));
      final queue = OfflineSyncQueue(
        store: InMemoryOperationStore(),
        executor: _RecordingExecutor((_) {
          return Future<void>.error(SyncConflictException(serverPayload: <String, Object?>{'title': 'Server'}));
        }),
        clock: ManualClock(_now),
        conflictStrategy: strategy,
      );
      await queue.enqueue(id: 'op-1', operationType: 'notes.update', payload: <String, Object?>{'title': 'Client'});
      final result = await queue.replay();
      expect(result.retried, 1);
      expect(queue.operations.single.lastErrorCode, 'conflict-resolution-failed');
    });
  });

  test('records the typed error code of an executor failure', () async {
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor((_) => Future<void>.error(InvalidOperationError('bad operation'))),
      clock: ManualClock(_now),
      retryPolicy: RetryPolicy(maxAttempts: 2),
    );
    await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
    await queue.replay();
    expect(queue.operations.single.lastErrorCode, 'invalid-operation');
  });

  test('falls back to executor-error for unknown or unsafe codes', () async {
    for (final error in <Object>[StateError('boom'), _BadCodeError()]) {
      final queue = OfflineSyncQueue(
        store: InMemoryOperationStore(),
        executor: _RecordingExecutor((_) => Future<void>.error(error)),
        clock: ManualClock(_now),
        retryPolicy: RetryPolicy(maxAttempts: 2),
      );
      await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});
      await queue.replay();
      expect(queue.operations.single.lastErrorCode, 'executor-error');
    }
  });

  test('rejects concurrent replay and enqueue while replaying', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final executor = _RecordingExecutor((_) {
      started.complete();
      return release.future;
    });
    final queue = OfflineSyncQueue(store: InMemoryOperationStore(), executor: executor, clock: ManualClock(_now));
    await queue.enqueue(id: 'op-1', operationType: 'notes.create', payload: <String, Object?>{});

    final replayFuture = queue.replay();
    await started.future;
    await expectLater(queue.replay(), throwsA(isA<QueueBusyError>()));
    await expectLater(
      queue.enqueue(id: 'op-2', operationType: 'notes.create', payload: <String, Object?>{}),
      throwsA(isA<QueueBusyError>()),
    );
    release.complete();
    final result = await replayFuture;
    expect(result.succeeded, 1);
  });

  test('rejects concurrent work while loading', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final queue = OfflineSyncQueue(
      store: _BlockingStore(started, release),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    final loading = queue.load();
    await started.future;
    await expectLater(queue.replay(), throwsA(isA<QueueBusyError>()));
    release.complete();
    await loading;
  });

  test('rejects duplicate operation ids loaded from a store', () async {
    final queue = OfflineSyncQueue(
      store: _ListStore(<SyncOperation>[_operation('op-1'), _operation('op-1')]),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
    );
    await expectLater(queue.load(), throwsA(isA<InvalidOperationError>()));
  });

  test('rejects loading more operations than the queue accepts', () async {
    final queue = OfflineSyncQueue(
      store: _ListStore(<SyncOperation>[_operation('op-1'), _operation('op-2'), _operation('op-3')]),
      executor: _RecordingExecutor(_succeed),
      clock: ManualClock(_now),
      maxOperations: 2,
    );
    await expectLater(queue.load(), throwsA(isA<QueueFullError>()));
  });

  test('CallbackSyncExecutor delegates to the callback', () async {
    SyncOperation? seen;
    final executor = CallbackSyncExecutor((operation) {
      seen = operation;
      return Future<void>.value();
    });
    final operation = _operation('op-1');
    await executor.execute(operation);
    expect(seen, same(operation));
  });

  test('Example app shows queued operations while offline and their replay', () async {
    var online = false;
    final clock = ManualClock(_now);
    final queue = OfflineSyncQueue(
      store: InMemoryOperationStore(),
      executor: _RecordingExecutor((_) {
        if (!online) {
          return Future<void>.error(StateError('offline'));
        }
        return Future<void>.value();
      }),
      clock: clock,
      retryPolicy: RetryPolicy(maxAttempts: 3),
    );
    await queue.enqueue(
      id: 'note-1',
      operationType: 'notes.create',
      payload: <String, Object?>{'title': 'Written while offline'},
    );

    final offline = await queue.replay();
    expect(offline.retried, 1);
    expect(queue.length, 1);

    online = true;
    clock.advance(const Duration(seconds: 1));
    final replay = await queue.replay();
    expect(replay.succeeded, 1);
    expect(queue.length, 0);
  });
}
