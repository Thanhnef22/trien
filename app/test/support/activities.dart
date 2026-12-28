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

/// Một buổi ghi bằng GPS (không phải nhập GPX), chạy thẳng [km] với pace 5:00.
/// [pauseAtM]: tạm dừng một phút ở mốc này.
Future<String> recordRun(
  ActivityStore store, {
  double km = 3,
  bool withAltitude = true,
  double? pauseAtM,
}) async {
  final id = await store.start(Sport.run, trackStart);
  final points = northLine(
    count: (km * 100).round() + 1,
    stepM: 10,
    stepS: 3,
    altitude: withAltitude ? (i) => 20 + (i % 200 - 100).abs() * 0.3 : null,
  );
  final cut = pauseAtM == null ? points.length : pauseAtM ~/ 10 + 1;
  for (final (index, point) in points.indexed) {
    final paused = index >= cut;
    final time = point.time.add(Duration(minutes: paused ? 1 : 0));
    if (index == cut) {
      await store.endLeg(id, 0, points[index - 1].time);
      await store.startLeg(id, 1, time);
    }
    await store.addPoint(
      id,
      TrackPoint(
        lat: point.lat,
        lng: point.lng,
        altitude: point.altitude,
        accuracy: point.accuracy,
        time: time,
        leg: paused ? 1 : 0,
      ),
    );
  }
  await store.finish(id, points.last.time.add(const Duration(minutes: 1)));
  return id;
}
