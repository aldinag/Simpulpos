import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { ApiModule } from './api.module.js';
import type { ApiEnv } from './common/env.js';
import { ProblemFilter } from './common/http/problem.js';

/** Dipakai main.ts dan uji integrasi, supaya keduanya memakai pengaturan HTTP yang sama. */
export async function createApp(env: ApiEnv, options: { logger?: false } = {}) {
  const app = await NestFactory.create<NestExpressApplication>(ApiModule.register(env), options);
  app.set('trust proxy', env.TRUST_PROXY_HOPS);
  app.disable('x-powered-by');
  app.setGlobalPrefix('api/v1');
  app.useGlobalFilters(new ProblemFilter());
  app.enableCors({
    origin: env.CORS_ORIGIN,
    credentials: true,
    exposedHeaders: ['Retry-After'],
  });
  return app;
}
