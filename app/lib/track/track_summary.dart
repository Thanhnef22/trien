import 'dart:math';

import 'track_accumulator.dart';
import 'track_point.dart';

/// GPS có thể đổi mốc độ cao giữa buổi (ellipsoid sang mực nước biển), làm độ
/// cao nhảy vài chục mét trong chốc lát. Không ai leo nhanh như vậy.
const _datumShiftM = 15.0;
const _datumShiftSpeed = 3.0;

const _smoothingWindowM = 50.0;
const _minClimbM = 3.0;
const _splitM = 1000.0;

/// Đoạn cuối ngắn hơn mức này cho pace vô nghĩa nên không liệt kê.
const _minLastSplitM = 50.0;

class Split {
  const Split({
    required this.fromM,
    required this.toM,
    required this.movingMs,
    required this.climbM,
  });

  final double fromM;
  final double toM;
  final int movingMs;

  /// Độ cao cuối trừ độ cao đầu; trống khi không có dữ liệu độ cao.
  final double? climbM;
}

class TrackSummary {
  const TrackSummary._({
    required this.distanceM,
    required this.ascentM,
    required this.kept,
    required this.altitudes,
    required this.splits,
  });

  factory TrackSummary.of(Iterable<TrackPoint> points, Sport sport) {
    final track = TrackAccumulator(sport);
    points.forEach(track.add);
    final kept = _withoutLonePoints(track.kept);
    final altitudes = _smooth(kept, _median(kept, _alignDatum(kept)));
    return TrackSummary._(
      distanceM: track.distanceM,
      ascentM: _ascent(kept, altitudes),
      kept: kept,
      altitudes: altitudes,
      splits: _splits(kept, altitudes),
    );
  }

  final double distanceM;
  final double ascentM;
  final List<KeptPoint> kept;

  /// Độ cao đã làm mượt, ứng với từng điểm của [kept].
  final List<double?> altitudes;
  final List<Split> splits;
}

/// Đoạn chỉ có một điểm là vị trí sai hoặc lúc đứng yên, không vẽ được.
List<KeptPoint> _withoutLonePoints(List<KeptPoint> kept) => [
  for (var i = 0; i < kept.length; i++)
    if ((i > 0 && kept[i - 1].part == kept[i].part) ||
        (i + 1 < kept.length && kept[i + 1].part == kept[i].part))
      kept[i],
];

/// Đưa mọi độ cao trong một chặng về mốc dùng ở cuối chặng đó.
List<double?> _alignDatum(List<KeptPoint> kept) {
  final aligned = List<double?>.filled(kept.length, null);
  var shift = 0.0;
  TrackPoint? next;
  for (var i = kept.length - 1; i >= 0; i--) {
    final point = kept[i].point;
    if (next != null && next.leg != point.leg) {
      shift = 0;
      next = null;
    }
    final altitude = point.altitude;
    if (altitude == null) continue;
    if (next != null) {
      final jump = next.altitude! - altitude;
      final seconds = next.time.difference(point.time).inMilliseconds / 1000;
      if (jump.abs() >= _datumShiftM &&
          jump.abs() >= _datumShiftSpeed * seconds) {
        shift += jump;
      }
    }
    aligned[i] = altitude + shift;
    next = point;
  }
  return aligned;
}

List<double?> _median(List<KeptPoint> kept, List<double?> values) => [
  for (var i = 0; i < values.length; i++)
    if (values[i] == null) null else _middleAround(kept, values, i),
];

double _middleAround(List<KeptPoint> kept, List<double?> values, int index) {
  final around = [
    for (var i = max(0, index - 2); i <= min(values.length - 1, index + 2); i++)
      if (kept[i].part == kept[index].part) ?values[i],
  ]..sort();
  return around[around.length ~/ 2];
}

List<double?> _smooth(List<KeptPoint> kept, List<double?> values) {
  bool near(int a, int b) =>
      kept[a].part == kept[b].part &&
      (kept[a].distanceM - kept[b].distanceM).abs() <= _smoothingWindowM / 2;

  return [
    for (var index = 0; index < values.length; index++)
      () {
        if (values[index] == null) return null;
        var sum = 0.0;
        var count = 0;
        void take(int i) {
          final value = values[i];
          if (value == null) return;
          sum += value;
          count++;
        }

        for (var i = index; i >= 0 && near(i, index); i--) {
          take(i);
        }
        for (var i = index + 1; i < values.length && near(i, index); i++) {
          take(i);
        }
        return sum / count;
      }(),
  ];
}

/// Cộng từng con dốc từ đáy lên đỉnh, bỏ qua dao động nhỏ hơn [_minClimbM].
double _ascent(List<KeptPoint> kept, List<double?> altitudes) {
  var total = 0.0;
  double? low;
  double? high;
  int? part;
  void closeClimb() {
    if (low != null && high! - low! >= _minClimbM) total += high! - low!;
    low = high = null;
  }

  for (var i = 0; i < kept.length; i++) {
    final altitude = altitudes[i];
    if (altitude == null) continue;
    if (kept[i].part != part) closeClimb();
    part = kept[i].part;
    if (low == null) {
      low = high = altitude;
    } else if (altitude > high!) {
      high = altitude;
    } else if (high! - low! >= _minClimbM) {
      if (high! - altitude >= _minClimbM) {
        closeClimb();
        low = high = altitude;
      }
    } else if (altitude < low!) {
      low = high = altitude;
    }
  }
  closeClimb();
  return total;
}

List<Split> _splits(List<KeptPoint> kept, List<double?> altitudes) {
  final splits = <Split>[];
  if (kept.isEmpty) return splits;
  var fromM = 0.0;
  var fromMs = kept.first.movingMs;
  var fromAltitude = altitudes.first;

  void close(double toM, int toMs, double? altitude) {
    splits.add(
      Split(
        fromM: fromM,
        toM: toM,
        movingMs: toMs - fromMs,
        climbM: altitude == null || fromAltitude == null
            ? null
            : altitude - fromAltitude!,
      ),
    );
    fromM = toM;
    fromMs = toMs;
    fromAltitude = altitude;
  }

  for (var i = 1; i < kept.length; i++) {
    final a = kept[i - 1];
    final b = kept[i];
    while (b.distanceM >= fromM + _splitM) {
      final mark = fromM + _splitM;
      final t = (mark - a.distanceM) / (b.distanceM - a.distanceM);
      final low = altitudes[i - 1];
      final high = altitudes[i];
      close(
        mark,
        a.movingMs + ((b.movingMs - a.movingMs) * t).round(),
        low == null || high == null ? null : low + (high - low) * t,
      );
    }
  }
  final last = kept.last;
  if (last.distanceM - fromM >= _minLastSplitM) {
    close(last.distanceM, last.movingMs, altitudes.last);
  }
  return splits;
}
