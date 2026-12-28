import { HttpStatus } from '@nestjs/common';
import { z } from 'zod';
import { ApiError } from '../common/api-error';
import { type Activity, Sport } from '../generated/prisma/client';
import { trackSchema } from '../track/track-data';

/** Tên lấy từ tệp GPX có thể chứa ký tự xuống dòng: đổi thành dấu cách. */
const nameSchema = z
  .string()
  .transform((name) => name.replace(/\p{Cc}+/gu, ' ').trim())
  .pipe(z.string().min(1).max(300));

export const saveActivitySchema = z
  .object({
    sport: z.enum(Sport),
    name: nameSchema,
    ascentM: z.number().min(0).max(1_000_000),
    imported: z.boolean(),
    ranked: z.boolean(),
  })
  .and(trackSchema)
  .refine(({ imported, ranked }) => !(imported && ranked), {
    path: ['ranked'],
  });
export type SaveActivityInput = z.infer<typeof saveActivitySchema>;

export const editActivitySchema = z
  .object({ name: nameSchema.optional(), ranked: z.boolean().optional() })
  .refine(({ name, ranked }) => name !== undefined || ranked !== undefined);
export type EditActivityInput = z.infer<typeof editActivitySchema>;

export interface ActivityRecord {
  id: string;
  sport: Sport;
  name: string;
  startedAt: string;
  endedAt: string;
  distanceM: number;
  ascentM: number;
  movingMs: number;
  imported: boolean;
  ranked: boolean;
  revision: number;
  deletedAt: string | null;
}

export const toActivityRecord = (row: Activity): ActivityRecord => ({
  id: row.id,
  sport: row.sport,
  name: row.name,
  startedAt: row.startedAt.toISOString(),
  endedAt: row.endedAt.toISOString(),
  distanceM: row.distanceM,
  ascentM: row.ascentM,
  movingMs: row.movingMs,
  imported: row.imported,
  ranked: row.ranked,
  revision: Number(row.revision),
  deletedAt: row.deletedAt?.toISOString() ?? null,
});

/** `off`: chưa bật xếp hạng; `failed`: máy chủ đã thử lại nhiều lần mà không được. */
export interface ActivityEfforts {
  status: 'off' | 'pending' | 'done' | 'failed';
  efforts: {
    segmentId: string;
    segmentName: string;
    elapsedS: number;
    startedAt: string;
  }[];
}

const conflict = (code: string, message: string) => (row: Activity) =>
  new ApiError(HttpStatus.CONFLICT, {
    code,
    message,
    current: toActivityRecord(row),
  });

export const recordDeleted = conflict(
  'record_deleted',
  'Record has been deleted',
);
export const importedNotRankable = conflict(
  'imported_not_rankable',
  'Imported activities cannot be ranked',
);
