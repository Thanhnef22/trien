import 'package:flutter_test/flutter_test.dart';
import 'package:trien/track/track_accumulator.dart';
import 'package:trien/track/track_point.dart';

import '../support/tracks.dart';

TrackAccumulator run(List<TrackPoint> points) {
  final accumulator = TrackAccumulator(Sport.run);
  points.forEach(accumulator.add);
  return accumulator;
}

void main() {
  test('cộng quãng đường đường thẳng', () {
    final track = run(northLine(count: 101, stepM: 10, stepS: 4));
    expect(track.distanceM, closeTo(1000, 1));
    expect(track.kept.last.movingMs, 400000);
  });

  test('bỏ điểm sai số trên 25 m, nhận đúng 25 m', () {
    TrackPoint point(double accuracy) =>
        northLine(count: 1, stepM: 0, stepS: 1, accuracy: accuracy).single;
    expect(TrackAccumulator(Sport.run).add(point(25.1)), isFalse);
    expect(TrackAccumulator(Sport.run).add(point(25)), isTrue);
  });

  test('bỏ điểm không mới hơn điểm trước', () {
    final track = TrackAccumulator(Sport.run);
    final points = northLine(count: 2, stepM: 10, stepS: 4);
    expect(track.add(points[1]), isTrue);
    expect(track.add(points[1]), isFalse);
    expect(track.add(points[0]), isFalse);
  });

  test('bỏ một điểm nhảy 500 m rồi đi tiếp bình thường', () {
    final line = northLine(count: 101, stepM: 10, stepS: 4);
    line[50] = northLine(
      count: 1,
      stepM: 0,
      stepS: 1,
      fromM: 1000,
      fromS: 200,
    ).single;
    final track = run(line);
    expect(track.distanceM, closeTo(1000, 1));
    expect(track.kept, hasLength(100));
  });

  test('ngưỡng tốc độ theo từng môn', () {
    final fast = northLine(count: 11, stepM: 80, stepS: 4); // 20 m/s
    final ride = TrackAccumulator(Sport.ride);
    fast.forEach(ride.add);
    expect(ride.distanceM, closeTo(800, 1));
    expect(run(fast.take(4).toList()).distanceM, 0);
  });

  test('đứng yên rung 2 m trong 10 phút không cộng quãng đường', () {
    final track = run([
      for (var i = 0; i < 600; i++)
        ...northLine(
          count: 1,
          stepM: 0,
          stepS: 1,
          fromM: i.isEven ? 0 : 2,
          fromS: i,
        ),
    ]);
    expect(track.distanceM, 0);
  });

  test('đứng yên mà GPS trôi chậm 15 m không cộng quãng đường', () {
    final track = run([
      for (var i = 0; i < 600; i++)
        northLine(
          count: 1,
          stepM: 0,
          stepS: 1,
          fromM: (i % 100 < 50 ? i % 100 : 100 - i % 100) * 0.3,
          fromS: i,
        ).single,
    ]);
    expect(track.distanceM, 0);
  });

  test('leo dốc 0,3 m mỗi giây vẫn được cộng', () {
    final track = run(northLine(count: 1000, stepM: 0.3, stepS: 1));
    expect(track.distanceM, closeTo(300, 20));
  });

  test('không cộng quãng đường và thời gian nghỉ giữa hai chặng', () {
    final track = run([
      ...northLine(count: 51, stepM: 10, stepS: 4),
      ...northLine(
        count: 51,
        stepM: 10,
        stepS: 4,
        leg: 1,
        fromM: 800,
        fromS: 1000,
      ),
    ]);
    expect(track.distanceM, closeTo(1000, 1));
    expect(track.kept.last.movingMs, 400000);
    expect({for (final kept in track.kept) kept.part}, {0, 1});
  });

  test('điểm đầu sai 5 km không làm mất cả buổi', () {
    final wrong = northLine(count: 1, stepM: 0, stepS: 1, fromM: 5000);
    final real = northLine(count: 101, stepM: 10, stepS: 4, fromS: 2);
    final track = run([...wrong, ...real]);
    expect(track.distanceM, closeTo(1000, 60));
    expect(track.kept.last.part, 1);
  });
}
