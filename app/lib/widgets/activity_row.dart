import 'dart:isolate';

import 'package:flutter/material.dart';

import '../app/app_scope.dart';
import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../ribbon/ribbon_view.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import 'controls.dart';
import 'figure.dart';
import 'sport.dart';

/// Một buổi tập trong Nhật ký.
class ActivityRow extends StatelessWidget {
  const ActivityRow({required this.activity, required this.onTap, super.key});

  final Activity activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final when = formatWhen(activity.startedAt, AppScope.of(context).now());
    final mono = TrienText.dataMono.copyWith(color: colors.secondary);
    return MergeSemantics(
      child: Panel(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SportBadge(sport: activity.sport),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${activity.sport.label} · $when'.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TrienText.legend.copyWith(
                            color: colors.secondary,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activity.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TrienText.rowTitle.copyWith(color: colors.ink),
                  ),
                  const SizedBox(height: 4),
                  Figure(formatKm(activity.distanceM), unit: 'km'),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 10,
                    children: [
                      Text(
                        '↑ ${formatMetres(activity.ascentM)} m',
                        style: mono,
                      ),
                      Text(formatDuration(activity.moving), style: mono),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 118,
              height: 92,
              child: ExcludeSemantics(child: _MiniRibbon(activity)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniRibbon extends StatefulWidget {
  const _MiniRibbon(this.activity);

  final Activity activity;

  @override
  State<_MiniRibbon> createState() => _MiniRibbonState();
}

class _MiniRibbonState extends State<_MiniRibbon> {
  /// Đường chạy đã lưu không đổi nữa. Chỉ giữ vài chục buổi để không tốn RAM.
  static final _cache = <String, TrackSummary>{};
  static const _cacheSize = 30;

  late TrackSummary? _summary = _cache[widget.activity.id];

  /// Tách riêng để hàm gửi sang isolate không kéo theo cả State.
  static Future<TrackSummary> _summarize(
    List<TrackPoint> points,
    Sport sport,
  ) => Isolate.run(() => TrackSummary.of(points, sport));

  @override
  void initState() {
    super.initState();
    if (_summary == null) _load();
  }

  @override
  void didUpdateWidget(_MiniRibbon old) {
    super.didUpdateWidget(old);
    if (!old.activity.trackSaved && _summary == null) _load();
  }

  Future<void> _load() async {
    final Activity(:id, :sport, :trackSaved) = widget.activity;
    // Lướt Nhật ký không được tải hàng loạt đường đi.
    if (!trackSaved) return;
    try {
      final points = await AppScope.of(context).store.pointsOf(id);
      final summary = await _summarize(points, sport);
      if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
      _cache[id] = summary;
      if (mounted) setState(() => _summary = summary);
    } on Object {
      // Thiếu hình nhỏ không cản trở việc dùng Nhật ký.
    }
  }

  @override
  Widget build(BuildContext context) => RibbonView(
    summary: _summary,
    sport: widget.activity.sport,
    showPlinth: false,
  );
}
