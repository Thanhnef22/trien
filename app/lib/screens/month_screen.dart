import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../month/month_scene.dart';
import '../month/month_view.dart';
import '../track/track_point.dart';
import '../widgets/controls.dart';
import '../widgets/figure.dart';
import '../widgets/loaded.dart';
import '../widgets/sky.dart';
import '../widgets/sport.dart';

/// Thống kê từng tháng.
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key});

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  /// 0 là tháng này, 1 là tháng trước.
  int _back = 0;

  @override
  Widget build(BuildContext context) => Sky(
    child: SafeArea(
      bottom: false,
      child: Loaded(
        source: AppScope.of(context).store.watchFinished,
        builder: _month,
      ),
    ),
  );

  Widget _month(BuildContext context, List<Activity> activities) {
    final colors = TrienColors.of(context);
    final now = AppScope.of(context).now();
    final month = DateTime(now.year, now.month - _back);
    final scene = MonthScene.of(month, activities);
    final name = month.year == now.year
        ? 'Tháng ${month.month}'
        : 'Tháng ${month.month}/${month.year}';
    final longest = scene.longest;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            TrienSpace.margin,
            12,
            TrienSpace.margin,
            MediaQuery.paddingOf(context).bottom + 16,
          ),
          sliver: SliverList.list(
            children: [
              Row(
                children: [
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${scene.activeDays} NGÀY CÓ TẬP',
                          style: TrienText.legend.copyWith(
                            color: colors.secondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            name,
                            style: TrienText.screenTitle.copyWith(
                              color: colors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  RoundButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Tháng trước',
                    onPressed: () => setState(() => _back++),
                  ),
                  const SizedBox(width: 8),
                  RoundButton(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Tháng sau',
                    onPressed: _back == 0
                        ? null
                        : () => setState(() => _back--),
                  ),
                ],
              ),
              SizedBox(
                height: 380,
                child: MonthView(
                  scene: scene,
                  semanticLabel: longest == null
                      ? '$name: chưa có quãng đường nào'
                      : '$name: ${scene.activeDays} ngày có tập, dài nhất '
                            '${formatDay(longest.day)} với '
                            '${formatKm(longest.distanceM)} km',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                spacing: 10,
                children: [
                  for (final (legend, value, unit) in [
                    ('QUÃNG ĐƯỜNG', formatKm(scene.distanceM), 'km'),
                    ('ĐỘ CAO LEO', formatMetres(scene.ascentM), 'm'),
                    ('THỜI GIAN', formatDuration(scene.moving), null),
                  ])
                    Expanded(
                      child: MergeSemantics(
                        child: Panel(
                          radius: TrienRadius.tile,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  legend,
                                  style: TrienText.legend.copyWith(
                                    color: colors.secondary,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Figure(
                                value,
                                unit: unit,
                                style: TrienText.outingName,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (scene.distanceM > 0) ...[
                const SizedBox(height: 10),
                _BySport(scene.bySport),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _BySport extends StatelessWidget {
  const _BySport(this.bySport);

  final Map<Sport, double> bySport;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final parts = [
      for (final sport in Sport.values)
        if (bySport[sport] case final metres? when metres > 0) (sport, metres),
    ];
    return Panel(
      radius: TrienRadius.tile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'THEO MÔN',
            style: TrienText.legend.copyWith(color: colors.secondary),
          ),
          const SizedBox(height: 10),
          Row(
            spacing: 3,
            children: [
              for (final (sport, metres) in parts)
                Expanded(
                  flex: metres.ceil(),
                  child: Container(
                    height: 9,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      gradient: LinearGradient(
                        colors: [colors.ramp(sport).$1, colors.ramp(sport).$2],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final (sport, metres) in parts)
                MergeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      SportBadge(sport: sport, size: 18),
                      Text(
                        sport.label,
                        style: TrienText.caption.copyWith(
                          color: colors.secondary,
                        ),
                      ),
                      Text(
                        '${formatKm(metres)} km',
                        style: TrienText.metric.copyWith(
                          color: colors.ink,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
