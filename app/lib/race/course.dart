import 'dart:math';

import '../track/track_accumulator.dart';
import '../track/track_point.dart';

/// Cùng bán kính với `NEAR_M` trong `backend/src/segments/match.ts`.
const _nearM = 25.0;

/// Phải đi được chừng này theo đúng chiều mới coi là bắt đầu.
const _startedM = 25.0;
const _startZoneM = 60.0;

/// Hai lần lại gần vạch đầu lệch nhau dưới mức này thì coi là gần như nhau.
const _samePassM = 10.0;
const _lostAfter = Duration(seconds: 10);
const _maxSilence = Duration(seconds: 30);

/// Qua vạch cuối rồi rời ra chừng này, hoặc chờ chừng này, thì chốt giờ.
const _passedM = 5.0;
const _passedAfter = Duration(seconds: 5);

typedef _Spot = ({double x, double y});

/// Đoạn đường trải phẳng quanh vạch đầu, tính bằng mét.
class Course {
  Course(List<({double lat, double lng})> points)
    : _lat = points.first.lat,
      _lng = points.first.lng {
    for (final (:lat, :lng) in points) {
      final spot = _flat(lat, lng);
      _along.add(_spots.isEmpty ? 0 : _along.last + _gap(_spots.last, spot));
      _spots.add(spot);
    }
  }

  final double _lat;
  final double _lng;
  final _spots = <_Spot>[];

  /// Quãng đường từ vạch đầu tới từng điểm.
  final _along = <double>[];

  double get lengthM => _along.last;

  _Spot _flat(double lat, double lng) {
    const metresPerDegree = 6371000 * pi / 180;
    return (
      x: (lng - _lng) * metresPerDegree * cos(_lat * pi / 180),
      y: (lat - _lat) * metresPerDegree,
    );
  }

  /// Chỗ gần [spot] nhất trên phần đường từ [from] tới [to].
  ({double along, double gap}) _nearest(_Spot spot, double from, double to) {
    var best = (along: from, gap: double.infinity);
    for (var i = 0; i + 1 < _spots.length && _along[i] <= to; i++) {
      final length = _along[i + 1] - _along[i];
      if (_along[i + 1] < from || length == 0) continue;
      final ratio = _closest(_spots[i], _spots[i + 1], spot).clamp(
        max(0, (from - _along[i]) / length).toDouble(),
        min(1, (to - _along[i]) / length).toDouble(),
      );
      final gap = _gap(_between(_spots[i], _spots[i + 1], ratio), spot);
      if (gap < best.gap) best = (along: _along[i] + length * ratio, gap: gap);
    }
    return best;
  }
}

/// Một lần chạy hết đoạn.
class RaceRun {
  const RaceRun(this.startedAt, this.finishedAt, this.passed);

  final DateTime startedAt;
  final DateTime finishedAt;

  /// Lúc tới từng chỗ, tính từ vạch đầu; quãng đường luôn tăng.
  final List<({double along, Duration after})> passed;

  Duration get elapsed => finishedAt.difference(startedAt);
}

enum RaceEvent { started, lost, finished }

/// Bám theo người chạy trên một đoạn đường, từng điểm GPS một. Dùng chung khi
/// đang chạy và khi dựng lại kỷ lục, nên hai bên lệch giống nhau.
class RaceTracker {
  RaceTracker(this.course);

  final Course course;

  TrackPoint? _last;
  _Spot? _lastSpot;

  // Vạch đầu: lần lại gần cuối cùng trước khi đi vào đoạn.
  DateTime? _candidate;
  double _nearestStart = double.infinity;
  ({double gap, DateTime time, bool falling})? _approach;

  // Đang đua.
  DateTime? _startedAt;
  double _doneM = 0;
  double _movedM = 0;
  DateTime? _offSince;
  var _passed = <({double along, Duration after})>[];
  ({double gap, DateTime time})? _finish;

  /// Lần về đích gần nhất.
  RaceRun? finished;

  bool get racing => _startedAt != null;
  DateTime? get startedAt => _startedAt;

  /// Quãng đường đã đi trên đoạn; chỉ tăng.
  double get doneM => _doneM;

  /// Chỉ nhận điểm mà [TrackAccumulator] đã nhận.
  RaceEvent? add(TrackPoint point) {
    final last = _last;
    final from = _lastSpot;
    final to = course._flat(point.lat, point.lng);
    _last = point;
    _lastSpot = to;
    if (last == null || from == null) return null;
    // Lúc tạm dừng không biết người chạy đã đi đường nào.
    final step = last.leg == point.leg
        ? (from: from, to: to, start: last.time, end: point.time)
        : (from: to, to: to, start: point.time, end: point.time);
    final silent =
        last.leg == point.leg && point.time.difference(last.time) > _maxSilence;
    if (last.leg != point.leg) _offSince = null;

    _watchStart(step);
    if (racing) {
      _movedM += _gap(from, to);
      if (silent) return _lose();
      final event = _advance(step);
      if (event != null) return event;
    }
    // Đang ở ngoài đoạn mà lại đi từ vạch đầu: người chạy bắt đầu lại.
    return !racing || _offSince != null ? _tryStart(to, point.time) : null;
  }

  void _watchStart(_Step step) {
    final (:gap, :time) = _pass(step, course._spots.first);
    final before = _approach;
    if (before != null &&
        before.falling &&
        before.gap <= gap &&
        before.gap <= _nearestStart + _samePassM) {
      _candidate = before.time;
      _nearestStart = min(_nearestStart, before.gap);
    }
    if (gap > _nearM) {
      _approach = null;
      _nearestStart = double.infinity;
    } else {
      _approach = (
        gap: gap,
        time: time,
        falling: before == null || gap <= before.gap,
      );
    }
  }

  RaceEvent? _tryStart(_Spot spot, DateTime time) {
    final start = _candidate;
    if (start == null) return null;
    final (:along, :gap) = course._nearest(spot, 0, _startZoneM);
    if (gap > _nearM) _candidate = null;
    if (gap > _nearM || along < _startedM) return null;
    _candidate = null;
    _startedAt = start;
    _doneM = along;
    _movedM = 0;
    _offSince = null;
    _finish = null;
    _passed = [
      (along: 0, after: Duration.zero),
      (along: along, after: time.difference(start)),
    ];
    return RaceEvent.started;
  }

  RaceEvent? _advance(_Step step) {
    final now = step.end;
    final reach = _doneM + _nearM + 1.5 * _movedM;
    final (:along, :gap) = course._nearest(step.to, _doneM, reach);
    if (gap <= _nearM) {
      _movedM = 0;
      _offSince = null;
      if (along > _doneM) {
        _doneM = along;
        _passed.add((along: along, after: now.difference(_startedAt!)));
      }
    } else {
      _offSince ??= now;
    }
    if (_doneM >= course.lengthM - _startZoneM) {
      final pass = _pass(step, course._spots.last);
      final best = _finish;
      if (pass.gap <= _nearM && (best == null || pass.gap < best.gap - 1)) {
        _finish = pass;
      } else if (best != null &&
          (pass.gap >= best.gap + _passedM ||
              now.difference(best.time) >= _passedAfter)) {
        return _complete(best.time);
      }
    }
    final off = _offSince;
    return off != null && now.difference(off) >= _lostAfter ? _lose() : null;
  }

  RaceEvent _complete(DateTime time) {
    final start = _startedAt!;
    final elapsed = time.difference(start);
    finished = RaceRun(start, time, [
      for (final pass in _passed)
        if (pass.along < course.lengthM && pass.after < elapsed) pass,
      (along: course.lengthM, after: elapsed),
    ]);
    _startedAt = null;
    return RaceEvent.finished;
  }

  RaceEvent _lose() {
    _startedAt = null;
    return RaceEvent.lost;
  }
}

typedef _Step = ({_Spot from, _Spot to, DateTime start, DateTime end});

/// Lúc và khoảng cách khi bước này gần [spot] nhất.
({double gap, DateTime time}) _pass(_Step step, _Spot spot) {
  final ratio = _closest(step.from, step.to, spot);
  return (
    gap: _gap(_between(step.from, step.to, ratio), spot),
    time: step.start.add(step.end.difference(step.start) * ratio),
  );
}

/// Kỷ lục ở từng chỗ trên đoạn lúc mấy giây.
class Ghost {
  const Ghost._(this._lengthM, this._ms);

  Ghost.fromJson(Map<String, dynamic> json)
    : _lengthM = (json['lengthM'] as num).toDouble(),
      _ms = (json['ms'] as List).cast();

  /// Dựng lại từ đường chạy có kỷ lục; trống nếu không theo hết được đoạn.
  static Ghost? of(
    Course course,
    Iterable<TrackPoint> points, {
    required DateTime startedAt,
    required DateTime finishedAt,
    Sport sport = Sport.run,
  }) {
    final from = startedAt.subtract(const Duration(minutes: 2));
    final to = finishedAt.add(const Duration(minutes: 1));
    final accepted = TrackAccumulator(sport);
    final tracker = RaceTracker(course);
    RaceRun? best;
    Duration miss(RaceRun run) =>
        run.startedAt.difference(startedAt).abs() +
        run.finishedAt.difference(finishedAt).abs();
    for (final point in points) {
      if (point.time.isBefore(from) || point.time.isAfter(to)) continue;
      if (!accepted.add(point)) continue;
      if (tracker.add(point) != RaceEvent.finished) continue;
      final run = tracker.finished!;
      if (best == null || miss(run) < miss(best)) best = run;
    }
    // Lệch nhiều nghĩa là một vòng khác, không phải lần có kỷ lục.
    if (best == null || miss(best) > const Duration(minutes: 1)) return null;
    return Ghost._sampled(course.lengthM, best.passed);
  }

  factory Ghost._sampled(
    double lengthM,
    List<({double along, Duration after})> passed,
  ) {
    final marks = (lengthM / _markM).ceil();
    var i = 1;
    return Ghost._(lengthM, [
      for (var mark = 0; mark <= marks; mark++)
        () {
          final along = lengthM * mark / marks;
          while (i < passed.length - 1 && passed[i].along < along) {
            i++;
          }
          final (a, b) = (passed[i - 1], passed[i]);
          final ratio = ((along - a.along) / (b.along - a.along)).clamp(0, 1);
          return (a.after + (b.after - a.after) * ratio).inMilliseconds;
        }(),
    ]);
  }

  static const _markM = 20.0;

  final double _lengthM;

  /// Mili giây ở các mốc cách đều.
  final List<int> _ms;

  Duration get elapsed => Duration(milliseconds: _ms.last);

  Duration at(double along) {
    final mark = (along / _lengthM).clamp(0, 1) * (_ms.length - 1);
    final i = min(mark.floor(), _ms.length - 2);
    return Duration(
      milliseconds: (_ms[i] + (_ms[i + 1] - _ms[i]) * (mark - i)).round(),
    );
  }

  Map<String, dynamic> toJson() => {'lengthM': _lengthM, 'ms': _ms};
}

double _gap(_Spot a, _Spot b) {
  final (dx, dy) = (b.x - a.x, b.y - a.y);
  return sqrt(dx * dx + dy * dy);
}

_Spot _between(_Spot a, _Spot b, double ratio) =>
    (x: a.x + (b.x - a.x) * ratio, y: a.y + (b.y - a.y) * ratio);

/// Phần đường từ [a] tới [b] gần [spot] nhất, từ 0 tới 1.
double _closest(_Spot a, _Spot b, _Spot spot) {
  final (dx, dy) = (b.x - a.x, b.y - a.y);
  final squared = dx * dx + dy * dy;
  if (squared == 0) return 0;
  return (((spot.x - a.x) * dx + (spot.y - a.y) * dy) / squared).clamp(0, 1);
}
