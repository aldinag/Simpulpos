import { Module } from '@nestjs/common';
import { DatabaseModule } from './common/database.js';
import { loadEnv } from './common/env.js';
import { queueModules } from './common/queues.js';
import { HealthController } from './modules/health/index.js';

const env = loadEnv();

@Module({
  imports: [DatabaseModule.forRoot(env.DATABASE_URL), ...queueModules(env.REDIS_URL)],
  controllers: [HealthController],
})
export class ApiModule {}
