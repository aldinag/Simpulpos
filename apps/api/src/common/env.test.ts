import { expect, it } from 'vitest';
import { loadEnv } from './env.js';

const valid = {
  DATABASE_URL: 'postgres://a@localhost/x',
  WORKER_DATABASE_URL: 'postgres://b@localhost/x',
  REDIS_URL: 'redis://localhost:6379',
};

it('mengisi default dan mengubah port menjadi angka', () => {
  expect(loadEnv(valid).API_PORT).toBe(3001);
  expect(loadEnv({ ...valid, API_PORT: '4000' }).API_PORT).toBe(4000);
});

it('menyebut variabel yang belum diisi', () => {
  expect(() => loadEnv({ ...valid, DATABASE_URL: undefined })).toThrow(/DATABASE_URL/);
});
