import { expect, it } from 'vitest';
import { apiEnvSchema, loadEnv, workerEnvSchema } from './env.js';

const valid = {
  DATABASE_URL: 'postgres://a@localhost/x',
  REDIS_URL: 'redis://localhost:6379',
  JWT_SECRET: 'x'.repeat(32),
};

it('mengisi default dan mengubah port menjadi angka', () => {
  expect(loadEnv(apiEnvSchema, valid).API_PORT).toBe(3001);
  expect(loadEnv(apiEnvSchema, { ...valid, API_PORT: '4000' }).API_PORT).toBe(4000);
});

it('menyebut variabel yang belum diisi', () => {
  expect(() => loadEnv(apiEnvSchema, { ...valid, DATABASE_URL: undefined })).toThrow(
    /DATABASE_URL/,
  );
  expect(() => loadEnv(workerEnvSchema, valid)).toThrow(/WORKER_DATABASE_URL/);
});

it('tidak menampilkan isi secret yang ditolak', () => {
  expect(() => loadEnv(apiEnvSchema, { ...valid, JWT_SECRET: 'terlalu-pendek' })).toThrow(
    expect.objectContaining({ message: expect.not.stringContaining('terlalu-pendek') }),
  );
});
