import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/app/app_scope.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/main.dart';
import 'package:trien/recording/recording_controller.dart';

import 'fake_source.dart';
import 'fonts.dart';

class Harness {
  Harness._(
    this.tester,
    this.store,
    this.source,
    this.recording,
    this.theme,
    this.now,
  );

  final WidgetTester tester;
  final ActivityStore store;
  final FakeSource source;
  final RecordingController recording;
  final ThemeController theme;
  final DateTime Function() now;

  /// Mở cả app, hoặc chỉ [home] nếu có.
  Future<void> open({Widget? home, double textScale = 1}) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    await tester.pumpWidget(
      AppScope(
        store: store,
        recording: recording,
        theme: theme,
        now: now,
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
  Size size = const Size(402, 874),
}) => testWidgets(name, (tester) async {
  await tester.runAsync(loadFonts);
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final database = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  final activities = store(database);
  final source = FakeSource();
  // Trưa Chủ nhật 29/11/2026, rồi chạy theo đồng hồ giả của test.
  final opened = tester.binding.clock.now();
  DateTime now() => DateTime(
    2026,
    11,
    29,
    12,
  ).add(tester.binding.clock.now().difference(opened));
  final recording = RecordingController(activities, source, now: now);
  final theme = ThemeController(await SharedPreferences.getInstance());
  await body(
    tester,
    Harness._(tester, activities, source, recording, theme, now),
  );
  await tester.pumpWidget(const SizedBox());
  recording.dispose();
  // Đóng ngoài giờ giả, nếu không sẽ chờ mãi.
  await tester.runAsync(database.close);
}, timeout: const Timeout(Duration(seconds: 20)));
