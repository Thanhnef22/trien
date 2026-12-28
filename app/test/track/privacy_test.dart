import 'package:flutter_test/flutter_test.dart';
import 'package:trien/track/privacy.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';

import '../support/tracks.dart';

List<OpenRange> open(List<TrackPoint> points) =>
    openRanges(points, TrackSummary.of(points, Sport.run));

void main() {
  test('bỏ 200 m đầu và cuối', () {
    final range = open(northLine(count: 101, stepM: 10, stepS: 4)).single;
    expect(range.fromM, closeTo(205, 6));
    expect(range.toM, closeTo(795, 6));
  });

  test('điểm đầu sai 5 km vẫn che nơi xuất phát thật', () {
    final line = northLine(count: 101, stepM: 10, stepS: 4, fromS: 4);
    final points = [
      ...northLine(count: 1, stepM: 0, stepS: 1, fromM: -5000),
      ...line,
    ];
    final summary = TrackSummary.of(points, Sport.run);
    final ranges = openRanges(points, summary);
    expect(ranges, hasLength(1));
    for (final kept in summary.kept) {
      if (kept.distanceM < ranges.single.fromM) continue;
      expect(distanceBetween(line.first, kept.point), greaterThan(200));
    }
  });

  test('chạy ngang qua nhà giữa buổi thì tách làm hai khoảng', () {
    // Từ nhà đi bắc 1 km, quay về, đi nam 1 km.
    final points = [
      ...northLine(count: 101, stepM: 10, stepS: 4),
      ...northLine(count: 200, stepM: -10, stepS: 4, fromM: 990, fromS: 404),
    ];
    final ranges = open(points);
    expect(ranges, hasLength(2));
    expect(ranges.first.fromM, closeTo(205, 6));
    expect(ranges.first.toM, closeTo(1795, 6));
    expect(ranges.last.fromM, closeTo(2205, 6));
    expect(ranges.last.toM, closeTo(2795, 6));
  });

  test('tạm dừng tách làm hai khoảng', () {
    final ranges = open([
      ...northLine(count: 51, stepM: 10, stepS: 4),
      ...northLine(
        count: 51,
        stepM: 10,
        stepS: 4,
        fromM: 500,
        fromS: 400,
        leg: 1,
      ),
    ]);
    expect(ranges, hasLength(2));
    expect(ranges.first.toM, closeTo(500, 1));
    expect(ranges.last.fromM, closeTo(500, 1));
  });

  test('buổi ngắn hơn 400 m không còn khoảng nào', () {
    expect(open(northLine(count: 40, stepM: 10, stepS: 4)), isEmpty);
  });

  test('không có điểm nào', () {
    expect(open([]), isEmpty);
  });
}
