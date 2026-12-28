import 'reflect-metadata';
import { createApp } from './app.js';
import { apiEnvSchema, loadEnv } from './common/env.js';

const env = loadEnv(apiEnvSchema);
const app = await createApp(env);
app.enableShutdownHooks();
await app.listen(env.API_PORT);
