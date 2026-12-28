import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../segments/segment_api.dart';
import '../track/track_point.dart';
import 'controls.dart';
import 'figure.dart';
import 'sport.dart';

/// Một đoạn đường trong danh sách quanh đây.
class SegmentRow extends StatelessWidget {
  const SegmentRow({
    required this.segment,
    required this.here,
    required this.onTap,
    super.key,
  });

  final SegmentSummary segment;
  final TrackPoint here;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final away = distanceBetween(here, segment.start);
    return MergeSemantics(
      child: Panel(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SportBadge(sport: segment.sport),
                const SizedBox(width: 8),
                Text(
                  segment.sport.label.toUpperCase(),
                  style: TrienText.legend.copyWith(color: colors.secondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              segment.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TrienText.rowTitle.copyWith(color: colors.ink),
            ),
            const SizedBox(height: 4),
            Figure(formatKm(segment.lengthM, decimals: 2), unit: 'km'),
            const SizedBox(height: 6),
            Text(
              away < 50
                  ? 'Bắt đầu ngay gần bạn'
                  : 'Cách ${formatKm(away)} km về hướng '
                        '${formatHeading(headingBetween(here, segment.start))}',
              style: TrienText.caption.copyWith(color: colors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}
