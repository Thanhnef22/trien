import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { MatchWorker } from './match-worker';
import { SegmentsController } from './segments.controller';
import { SegmentsService } from './segments.service';

@Module({
  imports: [AuthModule],
  controllers: [SegmentsController],
  providers: [SegmentsService, MatchWorker],
  exports: [MatchWorker],
})
export class SegmentsModule {}
