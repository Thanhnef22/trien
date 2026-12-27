import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/calendar.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../widgets/activity_row.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/sky.dart';
import '../widgets/week_strip.dart';
import 'detail_screen.dart';

/// Mọi buổi tập, mới nhất trước.
class LogbookScreen extends StatelessWidget {
  const LogbookScreen({super.key});

  @override
  Widget build(BuildContext context) => Sky(
    child: SafeArea(
      bottom: false,
      child: Loaded(
        source: AppScope.of(context).store.watchFinished,
        builder: _list,
      ),
    ),
  );

  Widget _list(BuildContext context, List<Activity> activities) {
    final colors = TrienColors.of(context);
    final today = AppScope.of(context).now();
    final totals = totalsByDay(activities);
    final moving = [for (final day in weekOf(today)) ?totals[day]?.moving]
        .fold(Duration.zero, (sum, time) => sum + time);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(TrienSpace.margin, 12, 18, 0),
          sliver: SliverList.list(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${activities.length} BUỔI',
                      style: TrienText.legend.copyWith(color: colors.secondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Nhật ký',
                      style: TrienText.screenTitle.copyWith(color: colors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Figure(
                            formatDuration(moving),
                            style: TrienText.outingName,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'TUẦN NÀY',
                            style: TrienText.legend.copyWith(
                              color: colors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 7,
                      child: WeekStrip(totals: totals, today: today),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TrienSpace.cardGap),
              if (activities.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    'Chưa có buổi tập nào',
                    textAlign: TextAlign.center,
                    style: TrienText.body.copyWith(color: colors.secondary),
                  ),
                ),
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            TrienSpace.margin,
            0,
            TrienSpace.margin,
            MediaQuery.paddingOf(context).bottom + 16,
          ),
          sliver: SliverList.separated(
            itemCount: activities.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: TrienSpace.cardGap),
            itemBuilder: (context, index) {
              final activity = activities[index];
              return ActivityRow(
                key: ValueKey(activity.id),
                activity: activity,
                onTap: () =>
                    Navigator.push(context, DetailScreen.route(activity.id)),
              );
            },
          ),
        ),
      ],
    );
  }
}
