import { type AcceptedPoint, distanceBetween } from '../track/track';
import { smooth } from './geometry';
import type { SegmentPoint } from './match';

const MIN_LENGTH_M = 300;
const MAX_LENGTH_M = 20_000;
const MIN_STEP_M = 3;
/** App và máy chủ có thể lệch nhau vài mm khi cộng quãng đường. */
const TOLERANCE_M = 1;

/** Cắt khoảng [fromM, toM] của buổi tập; quãng đường tính như trên app. */
export function buildSegment(
  stretches: AcceptedPoint[][],
  fromM: number,
  toM: number,
):
  | { points: SegmentPoint[]; lengthM: number }
  | 'segment_out_of_range'
  | 'segment_length_invalid' {
  const path = continuousPath(stretches, fromM, toM);
  if (!path) return 'segment_out_of_range';

  const inside = path.filter(
    ({ distanceM }) => distanceM > fromM && distanceM < toM,
  );
  const points: SegmentPoint[] = [];
  let lengthM = 0;
  const add = (point: SegmentPoint): void => {
    points.push([
      Number(point[0].toFixed(6)),
      Number(point[1].toFixed(6)),
      point[2] === null ? null : Number(point[2].toFixed(1)),
    ]);
  };
  let last = pointAt(path, fromM);
  add(last);
  const end = pointAt(path, toM);
  for (const { lat, lng, altitude } of inside) {
    const next: SegmentPoint = [lat, lng, altitude];
    const step = distance(last, next);
    if (step < MIN_STEP_M || distance(next, end) < MIN_STEP_M) continue;
    add(next);
    lengthM += step;
    last = next;
  }
  add(end);
  lengthM += distance(last, end);
  return lengthM < MIN_LENGTH_M || lengthM > MAX_LENGTH_M
    ? 'segment_length_invalid'
    : { points, lengthM };
}

/** Phần liền mạch chứa cả khoảng, đã làm mượt; chỉ gồm điểm được giữ. */
function continuousPath(
  stretches: AcceptedPoint[][],
  fromM: number,
  toM: number,
): AcceptedPoint[] | undefined {
  if (!(fromM < toM)) return undefined;
  for (const stretch of stretches) {
    for (const part of new Set(stretch.map((point) => point.part))) {
      const points = stretch.filter((point) => point.part === part);
      const kept = points.filter((point) => point.kept);
      if (
        kept.length >= 2 &&
        kept[0].distanceM - TOLERANCE_M <= fromM &&
        kept[kept.length - 1].distanceM + TOLERANCE_M >= toM
      ) {
        return smooth(points).filter((point) => point.kept);
      }
    }
  }
  return undefined;
}

function pointAt(path: AcceptedPoint[], metres: number): SegmentPoint {
  const after = path.findIndex((point) => point.distanceM >= metres);
  if (after === 0) return toSegmentPoint(path[0]);
  if (after < 0) return toSegmentPoint(path[path.length - 1]);
  const [a, b] = [path[after - 1], path[after]];
  const ratio = (metres - a.distanceM) / (b.distanceM - a.distanceM);
  const mix = (from: number, to: number) => from + (to - from) * ratio;
  return [
    mix(a.lat, b.lat),
    mix(a.lng, b.lng),
    a.altitude === null || b.altitude === null
      ? null
      : mix(a.altitude, b.altitude),
  ];
}

const toSegmentPoint = ({
  lat,
  lng,
  altitude,
}: AcceptedPoint): SegmentPoint => [lat, lng, altitude];

const distance = (a: SegmentPoint, b: SegmentPoint): number =>
  distanceBetween({ lat: a[0], lng: a[1] }, { lat: b[0], lng: b[1] });
