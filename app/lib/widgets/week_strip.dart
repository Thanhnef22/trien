import 'dart:math';

import 'package:flutter/material.dart';

import '../app/calendar.dart';
import '../app/format.dart';
import '../app/theme.dart';

/// Bảy cột của tuần, cao theo quãng đường mỗi ngày.
class WeekStrip extends StatelessWidget {
  const WeekStrip({required this.totals, required this.today, super.key});

  final Map<DateTime, DayTotal> totals;
  final DateTime today;

  static const _names = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  static const _barHeight = 40.0;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final days = weekOf(today);
    final longest = days.map((day) => totals[day]?.distanceM ?? 0).reduce(max);
    return Row(
      children: [
        for (final (index, day) in days.indexed)
          Expanded(
            child: _day(
              colors,
              _names[index],
              day,
              totals[day],
              longest,
              isToday: day == dayOf(today),
            ),
          ),
      ],
    );
  }

  Widget _day(
    TrienColors colors,
    String name,
    DateTime day,
    DayTotal? total,
    double longest, {
    required bool isToday,
  }) {
    final (low, high) = colors.ramp(total?.sport ?? .run);
    final filled = total == null || longest <= 0
        ? 0.0
        : max(9.0, _barHeight * total.distanceM / longest);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          '${formatDay(day)}: '
          '${total == null ? 'nghỉ' : '${formatKm(total.distanceM)} km'}',
      child: Column(
        children: [
          Container(
            width: 9,
            height: _barHeight,
            alignment: Alignment.bottomCenter,
            decoration: ShapeDecoration(
              color: colors.well,
              shape: const StadiumBorder(),
            ),
            child: Container(
              height: filled,
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [low, high],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              style: TrienText.tab.copyWith(color: colors.secondary),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: isToday ? colors.ink : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                style: TrienText.metric.copyWith(
                  fontSize: 14,
                  color: isToday ? colors.canvas : colors.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
