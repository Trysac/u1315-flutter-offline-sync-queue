import 'dart:io';

import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

/// Queues an operation while offline and replays it once online.
Future<void> main() async {
  final clock = ManualClock(DateTime.utc(2024, 1, 1));
  var online = false;
  final queue = OfflineSyncQueue(
    store: InMemoryOperationStore(),
    executor: _DemoExecutor(() => online),
    clock: clock,
    retryPolicy: RetryPolicy(maxAttempts: 3),
  );

  await queue.enqueue(
    id: 'note-1',
    operationType: 'notes.create',
    payload: <String, Object?>{'title': 'Written while offline'},
  );
  final offline = await queue.replay();
  stdout.writeln('offline: retried ${offline.retried}, queued ${queue.length}');

  online = true;
  clock.advance(const Duration(seconds: 1));
  final replay = await queue.replay();
  stdout.writeln('online: replayed ${replay.succeeded}, queued ${queue.length}');
}

final class _DemoExecutor implements SyncExecutor {
  _DemoExecutor(this.isOnline);

  final bool Function() isOnline;

  @override
  Future<void> execute(SyncOperation _) {
    if (!isOnline()) {
      return Future<void>.error(StateError('offline'));
    }
    return Future<void>.value();
  }
}
