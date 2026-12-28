import pg from 'pg';
import { afterAll, beforeAll, expect, it } from 'vitest';
import { Database } from '../src/common/database.js';
import { apiEnvSchema, loadEnv } from '../src/common/env.js';

// Butuh database yang sudah dimigrasi dan diisi seed.
const TENANT = '10000000-0000-0000-0000-000000000001';
const OTHER = '10000000-0000-0000-0000-0000000000ff';
const count = 'SELECT count(*)::int AS n FROM products';

let db: Database;
beforeAll(() => {
  // Satu koneksi saja, supaya kebocoran tenant antar transaksi pasti terlihat.
  db = new Database(new pg.Pool({ connectionString: loadEnv(apiEnvSchema).DATABASE_URL, max: 1 }));
});
afterAll(() => db.onModuleDestroy());

it('hanya melihat data tenant sendiri', async () => {
  expect((await db.withTenant(TENANT, (tx) => tx.query(count))).rows[0].n).toBeGreaterThan(0);
  expect((await db.withTenant(OTHER, (tx) => tx.query(count))).rows[0].n).toBe(0);
});

it('tidak membawa konteks tenant keluar dari transaksi', async () => {
  await db.withTenant(TENANT, (tx) => tx.query(count));
  expect((await db.query<{ n: number }>(count)).rows[0]?.n).toBe(0);
});

it('membatalkan perubahan saat terjadi error', async () => {
  await expect(
    db.withTenant(TENANT, async (tx) => {
      await tx.query("UPDATE products SET name = 'rusak'");
      throw new Error('gagal');
    }),
  ).rejects.toThrow('gagal');
  const { rows } = await db.withTenant(TENANT, (tx) => tx.query(`${count} WHERE name = 'rusak'`));
  expect(rows[0].n).toBe(0);
});
