import type { Legs, Points } from '../src/track/track-data';

const METRES_PER_DEGREE = 111_194.9266;
export const START_MS = Date.UTC(2026, 11, 28, 23);

/** Chạy thẳng về hướng bắc từ vĩ độ 21, mỗi giây một điểm. */
export function line({
  fromM = 0,
  toM,
  speed = 3,
  startMs = START_MS,
  leg = 0,
}: {
  fromM?: number;
  toM: number;
  speed?: number;
  startMs?: number;
  leg?: number;
}): Points {
  const seconds = Math.round(Math.abs(toM - fromM) / speed);
  return Array.from({ length: seconds + 1 }, (_, i) => [
    leg,
    21 + (fromM + ((toM - fromM) * i) / seconds) / METRES_PER_DEGREE,
    105.8,
    10,
    5,
    startMs + i * 1000,
  ]);
}

/** Nội dung gửi lên của một buổi tập; các chặng lấy theo điểm đầu và cuối. */
export function activity(points: Points, changes: object = {}) {
  const legs: Legs = [];
  for (const [leg, , , , , timeMs] of points) {
    legs[leg] = [legs[leg]?.[0] ?? timeMs, timeMs];
  }
  return {
    sport: 'run',
    name: 'Chạy buổi sáng',
    ascentM: 12.5,
    imported: false,
    ranked: false,
    legs,
    points,
    ...changes,
  };
}
