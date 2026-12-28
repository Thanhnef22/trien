import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/ribbon/ribbon_view.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/screens/logbook_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/harness.dart';

class FailingStore extends ActivityStore {
  FailingStore(super.db);

  static bool broken = true;

  @override
  Stream<List<Activity>> watchFinished() =>
      broken ? Stream.error(StateError('hỏng')) : super.watchFinished();
}

void main() {
  const screen = Scaffold(body: LogbookScreen());

  appTest('Nhật ký xếp mới nhất trước, chạm mở chi tiết', (tester, app) async {
    await saveRun(app.store, start: DateTime(2026, 11, 27, 16), name: 'Cũ');
    await saveHill(
      app.store,
      start: DateTime(2026, 11, 28, 6),
      name: 'Mới',
      sport: Sport.hike,
    );
    await app.open(home: screen);
    expect(
      tester.getTopLeft(find.text('Mới')).dy,
      lessThan(tester.getTopLeft(find.text('Cũ')).dy),
    );
    expect(find.textContaining('LEO NÚI · HÔM QUA 06:00'), findsOneWidget);
    await app.tap(find.text('Cũ'));
    expect(find.byType(DetailScreen), findsOneWidget);
  });

  appTest('dải 7 ngày tính theo ngày địa phương', (tester, app) async {
    await saveRun(
      app.store,
      start: DateTime(2026, 11, 28, 23, 50),
      name: 'Khuya',
    );
    await app.open(home: screen);
    expect(find.bySemanticsLabel('Thứ Bảy, 28/11: 5,0 km'), findsOneWidget);
    expect(find.bySemanticsLabel('Chủ nhật, 29/11: nghỉ'), findsOneWidget);
  });

  appTest('mỗi buổi có dải nhỏ', (tester, app) async {
    await saveHill(app.store, start: DateTime(2026, 11, 28, 6), name: 'Đồi');
    await app.open(home: screen);
    RibbonView ribbon() => tester.widget(find.byType(RibbonView));
    // Dải được tính ở isolate khác nên phải chờ thời gian thật.
    for (var i = 0; i < 50 && ribbon().summary == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(ribbon().summary?.distanceM, greaterThan(9000));
  });

  appTest('chưa có buổi nào', (tester, app) async {
    await app.open(home: screen);
    expect(find.text('Chưa có buổi tập nào'), findsOneWidget);
  });

  appTest('đọc dữ liệu lỗi thì có nút thử lại', store: FailingStore.new, (
    tester,
    app,
  ) async {
    FailingStore.broken = true;
    await app.open(home: screen);
    expect(find.text('Không đọc được dữ liệu'), findsOneWidget);
    FailingStore.broken = false;
    await app.tap(find.text('Thử lại'));
    expect(find.text('Chưa có buổi tập nào'), findsOneWidget);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    await saveRun(
      app.store,
      start: DateTime(2026, 11, 29, 6),
      name: 'Một buổi chạy rất dài quanh hồ và lên đồi',
      km: 42.2,
    );
    await app.open(home: screen, textScale: 1.3);
    expect(tester.takeException(), isNull);
  });

  appTest('Nhật ký không tự tải đường đi', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await app.fromServer('Dốc cầu');
    await app.open(home: Scaffold(body: LogbookScreen()));
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(app.server.log.where((line) => line.endsWith('track')), isEmpty);
  });
}
