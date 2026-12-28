import 'dart:math';

enum Sport {
  run(12),
  ride(30),
  hike(6);

  const Sport(this.maxSpeed);

  /// Mét mỗi giây; nhanh hơn nghĩa là GPS nhảy điểm.
  final double maxSpeed;
}

class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lng,
    this.altitude,
    required this.accuracy,
    required this.time,
    this.leg = 0,
  });

  final double lat;
  final double lng;
  final double? altitude;

  /// Sai số ngang, tính bằng mét.
  final double accuracy;
  final DateTime time;

  /// Tăng một sau mỗi lần tạm dừng.
  final int leg;
}

/// Khoảng cách haversine, tính bằng mét.
double distanceBetween(TrackPoint a, TrackPoint b) {
  const radius = 6371000.0;
  const toRadians = pi / 180;
  final lat = sin((b.lat - a.lat) * toRadians / 2);
  final lng = sin((b.lng - a.lng) * toRadians / 2);
  final h =
      lat * lat + cos(a.lat * toRadians) * cos(b.lat * toRadians) * lng * lng;
  return 2 * radius * asin(min(1, sqrt(h)));
}

/// Hướng đi thẳng từ [a] tới [b], độ tính từ hướng bắc theo chiều kim đồng hồ.
double headingBetween(TrackPoint a, TrackPoint b) {
  const toRadians = pi / 180;
  final turn = (b.lng - a.lng) * toRadians;
  final y = sin(turn) * cos(b.lat * toRadians);
  final x =
      cos(a.lat * toRadians) * sin(b.lat * toRadians) -
      sin(a.lat * toRadians) * cos(b.lat * toRadians) * cos(turn);
  return atan2(y, x) / toRadians;
}
