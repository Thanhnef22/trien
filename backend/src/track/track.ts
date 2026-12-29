/** Bản TypeScript của `app/lib/track`; hai bên phải ra cùng kết quả. */
export type Sport = 'run' | 'ride' | 'hike';

export interface TrackPoint {
  leg: number;
  lat: number;
  lng: number;
  altitude: number | null;
  /** `null` khi điện thoại không biết sai số. */
  accuracy: number | null;
  timeMs: number;
}

export interface AcceptedPoint extends TrackPoint {
  distanceM: number;
  /** Đoạn liền mạch; đổi khi tạm dừng hoặc khi GPS về lại đúng chỗ. */
  part: number;
  /** `false` khi đứng yên: vị trí đáng tin nhưng không cộng quãng đường. */
  kept: boolean;
}

const MAX_ACCURACY_M = 25;
/**
 * Đứng yên GPS vẫn rung và trôi chậm. Bước ngắn hơn MIN_STEP_M thì chưa tính;
 * bước chậm hơn DRIFT_SPEED thì chờ tới khi đã rời xa LEFT_M.
 */
const MIN_STEP_M = 5;
const DRIFT_SPEED = 0.5;
const LEFT_M = 20;
const POINTS_TO_REANCHOR = 5;
const PRIVACY_RADIUS_M = 200;
const MAX_SPEED: Record<Sport, number> = { run: 12, ride: 30, hike: 6 };

export function acceptPoints(
  points: TrackPoint[],
  sport: Sport,
): AcceptedPoint[] {
  const accepted: AcceptedPoint[] = [];
  let tooFast: TrackPoint[] = [];
  let lastKept: AcceptedPoint | undefined;

  const reachable = (from: TrackPoint, to: TrackPoint): boolean => {
    const seconds = (to.timeMs - from.timeMs) / 1000;
    return (
      seconds > 0 && distanceBetween(from, to) <= MAX_SPEED[sport] * seconds
    );
  };
  const keep = (point: TrackPoint, part: number, step: number): void => {
    const distanceM = (lastKept?.distanceM ?? 0) + step;
    lastKept = { ...point, distanceM, part, kept: true };
    accepted.push(lastKept);
    tooFast = [];
  };

  for (const point of points) {
    if (point.accuracy === null || point.accuracy > MAX_ACCURACY_M) continue;
    const last = accepted.at(-1);
    if (!last || !lastKept) {
      keep(point, 0, 0);
    } else if (point.timeMs <= last.timeMs) {
      continue;
    } else if (point.leg !== last.leg) {
      keep(point, lastKept.part + 1, 0);
    } else if (reachable(last, point)) {
      const step = distanceBetween(lastKept, point);
      const seconds = (point.timeMs - lastKept.timeMs) / 1000;
      if (
        step >= Math.min(Math.max(MIN_STEP_M, DRIFT_SPEED * seconds), LEFT_M)
      ) {
        keep(point, lastKept.part, step);
      } else {
        const { distanceM, part } = lastKept;
        accepted.push({ ...point, distanceM, part, kept: false });
        tooFast = [];
      }
    } else {
      const previous = tooFast.at(-1);
      if (previous && !reachable(previous, point)) tooFast = [];
      tooFast.push(point);
      // Nhiều điểm liên tiếp khớp nhau: vị trí cũ mới là vị trí sai.
      if (tooFast.length >= POINTS_TO_REANCHOR) {
        keep(point, lastKept.part + 1, 0);
      }
    }
  }
  return withoutLoneParts(accepted);
}

export function trackDistance(accepted: AcceptedPoint[]): number {
  return accepted.at(-1)?.distanceM ?? 0;
}

/** Mỗi phần tử là đường đi không bị vùng riêng tư cắt; bên trong có thể có tạm dừng (part đổi). */
export function openStretches(
  points: TrackPoint[],
  accepted: AcceptedPoint[],
): AcceptedPoint[][] {
  if (accepted.length === 0) return [];
  // Điểm GPS thô đầu tiên có thể sai vài km, nên che cả điểm đáng tin đầu tiên.
  const centres = [
    points[0],
    points[points.length - 1],
    accepted[0],
    accepted.findLast((point) => point.kept)!,
  ];
  const stretches: AcceptedPoint[][] = [];
  let current: AcceptedPoint[] | undefined;
  for (const point of accepted) {
    if (centres.some((c) => distanceBetween(c, point) <= PRIVACY_RADIUS_M)) {
      // Chỉ cắt ở điểm được giữ, như app; điểm đứng yên trong vùng thì bỏ.
      if (point.kept) current = undefined;
    } else if (current) {
      current.push(point);
    } else if (point.kept) {
      stretches.push((current = [point]));
    }
  }
  return stretches;
}

export function openRanges(
  stretches: AcceptedPoint[][],
): [fromM: number, toM: number][] {
  const ranges: [number, number][] = [];
  for (const stretch of stretches) {
    const kept = stretch.filter((point) => point.kept);
    let start = 0;
    for (let i = 1; i <= kept.length; i++) {
      if (i < kept.length && kept[i].part === kept[start].part) continue;
      if (i - start >= 2) {
        ranges.push([kept[start].distanceM, kept[i - 1].distanceM]);
      }
      start = i;
    }
  }
  return ranges;
}

/** Khoảng cách haversine, tính bằng mét. */
export function distanceBetween(
  a: { lat: number; lng: number },
  b: { lat: number; lng: number },
): number {
  const radius = 6_371_000;
  const toRadians = Math.PI / 180;
  const lat = Math.sin(((b.lat - a.lat) * toRadians) / 2);
  const lng = Math.sin(((b.lng - a.lng) * toRadians) / 2);
  const h =
    lat * lat +
    Math.cos(a.lat * toRadians) * Math.cos(b.lat * toRadians) * lng * lng;
  return 2 * radius * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** Đoạn chỉ có một điểm được giữ là vị trí sai hoặc lúc đứng yên. */
function withoutLoneParts(accepted: AcceptedPoint[]): AcceptedPoint[] {
  const kept = new Map<number, number>();
  for (const point of accepted) {
    if (point.kept) kept.set(point.part, (kept.get(point.part) ?? 0) + 1);
  }
  return accepted.filter((point) => kept.get(point.part)! > 1);
}
