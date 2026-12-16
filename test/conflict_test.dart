import 'package:test/test.dart';
import 'package:trysac_flutter_offline_sync_queue/trysac_flutter_offline_sync_queue.dart';

final DateTime _now = DateTime.utc(2024, 1, 1);

SyncOperation _operation() => SyncOperation(
  id: 'op-1',
  operationType: 'notes.update',
  payload: <String, Object?>{'title': 'Client title'},
  createdAt: _now,
);

void main() {
  group('SyncConflictException', () {
    test('carries a frozen server payload and version', () {
      final error = SyncConflictException(
        serverPayload: <String, Object?>{'title': 'Server title'},
        serverVersion: 'v1',
      );
      expect(error.code, 'conflict');
      expect(error.serverPayload, <String, Object?>{'title': 'Server title'});
      expect(error.serverVersion, 'v1');
      expect(() => error.serverPayload['title'] = 'changed', throwsUnsupportedError);
    });

    test('rejects an oversized server payload', () {
      expect(
        () => SyncConflictException(
          serverPayload: <String, Object?>{'items': List<String>.generate(80, (_) => 'x' * 1000)},
        ),
        throwsA(isA<PayloadTooLargeError>()),
      );
    });

    test('rejects an invalid server version', () {
      expect(
        () => SyncConflictException(serverPayload: <String, Object?>{}, serverVersion: ''),
        throwsA(isA<InvalidOperationError>()),
      );
    });
  });

  group('ConflictResolution', () {
    test('RetryWithPayload freezes and validates the payload', () {
      final resolution = RetryWithPayload(<String, Object?>{'title': 'Merged'});
      expect(resolution.payload, <String, Object?>{'title': 'Merged'});
      expect(
        () => RetryWithPayload(<String, Object?>{'items': List<String>.generate(80, (_) => 'x' * 1000)}),
        throwsA(isA<PayloadTooLargeError>()),
      );
    });
  });

  group('ConflictStrategy', () {
    test('client wins keeps the client payload', () {
      final resolution = const ClientWinsStrategy().resolve(
        operation: _operation(),
        serverPayload: <String, Object?>{'title': 'Server title'},
      );
      expect(resolution, isA<RetryWithPayload>());
      if (resolution is RetryWithPayload) {
        expect(resolution.payload, <String, Object?>{'title': 'Client title'});
      }
      expect(const ClientWinsStrategy().name, 'client-wins');
    });

    test('server wins discards the operation', () {
      final resolution = const ServerWinsStrategy().resolve(
        operation: _operation(),
        serverPayload: <String, Object?>{'title': 'Server title'},
      );
      expect(resolution, isA<DiscardOperation>());
      expect(const ServerWinsStrategy().name, 'server-wins');
    });

    test('custom merge combines both payloads', () {
      final strategy = CustomMergeStrategy(
        (client, server) => <String, Object?>{'title': '${client['title']} + ${server['title']}'},
      );
      final resolution = strategy.resolve(
        operation: _operation(),
        serverPayload: <String, Object?>{'title': 'Server title'},
      );
      expect(resolution, isA<RetryWithPayload>());
      if (resolution is RetryWithPayload) {
        expect(resolution.payload, <String, Object?>{'title': 'Client title + Server title'});
      }
      expect(strategy.name, 'custom-merge');
    });

    test('custom merge validates its result', () {
      final strategy = CustomMergeStrategy(
        (client, server) => <String, Object?>{'items': List<String>.generate(80, (_) => 'x' * 1000)},
      );
      expect(
        () => strategy.resolve(operation: _operation(), serverPayload: <String, Object?>{}),
        throwsA(isA<PayloadTooLargeError>()),
      );
    });
  });
}
