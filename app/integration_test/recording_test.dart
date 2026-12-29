import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trien/account/account_controller.dart';
import 'package:trien/account/workspace.dart';
import 'package:trien/app/app_scope.dart';
import 'package:trien/app/options.dart';
import 'package:trien/app/theme_controller.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/data/database.dart';
import 'package:trien/main.dart';
import 'package:trien/recording/recording_controller.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/track/gpx.dart';

import '../test/support/fake_source.dart';
import '../test/support/tracks.dart';

/// Chạy trên máy ảo với GPS giả và database trong bộ nhớ:
/// `flutter test integration_test`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ghi, nghỉ, ghi tiếp, kết thúc, xem lại, nhập lại báo trùng', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    final store = ActivityStore(database);
    final source = FakeSource();
    var now = trackStart;
    final recording = RecordingController(store, source, now: () => now);
    addTearDown(database.close);
    addTearDown(recording.dispose);

    /// Đồng hồ khi ghi không đứng yên nên không dùng `pumpAndSettle`.
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await settle();
    }

    Future<void> walk(int fromM, int fromS) async {
      final points = northLine(
        count: 101,
        stepM: 10,
        stepS: 3,
        fromM: fromM.toDouble(),
        fromS: fromS,
      );
      for (final point in points) {
        now = point.time;
        source.emit(point);
        await tester.pump();
      }
    }

    final preferences = await SharedPreferences.getInstance();
    final account = AccountController(
      preferences,
      null,
      open: (_) async => Workspace(database, store, recording),
    );
    await account.restore();
    await tester.pumpWidget(
      AppRoot(
        account: account,
        theme: ThemeController(preferences),
        options: Options(preferences),
        now: () => now,
        child: const TrienApp(),
      ),
    );
    await settle();
    await tap('Ghi buổi đầu tiên');
    await tap('Bắt đầu');
    await walk(0, 0);
    await tap('Tạm dừng');
    now = now.add(const Duration(minutes: 5));
    await tap('Tiếp tục');
    await walk(1000, 600);

    final hold = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('finish'))),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await hold.up();
    await settle();

    expect(find.byType(DetailScreen), findsOneWidget);
    expect(find.text('2,0'), findsOneWidget);
    final activity = (await store.watchFinished().first).single;
    expect(activity.distanceM, closeTo(2000, 30));

    await tester.tap(find.byTooltip('Quay lại'));
    await settle();
    await tap('NHẬT KÝ');
    expect(find.text(activity.name), findsOneWidget);

    final exported = writeGpx(
      name: activity.name,
      sport: activity.sport,
      points: await store.pointsOf(activity.id),
    );
    final again = readGpx(utf8.encode(exported));
    expect(await store.import(again, again.sport!), isNull);
  });
}
