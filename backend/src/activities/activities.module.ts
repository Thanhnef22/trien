import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { SegmentsModule } from '../segments/segments.module';
import { SyncModule } from '../sync/sync.module';
import { ActivitiesController } from './activities.controller';
import { ActivitiesService } from './activities.service';

@Module({
  imports: [AuthModule, SyncModule, SegmentsModule],
  controllers: [ActivitiesController],
  providers: [ActivitiesService],
})
export class ActivitiesModule {}
