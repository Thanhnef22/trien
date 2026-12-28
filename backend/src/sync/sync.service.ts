import { Injectable } from '@nestjs/common';
import { z } from 'zod';
import { type ActivityRecord, toActivityRecord } from '../activities/activity';
import { PrismaService } from '../database/prisma.service';

const MAX_PAGE = 500;

export const syncQuerySchema = z.object({
  since: z.coerce.number().int().min(0).default(0),
  limit: z.coerce.number().int().min(1).max(MAX_PAGE).default(MAX_PAGE),
});
export type SyncQuery = z.infer<typeof syncQuerySchema>;

export interface SyncPage {
  activities: ActivityRecord[];
  /** Mốc gửi lên ở lần hỏi sau. */
  revision: number;
  hasMore: boolean;
}

@Injectable()
export class SyncService {
  constructor(private readonly prisma: PrismaService) {}

  async read(userId: string, { since, limit }: SyncQuery): Promise<SyncPage> {
    // Lấy dư một bản ghi để biết còn trang sau hay không.
    const rows = await this.prisma.activity.findMany({
      where: { userId, revision: { gt: since } },
      orderBy: { revision: 'asc' },
      take: limit + 1,
    });
    const activities = rows.slice(0, limit).map(toActivityRecord);
    return {
      activities,
      revision: activities.at(-1)?.revision ?? since,
      hasMore: rows.length > limit,
    };
  }
}
