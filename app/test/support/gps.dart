import 'dart:math';

import 'package:trien/track/track_point.dart';

import 'tracks.dart';

const _metresPerDegree = 111194.9266;

/// Vị trí (đông, bắc) tính bằng mét, theo quãng đường đã đi.
typedef Path = (double, double) Function(double metres);

(double, double) straight(double metres) => (0, metres);

/// Đường ngoằn ngoèo như trong phố: cứ 150 m rẽ một lần.
(double, double) zigzag(double metres) {
  var (x, y) = (0.0, 0.0);
  for (var from = 0.0; from < metres; from += 150) {
    final step = min(150.0, metres - from);
    if ((from ~/ 150).isEven) {
      y += step;
    } else {
      x += step;
    }
  }
  return (x, y);
}

/// Vòng tròn dài [lap] mét.
Path loop(double lap) => (metres) {
  final angle = metres / lap * 2 * pi;
  final radius = lap / 2 / pi;
  return (radius * sin(angle), radius * (1 - cos(angle)));
};

TrackPoint spotAt(
  Path path,
  double metres, {
  double seconds = 0,
  int leg = 0,
  (double, double) off = (0, 0),
}) {
  final (x, y) = path(metres);
  return TrackPoint(
    lat: 21 + (y + off.$2) / _metresPerDegree,
    lng: 105.8 + (x + off.$1) / (_metresPerDegree * cos(21 * pi / 180)),
    accuracy: 5,
    time: trackStart.add(Duration(milliseconds: (seconds * 1000).round())),
    leg: leg,
  );
}

/// Người chạy với mỗi giây một điểm GPS, sai số trôi chậm như máy thật.
class Runner {
  Runner(this.path, {this.noiseM = 0, int seed = 1}) : _random = Random(seed);

  final Path path;
  final double noiseM;
  final Random _random;
  final points = <TrackPoint>[];
  double seconds = 0;
  int leg = 0;
  (double, double) _drift = (0, 0);

  double get _gauss =>
      sqrt(-2 * log(1 - _random.nextDouble())) *
      cos(2 * pi * _random.nextDouble());

  void go(double fromM, double toM, {double speed = 3, Path? path}) {
    final count = ((toM - fromM).abs() / speed).round();
    for (var i = 0; i < count; i++) {
      _add(fromM + (toM - fromM) * i / count, path ?? this.path);
    }
  }

  void stay(double atM, int count) {
    for (var i = 0; i < count; i++) {
      _add(atM, path);
    }
  }

  void pause(int count) {
    leg++;
    seconds += count;
  }

  void _add(double metres, Path path) {
    final jump = noiseM / sqrt2 * sqrt(1 - 0.95 * 0.95);
    _drift = (
      _drift.$1 * 0.95 + jump * _gauss,
      _drift.$2 * 0.95 + jump * _gauss,
    );
    points.add(spotAt(path, metres, seconds: seconds, leg: leg, off: _drift));
    seconds++;
  }
}
