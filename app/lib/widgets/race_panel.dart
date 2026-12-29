import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../race/coach.dart';
import 'controls.dart';

/// Đang nhanh hay chậm hơn kỷ lục bao nhiêu trên đoạn đường này.
class RacePanel extends StatelessWidget {
  const RacePanel(this.race, {super.key});

  final LiveRace race;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final note = TrienText.body.copyWith(color: colors.secondary);
    final seconds = roundedSeconds(race.behind);
    final gap = formatDuration(Duration(seconds: seconds.abs()));
    return Panel(
      child: MergeSemantics(
        child: Column(
          children: [
            Text(
              race.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TrienText.rowTitle.copyWith(color: colors.ink),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    seconds > 0
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 32,
                    color: seconds > 0 ? colors.runHigh : colors.hikeHigh,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    gap,
                    style: TrienText.screenTitle.copyWith(
                      color: colors.ink,
                      fontSize: 48,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              switch (seconds) {
                0 => 'Bằng kỷ lục ${formatDuration(race.record)}',
                < 0 => 'Nhanh hơn kỷ lục ${formatDuration(race.record)}',
                _ => 'Chậm hơn kỷ lục ${formatDuration(race.record)}',
              },
              textAlign: TextAlign.center,
              style: note,
            ),
            const SizedBox(height: 2),
            Text(
              race.finished
                  ? 'Về đích ${formatDuration(race.elapsed)}, tạm tính'
                  : 'Còn ${formatMetres(race.leftM)} m',
              textAlign: TextAlign.center,
              style: note,
            ),
          ],
        ),
      ),
    );
  }
}
