import 'dart:math';

import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../widgets/sport.dart';
import 'month_scene.dart';

/// Tháng thành khu nhà nhìn chéo: mỗi ngày một cột, cao theo quãng đường.
class MonthView extends StatelessWidget {
  const MonthView({required this.scene, this.semanticLabel, super.key});

  final MonthScene scene;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    container: true,
    label: semanticLabel,
    child: CustomPaint(
      size: Size.infinite,
      painter: _MonthPainter(
        scene,
        TrienColors.of(context),
        MediaQuery.textScalerOf(context),
      ),
    ),
  );
}

class _MonthPainter extends CustomPainter {
  const _MonthPainter(this.scene, this.colors, this.scaler);

  final MonthScene scene;
  final TrienColors colors;
  final TextScaler scaler;

  static const _names = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Mặt sàn dẹt như đĩa của dải 3D.
  static const _pitch = 0.5;
  static const _slab = 11.0;

  /// Cột chừa khe quanh ô.
  static const _inset = 0.1;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = scene.weeks.length;
    final flagRoom = scaler.scale(34) + 18;
    final labelRoom = scaler.scale(12) + 6;
    // Lưới rộng (7 + hàng) nửa ô, chừa chỗ cho nhãn thứ ở mép trái dưới.
    final half = min(
      (size.width - 24) / (7 + rows + 0.6),
      (size.height - flagRoom - labelRoom - _slab) /
          ((7 + rows) * _pitch + 3.2),
    );
    final tall =
        size.height - flagRoom - labelRoom - _slab - (7 + rows) * half * _pitch;
    final origin = Offset(
      (size.width - (7 + rows) * half) / 2 + rows * half,
      flagRoom + tall,
    );

    /// Góc của ô: [weekday] tiến về bên phải, [week] tiến về bên trái.
    Offset at(double weekday, double week) =>
        origin +
        Offset((weekday - week) * half, (weekday + week) * half * _pitch);
    Path tile(double weekday, double week, double inset, [double lift = 0]) =>
        Path()..addPolygon([
          for (final (dx, dy) in [
            (inset, inset),
            (1 - inset, inset),
            (1 - inset, 1 - inset),
            (inset, 1 - inset),
          ])
            at(weekday + dx, week + dy).translate(0, -lift),
        ], true);

    _drawSlab(canvas, at, rows.toDouble());
    for (final (index, name) in _names.indexed) {
      final label = _text(name, TrienText.tab, colors.secondary);
      final spot = at(index + 0.5, rows + 0.35);
      label.paint(canvas, Offset(spot.dx - label.width, spot.dy + _slab - 2));
    }

    Offset? flag;
    // Từ sau ra trước theo từng đường chéo.
    for (var line = 0; line < 7 + rows - 1; line++) {
      for (var week = 0; week < rows; week++) {
        final weekday = line - week;
        if (weekday < 0 || weekday > 6) continue;
        final block = scene.weeks[week][weekday];
        final (x, y) = (weekday.toDouble(), week.toDouble());
        if (!block.inMonth) {
          _drawDashed(canvas, tile(x, y, _inset * 1.6));
        } else if (block.height <= 0) {
          canvas.drawPath(tile(x, y, _inset), Paint()..color = colors.well);
        } else {
          final lift = max(6.0, block.height * tall);
          _drawColumn(canvas, block, lift, (dx, dy) => at(x + dx, y + dy));
          canvas.drawPath(
            tile(x, y, _inset, lift),
            Paint()..color = Color.lerp(_colorOf(block), Colors.white, 0.42)!,
          );
          if (block == scene.longest) {
            flag = at(x + 0.5, y + 0.5).translate(0, -lift);
          }
        }
      }
    }
    if (flag != null) _drawFlag(canvas, size, flag, scene.longest!);
  }

  Color _colorOf(DayBlock block) {
    final (low, high) = colors.ramp(block.sport!);
    return Color.lerp(low, high, 0.2 + 0.7 * block.height)!;
  }

  void _drawSlab(
    Canvas canvas,
    Offset Function(double, double) at,
    double rows,
  ) {
    const edge = 0.3;
    final left = at(-edge, rows + edge);
    final front = at(7 + edge, rows + edge);
    final right = at(7 + edge, -edge);
    final back = at(-edge, -edge);
    const down = Offset(0, _slab);
    final top = Path()..addPolygon([back, right, front, left], true);
    canvas
      ..drawPath(
        top.shift(const Offset(-6, _slab + 12)),
        Paint()
          ..color = colors.shadowTint.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..drawPath(
        Path()
          ..addPolygon([left, front, front + down, left + down], true)
          ..addPolygon([front, right, right + down, front + down], true),
        Paint()..color = colors.plinthSide,
      )
      ..drawPath(top, Paint()..color = colors.surface);
  }

  void _drawColumn(
    Canvas canvas,
    DayBlock block,
    double lift,
    Offset Function(double, double) at,
  ) {
    final left = at(_inset, 1 - _inset);
    final front = at(1 - _inset, 1 - _inset);
    final right = at(1 - _inset, _inset);
    final color = _colorOf(block);
    // Nắng từ phía sau bên phải như dải 3D nên mặt trái tối hơn.
    for (final (a, b, shade) in [
      (left, front, Color.lerp(color, Colors.black, 0.12)!),
      (front, right, color),
    ]) {
      final face = Path()
        ..addPolygon([
          a,
          b,
          b.translate(0, -lift),
          a.translate(0, -lift),
        ], true);
      canvas.drawPath(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shade, Color.lerp(shade, Colors.white, 0.4)!],
          ).createShader(face.getBounds()),
      );
    }
  }

  void _drawDashed(Canvas canvas, Path path) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = colors.hairline;
    for (final metric in path.computeMetrics()) {
      for (var from = 0.0; from < metric.length; from += 5) {
        canvas.drawPath(metric.extractPath(from, from + 2.5), paint);
      }
    }
  }

  void _drawFlag(Canvas canvas, Size size, Offset top, DayBlock block) {
    final title = _text(
      '${_names[block.day.weekday - 1]} ${block.day.day} · '
      '${formatKm(block.distanceM)} km',
      TrienText.metric.copyWith(fontSize: 15),
      colors.ink,
    );
    final caption = _text(
      'DÀI NHẤT · ${block.sport!.label.toUpperCase()}',
      TrienText.tab,
      colors.secondary,
    );
    final width = max(title.width, caption.width) + 20;
    final height = title.height + caption.height + 14;
    final box = Rect.fromLTWH(
      (top.dx - width * 0.4).clamp(0, max(0, size.width - width)),
      max(0, top.dy - 14 - height),
      width,
      height,
    );
    final shape = RRect.fromRectAndRadius(
      box,
      const Radius.circular(TrienRadius.flag),
    );
    canvas
      ..drawLine(top, Offset(top.dx, box.bottom), Paint()..color = colors.ink)
      ..drawCircle(top, 3.5, Paint()..color = colors.surface)
      ..drawCircle(
        top,
        3.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colors.ink,
      )
      ..drawRRect(
        shape.shift(const Offset(0, 4)),
        Paint()
          ..color = colors.shadowTint.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRRect(shape, Paint()..color = colors.surface);
    title.paint(canvas, box.topLeft + const Offset(10, 6));
    caption.paint(canvas, box.topLeft + Offset(10, 9 + title.height));
  }

  TextPainter _text(String text, TextStyle style, Color color) => TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  bool shouldRepaint(_MonthPainter old) =>
      old.scene != scene || old.colors != colors || old.scaler != scaler;
}
