import type { PrismaService } from '../database/prisma.service';

const TOP = 50;
const MY_EFFORTS = 20;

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
