import { Module } from '@nestjs/common';
import { DatabaseModule } from './common/database.js';
import { loadEnv } from './common/env.js';
import { queueModules } from './common/queues.js';
import { ReleaseReservationsProcessor } from './modules/inventory/index.js';

const env = loadEnv();

@Module({
  imports: [DatabaseModule.forRoot(env.WORKER_DATABASE_URL), ...queueModules(env.REDIS_URL)],
  providers: [ReleaseReservationsProcessor],
})
export class WorkerModule {}
