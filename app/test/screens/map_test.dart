import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trien/app/options.dart';
import 'package:trien/screens/detail_screen.dart';
import 'package:trien/screens/map_screen.dart';
import 'package:trien/screens/segment_screen.dart';
import 'package:trien/screens/segments_screen.dart';
import 'package:trien/screens/settings_screen.dart';
import 'package:trien/track/track_point.dart';

import '../support/activities.dart';
import '../support/fake_api.dart';
import '../support/harness.dart';
import '../support/tracks.dart';

void main() {
  appTest('chưa bật thì không tải ảnh bản đồ nào; bật thì mới tải', (
    tester,
    app,
  ) async {
    final id = await recordRun(app.store);
    await app.open(home: DetailScreen(activityId: id));
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.textContaining('OpenGIS.VN'), findsOneWidget);
    expect(app.tiles.asked, isEmpty);

    await app.tap(find.text('Xem bản đồ'));
    expect(app.options[Option.map], isTrue);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(app.tiles.asked, isNotEmpty);
    expect(app.tiles.asked, everyElement(contains('/raster/main/')));
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
  });

  appTest('máy chủ bản đồ hỏng thì nói rõ, đường chạy vẫn còn', (
    tester,
    app,
  ) async {
    app.brokenTiles = true;
    await app.options.set(Option.map, on: true);
    final id = await recordRun(app.store);
    await app.open(home: DetailScreen(activityId: id));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await app.settle();
    expect(find.text('Chưa tải được ảnh bản đồ'), findsOneWidget);
    expect(find.byType(PolylineLayer<Object>), findsOneWidget);
  });

  appTest('mở lớn rồi đổi sang địa hình, app nhớ lựa chọn', (
    tester,
    app,
  ) async {
    await app.options.set(Option.map, on: true);
    final id = await recordRun(app.store);
    await app.open(home: DetailScreen(activityId: id));
    await app.tap(find.byType(FlutterMap));
    expect(find.byType(MapScreen), findsOneWidget);
    app.tiles.asked.clear();
    await app.tap(find.byTooltip('Xem địa hình'));
    expect(app.tiles.asked, isNotEmpty);
    expect(app.tiles.asked, everyElement(contains('/raster/terrain/')));
    expect(app.options[Option.terrain], isTrue);
    expect(find.byTooltip('Xem đường phố'), findsOneWidget);

    await app.tap(find.textContaining('OpenStreetMap'));
    expect(find.text('Nguồn bản đồ'), findsOneWidget);
  });

  appTest('chế độ tối dùng bản đồ tối', (tester, app) async {
    await app.options.set(Option.map, on: true);
    await app.theme.setMode(ThemeMode.dark);
    final id = await recordRun(app.store);
    await app.open(home: DetailScreen(activityId: id));
    expect(app.tiles.asked, everyElement(contains('/raster/osm-dark/')));
    expect(app.tiles.asked, isNotEmpty);
  });

  appTest('màn đoạn đường có bản đồ của đoạn', (tester, app) async {
    await app.options.set(Option.map, on: true);
    app.server.segments['a'] = FakeApi.segment(id: 'a');
    await app.open(home: const SegmentScreen(segmentId: 'a'));
    final lines = tester.widget<PolylineLayer>(
      find.byWidgetPredicate((widget) => widget is PolylineLayer),
    );
    expect(lines.polylines.single.points, hasLength(61));
  }, signedInAs: 'an');

  appTest('chạm vạch đầu trên bản đồ thì mở đoạn đó', (tester, app) async {
    await app.options.set(Option.map, on: true);
    app.server.segments['a'] = FakeApi.segment(id: 'a', startLat: 21.01);
    app.source.here = TrackPoint(
      lat: 21.004,
      lng: 105.8,
      accuracy: 5,
      time: trackStart,
    );
    await app.open(home: const Scaffold(body: SegmentsScreen()));
    expect(find.byType(FlutterMap), findsNothing);
    await app.tap(find.text('Tìm quanh đây'));
    await app.tap(find.byType(FlutterMap));
    await app.tap(find.byTooltip('Dốc cầu'));
    expect(find.byType(SegmentScreen), findsOneWidget);
  }, signedInAs: 'an');

  appTest('tắt được trong Cài đặt', (tester, app) async {
    await app.options.set(Option.map, on: true);
    await app.open(home: const Scaffold(body: SettingsScreen()));
    final label = find.text('Hiện bản đồ');
    await tester.scrollUntilVisible(label, 200);
    await app.tap(label);
    expect(app.options[Option.map], isFalse);
  });
}
