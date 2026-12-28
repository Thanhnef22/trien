import { Injectable } from '@nestjs/common';
import { notFound } from '../common/record';
import { PrismaService } from '../database/prisma.service';
import type { Activity, Prisma } from '../generated/prisma/client';
import { hasFailed, MatchWorker } from '../segments/match-worker';
import { ChangesService } from '../sync/changes.service';
import {
  type AcceptedPoint,
  acceptPoints,
  openStretches,
  trackDistance,
} from '../track/track';
import { movingMs, packTrack, toPoints } from '../track/track-data';
import {
  type ActivityEfforts,
  type ActivityRecord,
  type EditActivityInput,
  importedNotRankable,
  recordDeleted,
  type SaveActivityInput,
  toActivityRecord,
} from './activity';

@Injectable()
export class ActivitiesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly changes: ChangesService,
    private readonly worker: MatchWorker,
  ) {}

  /** Buổi tập không đổi sau khi lưu, nên gửi lại chỉ trả bản đang có. */
  async save(
    userId: string,
    id: string,
    input: SaveActivityInput,
  ): Promise<ActivityRecord> {
    const { sport, name, ascentM, imported, ranked, legs } = input;
    // Tính xong mới mở giao dịch, để không giữ khóa lâu.
    const points = toPoints(input.points);
    const accepted = acceptPoints(points, sport);
    const openPath = toMultiLine(openStretches(points, accepted));
    const data = packTrack(input);

    const record = await this.changes.run(userId, async (tx, revision) => {
      const current = await tx.activity.findUnique({ where: { id } });
      if (current) {
        return toActivityRecord(usable(own(current, userId)));
      }
      const saved = await tx.activity.create({
        data: {
          id,
          userId,
          sport,
          name,
          startedAt: new Date(legs[0][0]),
          endedAt: new Date(legs[legs.length - 1][1]),
          distanceM: trackDistance(accepted),
          ascentM,
          movingMs: movingMs(legs),
          imported,
          ranked,
          revision,
        },
      });
      await tx.$executeRaw`
        INSERT INTO activity_tracks (activity_id, data, open_path)
        VALUES (${id}::uuid, ${data},
          ST_GeomFromGeoJSON(${openPath}::text)::geography)`;
      if (ranked) await tx.matchJob.create({ data: { activityId: id } });
      return toActivityRecord(saved);
    });
    this.worker.wake();
    return record;
  }

  async edit(
    userId: string,
    id: string,
    input: EditActivityInput,
  ): Promise<ActivityRecord> {
    const record = await this.changes.run(userId, async (tx, revision) => {
      const current = usable(await this.find(tx, userId, id));
      if (input.ranked && current.imported) throw importedNotRankable(current);
      const saved = await tx.activity.update({
        where: { id },
        data: { ...input, revision },
      });
      if (saved.ranked !== current.ranked) {
        await unrank(tx, id);
        if (saved.ranked) {
          await tx.matchJob.create({ data: { activityId: id } });
        }
      }
      return toActivityRecord(saved);
    });
    this.worker.wake();
    return record;
  }

  /** Xóa hẳn đường đi và mọi chi tiết; chỉ giữ dấu xóa cho máy khác. */
  remove(userId: string, id: string): Promise<void> {
    return this.changes.run(userId, async (tx, revision) => {
      const current = await this.find(tx, userId, id);
      if (current.deletedAt) return;
      await unrank(tx, id);
      await tx.activityTrack.deleteMany({ where: { activityId: id } });
      await tx.activity.update({
        where: { id },
        data: {
          name: '',
          distanceM: 0,
          ascentM: 0,
          movingMs: 0,
          ranked: false,
          revision,
          deletedAt: new Date(),
        },
      });
    });
  }

  async efforts(userId: string, id: string): Promise<ActivityEfforts> {
    const activity = await this.prisma.activity.findFirst({
      where: { id, userId, deletedAt: null },
      include: {
        matchJobs: true,
        efforts: {
          include: { segment: { select: { name: true } } },
          orderBy: { startedAt: 'asc' },
        },
      },
    });
    if (!activity) throw notFound();
    const { ranked, matchJobs } = activity;
    const working = matchJobs.some((job) => !hasFailed(job));
    const waiting = working ? 'pending' : matchJobs.length ? 'failed' : 'done';
    return {
      status: ranked ? waiting : 'off',
      efforts: activity.efforts.map((effort) => ({
        segmentId: effort.segmentId,
        segmentName: effort.segment.name,
        elapsedS: effort.elapsedS,
        startedAt: effort.startedAt.toISOString(),
      })),
    };
  }

  /** JSON còn nén gzip. */
  async track(userId: string, id: string): Promise<Uint8Array> {
    const track = await this.prisma.activityTrack.findFirst({
      where: { activityId: id, activity: { userId } },
      select: { data: true },
    });
    if (!track) throw notFound();
    return track.data;
  }

  private async find(
    tx: Prisma.TransactionClient,
    userId: string,
    id: string,
  ): Promise<Activity> {
    return own(await tx.activity.findUnique({ where: { id } }), userId);
  }
}

/** Rời mọi bảng xếp hạng ngay, và bỏ các việc đang chờ. */
async function unrank(
  tx: Prisma.TransactionClient,
  activityId: string,
): Promise<void> {
  await tx.segmentEffort.deleteMany({ where: { activityId } });
  await tx.matchJob.deleteMany({ where: { activityId } });
}

function own(activity: Activity | null, userId: string): Activity {
  if (activity?.userId !== userId) throw notFound();
  return activity;
}

function usable(activity: Activity): Activity {
  if (activity.deletedAt) throw recordDeleted(activity);
  return activity;
}

/** GeoJSON của phần đường ngoài vùng riêng tư, hoặc `null` nếu không còn gì. */
function toMultiLine(stretches: AcceptedPoint[][]): string | null {
  const coordinates = stretches
    .map((stretch) =>
      stretch.filter((point) => point.kept).map(({ lat, lng }) => [lng, lat]),
    )
    .filter((points) => points.length >= 2);
  return coordinates.length > 0
    ? JSON.stringify({ type: 'MultiLineString', coordinates })
    : null;
}
