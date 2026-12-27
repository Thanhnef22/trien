import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/screens/month_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/harness.dart';

void main() {
  const screen = Scaffold(body: MonthScreen());

  appTest('chuyển tháng, không đi quá tháng hiện tại', (tester, app) async {
    await saveRun(app.store, start: DateTime(2026, 11, 3, 6), name: 'a', km: 8);
    await saveRun(app.store, start: DateTime(2026, 10, 3, 6), name: 'b', km: 3);
    await app.open(home: screen);
    expect(find.text('Tháng 11'), findsOneWidget);
    expect(find.text('8,0'), findsOneWidget);
    IconButton next() => tester.widget(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right_rounded),
        matching: find.byType(IconButton),
      ),
    );
    expect(next().onPressed, isNull);

    await app.tap(find.byTooltip('Tháng trước'));
    expect(find.text('Tháng 10'), findsOneWidget);
    expect(find.text('3,0'), findsOneWidget);
    await app.tap(find.byTooltip('Tháng sau'));
    expect(find.text('Tháng 11'), findsOneWidget);
    expect(next().onPressed, isNull);
  });

  appTest('sang năm khác thì ghi rõ năm', (tester, app) async {
    await app.open(home: screen);
    for (var i = 0; i < 11; i++) {
      await app.tap(find.byTooltip('Tháng trước'));
    }
    expect(find.text('Tháng 12/2025'), findsOneWidget);
  });

  appTest('hình tháng đọc được bằng trình đọc màn hình', (tester, app) async {
    await saveRun(app.store, start: DateTime(2026, 11, 3, 6), name: 'a', km: 8);
    await app.open(home: screen);
    expect(
      find.bySemanticsLabel(
        'Tháng 11: 1 ngày có tập, dài nhất Thứ Ba, 3/11 với 8,0 km',
      ),
      findsOneWidget,
    );
  });

  appTest('không tràn ở màn nhỏ, chữ to', size: const Size(360, 640), (
    tester,
    app,
  ) async {
    for (final sport in Sport.values) {
      await saveRun(
        app.store,
        start: DateTime(2026, 11, 3 + sport.index, 6),
        name: 'x',
        km: 120.5,
        sport: sport,
      );
    }
    await app.open(home: screen, textScale: 1.3);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await app.settle();
    expect(tester.takeException(), isNull);
  });
}
