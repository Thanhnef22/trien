import 'track_point.dart';
import 'track_summary.dart';

/// Che nơi ở: không dùng đường đi trong bán kính này quanh hai đầu buổi tập.
const privacyRadiusM = 200.0;

typedef OpenRange = ({double fromM, double toM});

/// Khoảng được dùng để tạo đoạn, theo quãng đường của [TrackSummary.kept].
/// Máy chủ có bản giống hệt ở `backend/src/track/track.ts`.
List<OpenRange> openRanges(List<TrackPoint> points, TrackSummary summary) {
  final kept = summary.kept;
  if (kept.isEmpty) return const [];
  // Điểm GPS thô đầu tiên có thể sai vài km, nên che cả điểm đáng tin đầu tiên.
  final centres = [
    points.first,
    points.last,
    kept.first.point,
    kept.last.point,
  ];
  final ranges = <OpenRange>[];
  int? start;
  for (var i = 0; i <= kept.length; i++) {
    final open =
        i < kept.length &&
        centres.every(
          (centre) => distanceBetween(centre, kept[i].point) > privacyRadiusM,
        );
    if (start != null && (!open || kept[i].part != kept[start].part)) {
      if (i - start >= 2) {
        ranges.add((fromM: kept[start].distanceM, toM: kept[i - 1].distanceM));
      }
      start = null;
    }
    if (open) start ??= i;
  }
  return ranges;
}
