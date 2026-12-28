import { Module } from '@nestjs/common';
import { BackgroundTasksModule } from './common/background-tasks';
import { ConfigModule } from './config/config.module';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';

@Module({
  imports: [ConfigModule, DatabaseModule, BackgroundTasksModule, HealthModule],
})
export class AppModule {}
