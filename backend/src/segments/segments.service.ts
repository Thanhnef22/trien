import { HttpStatus, Injectable } from '@nestjs/common';
import { ApiError } from '../common/api-error';
import { notFound } from '../common/record';
import { PrismaService } from '../database/prisma.service';
import type { Sport } from '../generated/prisma/client';
import { acceptPoints, openStretches } from '../track/track';
import { unpackTrack } from '../track/track-data';
import { buildSegment } from './build-segment';
import type { SegmentPoint } from './match';
import type { CreateSegmentInput, NearQuery } from './segments.schemas';

const NEAR_M = 10_000;
const NEAR_COUNT = 50;

export interface NearbySegment {
  id: string;
  name: string;
  sport: Sport;
  lengthM: number;
  startLat: number;
  startLng: number;
}

export interface Place {
  place: number;
  elapsedS: number;
  /** `YYYY-MM-DD` theo giờ Việt Nam. */
  date: string;
}

export interface SegmentDetail {
  id: string;
  name: string;
  sport: Sport;
  lengthM: number;
  points: SegmentPoint[];
  creatorName: string | null;
  canDelete: boolean;
  /** Các buổi có từ trước còn đang được so với đoạn này. */
  matching: boolean;
  leaderboard: (Place & { name: string; isMe: boolean })[];
  me: Place | null;
  myEfforts: { activityId: string; elapsedS: number; date: string }[];
}

@Injectable()
export class SegmentsService {
  constructor(private readonly prisma: PrismaService) {}

  /** Gửi lại cùng id thì trả đoạn đã tạo. */
  async create(
    userId: string,
    input: CreateSegmentInput,
  ): Promise<SegmentDetail> {
    const { id, activityId, name, fromM, toM } = input;
    const existing = await this.prisma.segment.findUnique({ where: { id } });
    if (!existing) {
      const activity = await this.prisma.activity.findFirst({
        where: { id: activityId, userId, deletedAt: null },
        include: { track: { select: { data: true } } },
      });
      if (!activity?.track) throw notFound();
      const { sport } = activity;
      const { points } = unpackTrack(activity.track.data);
      const stretches = openStretches(points, acceptPoints(points, sport));
      const built = buildSegment(stretches, fromM, toM);
      if (typeof built === 'string') throw cannotBuild[built]();
      await this.insert({ id, userId, sport, name, ...built });
    } else if (existing.createdBy !== userId) {
      throw notFound();
    }
    return this.read(userId, id);
  }

  async near([lat, lng]: NearQuery['near']): Promise<NearbySegment[]> {
    return this.prisma.$queryRaw<NearbySegment[]>`
      SELECT id, name, sport::text AS sport, length_m AS "lengthM",
        ST_Y(start_point::geometry) AS "startLat",
        ST_X(start_point::geometry) AS "startLng"
      FROM segments, (SELECT ST_SetSRID(
        ST_MakePoint(${lng}::float8, ${lat}::float8), 4326)::geography AS here) AS viewer
      WHERE ST_DWithin(start_point, here, ${NEAR_M})
      ORDER BY start_point <-> here, id
      LIMIT ${NEAR_COUNT}`;
  }

  async read(userId: string, id: string): Promise<SegmentDetail> {
    const segment = await this.prisma.segment.findUnique({
      where: { id },
      include: {
        creator: { select: { displayName: true } },
        _count: {
          select: {
            matchJobs: true,
            efforts: { where: { userId: { not: userId } } },
          },
        },
      },
    });
    if (!segment) throw notFound();
    return {
      id,
      name: segment.name,
      sport: segment.sport,
      lengthM: segment.lengthM,
      points: segment.points as SegmentPoint[],
      creatorName: segment.creator?.displayName ?? null,
      canDelete: segment.createdBy === userId && segment._count.efforts === 0,
      matching: segment._count.matchJobs > 0,
      leaderboard: [],
      me: null,
      myEfforts: [],
    };
  }

  remove(userId: string, id: string): Promise<void> {
    return this.prisma.$transaction(async (tx) => {
      // Khóa trước khi đếm: ghi thành tích cần khóa dòng này nên phải chờ.
      const own = await tx.$queryRaw<unknown[]>`
        SELECT id FROM segments
        WHERE id = ${id}::uuid AND created_by = ${userId}::uuid FOR UPDATE`;
      if (own.length === 0) throw notFound();
      const others = await tx.segmentEffort.findFirst({
        where: { segmentId: id, userId: { not: userId } },
      });
      if (others) throw inUse();
      await tx.segment.delete({ where: { id } });
    });
  }

  private async insert(segment: {
    id: string;
    userId: string;
    sport: Sport;
    name: string;
    points: SegmentPoint[];
    lengthM: number;
  }): Promise<void> {
    const { id, userId, sport, name, points, lengthM } = segment;
    const start = points[0];
    const end = points[points.length - 1];
    await this.prisma.$transaction(async (tx) => {
      const added = await tx.$executeRaw`
        INSERT INTO segments
          (id, created_by, sport, name, length_m, points, start_point, end_point)
        VALUES (${id}::uuid, ${userId}::uuid, ${sport}::sport, ${name},
          ${lengthM}::float8, ${JSON.stringify(points)}::jsonb,
          ST_SetSRID(ST_MakePoint(${start[1]}::float8, ${start[0]}::float8), 4326)::geography,
          ST_SetSRID(ST_MakePoint(${end[1]}::float8, ${end[0]}::float8), 4326)::geography)
        ON CONFLICT (id) DO NOTHING`;
      if (added === 1) await tx.matchJob.create({ data: { segmentId: id } });
    });
  }
}

const conflict = (code: string, message: string) => () =>
  new ApiError(HttpStatus.CONFLICT, { code, message });

const cannotBuild = {
  segment_out_of_range: conflict(
    'segment_out_of_range',
    'Range crosses a pause or a private zone',
  ),
  segment_length_invalid: conflict(
    'segment_length_invalid',
    'Segment must be 300 m to 20 km long',
  ),
};
const inUse = conflict('segment_in_use', 'Someone else is on the leaderboard');
