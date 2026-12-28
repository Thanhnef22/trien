import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/tracks.dart';

void main() {
  late AppDatabase database;
  late ActivityStore store;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    store = ActivityStore(database, synced: true);
  });
  tearDown(() => database.close());

  Future<List<(String, ChangeKind)>> outbox() async => [
    for (final row in await database.select(database.outbox).get())
      (row.activityId, row.kind),
  ];
  Future<String> record([ActivityStore? into]) async {
    final target = into ?? store;
    final id = await target.start(Sport.run, trackStart);
    await target.finish(id, trackStart.add(const Duration(minutes: 5)));
    return id;
  }

  GpxTrack gpx() => GpxTrack(points: northLine(count: 50, stepM: 10, stepS: 4));

  test('khách: không ghi gì vào Outbox', () async {
    final guest = ActivityStore(database);
    final id = await record(guest);
    await guest.rename(id, 'Tên mới');
    await guest.setRanked(id, true);
    await guest.import(gpx(), Sport.run);
    await guest.delete(id);
    expect(await outbox(), isEmpty);
  });

  test('buổi đang ghi chưa vào Outbox', () async {
    final id = await store.start(Sport.run, trackStart);
    expect(await outbox(), isEmpty);
    await store.finish(id, trackStart.add(const Duration(minutes: 5)));
    expect(await outbox(), [(id, ChangeKind.create)]);
  });

  test('bỏ buổi đang ghi thì không gửi gì', () async {
    final id = await store.start(Sport.run, trackStart);
    await store.delete(id);
    expect(await outbox(), isEmpty);
  });

  test('nhập GPX, đổi tên, bật xếp hạng, xóa ghi đúng loại', () async {
    final imported = (await store.import(gpx(), Sport.run))!;
    final id = await record();
    await store.rename(id, 'Tên mới');
    await store.setRanked(id, true);
    expect(await outbox(), [
      (imported, ChangeKind.create),
      (id, ChangeKind.create),
      (id, ChangeKind.rename),
      (id, ChangeKind.rank),
    ]);
    expect(await store.unsentCount(), 2);

    await store.delete(id);
    expect(await outbox(), [
      (imported, ChangeKind.create),
      (id, ChangeKind.delete),
    ]);
  });

  test('sửa nhiều lần chỉ cần gửi một lần', () async {
    final id = await record();
    await store.rename(id, 'Một');
    await store.rename(id, 'Hai');
    expect(await outbox(), [(id, ChangeKind.create), (id, ChangeKind.rename)]);
  });

  test('theo dõi thay đổi chưa gửi của một buổi', () async {
    final id = await record();
    final other = await record();
    await store.setRanked(other, true);
    expect(await store.watchPending(id).first, {ChangeKind.create});
    await database.delete(database.outbox).go();
    expect(await store.watchPending(id).first, isEmpty);
  });

  test('thay đổi và dòng Outbox cùng thành công hoặc cùng thất bại', () async {
    final id = await record();
    await database.customStatement(
      'CREATE TRIGGER full BEFORE INSERT ON outbox '
      "BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    await expectLater(store.rename(id, 'Tên mới'), throwsA(anything));
    await expectLater(store.setRanked(id, true), throwsA(anything));
    await expectLater(store.delete(id), throwsA(anything));
    final activity = (await store.watchFinished().first).single;
    expect(activity.name, isNot('Tên mới'));
    expect(activity.ranked, isFalse);
  });

  test('không bật xếp hạng cho buổi GPX', () async {
    final id = (await store.import(gpx(), Sport.run))!;
    await expectLater(store.setRanked(id, true), throwsStateError);
    expect((await store.watchFinished().first).single.ranked, isFalse);
  });
}
