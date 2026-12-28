import { type DynamicModule } from '@nestjs/common';
import { DatabaseModule } from './common/database.js';
import type { ApiEnv } from './common/env.js';
import { queueModules } from './common/queues.js';
import { RedisModule } from './common/redis.js';
import { AuthModule } from './modules/auth/index.js';
import { HealthController } from './modules/health/index.js';

export class ApiModule {
  static register(env: ApiEnv): DynamicModule {
    return {
      module: ApiModule,
      imports: [
        DatabaseModule.forRoot(env.DATABASE_URL),
        RedisModule.forRoot(env.REDIS_URL),
        ...queueModules(env.REDIS_URL),
        AuthModule.register({ jwtSecret: env.JWT_SECRET, webOrigin: env.CORS_ORIGIN }),
      ],
      controllers: [HealthController],
    };
  }
}
