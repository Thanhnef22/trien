import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/account/api_client.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/data/sync_engine.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/fake_api.dart';
import '../support/tracks.dart';

class Device {
  Device(this.api, this.database, {Duration retry = const Duration(minutes: 1)})
    : engine = SyncEngine(database, api, firstRetry: retry),
      store = ActivityStore(
        database,
        synced: true,
        fetchTrack: fetchTrackFrom(api),
      );

  final ApiClient api;
  final AppDatabase database;
  final SyncEngine engine;
  final ActivityStore store;

  Future<Activity> only() async => (await all()).single;
  Future<List<Activity>> all() => store.watchFinished().first;

  Future<String> record([DateTime? start]) async {
    final from = start ?? trackStart;
    final id = await store.start(Sport.run, from);
    for (final point in northLine(count: 40, stepM: 10, stepS: 4)) {
      await store.addPoint(id, point);
    }
    await store.finish(id, from.add(const Duration(minutes: 5)));
    return id;
  }
}

void main() {
  late FakeApi server;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<Device> device({Duration retry = const Duration(minutes: 1)}) async {
    final api = server.client();
    await api.setSession(server.newSession());
    final result = Device(
      api,
      AppDatabase(NativeDatabase.memory()),
      retry: retry,
    );
    addTearDown(() async {
      result.engine.stop();
      await result.database.close();
    });
    await result.engine.sync();
    return result;
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeApi();
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('kết thúc buổi thì tự tải lên, máy thứ hai thấy buổi đó', () async {
    final phone = await device();
    phone.engine.start();
    final id = await phone.record();
    await until(() => server.activities.containsKey(id));
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.synced);
    expect(await phone.store.unsentCount(), 0);

    final other = await (await device()).only();
    expect(other.id, id);
    expect(other.trackSaved, isFalse);
    expect(other.distanceM, 1234.5);
    expect(other.startedAt, trackStart);
    expect(other.elapsed, const Duration(minutes: 5));
  });

  test(
    'nhập GPX của buổi chưa tải đường đi về thì vẫn nhận ra trùng',
    () async {
      final phone = await device();
      final id = await phone.record();
      await phone.engine.sync();
      final points = await phone.store.pointsOf(id);
      final tablet = await device();
      expect((await tablet.only()).trackSaved, isFalse);

      final same = GpxTrack(points: points);
      expect(await tablet.store.import(same, Sport.run), isNull);
      expect(await tablet.all(), hasLength(1));

      // Người khác chạy cùng lúc thì vẫn nhập được.
      final other = GpxTrack(
        points: northLine(count: 30, stepM: 10, stepS: 4, fromS: 5),
      );
      expect(await tablet.store.import(other, Sport.run), isNotNull);
    },
  );

  test('mất phản hồi rồi gửi lại không tạo bản trùng', () async {
    final phone = await device();
    await phone.record();
    server.loseNextResponse();
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.waiting);
    expect(await phone.store.unsentCount(), 1);
    await phone.engine.sync();
    expect(server.activities, hasLength(1));
    expect(await phone.all(), hasLength(1));
    expect(await phone.store.unsentCount(), 0);
  });

  test('mất mạng thì chờ, có mạng thì tự gửi', () async {
    final phone = await device(retry: const Duration(milliseconds: 20));
    server.offline = true;
    await phone.record();
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.waiting);
    server.offline = false;
    await until(() => server.activities.isNotEmpty);
  });

  test('tắt app khi chưa gửi: mở lại vẫn gửi', () async {
    final phone = await device();
    server.offline = true;
    await phone.record();
    phone.engine.stop();
    server.offline = false;
    final reopened = SyncEngine(phone.database, phone.api);
    addTearDown(reopened.stop);
    reopened.start();
    await until(() => server.activities.isNotEmpty);
  });

  test('máy chủ từ chối buổi tập: buổi còn nguyên trên máy', () async {
    final phone = await device();
    final id = await phone.record();
    await phone.store.rename(id, 'Tên mới');
    server.rejectNextPut('validation_failed');
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.synced);
    expect((await phone.only()).uploadError, 'validation_failed');
    expect((await phone.only()).name, 'Tên mới');
    expect(await phone.store.pointsOf(id), hasLength(40));
    expect(await phone.store.unsentCount(), 0);

    await phone.store.rename(id, 'Tên khác');
    await phone.engine.sync();
    expect((await phone.only()).name, 'Tên khác');
    await phone.store.delete(id);
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.synced);
    expect(await phone.all(), isEmpty);
  });

  test('một buổi bị từ chối không chặn các buổi sau', () async {
    final phone = await device();
    await phone.record();
    final second = await phone.record(trackStart.add(const Duration(days: 1)));
    server.rejectNextPut('validation_failed');
    await phone.engine.sync();
    expect(server.activities.keys, [second]);
  });

  test('máy chủ hỏng thì giữ trong hàng đợi, không coi là từ chối', () async {
    final phone = await device();
    await phone.record();
    server.before = (_) async => FakeApi.error(500, 'internal_error');
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.failed);
    expect((await phone.only()).uploadError, isNull);
    expect(await phone.store.unsentCount(), 1);
  });

  test('xóa khi buổi đang tải lên: máy chủ không còn buổi đó', () async {
    final phone = await device();
    final id = await phone.record();
    server.before = (request) async {
      if (request.method == 'PUT') await phone.store.delete(id);
      return null;
    };
    await phone.engine.sync();
    expect(server.activities[id]!['deletedAt'], isNotNull);
    expect(await phone.all(), isEmpty);
  });

  test('đổi tên khi buổi đang tải lên: tên mới vẫn tới máy chủ', () async {
    final phone = await device();
    final id = await phone.record();
    server.before = (request) async {
      if (request.method == 'PUT') await phone.store.rename(id, 'Tên mới');
      return null;
    };
    await phone.engine.sync();
    expect((await phone.only()).name, 'Tên mới');
    expect(server.activities[id]!['name'], 'Tên mới');
  });

  test('máy này đổi tên, máy kia bật xếp hạng: giữ cả hai', () async {
    final phone = await device();
    final id = await phone.record();
    await phone.engine.sync();
    final tablet = await device();
    await phone.store.rename(id, 'Tên mới');
    await tablet.store.setRanked(id, true);
    await tablet.engine.sync();
    await phone.engine.sync();
    await tablet.engine.sync();
    for (final each in [phone, tablet]) {
      final activity = await each.only();
      expect((activity.name, activity.ranked), ('Tên mới', true));
    }
  });

  test('máy kia xóa thì máy này mất theo, kể cả khi đang sửa', () async {
    final phone = await device();
    final id = await phone.record();
    await phone.engine.sync();
    final tablet = await device();
    await tablet.store.delete(id);
    await tablet.engine.sync();
    await phone.store.rename(id, 'Tên mới');
    await phone.engine.sync();
    expect(await phone.all(), isEmpty);
    expect(await phone.store.unsentCount(), 0);
    expect(phone.engine.state.value, SyncState.synced);
  });

  test('nhận hết mọi trang, lần sau chỉ hỏi phần mới', () async {
    final phone = await device();
    for (var day = 0; day < 5; day++) {
      await phone.record(trackStart.add(Duration(days: day)));
    }
    await phone.engine.sync();
    final tablet = await device();
    expect(await tablet.all(), hasLength(5));
    server.log.clear();
    await tablet.engine.sync();
    expect(server.log, ['GET /sync']);
  });

  test(
    'mở buổi chưa có đường đi: tải, lưu lại, mở được khi mất mạng',
    () async {
      final phone = await device();
      final id = await phone.record();
      await phone.engine.sync();
      final tablet = await device();
      server.offline = true;
      await expectLater(
        tablet.store.summaryOf(id),
        throwsA(isA<NetworkFailure>()),
      );
      server.offline = false;
      final summaries = await Future.wait([
        tablet.store.summaryOf(id),
        tablet.store.summaryOf(id),
      ]);
      expect(summaries.first.distanceM, closeTo(390, 1));
      server.offline = true;
      expect(await tablet.store.pointsOf(id), hasLength(40));
      expect((await tablet.only()).trackSaved, isTrue);
    },
  );

  test('đồng bộ khi đang ghi không đụng tới buổi đang ghi', () async {
    final phone = await device();
    final id = await phone.store.start(Sport.run, trackStart);
    await phone.engine.sync();
    expect(server.activities, isEmpty);
    expect((await phone.store.recoverOpen())!.activity.id, id);
  });

  test('phiên hết hạn: việc chờ gửi còn nguyên', () async {
    final phone = await device();
    await phone.record();
    server.endSession();
    await phone.engine.sync();
    expect(phone.engine.state.value, SyncState.waiting);
    expect(await phone.store.unsentCount(), 1);
  });

  group('chuyển buổi của khách', () {
    late ActivityStore guest;
    setUp(() {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      guest = ActivityStore(database);
    });
    Future<String> record(DateTime start) async {
      final id = await guest.start(Sport.run, start);
      for (final point in northLine(count: 40, stepM: 10, stepS: 4)) {
        await guest.addPoint(id, point);
      }
      await guest.finish(id, start.add(const Duration(minutes: 5)));
      return id;
    }

    test('đủ điểm, đúng id, chạy lại không trùng, được tải lên', () async {
      final phone = await device();
      final id = await record(trackStart);
      final open = await guest.start(Sport.run, trackStart);
      expect(await guest.moveInto(phone.store), 1);
      expect(await guest.moveInto(phone.store), 0);
      expect((await phone.only()).id, id);
      expect(await phone.store.pointsOf(id), hasLength(40));
      expect((await phone.store.summaryOf(id)).distanceM, closeTo(390, 1));
      expect(await guest.watchFinished().first, isEmpty);
      expect((await guest.recoverOpen())!.activity.id, open);
      await phone.engine.sync();
      expect(server.tracks[id]!['points'], hasLength(40));
    });

    test('app tắt giữa lúc chuyển: không mất buổi nào', () async {
      final phone = await device();
      final ids = {
        await record(trackStart),
        await record(trackStart.add(const Duration(days: 1))),
      };
      await phone.database.customStatement(
        'CREATE TRIGGER full BEFORE INSERT ON activities '
        'WHEN (SELECT count(*) FROM activities) = 1 '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      );
      await expectLater(guest.moveInto(phone.store), throwsA(anything));
      expect({
        for (final activity in [
          ...await guest.watchFinished().first,
          ...await phone.all(),
        ])
          activity.id,
      }, ids);
      await phone.database.customStatement('DROP TRIGGER full');
      await guest.moveInto(phone.store);
      expect({for (final activity in await phone.all()) activity.id}, ids);
    });
  });
}
