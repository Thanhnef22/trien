import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/account/account_controller.dart';
import 'package:trien/account/workspace.dart';
import 'package:trien/app/app_scope.dart';
import 'package:trien/app/options.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/app/voice.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/data/sync_engine.dart';
import 'package:trien/main.dart';
import 'package:trien/race/coach.dart';
import 'package:trien/race/race_store.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/segments/segment_api.dart';

import 'activities.dart';
import 'fake_api.dart';
import 'fake_source.dart';
import 'fonts.dart';

class FakeVoice extends Voice {
  final said = <String>[];

  @override
  Future<bool> available() async => true;

  @override
  Future<void> speak(String text) async => said.add(text);
}

/// Ghi lại địa chỉ ảnh bản đồ app định tải; không gọi mạng.
class FakeTiles extends TileProvider {
  FakeTiles(this.asked, {this.broken = false});

  final List<String> asked;

  /// Máy chủ bản đồ hỏng.
  final bool broken;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    asked.add(getTileUrl(coordinates, options));
    return MemoryImage(broken ? Uint8List(1) : TileProvider.transparentImage);
  }
}

class Harness {
  Harness._(
    this.tester,
    this.account,
    this.source,
    this.theme,
    this.now,
    this.server,
    this.options,
    this.voice,
  );

  final WidgetTester tester;
  final AccountController account;
  final FakeSource source;
  final ThemeController theme;
  final DateTime Function() now;
  final FakeApi server;
  final Options options;
  final FakeVoice voice;
  final tiles = (asked: <String>[]);
  bool brokenTiles = false;

  ActivityStore get store => account.workspace.store;
  RecordingController get recording => account.workspace.recording;

  /// Mở cả app, hoặc chỉ [home] nếu có.
  Future<void> open({Widget? home, double textScale = 1}) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    await tester.pumpWidget(
      AppRoot(
        account: account,
        theme: theme,
        options: options,
        now: now,
        mapTiles: () => FakeTiles(tiles.asked, broken: brokenTiles),
        child: TrienApp(home: home),
      ),
    );
    await settle();
  }

  /// Không dùng `pumpAndSettle`: đồng hồ khi ghi không bao giờ đứng yên.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Không dùng `first`: việc hủy đăng ký không xong trong giờ giả.
  Future<List<Activity>> saved() async {
    var result = <Activity>[];
    final subscription = store.watchFinished().listen((v) => result = v);
    await settle();
    unawaited(subscription.cancel());
    return result;
  }

  /// Lưu một buổi rồi bỏ khỏi máy, như vừa nhận từ máy chủ mà chưa có đường
  /// đi.
  Future<String> fromServer(String name) async {
    final id = await saveRun(
      store,
      start: DateTime(2026, 11, 29, 8),
      name: name,
    );
    await account.workspace.sync!.sync();
    await account.workspace.database.customStatement('DELETE FROM activities');
    await store.applyRecord(server.activities[id]!);
    return id;
  }

  /// Chờ việc chạy ở isolate khác, theo thời gian thật.
  Future<void> waitFor(Finder finder) async {
    for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await settle();
    }
  }

  Future<void> tap(Finder finder) async {
    await tester.tap(finder);
    await settle();
  }
}

/// Test với database thật trong bộ nhớ, GPS giả và đồng hồ giả.
void appTest(
  String name,
  Future<void> Function(WidgetTester tester, Harness app) body, {
  ActivityStore Function(AppDatabase database) store = ActivityStore.new,
  bool hasServer = true,
  String? signedInAs,
  Size size = const Size(402, 874),
}) => testWidgets(name, (tester) async {
  await tester.runAsync(loadFonts);
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final source = FakeSource();
  // Trưa Chủ nhật 29/11/2026, rồi chạy theo đồng hồ giả của test.
  final opened = tester.binding.clock.now();
  DateTime now() => DateTime(
    2026,
    11,
    29,
    12,
  ).add(tester.binding.clock.now().difference(opened));
  final workspaces = <String?, Workspace>{};
  final server = FakeApi();
  final api = server.client();
  if (signedInAs != null) await api.setSession(server.newSession(signedInAs));
  final preferences = await SharedPreferences.getInstance();
  final options = Options(preferences);
  final voice = FakeVoice();
  final account = AccountController(
    preferences,
    hasServer ? api : null,
    open: (user) async {
      if (workspaces[user?.id] case final opened?) return opened;
      final database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      final activities = user == null
          ? store(database)
          : ActivityStore(
              database,
              synced: true,
              fetchTrack: fetchTrackFrom(api),
            );
      final segments = user == null ? null : SegmentApi(api);
      final sync = user == null ? null : SyncEngine(database, api);
      final races = segments == null
          ? null
          : (RaceStore(
              database,
              activities,
              segments,
              wanted: () => options[Option.race],
            )..follow(sync!.state));
      final workspace = _TestWorkspace(
        database,
        activities,
        RecordingController(
          activities,
          source,
          now: now,
          coach: Coach(options, races: races, voice: voice),
        ),
        sync: sync,
        segments: segments,
        races: races,
      );
      return workspaces[user?.id] = workspace;
    },
    deleteDatabase: (_) async {},
  );
  await account.restore();
  await body(
    tester,
    Harness._(
      tester,
      account,
      source,
      ThemeController(preferences),
      now,
      server,
      options,
      voice,
    ),
  );
  await tester.pumpWidget(const SizedBox());
  for (final workspace in workspaces.values) {
    workspace.sync?.stop();
    workspace.races?.stop();
    workspace.recording.dispose();
    // Đóng ngoài giờ giả, nếu không sẽ chờ mãi.
    await tester.runAsync(workspace.database.close);
  }
}, timeout: const Timeout(Duration(seconds: 20)));

/// Đóng ở cuối test, vì đóng database trong giờ giả sẽ chờ mãi.
class _TestWorkspace extends Workspace {
  _TestWorkspace(
    super.database,
    super.store,
    super.recording, {
    super.sync,
    super.segments,
    super.races,
  });

  @override
  Future<void> close() async {}
}
