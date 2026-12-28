import { gunzipSync, gzipSync } from 'node:zlib';
import { z } from 'zod';
import type { TrackPoint } from './track';

const MAX_POINTS = 50_000;
const MAX_LEGS = 1_000;
/** Cột `moving_ms` là integer: khoảng 24 ngày. */
const MAX_MOVING_MS = 2 ** 31 - 1;

const timeSchema = z.int().min(0).max(Date.UTC(2100));
const legSchema = z.tuple([timeSchema, timeSchema]);
const pointSchema = z.tuple([
  z.int().min(0),
  z.number().min(-90).max(90),
  z.number().min(-180).max(180),
  z.number().nullable(),
  z.number().min(0).nullable(),
  timeSchema,
]);

export type Legs = z.infer<typeof legSchema>[];
export type Points = z.infer<typeof pointSchema>[];
export interface Track {
  legs: Legs;
  points: Points;
}

/** Đếm trước khi xem từng phần tử, để dữ liệu quá lớn bị chặn ngay. */
const listOf = <T extends z.ZodType>(item: T, max: number) =>
  z.array(z.unknown()).max(max).pipe(z.array(item));

export const trackSchema: z.ZodType<Track> = z
  .object({
    /** Mỗi chặng: [lúc bắt đầu, lúc kết thúc]. */
    legs: listOf(legSchema, MAX_LEGS),
    /** Mỗi điểm: [chặng, vĩ độ, kinh độ, độ cao, sai số, thời điểm]. */
    points: listOf(pointSchema, MAX_POINTS),
  })
  .refine(({ legs }) => legsInOrder(legs), { path: ['legs'] })
  .refine(({ legs, points }) => points.every(([leg]) => leg < legs.length), {
    path: ['points'],
  });

export const movingMs = (legs: Legs): number =>
  legs.reduce((sum, [start, end]) => sum + end - start, 0);

function legsInOrder(legs: Legs): boolean {
  return (
    legs.length > 0 &&
    legs.every(
      ([start, end], i) => end >= start && (i === 0 || start >= legs[i - 1][1]),
    ) &&
    movingMs(legs) <= MAX_MOVING_MS
  );
}

export const toPoints = (points: Points): TrackPoint[] =>
  points.map(([leg, lat, lng, altitude, accuracy, timeMs]) => ({
    leg,
    lat,
    lng,
    altitude,
    accuracy,
    timeMs,
  }));

export function packTrack({ legs, points }: Track): Buffer<ArrayBuffer> {
  return gzipSync(JSON.stringify({ legs, points }));
}

export function unpackTrack(data: Uint8Array): {
  legs: Legs;
  points: TrackPoint[];
} {
  const { legs, points } = JSON.parse(gunzipSync(data).toString()) as Track;
  return { legs, points: toPoints(points) };
}
