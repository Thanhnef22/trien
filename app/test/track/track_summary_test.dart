import 'package:flutter_test/flutter_test.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';

import '../support/tracks.dart';

TrackSummary line(int count, double Function(int)? altitude) => TrackSummary.of(
  northLine(count: count, stepM: 10, stepS: 4, altitude: altitude),
  Sport.run,
);

void main() {
  test('đường bằng có nhiễu 2 m không thành leo', () {
    expect(line(300, (i) => 50 + (i * 7 % 5) - 2.0).ascentM, 0);
  });

  test('lên 100 m rồi xuống 100 m', () {
    final summary = line(201, (i) => i <= 100 ? i.toDouble() : 200.0 - i);
    expect(summary.ascentM, closeTo(100, 5));
  });

  test('độ cao đổi mốc 30 m giữa buổi không thành leo', () {
    for (final (before, after) in [(40.0, 10.0), (10.0, 40.0)]) {
      final summary = line(200, (i) => i < 80 ? before : after);
      expect(summary.ascentM, 0);
      expect(summary.altitudes.first, closeTo(after, 1));
    }
  });

  test('mất GPS 20 giây, một điểm lạc mốc không thành leo', () {
    for (final other in [55.0, -18.0]) {
      final summary = TrackSummary.of([
        ...northLine(count: 80, stepM: 10, stepS: 4, altitude: (_) => 10),
        ...northLine(
          count: 80,
          stepM: 10,
          stepS: 4,
          fromM: 840,
          fromS: 336,
          altitude: (i) => i == 0 ? other : 10,
        ),
      ], Sport.run);
      expect(summary.ascentM, 0);
      expect(summary.altitudes, everyElement(closeTo(10, 1)));
    }
  });

  test('đổi mốc lúc đứng yên không thành leo', () {
    for (final after in [38.0, -18.0]) {
      final summary = TrackSummary.of([
        ...northLine(count: 80, stepM: 10, stepS: 4, altitude: (_) => 10),
        ...northLine(
          count: 15,
          stepM: 0,
          stepS: 1,
          fromM: 790,
          fromS: 317,
          altitude: (i) => i < 7 ? 10 : after,
        ),
        ...northLine(
          count: 80,
          stepM: 10,
          stepS: 4,
          fromM: 800,
          fromS: 335,
          altitude: (_) => after,
        ),
      ], Sport.run);
      expect(summary.ascentM, 0);
      expect(summary.altitudes, everyElement(closeTo(after, 1)));
    }
  });

  test('đổi mốc ở chặng sau không làm lệch chặng trước', () {
    final summary = TrackSummary.of([
      ...northLine(count: 50, stepM: 10, stepS: 4, altitude: (_) => 10),
      ...northLine(
        count: 50,
        stepM: 10,
        stepS: 4,
        leg: 1,
        fromM: 500,
        fromS: 1000,
        altitude: (i) => i < 20 ? 40 : 10,
      ),
    ], Sport.run);
    expect(summary.altitudes, everyElement(closeTo(10, 1)));
    expect(summary.ascentM, 0);
  });

  test('một điểm độ cao vọt lên bị bỏ qua', () {
    expect(line(100, (i) => i == 50 ? 90 : 10).ascentM, 0);
  });

  test('không có độ cao', () {
    final summary = line(50, null);
    expect(summary.ascentM, 0);
    expect(summary.altitudes, everyElement(isNull));
    expect(summary.splits.single.climbM, isNull);
  });

  test('pace và chênh cao từng km', () {
    final splits = line(251, (i) => i / 10).splits;
    expect(splits.map((split) => split.toM - split.fromM), [
      1000,
      1000,
      closeTo(500, 1),
    ]);
    expect(splits.first.movingMs, closeTo(400000, 1000));
    expect(splits[1].climbM, closeTo(10, 1));
  });

  test('bỏ điểm lẻ của vị trí sai ban đầu', () {
    final summary = TrackSummary.of([
      ...northLine(count: 1, stepM: 0, stepS: 1, fromM: 5000),
      ...northLine(count: 101, stepM: 10, stepS: 4, fromS: 2),
    ], Sport.run);
    expect(summary.kept.map((kept) => kept.part).toSet(), hasLength(1));
    expect(summary.altitudes, hasLength(summary.kept.length));
  });

  test('không có điểm nào', () {
    final summary = TrackSummary.of(const [], Sport.run);
    expect(summary.distanceM, 0);
    expect(summary.ascentM, 0);
    expect(summary.splits, isEmpty);
  });
}
