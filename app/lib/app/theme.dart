import 'package:flutter/material.dart';

import '../track/track_point.dart';

@immutable
class TrienColors extends ThemeExtension<TrienColors> {
  const TrienColors({
    required this.canvas,
    required this.sky,
    required this.sunGlow,
    required this.surface,
    required this.well,
    required this.hairline,
    required this.plinthSide,
    required this.ink,
    required this.secondary,
    required this.tertiary,
    required this.shadowTint,
    required this.runLow,
    required this.runHigh,
    required this.rideLow,
    required this.rideHigh,
    required this.hikeLow,
    required this.hikeHigh,
  });

  static const light = TrienColors(
    canvas: Color(0xFFF4F5EF),
    sky: Color(0xFFBFE1F6),
    sunGlow: Color(0xFFFFF4D2),
    surface: Color(0xFFFFFFFF),
    well: Color(0xFFE9EDE6),
    hairline: Color(0xFFDCE2DB),
    plinthSide: Color(0xFFCBD6D2),
    ink: Color(0xFF0E2A26),
    secondary: Color(0xFF56696A),
    tertiary: Color(0xFF97A6A4),
    shadowTint: Color(0xFF12356B),
    runLow: Color(0xFFFFB534),
    runHigh: Color(0xFFFF4A26),
    rideLow: Color(0xFF62CDF2),
    rideHigh: Color(0xFF2456E0),
    hikeLow: Color(0xFFC9DB4A),
    hikeHigh: Color(0xFF1E7F57),
  );

  static const dark = TrienColors(
    canvas: Color(0xFF0B1614),
    sky: Color(0xFF12303F),
    sunGlow: Color(0xFF4A3A1C),
    surface: Color(0xFF15231F),
    well: Color(0xFF1E2E2A),
    hairline: Color(0xFF2A3B36),
    plinthSide: Color(0xFF1B2A27),
    ink: Color(0xFFEEF3EC),
    secondary: Color(0xFF9DB0AC),
    tertiary: Color(0xFF647672),
    shadowTint: Color(0xFF000000),
    runLow: Color(0xFFFFC04D),
    runHigh: Color(0xFFFF5C3A),
    rideLow: Color(0xFF74D6F7),
    rideHigh: Color(0xFF4C78F2),
    hikeLow: Color(0xFFD3E35E),
    hikeHigh: Color(0xFF35A274),
  );

  final Color canvas;
  final Color sky;
  final Color sunGlow;
  final Color surface;
  final Color well;
  final Color hairline;
  final Color plinthSide;
  final Color ink;
  final Color secondary;
  final Color tertiary;
  final Color shadowTint;
  final Color runLow;
  final Color runHigh;
  final Color rideLow;
  final Color rideHigh;
  final Color hikeLow;
  final Color hikeHigh;

  static TrienColors of(BuildContext context) =>
      Theme.of(context).extension<TrienColors>()!;

  /// Màu chỗ thấp và chỗ cao của từng môn.
  (Color low, Color high) ramp(Sport sport) => switch (sport) {
    Sport.run => (runLow, runHigh),
    Sport.ride => (rideLow, rideHigh),
    Sport.hike => (hikeLow, hikeHigh),
  };

  /// Bảng màu cố định nên không cần thay từng màu.
  @override
  TrienColors copyWith() => this;

  @override
  TrienColors lerp(TrienColors? other, double t) {
    if (other == null) return this;
    return TrienColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      sky: Color.lerp(sky, other.sky, t)!,
      sunGlow: Color.lerp(sunGlow, other.sunGlow, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      well: Color.lerp(well, other.well, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      plinthSide: Color.lerp(plinthSide, other.plinthSide, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      shadowTint: Color.lerp(shadowTint, other.shadowTint, t)!,
      runLow: Color.lerp(runLow, other.runLow, t)!,
      runHigh: Color.lerp(runHigh, other.runHigh, t)!,
      rideLow: Color.lerp(rideLow, other.rideLow, t)!,
      rideHigh: Color.lerp(rideHigh, other.rideHigh, t)!,
      hikeLow: Color.lerp(hikeLow, other.hikeLow, t)!,
      hikeHigh: Color.lerp(hikeHigh, other.hikeHigh, t)!,
    );
  }
}

/// Cỡ chữ của thiết kế; màu do nơi dùng quyết định.
abstract final class TrienText {
  static const heroFigure = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 104,
    fontWeight: FontWeight.w800,
    height: 1,
    letterSpacing: -3,
  );

  static const screenTitle = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 40,
    fontWeight: FontWeight.w800,
    height: 1.05,
    letterSpacing: -0.8,
  );

  static const cardFigure = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 1,
    letterSpacing: -0.6,
  );

  static const outingName = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 25,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  static const rowTitle = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  static const metric = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 1,
  );

  static const legend = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 10.5,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 1.1,
  );

  static const dataMono = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.2,
  );

  static const body = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const caption = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );

  static const tab = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 9,
    fontWeight: FontWeight.w600,
    height: 1,
    letterSpacing: 0.6,
  );
}

abstract final class TrienRadius {
  static const flag = 10.0;
  static const tile = 20.0;
  static const strip = 22.0;
  static const card = 24.0;
}

abstract final class TrienSpace {
  static const margin = 18.0;
  static const titleMargin = 22.0;
  static const cardPadding = 16.0;
  static const cardGap = 12.0;
  static const heroHeight = 384.0;
  static const dockHeight = 66.0;
  static const startButton = 58.0;
  static const ctaHeight = 56.0;
}

abstract final class TrienTheme {
  static final light = _build(Brightness.light, TrienColors.light);
  static final dark = _build(Brightness.dark, TrienColors.dark);

  static ThemeData _build(Brightness brightness, TrienColors colors) {
    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.ink,
        brightness: brightness,
        primary: colors.ink,
        onPrimary: colors.canvas,
        surface: colors.surface,
        onSurface: colors.ink,
      ),
      scaffoldBackgroundColor: colors.canvas,
      fontFamily: TrienText.body.fontFamily,
      extensions: [colors],
    );
  }
}
