import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/calendar.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../ribbon/ribbon_view.dart';
import '../track/track_summary.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';
import 'detail_screen.dart';
import 'settings_screen.dart';

/// Buổi tập gần nhất và tổng của tuần này.
class TodayScreen extends StatelessWidget {
  const TodayScreen({required this.onStart, super.key});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Sky(
    strength: 1,
    child: SafeArea(
      bottom: false,
      child: Loaded(
        source: AppScope.of(context).store.watchFinished,
        builder: (context, activities) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 16,
              ),
              sliver: SliverList.list(
                children: [
                  _header(context),
                  if (activities.isEmpty)
                    ..._empty(context)
                  else
                    ..._latest(context, activities),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) {
    final colors = TrienColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TrienSpace.titleMargin,
        12,
        TrienSpace.titleMargin,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDay(AppScope.of(context).now()).toUpperCase(),
                  style: TrienText.legend.copyWith(color: colors.secondary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Buổi gần nhất',
                  style: TrienText.outingName.copyWith(color: colors.ink),
                ),
              ],
            ),
          ),
          RoundButton(
            icon: Icons.settings_rounded,
            tooltip: 'Cài đặt',
            onPressed: () => Navigator.push(context, SettingsScreen.route()),
          ),
        ],
      ),
    );
  }

  List<Widget> _empty(BuildContext context) {
    final colors = TrienColors.of(context);
    return [
      const SizedBox(
        height: TrienSpace.heroHeight,
        child: RibbonView(summary: null, sport: .run),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: TrienSpace.titleMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đường chạy của bạn sẽ hiện ở đây',
              style: TrienText.outingName.copyWith(color: colors.ink),
            ),
            const SizedBox(height: 6),
            Text(
              'Ghi một buổi chạy, đạp xe hoặc leo núi để dựng dải địa hình.',
              style: TrienText.caption.copyWith(
                color: colors.secondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Ghi buổi đầu tiên',
              icon: Icons.play_arrow_rounded,
              onPressed: onStart,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _latest(BuildContext context, List<Activity> activities) {
    final colors = TrienColors.of(context);
    final scope = AppScope.of(context);
    final latest = activities.first;
    final week = weekOf(scope.now()).toSet();
    final thisWeek = [
      for (final activity in activities)
        if (week.contains(dayOf(activity.startedAt))) activity,
    ];
    final (low, high) = colors.ramp(latest.sport);
    return [
      SizedBox(
        height: TrienSpace.heroHeight,
        child: Loaded<TrackSummary>(
          key: ValueKey(latest.id),
          source: () => Stream.fromFuture(scope.store.summaryOf(latest.id)),
          builder: (context, summary) => RibbonView(
            summary: summary,
            sport: latest.sport,
            interactive: true,
            semanticLabel: ribbonLabel(latest),
          ),
        ),
      ),
      MergeSemantics(
        child: InkWell(
          onTap: () => Navigator.push(context, DetailScreen.route(latest.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TrienSpace.titleMargin,
              vertical: 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 20,
                      height: 6,
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        gradient: LinearGradient(colors: [low, high]),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${latest.sport.label} · '
                                '${formatWhen(latest.startedAt, scope.now())}'
                            .toUpperCase(),
                        style: TrienText.legend.copyWith(
                          color: colors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Figure(
                        formatKm(latest.distanceM),
                        unit: 'km',
                        style: TrienText.heroFigure,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (value, icon) in [
                          (
                            '${formatMetres(latest.ascentM)} m',
                            Icons.north_east_rounded,
                          ),
                          (formatDuration(latest.moving), Icons.timer_outlined),
                          (
                            '${formatEffort(latest.sport, latest.moving, latest.distanceM)}'
                                ' ${effortUnit(latest.sport)}',
                            Icons.speed_rounded,
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  value,
                                  style: TrienText.metric.copyWith(
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(icon, size: 16, color: colors.secondary),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  latest.name,
                  style: TrienText.outingName.copyWith(color: colors.ink),
                ),
              ],
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: TrienSpace.margin),
        child: Panel(
          radius: TrienRadius.strip,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tuần này ${formatKm(thisWeek.fold(0, (sum, a) => sum + a.distanceM))} km',
                style: TrienText.body.copyWith(color: colors.ink),
              ),
              const SizedBox(height: 2),
              Text(
                thisWeek.isEmpty
                    ? 'Chưa có buổi nào'
                    : '${thisWeek.length} buổi · '
                          '${formatDuration(totalOf(thisWeek).moving)} · leo '
                          '${formatMetres(totalOf(thisWeek).ascentM)} m',
                style: TrienText.caption.copyWith(color: colors.secondary),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}
