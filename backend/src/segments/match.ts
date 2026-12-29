import type { AcceptedPoint, Sport } from '../track/track';
import {
  between,
  distancesAlong,
  gap,
  planeAround,
  sample,
  smooth,
  type Spot,
} from './geometry';

export type SegmentPoint = [lat: number, lng: number, altitude: number | null];

export interface Effort {
  startedAtMs: number;
  finishedAtMs: number;
  elapsedS: number;
}

const NEAR_M = 25;
/** Hai lần lại gần vạch lệch nhau dưới mức này thì coi là gần như nhau. */
const SAME_PASS_M = 10;
const MAX_LENGTH_ERROR = 0.15;
const MIN_COVERAGE = 0.95;
const MAX_SILENCE_MS = 30_000;
const SEGMENT_STEP_M = 20;
const RUN_STEP_M = 10;
const MAX_AVERAGE_SPEED: Record<Sport, number> = { run: 7, ride: 20, hike: 4 };
/**
 * Khoảng 2 giây tính toán. Buổi thật cần chưa tới 1% mức này; chỉ dữ liệu cố
 * tình đi ra đi vào vạch đầu hàng nghìn lần mới chạm tới.
 */
const MAX_CELLS = 200_000_000;

interface RunPoint extends Spot {
  timeMs: number;
  leg: number;
  part: number;
  /** Quãng đường tính từ đầu đường liền mạch. */
  metres: number;
}

/** Lúc đi qua một đầu đoạn đường: ở phần [ratio] giữa điểm [index] và điểm sau. */
interface Crossing {
  index: number;
  ratio: number;
  timeMs: number;
  metres: number;
}

/**
 * Tìm những lần chạy hết [segment] đúng chiều. [stretches] là các đường liền
 * mạch nằm ngoài vùng riêng tư; không nối từ đường này sang đường khác.
 */
export function matchSegment(
  segment: SegmentPoint[],
  stretches: AcceptedPoint[][],
  sport: Sport,
): Effort[] {
  const toPlane = planeAround({ lat: segment[0][0], lng: segment[0][1] });
  const target = segment.map(([lat, lng]) => toPlane({ lat, lng }));
  const targetM = distancesAlong(target)[target.length - 1];
  const samples = sample(target, SEGMENT_STEP_M);
  let cells = 0;

  const covers = (run: RunPoint[], from: Crossing, to: Crossing): boolean => {
    const path = pathBetween(run, from, to);
    cells += path.length * samples.length;
    return coverage(samples, path) >= MIN_COVERAGE;
  };

  return stretches.flatMap((stretch) => {
    const run = toRun(stretch, toPlane);
    const starts = crossings(run, target[0], 'last');
    const ends = crossings(run, target[target.length - 1], 'first');
    const longestSilence = silences(run);
    const efforts: Effort[] = [];
    // Trên vòng khép kín, vạch cuối của vòng này sát vạch đầu của vòng sau.
    let free = -Infinity;
    for (const end of ends) {
      for (let i = starts.length - 1; i >= 0; i--) {
        const start = starts[i];
        if (start.metres < free - NEAR_M || cells > MAX_CELLS) break;
        const metres = end.metres - start.metres;
        if (metres > targetM * (1 + MAX_LENGTH_ERROR)) break;
        const elapsedMs = end.timeMs - start.timeMs;
        if (
          elapsedMs > 0 &&
          metres >= targetM * (1 - MAX_LENGTH_ERROR) &&
          targetM / (elapsedMs / 1000) <= MAX_AVERAGE_SPEED[sport] &&
          !longestSilence(start.index, end.index) &&
          covers(run, start, end)
        ) {
          efforts.push({
            startedAtMs: Math.round(start.timeMs),
            finishedAtMs: Math.round(end.timeMs),
            elapsedS: Math.round(elapsedMs / 1000),
          });
          free = end.metres;
          break;
        }
      }
    }
    return efforts;
  });
}

function toRun(
  stretch: AcceptedPoint[],
  toPlane: ReturnType<typeof planeAround>,
): RunPoint[] {
  const points = smooth(stretch);
  const spots = points.map(toPlane);
  const metres = distancesAlong(spots);
  return points.map(({ timeMs, leg, part }, i) => ({
    ...spots[i],
    timeMs,
    leg,
    part,
    metres: metres[i],
  }));
}

/**
 * Mỗi lần ở liền mạch trong 25 m quanh [spot] là một lần qua. Đứng chờ ở vạch
 * thì GPS rung sát vạch nhiều lần: vạch đầu lấy lần cuối (lúc rời đi), vạch cuối
 * lấy lần đầu (lúc tới nơi).
 */
function crossings(run: RunPoint[], spot: Spot, take: 'first' | 'last') {
  const found: Crossing[] = [];
  let visit: (Crossing & { distance: number })[] = [];
  const leave = (): void => {
    const nearest = Math.min(...visit.map(({ distance }) => distance));
    const passes = visit.filter(
      ({ distance }, i) =>
        distance <= nearest + SAME_PASS_M &&
        distance <= (visit[i - 1]?.distance ?? Infinity) &&
        distance <= (visit[i + 1]?.distance ?? Infinity),
    );
    const pass = passes.at(take === 'first' ? 0 : -1);
    if (pass) found.push(pass);
    visit = [];
  };
  for (let index = 0; index + 1 < run.length; index++) {
    const [a, b] = [run[index], run[index + 1]];
    // Lúc tạm dừng không biết người chạy đã đi đường nào.
    if (a.part !== b.part) continue;
    const ratio = closestRatio(a, b, spot);
    const distance = gap(between(a, b, ratio), spot);
    if (distance > NEAR_M) {
      leave();
      continue;
    }
    visit.push({
      index,
      ratio,
      distance,
      timeMs: a.timeMs + (b.timeMs - a.timeMs) * ratio,
      metres: a.metres + (b.metres - a.metres) * ratio,
    });
  }
  leave();
  return found;
}

function closestRatio(a: Spot, b: Spot, spot: Spot): number {
  const [dx, dy] = [b.x - a.x, b.y - a.y];
  const squared = dx * dx + dy * dy;
  if (squared === 0) return 0;
  const ratio = ((spot.x - a.x) * dx + (spot.y - a.y) * dy) / squared;
  return Math.min(Math.max(ratio, 0), 1);
}

/** Có chỗ nào mất tín hiệu quá lâu giữa hai điểm không; tạm dừng thì được. */
function silences(run: RunPoint[]): (from: number, to: number) => boolean {
  const before = [0];
  for (let i = 0; i + 1 < run.length; i++) {
    const silent =
      run[i].leg === run[i + 1].leg &&
      run[i + 1].timeMs - run[i].timeMs > MAX_SILENCE_MS;
    before.push(before[i] + (silent ? 1 : 0));
  }
  return (from, to) => before[to + 1] > before[from];
}

/** Mẫu cách đều của đường chạy; chỗ tạm dừng để trống, không nối thẳng. */
function pathBetween(run: RunPoint[], from: Crossing, to: Crossing): Spot[] {
  const at = ({ index, ratio }: Crossing) =>
    between(run[index], run[index + 1], ratio);
  const spots: Spot[] = [];
  let piece: Spot[] = [at(from)];
  for (let i = from.index + 1; i <= to.index; i++) {
    if (run[i].part !== run[i - 1].part) {
      spots.push(...sample(piece, RUN_STEP_M));
      piece = [];
    }
    piece.push(run[i]);
  }
  piece.push(at(to));
  spots.push(...sample(piece, RUN_STEP_M));
  return spots;
}

/** Phần mẫu của đoạn đường được đi qua đúng thứ tự (dãy con chung dài nhất). */
function coverage(samples: Spot[], path: Spot[]): number {
  let row = new Uint16Array(path.length + 1);
  let next = new Uint16Array(path.length + 1);
  for (const { x, y } of samples) {
    for (let i = 1; i <= path.length; i++) {
      const [dx, dy] = [path[i - 1].x - x, path[i - 1].y - y];
      const near = dx * dx + dy * dy <= NEAR_M * NEAR_M ? 1 : 0;
      next[i] = Math.max(next[i - 1], row[i], row[i - 1] + near);
    }
    [row, next] = [next, row];
  }
  return row[path.length] / samples.length;
}
