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

  /// Chủ buổi tập cho phép tính xếp hạng.
  BoolColumn get ranked => boolean().withDefault(const Constant(false))();

  /// `false` khi buổi tập từ máy khác và chưa tải đường đi về máy này.
  BoolColumn get trackSaved => boolean().withDefault(const Constant(true))();

  /// Mã lỗi khi máy chủ từ chối buổi tập; buổi vẫn còn trên máy này.
  TextColumn get uploadError => text().nullable()();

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

enum ChangeKind { create, rename, rank, delete }

/// Thay đổi chưa gửi lên máy chủ. Không lưu nội dung: lúc gửi mới đọc buổi tập,
/// nên luôn gửi giá trị mới nhất. Không có khóa ngoại vì buổi có thể đã bị xóa.
@DataClassName('OutboxRow')
class Outbox extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get activityId => text()();
  TextColumn get kind => textEnum<ChangeKind>()();
}

/// Mốc đồng bộ đã nhận; chỉ có một dòng.
@DataClassName('SyncCursorRow')
class SyncCursor extends Table {
  IntColumn get id => integer()();
  IntColumn get revision => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Đoạn đường có kỷ lục của người dùng, giữ sẵn để đua khi mất mạng.
@DataClassName('RaceSegmentRow')
class RaceSegments extends Table {
  TextColumn get segmentId => text()();
  TextColumn get name => text()();
  TextColumn get sport => textEnum<Sport>()();

  /// JSON như máy chủ trả về.
  TextColumn get points => text()();
  TextColumn get activityId => text()();
  IntColumn get startedAt => integer()();

  /// JSON của `Ghost`; trống khi không dựng lại được kỷ lục.
  TextColumn get ghost => text().nullable()();

  @override
  Set<Column> get primaryKey => {segmentId};
}

@DriftDatabase(
  tables: [Activities, Legs, TrackPoints, Outbox, SyncCursor, RaceSegments],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Mỗi tài khoản một tệp; không có [userId] là tệp của khách.
  static Future<AppDatabase> open({String? userId, Directory? folder}) async =>
      AppDatabase(
        NativeDatabase.createInBackground(await _file(userId, folder)),
      );

  /// Chỉ gọi khi database của tài khoản đã đóng.
  static Future<void> deleteFor(String userId, {Directory? folder}) async {
    final file = await _file(userId, folder);
    for (final suffix in const ['', '-journal', '-wal', '-shm']) {
      final part = File('${file.path}$suffix');
      if (await part.exists()) await part.delete();
    }
  }

  static Future<File> _file(String? userId, Directory? folder) async => File(
    p.join(
      (folder ?? await getApplicationSupportDirectory()).path,
      userId == null ? 'trien.db' : 'trien_$userId.db',
    ),
  );

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(activities, activities.ranked);
        await m.addColumn(activities, activities.trackSaved);
        await m.addColumn(activities, activities.uploadError);
        await m.createTable(outbox);
        await m.createTable(syncCursor);
      }
      if (from < 3) await m.createTable(raceSegments);
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
