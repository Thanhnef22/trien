import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/recording/location_source.dart';
import 'package:trien/screens/account/login_screen.dart';
import 'package:trien/screens/account/register_screen.dart';
import 'package:trien/screens/segment_screen.dart';
import 'package:trien/screens/segments_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/fake_api.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

void main() {
  Future<void> open(Harness app, {double textScale = 1}) => app.open(
    home: const Scaffold(body: SegmentsScreen()),
    textScale: textScale,
  );

  /// Đứng ở 21,004 / 105,8.
  void standAt(Harness app, {double lat = 21.004, double lng = 105.8}) =>
      app.source.here = TrackPoint(
        lat: lat,
        lng: lng,
        accuracy: 5,
        time: trackStart,
      );

  appTest(
    'khách: giải thích, mời đăng nhập, không gọi mạng, không xin vị trí',
    (tester, app) async {
      await open(app);
      expect(find.textContaining('Cần tài khoản'), findsOneWidget);
      expect(find.text('Tìm quanh đây'), findsNothing);
      await app.tap(find.text('Đăng nhập'));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.server.log, isEmpty);
      expect(app.source.asked, 0);
    },
  );

  appTest('khách chưa có tài khoản thì tạo được ngay', (tester, app) async {
    await open(app);
    await app.tap(find.text('Tạo tài khoản'));
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  appTest('bản không có máy chủ thì nói rõ', hasServer: false, (
    tester,
    app,
  ) async {
    await open(app);
    expect(
      find.text('Bản này chưa nối với máy chủ nên chưa có đoạn đường.'),
      findsOneWidget,
    );
    expect(find.text('Đăng nhập'), findsNothing);
  });

  appTest('chỉ xin vị trí khi bấm; danh sách có khoảng cách và hướng', (
    tester,
    app,
  ) async {
    app.server.segments.addAll({
      'gan': FakeApi.segment(id: 'gan', name: 'Gần', startLat: 21.013),
      'xa': FakeApi.segment(id: 'xa', name: 'Xa', startLat: 20.95),
      'day': FakeApi.segment(id: 'day', name: 'Đây', startLat: 21.0041),
    });
    standAt(app, lng: 105.79);
    await open(app);
    expect(app.source.asked, 0);
    expect(app.server.near, isNull);
    await app.tap(find.text('Tìm quanh đây'));
    expect(app.server.near, '21.00,105.79');
    expect(find.text('Cách 1,4 km về hướng đông bắc'), findsOneWidget);
    expect(find.text('Cách 6,1 km về hướng nam'), findsOneWidget);
    // Gần trước, theo vị trí thật chứ không theo vị trí đã làm tròn.
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Đây'), lessThan(top('Gần')));
    expect(top('Gần'), lessThan(top('Xa')));
    await app.tap(find.text('Gần'));
    expect(find.byType(SegmentScreen), findsOneWidget);
  }, signedInAs: 'an');

  appTest('đang đứng ở vạch đầu', signedInAs: 'an', (tester, app) async {
    app.server.segments['a'] = FakeApi.segment(startLat: 21.0041);
    standAt(app);
    await open(app);
    await app.tap(find.text('Tìm quanh đây'));
    expect(find.text('Bắt đầu ngay gần bạn'), findsOneWidget);
  });

  appTest('không có quyền: nói lý do và mở cài đặt', signedInAs: 'an', (
    tester,
    app,
  ) async {
    app.source.problem = LocationProblem.deniedForever;
    await open(app);
    await app.tap(find.text('Tìm quanh đây'));
    expect(find.textContaining('Quyền vị trí đang bị chặn'), findsOneWidget);
    await app.tap(find.text('Mở cài đặt'));
    expect(app.source.opened, LocationProblem.deniedForever);
    expect(app.server.near, isNull);
  });

  appTest('chưa bắt được GPS', signedInAs: 'an', (tester, app) async {
    await open(app);
    await app.tap(find.text('Tìm quanh đây'));
    expect(
      find.text('Chưa bắt được vị trí. Hãy ra chỗ thoáng rồi thử lại.'),
      findsOneWidget,
    );
    expect(find.text('Tìm lại'), findsOneWidget);
  });

  appTest('quanh đây chưa có đoạn nào', signedInAs: 'an', (tester, app) async {
    standAt(app);
    await open(app);
    await app.tap(find.text('Tìm quanh đây'));
    expect(
      find.textContaining('Chưa có đoạn đường nào trong 10 km'),
      findsOneWidget,
    );
  });

  appTest('mất mạng rồi thử lại', signedInAs: 'an', (tester, app) async {
    app.server.segments['a'] = FakeApi.segment();
    standAt(app);
    await open(app);
    app.server.offline = true;
    await app.tap(find.text('Tìm quanh đây'));
    expect(find.text('Không có mạng. Bạn thử lại nhé.'), findsOneWidget);
    app.server.offline = false;
    await app.tap(find.text('Tìm lại'));
    expect(find.text('Dốc cầu'), findsOneWidget);
  });

  appTest(
    'không tràn ở màn nhỏ, chữ to',
    (tester, app) async {
      app.server.segments['a'] = FakeApi.segment(
        name: 'Một cái tên rất dài để thử xem có bị tràn ra ngoài hay không',
      );
      standAt(app, lng: 105.75);
      await open(app, textScale: 1.3);
      await app.tap(find.text('Tìm quanh đây'));
      expect(tester.takeException(), isNull);
    },
    signedInAs: 'an',
    size: const Size(360, 640),
  );
}
