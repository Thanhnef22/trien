import 'dart:math';

import 'track_point.dart';

/// Điểm có sai số lớn hơn mức này bị bỏ.
const maxAccuracyM = 25.0;

/// Đứng yên GPS vẫn rung và trôi chậm. Bước ngắn hơn [_minStepM] thì chưa tính;
/// bước chậm hơn [_driftSpeed] thì chờ tới khi đã rời xa [_leftM].
const _minStepM = 5.0;
const _driftSpeed = 0.5;
const _leftM = 20.0;

/// Số điểm liên tiếp cùng cho thấy vị trí cũ mới là vị trí sai.
const _pointsToReanchor = 5;

class KeptPoint {
  const KeptPoint({
    required this.point,
    required this.distanceM,
    required this.movingMs,
    required this.part,
  });

  final TrackPoint point;

  /// Quãng đường và thời gian không nghỉ, tính từ đầu buổi.
  final double distanceM;
  final int movingMs;

  /// Đoạn đường liền mạch; đổi khi tạm dừng hoặc khi GPS về lại đúng chỗ.
  final int part;
}

/// Lọc điểm GPS và cộng quãng đường. Dùng chung khi ghi và khi xem lại, nên hai
/// nơi luôn ra cùng một số.
class TrackAccumulator {
  TrackAccumulator(this.sport);

  final Sport sport;
  final List<KeptPoint> kept = [];
  final List<TrackPoint> _tooFast = [];
  TrackPoint? _last;
  DateTime? _legStart;
  int _finishedLegsMs = 0;

  double get distanceM => kept.isEmpty ? 0 : kept.last.distanceM;

  /// Trả `true` nếu điểm được chấp nhận.
  bool add(TrackPoint point) {
    if (point.accuracy > maxAccuracyM) return false;
    final last = _last;
    if (last == null) {
      _legStart = point.time;
      _accept(point, part: 0, step: 0);
      return true;
    }
    if (!point.time.isAfter(last.time)) return false;
    if (point.leg != last.leg) {
      _finishedLegsMs += last.time.difference(_legStart!).inMilliseconds;
      _legStart = point.time;
      _accept(point, part: kept.last.part + 1, step: 0);
      return true;
    }
    if (!_reachable(last, point)) return _reanchor(point);

    final from = kept.last.point;
    final step = distanceBetween(from, point);
    final seconds = point.time.difference(from.time).inMilliseconds / 1000;
    if (step >= min(max(_minStepM, _driftSpeed * seconds), _leftM)) {
      _accept(point, part: kept.last.part, step: step);
    } else {
      _last = point;
      _tooFast.clear();
    }
    return true;
  }

  bool _reanchor(TrackPoint point) {
    if (_tooFast.isNotEmpty && !_reachable(_tooFast.last, point)) {
      _tooFast.clear();
    }
    _tooFast.add(point);
    if (_tooFast.length < _pointsToReanchor) return false;
    _accept(point, part: kept.last.part + 1, step: 0);
    return true;
  }

  bool _reachable(TrackPoint from, TrackPoint to) {
    final seconds = to.time.difference(from.time).inMicroseconds / 1e6;
    return seconds > 0 && distanceBetween(from, to) <= sport.maxSpeed * seconds;
  }

  void _accept(TrackPoint point, {required int part, required double step}) {
    kept.add(
      KeptPoint(
        point: point,
        distanceM: distanceM + step,
        movingMs:
            _finishedLegsMs + point.time.difference(_legStart!).inMilliseconds,
        part: part,
      ),
    );
    _last = point;
    _tooFast.clear();
  }
}
