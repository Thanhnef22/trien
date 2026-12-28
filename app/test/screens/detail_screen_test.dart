import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

class FailingStore extends ActivityStore {
  FailingStore(super.db);

  static bool broken = true;

  @override
  Future<List<TrackPoint>> pointsOf(String id) =>
      broken ? Future.error(StateError('hỏng')) : super.pointsOf(id);
}

void main() {
  final sunday = DateTime(2026, 11, 29, 7, 42);

  /// Mở chi tiết từ một màn hình khác, để kiểm tra được việc quay về.
  Future<void> open(
    Harness app,
    String id, {
    ShareFile? share,
    double textScale = 1,
  }) async {
    await app.open(
      textScale: textScale,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  DetailScreen(activityId: id, share: share ?? shareFile),
            ),
          ),
          child: const Text('mở'),
        ),
      ),
    );
    await app.tap(find.text('mở'));
  }

  appTest('Chi tiết có bốn số liệu và pace từng km', (tester, app) async {
    final id = await saveRun(
      app.store,
      start: sunday,
      name: 'Dốc cầu',
      km: 3.4,
    );
    await open(app, id);
    for (final text in ['3,4', '17:00', '5:00', 'Dốc cầu']) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    for (final legend in ['QUÃNG ĐƯỜNG', 'LEO', 'THỜI GIAN', 'PHÚT/KM']) {
      expect(find.text(legend), findsOneWidget);
    }
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await app.settle();
    for (final split in ['0–1', '1–2', '2–3', '3–3,4']) {
      expect(find.text(split), findsOneWidget);
    }
  });

  appTest('buổi một điểm vẫn mở được', (tester, app) async {
    final id = await app.store.start(Sport.run, trackStart);
    await app.store.finish(id, trackStart.add(const Duration(minutes: 1)));
    await open(app, id);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Chưa có đường chạy'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Xuất GPX'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(button.onPressed, isNull);
  });

  appTest('đổi tên: bỏ khoảng trắng thừa, không cho trống, tối đa 60 ký tự', (
    tester,
    app,
  ) async {
    final id = await saveRun(app.store, start: sunday, name: 'Cũ');
    await open(app, id);
    Future<void> openRename() async {
      await app.tap(find.byTooltip('Tùy chọn'));
      await app.tap(find.text('Đổi tên'));
    }

    await openRename();
    await tester.enterText(find.byType(TextField), '   ');
    await app.settle();
    await app.tap(find.text('Lưu tên'));
    expect((await app.saved()).single.name, 'Cũ');
    await tester.enterText(find.byType(TextField), '  Dốc   cầu  ');
    await app.settle();
    await app.tap(find.text('Lưu tên'));
    expect((await app.saved()).single.name, 'Dốc cầu');
    expect(find.text('Dốc cầu'), findsWidgets);

    await openRename();
    await tester.enterText(find.byType(TextField), 'a' * 80);
    await app.settle();
    await app.tap(find.text('Lưu tên'));
    expect((await app.saved()).single.name, 'a' * 60);
  });

  appTest('xóa phải xác nhận rồi quay về', (tester, app) async {
    final id = await saveRun(app.store, start: sunday, name: 'Dốc cầu');
    await open(app, id);
    await app.tap(find.byTooltip('Tùy chọn'));
    await app.tap(find.text('Xóa'));
    await app.tap(find.text('Giữ lại'));
    expect(await app.saved(), hasLength(1));
    await app.tap(find.byTooltip('Tùy chọn'));
    await app.tap(find.text('Xóa'));
    await app.tap(find.text('Xóa buổi tập'));
    expect(await app.saved(), isEmpty);
    expect(find.text('mở'), findsOneWidget);
    expect(find.byType(DetailScreen), findsNothing);
  });

  appTest('xuất rồi nhập lại vẫn ra đúng quãng đường', (tester, app) async {
    final id = await app.store.start(Sport.run, trackStart);
    final good = northLine(count: 100, stepM: 10, stepS: 4);
    for (final point in good) {
      await app.store.addPoint(id, point);
      // GPS yếu: lệch ngang khoảng 15 m, app đã bỏ khi tính.
      await app.store.addPoint(
        id,
        TrackPoint(
          lat: point.lat,
          lng: point.lng + 0.00015,
          altitude: point.altitude,
          accuracy: 80,
          time: point.time.add(const Duration(seconds: 2)),
        ),
      );
    }
    await app.store.finish(id, good.last.time);
    final before = (await app.saved()).single.distanceM;
    expect(before, closeTo(990, 1));

    late String contents;
    await open(app, id, share: (_, text) async => contents = text);
    await app.tap(find.text('Xuất GPX'));
    final track = readGpx(utf8.encode(contents));
    expect(await app.store.import(track, Sport.run), isNull);
    await app.store.delete(id);
    await app.store.import(track, Sport.run);
    expect((await app.saved()).single.distanceM, closeTo(before, 1));
  });

  appTest('xuất GPX gọi chia sẻ với tệp .gpx', (tester, app) async {
    final id = await saveRun(app.store, start: sunday, name: 'Dốc/cầu: 1');
    late String name;
    late String contents;
    await open(
      app,
      id,
      share: (file, text) async {
        name = file;
        contents = text;
      },
    );
    await app.tap(find.text('Xuất GPX'));
    expect(name, 'Dốc-cầu- 1.gpx');
    final track = readGpx(utf8.encode(contents));
    expect(track.name, 'Dốc/cầu: 1');
    expect(track.sport, Sport.run);
    expect(track.points, hasLength(501));
    // Nhập lại chính tệp vừa xuất phải bị coi là trùng.
    expect(await app.store.import(track, Sport.run), isNull);
  });

  appTest('chia sẻ lỗi thì báo', (tester, app) async {
    final id = await saveRun(app.store, start: sunday, name: 'Dốc cầu');
    await open(app, id, share: (_, _) => Future.error(StateError('x')));
    await app.tap(find.text('Xuất GPX'));
    expect(find.textContaining('Chưa xuất được'), findsOneWidget);
  });

  appTest('đọc dữ liệu lỗi thì có nút thử lại', store: FailingStore.new, (
    tester,
    app,
  ) async {
    FailingStore.broken = false;
    final id = await saveRun(app.store, start: sunday, name: 'Dốc cầu');
    FailingStore.broken = true;
    await open(app, id);
    expect(find.text('Không đọc được dữ liệu'), findsOneWidget);
    FailingStore.broken = false;
    await app.tap(find.text('Thử lại'));
    expect(find.text('LEO'), findsOneWidget);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    final id = await saveRun(
      app.store,
      start: sunday,
      name: 'Một buổi đạp xe rất dài quanh hồ và lên đồi',
      km: 101.3,
      sport: Sport.ride,
    );
    await open(app, id, textScale: 1.3);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await app.settle();
    expect(tester.takeException(), isNull);
  });

  appTest(
    'buổi chưa có đường đi: mất mạng thì thử lại được',
    signedInAs: 'an',
    (tester, app) async {
      final id = await app.fromServer('Dốc cầu');
      app.server.offline = true;
      await app.open(home: DetailScreen(activityId: id));
      expect(find.text('Dốc cầu'), findsOneWidget);
      expect(find.text('Chưa tải được đường đi'), findsOneWidget);
      app.server.offline = false;
      await app.tap(find.text('Thử lại'));
      expect(find.text('ĐỘ CAO'), findsOneWidget);
    },
  );

  appTest('buổi bị máy chủ từ chối nói rõ chỉ có trên máy', signedInAs: 'an', (
    tester,
    app,
  ) async {
    app.server.rejectNextPut('validation_failed');
    final id = await saveRun(
      app.store,
      start: DateTime(2026, 11, 29, 8),
      name: 'Dốc cầu',
    );
    await app.account.workspace.sync!.sync();
    await app.open(home: DetailScreen(activityId: id));
    expect(
      find.text('Buổi này không tải lên được nên chỉ có trên máy này.'),
      findsOneWidget,
    );
  });
}
