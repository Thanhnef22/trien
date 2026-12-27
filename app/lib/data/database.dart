import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../track/track_point.dart';

part 'database.g.dart';

/// Mọi thời điểm là mili giây UTC.
@DataClassName('ActivityRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX one_open_activity ON activities (finished) '
  'WHERE finished = 0',
)
@TableIndex(name: 'activities_by_start', columns: {#startedAt})
class Activities extends Table {
  TextColumn get id => text()();
  TextColumn get sport => textEnum<Sport>()();
  TextColumn get name => text()();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();
  BoolColumn get finished => boolean()();

  /// Số liệu tổng, tính khi kết thúc để danh sách không phải đọc mọi điểm.
  RealColumn get distanceM => real()();
  RealColumn get ascentM => real()();
  IntColumn get movingMs => integer()();
  BoolColumn get imported => boolean()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Khoảng thời gian đang tập giữa hai lần tạm dừng. Lưu riêng vì đồng hồ vẫn
/// chạy khi GPS chưa có tín hiệu.
@DataClassName('LegRow')
class Legs extends Table {
  TextColumn get activityId =>
      text().references(Activities, #id, onDelete: KeyAction.cascade)();
  IntColumn get leg => integer()();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {activityId, leg};
}

/// Điểm gốc từ GPS, kể cả điểm sẽ bị lọc, để tính lại được khi đổi quy tắc.
@DataClassName('TrackPointRow')
@TableIndex(name: 'track_points_by_activity', columns: {#activityId, #id})
class TrackPoints extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get activityId =>
      text().references(Activities, #id, onDelete: KeyAction.cascade)();
  IntColumn get leg => integer()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  RealColumn get altitude => real().nullable()();
  RealColumn get accuracy => real()();
  IntColumn get recordedAt => integer()();
}

@DriftDatabase(tables: [Activities, Legs, TrackPoints])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  static Future<AppDatabase> open() async {
    final folder = await getApplicationSupportDirectory();
    return AppDatabase(
      NativeDatabase.createInBackground(File(p.join(folder.path, 'trien.db'))),
    );
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
