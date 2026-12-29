import 'dart:io';

import '../app/options.dart';
import '../data/activity_store.dart';
import '../data/database.dart';
import '../data/sync_engine.dart';
import '../race/coach.dart';
import '../race/race_store.dart';
import '../recording/location_source.dart';
import '../recording/recording_controller.dart';
import '../segments/segment_api.dart';
import 'api_client.dart';

/// Dữ liệu trên máy và việc ghi buổi tập của một tài khoản, hoặc của khách.
class Workspace {
  Workspace(
    this.database,
    this.store,
    this.recording, {
    this.sync,
    this.segments,
    this.races,
  });

  static Future<Workspace> open({
    required AccountUser? user,
    required ApiClient? api,
    required LocationSource source,
    required Options options,
    Directory? folder,
  }) async {
    final database = await AppDatabase.open(userId: user?.id, folder: folder);
    if (user == null || api == null) {
      final store = ActivityStore(database);
      return Workspace(
        database,
        store,
        RecordingController(store, source, coach: Coach(options)),
      );
    }
    final store = ActivityStore(
      database,
      synced: true,
      fetchTrack: fetchTrackFrom(api),
    );
    final sync = SyncEngine(database, api);
    final segments = SegmentApi(api);
    final races = RaceStore(
      database,
      store,
      segments,
      wanted: () => options[Option.race],
    )..follow(sync.state);
    return Workspace(
      database,
      store,
      RecordingController(store, source, coach: Coach(options, races: races)),
      sync: sync,
      segments: segments,
      races: races,
    );
  }

  final AppDatabase database;
  final ActivityStore store;
  final RecordingController recording;

  /// Trống khi là khách.
  final SyncEngine? sync;
  final SegmentApi? segments;
  final RaceStore? races;

  Future<void> close() {
    sync?.stop();
    races?.stop();
    recording.dispose();
    return database.close();
  }
}
