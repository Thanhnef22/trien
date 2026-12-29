import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../data/activity_store.dart';
import '../data/database.dart';
import '../data/sync_engine.dart';
import '../segments/segment_api.dart';
import '../track/track_point.dart';
import 'course.dart';

/// Một đoạn đường và kỷ lục để đua, đã nằm trên máy.
class Race {
  const Race({required this.name, required this.course, required this.ghost});

  final String name;
  final Course course;
  final Ghost ghost;
}

/// Giữ sẵn trên máy những đoạn người dùng có kỷ lục, để mất mạng vẫn đua được.
class RaceStore {
  RaceStore(this._db, this._activities, this._api, {required this._wanted});

  final AppDatabase _db;
  final ActivityStore _activities;
  final SegmentApi _api;

  /// Tắt đua thì không tải gì.
  final bool Function() _wanted;
  ValueListenable<SyncState>? _sync;
  Future<void>? _running;

  /// Cập nhật sau mỗi lần đồng bộ xong.
  void follow(ValueListenable<SyncState> sync) =>
      (_sync = sync).addListener(_synced);

  void stop() => _sync?.removeListener(_synced);

  void _synced() {
    if (_sync!.value == SyncState.synced) unawaited(refresh());
  }

  /// Không bao giờ ném lỗi: không cập nhật được thì đua với bản đang có.
  Future<void> refresh() => _running ??= _refresh().whenComplete(() {
    _running = null;
  });

  Future<void> _refresh() async {
    if (!_wanted()) return;
    try {
      final records = await _api.records();
      final saved = {
        for (final row in await _db.select(_db.raceSegments).get())
          row.segmentId: row,
      };
      for (final record in records) {
        final old = saved.remove(record.segmentId);
        if (old == null ||
            old.activityId != record.activityId ||
            old.startedAt != record.startedAt.millisecondsSinceEpoch) {
          await _save(record);
        }
      }
      // Kỷ lục không còn: tắt xếp hạng, xóa buổi, hoặc đoạn đã bị xóa.
      await (_db.delete(
        _db.raceSegments,
      )..where((row) => row.segmentId.isIn(saved.keys))).go();
    } on Object {
      return;
    }
  }

  Future<void> _save(SegmentRecord record) async {
    // Buổi chưa đồng bộ về máy; lần sau sẽ có.
    if (await _activities.find(record.activityId) == null) return;
    final ghost = Ghost.of(
      _course(record.points),
      await _activities.pointsOf(record.activityId),
      startedAt: record.startedAt,
      finishedAt: record.finishedAt,
      sport: record.sport,
    );
    await _db
        .into(_db.raceSegments)
        .insertOnConflictUpdate(
          RaceSegmentRow(
            segmentId: record.segmentId,
            name: record.name,
            sport: record.sport,
            points: jsonEncode(record.points),
            activityId: record.activityId,
            startedAt: record.startedAt.millisecondsSinceEpoch,
            ghost: ghost == null ? null : jsonEncode(ghost.toJson()),
          ),
        );
  }

  Future<List<Race>> load(Sport sport) async {
    final rows =
        await (_db.select(_db.raceSegments)..where(
              (row) => row.sport.equalsValue(sport) & row.ghost.isNotNull(),
            ))
            .get();
    return [
      for (final row in rows)
        Race(
          name: row.name,
          course: _course((jsonDecode(row.points) as List).cast()),
          ghost: Ghost.fromJson(jsonDecode(row.ghost!) as Map<String, dynamic>),
        ),
    ];
  }

  static Course _course(List<List<dynamic>> points) => Course([
    for (final point in points)
      (lat: (point[0] as num).toDouble(), lng: (point[1] as num).toDouble()),
  ]);
}
