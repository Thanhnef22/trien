import { type AcceptedPoint, distanceBetween } from '../track/track';

/** Mét, trên mặt phẳng tiếp xúc quanh một gốc; đủ đúng cho vài chục km. */
export interface Spot {
  x: number;
  y: number;
}

const SMOOTHING_MS = 5000;
const SMOOTHING_M = 25;
/** GPS ghi mỗi giây một điểm; chặn dữ liệu cố tình dày đặc. */
const MAX_NEIGHBOURS = 50;

/**
 * GPS rung làm đường thô dài hơn thật tới một nửa. Mỗi điểm thành trung bình
 * các điểm cùng phần ở sát nó; giới hạn 25 m giữ cho cua gắt không bị cắt.
 */
export function smooth(points: AcceptedPoint[]): AcceptedPoint[] {
  return points.map((point, i) => {
    const near = (other: AcceptedPoint | undefined): boolean =>
      other?.part === point.part &&
      Math.abs(other.timeMs - point.timeMs) <= SMOOTHING_MS &&
      distanceBetween(other, point) <= SMOOTHING_M;
    // Lấy đều hai phía, để điểm ở đầu và cuối không bị kéo vào trong.
    let reach = 0;
    while (
      reach < MAX_NEIGHBOURS &&
      near(points[i - reach - 1]) &&
      near(points[i + reach + 1])
    ) {
      reach++;
    }
    const around = points.slice(i - reach, i + reach + 1);
    const heights = around.flatMap(({ altitude }) => altitude ?? []);
    return {
      ...point,
      lat: mean(around.map(({ lat }) => lat)),
      lng: mean(around.map(({ lng }) => lng)),
      altitude: heights.length > 0 ? mean(heights) : null,
    };
  });
}

const mean = (values: number[]): number =>
  values.reduce((sum, value) => sum + value, 0) / values.length;

/**
 * Quãng đường tới từng điểm. Chỉ cộng khi đã đi xa 10 m, vì đứng chờ thì GPS
 * vẫn rung vài mét.
 */
export function distancesAlong(spots: Spot[]): number[] {
  let from = spots[0];
  let metres = 0;
  return spots.map((spot) => {
    const step = gap(from, spot);
    if (step < 10) return metres + step;
    from = spot;
    return (metres += step);
  });
}

export function planeAround(origin: { lat: number; lng: number }) {
  const metres = (6_371_000 * Math.PI) / 180;
  const metresEast = metres * Math.cos((origin.lat * Math.PI) / 180);
  return ({ lat, lng }: { lat: number; lng: number }): Spot => ({
    x: (lng - origin.lng) * metresEast,
    y: (lat - origin.lat) * metres,
  });
}

export const gap = (a: Spot, b: Spot): number =>
  Math.hypot(a.x - b.x, a.y - b.y);

/** Vị trí ở phần [ratio] của đoạn thẳng từ a tới b. */
export const between = (a: Spot, b: Spot, ratio: number): Spot => ({
  x: a.x + (b.x - a.x) * ratio,
  y: a.y + (b.y - a.y) * ratio,
});

/** Các mốc cách đều [stepM] trên đường gấp khúc, gồm cả hai đầu. */
export function sample(path: Spot[], stepM: number): Spot[] {
  let last = path[0];
  const spots = [last];
  for (const spot of path) {
    const distance = gap(last, spot);
    const from = last;
    for (let done = stepM; done <= distance; done += stepM) {
      spots.push((last = between(from, spot, done / distance)));
    }
  }
  spots.push(path[path.length - 1]);
  return spots;
}
