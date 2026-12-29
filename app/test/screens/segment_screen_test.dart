import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/ribbon/ribbon_view.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/screens/segment_screen.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

void main() {
  Map<String, Object> standing(int place, {String? name, bool isMe = false}) =>
      {
        'place': place,
        'name': ?name,
        'isMe': isMe,
        'elapsedS': 150 + place,
        'date': '2026-12-05',
      };

  Future<void> open(
    Harness app,
    Map<String, Object?> changes, {
    double textScale = 1,
  }) async {
    app.server.segments['doan-1'] = {...FakeApi.segment(), ...changes};
    await app.open(
      textScale: textScale,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              Navigator.push(context, SegmentScreen.route('doan-1')),
          child: const Text('mở'),
        ),
      ),
    );
    await app.tap(find.text('mở'));
  }

  Future<void> scrollTo(WidgetTester tester, Harness app, Finder finder) async {
    await tester.scrollUntilVisible(finder, 120);
    await app.settle();
  }

  appTest('hiện dải 3D, chiều dài, người tạo', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {});
    expect(find.text('Dốc cầu'), findsOneWidget);
    expect(find.text('0,60'), findsOneWidget);
    expect(find.text('Nguyễn An tạo'), findsOneWidget);
    final ribbon = tester.widget<RibbonView>(find.byType(RibbonView));
    // Bộ lọc tốc độ không được bỏ điểm nào.
    expect(ribbon.summary!.distanceM, closeTo(600, 1));
    await scrollTo(tester, app, find.textContaining('Chưa có ai trên bảng'));
  });

  appTest('đoạn có điểm cách nhau 10 m vẫn vẽ đủ mọi điểm', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {
      'points': [
        for (final point in northLine(count: 61, stepM: 10, stepS: 1))
          [point.lat, point.lng, 10.0],
      ],
    });
    final ribbon = tester.widget<RibbonView>(find.byType(RibbonView));
    expect(ribbon.summary!.kept, hasLength(61));
  });

  appTest('người tạo đã xóa tài khoản thì không hiện tên', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {'creatorName': null});
    expect(find.textContaining('tạo'), findsNothing);
    expect(find.textContaining('null'), findsNothing);
  });

  appTest('bảng ghi hạng, tên, thời gian, ngày; dòng của mình có chữ Bạn', (
    tester,
    app,
  ) async {
    await open(app, {
      'leaderboard': [
        standing(1, name: 'Trần Bình'),
        standing(2, name: 'Nguyễn An', isMe: true),
      ],
      'me': standing(2),
    });
    await scrollTo(tester, app, find.text('Nguyễn An (bạn)'));
    expect(find.text('Trần Bình'), findsOneWidget);
    expect(find.text('2:31'), findsOneWidget);
    expect(find.text('2:32'), findsOneWidget);
    expect(find.text('5/12/2026'), findsNWidgets(2));
    // Đã có trên bảng thì không lặp lại ở cuối.
    expect(find.textContaining('bạn)'), findsOneWidget);
  }, signedInAs: 'an');

  appTest('ngoài 50 người đầu thì có dòng riêng ở cuối', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {
      'leaderboard': [
        for (var i = 1; i <= 50; i++) standing(i, name: 'Người $i'),
      ],
      'me': standing(60),
    });
    await scrollTo(tester, app, find.text('Bạn'));
    expect(find.text('60'), findsOneWidget);
    expect(find.text('3:30'), findsOneWidget);
  });

  appTest('hiện từng lần của mình, chạm mở buổi tập', signedInAs: 'an', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await open(app, {
      'myEfforts': [
        {'activityId': id, 'elapsedS': 200, 'date': '2026-11-29'},
        {'activityId': 'chua-ve', 'elapsedS': 210, 'date': '2026-11-28'},
      ],
    });
    await scrollTo(tester, app, find.text('28/11/2026'));
    await app.tap(find.text('28/11/2026'));
    expect(find.byType(DetailScreen), findsNothing);
    expect(
      find.text('Buổi này chưa về máy. Hãy đồng bộ rồi thử lại.'),
      findsOneWidget,
    );
    await app.tap(find.text('29/11/2026'));
    expect(find.byType(DetailScreen), findsOneWidget);
  });

  appTest('quay về từ buổi tập thì tải lại bảng', signedInAs: 'an', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await open(app, {
      'leaderboard': [standing(1, name: 'Nguyễn An', isMe: true)],
      'me': standing(1),
      'myEfforts': [
        {'activityId': id, 'elapsedS': 200, 'date': '2026-11-29'},
      ],
    });
    await scrollTo(tester, app, find.text('29/11/2026'));
    await app.tap(find.text('29/11/2026'));
    // Người dùng tắt xếp hạng trong màn chi tiết.
    app.server.segments['doan-1'] = FakeApi.segment();
    await app.tap(find.byTooltip('Quay lại'));
    expect(find.byType(DetailScreen), findsNothing);
    expect(find.text('Nguyễn An (bạn)'), findsNothing);
    expect(find.textContaining('Chưa có ai trên bảng'), findsOneWidget);
  });

  appTest(
    'mất mạng một lần khi đang tính thì vẫn tự cập nhật tiếp',
    signedInAs: 'an',
    (tester, app) async {
      await open(app, {'matching': true});
      await scrollTo(tester, app, find.text('Đang so với các buổi tập đã có'));
      app.server.offline = true;
      await tester.pump(const Duration(seconds: 3));
      await app.settle();
      app.server
        ..offline = false
        ..segments['doan-1']!['matching'] = false;
      await tester.pump(const Duration(seconds: 3));
      await app.settle();
      expect(find.text('Đang so với các buổi tập đã có'), findsNothing);
    },
  );

  appTest('đang tính thì tự cập nhật', signedInAs: 'an', (tester, app) async {
    await open(app, {'matching': true});
    await scrollTo(tester, app, find.text('Đang so với các buổi tập đã có'));
    app.server.segments['doan-1']!
      ..['matching'] = false
      ..['leaderboard'] = [standing(1, name: 'Trần Bình')];
    await tester.pump(const Duration(seconds: 3));
    await app.settle();
    expect(find.text('Đang so với các buổi tập đã có'), findsNothing);
    expect(find.text('Trần Bình'), findsOneWidget);
    final asked = app.server.log.length;
    await tester.pump(const Duration(seconds: 30));
    expect(app.server.log, hasLength(asked));
  });

  appTest('xóa đoạn phải xác nhận rồi quay về', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {});
    await app.tap(find.byTooltip('Xóa đoạn đường'));
    await app.tap(find.text('Giữ lại'));
    expect(app.server.segments, isNotEmpty);
    await app.tap(find.byTooltip('Xóa đoạn đường'));
    await app.tap(find.text('Xóa đoạn'));
    expect(app.server.segments, isEmpty);
    expect(find.byType(SegmentScreen), findsNothing);
  });

  appTest('vừa có người khác lên bảng thì nói lý do', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {});
    app.server.before = (request) async => request.method == 'DELETE'
        ? FakeApi.error(409, 'segment_in_use')
        : null;
    await app.tap(find.byTooltip('Xóa đoạn đường'));
    await app.tap(find.text('Xóa đoạn'));
    expect(
      find.text('Đã có người khác trên bảng nên không xóa được.'),
      findsOneWidget,
    );
    expect(find.byType(SegmentScreen), findsOneWidget);
  });

  appTest('không được xóa thì không có nút xóa', signedInAs: 'an', (
    tester,
    app,
  ) async {
    await open(app, {'canDelete': false});
    expect(find.byTooltip('Xóa đoạn đường'), findsNothing);
  });

  appTest('mất mạng thì thử lại được', signedInAs: 'an', (tester, app) async {
    app.server.offline = true;
    await open(app, {});
    expect(find.text('Không có mạng. Bạn thử lại nhé.'), findsOneWidget);
    app.server.offline = false;
    await app.tap(find.text('Thử lại'));
    expect(find.text('Dốc cầu'), findsOneWidget);
  });

  appTest(
    'không tràn ở màn nhỏ, chữ to',
    (tester, app) async {
      await open(app, {
        'name': 'Một cái tên rất dài để thử xem có bị tràn ra ngoài không nhé',
        'leaderboard': [
          standing(1, name: 'Tên người dùng dài tới bốn mươi ký tự đấy'),
          standing(2, name: 'Nguyễn An', isMe: true),
        ],
        'me': standing(2),
        'myEfforts': [
          {'activityId': 'a', 'elapsedS': 20000, 'date': '2026-11-29'},
        ],
      }, textScale: 1.3);
      await scrollTo(tester, app, find.text('29/11/2026'));
      expect(tester.takeException(), isNull);
    },
    signedInAs: 'an',
    size: const Size(360, 640),
  );
}
