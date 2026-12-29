import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/screens/segment_screen.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';

void main() {
  const promise =
      'Người khác thấy tên hiển thị, thành tích và ngày. '
      'Không ai thấy đường chạy của bạn.';

  Future<void> open(Harness app, String id, {double textScale = 1}) => app.open(
    home: DetailScreen(activityId: id),
    textScale: textScale,
  );

  Switch toggle(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  appTest('khách không thấy xếp hạng và tạo đoạn, không gọi mạng', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Tạo đoạn đường'), findsNothing);
    expect(app.server.log, isEmpty);
  });

  appTest('công tắc mặc định tắt và nói rõ ai thấy gì', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    expect(toggle(tester).value, isFalse);
    expect(find.text(promise), findsOneWidget);
  });

  appTest('buổi GPX bị khóa kèm lý do', signedInAs: 'an', (tester, app) async {
    final id = await saveRun(
      app.store,
      start: DateTime(2026, 11, 29, 8),
      name: 'Từ tệp',
    );
    await open(app, id);
    expect(toggle(tester).onChanged, isNull);
    expect(
      find.text('Buổi nhập từ GPX không được xếp hạng, vì tệp có thể bị sửa.'),
      findsOneWidget,
    );
  });

  appTest('bật xếp hạng: đang tính, rồi hiện từng lần', signedInAs: 'an', (
    tester,
    app,
  ) async {
    app.server.effortStatus = 'pending';
    final id = await recordRun(app.store);
    await open(app, id);
    await app.tap(find.byType(Switch));
    expect(app.server.activities[id]!['ranked'], isTrue);
    expect(find.text('Đang tính thành tích'), findsOneWidget);

    app.server
      ..effortStatus = 'done'
      ..efforts[id] = [
        {
          'segmentId': 'doan-1',
          'segmentName': 'Dốc cầu',
          'elapsedS': 200,
          'startedAt': '2026-11-29T01:00:00.000Z',
        },
      ];
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    expect(find.text('Đang tính thành tích'), findsNothing);
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(find.text('3:20'), findsOneWidget);
    app.server.segments['doan-1'] = FakeApi.segment();
    await app.tap(find.text('Dốc cầu'));
    expect(find.byType(SegmentScreen), findsOneWidget);
  });

  appTest('bật tắt nhanh: câu trả lời cũ tới muộn bị bỏ', signedInAs: 'an', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await open(app, id);
    final late = Completer<http.Response>();
    var asked = 0;
    app.server.before = (request) async =>
        request.url.path.endsWith('/efforts') && ++asked == 1
        ? late.future
        : null;
    for (var i = 0; i < 3; i++) {
      await app.tap(find.text('Xếp hạng'));
    }
    expect(asked, greaterThan(1));
    late.complete(FakeApi.json({'status': 'failed', 'efforts': <Object>[]}));
    await app.settle();
    expect(find.textContaining('Chưa tính được thành tích'), findsNothing);
  });

  appTest('chạm vào chữ Xếp hạng cũng bật', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    await app.tap(find.text('Xếp hạng'));
    expect(toggle(tester).value, isTrue);
  });

  appTest('không đi qua đoạn nào thì nói rõ', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, await recordRun(app.store));
    await app.tap(find.byType(Switch));
    expect(find.text('Buổi này chưa đi hết đoạn đường nào.'), findsOneWidget);
  });

  appTest('tính quá lâu thì thôi hỏi', signedInAs: 'an', (tester, app) async {
    app.server.effortStatus = 'pending';
    await open(app, await recordRun(app.store));
    await app.tap(find.byType(Switch));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await app.settle();
    expect(
      find.text('Máy chủ còn đang tính. Bạn mở lại sau nhé.'),
      findsOneWidget,
    );
    final asked = app.server.log.length;
    await tester.pump(const Duration(seconds: 30));
    expect(app.server.log, hasLength(asked));
    expect(asked, lessThan(40));
  });

  appTest('tính lỗi thì nói rõ, không quay mãi', signedInAs: 'an', (
    tester,
    app,
  ) async {
    app.server.effortStatus = 'failed';
    await open(app, await recordRun(app.store));
    await app.tap(find.byType(Switch));
    expect(
      find.text(
        'Chưa tính được thành tích. Hãy tắt rồi bật lại xếp hạng để thử lại.',
      ),
      findsOneWidget,
    );
  });

  appTest('tắt xếp hạng khi mất mạng: thành tích còn trên bảng', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await open(app, id);
    await app.tap(find.byType(Switch));
    app.server.offline = true;
    await app.tap(find.byType(Switch));
    expect(toggle(tester).value, isFalse);
    const warning =
        'Chưa gửi được. Thành tích vẫn còn trên bảng cho tới khi có mạng.';
    expect(find.text(warning), findsOneWidget);
    app.server.offline = false;
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    expect(find.text(warning), findsNothing);
    expect(app.server.activities[id]!['ranked'], isFalse);
  }, signedInAs: 'an');

  appTest('mất mạng khi xem thành tích: báo và thử lại được', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await app.store.setRanked(id, true);
    await app.settle();
    app.server.offline = true;
    await open(app, id);
    expect(find.text('Không có mạng. Bạn thử lại nhé.'), findsOneWidget);
    app.server.offline = false;
    await app.tap(find.text('Thử lại'));
    expect(find.text('Buổi này chưa đi hết đoạn đường nào.'), findsOneWidget);
  }, signedInAs: 'an');

  appTest('buổi chưa tải lên: nút tạo đoạn chờ tải xong', (tester, app) async {
    app.server.offline = true;
    await open(app, await recordRun(app.store));
    await tester.scrollUntilVisible(find.text('Tạo đoạn đường'), 100);
    TextButton button() => tester.widget(
      find.ancestor(
        of: find.text('Tạo đoạn đường'),
        matching: find.byType(TextButton),
      ),
    );
    expect(button().onPressed, isNull);
    expect(find.text('Chờ buổi tập tải lên xong.'), findsOneWidget);
    app.server.offline = false;
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    expect(button().onPressed, isNotNull);
  }, signedInAs: 'an');

  appTest(
    'không tràn ở màn nhỏ, chữ to',
    (tester, app) async {
      app.server.effortStatus = 'failed';
      await open(app, await recordRun(app.store), textScale: 1.3);
      await tester.scrollUntilVisible(find.byType(Switch), 200);
      await tester.ensureVisible(find.byType(Switch));
      await app.settle();
      await app.tap(find.byType(Switch));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await app.settle();
      expect(tester.takeException(), isNull);
    },
    signedInAs: 'an',
    size: const Size(360, 640),
  );
}
