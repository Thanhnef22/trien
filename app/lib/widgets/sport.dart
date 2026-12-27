import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../track/track_point.dart';

extension SportLabel on Sport {
  String get label => switch (this) {
    Sport.run => 'Chạy bộ',
    Sport.ride => 'Đạp xe',
    Sport.hike => 'Leo núi',
  };

  IconData get icon => switch (this) {
    Sport.run => Icons.directions_run_rounded,
    Sport.ride => Icons.directions_bike_rounded,
    Sport.hike => Icons.hiking_rounded,
  };
}

/// Biểu tượng môn trên đĩa chuyển màu.
class SportBadge extends StatelessWidget {
  const SportBadge({required this.sport, this.size = 22, super.key});

  final Sport sport;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (low, high) = TrienColors.of(context).ramp(sport);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [low, high],
        ),
      ),
      child: Icon(sport.icon, size: size * 0.62, color: Colors.white),
    );
  }
}
