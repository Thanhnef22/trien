import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/month/month_scene.dart';
import 'package:trien/track/track_point.dart';

Activity activity(DateTime start, double km, [Sport sport = Sport.run]) =>
    Activity(
      id: '$start$sport',
      sport: sport,
      name: 'x',
      startedAt: start.toUtc(),
      endedAt: start.toUtc(),
      distanceM: km * 1000,
      ascentM: 100,
      moving: const Duration(minutes: 30),
      imported: false,
    );

void main() {
  test('tháng 2/2027 có 4 tuần, tháng 8/2027 có 6 tuần', () {
    final february = MonthScene.of(DateTime(2027, 2), []);
    expect(february.weeks, hasLength(4));
    expect(february.weeks.first.first.day, DateTime(2027, 2));
    expect(february.weeks.expand((week) => week).every((d) => d.inMonth), true);

    final august = MonthScene.of(DateTime(2027, 8), []);
    expect(august.weeks, hasLength(6));
    expect(august.weeks.first.first.day, DateTime(2027, 7, 26));
    expect(august.weeks.first.first.inMonth, isFalse);
    expect(august.weeks.last.last.day, DateTime(2027, 9, 5));
  });

  test('ngày có hai môn lấy màu môn dài hơn, cao theo tổng', () {
    final scene = MonthScene.of(DateTime(2026, 11), [
      activity(DateTime(2026, 11, 3, 6), 5),
      activity(DateTime(2026, 11, 3, 17), 15, Sport.ride),
      activity(DateTime(2026, 11, 4, 6), 10),
    ]);
    final days = {
      for (final block in scene.weeks.expand((week) => week)) block.day: block,
    };
    final third = days[DateTime(2026, 11, 3)]!;
    expect(third.sport, Sport.ride);
    expect(third.distanceM, 20000);
    expect(days[DateTime(2026, 11, 4)]!.height, 0.5);
    expect(scene.bySport, {Sport.run: 15000, Sport.ride: 15000});
    expect(scene.moving, const Duration(minutes: 90));
    expect(scene.ascentM, 300);
  });

  test('ngày dài nhất cao 1, ngày nghỉ cao 0', () {
    final scene = MonthScene.of(DateTime(2026, 11), [
      activity(DateTime(2026, 11, 21, 6), 62.4, Sport.ride),
      activity(DateTime(2026, 11, 22, 6), 5),
    ]);
    expect(scene.longest!.day, DateTime(2026, 11, 21));
    expect(scene.longest!.height, 1);
    final blocks = scene.weeks.expand((week) => week);
    expect(
      blocks.where((block) => block.height == 0),
      hasLength(blocks.length - 2),
    );
    expect(MonthScene.of(DateTime(2026, 11), []).longest, isNull);
  });

  test('buổi của tháng khác không tính, kể cả ngày ló ra ở rìa', () {
    final scene = MonthScene.of(DateTime(2026, 11), [
      activity(DateTime(2026, 10, 31, 23, 50), 5),
      activity(DateTime(2026, 12, 1, 0, 5), 5),
    ]);
    expect(scene.distanceM, 0);
    expect(scene.longest, isNull);
  });

  test('ngày chỉ có buổi 0 mét không làm hỏng chiều cao', () {
    final scene = MonthScene.of(DateTime(2026, 11), [
      activity(DateTime(2026, 11, 3, 6), 0),
    ]);
    expect(
      scene.weeks.expand((week) => week).every((d) => d.height == 0),
      true,
    );
    expect(scene.longest, isNull);
  });
}
