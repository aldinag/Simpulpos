import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { ApiModule } from './api.module.js';
import { loadEnv } from './common/env.js';
import { ProblemFilter } from './common/http/problem.js';

const env = loadEnv();
const app = await NestFactory.create(ApiModule);
app.setGlobalPrefix('api/v1');
app.useGlobalFilters(new ProblemFilter());
app.enableCors({ origin: env.CORS_ORIGIN, credentials: true });
app.enableShutdownHooks();
await app.listen(env.API_PORT);
