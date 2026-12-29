import 'package:drift/drift.dart' hide isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';

import '../support/tracks.dart';
import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;

void main() {
  final verifier = SchemaVerifier(GeneratedHelper());
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Database bản 1 có một buổi, rồi mở bằng app hiện tại.
  Future<AppDatabase> upgraded({required bool finished}) async {
    final schema = await verifier.schemaAt(1);
    final old = v1.DatabaseAtV1(schema.newConnection());
    final startMs = trackStart.millisecondsSinceEpoch;
    await old
        .into(old.activities)
        .insert(
          v1.ActivitiesCompanion.insert(
            id: 'a',
            sport: 'run',
            name: 'Chạy cũ',
            startedAt: startMs,
            endedAt: Value(finished ? startMs + 400000 : null),
            finished: finished ? 1 : 0,
            distanceM: 1000,
            ascentM: 12,
            movingMs: 400000,
            imported: 0,
          ),
        );
    await old
        .into(old.legs)
        .insert(
          v1.LegsCompanion.insert(
            activityId: 'a',
            leg: 0,
            startedAt: startMs,
            endedAt: Value(finished ? startMs + 400000 : null),
          ),
        );
    for (final point in northLine(count: 5, stepM: 10, stepS: 4)) {
      await old
          .into(old.trackPoints)
          .insert(
            v1.TrackPointsCompanion.insert(
              activityId: 'a',
              leg: 0,
              lat: point.lat,
              lng: point.lng,
              accuracy: point.accuracy,
              recordedAt: point.time.millisecondsSinceEpoch,
            ),
          );
    }
    await old.close();
    final database = AppDatabase(schema.newConnection());
    addTearDown(database.close);
    return database;
  }

  test('nâng từ bản 1 giữ nguyên buổi, chặng và điểm', () async {
    final store = ActivityStore(await upgraded(finished: true));
    final activity = (await store.watchFinished().first).single;
    expect(activity.name, 'Chạy cũ');
    expect(activity.distanceM, 1000);
    expect(activity.moving, const Duration(seconds: 400));
    expect(activity.ranked, isFalse);
    expect(activity.trackSaved, isTrue);
    expect(activity.uploadError, isNull);
    expect(await store.pointsOf('a'), hasLength(5));
    expect(await store.unsentCount(), 0);
  });

  test('nâng cấp khi đang có buổi dang dở vẫn khôi phục được', () async {
    final store = ActivityStore(await upgraded(finished: false));
    final open = (await store.recoverOpen())!;
    expect(open.activity.id, 'a');
    expect(open.points, hasLength(5));
    expect(open.moving, const Duration(seconds: 16));
  });

  test('cấu trúc sau nâng cấp giống database mới tạo', () async {
    final database = AppDatabase(await verifier.startAt(1));
    addTearDown(database.close);
    await verifier.migrateAndValidate(database, 3);
  });
}
