import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/recording/location_source.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/track/track_point.dart';

import '../support/tracks.dart';

class FakeSource implements LocationSource {
  LocationProblem? problem;
  int watched = 0;
  StreamController<TrackPoint>? _points;

  bool get watching => _points?.hasListener ?? false;

  @override
  Future<LocationProblem?> prepare() async => problem;

  @override
  Stream<TrackPoint> watch(Sport sport) {
    watched++;
    return (_points = StreamController(sync: true)).stream;
  }

  void emit(TrackPoint point) => _points!.add(point);
  void fail() => _points!.addError(StateError('GPS tắt'));
  void end() => _points!.close();
}

class BrokenStore extends ActivityStore {
  BrokenStore(super.db);

  bool broken = false;

  @override
  Future<void> addPoint(String id, TrackPoint point) => broken
      ? Future.error(StateError('đầy bộ nhớ'))
      : super.addPoint(id, point);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Chạy với đồng hồ giả; [later] cho thời gian trôi và chờ việc nền xong.
  void run(
    String name,
    void Function(
      RecordingController controller,
      FakeSource source,
      BrokenStore store,
      void Function(int seconds) later,
    )
    body,
  ) => test(
    name,
    () => fakeAsync((async) {
      final database = AppDatabase(NativeDatabase.memory());
      final store = BrokenStore(database);
      final source = FakeSource();
      final controller = RecordingController(
        store,
        source,
        now: () => trackStart.add(async.elapsed),
      );
      body(controller, source, store, (seconds) {
        async.elapse(Duration(seconds: seconds));
        async.flushMicrotasks();
      });
      controller.dispose();
      unawaited(database.close());
      async.elapse(const Duration(seconds: 1));
    }),
  );

  /// Mỗi giây một điểm, cách nhau 3,5 m.
  void walk(
    FakeSource source,
    void Function(int) later, {
    required int from,
    required int count,
  }) {
    for (final point in northLine(
      count: count,
      stepM: 3.5,
      stepS: 1,
      fromM: from * 3.5,
      fromS: from,
    )) {
      source.emit(point);
      later(1);
    }
  }

  T now<T>(Future<T> future, void Function(int) later) {
    late T result;
    unawaited(future.then((value) => result = value));
    later(0);
    return result;
  }

  /// Không dùng `first`: nó chờ hủy đăng ký, việc này không xong trong giờ giả.
  List<Activity> finished(ActivityStore store, void Function(int) later) {
    var result = <Activity>[];
    final subscription = store.watchFinished().listen((v) => result = v);
    later(0);
    unawaited(subscription.cancel());
    return result;
  }

  run('điểm được lưu trước khi màn hình cập nhật', (c, source, store, later) {
    now(c.start(Sport.run), later);
    final id = now(store.recoverOpen(), later)!.activity.id;
    final saved = <int>[];
    c.addListener(() {
      final distance = c.distanceM;
      unawaited(
        store.pointsOf(id).then((points) {
          if (distance > 0) saved.add(points.length);
        }),
      );
    });
    walk(source, later, from: 0, count: 3);
    expect(c.distanceM, closeTo(7, 0.1));
    expect(c.signal, GpsSignal.good);
    expect(saved.first, greaterThanOrEqualTo(2));
  });

  run('thiếu quyền thì không tạo buổi tập', (c, source, store, later) {
    source.problem = LocationProblem.denied;
    expect(now(c.start(Sport.run), later), LocationProblem.denied);
    expect(c.phase, RecordingPhase.idle);
    expect(now(store.recoverOpen(), later), isNull);
  });

  run('bấm bắt đầu hai lần chỉ tạo một buổi', (c, source, store, later) {
    unawaited(c.start(Sport.run));
    expect(now(c.start(Sport.ride), later), isNull);
    expect(c.sport, Sport.run);
    expect(source.watched, 1);
  });

  run('điểm đến lúc tạm dừng bị bỏ', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 10);
    final distance = c.distanceM;
    unawaited(c.pause());
    source.emit(northLine(count: 1, stepM: 0, stepS: 0, fromS: 11).single);
    later(60);
    expect(c.phase, RecordingPhase.paused);
    expect(c.distanceM, distance);
    expect(c.moving, const Duration(seconds: 10));
    expect(source.watching, isFalse);
  });

  run('tiếp tục thì đường và giờ cộng tiếp', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 10);
    unawaited(c.pause());
    later(50);
    now(c.resume(), later);
    walk(source, later, from: 60, count: 10);
    final id = now(c.finish(), later);
    expect(c.phase, RecordingPhase.idle);
    final activity = finished(store, later).single;
    expect(activity.id, id);
    expect(activity.moving, const Duration(seconds: 20));
    expect(activity.elapsed, const Duration(seconds: 70));
    // Khoảng cách lúc nghỉ không tính.
    expect(activity.distanceM, closeTo(63, 0.5));
    expect(now(store.pointsOf(id), later).last.leg, 1);
  });

  run('10 giây không có điểm thì báo đang tìm', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 3);
    later(8);
    expect(c.signal, GpsSignal.good);
    later(2);
    expect(c.signal, GpsSignal.searching);
    expect(c.moving, const Duration(seconds: 13));
  });

  run('điểm sai số lớn không tính là có tín hiệu', (c, source, store, later) {
    now(c.start(Sport.run), later);
    source.emit(northLine(count: 1, stepM: 0, stepS: 1, accuracy: 80).single);
    later(1);
    expect(c.signal, GpsSignal.searching);
  });

  run('tắt GPS giữa buổi rồi bật lại', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 5);
    source.fail();
    expect(c.signal, GpsSignal.off);
    expect(c.phase, RecordingPhase.recording);
    later(30);
    expect(c.signal, GpsSignal.off);
    // Hủy đăng ký sẽ tắt dịch vụ nền, Android có thể không cho bật lại.
    expect(source.watched, 1);
    walk(source, later, from: 35, count: 5);
    expect(c.signal, GpsSignal.good);
    expect(c.distanceM, closeTo(39 * 3.5, 0.5));
  });

  run('luồng GPS đóng thì mở lại sau 3 giây', (c, source, store, later) {
    now(c.start(Sport.run), later);
    source.end();
    expect(c.signal, GpsSignal.off);
    later(3);
    expect(source.watched, 2);
    walk(source, later, from: 3, count: 2);
    expect(c.signal, GpsSignal.good);
  });

  run('kết thúc khi chưa có điểm nào', (c, source, store, later) {
    now(c.start(Sport.run), later);
    later(90);
    expect(c.tooShort, isTrue);
    now(c.finish(), later);
    expect(finished(store, later), hasLength(1));
  });

  run('đủ 100 m và 1 phút thì không còn quá ngắn', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 59);
    expect(c.distanceM, greaterThan(100));
    expect(c.tooShort, isTrue);
    later(1);
    expect(c.tooShort, isFalse);
  });

  run('bỏ buổi tập thì xóa dữ liệu', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 3);
    now(c.discard(), later);
    expect(c.phase, RecordingPhase.idle);
    expect(source.watching, isFalse);
    expect(now(store.recoverOpen(), later), isNull);
    expect(now(c.start(Sport.ride), later), isNull);
    expect(c.phase, RecordingPhase.recording);
    expect(c.distanceM, 0);
  });

  run('khôi phục rồi tiếp tục ở chặng mới', (c, source, store, later) {
    now(c.start(Sport.hike), later);
    walk(source, later, from: 0, count: 11);
    final distance = c.distanceM;

    final next = RecordingController(
      store,
      source,
      now: () => trackStart.add(const Duration(minutes: 5)),
    );
    expect(now(next.restore(), later), isTrue);
    expect(next.phase, RecordingPhase.paused);
    expect(next.sport, Sport.hike);
    expect(next.distanceM, distance);
    expect(next.moving, const Duration(seconds: 10));
    now(next.resume(), later);
    walk(source, later, from: 300, count: 2);
    expect(next.distanceM, closeTo(distance + 3.5, 0.1));
    final open = now(store.recoverOpen(), later)!;
    expect(open.lastLeg, 1);
    expect(open.points.last.leg, 1);
    next.dispose();
  });

  run('không có buổi dang dở', (c, source, store, later) {
    expect(now(c.restore(), later), isFalse);
    expect(c.phase, RecordingPhase.idle);
  });

  run('ghi lỗi thì báo, không mất các điểm trước', (c, source, store, later) {
    now(c.start(Sport.run), later);
    walk(source, later, from: 0, count: 5);
    final distance = c.distanceM;
    store.broken = true;
    walk(source, later, from: 5, count: 2);
    expect(c.saveFailed, isTrue);
    expect(c.distanceM, distance);
    store.broken = false;
    walk(source, later, from: 7, count: 1);
    expect(c.saveFailed, isFalse);
    expect(c.distanceM, closeTo(24.5, 0.1));
    final id = now(c.finish(), later);
    expect(now(store.pointsOf(id), later), hasLength(6));
  });
}
