import 'dart:math';

import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../data/activity_store.dart';
import '../ribbon/ribbon_scene.dart';
import '../ribbon/ribbon_view.dart';
import '../track/track_summary.dart';
import '../widgets/sport.dart';

/// Nội dung của video: dải 3D xoay một vòng và ba con số.
class Story {
  const Story(this.activity, this.track, this.colors);

  /// Khung dọc, phóng gấp đôi khi ghi thành 720 × 1280.
  static const size = Size(360, 640);
  static const _ribbon = Rect.fromLTWH(12, 92, 336, 330);

  final Activity activity;

  /// Đã cắt vùng giữ kín bằng `openTrack`.
  final TrackSummary track;
  final TrienColors colors;

  /// Không còn gì để vẽ sau khi cắt hai đầu.
  bool get empty => RibbonScene.of(track).walls.isEmpty;

  /// [t] từ 0 tới 1; khung cuối nối liền khung đầu. Không có tên buổi, ngày giờ
  /// hay địa điểm.
  void paint(Canvas canvas, double t) {
    final full = Offset.zero & size;
    canvas
      ..drawRect(
        full,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.6],
            colors: [colors.sky, colors.canvas],
          ).createShader(full),
      )
      ..drawRect(
        full,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.84, -0.9),
            radius: 0.8,
            colors: [colors.sunGlow, colors.sunGlow.withValues(alpha: 0)],
          ).createShader(full),
      );
    _text(canvas, 'Triền', TrienText.screenTitle, const Offset(24, 32));
    _text(
      canvas,
      activity.sport.label.toUpperCase(),
      TrienText.legend,
      const Offset(24, 78),
      color: colors.secondary,
    );

    canvas
      ..save()
      ..translate(_ribbon.left, _ribbon.top);
    paintRibbon(
      canvas,
      _ribbon.size,
      scene: RibbonScene.of(track, yaw: 2 * pi * t),
      sport: activity.sport,
      colors: colors,
    );
    canvas.restore();

    _figure(
      canvas,
      'KM',
      formatKm(activity.distanceM, decimals: 2),
      const Offset(24, 446),
      style: TrienText.heroFigure.copyWith(fontSize: 84),
    );
    _figure(
      canvas,
      'THỜI GIAN',
      formatDuration(activity.moving),
      const Offset(24, 562),
    );
    _figure(
      canvas,
      'LEO (M)',
      formatMetres(activity.ascentM),
      const Offset(196, 562),
    );
  }

  void _figure(
    Canvas canvas,
    String legend,
    String value,
    Offset at, {
    TextStyle style = TrienText.cardFigure,
  }) {
    final height = _text(canvas, value, style, at);
    _text(
      canvas,
      legend,
      TrienText.legend,
      at + Offset(0, height + 4),
      color: colors.secondary,
    );
  }

  double _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset at, {
    Color? color,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: color ?? colors.ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
