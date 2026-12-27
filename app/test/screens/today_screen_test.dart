import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/screens/record_screen.dart';

import '../support/activities.dart';
import '../support/harness.dart';

void main() {
  appTest('Hôm nay hiện buổi gần nhất và tổng tuần', (tester, app) async {
    // Hôm nay là Chủ nhật 29/11/2026.
    await saveRun(app.store, start: DateTime(2026, 11, 22, 7), name: 'Tuần cũ');
    await saveRun(
      app.store,
      start: DateTime(2026, 11, 23, 7),
      name: 'Đầu tuần',
    );
    await saveRun(
      app.store,
      start: DateTime(2026, 11, 29, 7, 42),
      name: 'Dốc cầu',
      km: 8.2,
    );
    await app.open();
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(find.textContaining('HÔM NAY 07:42'), findsOneWidget);
    expect(find.text('8,2'), findsOneWidget);
    expect(find.text('Tuần này 13,2 km'), findsOneWidget);
    expect(find.textContaining('2 buổi'), findsOneWidget);
    expect(find.text('Đầu tuần'), findsNothing);

    await app.tap(find.text('Dốc cầu'));
    expect(find.byType(DetailScreen), findsOneWidget);
  });

  appTest('chưa có buổi nào thì mời bắt đầu', (tester, app) async {
    await app.open();
    expect(find.bySemanticsLabel('Chưa có đường chạy'), findsOneWidget);
    await app.tap(find.text('Ghi buổi đầu tiên'));
    expect(find.byType(RecordScreen), findsOneWidget);
  });

  appTest('kết thúc buổi tập thì mở chi tiết', (tester, app) async {
    await app.open();
    await app.tap(find.text('Ghi buổi đầu tiên'));
    await app.tap(find.text('Bắt đầu'));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('finish'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await gesture.up();
    await app.settle();
    await app.tap(find.text('Lưu'));
    expect(find.byType(DetailScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    await saveHill(
      app.store,
      start: DateTime(2026, 11, 29, 7, 42),
      name: 'Một buổi chạy rất dài quanh hồ và lên đồi rồi quay về nhà',
    );
    await app.open(textScale: 1.3);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -600),
    );
    await app.settle();
    expect(tester.takeException(), isNull);
  });
}
