import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/format.dart';
import '../app/theme.dart';
import '../track/track_point.dart';
import '../track/track_summary.dart';
import 'ribbon_scene.dart';

/// Dải địa hình của một buổi tập, đứng trên đĩa. [summary] trống thì chỉ có
/// đĩa.
class RibbonView extends StatefulWidget {
  const RibbonView({
    required this.summary,
    required this.sport,
    this.interactive = false,
    this.showPlinth = true,
    this.semanticLabel,
    super.key,
  });

  final TrackSummary? summary;
  final Sport sport;

  /// Kéo ngang để xoay.
  final bool interactive;

  /// Kèm đĩa, nhãn đỉnh và nhãn xuất phát.
  final bool showPlinth;
  final String? semanticLabel;

  @override
  State<RibbonView> createState() => _RibbonViewState();
}

class _RibbonViewState extends State<RibbonView> {
  double _yaw = 0;
  late RibbonScene? _scene = _build();

  RibbonScene? _build() => switch (widget.summary) {
    final summary? => RibbonScene.of(summary, yaw: _yaw),
    null => null,
  };

  @override
  void didUpdateWidget(RibbonView old) {
    super.didUpdateWidget(old);
    if (old.summary != widget.summary) _scene = _build();
  }

  void _turn(DragUpdateDetails details) {
    final width = context.size?.width ?? 1;
    setState(() {
      _yaw += details.delta.dx * 2 / width;
      _scene = _build();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final scene = _scene;
    final empty = scene == null || scene.walls.isEmpty;

    Widget view = Stack(
      fit: StackFit.expand,
      children: [
        if (widget.showPlinth)
          RepaintBoundary(child: CustomPaint(painter: _PlinthPainter(colors))),
        if (!empty)
          RepaintBoundary(
            child: CustomPaint(
              painter: _RibbonPainter(
                scene: scene,
                sport: widget.sport,
                colors: colors,
                scaler: scaler,
                showPlinth: widget.showPlinth,
              ),
            ),
          )
        else if (widget.showPlinth)
          CustomPaint(painter: _CaptionPainter(colors, scaler)),
      ],
    );
    if (widget.interactive && !empty) {
      view = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: _turn,
        child: view,
      );
    }
    return Semantics(
      image: true,
      container: true,
      label: empty ? 'Chưa có đường chạy' : widget.semanticLabel,
      child: view,
    );
  }
}

/// Vẽ dải đứng trên đĩa thẳng lên [canvas], cho video. Không có nhãn xuất phát,
/// vì đường trong video đã bị cắt hai đầu.
void paintRibbon(
  Canvas canvas,
  Size size, {
  required RibbonScene scene,
  required Sport sport,
  required TrienColors colors,
}) {
  _PlinthPainter(colors).paint(canvas, size);
  _RibbonPainter(
    scene: scene,
    sport: sport,
    colors: colors,
    scaler: TextScaler.noScaling,
    showPlinth: true,
    showStart: false,
  ).paint(canvas, size);
}

/// Đổi tọa độ của [RibbonScene] sang điểm ảnh.
class _Frame {
  /// Chừa chỗ cho cả đĩa và các nhãn.
  _Frame(Size size) {
    // Phía trên tâm cần chỗ cho vách xa nhất, phía dưới cho nửa đĩa trước.
    const above = 0.95;
    const below = ribbonPitch;
    radius = max(
      1,
      min(
        size.width * 0.47,
        (size.height - _labelRoom - wall) / (above + below),
      ),
    );
    final spare = size.height - _labelRoom - wall - radius * (above + below);
    center = Offset(size.width / 2, _flagRoom + spare / 2 + radius * above);
  }

  /// Chỉ có dải, phóng vừa khít khung.
  _Frame.around(RibbonScene scene, Size size) {
    final corners = [
      for (final wall in scene.walls) ...[
        wall.footA,
        wall.footB,
        wall.crestA,
        wall.crestB,
      ],
    ];
    final left = corners.map((corner) => corner.dx).reduce(min);
    final right = corners.map((corner) => corner.dx).reduce(max);
    final top = corners.map((corner) => corner.dy).reduce(min);
    final bottom = corners.map((corner) => corner.dy).reduce(max);
    radius = max(
      1,
      min(
        (size.width - 4) / max(right - left, 0.1),
        (size.height - 4) / (bottom - top),
      ),
    );
    center =
        size.center(Offset.zero) -
        Offset(left + right, top + bottom) / 2 * radius;
  }

  static const _flagRoom = 46.0;
  static const _labelRoom = _flagRoom + 26;

  /// Bề dày thành đĩa.
  static const wall = 13.0;

  late final double radius;
  late final Offset center;

  Offset at(Offset scene) => center + scene * radius;
  Rect disc(double part) => Rect.fromCenter(
    center: center,
    width: 2 * radius * part,
    height: 2 * radius * part * ribbonPitch,
  );
}

class _PlinthPainter extends CustomPainter {
  const _PlinthPainter(this.colors);

  final TrienColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _Frame(size);
    final top = frame.disc(1);
    final side = Path()
      ..addArc(top, 0, pi)
      ..arcTo(top.shift(const Offset(0, _Frame.wall)), pi, -pi, false)
      ..close();
    canvas
      ..drawOval(
        top.shift(const Offset(0, _Frame.wall + 8)),
        Paint()
          ..color = colors.shadowTint.withValues(alpha: 0.2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..drawPath(
        side,
        Paint()
          ..shader = LinearGradient(
            colors: [
              colors.plinthSide,
              Color.lerp(colors.plinthSide, colors.surface, 0.65)!,
              Color.lerp(colors.plinthSide, colors.surface, 0.3)!,
            ],
          ).createShader(top),
      )
      ..drawOval(
        top,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colors.surface,
              Color.lerp(colors.surface, colors.canvas, 0.5)!,
            ],
          ).createShader(top),
      );

    final ring = Paint()
      ..color = colors.ink.withValues(alpha: 0.14)
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round;
    for (final part in const [0.32, 0.58, 0.84]) {
      final oval = frame.disc(part);
      final dots = (2 * pi * frame.radius * part / 6).round();
      canvas.drawPoints(ui.PointMode.points, [
        for (var i = 0; i < dots; i++) _onOval(oval, 2 * pi * i / dots),
      ], ring);
    }
    for (var i = 0; i < 72; i++) {
      final major = i % 6 == 0;
      final angle = 2 * pi * i / 72;
      canvas.drawLine(
        _onOval(frame.disc(0.98), angle),
        _onOval(frame.disc(major ? 0.925 : 0.95), angle),
        Paint()
          ..color = colors.ink.withValues(alpha: major ? 0.4 : 0.18)
          ..strokeWidth = major ? 1 : 0.7,
      );
    }
  }

  static Offset _onOval(Rect oval, double angle) =>
      oval.center +
      Offset(cos(angle) * oval.width / 2, sin(angle) * oval.height / 2);

  @override
  bool shouldRepaint(_PlinthPainter old) => old.colors != colors;
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter({
    required this.scene,
    required this.sport,
    required this.colors,
    required this.scaler,
    required this.showPlinth,
    this.showStart = true,
  });

  final RibbonScene scene;
  final Sport sport;
  final TrienColors colors;
  final TextScaler scaler;
  final bool showPlinth;
  final bool showStart;

  /// Bóng đổ của một đơn vị chiều cao, về phía trước bên trái.
  static const _shadow = Offset(-0.62, 0.2);

  @override
  void paint(Canvas canvas, Size size) {
    final frame = showPlinth ? _Frame(size) : _Frame.around(scene, size);
    if (showPlinth) {
      _paintShadow(canvas, frame);
      _paintNorth(canvas, frame);
    }
    _paintWalls(canvas, frame);
    if (showPlinth) _paintMarks(canvas, frame, size);
  }

  void _paintShadow(Canvas canvas, _Frame frame) {
    final triangles = _Triangles();
    for (final wall in scene.walls) {
      Offset fall(Offset foot, Offset crest) =>
          foot + _shadow * (foot.dy - crest.dy);
      triangles.quad(
        frame.at(wall.footA),
        frame.at(wall.footB),
        frame.at(fall(wall.footB, wall.crestB)),
        frame.at(fall(wall.footA, wall.crestA)),
        colors.shadowTint,
        colors.shadowTint,
      );
    }
    // Vẽ vào một lớp chung để chỗ các bóng chồng nhau không đậm hơn.
    canvas
      ..save()
      ..clipPath(Path()..addOval(frame.disc(1)))
      ..saveLayer(
        frame.disc(1),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.17)
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
      );
    triangles.draw(canvas);
    canvas
      ..restore()
      ..restore();
  }

  void _paintNorth(Canvas canvas, _Frame frame) {
    final position =
        Offset(-sin(scene.yaw), -ribbonPitch * cos(scene.yaw)) * 0.88;
    final text = _text('B', TrienText.legend, colors.secondary);
    text.paint(
      canvas,
      frame.at(position) - Offset(text.width / 2, text.height / 2),
    );
  }

  void _paintWalls(Canvas canvas, _Frame frame) {
    final (low, high) = colors.ramp(sport);
    final crestColor = Color.lerp(low, Colors.white, 0.78)!;
    final triangles = _Triangles();
    for (final wall in scene.walls) {
      final base = Color.lerp(low, high, wall.level)!;
      final lit = wall.light >= 0
          ? Color.lerp(base, Colors.white, 0.2 * wall.light)!
          : Color.lerp(base, Colors.black, -0.24 * wall.light)!;
      final (a, b) = (frame.at(wall.crestA), frame.at(wall.crestB));
      triangles.quad(
        a,
        b,
        frame.at(wall.footB),
        frame.at(wall.footA),
        lit,
        Color.lerp(lit, Colors.white, 0.46)!,
      );
      final thickness = showPlinth ? 1.5 : 1.0;
      final along = b - a;
      final across = along.distance == 0
          ? Offset(0, thickness / 2)
          : Offset(-along.dy, along.dx) / along.distance * (thickness / 2);
      triangles.quad(
        a - across,
        b - across,
        b + across,
        a + across,
        crestColor,
        crestColor,
      );
      if (wall.kmTick && showPlinth) {
        final top = Offset.lerp(a, b, 0.5)!;
        const half = Offset(0.6, 0);
        const drop = Offset(0, 11);
        triangles.quad(
          top - half,
          top + half,
          top + drop + half,
          top + drop - half,
          Colors.white,
          Colors.white.withValues(alpha: 0.5),
        );
      }
    }
    triangles.draw(canvas);
  }

  void _paintMarks(Canvas canvas, _Frame frame, Size size) {
    final start = scene.start;
    if (start != null && showStart) {
      final foot = frame.at(start.foot);
      final altitude = start.altitude;
      final text = _text(
        altitude == null
            ? 'XUẤT PHÁT'
            : 'XUẤT PHÁT · ${formatMetres(altitude)} M',
        TrienText.legend.copyWith(fontSize: 9.5, letterSpacing: 0.6),
        colors.secondary,
      );
      final bottom = frame.center.dy + frame.radius * ribbonPitch;
      final top = min(
        max(bottom + _Frame.wall + 8, foot.dy + 20),
        size.height - text.height,
      );
      final leader = Paint()
        ..color = colors.ink.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (var y = foot.dy + 6; y < top - 2; y += 4) {
        canvas.drawLine(
          Offset(foot.dx, y),
          Offset(foot.dx, min(y + 2, top - 2)),
          leader,
        );
      }
      text.paint(canvas, Offset(_inside(foot.dx, text.width, size), top));
      _dot(canvas, foot);
    }

    final summit = scene.summit;
    if (summit == null) return;
    final crest = frame.at(summit.crest);
    final title = _text(
      'Đỉnh ${formatMetres(summit.altitude!)} m',
      TrienText.metric.copyWith(fontSize: 15),
      colors.ink,
    );
    final line = _text(
      'KM ${formatKm(summit.distanceM)}',
      TrienText.legend.copyWith(fontSize: 9, letterSpacing: 0.6),
      colors.secondary,
    );
    final width = max(title.width + 10, line.width) + 18;
    final height = title.height + line.height + 13;
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _inside(crest.dx, width, size),
        max(0, crest.dy - 16 - height),
        width,
        height,
      ),
      const Radius.circular(TrienRadius.flag),
    );
    canvas
      ..drawLine(
        Offset(crest.dx, box.bottom),
        crest,
        Paint()
          ..color = colors.ink
          ..strokeWidth = 1,
      )
      ..drawRRect(
        box.shift(const Offset(0, 4)),
        Paint()
          ..color = colors.shadowTint.withValues(alpha: 0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRRect(box, Paint()..color = colors.surface);
    final corner = box.outerRect.topLeft + const Offset(9, 6);
    canvas.drawCircle(
      corner + Offset(2.5, title.height / 2),
      2.5,
      Paint()..color = colors.ramp(sport).$2,
    );
    title.paint(canvas, corner + const Offset(10, 0));
    line.paint(canvas, corner + Offset(0, title.height + 1));
    _dot(canvas, crest);
  }

  /// Mép trái của nhãn đặt giữa [x] mà không tràn ra ngoài.
  static double _inside(double x, double width, Size size) =>
      max(4, min(x - width / 2, size.width - width - 4));

  void _dot(Canvas canvas, Offset center) => canvas
    ..drawCircle(center, 4, Paint()..color = colors.ink)
    ..drawCircle(center, 2.5, Paint()..color = colors.surface);

  TextPainter _text(String text, TextStyle style, Color color) => TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler.clamp(maxScaleFactor: 1.3),
  )..layout();

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.scene != scene ||
      old.sport != sport ||
      old.colors != colors ||
      old.scaler != scaler ||
      old.showPlinth != showPlinth;
}

class _CaptionPainter extends CustomPainter {
  const _CaptionPainter(this.colors, this.scaler);

  final TrienColors colors;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final text = TextPainter(
      text: TextSpan(
        text: 'CHƯA CÓ ĐƯỜNG CHẠY',
        style: TrienText.legend.copyWith(color: colors.secondary),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler.clamp(maxScaleFactor: 1.3),
    )..layout();
    text.paint(
      canvas,
      _Frame(size).center - Offset(text.width / 2, text.height / 2),
    );
  }

  @override
  bool shouldRepaint(_CaptionPainter old) =>
      old.colors != colors || old.scaler != scaler;
}

/// Gom mọi mặt vào một lần vẽ; tam giác sau che tam giác trước.
class _Triangles {
  final _positions = <double>[];
  final _colors = <int>[];

  /// Bốn góc theo vòng; hai góc đầu màu [top], hai góc sau màu [bottom].
  void quad(Offset a, Offset b, Offset c, Offset d, Color top, Color bottom) {
    for (final (point, color) in [
      (a, top),
      (b, top),
      (c, bottom),
      (a, top),
      (c, bottom),
      (d, bottom),
    ]) {
      _positions
        ..add(point.dx)
        ..add(point.dy);
      _colors.add(color.toARGB32());
    }
  }

  void draw(Canvas canvas) => canvas.drawVertices(
    ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.fromList(_positions),
      colors: Int32List.fromList(_colors),
    ),
    BlendMode.dst,
    Paint(),
  );
}
