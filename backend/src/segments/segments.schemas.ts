import { z } from 'zod';
import { idSchema } from '../common/record';

const metres = z.number().min(0).max(100_000_000);

export const createSegmentSchema = z.object({
  id: idSchema,
  activityId: idSchema,
  name: z
    .string()
    .trim()
    .min(1)
    .max(60)
    .regex(/^\P{Cc}*$/u),
  fromM: metres,
  toM: metres,
});
export type CreateSegmentInput = z.infer<typeof createSegmentSchema>;

/** Làm tròn còn khoảng 1 km, để vị trí chính xác không được dùng tới. */
const degrees = (limit: number) =>
  z.coerce
    .number<string>()
    .min(-limit)
    .max(limit)
    .transform((value) => Math.round(value * 100) / 100);

export const nearSchema = z.object({
  near: z
    .string()
    .regex(/^-?\d+(\.\d+)?,-?\d+(\.\d+)?$/)
    .transform((text) => text.split(','))
    .pipe(z.tuple([degrees(90), degrees(180)])),
});
export type NearQuery = z.infer<typeof nearSchema>;
