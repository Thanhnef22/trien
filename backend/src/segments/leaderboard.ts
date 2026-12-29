import type { PrismaService } from '../database/prisma.service';
import type { Sport } from '../generated/prisma/client';
import type { SegmentPoint } from './match';

const TOP = 50;
const MY_EFFORTS = 20;
const MY_RECORDS = 50;

export interface Place {
  place: number;
  elapsedS: number;
  /** `YYYY-MM-DD` theo giờ Việt Nam. */
  date: string;
}

export interface Standings {
  /** 50 người đầu; người khác chỉ có tên, thành tích và ngày. */
  leaderboard: (Place & { name: string; isMe: boolean })[];
  me: Place | null;
  /** 20 lần gần nhất của người xem. */
  myEfforts: { activityId: string; elapsedS: number; date: string }[];
}

/** Lần nhanh nhất của một người trên một đoạn, đủ để app dựng lại mà đua. */
export interface MyRecord {
  id: string;
  name: string;
  sport: Sport;
  lengthM: number;
  points: SegmentPoint[];
  activityId: string;
  startedAt: string;
  finishedAt: string;
  elapsedS: number;
}

/** 50 đoạn người này chạy gần đây nhất. */
export function readRecords(
  prisma: PrismaService,
  userId: string,
): Promise<MyRecord[]> {
  return prisma.$queryRaw<MyRecord[]>`
    WITH best AS (
      SELECT DISTINCT ON (segment_id) *,
        max(started_at) OVER (PARTITION BY segment_id) AS last_run
      FROM segment_efforts WHERE user_id = ${userId}::uuid
      ORDER BY segment_id, elapsed_s, finished_at
    )
    SELECT s.id, s.name, s.sport::text AS sport, s.length_m AS "lengthM",
      s.points, activity_id AS "activityId", started_at AS "startedAt",
      finished_at AS "finishedAt", elapsed_s AS "elapsedS"
    FROM best JOIN segments s ON s.id = segment_id
    ORDER BY last_run DESC, s.id LIMIT ${MY_RECORDS}`;
}

export async function readStandings(
  prisma: PrismaService,
  segmentId: string,
  userId: string,
): Promise<Standings> {
  const [rows, myEfforts] = await Promise.all([
    prisma.$queryRaw<Standings['leaderboard']>`
      WITH best AS (
        SELECT DISTINCT ON (user_id) user_id, elapsed_s, started_at, finished_at
        FROM segment_efforts WHERE segment_id = ${segmentId}::uuid
        ORDER BY user_id, elapsed_s, finished_at
      ), places AS (
        SELECT *, row_number() OVER (
          ORDER BY elapsed_s, finished_at, user_id)::int AS place
        FROM best
      )
      SELECT place, display_name AS name, user_id = ${userId}::uuid AS "isMe",
        elapsed_s AS "elapsedS",
        to_char(started_at AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD') AS date
      FROM places JOIN users ON users.id = user_id
      WHERE place <= ${TOP} OR user_id = ${userId}::uuid
      ORDER BY place`,
    prisma.$queryRaw<Standings['myEfforts']>`
      SELECT activity_id AS "activityId", elapsed_s AS "elapsedS",
        to_char(started_at AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD') AS date
      FROM segment_efforts
      WHERE segment_id = ${segmentId}::uuid AND user_id = ${userId}::uuid
      ORDER BY started_at DESC LIMIT ${MY_EFFORTS}`,
  ]);
  const mine = rows.find((row) => row.isMe);
  return {
    leaderboard: rows.filter(({ place }) => place <= TOP),
    me: mine
      ? { place: mine.place, elapsedS: mine.elapsedS, date: mine.date }
      : null,
    myEfforts,
  };
}
