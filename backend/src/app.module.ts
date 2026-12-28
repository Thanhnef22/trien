import { Module } from '@nestjs/common';
import { ActivitiesModule } from './activities/activities.module';
import { AuthModule } from './auth/auth.module';
import { BackgroundTasksModule } from './common/background-tasks';
import { ConfigModule } from './config/config.module';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';
import { MaintenanceModule } from './maintenance/maintenance.module';
import { SegmentsModule } from './segments/segments.module';
import { SyncModule } from './sync/sync.module';
import { UsersModule } from './users/users.module';

@Module({
  imports: [
    ConfigModule,
    DatabaseModule,
    BackgroundTasksModule,
    HealthModule,
    AuthModule,
    UsersModule,
    SyncModule,
    ActivitiesModule,
    SegmentsModule,
    MaintenanceModule,
  ],
})
export class AppModule {}
