import 'dart:math';

import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';

/// Dải địa hình trải phẳng: ngang là quãng đường, dọc là độ cao.
class ProfileChart extends StatelessWidget {
  const ProfileChart({required this.summary, required this.sport, super.key});

  final TrackSummary summary;
  final Sport sport;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final spots = [
      for (final (index, kept) in summary.kept.indexed)
        if (summary.altitudes[index] case final altitude?)
          Offset(kept.distanceM, altitude),
    ];
    if (spots.length < 2 || summary.distanceM <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          'Buổi này không có dữ liệu độ cao.',
          style: TrienText.caption.copyWith(color: colors.secondary),
        ),
      );
    }
    final low = spots.map((spot) => spot.dy).reduce(min);
    final high = spots.map((spot) => spot.dy).reduce(max);
    return Semantics(
      image: true,
      label:
          'Biểu đồ độ cao, thấp nhất ${formatMetres(low)} mét, '
          'cao nhất ${formatMetres(high)} mét',
      child: SizedBox(
        height: 130,
        width: double.infinity,
        child: CustomPaint(
          painter: _ProfilePainter(
            spots: spots,
            low: low,
            high: high,
            distanceM: summary.distanceM,
            sport: sport,
            colors: colors,
            scaler: MediaQuery.textScalerOf(context),
          ),
        ),
      ),
    );
  }
}

class _ProfilePainter extends CustomPainter {
  const _ProfilePainter({
    required this.spots,
    required this.low,
    required this.high,
    required this.distanceM,
    required this.sport,
    required this.colors,
    required this.scaler,
  });

  final List<Offset> spots;
  final double low;
  final double high;
  final double distanceM;
  final Sport sport;
  final TrienColors colors;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final axis = _label('0');
    final base = size.height - axis.height - 6;
    const top = 8.0;
    // Đường gần như phẳng thì không phóng đại thành núi.
    final range = max(high - low, 20.0);
    Offset at(Offset spot) => Offset(
      spot.dx / distanceM * size.width,
      base - 14 - (spot.dy - low) / range * (base - 14 - top),
    );

    final crest = Path()..moveTo(0, at(spots.first).dy);
    for (final spot in spots) {
      final point = at(spot);
      crest.lineTo(point.dx, point.dy);
    }
    crest.lineTo(size.width, at(spots.last).dy);
    final area = Path.from(crest)
      ..lineTo(size.width, base)
      ..lineTo(0, base)
      ..close();
    final (rampLow, rampHigh) = colors.ramp(sport);
    canvas
      ..drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.7, 1],
            colors: [rampHigh, rampLow, rampLow.withValues(alpha: 0)],
          ).createShader(Rect.fromLTRB(0, top, size.width, base)),
      )
      ..drawPath(
        crest,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colors.surface.withValues(alpha: 0.8),
      );

    final summit = at(spots.reduce((a, b) => b.dy > a.dy ? b : a));
    canvas
      ..drawCircle(summit, 4, Paint()..color = colors.surface)
      ..drawCircle(
        summit,
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colors.ink,
      );

    final total = _label('${formatKm(distanceM)} km');
    total.paint(
      canvas,
      Offset(size.width - total.width, size.height - total.height),
    );
    final step = const [
      1,
      2,
      5,
      10,
      20,
      50,
      100,
      200,
    ].firstWhere((km) => distanceM / 1000 / km <= 5, orElse: () => 500);
    for (var km = 0; km * 1000 < distanceM; km += step) {
      final label = _label('$km');
      final x = max(0.0, km * 1000 / distanceM * size.width - label.width / 2);
      if (x + label.width + 8 > size.width - total.width) break;
      label.paint(canvas, Offset(x, size.height - label.height));
    }
  }

  TextPainter _label(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: TrienText.dataMono.copyWith(color: colors.secondary, fontSize: 10),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  bool shouldRepaint(_ProfilePainter old) =>
      old.spots != spots || old.colors != colors || old.scaler != scaler;
}
