import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const envFile = fileURLToPath(new URL('../../../../.env', import.meta.url));
if (existsSync(envFile)) process.loadEnvFile(envFile);

// Skema dipisah agar API tidak perlu memegang kredensial worker, yang melewati RLS.
export const apiEnvSchema = z.object({
  DATABASE_URL: z.url(),
  REDIS_URL: z.url(),
  API_PORT: z.coerce.number().int().positive().default(3001),
  /** Origin back office. Bila https, cookie login ditandai Secure. */
  CORS_ORIGIN: z.url().default('http://localhost:3000'),
  JWT_SECRET: z.string().min(32),
  /**
   * Jumlah proxy tepercaya di depan API. Harus tepat: terlalu kecil membuat semua klien
   * berbagi satu batas percobaan login, terlalu besar membuat alamat IP bisa dipalsukan.
   */
  TRUST_PROXY_HOPS: z.coerce.number().int().min(0).default(0),
});

export const workerEnvSchema = z.object({
  WORKER_DATABASE_URL: z.url(),
  REDIS_URL: z.url(),
});

export type ApiEnv = z.infer<typeof apiEnvSchema>;

export function loadEnv<T extends z.ZodType>(
  schema: T,
  source: NodeJS.ProcessEnv = process.env,
): z.infer<T> {
  const result = schema.safeParse(source);
  if (!result.success) {
    throw new Error(`Konfigurasi tidak valid:\n${z.prettifyError(result.error)}`);
  }
  return result.data;
}
