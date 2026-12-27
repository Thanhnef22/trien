import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/app/theme.dart';
import 'package:trien/ribbon/ribbon_view.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';

import '../support/fonts.dart';
import '../support/tracks.dart';

final hill = TrackSummary.of(hillLoop(), Sport.run);

Widget frame(Widget child, {bool dark = false}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: dark ? TrienTheme.dark : TrienTheme.light,
  home: Scaffold(
    body: Center(child: SizedBox(width: 400, height: 384, child: child)),
  ),
);

void main() {
  setUpAll(loadFonts);

  /// Hình đang hiện, để so trước và sau khi kéo.
  CustomPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(RibbonView),
          matching: find.byType(CustomPaint),
        ),
      )
      .last
      .painter!;

  testWidgets('kéo ngang làm đổi góc xoay', (tester) async {
    await tester.pumpWidget(
      frame(RibbonView(summary: hill, sport: Sport.run, interactive: true)),
    );
    final before = painter(tester);
    await tester.pumpWidget(
      frame(RibbonView(summary: hill, sport: Sport.run, interactive: true)),
    );
    expect(painter(tester).shouldRepaint(before), isFalse);

    await tester.drag(find.byType(RibbonView), const Offset(80, 0));
    await tester.pump();
    expect(painter(tester).shouldRepaint(before), isTrue);
  });

  testWidgets('không tương tác thì kéo không xoay', (tester) async {
    await tester.pumpWidget(frame(RibbonView(summary: hill, sport: Sport.run)));
    final before = painter(tester);
    await tester.drag(find.byType(RibbonView), const Offset(80, 0));
    await tester.pump();
    expect(painter(tester).shouldRepaint(before), isFalse);
  });

  testWidgets('có nhãn cho trình đọc màn hình', (tester) async {
    await tester.pumpWidget(
      frame(
        RibbonView(
          summary: hill,
          sport: Sport.run,
          semanticLabel: 'Đường chạy 10,2 km',
        ),
      ),
    );
    expect(find.bySemanticsLabel('Đường chạy 10,2 km'), findsOneWidget);
    await tester.pumpWidget(
      frame(const RibbonView(summary: null, sport: Sport.run)),
    );
    expect(find.bySemanticsLabel('Chưa có đường chạy'), findsOneWidget);
  });

  testWidgets('vẽ được ở ô rất nhỏ', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TrienTheme.light,
        home: Center(
          child: SizedBox(
            width: 20,
            height: 10,
            child: RibbonView(summary: hill, sport: Sport.run),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  // Mỗi hệ điều hành vẽ chữ khác nhau một chút.
  group('ảnh chuẩn', skip: !Platform.isWindows, () {
    Future<void> golden(WidgetTester tester, String name, Widget child) async {
      tester.view
        ..physicalSize = const Size(800, 800)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(child);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    }

    testWidgets('sáng', (tester) async {
      final view = RibbonView(summary: hill, sport: Sport.run);
      await golden(tester, 'light', frame(view));
    });
    testWidgets('tối', (tester) async {
      final view = RibbonView(summary: hill, sport: Sport.ride);
      await golden(tester, 'dark', frame(view, dark: true));
    });
    testWidgets('trống', (tester) async {
      const view = RibbonView(summary: null, sport: Sport.run);
      await golden(tester, 'empty', frame(view));
    });
    testWidgets('nhỏ', (tester) async {
      final view = Center(
        child: SizedBox(
          width: 118,
          height: 92,
          child: RibbonView(
            summary: hill,
            sport: Sport.hike,
            showPlinth: false,
          ),
        ),
      );
      await golden(tester, 'mini', frame(view));
    });
  });
}
