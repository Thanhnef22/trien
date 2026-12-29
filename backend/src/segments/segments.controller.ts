import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { ThrottlerGuard } from '@nestjs/throttler';
import { AccessGuard, CurrentUser } from '../auth/access.guard';
import { idSchema } from '../common/record';
import type { User } from '../generated/prisma/client';
import type { MyRecord } from './leaderboard';
import {
  type CreateSegmentInput,
  createSegmentSchema,
  type NearQuery,
  nearSchema,
} from './segments.schemas';
import {
  type NearbySegment,
  type SegmentDetail,
  SegmentsService,
} from './segments.service';

@ApiTags('segments')
@ApiBearerAuth()
@Controller('segments')
@UseGuards(AccessGuard)
export class SegmentsController {
  constructor(private readonly segments: SegmentsService) {}

  @Post()
  @UseGuards(ThrottlerGuard)
  create(
    @CurrentUser() user: User,
    @Body({ schema: createSegmentSchema }) input: CreateSegmentInput,
  ): Promise<SegmentDetail> {
    return this.segments.create(user.id, input);
  }

  @Get()
  async near(
    @Query({ schema: nearSchema }) { near }: NearQuery,
  ): Promise<{ segments: NearbySegment[] }> {
    return { segments: await this.segments.near(near) };
  }

  /** Đứng trước `:id`, nếu không "records" bị hiểu là một id. */
  @Get('records')
  async records(@CurrentUser() user: User): Promise<{ records: MyRecord[] }> {
    return { records: await this.segments.records(user.id) };
  }

  @Get(':id')
  read(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
  ): Promise<SegmentDetail> {
    return this.segments.read(user.id, id);
  }

  @Delete(':id')
  @HttpCode(204)
  remove(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
  ): Promise<void> {
    return this.segments.remove(user.id, id);
  }
}
