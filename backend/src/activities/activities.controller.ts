import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Patch,
  Put,
  Res,
  StreamableFile,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import { AccessGuard, CurrentUser } from '../auth/access.guard';
import { idSchema } from '../common/record';
import type { User } from '../generated/prisma/client';
import { ActivitiesService } from './activities.service';
import {
  type ActivityEfforts,
  type ActivityRecord,
  type EditActivityInput,
  editActivitySchema,
  type SaveActivityInput,
  saveActivitySchema,
} from './activity';

@ApiTags('activities')
@ApiBearerAuth()
@Controller('activities/:id')
@UseGuards(AccessGuard)
export class ActivitiesController {
  constructor(private readonly activities: ActivitiesService) {}

  @Put()
  save(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
    @Body({ schema: saveActivitySchema }) input: SaveActivityInput,
  ): Promise<ActivityRecord> {
    return this.activities.save(user.id, id, input);
  }

  @Patch()
  edit(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
    @Body({ schema: editActivitySchema }) input: EditActivityInput,
  ): Promise<ActivityRecord> {
    return this.activities.edit(user.id, id, input);
  }

  @Delete()
  @HttpCode(204)
  remove(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
  ): Promise<void> {
    return this.activities.remove(user.id, id);
  }

  @Get('efforts')
  efforts(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
  ): Promise<ActivityEfforts> {
    return this.activities.efforts(user.id, id);
  }

  @Get('track')
  async track(
    @CurrentUser() user: User,
    @Param('id', { schema: idSchema }) id: string,
    @Res({ passthrough: true }) response: Response,
  ): Promise<StreamableFile> {
    const data = await this.activities.track(user.id, id);
    // Đặt sau khi tìm thấy: phản hồi lỗi không được nén.
    response.setHeader('content-encoding', 'gzip');
    return new StreamableFile(data, { type: 'application/json' });
  }
}
