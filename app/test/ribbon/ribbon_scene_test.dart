import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:trien/ribbon/ribbon_scene.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';

import '../support/tracks.dart';

RibbonScene scene(List<TrackPoint> points, {double yaw = 0}) =>
    RibbonScene.of(TrackSummary.of(points, Sport.run), yaw: yaw);

List<double> heights(RibbonScene scene) => [
  for (final wall in scene.walls) ...[
    wall.footA.dy - wall.crestA.dy,
    wall.footB.dy - wall.crestB.dy,
  ],
];

void main() {
  test('tối đa 200 vách', () {
    final walls = scene(hillLoop(count: 10000, radiusM: 6000)).walls;
    expect(walls.length, inInclusiveRange(150, 200));
    final manyParts = [
      for (var leg = 0; leg < 300; leg++)
        ...northLine(
          count: 3,
          stepM: 10,
          stepS: 4,
          leg: leg,
          fromM: leg * 30,
          fromS: leg * 20,
        ),
    ];
    expect(scene(manyParts).walls.length, inInclusiveRange(1, 200));
  });

  test('vẽ từ xa đến gần', () {
    final walls = scene(hillLoop(), yaw: 0.7).walls;
    for (var i = 1; i < walls.length; i++) {
      expect(walls[i].depth, lessThanOrEqualTo(walls[i - 1].depth));
    }
  });

  test('núi cao nhất đúng mức tối đa, đường bằng không thành núi', () {
    final hill = heights(scene(hillLoop()));
    expect(hill.reduce(max), closeTo(maxRibbonHeight, 0.02));

    final flat = heights(scene(hillLoop(lowM: 10, highM: 14)));
    expect(
      flat.reduce(max) - flat.reduce(min),
      lessThanOrEqualTo(maxRibbonHeight * 6 / 30),
    );
  });

  test('không có vách nối giữa hai part', () {
    final gap = scene([
      ...northLine(count: 50, stepM: 10, stepS: 4),
      ...northLine(
        count: 50,
        stepM: 10,
        stepS: 4,
        leg: 1,
        fromM: 1500,
        fromS: 900,
      ),
    ]);
    // Cả đường dài 1990 m, mỗi vách chỉ vài mét, chỗ hở dài 1010 m.
    for (final wall in gap.walls) {
      expect((wall.footA - wall.footB).distance, lessThan(0.05));
    }
  });

  test('mọi điểm nằm trong đĩa ở mọi góc xoay', () {
    for (final yaw in [0.0, 1.0, 2.0, 3.0]) {
      for (final wall in scene(hillLoop(), yaw: yaw).walls) {
        for (final foot in [wall.footA, wall.footB]) {
          final radius = sqrt(pow(foot.dx, 2) + pow(foot.dy / ribbonPitch, 2));
          expect(radius, lessThanOrEqualTo(0.79));
        }
        expect(wall.level, inInclusiveRange(0, 1));
        expect(wall.light, inInclusiveRange(-1, 1));
      }
    }
  });

  test('buổi không có độ cao vẫn có dải thấp', () {
    final all = heights(scene(hillLoop(withAltitude: false)));
    expect(all.first, greaterThan(0));
    expect(all.reduce(max) - all.reduce(min), closeTo(0, 1e-9));
    expect(scene(hillLoop(withAltitude: false)).summit, isNull);
  });

  test('mất độ cao một đoạn không kéo cả dải xuống mực 0', () {
    final points = hillLoop(lowM: 1000, highM: 1020);
    final holed = [
      for (final (i, point) in points.indexed)
        i >= 100 && i < 140
            ? TrackPoint(
                lat: point.lat,
                lng: point.lng,
                accuracy: 5,
                time: point.time,
              )
            : point,
    ];
    final all = heights(scene(holed));
    expect(all.reduce(min), greaterThan(0));
    final valley = all.where((height) => height < 0.35);
    expect(valley.length / all.length, greaterThan(0.3));
  });

  test('đỉnh nằm ở chỗ cao nhất', () {
    final summary = TrackSummary.of(hillLoop(), Sport.run);
    final summit = RibbonScene.of(summary).summit!;
    final highest = summary.altitudes.nonNulls.reduce(max);
    expect(summit.altitude, closeTo(highest, 2));
    expect(summit.foot.dy - summit.crest.dy, closeTo(maxRibbonHeight, 0.02));
  });

  test('mặc định nhìn từ phía thấp, vùng cao ở sau', () {
    final view = scene(hillLoop());
    expect(view.summit!.foot.dy, lessThan(0));
    expect(view.start!.foot.dy, greaterThan(0));
  });

  test('đường chạy thẳng được nhìn ngang, không bị nhìn dọc', () {
    final line = scene([
      ...northLine(count: 300, stepM: 10, stepS: 3, altitude: (i) => i / 5),
    ]);
    final xs = [
      for (final wall in line.walls) ...[wall.footA.dx, wall.footB.dx],
    ];
    expect(xs.reduce(max) - xs.reduce(min), greaterThan(1.3));
  });

  test('có vạch ở mỗi km', () {
    final summary = TrackSummary.of(hillLoop(), Sport.run);
    final ticks = RibbonScene.of(summary).walls.where((wall) => wall.kmTick);
    expect(ticks, hasLength(summary.distanceM ~/ 1000));
  });

  test('không có điểm hoặc chỉ một chỗ', () {
    for (final points in [
      <TrackPoint>[],
      northLine(count: 1, stepM: 0, stepS: 1),
      northLine(count: 30, stepM: 0, stepS: 1),
    ]) {
      final empty = scene(points);
      expect(empty.walls, isEmpty);
      expect(empty.summit, isNull);
      expect(empty.start, isNull);
    }
  });
}
