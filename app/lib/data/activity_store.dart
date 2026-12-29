import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../track/gpx.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import 'database.dart';
import 'track_json.dart';

class Activity {
  const Activity({
    required this.id,
    required this.sport,
    required this.name,
    required this.startedAt,
    required this.endedAt,
    required this.distanceM,
    required this.ascentM,
    required this.moving,
    required this.imported,
    this.ranked = false,
    this.trackSaved = true,
    this.uploadError,
  });

  final String id;
  final Sport sport;
  final String name;
  final DateTime startedAt;

  /// Trống khi buổi tập chưa kết thúc.
  final DateTime? endedAt;
  final double distanceM;
  final double ascentM;

  /// Không gồm lúc tạm dừng.
  final Duration moving;
  final bool imported;
  final bool ranked;

  /// `false` khi đường đi chưa được tải về máy này.
  final bool trackSaved;

  /// Mã lỗi khi máy chủ không nhận buổi tập này.
  final String? uploadError;

  /// Gồm cả lúc tạm dừng.
  Duration get elapsed => endedAt?.difference(startedAt) ?? Duration.zero;
}

/// Buổi tập còn dang dở từ lần mở app trước.
class OpenActivity {
  const OpenActivity({
    required this.activity,
    required this.points,
    required this.moving,
    required this.lastLeg,
  });

  final Activity activity;
  final List<TrackPoint> points;
  final Duration moving;
  final int lastLeg;
}

String defaultName(Sport sport, DateTime startedAt) {
  final verb = switch (sport) {
    Sport.run => 'Chạy',
    Sport.ride => 'Đạp xe',
    Sport.hike => 'Leo núi',
  };
  final part = switch (startedAt.toLocal().hour) {
    >= 4 && <= 10 => 'sáng',
    11 || 12 => 'trưa',
    >= 13 && <= 17 => 'chiều',
    _ => 'tối',
  };
  return '$verb buổi $part';
}

/// Tải đường đi của một buổi tập từ máy chủ.
typedef FetchTrack = Future<Map<String, dynamic>> Function(String id);

class ActivityStore {
  /// [synced]: ghi lại mọi thay đổi để gửi lên máy chủ.
  ActivityStore(this._db, {this.synced = false, this._fetchTrack});

  final AppDatabase _db;
  final bool synced;
  final FetchTrack? _fetchTrack;

  /// Ném [StateError] nếu còn buổi chưa kết thúc.
  Future<String> start(Sport sport, DateTime now) => _db.transaction(() async {
    if (await _openRow() != null) {
      throw StateError('Còn buổi tập chưa kết thúc');
    }
    final id = const Uuid().v4();
    await _db
        .into(_db.activities)
        .insert(
          ActivitiesCompanion.insert(
            id: id,
            sport: sport,
            name: defaultName(sport, now),
            startedAt: now.millisecondsSinceEpoch,
            finished: false,
            distanceM: 0,
            ascentM: 0,
            movingMs: 0,
            imported: false,
          ),
        );
    await startLeg(id, 0, now);
    return id;
  });

  Future<void> startLeg(String id, int leg, DateTime now) => _db
      .into(_db.legs)
      .insert(
        LegsCompanion.insert(
          activityId: id,
          leg: leg,
          startedAt: now.millisecondsSinceEpoch,
        ),
      );

  Future<void> endLeg(String id, int leg, DateTime now) =>
      (_db.update(_db.legs)
            ..where((row) => row.activityId.equals(id) & row.leg.equals(leg)))
          .write(LegsCompanion(endedAt: Value(now.millisecondsSinceEpoch)));

  Future<void> addPoint(String id, TrackPoint point) =>
      _db.into(_db.trackPoints).insert(_pointRow(id, point));

  Future<int> finishedCount() =>
      _db.activities.count(where: (row) => row.finished).getSingle();

  /// Đang tập thì chặng cuối dừng ở [now]; đang nghỉ thì buổi tập đã dừng từ
  /// lúc bắt đầu nghỉ.
  Future<void> finish(String id, DateTime now) => _db.transaction(() async {
    final last = (await _legsOf(id)).last;
    if (last.endedAt == null) await endLeg(id, last.leg, now);
    final legs = await _legsOf(id);
    final row = await (_db.select(
      _db.activities,
    )..where((row) => row.id.equals(id))).getSingle();
    final summary = TrackSummary.of(await _pointsOf(id), row.sport);
    await (_db.update(_db.activities)..where((row) => row.id.equals(id))).write(
      ActivitiesCompanion(
        finished: const Value(true),
        endedAt: Value(legs.last.endedAt),
        distanceM: Value(summary.distanceM),
        ascentM: Value(summary.ascentM),
        movingMs: Value(_moving(legs).inMilliseconds),
      ),
    );
    await _queue(id, ChangeKind.create);
  });

  /// Chỉ gọi khi mở app: chặng còn mở được đóng tại điểm GPS cuối cùng, vì
  /// không biết app bị tắt lúc nào sau đó.
  Future<OpenActivity?> recoverOpen() => _db.transaction(() async {
    final row = await _openRow();
    if (row == null) return null;
    final points = await _pointsOf(row.id);
    final last = (await _legsOf(row.id)).last;
    if (last.endedAt == null) {
      final seen = points.isNotEmpty && points.last.leg == last.leg
          ? points.last.time.millisecondsSinceEpoch
          : last.startedAt;
      await endLeg(row.id, last.leg, _time(max(seen, last.startedAt)));
    }
    return OpenActivity(
      activity: _activity(row),
      points: points,
      moving: _moving(await _legsOf(row.id)),
      lastLeg: last.leg,
    );
  });

  /// Mới nhất trước.
  Stream<List<Activity>> watchFinished() =>
      (_db.select(_db.activities)
            ..where((row) => row.finished)
            ..orderBy([(row) => OrderingTerm.desc(row.startedAt)]))
          .map(_activity)
          .watch();

  /// Tải đường đi về máy nếu chưa có, rồi tính số liệu.
  Future<TrackSummary> summaryOf(String id) async {
    final row = await (_db.select(
      _db.activities,
    )..where((row) => row.id.equals(id))).getSingle();
    return TrackSummary.of(await pointsOf(id), row.sport);
  }

  /// Tải đường đi về máy nếu chưa có.
  Future<List<TrackPoint>> pointsOf(String id) async {
    if (await find(id) case Activity(trackSaved: false)) {
      final (legs, points) = trackFromJson(id, await _fetchTrack!(id));
      await _db.transaction(() async {
        // Màn hình khác có thể đã tải xong, hoặc buổi vừa bị xóa.
        if (await find(id) case Activity(trackSaved: false)) {
          await _insertTrack(id, legs, points);
          await _write(id, const ActivitiesCompanion(trackSaved: Value(true)));
        }
      });
    }
    return _pointsOf(id);
  }

  Future<List<TrackPoint>> _pointsOf(String id) =>
      (_db.select(_db.trackPoints)
            ..where((row) => row.activityId.equals(id))
            ..orderBy([(row) => OrderingTerm.asc(row.id)]))
          .map(
            (row) => TrackPoint(
              lat: row.lat,
              lng: row.lng,
              altitude: row.altitude,
              accuracy: row.accuracy,
              time: _time(row.recordedAt),
              leg: row.leg,
            ),
          )
          .get();

  Future<void> rename(String id, String name) =>
      _edit(id, ChangeKind.rename, ActivitiesCompanion(name: Value(name)));

  /// Ném [StateError] nếu buổi nhập từ GPX, vì tệp có thể bị sửa.
  Future<void> setRanked(String id, bool ranked) => _db.transaction(() async {
    final row = await (_db.select(
      _db.activities,
    )..where((row) => row.id.equals(id))).getSingle();
    if (row.imported) throw StateError('Buổi nhập từ GPX không được xếp hạng');
    await _edit(
      id,
      ChangeKind.rank,
      ActivitiesCompanion(ranked: Value(ranked)),
    );
  });

  Future<void> _edit(String id, ChangeKind kind, ActivitiesCompanion changes) =>
      _db.transaction(() async {
        await _write(id, changes);
        await _queue(id, kind);
      });

  Future<int> _write(String id, ActivitiesCompanion changes) => (_db.update(
    _db.activities,
  )..where((row) => row.id.equals(id))).write(changes);

  /// Điểm và chặng bị xóa theo khóa ngoại.
  Future<void> delete(String id) => _db.transaction(() async {
    final finished = await (_db.delete(
      _db.activities,
    )..where((row) => row.id.equals(id) & row.finished)).go();
    if (finished > 0) return _queue(id, ChangeKind.delete);
    // Buổi đang ghi chưa từng được gửi.
    await (_db.delete(_db.activities)..where((row) => row.id.equals(id))).go();
  });

  /// Ghi trong cùng giao dịch với thay đổi. Dòng mới thay dòng cũ cùng loại, để
  /// thay đổi làm trong lúc đang gửi không bị coi là đã gửi.
  Future<void> _queue(String id, ChangeKind kind) async {
    if (!synced) return;
    await (_db.delete(_db.outbox)..where(
          (row) =>
              row.activityId.equals(id) &
              (kind == ChangeKind.delete
                  ? const Constant(true)
                  : row.kind.equalsValue(kind)),
        ))
        .go();
    await _db
        .into(_db.outbox)
        .insert(OutboxCompanion.insert(activityId: id, kind: kind));
  }

  /// Thay đổi của một buổi tập chưa gửi lên máy chủ.
  Stream<Set<ChangeKind>> watchPending(String id) =>
      (_db.select(_db.outbox)..where((row) => row.activityId.equals(id)))
          .map((row) => row.kind)
          .watch()
          .map((kinds) => kinds.toSet());

  /// Số buổi tập còn thay đổi chưa gửi.
  Future<int> unsentCount() async {
    final count = _db.outbox.activityId.count(distinct: true);
    final query = _db.selectOnly(_db.outbox)..addColumns([count]);
    return (await query.map((row) => row.read(count)!).getSingle());
  }

  /// Trả `null` nếu buổi này đã có.
  Future<String?> import(GpxTrack track, Sport sport) async {
    final points = track.points;
    await _fetchTracksAround(points.first.time, points.last.time);
    return _db.transaction(() async {
      if (await _hasTrack(points)) return null;

      final id = const Uuid().v4();
      final legs = <int, LegRow>{};
      for (final point in points) {
        final time = point.time.millisecondsSinceEpoch;
        final leg = legs[point.leg];
        legs[point.leg] = LegRow(
          activityId: id,
          leg: point.leg,
          startedAt: min(leg?.startedAt ?? time, time),
          endedAt: max(leg?.endedAt ?? time, time),
        );
      }
      final summary = TrackSummary.of(points, sport);
      final startedAt = legs.values.map((leg) => leg.startedAt).reduce(min);
      await _db
          .into(_db.activities)
          .insert(
            ActivitiesCompanion.insert(
              id: id,
              sport: sport,
              name: track.name ?? defaultName(sport, _time(startedAt)),
              startedAt: startedAt,
              endedAt: Value(
                legs.values.map((leg) => leg.endedAt!).reduce(max),
              ),
              finished: true,
              distanceM: summary.distanceM,
              ascentM: summary.ascentM,
              movingMs: _moving(legs.values).inMilliseconds,
              imported: true,
            ),
          );
      await _insertTrack(id, legs.values, points);
      await _queue(id, ChangeKind.create);
      return id;
    });
  }

  /// Buổi mới đồng bộ về chưa có điểm nào để so trùng, nên tải trước.
  Future<void> _fetchTracksAround(DateTime from, DateTime to) async {
    final ids =
        await (_db.select(_db.activities)..where(
              (row) =>
                  row.trackSaved.not() &
                  row.startedAt.isSmallerOrEqualValue(
                    from.millisecondsSinceEpoch,
                  ) &
                  row.endedAt.isBiggerOrEqualValue(to.millisecondsSinceEpoch),
            ))
            .map((row) => row.id)
            .get();
    for (final id in ids) {
      await pointsOf(id);
    }
  }

  Future<void> _insertTrack(
    String id,
    Iterable<LegRow> legs,
    List<TrackPoint> points,
  ) => _db.batch((batch) {
    batch.insertAll(_db.legs, legs);
    batch.insertAll(_db.trackPoints, [
      for (final point in points) _pointRow(id, point),
    ]);
  });

  /// Chuyển mọi buổi đã xong sang [target], giữ nguyên id. Lưu ở đích xong mới
  /// xóa ở đây, nên dừng giữa chừng không mất buổi nào. Trả số buổi đã chuyển.
  Future<int> moveInto(ActivityStore target) async {
    final rows = await (_db.select(
      _db.activities,
    )..where((row) => row.finished)).get();
    for (final row in rows) {
      final legs = await _legsOf(row.id);
      final points = await _pointsOf(row.id);
      await target._db.transaction(() async {
        if (await target.find(row.id) != null) return;
        await target._db.into(target._db.activities).insert(row);
        await target._insertTrack(row.id, legs, points);
        await target._queue(row.id, ChangeKind.create);
      });
      await delete(row.id);
    }
    return rows.length;
  }

  Future<Activity?> find(String id) => (_db.select(
    _db.activities,
  )..where((row) => row.id.equals(id))).map(_activity).getSingleOrNull();

  Future<Map<String, dynamic>> trackJson(String id) async =>
      trackToJson(await _legsOf(id), await _pointsOf(id));

  /// Máy chủ không nhận buổi này, nên các thay đổi khác của nó cũng thôi gửi.
  Future<void> markRejected(String id, String code) async {
    await _write(id, ActivitiesCompanion(uploadError: Value(code)));
    await (_db.delete(_db.outbox)..where(
          (row) =>
              row.activityId.equals(id) &
              row.kind.equalsValue(ChangeKind.delete).not(),
        ))
        .go();
  }

  /// Chép bản ghi của máy chủ về, trừ phần còn thay đổi chưa gửi trên máy này.
  Future<void> applyRecord(Map<String, dynamic> record) async {
    final id = record['id'] as String;
    if (record['deletedAt'] != null) {
      await (_db.delete(
        _db.activities,
      )..where((row) => row.id.equals(id))).go();
      await (_db.delete(
        _db.outbox,
      )..where((row) => row.activityId.equals(id))).go();
      return;
    }
    final pending = await (_db.select(
      _db.outbox,
    )..where((row) => row.activityId.equals(id))).map((row) => row.kind).get();
    if (pending.contains(ChangeKind.delete)) return;
    int time(String key) =>
        DateTime.parse(record[key] as String).millisecondsSinceEpoch;
    final row = ActivitiesCompanion.insert(
      id: id,
      sport: Sport.values.byName(record['sport'] as String),
      name: record['name'] as String,
      startedAt: time('startedAt'),
      endedAt: Value(time('endedAt')),
      finished: true,
      distanceM: (record['distanceM'] as num).toDouble(),
      ascentM: (record['ascentM'] as num).toDouble(),
      movingMs: record['movingMs'] as int,
      imported: record['imported'] as bool,
      ranked: Value(record['ranked'] as bool),
      uploadError: const Value(null),
    );
    final updated = await _write(
      id,
      row.copyWith(
        name: pending.contains(ChangeKind.rename) ? const Value.absent() : null,
        ranked: pending.contains(ChangeKind.rank) ? const Value.absent() : null,
      ),
    );
    if (updated == 0) {
      await _db
          .into(_db.activities)
          .insert(row.copyWith(trackSaved: const Value(false)));
    }
  }

  /// Cùng một buổi khi có điểm ở đúng thời điểm đầu và cuối, tính đến mili
  /// giây. Không so số điểm: tệp xuất ra đã bỏ các điểm có sai số lớn.
  Future<bool> _hasTrack(List<TrackPoint> points) async {
    final table = _db.trackPoints;
    Future<Set<String>> withPointAt(DateTime time) async {
      final query = _db.selectOnly(table, distinct: true)
        ..addColumns([table.activityId])
        ..where(table.recordedAt.equals(time.millisecondsSinceEpoch));
      return (await query.map((row) => row.read(table.activityId)!).get())
          .toSet();
    }

    final first = await withPointAt(points.first.time);
    if (first.isEmpty) return false;
    return first.intersection(await withPointAt(points.last.time)).isNotEmpty;
  }

  Future<ActivityRow?> _openRow() => (_db.select(
    _db.activities,
  )..where((row) => row.finished.not())).getSingleOrNull();

  Future<List<LegRow>> _legsOf(String id) =>
      (_db.select(_db.legs)
            ..where((row) => row.activityId.equals(id))
            ..orderBy([(row) => OrderingTerm.asc(row.leg)]))
          .get();
}

Duration _moving(Iterable<LegRow> legs) => Duration(
  milliseconds: legs.fold(
    0,
    (total, leg) => total + (leg.endedAt ?? leg.startedAt) - leg.startedAt,
  ),
);

TrackPointsCompanion _pointRow(String id, TrackPoint point) =>
    TrackPointsCompanion.insert(
      activityId: id,
      leg: point.leg,
      lat: point.lat,
      lng: point.lng,
      altitude: Value(point.altitude),
      accuracy: point.accuracy,
      recordedAt: point.time.millisecondsSinceEpoch,
    );

Activity _activity(ActivityRow row) => Activity(
  id: row.id,
  sport: row.sport,
  name: row.name,
  startedAt: _time(row.startedAt),
  endedAt: row.endedAt == null ? null : _time(row.endedAt!),
  distanceM: row.distanceM,
  ascentM: row.ascentM,
  moving: Duration(milliseconds: row.movingMs),
  imported: row.imported,
  ranked: row.ranked,
  trackSaved: row.trackSaved,
  uploadError: row.uploadError,
);

DateTime _time(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
