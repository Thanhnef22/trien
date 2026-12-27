import 'dart:math';

import 'package:trien/track/track_point.dart';

const _metresPerDegree = 111194.9266;
final trackStart = DateTime.utc(2026, 11, 29, 2);

/// Đi thẳng về hướng bắc từ vĩ độ 21.
List<TrackPoint> northLine({
  required int count,
  required double stepM,
  required int stepS,
  double Function(int index)? altitude,
  double accuracy = 5,
  int leg = 0,
  double fromM = 0,
  int fromS = 0,
}) => [
  for (var i = 0; i < count; i++)
    TrackPoint(
      lat: 21 + (fromM + i * stepM) / _metresPerDegree,
      lng: 105.8,
      altitude: altitude?.call(i),
      accuracy: accuracy,
      time: trackStart.add(Duration(seconds: fromS + i * stepS)),
      leg: leg,
    ),
];

/// Vòng tròn khép kín có hai đỉnh, giống một buổi chạy đồi.
List<TrackPoint> hillLoop({
  int count = 600,
  double radiusM = 1500,
  double lowM = 40,
  double highM = 260,
  bool withAltitude = true,
}) => [
  for (var i = 0; i < count; i++)
    () {
      final t = i / (count - 1);
      final angle = 2 * pi * t;
      final r = radiusM * (1 + 0.22 * sin(3 * angle) + 0.1 * cos(5 * angle));
      final wave =
          0.5 - 0.5 * cos(angle) + 0.16 * sin(4 * angle) * sin(angle / 2);
      return TrackPoint(
        lat: 21 + r * cos(angle) / _metresPerDegree,
        lng: 105.8 + r * sin(angle) / (_metresPerDegree * cos(21 * pi / 180)),
        altitude: withAltitude ? lowM + (highM - lowM) * wave : null,
        accuracy: 5,
        time: trackStart.add(Duration(seconds: i * 7)),
      );
    }(),
];
