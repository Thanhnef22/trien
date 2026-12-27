import 'package:flutter_test/flutter_test.dart';
import 'package:trien/app/calendar.dart';
import 'package:trien/data/activity_store.dart';
import 'package:trien/track/track_point.dart';

Activity activity(DateTime start, double km, [Sport sport = Sport.run]) =>
    Activity(
      id: '$start',
      sport: sport,
      name: 'x',
      startedAt: start.toUtc(),
      endedAt: start.toUtc(),
      distanceM: km * 1000,
      ascentM: 0,
      moving: const Duration(minutes: 30),
      imported: false,
    );

void main() {
  test('tuần bắt đầu thứ Hai', () {
    final monday = DateTime(2026, 11, 23);
    expect(weekOf(DateTime(2026, 11, 23, 0, 1)).first, monday);
    expect(weekOf(DateTime(2026, 11, 29, 23, 59)).first, monday);
    expect(weekOf(DateTime(2026, 11, 29)).last, DateTime(2026, 11, 29));
    expect(weekOf(DateTime(2027)).first, DateTime(2026, 12, 28));
  });

  test('buổi qua nửa đêm thuộc ngày bắt đầu, môn dài hơn được chọn', () {
    final totals = totalsByDay([
      activity(DateTime(2026, 11, 28, 23, 50), 5),
      activity(DateTime(2026, 11, 28, 8), 20, Sport.ride),
      activity(DateTime(2026, 11, 29, 0, 5), 3),
    ]);
    final saturday = totals[DateTime(2026, 11, 28)]!;
    expect(saturday.distanceM, 25000);
    expect(saturday.moving, const Duration(hours: 1));
    expect(saturday.sport, Sport.ride);
    expect(totals[DateTime(2026, 11, 29)]!.distanceM, 3000);
  });
}
