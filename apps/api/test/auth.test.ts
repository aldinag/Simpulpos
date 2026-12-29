import 'reflect-metadata';
import { randomUUID } from 'node:crypto';
import type { AddressInfo } from 'node:net';
import type { NestExpressApplication } from '@nestjs/platform-express';
import type { Schemas } from '@simpul/contracts';
import { afterAll, beforeAll, beforeEach, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { createTenant, resetPassword } from '../src/cli/tenant.js';
import { AccessTokens } from '../src/common/crypto/access-token.js';
import { Database, DatabaseUnavailableError } from '../src/common/database.js';
import { apiEnvSchema, loadEnv } from '../src/common/env.js';
import { RedisClient } from '../src/common/redis.js';
import { SYSTEM_ROLES } from '../src/modules/auth/index.js';

const ORIGIN = 'http://localhost:3000';
const DEMO = '10000000-0000-0000-0000-000000000001';

// Satu proxy tepercaya, supaya tiap uji bisa memakai alamat IP sendiri.
const env = { ...loadEnv(apiEnvSchema), CORS_ORIGIN: ORIGIN, TRUST_PROXY_HOPS: 1 };
let app: NestExpressApplication;
let db: Database;
let base: string;
let ip: string;
let tenant: { tenantId: string; password: string; email: string };

beforeAll(async () => {
  app = await createApp(env, { logger: false });
  await app.listen(0, '127.0.0.1');
  base = `http://127.0.0.1:${(app.getHttpServer().address() as AddressInfo).port}/api/v1`;
  db = app.get(Database);
});
afterAll(() => app.close());

/** /64 yang berbeda setiap kali. Diawali `a` karena PostgreSQL membuang nol di depan. */
const randomIp = () => {
  const bytes = randomUUID().replaceAll('-', '');
  return `2001:db8:a${bytes.slice(0, 3)}:a${bytes.slice(3, 6)}::1`;
};

beforeEach(async () => {
  ip = randomIp();
  // Bisnis baru per uji: tidak bergantung urutan dan sekaligus menguji CLI-nya.
  const email = `owner-${randomUUID()}@uji.test`;
  const created = await createTenant(db, {
    name: 'Uji',
    businessType: 'retail',
    outletCode: 'A',
    outletName: 'Outlet A',
    ownerName: 'Owner Uji',
    ownerEmail: email,
  });
  tenant = { ...created, email };
});

interface Options {
  token?: string;
  cookie?: string;
  origin?: string;
  body?: unknown;
  from?: string;
}

const call = (method: string, path: string, o: Options = {}) =>
  fetch(base + path, {
    method,
    headers: {
      'x-forwarded-for': o.from ?? ip,
      ...(o.body ? { 'content-type': 'application/json' } : {}),
      ...(o.token ? { authorization: `Bearer ${o.token}` } : {}),
      ...(o.cookie ? { cookie: o.cookie } : {}),
      ...(o.origin ? { origin: o.origin } : {}),
    },
    body: o.body ? JSON.stringify(o.body) : undefined,
  });

const cookieOf = (res: Response) => res.headers.get('set-cookie')?.split(';')[0];
const codeOf = async (res: Response) => ((await res.json()) as { code: string }).code;
const attempt = (email: string, password: string, from?: string) =>
  call('POST', '/auth/login', { body: { email, password }, from });

async function login(email = tenant.email, password = tenant.password) {
  const res = await attempt(email, password);
  expect(res.status).toBe(200);
  const { access_token: token } = (await res.json()) as Schemas['AccessToken'];
  return { token, cookie: cookieOf(res)!, res };
}

const refresh = (cookie: string, origin: string | undefined = ORIGIN) =>
  call('POST', '/auth/refresh', { cookie, origin });

const sql = (text: string, params: unknown[] = []) =>
  db.withTenant(tenant.tenantId, (tx) => tx.query(text, params));

it('login mengembalikan token dan cookie yang tidak bisa dibaca JavaScript', async () => {
  const { token, res } = await login(tenant.email.toUpperCase());
  const cookie = res.headers.get('set-cookie')!;
  expect(cookie).toMatch(/HttpOnly/);
  expect(cookie).toMatch(/SameSite=Strict/);
  expect(cookie).toMatch(/Path=\/api\/v1\/auth/);
  expect(cookie).not.toMatch(/Secure/); // http://localhost
  expect(res.headers.get('cache-control')).toBe('no-store');

  const me = (await (await call('GET', '/me', { token })).json()) as Schemas['Me'];
  expect(me).toMatchObject({
    user: { full_name: 'Owner Uji', email: tenant.email },
    tenant: { id: tenant.tenantId, name: 'Uji' },
    outlets: [{ code: 'A' }],
    grants: [{ outlet_id: null, permissions: ['*'] }],
  });
});

it('password salah dan email tak dikenal dijawab sama persis', async () => {
  const seen: unknown[] = [];
  for (const email of [tenant.email, `tidak-ada-${randomUUID()}@uji.test`]) {
    const start = performance.now();
    const res = await attempt(email, 'salah');
    expect(performance.now() - start).toBeGreaterThan(390);
    expect(cookieOf(res)).toBeUndefined();
    seen.push({ status: res.status, ...((await res.json()) as object), request_id: '' });
  }
  expect(seen[0]).toMatchObject({ status: 401, code: 'INVALID_CREDENTIALS' });
  expect(seen[1]).toEqual(seen[0]);
});

it('user nonaktif dan bisnis yang ditangguhkan tidak bisa login atau memakai token lama', async () => {
  for (const change of [
    "UPDATE users SET status = 'disabled'",
    "UPDATE tenants SET status = 'suspended'",
  ]) {
    await sql("UPDATE users SET status = 'active'");
    await sql("UPDATE tenants SET status = 'active'");
    const { token, cookie } = await login();
    await sql(change);
    expect((await call('GET', '/me', { token })).status).toBe(401);
    expect((await refresh(cookie)).status).toBe(401);
    expect((await attempt(tenant.email, tenant.password)).status).toBe(401);
  }
});

it('mengunci email setelah 10 kali gagal, dari IP mana pun, termasuk percobaan paralel', async () => {
  const tries = await Promise.all(
    Array.from({ length: 12 }, () => attempt(tenant.email, 'salah', randomIp())),
  );
  const statuses = tries.map((r) => r.status);
  expect(statuses.filter((s) => s === 401)).toHaveLength(10);
  expect(statuses.filter((s) => s === 429)).toHaveLength(2);

  const blocked = await attempt(tenant.email, tenant.password);
  expect(blocked.status).toBe(429);
  expect(Number(blocked.headers.get('retry-after'))).toBeGreaterThan(0);
});

it('membatasi per IP hanya untuk login yang gagal', async () => {
  for (let i = 0; i < 12; i++) await login();
  await Promise.all(Array.from({ length: 10 }, () => attempt(`${randomUUID()}@uji.test`, 'salah')));
  expect((await attempt(tenant.email, tenant.password)).status).toBe(429);
  expect((await attempt(tenant.email, tenant.password, randomIp())).status).toBe(200);
});

it('refresh memutar token, dan token lama yang dipakai ulang mencabut sesi', async () => {
  const first = await login();
  const second = await refresh(first.cookie);
  expect(second.status).toBe(200);
  const newCookie = cookieOf(second)!;
  expect(newCookie).not.toBe(first.cookie);

  await sql("UPDATE auth_sessions SET rotated_at = now() - interval '11 seconds'");
  expect((await refresh(first.cookie)).status).toBe(401);
  expect((await refresh(newCookie)).status).toBe(401);
  expect((await call('GET', '/me', { token: first.token })).status).toBe(401);
  const { rows } = await sql("SELECT 1 FROM audit_logs WHERE action = 'auth.refresh_reused'");
  expect(rows).toHaveLength(1);
});

it('token yang sudah dua kali diganti juga dikenali sebagai pemakaian ulang', async () => {
  const { cookie } = await login();
  const second = cookieOf(await refresh(cookie))!;
  const third = cookieOf(await refresh(second))!;
  expect((await refresh(cookie)).status).toBe(401);
  expect((await refresh(third)).status).toBe(401);
});

it('dua tab yang me-refresh bersamaan sama-sama berhasil', async () => {
  const { cookie } = await login();
  const results = await Promise.all([refresh(cookie), refresh(cookie)]);
  expect(results.map((r) => r.status)).toEqual([200, 200]);
  const [first, second] = results.map(cookieOf);
  expect(first).toBeTruthy();
  expect(second).toBe(first);
  expect((await refresh(first!)).status).toBe(200);
});

it('jawaban refresh yang hilang bisa diulang dan tetap berlaku setelah masa jeda', async () => {
  const { cookie } = await login();
  await refresh(cookie); // jawabannya tidak sampai: browser tetap memegang cookie lama
  const retried = cookieOf(await refresh(cookie))!;
  await sql("UPDATE auth_sessions SET rotated_at = rotated_at - interval '11 seconds'");
  expect((await refresh(retried)).status).toBe(200);
});

it('masa jeda hanya untuk token tepat sebelumnya, bukan token dua putaran lalu', async () => {
  const { cookie: first } = await login();
  const second = cookieOf(await refresh(first))!;
  const third = cookieOf(await refresh(second))!;
  expect(new Set([first, second, third]).size).toBe(3);
  expect(cookieOf(await refresh(second))).toBe(third);
  expect((await refresh(first)).status).toBe(401);
  expect((await refresh(third)).status).toBe(401);
});

it('email berisi karakter kontrol ditolak sebagai data tidak valid', async () => {
  expect((await attempt('a\u0000b@uji.test', 'x')).status).toBe(400);
});

it('refresh menolak origin lain, tanpa origin, tanpa cookie, dan sesi kedaluwarsa', async () => {
  const { cookie } = await login();
  expect((await refresh(cookie, 'https://jahat.test')).status).toBe(403);
  expect((await call('POST', '/auth/refresh', { cookie })).status).toBe(403);
  expect((await call('POST', '/auth/refresh', { origin: ORIGIN })).status).toBe(401);
  await sql("UPDATE auth_sessions SET expires_at = now() - interval '1 second'");
  expect((await refresh(cookie)).status).toBe(401);
});

it('logout mencabut token dan cookie seketika', async () => {
  const { token, cookie } = await login();
  const res = await call('POST', '/auth/logout', { token });
  expect(res.status).toBe(204);
  expect(res.headers.get('set-cookie')).toMatch(/simpul_refresh=;.*Expires=Thu, 01 Jan 1970/);
  expect((await call('GET', '/me', { token })).status).toBe(401);
  expect((await refresh(cookie)).status).toBe(401);
});

it('token kedaluwarsa dibedakan dari token yang tidak sah', async () => {
  const tokens = new AccessTokens(env.JWT_SECRET);
  const claims = { sub: randomUUID(), tid: tenant.tenantId, sid: randomUUID() };
  const expired = await tokens.sign(claims, -1);
  expect(await codeOf(await call('GET', '/me', { token: expired }))).toBe('TOKEN_EXPIRED');
  const noSession = await tokens.sign(claims, 60);
  expect(await codeOf(await call('GET', '/me', { token: noSession }))).toBe('UNAUTHENTICATED');
  expect(await codeOf(await call('GET', '/me', { token: 'x.y.z' }))).toBe('UNAUTHENTICATED');
});

it('hanya endpoint yang terdaftar publik yang bisa diakses tanpa token', async () => {
  const publicRoutes = [
    'POST /auth/login',
    'POST /auth/refresh',
    'POST /devices/register',
    'GET /health/live',
    'GET /health/ready',
  ];
  interface Layer {
    route?: { path: string; methods: Record<string, boolean> };
  }
  const { stack } = app.getHttpAdapter().getInstance().router as { stack: Layer[] };
  const routes = stack.flatMap(({ route }) =>
    route
      ? Object.keys(route.methods).map(
          (m) => `${m.toUpperCase()} ${route.path.replace('/api/v1', '')}`,
        )
      : [],
  );
  expect(routes).toEqual(
    expect.arrayContaining([
      ...publicRoutes,
      'GET /me',
      'GET /devices',
      'GET /devices/me/cashiers',
      'POST /auth/pin-login',
      'PUT /users/:id/pin',
    ]),
  );
  for (const route of routes.filter((r) => !publicRoutes.includes(r))) {
    const [method, path] = route.split(' ') as [string, string];
    expect((await call(method, path)).status, route).toBe(401);
  }
});

it('reset password mengganti password dan mengeluarkan sesi lama', async () => {
  const { token } = await login();
  const { password } = await resetPassword(db, tenant.email);
  expect((await call('GET', '/me', { token })).status).toBe(401);
  expect((await attempt(tenant.email, tenant.password)).status).toBe(401);
  await login(tenant.email, password);
});

it('audit mencatat login tanpa password maupun token', async () => {
  await attempt(tenant.email, 'password-salah-ini');
  const { token, cookie } = await login();
  const { rows } = await sql('SELECT * FROM audit_logs ORDER BY id');
  expect(rows.map((r) => r.action)).toEqual(['auth.login_failed', 'auth.login']);
  expect(rows[1].ip_address).toBe(ip);
  const dump = JSON.stringify(rows);
  for (const secret of ['password-salah-ini', tenant.password, token, cookie]) {
    expect(dump).not.toContain(secret);
  }
});

it('peran di seed sama dengan peran bawaan bisnis baru', async () => {
  const { rows } = await db.withTenant(DEMO, (tx) =>
    tx.query('SELECT code, name, permissions FROM roles'),
  );
  expect(rows).toEqual(expect.arrayContaining(SYSTEM_ROLES.map((role) => ({ ...role }))));
  expect(rows).toHaveLength(SYSTEM_ROLES.length);
});

it('menolak login dengan 503 saat Redis tidak bisa dihubungi', async () => {
  app.get(RedisClient).client.disconnect();
  const res = await attempt(tenant.email, tenant.password);
  expect(res.status).toBe(503);
  await app.get(RedisClient).client.connect();
});

it('koneksi database yang putus di tengah transaksi tidak mematikan proses', async () => {
  // Tanpa penanganan, error ini tidak tertangkap dan vitest menggagalkan seluruh proses uji.
  const kill = 'SELECT pg_terminate_backend(pg_backend_pid())';
  await expect(db.withTenant(tenant.tenantId, (tx) => tx.query(kill))).rejects.toThrow(
    DatabaseUnavailableError,
  );
  await expect(
    db.withTenant(tenant.tenantId, async (tx) => {
      const { rows } = await tx.query('SELECT pg_backend_pid() AS pid');
      await db.query('SELECT pg_terminate_backend($1)', [rows[0].pid]);
      await new Promise((resolve) => setTimeout(resolve, 200)); // putus saat transaksi diam
      await tx.query('SELECT 1');
    }),
  ).rejects.toThrow(DatabaseUnavailableError);
  expect((await login()).token).toBeTruthy();
});
