import {
  acceptPoints,
  type AcceptedPoint,
  openStretches,
  type Sport,
} from '../track/track';
import { buildSegment } from './build-segment';
import { type Effort, matchSegment, type SegmentPoint } from './match';
import { gaussian, type Path, pathOf, Run } from '../../test/runs';

/** Đường cong; đoạn đường là 1 km từ mốc 0. */
const road = pathOf((s) => 0.9 * Math.sin(s / 120), -400, 1600);

const stretchesOf = (run: Run, sport: Sport = 'run'): AcceptedPoint[][] =>
  openStretches(run.points, acceptPoints(run.points, sport));

/** Đoạn [fromM, toM] của [path], cắt từ một buổi chạy sạch dài hơn. */
function segmentOf(path: Path, fromM: number, toM: number): SegmentPoint[] {
  const run = new Run(path).go(fromM - 60, toM + 60);
  const accepted = acceptPoints(run.points, 'run');
  const built = buildSegment([accepted], 60, 60 + toM - fromM);
  if (typeof built === 'string') throw new Error(built);
  return built.points;
}

const segment = segmentOf(road, 0, 1000);
const match = (run: Run, sport: Sport = 'run'): Effort[] =>
  matchSegment(segment, stretchesOf(run, sport), sport);
const seconds = (efforts: Effort[]) => efforts.map((e) => e.elapsedS);

function expectOnce(efforts: Effort[], elapsedS: number, within = 2): void {
  expect(efforts).toHaveLength(1);
  expect(Math.abs(efforts[0].elapsedS - elapsedS)).toBeLessThanOrEqual(within);
}

describe('matchSegment', () => {
  it('đúng tuyến', () => {
    const run = new Run(road).go(-400, 1400);
    const efforts = match(run);
    expectOnce(efforts, 333);
    const [{ startedAtMs, finishedAtMs, elapsedS }] = efforts;
    expect(startedAtMs - run.points[0].timeMs).toBeGreaterThan(130_000);
    expect(startedAtMs - run.points[0].timeMs).toBeLessThan(137_000);
    expect(Math.round((finishedAtMs - startedAtMs) / 1000)).toBe(elapsedS);
  });

  it('chính buổi đã tạo ra đoạn cũng được tính', () => {
    const stretches = stretchesOf(new Run(road, 5).go(-400, 1400));
    const kept = stretches[0].filter((point) => point.kept);
    // Cả phần nằm ngoài vùng riêng tư.
    const built = buildSegment(
      stretches,
      kept[0].distanceM,
      kept[kept.length - 1].distanceM,
    );
    if (typeof built === 'string') throw new Error(built);
    expect(matchSegment(built.points, stretches, 'run')).toHaveLength(1);
  });

  it('chạy ngược chiều', () => {
    expect(match(new Run(road).go(1400, -400))).toEqual([]);
  });

  it('bỏ dở', () => {
    expect(match(new Run(road).go(-400, 800))).toEqual([]);
  });

  it('vòng thêm 400 m', () => {
    const [x, y] = road(500);
    const aside: Path = (s) => [x + s, y];
    const run = new Run(road)
      .go(-400, 500)
      .go(1, 200, 3, aside)
      .go(200, 1, 3, aside)
      .go(500, 1400);
    expect(match(run)).toEqual([]);
  });

  it('vòng khép kín: 3 vòng ra 3 lần, chạy ngược ra 0', () => {
    const ring = pathOf((s) => (s * 2 * Math.PI) / 600, -600, 3000);
    const lap = segmentOf(ring, 0, 600);
    // Vào và ra vòng bằng đường khác, để vùng riêng tư không che vòng chạy.
    const [x, y] = ring(0);
    const road =
      (out: number): Path =>
      (s) => [x - s, y + out * s];
    const laps = (from: number, to: number) =>
      new Run(ring)
        .go(500, 1, 3, road(-0.2))
        .go(from, to)
        .go(1, 500, 3, road(0.2));
    const efforts = matchSegment(lap, stretchesOf(laps(0, 1800)), 'run');
    expect(efforts).toHaveLength(3);
    for (const effort of efforts) {
      expect(Math.abs(effort.elapsedS - 200)).toBeLessThanOrEqual(3);
    }
    expect(efforts[1].startedAtMs - efforts[0].finishedAtMs).toBeGreaterThan(
      -9000,
    );
    expect(matchSegment(lap, stretchesOf(laps(1800, 0)), 'run')).toEqual([]);
  });

  it('GPS trôi 10 m: ít nhất 95 trên 100 buổi khớp, không buổi nào ra 2 lần', () => {
    const results = Array.from({ length: 100 }, (_, seed) =>
      match(new Run(road, 10, gaussian(seed + 1)).go(-400, 1400)),
    );
    expect(results.filter((efforts) => efforts.length > 1)).toEqual([]);
    const times = results.flatMap(seconds);
    expect(times.length).toBeGreaterThanOrEqual(95);
    const errors = times.map((s) => Math.abs(s - 333)).sort((a, b) => a - b);
    expect(errors[Math.floor(errors.length / 2)]).toBeLessThanOrEqual(5);
  });

  it('mất tín hiệu 45 giây thì loại, 29 giây thì nhận', () => {
    const lost = (gap: number) =>
      match(
        new Run(road)
          .go(-400, 500)
          .silent(gap - 1)
          .go(500 + gap * 3, 1400),
      );
    expect(lost(45)).toEqual([]);
    expectOnce(lost(29), 333);
  });

  it('đứng yên 60 giây có GPS không phải là mất tín hiệu', () => {
    expectOnce(
      match(new Run(road).go(-400, 500).stay(500, 60).go(500, 1400)),
      394,
    );
  });

  it('đứng chờ 10 phút, GPS rung, vẫn khớp', () => {
    const run = new Run(road, 5).go(-400, 500).stay(500, 600).go(500, 1400);
    expectOnce(match(run), 934, 15);
  });

  it('tạm dừng 120 giây cộng đủ vào thành tích', () => {
    expectOnce(
      match(new Run(road).go(-400, 500).pause(119).go(500, 1400)),
      453,
    );
  });

  it('tạm dừng rồi đi tắt 400 m thì loại', () => {
    const run = new Run(road).go(-400, 300).pause(120).go(700, 1400);
    expect(match(run)).toEqual([]);
  });

  it('không nối qua vùng riêng tư', () => {
    const accepted = acceptPoints(new Run(road).go(-400, 1400).points, 'run');
    const half = accepted.findIndex((point) => point.distanceM > 900);
    expect(
      matchSegment(
        segment,
        [accepted.slice(0, half), accepted.slice(half)],
        'run',
      ),
    ).toEqual([]);
  });

  it('quá nhanh thì loại theo môn', () => {
    const run = new Run(road).go(-400, 1400, 8);
    expect(match(run)).toEqual([]);
    expectOnce(match(run, 'ride'), 125);
  });

  it.each([
    ['vạch đầu', 0],
    ['vạch cuối', 1000],
  ])('chờ 60 giây ở %s không bị tính vào thành tích', (_, at) => {
    const times = Array.from({ length: 40 }, (_, seed) =>
      match(
        new Run(road, 5, gaussian(seed + 1))
          .go(-400, at)
          .stay(at, 60)
          .go(at, 1400),
      ),
    ).flatMap(seconds);
    expect(times).toHaveLength(40);
    times.sort((a, b) => a - b);
    expect(Math.abs(times[20] - 333)).toBeLessThanOrEqual(6);
  });

  it('đường chữ chi 80 m, tốc độ gấp đôi vẫn khớp', () => {
    const zigzag = pathOf(
      (s) => (Math.floor(s / 80) % 2 === 0 ? 0.3 : 2.4),
      -800,
      1900,
    );
    const run = new Run(zigzag).go(-800, 1800, 6);
    expectOnce(
      matchSegment(segmentOf(zigzag, 0, 1000), stretchesOf(run), 'run'),
      167,
      5,
    );
  });

  it('GPS rung quanh vạch đầu không ra hai lần', () => {
    const run = new Run(road)
      .go(-400, 20)
      .go(20, -40)
      .go(-40, 30)
      .go(30, -35)
      .go(-35, 1400);
    expectOnce(match(run), 333);
  });

  it('quay lại chạy lần nữa ra hai lần', () => {
    const run = new Run(road).go(-400, 1050).go(1050, -50).go(-50, 1400);
    expect(match(run)).toHaveLength(2);
  });

  it('20 km với 50.000 điểm xong dưới 2 giây', () => {
    const long = pathOf((s) => 0.9 * Math.sin(s / 300), 0, 21_000);
    const run = new Run(long, 5).go(300, 20_600, 20_600 / 50_000);
    const points = segmentOf(long, 400, 20_300);
    const accepted = acceptPoints(run.points, 'run');
    const began = performance.now();
    expect(matchSegment(points, [accepted], 'run')).toHaveLength(1);
    expect(performance.now() - began).toBeLessThan(2000);
  });

  it('dữ liệu cố tình gây chậm vẫn dừng', () => {
    const ring = pathOf((s) => (s * 2 * Math.PI) / 19_000, -100, 19_100);
    const lap = segmentOf(ring, 0, 19_000);
    // Đi ra đi vào vạch đầu hàng nghìn lần, tổng quãng đường vừa bằng đoạn.
    const run = new Run(ring);
    for (let i = 0; i < 3000; i++) run.go(0, 36, 9).go(36, 0, 9);
    const began = performance.now();
    expect(matchSegment(lap, [acceptPoints(run.points, 'run')], 'run')).toEqual(
      [],
    );
    expect(performance.now() - began).toBeLessThan(10_000);
  });
});
