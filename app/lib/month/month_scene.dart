import '../app/calendar.dart';
import '../data/activity_store.dart';
import '../track/track_point.dart';

class DayBlock {
  const DayBlock({
    required this.day,
    required this.inMonth,
    required this.distanceM,
    required this.sport,
    required this.height,
  });

  final DateTime day;
  final bool inMonth;
  final double distanceM;

  /// Môn đi xa nhất trong ngày; trống khi nghỉ.
  final Sport? sport;

  /// So với ngày dài nhất tháng, từ 0 đến 1.
  final double height;
}

/// Một tháng xếp thành lưới: cột là thứ, hàng là tuần.
class MonthScene {
  const MonthScene._({
    required this.weeks,
    required this.longest,
    required this.activeDays,
    required this.distanceM,
    required this.ascentM,
    required this.moving,
    required this.bySport,
  });

  factory MonthScene.of(DateTime month, List<Activity> activities) {
    final inMonth = [
      for (final activity in activities)
        if (dayOf(activity.startedAt) case final day
            when day.year == month.year && day.month == month.month)
          activity,
    ];
    final totals = totalsByDay(inMonth);
    final farthest = totals.values.fold(
      0.0,
      (most, day) => day.distanceM > most ? day.distanceM : most,
    );
    final nextMonth = DateTime(month.year, month.month + 1);
    final weeks = <List<DayBlock>>[];
    for (
      var week = weekOf(DateTime(month.year, month.month));
      week.first.isBefore(nextMonth);
      week = weekOf(
        DateTime(week.first.year, week.first.month, week.first.day + 7),
      )
    ) {
      weeks.add([
        for (final day in week)
          DayBlock(
            day: day,
            inMonth: day.month == month.month,
            distanceM: totals[day]?.distanceM ?? 0,
            sport: totals[day]?.sport,
            height: farthest == 0
                ? 0
                : (totals[day]?.distanceM ?? 0) / farthest,
          ),
      ]);
    }

    final bySport = <Sport, double>{};
    for (final activity in inMonth) {
      bySport[activity.sport] =
          (bySport[activity.sport] ?? 0) + activity.distanceM;
    }
    return MonthScene._(
      weeks: weeks,
      longest: weeks
          .expand((week) => week)
          .where((block) => block.height == 1)
          .firstOrNull,
      activeDays: totals.length,
      distanceM: inMonth.fold(0, (sum, activity) => sum + activity.distanceM),
      ascentM: inMonth.fold(0, (sum, activity) => sum + activity.ascentM),
      moving: inMonth.fold(
        Duration.zero,
        (sum, activity) => sum + activity.moving,
      ),
      bySport: bySport,
    );
  }

  /// 4 đến 6 tuần, bắt đầu từ thứ Hai.
  final List<List<DayBlock>> weeks;

  /// Trống khi cả tháng chưa đi được mét nào.
  final DayBlock? longest;
  final int activeDays;
  final double distanceM;
  final double ascentM;
  final Duration moving;
  final Map<Sport, double> bySport;
}
