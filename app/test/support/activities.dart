import 'package:trien/data/activity_store.dart';
import 'package:trien/track/gpx.dart';
import 'package:trien/track/track_point.dart';

import 'tracks.dart';

List<TrackPoint> startingAt(DateTime start, List<TrackPoint> points) {
  final shift = start.difference(points.first.time);
  return [
    for (final point in points)
      TrackPoint(
        lat: point.lat,
        lng: point.lng,
        altitude: point.altitude,
        accuracy: point.accuracy,
        time: point.time.add(shift).toUtc(),
        leg: point.leg,
      ),
  ];
}

/// Lưu một buổi đã kết thúc, chạy thẳng [km] với pace 5:00.
Future<String> saveRun(
  ActivityStore store, {
  required DateTime start,
  required String name,
  double km = 5,
  Sport sport = Sport.run,
}) async {
  final points = northLine(
    count: (km * 100).round() + 1,
    stepM: 10,
    stepS: 3,
    altitude: (i) => 20 + (i % 200 < 100 ? i % 200 : 200 - i % 200) * 0.5,
  );
  final track = GpxTrack(name: name, points: startingAt(start, points));
  return (await store.import(track, sport))!;
}

Future<String> saveHill(
  ActivityStore store, {
  required DateTime start,
  required String name,
  Sport sport = Sport.run,
}) async {
  final track = GpxTrack(name: name, points: startingAt(start, hillLoop()));
  return (await store.import(track, sport))!;
}
