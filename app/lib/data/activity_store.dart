import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../track/gpx.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import 'database.dart';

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

class ActivityStore {
  ActivityStore(this._db);

  final AppDatabase _db;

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

  /// Đang tập thì chặng cuối dừng ở [now]; đang nghỉ thì buổi tập đã dừng từ
  /// lúc bắt đầu nghỉ.
  Future<void> finish(String id, DateTime now) => _db.transaction(() async {
    final last = (await _legsOf(id)).last;
    if (last.endedAt == null) await endLeg(id, last.leg, now);
    final legs = await _legsOf(id);
    final row = await (_db.select(
      _db.activities,
    )..where((row) => row.id.equals(id))).getSingle();
    final summary = TrackSummary.of(await pointsOf(id), row.sport);
    await (_db.update(_db.activities)..where((row) => row.id.equals(id))).write(
      ActivitiesCompanion(
        finished: const Value(true),
        endedAt: Value(legs.last.endedAt),
        distanceM: Value(summary.distanceM),
        ascentM: Value(summary.ascentM),
        movingMs: Value(_moving(legs).inMilliseconds),
      ),
    );
  });

  /// Chỉ gọi khi mở app: chặng còn mở được đóng tại điểm GPS cuối cùng, vì
  /// không biết app bị tắt lúc nào sau đó.
  Future<OpenActivity?> recoverOpen() => _db.transaction(() async {
    final row = await _openRow();
    if (row == null) return null;
    final points = await pointsOf(row.id);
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

  Future<TrackSummary> summaryOf(String id) async {
    final row = await (_db.select(
      _db.activities,
    )..where((row) => row.id.equals(id))).getSingle();
    return TrackSummary.of(await pointsOf(id), row.sport);
  }

  Future<List<TrackPoint>> pointsOf(String id) =>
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
      (_db.update(_db.activities)..where((row) => row.id.equals(id))).write(
        ActivitiesCompanion(name: Value(name)),
      );

  /// Điểm và chặng bị xóa theo khóa ngoại.
  Future<void> delete(String id) =>
      (_db.delete(_db.activities)..where((row) => row.id.equals(id))).go();

  /// Trả `null` nếu buổi này đã có.
  Future<String?> import(GpxTrack track, Sport sport) =>
      _db.transaction(() async {
        final points = track.points;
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
        await _db.batch((batch) {
          batch.insertAll(_db.legs, legs.values);
          batch.insertAll(_db.trackPoints, [
            for (final point in points) _pointRow(id, point),
          ]);
        });
        return id;
      });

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
);

DateTime _time(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
