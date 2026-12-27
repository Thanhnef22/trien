import '../data/activity_store.dart';
import '../track/track_point.dart';

/// Nửa đêm đầu ngày, theo giờ của máy.
DateTime dayOf(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Bảy ngày của tuần chứa [time], bắt đầu từ thứ Hai.
List<DateTime> weekOf(DateTime time) {
  final day = dayOf(time);
  return [
    for (var i = 1; i <= 7; i++)
      DateTime(day.year, day.month, day.day - day.weekday + i),
  ];
}

class DayTotal {
  const DayTotal({
    required this.distanceM,
    required this.ascentM,
    required this.moving,
    required this.count,
    required this.sport,
  });

  final double distanceM;
  final double ascentM;
  final Duration moving;
  final int count;

  /// Môn đi xa nhất trong ngày.
  final Sport sport;
}

/// Buổi qua nửa đêm thuộc về ngày bắt đầu.
Map<DateTime, DayTotal> totalsByDay(Iterable<Activity> activities) {
  final byDay = <DateTime, List<Activity>>{};
  for (final activity in activities) {
    (byDay[dayOf(activity.startedAt)] ??= []).add(activity);
  }
  return byDay.map((day, list) => MapEntry(day, totalOf(list)));
}

/// [activities] không được trống.
DayTotal totalOf(List<Activity> activities) {
  final bySport = <Sport, double>{};
  var ascentM = 0.0;
  var moving = Duration.zero;
  for (final activity in activities) {
    bySport.update(
      activity.sport,
      (metres) => metres + activity.distanceM,
      ifAbsent: () => activity.distanceM,
    );
    ascentM += activity.ascentM;
    moving += activity.moving;
  }
  return DayTotal(
    distanceM: bySport.values.reduce((a, b) => a + b),
    ascentM: ascentM,
    moving: moving,
    count: activities.length,
    sport: bySport.entries.reduce((a, b) => b.value > a.value ? b : a).key,
  );
}
