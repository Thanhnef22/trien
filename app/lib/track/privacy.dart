import 'track_accumulator.dart';
import 'track_point.dart';
import 'track_summary.dart';

/// Che nơi ở: không dùng đường đi trong bán kính này quanh hai đầu buổi tập.
const privacyRadiusM = 200.0;

typedef OpenRange = ({double fromM, double toM});

/// Khoảng được dùng để tạo đoạn, theo quãng đường của [TrackSummary.kept].
List<OpenRange> openRanges(List<TrackPoint> points, TrackSummary summary) => [
  for (final (:from, :to) in _openStretches(points, summary.kept))
    (fromM: summary.kept[from].distanceM, toM: summary.kept[to].distanceM),
];

/// Đường chạy đã cắt vùng giữ kín, để cho người khác xem.
TrackSummary openTrack(List<TrackPoint> points, TrackSummary summary) =>
    summary.only(_openStretches(points, summary.kept));

/// Các phần liền mạch nằm ngoài vùng giữ kín, theo chỉ số trong [kept].
/// Máy chủ có bản giống hệt ở `backend/src/track/track.ts`.
List<({int from, int to})> _openStretches(
  List<TrackPoint> points,
  List<KeptPoint> kept,
) {
  if (kept.isEmpty) return const [];
  // Điểm GPS thô đầu tiên có thể sai vài km, nên che cả điểm đáng tin đầu tiên.
  final centres = [
    points.first,
    points.last,
    kept.first.point,
    kept.last.point,
  ];
  final stretches = <({int from, int to})>[];
  int? start;
  for (var i = 0; i <= kept.length; i++) {
    final open =
        i < kept.length &&
        centres.every(
          (centre) => distanceBetween(centre, kept[i].point) > privacyRadiusM,
        );
    if (start != null && (!open || kept[i].part != kept[start].part)) {
      if (i - start >= 2) {
        stretches.add((from: start, to: i - 1));
      }
      start = null;
    }
    if (open) start ??= i;
  }
  return stretches;
}
