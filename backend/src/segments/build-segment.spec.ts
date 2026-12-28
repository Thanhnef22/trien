import { acceptPoints, openRanges, openStretches } from '../track/track';
import { buildSegment } from './build-segment';
import { pathOf, Run } from '../../test/runs';

const straight = pathOf(() => 0, 0, 21_000);
const accepted = (run: Run) => acceptPoints(run.points, 'run');
const whole = [accepted(new Run(straight).go(0, 21_000))];

describe('buildSegment', () => {
  it('cắt đúng khoảng, bỏ điểm gần nhau dưới 3 m', () => {
    const built = buildSegment(whole, 1000, 1500);
    if (typeof built === 'string') throw new Error(built);
    expect(Math.abs(built.lengthM - 500)).toBeLessThan(1);
    expect(built.points.length).toBeLessThanOrEqual(167);
    const metres = (lat: number) => (lat - 21) * 111_194.9266;
    expect(Math.abs(metres(built.points[0][0]) - 1000)).toBeLessThan(1);
    expect(Math.abs(metres(built.points.at(-1)![0]) - 1500)).toBeLessThan(1);
    expect(built.points[0][2]).toBeCloseTo(20, 0);
  });

  it('299 m và 20.001 m bị từ chối, 301 m và 19.999 m thì nhận', () => {
    expect(buildSegment(whole, 100, 399)).toBe('segment_length_invalid');
    expect(buildSegment(whole, 100, 20_101)).toBe('segment_length_invalid');
    expect(buildSegment(whole, 100, 401)).toBeTypeOf('object');
    expect(buildSegment(whole, 100, 20_099)).toBeTypeOf('object');
  });

  it('khoảng ngược hoặc ngoài buổi tập bị từ chối', () => {
    expect(buildSegment(whole, 900, 100)).toBe('segment_out_of_range');
    expect(buildSegment(whole, 20_500, 21_400)).toBe('segment_out_of_range');
    expect(buildSegment([], 0, 500)).toBe('segment_out_of_range');
  });

  it('qua chỗ tạm dừng hoặc vùng riêng tư bị từ chối', () => {
    const run = new Run(straight).go(0, 1000).pause(60).go(1000, 2000);
    const stretches = openStretches(run.points, accepted(run));
    expect(buildSegment(stretches, 600, 1400)).toBe('segment_out_of_range');
    expect(buildSegment(stretches, 100, 700)).toBe('segment_out_of_range');
    const [[from, to]] = openRanges(stretches);
    expect(buildSegment(stretches, from, to)).toBeTypeOf('object');
  });

  it('không có độ cao thì để trống', () => {
    const run = new Run(straight).go(0, 1000);
    const flat = run.points.map((point) => ({ ...point, altitude: null }));
    const built = buildSegment([acceptPoints(flat, 'run')], 100, 600);
    if (typeof built === 'string') throw new Error(built);
    expect(built.points.every(([, , altitude]) => altitude === null)).toBe(
      true,
    );
  });
});
