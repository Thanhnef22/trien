import type { TrackPoint } from '../src/track/track';

const METRES_PER_DEGREE = 111_194.9266;
const ORIGIN = { lat: 21, lng: 105.8 };
const START_MS = Date.UTC(2026, 11, 28, 23);

export type Path = (metres: number) => [x: number, y: number];

/** Đường đi qua các hướng `heading(s)` (radian, 0 là bắc), mỗi mét một mốc. */
export function pathOf(
  heading: (metres: number) => number,
  fromM: number,
  toM: number,
): Path {
  const marks: [number, number][] = [[0, 0]];
  for (let s = fromM; s < toM; s++) {
    const [x, y] = marks[marks.length - 1];
    marks.push([x + Math.sin(heading(s)), y + Math.cos(heading(s))]);
  }
  return (metres) => {
    const at = Math.min(Math.max(metres - fromM, 0), marks.length - 1);
    const i = Math.min(Math.floor(at), marks.length - 2);
    const [a, b] = [marks[i], marks[i + 1]];
    return [a[0] + (b[0] - a[0]) * (at - i), a[1] + (b[1] - a[1]) * (at - i)];
  };
}

/** Số ngẫu nhiên phân phối chuẩn, cùng hạt giống thì cùng kết quả. */
export function gaussian(seed: number): () => number {
  let state = seed;
  const uniform = () => {
    state = (state + 0x6d2b79f5) | 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 2 ** 32;
  };
  return () =>
    Math.sqrt(-2 * Math.log(1 - uniform())) * Math.cos(2 * Math.PI * uniform());
}

/** Một buổi tập, mỗi giây một điểm GPS. */
export class Run {
  readonly points: TrackPoint[] = [];
  private timeMs = START_MS;
  private leg = 0;
  private drift: [number, number] = [0, 0];

  constructor(
    private readonly path: Path,
    /** Sai số thường gặp, mét; trôi chậm như GPS thật. */
    private readonly noiseM = 0,
    private readonly random = gaussian(1),
  ) {}

  go(fromM: number, toM: number, speed = 3, path = this.path): this {
    const seconds = Math.round(Math.abs(toM - fromM) / speed);
    for (let i = 0; i <= seconds; i++) {
      this.add(path(fromM + ((toM - fromM) * i) / seconds));
    }
    return this;
  }

  stay(atM: number, seconds: number): this {
    for (let i = 0; i < seconds; i++) this.add(this.path(atM));
    return this;
  }

  /** Không có điểm GPS nào trong lúc này. */
  silent(seconds: number): this {
    this.timeMs += seconds * 1000;
    return this;
  }

  pause(seconds: number): this {
    this.leg++;
    return this.silent(seconds);
  }

  private add([x, y]: [number, number]): void {
    const keep = 0.95;
    const jump = (this.noiseM / Math.SQRT2) * Math.sqrt(1 - keep * keep);
    this.drift = [
      this.drift[0] * keep + jump * this.random(),
      this.drift[1] * keep + jump * this.random(),
    ];
    this.points.push({
      leg: this.leg,
      lat: ORIGIN.lat + (y + this.drift[1]) / METRES_PER_DEGREE,
      lng:
        ORIGIN.lng +
        (x + this.drift[0]) /
          (METRES_PER_DEGREE * Math.cos((ORIGIN.lat * Math.PI) / 180)),
      altitude: 10 + y / 100,
      accuracy: 5,
      timeMs: this.timeMs,
    });
    this.timeMs += 1000;
  }
}
