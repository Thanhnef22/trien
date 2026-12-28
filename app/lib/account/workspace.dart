import 'dart:io';

import '../data/activity_store.dart';
import '../data/database.dart';
import '../data/sync_engine.dart';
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
  });

  static Future<Workspace> open({
    required AccountUser? user,
    required ApiClient? api,
    required LocationSource source,
    Directory? folder,
  }) async {
    final database = await AppDatabase.open(userId: user?.id, folder: folder);
    if (user == null || api == null) {
      final store = ActivityStore(database);
      return Workspace(database, store, RecordingController(store, source));
    }
    final store = ActivityStore(
      database,
      synced: true,
      fetchTrack: fetchTrackFrom(api),
    );
    return Workspace(
      database,
      store,
      RecordingController(store, source),
      sync: SyncEngine(database, api),
      segments: SegmentApi(api),
    );
  }

  final AppDatabase database;
  final ActivityStore store;
  final RecordingController recording;

  /// Trống khi là khách.
  final SyncEngine? sync;
  final SegmentApi? segments;

  Future<void> close() {
    sync?.stop();
    recording.dispose();
    return database.close();
  }
}
