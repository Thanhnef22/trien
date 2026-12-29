import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/screens/new_segment_screen.dart';
import 'package:trien/screens/segment_screen.dart';
import 'package:trien/widgets/controls.dart';
import 'package:trien/widgets/profile_chart.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';

void main() {
  const promise =
      'Mọi người dùng Triền sẽ thấy hình dạng và vị trí đoạn này. '
      'Tạo xong không sửa được đường đi.';

  Future<void> open(Harness app, String id, {double textScale = 1}) => app.open(
    home: NewSegmentScreen(activityId: id),
    textScale: textScale,
  );

  RangeSlider slider(WidgetTester tester) =>
      tester.widget(find.byType(RangeSlider));
  Future<void> choose(
    WidgetTester tester,
    Harness app,
    double from,
    double to,
  ) async {
    slider(tester).onChanged!(RangeValues(from, to));
    await app.settle();
  }

  Future<void> name(WidgetTester tester, Harness app, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await app.settle();
  }

  bool canCreate(WidgetTester tester) =>
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed !=
      null;

  appTest('chọn khoảng, đặt tên, tạo đoạn', signedInAs: 'an', (
    tester,
    app,
  ) async {
    Map<String, dynamic>? sent;
    app.server.before = (request) async {
      if (request.url.path.endsWith('/segments')) {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
      }
      return null;
    };
    final id = await recordRun(app.store);
    await open(app, id);
    expect(find.text(promise), findsOneWidget);
    await choose(tester, app, 500, 1100);
    expect(find.text('Từ km 0,50 đến km 1,10'), findsOneWidget);
    expect(find.text('0,60'), findsOneWidget);
    expect(canCreate(tester), isFalse);
    await name(tester, app, '  Dốc   cầu ');
    await app.tap(find.byType(PrimaryButton));
    expect(sent, {
      'id': isA<String>(),
      'activityId': id,
      'name': 'Dốc cầu',
      'fromM': 500,
      'toM': 1100,
    });
    expect(app.server.segments, hasLength(1));
    // Mở luôn đoạn vừa tạo.
    expect(find.byType(SegmentScreen), findsOneWidget);
    expect(find.byType(NewSegmentScreen), findsNothing);
  });

  appTest('vùng riêng tư tô mờ, không chọn được', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    final chart = tester.widget<ProfileChart>(find.byType(ProfileChart));
    expect(chart.open!.single.fromM, closeTo(205, 10));
    expect(chart.open!.single.toM, closeTo(2795, 10));
    await choose(tester, app, 0, 3000);
    expect(slider(tester).values.start, closeTo(205, 10));
    expect(slider(tester).values.end, closeTo(2795, 10));
    expect(
      find.text('200 m quanh nơi bắt đầu và kết thúc được giữ kín.'),
      findsOneWidget,
    );
  });

  appTest('khoảng chọn sẵn cách mép vùng giữ kín 100 m', signedInAs: 'an', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await app.open(home: NewSegmentScreen(activityId: id));
    final chart = tester.widget<ProfileChart>(find.byType(ProfileChart));
    final open = chart.open!.single;
    expect(chart.selection!.fromM, closeTo(open.fromM + 100, 0.1));
    expect(chart.selection!.toM, closeTo(open.toM - 100, 0.1));
  });

  appTest('dưới 300 m hoặc qua chỗ tạm dừng: nói lý do', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store, pauseAtM: 1500));
    await name(tester, app, 'Dốc cầu');
    expect(canCreate(tester), isTrue);
    await choose(tester, app, 500, 790);
    expect(find.text('Đoạn phải dài ít nhất 300 m.'), findsOneWidget);
    expect(canCreate(tester), isFalse);
    await choose(tester, app, 1000, 2000);
    expect(
      find.text('Khoảng này đi qua chỗ tạm dừng hoặc vùng giữ kín.'),
      findsOneWidget,
    );
    expect(canCreate(tester), isFalse);
    await choose(tester, app, 1600, 2000);
    expect(canCreate(tester), isTrue);
  });

  appTest('trên 20 km thì nói lý do', signedInAs: 'an', (tester, app) async {
    final id = await saveRun(
      app.store,
      start: DateTime(2026, 11, 29, 8),
      name: 'Dài',
      km: 22,
    );
    await open(app, id);
    await name(tester, app, 'Dốc cầu');
    expect(canCreate(tester), isTrue);
    await choose(tester, app, 500, 20_600);
    expect(find.text('Đoạn dài nhất là 20 km.'), findsOneWidget);
    expect(canCreate(tester), isFalse);
  });

  appTest('buổi quá ngắn thì không tạo được đoạn', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store, km: 0.6));
    expect(
      find.text('Buổi này không có chỗ nào đủ 300 m nằm ngoài vùng giữ kín.'),
      findsOneWidget,
    );
    expect(find.byType(RangeSlider), findsNothing);
  });

  appTest('buổi không có độ cao vẫn tạo được đoạn', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store, withAltitude: false));
    await name(tester, app, 'Dốc cầu');
    await app.tap(find.byType(PrimaryButton));
    expect(app.server.segments, hasLength(1));
  });

  appTest('mất phản hồi khi tạo, bấm lại không tạo hai đoạn', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    await name(tester, app, 'Dốc cầu');
    app.server.loseNextResponse();
    await app.tap(find.byType(PrimaryButton));
    expect(find.text('Không có mạng. Bạn thử lại nhé.'), findsOneWidget);
    expect(canCreate(tester), isTrue);
    await app.tap(find.byType(PrimaryButton));
    expect(app.server.segments, hasLength(1));
    expect(find.byType(SegmentScreen), findsOneWidget);
  }, signedInAs: 'an');

  appTest('máy chủ từ chối khoảng thì nói lý do', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    await name(tester, app, 'Dốc cầu');
    app.server.before = (_) async => FakeApi.error(409, 'segment_out_of_range');
    await app.tap(find.byType(PrimaryButton));
    expect(
      find.text('Khoảng này đi qua chỗ tạm dừng hoặc vùng giữ kín.'),
      findsOneWidget,
    );
  });

  appTest('trình đọc màn hình chỉnh được hai đầu', signedInAs: 'an', (
    tester,
    app,
  ) async {
    final handle = tester.ensureSemantics();
    await open(app, await recordRun(app.store));
    await choose(tester, app, 500, 1500);
    final nodes = find.semantics.byFlag(SemanticsFlag.isSlider);
    expect(nodes.evaluate(), hasLength(2));
    expect(nodes.evaluate().map((node) => node.value), [
      'Bắt đầu ở km 0,50',
      'Kết thúc ở km 1,50',
    ]);
    tester.semantics.increase(nodes.first);
    await app.settle();
    // Flutter làm tròn tới 1% nên không đúng 50 m.
    expect(slider(tester).values.start, closeTo(550, 15));
    tester.semantics.decrease(nodes.last);
    await app.settle();
    expect(slider(tester).values.end, closeTo(1450, 1));
    handle.dispose();
  });

  appTest(
    'không tràn ở màn nhỏ, chữ to',
    (tester, app) async {
      await open(app, await recordRun(app.store), textScale: 1.3);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await app.settle();
      expect(tester.takeException(), isNull);
    },
    signedInAs: 'an',
    size: const Size(360, 640),
  );
}
