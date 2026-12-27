import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/tracks.dart';

DateTime at(int minutes) => trackStart.add(Duration(minutes: minutes));

void main() {
  late AppDatabase database;
  late ActivityStore store;

  // Test khôi phục đóng kết nối cũ rồi mới mở kết nối mới.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    store = ActivityStore(database);
  });
  tearDown(() => database.close());

  Future<void> addAll(String id, List<TrackPoint> points) async {
    for (final point in points) {
      await store.addPoint(id, point);
    }
  }

  Future<int> rowCount(String table) async {
    final row = await database
        .customSelect('SELECT COUNT(*) AS n FROM $table')
        .getSingle();
    return row.read<int>('n');
  }

  test('kết thúc thì lưu tổng số liệu', () async {
    final id = await store.start(Sport.run, trackStart);
    await addAll(id, northLine(count: 101, stepM: 10, stepS: 4));
    expect(await store.watchFinished().first, isEmpty);

    await store.finish(id, at(7));

    final activity = (await store.watchFinished().first).single;
    expect(activity.id, id);
    expect(activity.sport, Sport.run);
    expect(activity.startedAt, trackStart);
    expect(activity.endedAt, at(7));
    expect(activity.distanceM, closeTo(1000, 1));
    expect(activity.moving, const Duration(minutes: 7));
    expect(activity.elapsed, const Duration(minutes: 7));
    expect(activity.imported, isFalse);
    expect((await store.summaryOf(id)).distanceM, activity.distanceM);
  });

  test('tạm dừng tính vào elapsed, không tính vào moving', () async {
    final id = await store.start(Sport.run, at(0));
    await store.endLeg(id, 0, at(10));
    await store.startLeg(id, 1, at(15));
    await store.finish(id, at(25));

    final activity = (await store.watchFinished().first).single;
    expect(activity.moving, const Duration(minutes: 20));
    expect(activity.elapsed, const Duration(minutes: 25));
  });

  test('kết thúc lúc đang nghỉ thì buổi tập dừng ở chặng cuối', () async {
    final id = await store.start(Sport.run, at(0));
    await store.endLeg(id, 0, at(10));
    await store.finish(id, at(90));
    final activity = (await store.watchFinished().first).single;
    expect(activity.elapsed, const Duration(minutes: 10));
  });

  test('khôi phục từ tệp sau khi app bị tắt', () async {
    final folder = await Directory.systemTemp.createTemp('trien_test');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/trien.db');
    final before = AppDatabase(NativeDatabase(file));
    final recording = ActivityStore(before);
    final id = await recording.start(Sport.hike, trackStart);
    for (final point in northLine(
      count: 31,
      stepM: 5,
      stepS: 4,
      altitude: (i) => 10.0 + i,
    )) {
      await recording.addPoint(id, point);
    }
    await before.close();

    final after = AppDatabase(NativeDatabase(file));
    addTearDown(after.close);
    final open = (await ActivityStore(after).recoverOpen())!;

    expect(open.activity.id, id);
    expect(open.activity.sport, Sport.hike);
    expect(open.lastLeg, 0);
    expect(open.moving, const Duration(minutes: 2));
    expect(open.points, hasLength(31));
    expect(open.points.last.altitude, 40);
    expect(open.points.last.time, trackStart.add(const Duration(minutes: 2)));
  });

  test('khôi phục khi chưa có điểm nào', () async {
    await store.start(Sport.run, trackStart);
    final open = (await store.recoverOpen())!;
    expect(open.moving, Duration.zero);
    expect(open.points, isEmpty);
    await store.finish(open.activity.id, at(5));
    final activity = (await store.watchFinished().first).single;
    expect(activity.distanceM, 0);
    expect(activity.elapsed, Duration.zero);
  });

  test('không có buổi dang dở thì không khôi phục gì', () async {
    expect(await store.recoverOpen(), isNull);
    await store.finish(await store.start(Sport.run, at(0)), at(5));
    expect(await store.recoverOpen(), isNull);
  });

  test('không mở hai buổi cùng lúc', () async {
    await store.start(Sport.run, at(0));
    await expectLater(store.start(Sport.ride, at(1)), throwsStateError);
    expect(await rowCount('activities'), 1);
  });

  test('database tự chặn hai buổi cùng mở', () async {
    await store.start(Sport.run, at(0));
    await expectLater(
      database.customStatement(
        'INSERT INTO activities (id, sport, name, started_at, finished, '
        'distance_m, ascent_m, moving_ms, imported) '
        "VALUES ('x', 'run', 'x', 0, 0, 0, 0, 0, 0)",
      ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('xóa buổi tập xóa luôn điểm và chặng', () async {
    final id = await store.start(Sport.run, trackStart);
    await addAll(id, northLine(count: 3, stepM: 10, stepS: 4));
    await store.delete(id);
    for (final table in ['activities', 'track_points', 'legs']) {
      expect(await rowCount(table), 0, reason: table);
    }
  });

  test('đổi tên', () async {
    final id = await store.start(Sport.run, trackStart);
    await store.finish(id, at(5));
    await store.rename(id, 'Dốc nhà thờ');
    expect((await store.watchFinished().first).single.name, 'Dốc nhà thờ');
  });

  test('danh sách mới nhất trước', () async {
    for (final minutes in [0, 200, 100]) {
      final id = await store.start(Sport.run, at(minutes));
      await store.finish(id, at(minutes + 10));
    }
    final activities = await store.watchFinished().first;
    expect(activities.map((a) => a.startedAt), [at(200), at(100), at(0)]);
  });

  test('nhập GPX', () async {
    final points = [
      ...northLine(count: 51, stepM: 10, stepS: 4),
      ...northLine(count: 51, stepM: 10, stepS: 4, leg: 1, fromS: 600),
    ];
    final id = await store.import(
      GpxTrack(name: 'Hồ Tây', points: points),
      Sport.ride,
    );
    final activity = (await store.watchFinished().first).single;
    expect(activity.id, id);
    expect(activity.name, 'Hồ Tây');
    expect(activity.imported, isTrue);
    expect(activity.distanceM, closeTo(1000, 1));
    expect(activity.moving, const Duration(seconds: 400));
    expect(activity.elapsed, const Duration(seconds: 800));
    expect(await store.pointsOf(id!), hasLength(102));
  });

  test('nhập trùng trả null, kể cả buổi do app ghi', () async {
    final points = northLine(count: 20, stepM: 10, stepS: 4);
    final id = await store.start(
      Sport.run,
      trackStart.subtract(const Duration(seconds: 8)),
    );
    await addAll(id, points);
    await store.finish(id, at(5));

    expect(await store.import(GpxTrack(points: points), Sport.run), isNull);
    final other = northLine(count: 20, stepM: 10, stepS: 4, fromS: 4);
    expect(await store.import(GpxTrack(points: other), Sport.run), isNotNull);
  });

  test('nhập lỗi giữa chừng không để lại dữ liệu', () async {
    final broken = [
      ...northLine(count: 5, stepM: 10, stepS: 4),
      TrackPoint(lat: double.nan, lng: 0, accuracy: 0, time: at(3)),
    ];
    await expectLater(
      store.import(GpxTrack(points: broken), Sport.run),
      throwsA(anything),
    );
    for (final table in ['activities', 'track_points', 'legs']) {
      expect(await rowCount(table), 0, reason: table);
    }
  });

  test('tên mặc định theo giờ địa phương', () async {
    final names = {
      (Sport.run, 6): 'Chạy buổi sáng',
      (Sport.run, 11): 'Chạy buổi trưa',
      (Sport.ride, 13): 'Đạp xe buổi chiều',
      (Sport.run, 19): 'Chạy buổi tối',
      (Sport.hike, 3): 'Leo núi buổi tối',
    };
    for (final MapEntry(key: (sport, hour), value: name) in names.entries) {
      expect(defaultName(sport, DateTime(2026, 11, 29, hour).toUtc()), name);
    }
  });
}
