import '../track/track_point.dart';
import 'database.dart';

/// Đường đi theo định dạng của API: mỗi chặng là `[đầu, cuối]`, mỗi điểm là
/// `[chặng, vĩ độ, kinh độ, độ cao, sai số, thời điểm]`.
Map<String, dynamic> trackToJson(List<LegRow> legs, List<TrackPoint> points) {
  // Máy chủ hiểu số chặng là vị trí trong danh sách.
  final position = {for (final (i, leg) in legs.indexed) leg.leg: i};
  return {
    'legs': [
      for (final leg in legs) [leg.startedAt, leg.endedAt ?? leg.startedAt],
    ],
    'points': [
      for (final point in points)
        [
          position[point.leg],
          point.lat,
          point.lng,
          point.altitude,
          // JSON không có infinity, là "không biết sai số".
          point.accuracy.isFinite ? point.accuracy : null,
          point.time.millisecondsSinceEpoch,
        ],
    ],
  };
}

(List<LegRow>, List<TrackPoint>) trackFromJson(
  String activityId,
  Map<String, dynamic> json,
) => (
  [
    for (final (i, leg) in (json['legs'] as List).indexed)
      LegRow(
        activityId: activityId,
        leg: i,
        startedAt: (leg as List)[0] as int,
        endedAt: leg[1] as int,
      ),
  ],
  [
    for (final point in (json['points'] as List).cast<List<dynamic>>())
      TrackPoint(
        leg: point[0] as int,
        lat: (point[1] as num).toDouble(),
        lng: (point[2] as num).toDouble(),
        altitude: (point[3] as num?)?.toDouble(),
        accuracy: (point[4] as num?)?.toDouble() ?? double.infinity,
        time: DateTime.fromMillisecondsSinceEpoch(point[5] as int, isUtc: true),
      ),
  ],
);
