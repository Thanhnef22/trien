import {
  Injectable,
  OnApplicationBootstrap,
  OnModuleDestroy,
} from '@nestjs/common';
import { BackgroundTasks, errorCode } from '../common/background-tasks';
import { PrismaService } from '../database/prisma.service';
import { type MatchJob, Prisma } from '../generated/prisma/client';
import { acceptPoints, openStretches, type Sport } from '../track/track';
import { unpackTrack } from '../track/track-data';
import { type Effort, matchSegment, type SegmentPoint } from './match';

const POLL_MS = 5_000;
export const MAX_ATTEMPTS = 5;
/** Giây chờ sau lần lỗi thứ 1, 2, 3, 4. */
const RETRY_SECONDS = [10, 60, 300, 900];
/** Rộng hơn 25 m của `matchSegment` để không bỏ sót vì làm tròn. */
const CANDIDATE_M = 30;

interface Pair {
  activityId: string;
  userId: string;
  sport: Sport;
  segmentId: string;
}

/** So buổi tập với đoạn đường ở nền, lần lượt từng việc trong `match_jobs`. */
@Injectable()
export class MatchWorker implements OnApplicationBootstrap, OnModuleDestroy {
  private timer?: NodeJS.Timeout;
  private running = false;
  private again = false;
  private stopped = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly background: BackgroundTasks,
  ) {}

  onApplicationBootstrap(): void {
    this.wake();
    this.timer = setInterval(() => this.wake(), POLL_MS);
  }

  onModuleDestroy(): void {
    this.stopped = true;
    clearInterval(this.timer);
  }

  /** Báo có việc mới; gọi sau khi giao dịch thêm việc đã xong. */
  wake(): void {
    this.again = true;
    if (!this.running) this.background.run('match', () => this.runAll());
  }

  /** Làm một việc; `false` khi không còn việc nào tới giờ. */
  async runOne(): Promise<boolean> {
    // Ai nhận việc thì giữ 5 phút; máy chủ chết giữa chừng thì việc tự quay lại.
    // shortcut: một việc dài quá 5 phút có thể bị làm hai lần (kết quả vẫn
    // đúng), gia hạn khi một đoạn có hàng chục nghìn buổi.
    const [job] = await this.prisma.$queryRaw<MatchJob[]>`
      UPDATE match_jobs
      SET attempts = attempts + 1, run_after = now() + interval '5 minutes'
      WHERE id = (
        SELECT id FROM match_jobs
        WHERE attempts < ${MAX_ATTEMPTS} AND run_after <= now()
        ORDER BY run_after, id LIMIT 1 FOR UPDATE SKIP LOCKED)
      RETURNING id, attempts, activity_id AS "activityId", segment_id AS "segmentId"`;
    if (!job) return false;
    try {
      await this.match(job);
      await this.prisma.matchJob.deleteMany({ where: { id: job.id } });
    } catch (error) {
      await this.retryLater(job, error);
    }
    return true;
  }

  private async runAll(): Promise<void> {
    this.running = true;
    try {
      while (this.again && !this.stopped) {
        this.again = false;
        while (!this.stopped && (await this.runOne()));
      }
    } finally {
      this.running = false;
    }
  }

  private async match(job: MatchJob): Promise<void> {
    const pairs = await this.candidates(job);
    const segments = new Map(
      (
        await this.prisma.segment.findMany({
          where: { id: { in: [...new Set(pairs.map((p) => p.segmentId))] } },
          select: { id: true, points: true },
        })
      ).map(({ id, points }) => [id, points as SegmentPoint[]]),
    );
    let failure: unknown;
    for (const activityId of new Set(pairs.map((pair) => pair.activityId))) {
      try {
        const track = await this.prisma.activityTrack.findUnique({
          where: { activityId },
        });
        if (!track) continue;
        const ofActivity = pairs.filter((p) => p.activityId === activityId);
        const { sport } = ofActivity[0];
        const { points } = unpackTrack(track.data);
        const stretches = openStretches(points, acceptPoints(points, sport));
        for (const pair of ofActivity) {
          const segment = segments.get(pair.segmentId);
          if (!segment) continue;
          await this.record(pair, matchSegment(segment, stretches, sport));
        }
      } catch (error) {
        // Một buổi hỏng không được chặn các buổi còn lại.
        failure = error;
      }
    }
    if (failure) throw failure;
  }

  private candidates(job: MatchJob): Promise<Pair[]> {
    return this.prisma.$queryRaw<Pair[]>(candidatesSql(job));
  }

  /** Thay thành tích của một cặp buổi và đoạn, nếu buổi vẫn còn được xếp hạng. */
  private record(pair: Pair, efforts: Effort[]): Promise<void> {
    const { activityId, segmentId, userId } = pair;
    return this.prisma.$transaction(async (tx) => {
      // Khóa người dùng trước, cùng thứ tự với xóa tài khoản, để không khóa chéo.
      await tx.$queryRaw`
        SELECT id FROM users WHERE id = ${userId}::uuid FOR KEY SHARE`;
      const current = await tx.$queryRaw<unknown[]>`
        SELECT a.id FROM activities a, segments s
        WHERE a.id = ${activityId}::uuid AND a.ranked AND a.deleted_at IS NULL
          AND s.id = ${segmentId}::uuid
        FOR UPDATE OF a FOR KEY SHARE OF s`;
      if (current.length === 0) return;
      await tx.segmentEffort.deleteMany({ where: { activityId, segmentId } });
      await tx.segmentEffort.createMany({
        data: efforts.map(({ startedAtMs, finishedAtMs, elapsedS }) => ({
          activityId,
          segmentId,
          userId,
          startedAt: new Date(startedAtMs),
          finishedAt: new Date(finishedAtMs),
          elapsedS,
        })),
      });
    });
  }

  private async retryLater(job: MatchJob, error: unknown): Promise<void> {
    const name = error instanceof Error ? error.name : 'UnknownError';
    const lastError = `${name} ${errorCode(error)}`.trim();
    const seconds = RETRY_SECONDS[job.attempts - 1] ?? 0;
    await this.prisma.$executeRaw`
      UPDATE match_jobs SET last_error = ${lastError},
        run_after = now() + make_interval(secs => ${seconds}::float8)
      WHERE id = ${job.id}`;
  }
}

/** Đã hết lượt thử. Lượt thứ 5 đang chạy thì `runAfter` còn ở tương lai. */
export const hasFailed = (job: Pick<MatchJob, 'attempts' | 'runAfter'>) =>
  job.attempts >= MAX_ATTEMPTS && job.runAfter.getTime() <= Date.now();

/** Các cặp cùng môn mà đường chạy đi gần cả hai đầu đoạn. */
export function candidatesSql({
  activityId,
  segmentId,
}: Pick<MatchJob, 'activityId' | 'segmentId'>): Prisma.Sql {
  const target = activityId
    ? Prisma.sql`a.id = ${activityId}::uuid`
    : Prisma.sql`s.id = ${segmentId}::uuid`;
  return Prisma.sql`
      SELECT a.id AS "activityId", a.user_id AS "userId",
        a.sport::text AS sport, s.id AS "segmentId"
      FROM activities a
      JOIN activity_tracks t ON t.activity_id = a.id
      JOIN segments s ON s.sport = a.sport
        AND ST_DWithin(t.open_path, s.start_point, ${CANDIDATE_M})
        AND ST_DWithin(t.open_path, s.end_point, ${CANDIDATE_M})
      WHERE ${target} AND a.ranked AND a.deleted_at IS NULL`;
}
