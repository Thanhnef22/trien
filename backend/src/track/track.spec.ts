import { readFileSync } from 'node:fs';
import {
  acceptPoints,
  openRanges,
  openStretches,
  type Sport,
  trackDistance,
  type TrackPoint,
} from './track';

type Row = [number, number, number, number | null, number | null, number];
interface Case {
  name: string;
  sport: Sport;
  points: Row[];
  distanceM: number;
  open: [number, number][];
}

// Do app sinh ra: app/tool/track_cases.dart.
const cases = JSON.parse(
  readFileSync('../shared/track_cases.json', 'utf8'),
) as Case[];

const toPoint = ([
  leg,
  lat,
  lng,
  altitude,
  accuracy,
  timeMs,
]: Row): TrackPoint => ({ leg, lat, lng, altitude, accuracy, timeMs });

describe('track filter', () => {
  it.each(cases)('ra cùng kết quả với app: $name', (track) => {
    const points = track.points.map(toPoint);
    const accepted = acceptPoints(points, track.sport);
    expect(Math.abs(trackDistance(accepted) - track.distanceM)).toBeLessThan(
      0.01,
    );
    const ranges = openRanges(openStretches(points, accepted));
    expect(ranges).toHaveLength(track.open.length);
    for (const [i, [fromM, toM]] of ranges.entries()) {
      expect(Math.abs(fromM - track.open[i][0])).toBeLessThan(0.01);
      expect(Math.abs(toM - track.open[i][1])).toBeLessThan(0.01);
    }
  });

  const find = (name: string) => {
    const track = cases.find((item) => item.name === name)!;
    const points = track.points.map(toPoint);
    return { points, accepted: acceptPoints(points, track.sport) };
  };

  it('giữ điểm đứng yên để biết GPS vẫn còn', () => {
    const { accepted } = find('đứng yên giữa buổi');
    expect(accepted.filter((point) => !point.kept).length).toBeGreaterThan(30);
    for (let i = 1; i < accepted.length; i++) {
      expect(accepted[i].timeMs - accepted[i - 1].timeMs).toBeLessThan(10_000);
    }
  });

  it('nối qua chỗ tạm dừng, cắt ở vùng riêng tư', () => {
    const paused = find('hai chặng');
    const [stretch, ...others] = openStretches(paused.points, paused.accepted);
    expect(others).toHaveLength(0);
    expect(new Set(stretch.map((point) => point.part)).size).toBe(2);

    const home = find('vòng qua nhà');
    expect(openStretches(home.points, home.accepted)).toHaveLength(2);
  });
});
