import 'dart:io';

import '../data/activity_store.dart';
import '../data/database.dart';
import '../recording/location_source.dart';
import '../recording/recording_controller.dart';
import 'api_client.dart';

/// Dữ liệu trên máy và việc ghi buổi tập của một tài khoản, hoặc của khách.
class Workspace {
  Workspace(this.database, this.store, this.recording);

  static Future<Workspace> open({
    required AccountUser? user,
    required LocationSource source,
    Directory? folder,
  }) async {
    final database = await AppDatabase.open(userId: user?.id, folder: folder);
    final store = ActivityStore(database, synced: user != null);
    return Workspace(database, store, RecordingController(store, source));
  }

  final AppDatabase database;
  final ActivityStore store;
  final RecordingController recording;

  Future<void> close() {
    recording.dispose();
    return database.close();
  }
}
