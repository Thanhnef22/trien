import 'package:flutter_test/flutter_test.dart';
import 'package:trien/race/course.dart';

import '../support/gps.dart';

Course courseOn(Path path, double fromM, double toM) => Course([
  for (var m = fromM; m <= toM; m += 10)
    (lat: spotAt(path, m).lat, lng: spotAt(path, m).lng),
]);

/// Mọi lần về đích, và số lần bị coi là rời đoạn.
({List<RaceRun> runs, int lost}) follow(Course course, Runner runner) {
  final tracker = RaceTracker(course);
  final runs = <RaceRun>[];
  var lost = 0;
  for (final point in runner.points) {
    switch (tracker.add(point)) {
      case RaceEvent.finished:
        runs.add(tracker.finished!);
      case RaceEvent.lost:
        lost++;
      case RaceEvent.started || null:
    }
  }
  return (runs: runs, lost: lost);
}

void main() {
  test('chạy qua đoạn thì được tính đúng một lần, đúng thời gian', () {
    for (final path in [straight, zigzag]) {
      final runner = Runner(path)..go(0, 2000);
      final (:runs, :lost) = follow(courseOn(path, 500, 1500), runner);
      expect(runs, hasLength(1));
      expect(runs.single.elapsed.inMilliseconds, closeTo(333333, 1500));
      expect(lost, 0);
    }
  });

  test('chạy ngược chiều, hoặc đi ngang qua vạch đầu thì không đua', () {
    final course = courseOn(straight, 500, 1500);
    expect(follow(course, Runner(straight)..go(2000, 0)).runs, isEmpty);
    final across = Runner((m) => (m - 300, 500))..go(0, 600);
    final tracker = RaceTracker(course);
    for (final point in across.points) {
      expect(tracker.add(point), isNull);
    }
  });

  test('chờ ở vạch đầu và đứng lại ở vạch cuối không bị tính giờ', () {
    final runner = Runner(straight, noiseM: 3)
      ..go(0, 500)
      ..stay(500, 60)
      ..go(500, 1500)
      ..stay(1500, 60);
    final (:runs, lost: _) = follow(courseOn(straight, 500, 1500), runner);
    expect(runs.single.elapsed.inSeconds, closeTo(333, 12));
  });

  test('đứng nghỉ và tạm dừng giữa đoạn vẫn tính giờ', () {
    final course = courseOn(straight, 500, 1500);
    final stopped = Runner(straight)
      ..go(0, 1000)
      ..stay(1000, 45)
      ..go(1000, 2000);
    expect(follow(course, stopped).runs.single.elapsed.inSeconds, 378);
    final paused = Runner(straight)
      ..go(0, 1000)
      ..pause(90)
      ..go(1000, 2000);
    expect(
      follow(course, paused).runs.single.elapsed.inSeconds,
      closeTo(423, 2),
    );
  });

  test('rời đoạn quá 10 giây thì thôi đua; lạc vài giây thì không sao', () {
    final course = courseOn(straight, 500, 1500);
    (double, double) aside(double m) => (60, m);
    final left = Runner(straight)
      ..go(0, 900)
      ..go(900, 1100, path: aside)
      ..go(1100, 2000);
    final (:runs, :lost) = follow(course, left);
    expect(runs, isEmpty);
    expect(lost, 1);
    final glitch = Runner(straight)
      ..go(0, 900)
      ..go(900, 915, path: aside)
      ..go(915, 2000);
    expect(follow(course, glitch).runs, hasLength(1));
  });

  test('mất GPS quá 30 giây thì thôi đua, như máy chủ', () {
    final runner = Runner(straight)..go(0, 900);
    runner.seconds += 40;
    runner.go(1020, 2000);
    expect(follow(courseOn(straight, 500, 1500), runner).lost, 1);
  });

  test('chạy ba vòng khép kín thì tính ba lần', () {
    final lap = loop(400);
    final runner = Runner(lap)..go(-100, 1300);
    final (:runs, lost: _) = follow(courseOn(lap, 0, 400), runner);
    expect(runs, hasLength(3));
    for (final run in runs) {
      expect(run.elapsed.inSeconds, closeTo(133, 3));
    }
  });

  test('đi rồi về trên cùng con đường vẫn theo đúng chiều', () {
    (double, double) thereAndBack(double m) => (0, m < 1000 ? m : 2000 - m);
    final runner = Runner(thereAndBack, noiseM: 3)..go(0, 2000);
    final course = courseOn(thereAndBack, 400, 1600);
    expect(
      follow(course, runner).runs.single.elapsed.inSeconds,
      closeTo(400, 8),
    );
  });

  test('bỏ cuộc rồi chạy lại từ vạch đầu thì đua lại', () {
    final runner = Runner(straight)
      ..go(0, 800)
      ..go(800, 400)
      ..go(400, 2000);
    final (:runs, lost: _) = follow(courseOn(straight, 500, 1500), runner);
    expect(runs.single.elapsed.inSeconds, closeTo(333, 2));
  });

  group('bóng của kỷ lục', () {
    final course = courseOn(zigzag, 500, 1500);

    test('biết kỷ lục ở từng chỗ lúc mấy giây', () {
      final runner = Runner(zigzag)
        ..go(0, 1000, speed: 4)
        ..go(1000, 2000, speed: 2);
      final run = follow(course, runner).runs.single;
      final ghost = Ghost.of(
        course,
        runner.points,
        startedAt: run.startedAt,
        finishedAt: run.finishedAt,
      )!;
      expect(ghost.at(0), Duration.zero);
      expect(ghost.at(250).inSeconds, closeTo(62, 2));
      expect(ghost.at(500).inSeconds, closeTo(125, 2));
      expect(ghost.at(750).inSeconds, closeTo(250, 3));
      expect(ghost.at(course.lengthM), run.elapsed);
      final copy = Ghost.fromJson(ghost.toJson());
      expect(copy.at(333), ghost.at(333));
    });

    test('không dựng được khi đường chạy không đi hết đoạn', () {
      final runner = Runner(zigzag)..go(0, 1000);
      expect(
        Ghost.of(
          course,
          runner.points,
          startedAt: runner.points.first.time,
          finishedAt: runner.points.last.time,
        ),
        isNull,
      );
    });
  });

  test('GPS nhiễu 5 m: gần như luôn nhận ra và lệch ít giây', () {
    final course = courseOn(zigzag, 500, 1500);
    var found = 0;
    final errors = <double>[];
    for (var seed = 0; seed < 100; seed++) {
      final runner = Runner(zigzag, noiseM: 5, seed: seed)..go(0, 2000);
      final (:runs, lost: _) = follow(course, runner);
      if (runs.length != 1) continue;
      found++;
      errors.add((runs.single.elapsed.inMilliseconds / 1000 - 333.3).abs());
    }
    errors.sort();
    printOnFailure('$found lần, lệch ${errors[errors.length * 9 ~/ 10]} giây');
    expect(found, greaterThanOrEqualTo(97));
    expect(errors[errors.length * 9 ~/ 10], lessThan(6));
  });
}
