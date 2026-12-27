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
