import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Nền giấy với trời buổi sớm và quầng nắng ở góc trên bên phải.
class Sky extends StatelessWidget {
  const Sky({required this.child, this.strength = 0.62, super.key});

  final Widget child;

  /// 1 cho Hôm nay, nhạt hơn cho các màn hình danh sách.
  final double strength;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.5],
          colors: [
            Color.lerp(colors.canvas, colors.sky, strength)!,
            colors.canvas,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.84, -0.9),
            radius: 0.62,
            colors: [
              colors.sunGlow.withValues(alpha: strength),
              colors.sunGlow.withValues(alpha: 0),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
