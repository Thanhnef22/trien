import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:trien/track/privacy.dart';
import 'package:trien/track/track_point.dart';
import 'package:trien/track/track_summary.dart';

import '../test/support/tracks.dart';

/// Dữ liệu chung để bản Dart và TypeScript của bộ lọc ra cùng kết quả.
/// Chạy `dart run tool/track_cases.dart` sau khi sửa bộ lọc.
void main() => File('../shared/track_cases.json')
  ..createSync(recursive: true)
  ..writeAsStringSync(trackCasesJson());

String trackCasesJson() {
  final cases = _cases.entries.map((entry) {
    final (sport, points) = entry.value;
    final summary = TrackSummary.of(points, sport);
    return jsonEncode({
      'name': entry.key,
      'sport': sport.name,
      'points': [
        for (final point in points)
          [
            point.leg,
            point.lat,
            point.lng,
            point.altitude,
            point.accuracy.isFinite ? point.accuracy : null,
            point.time.millisecondsSinceEpoch,
          ],
      ],
      'distanceM': summary.distanceM,
      'open': [
        for (final range in openRanges(points, summary))
          [range.fromM, range.toM],
      ],
    });
  });
  return '[\n${cases.join(',\n')}\n]\n';
}

/// Lẻ để không điểm nào rơi đúng mép 200 m, nơi làm tròn số quyết định kết quả.
const _stepM = 9.7;

final Map<String, (Sport, List<TrackPoint>)> _cases = {
  'đường thẳng': (Sport.run, _line()),
  'nhiễu': (Sport.run, _noisy()),
  'sai số trên 25 m': (
    Sport.run,
    [
      ..._line(count: 50),
      ..._line(count: 5, from: 50, accuracy: 25.1),
      ..._line(count: 46, from: 55, accuracy: 25),
    ],
  ),
  'sai số không rõ': (
    Sport.run,
    [
      ..._line(count: 50),
      ..._line(count: 3, from: 50, accuracy: double.infinity),
      ..._line(count: 48, from: 53),
    ],
  ),
  'điểm nhảy': (Sport.run, _line()..[50] = _at(1500, 200)),
  'neo lại': (
    Sport.run,
    [
      ..._line(count: 60),
      ...northLine(count: 60, stepM: _stepM, stepS: 4, fromM: 3000, fromS: 240),
    ],
  ),
  'thời gian lùi': (Sport.ride, _line()..insert(60, _at(100, 30))),
  'hai chặng': (
    Sport.hike,
    [
      ...northLine(count: 60, stepM: 4.9, stepS: 4),
      ...northLine(
        count: 60,
        stepM: 4.9,
        stepS: 4,
        fromM: 295,
        fromS: 600,
        leg: 1,
      ),
    ],
  ),
  'đứng yên giữa buổi': (
    Sport.run,
    [
      ..._line(count: 50),
      for (var i = 0; i < 40; i++) _at(490 + (i % 2) * 2, 200 + i * 5),
      ...northLine(count: 50, stepM: _stepM, stepS: 4, fromM: 500, fromS: 404),
    ],
  ),
  'GPS trôi khi đứng yên': (
    Sport.run,
    [
      ..._line(count: 50),
      // Trôi chậm ra 15 m rồi về, mỗi giây 0,3 m.
      for (var i = 0; i < 200; i++)
        _at(480 + (i % 100 < 50 ? i % 100 : 100 - i % 100) * 0.3, 200 + i),
      ...northLine(count: 50, stepM: _stepM, stepS: 4, fromM: 490, fromS: 404),
    ],
  ),
  'điểm đầu sai 5 km': (
    Sport.run,
    [
      _at(-5000, 0),
      ...northLine(count: 100, stepM: _stepM, stepS: 4, fromS: 4),
    ],
  ),
  'vòng qua nhà': (
    Sport.run,
    [
      ..._line(count: 80),
      ...northLine(
        count: 160,
        stepM: -_stepM,
        stepS: 4,
        fromM: 780,
        fromS: 320,
      ),
    ],
  ),
  'không có điểm': (Sport.run, const []),
};

List<TrackPoint> _line({int count = 101, int from = 0, double accuracy = 5}) =>
    northLine(
      count: count,
      stepM: _stepM,
      stepS: 4,
      fromM: from * _stepM,
      fromS: from * 4,
      accuracy: accuracy,
    );

TrackPoint _at(double metres, int seconds) => northLine(
  count: 1,
  stepM: 0,
  stepS: 1,
  fromM: metres,
  fromS: seconds,
).single;

List<TrackPoint> _noisy() {
  final random = Random(7);
  double noise() => (random.nextDouble() - 0.5) * 1e-4;
  return [
    for (final point in _line(count: 200))
      TrackPoint(
        lat: point.lat + noise(),
        lng: point.lng + noise(),
        accuracy: point.accuracy,
        time: point.time,
      ),
  ];
}
