import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trien/data/database.dart';
import 'package:trien/data/track_json.dart';
import 'package:trien/track/track_point.dart';

void main() {
  final time = DateTime.utc(2026, 11, 29, 5);
  TrackPoint point(int leg, double accuracy, double? altitude) => TrackPoint(
    lat: 21.0285,
    lng: 105.8542,
    altitude: altitude,
    accuracy: accuracy,
    time: time,
    leg: leg,
  );
  LegRow leg(int number) => LegRow(
    activityId: 'a',
    leg: number,
    startedAt: time.millisecondsSinceEpoch,
    endedAt: time.millisecondsSinceEpoch + 1000,
  );

  test('sai số infinity gửi thành null và đọc về lại infinity', () {
    final json = trackToJson(
      [leg(0)],
      [point(0, double.infinity, null), point(0, 4.5, 12.3)],
    );
    final ms = time.millisecondsSinceEpoch;
    expect(json, {
      'legs': [
        [ms, ms + 1000],
      ],
      'points': [
        [0, 21.0285, 105.8542, null, null, ms],
        [0, 21.0285, 105.8542, 12.3, 4.5, ms],
      ],
    });
    final (legs, points) = trackFromJson(
      'b',
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
    expect(legs.single.activityId, 'b');
    expect(legs.single.endedAt, ms + 1000);
    expect(points.first.accuracy, double.infinity);
    expect(points.first.altitude, isNull);
    expect(points.last.accuracy, 4.5);
    expect(points.last.altitude, 12.3);
    expect(points.last.time, time);
  });

  test('số chặng gửi đi luôn liền nhau từ 0', () {
    final json = trackToJson(
      [leg(1), leg(3)],
      [point(1, 5, 0), point(3, 5, 0)],
    );
    expect(
      [for (final row in json['points'] as List) (row as List).first],
      [0, 1],
    );
  });

  test('số nguyên trong JSON đọc được như số thực', () {
    final (_, points) = trackFromJson('a', {
      'legs': [
        [0, 1],
      ],
      'points': [
        [0, 21, 105, 8, 5, 0],
      ],
    });
    expect(points.single.altitude, 8.0);
  });
}
