import 'dart:io';

import 'package:app/features/monitoring/services/call_event_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The real SQLite outbox (through sqflite's desktop implementation): order,
/// failures and the stored fields survive a reopen.
void main() {
  late String fileName;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() => fileName = 'outbox_test_${DateTime.now().microsecondsSinceEpoch}.db');

  tearDown(() async {
    final path = p.join(await getDatabasesPath(), fileName);
    await databaseFactory.deleteDatabase(path);
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  });

  OutboxItem item(String kind, {int userId = 7, String callId = 'c1', Map<String, dynamic>? payload}) => OutboxItem(
        userId: userId,
        callId: callId,
        kind: kind,
        payload: payload ?? {'kind': kind},
        createdAt: DateTime(2026, 12, 22, 9),
      );

  test('events come back oldest first, with their fields', () async {
    final outbox = SqfliteCallEventOutbox(fileName: fileName);
    await outbox.add(item('start', payload: {'unique_call_id': 'c1', 'phone_number': null}));
    await outbox.add(item('answer'));
    await outbox.add(item('end', userId: 8, callId: 'c2'));

    final pending = await outbox.pending();
    expect(pending.map((i) => i.kind), ['start', 'answer', 'end']);
    expect(pending.first.payload, {'unique_call_id': 'c1', 'phone_number': null});
    expect(pending.first.createdAt, DateTime(2026, 12, 22, 9));
    expect(pending.last.userId, 8);
    expect(pending.last.callId, 'c2');
    expect(await outbox.count(), 3);
    expect((await outbox.pending(limit: 2)).length, 2);
  });

  test('remove, markFailed and clear', () async {
    final outbox = SqfliteCallEventOutbox(fileName: fileName);
    await outbox.add(item('start'));
    await outbox.add(item('end'));
    final first = (await outbox.pending()).first;

    await outbox.markFailed(first.id!, 'offline');
    await outbox.markFailed(first.id!, 'timeout');
    final failed = (await outbox.pending()).first;
    expect(failed.attempts, 2);
    expect(failed.lastError, 'timeout');

    await outbox.remove(first.id!);
    expect((await outbox.pending()).map((i) => i.kind), ['end']);

    await outbox.clear();
    expect(await outbox.count(), 0);
  });

  test('unsent events survive the app being closed', () async {
    await SqfliteCallEventOutbox(fileName: fileName).add(item('start'));
    // A new instance opens the same file, as after a restart or in the other engine.
    final reopened = SqfliteCallEventOutbox(fileName: fileName);
    expect((await reopened.pending()).single.kind, 'start');
  });
}
