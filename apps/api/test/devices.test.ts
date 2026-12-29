import 'reflect-metadata';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import type { AddressInfo } from 'node:net';
import { setTimeout as sleep } from 'node:timers/promises';
import type { NestExpressApplication } from '@nestjs/platform-express';
import type { Schemas } from '@simpul/contracts';
import { decodeJwt } from 'jose';
import { afterAll, beforeAll, beforeEach, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { createTenant } from '../src/cli/tenant.js';
import { hashSecret, verifySecret } from '../src/common/crypto/secret-hash.js';
import { Database } from '../src/common/database.js';
import { apiEnvSchema, loadEnv } from '../src/common/env.js';
import { RedisClient } from '../src/common/redis.js';

const DEMO = '10000000-0000-0000-0000-000000000001';
const PIN = '4821';

const env = { ...loadEnv(apiEnvSchema), TRUST_PROXY_HOPS: 1 };
let app: NestExpressApplication;
let db: Database;
let base: string;
let ip: string;
let t: Tenant;

interface Tenant {
  id: string;
  token: string;
  ownerId: string;
  outletA: string;
  outletB: string;
}

const version = expect.stringMatching(/^[0-9a-f]{32}$/);

const randomIp = () => {
  const hex = randomUUID().replaceAll('-', '');
  // Tiap kelompok diawali `a`: PostgreSQL membuang nol di depan.
  return `2001:db8:a${hex.slice(0, 3)}:a${hex.slice(3, 6)}::1`;
};

beforeAll(async () => {
  app = await createApp(env, { logger: false });
  await app.listen(0, '127.0.0.1');
  base = `http://127.0.0.1:${(app.getHttpServer().address() as AddressInfo).port}/api/v1`;
  db = app.get(Database);
});
afterAll(() => app.close());
beforeEach(async () => {
  ip = randomIp();
  t = await newTenant();
});

const call = (method: string, path: string, token?: string, body?: unknown, from = ip) =>
  fetch(base + path, {
    method,
    headers: {
      'x-forwarded-for': from,
      ...(body ? { 'content-type': 'application/json' } : {}),
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });

const sql = (text: string, params: unknown[] = [], tenantId = t.id) =>
  db.withTenant(tenantId, (tx) => tx.query(text, params));

async function json<T>(res: Response, status = 200): Promise<T> {
  expect(res.status).toBe(status);
  return (await res.json()) as T;
}

async function expectProblem(res: Response, status: number, code: string) {
  expect(res.status).toBe(status);
  expect(await res.json()).toMatchObject({ status, code });
}

async function login(email: string, password: string) {
  const res = await call('POST', '/auth/login', undefined, { email, password });
  return (await json<Schemas['AccessToken']>(res)).access_token;
}

async function newTenant(): Promise<Tenant> {
  const email = `owner-${randomUUID()}@uji.test`;
  const { tenantId: id, password } = await createTenant(db, {
    name: 'Uji',
    businessType: 'retail',
    outletCode: 'A',
    outletName: 'Outlet A',
    ownerName: 'Owner Uji',
    ownerEmail: email,
  });
  const a = await sql('SELECT id FROM outlets', [], id);
  const b = await sql(
    "INSERT INTO outlets (code, name) VALUES ('B', 'Outlet B') RETURNING id",
    [],
    id,
  );
  const owner = await sql('SELECT id FROM users', [], id);
  return {
    id,
    token: await login(email, password),
    ownerId: owner.rows[0].id,
    outletA: a.rows[0].id,
    outletB: b.rows[0].id,
  };
}

/** User dengan izin tertentu di satu outlet, atau di semua outlet bila null. */
async function addUser(name: string, permissions: string[], outletId: string | null) {
  const user = await sql('INSERT INTO users (full_name) VALUES ($1) RETURNING id', [name]);
  const id = user.rows[0].id as string;
  await grant(id, permissions, outletId);
  return id;
}

async function grant(userId: string, permissions: string[], outletId: string | null) {
  await sql(
    `WITH r AS (INSERT INTO roles (code, name, permissions) VALUES ($1, 'Uji', $2) RETURNING id)
     INSERT INTO user_roles (user_id, role_id, outlet_id) SELECT $3, id, $4 FROM r`,
    [randomUUID(), permissions, userId, outletId],
  );
}

/** Token back office untuk staf dengan izin tertentu. */
async function webToken(permissions: string[], outletId: string | null) {
  const id = await addUser('Staf', permissions, outletId);
  const email = `staf-${randomUUID()}@uji.test`;
  await sql('UPDATE users SET email = $2, password_hash = $3 WHERE id = $1', [
    id,
    email,
    await hashSecret('rahasia-uji'),
  ]);
  return login(email, 'rahasia-uji');
}

const createCode = (outletId = t.outletA, token = t.token, name = 'Tablet') =>
  call('POST', '/devices/pairing-codes', token, { outlet_id: outletId, device_name: name });
const register = (code: string, from?: string) =>
  call(
    'POST',
    '/devices/register',
    undefined,
    { code, platform: 'android', app_version: '1.0.0' },
    from,
  );
const newCode = async (outletId?: string, token?: string) =>
  (await json<Schemas['PairingCode']>(await createCode(outletId, token), 201)).code;
const pair = async (outletId?: string, token?: string) =>
  json<Schemas['RegisteredDevice']>(await register(await newCode(outletId, token)), 201);

const setPin = (userId: string, pin = PIN, token = t.token) =>
  call('PUT', `/users/${userId}/pin`, token, { pin });
async function addCashier(name = 'Kasir', outletId: string | null = t.outletA) {
  const id = await addUser(name, ['pos.sell', 'pos.hold'], outletId);
  expect((await setPin(id)).status).toBe(204);
  return id;
}
const pinLogin = (deviceToken: string, userId: string, pin = PIN) =>
  call('POST', '/auth/pin-login', deviceToken, { user_id: userId, pin });
const cashierLogin = async (deviceToken: string, userId: string) =>
  json<Schemas['CashierSession']>(await pinLogin(deviceToken, userId));
const cashiersOf = (deviceToken: string) => call('GET', '/devices/me/cashiers', deviceToken);
const me = (token: string) => call('GET', '/me', token);

// ---------------------------------------------------------------- pairing

it('kode pairing menghubungkan tablet dan perangkatnya muncul di daftar', async () => {
  const res = await createCode(t.outletA, t.token, '  Tablet Depan ');
  expect(res.headers.get('cache-control')).toBe('no-store');
  const { code, expires_at } = await json<Schemas['PairingCode']>(res, 201);
  expect(code).toMatch(/^[34679A-Z]{8}$/);
  const minutes = (Date.parse(expires_at) - Date.now()) / 60_000;
  expect(minutes).toBeGreaterThan(9.8);
  expect(minutes).toBeLessThan(10.2);

  const typed = ` ${code.slice(0, 4).toLowerCase()} - ${code.slice(4)}`;
  const registered = await json<Schemas['RegisteredDevice']>(await register(typed), 201);
  expect(registered).toEqual({
    device_token: expect.stringMatching(new RegExp(`^${t.id}\\.${registered.device.id}\\.`)),
    device: { id: registered.device.id, name: 'Tablet Depan', receipt_prefix: 'A' },
    outlet: { id: t.outletA, code: 'A', name: 'Outlet A' },
    tenant: { id: t.id, name: 'Uji' },
  });

  const list = await json<Schemas['DeviceList']>(await call('GET', '/devices', t.token));
  expect(list.data).toEqual([
    {
      id: registered.device.id,
      name: 'Tablet Depan',
      outlet: { id: t.outletA, code: 'A', name: 'Outlet A' },
      platform: 'android',
      app_version: '1.0.0',
      receipt_prefix: 'A',
      status: 'active',
      last_seen_at: expect.stringMatching(/Z$/),
      created_at: expect.stringMatching(/Z$/),
    },
  ]);
});

it('kode yang dipakai dua tablet bersamaan hanya berhasil sekali', async () => {
  const code = await newCode();
  const results = await Promise.all(Array.from({ length: 6 }, () => register(code)));
  expect(results.map((r) => r.status).sort()).toEqual([201, 400, 400, 400, 400, 400]);
  expect((await sql('SELECT 1 FROM devices')).rowCount).toBe(1);
});

it('kode salah, terpakai, kedaluwarsa, dan tidak bisa dipakai lagi dijawab sama persis', async () => {
  const used = await newCode();
  await json(await register(used), 201);
  const expired = await newCode();
  await sql(
    "UPDATE device_pairing_codes SET expires_at = now() - interval '1 second' WHERE used_at IS NULL",
  );
  const archived = await newCode(t.outletB);
  await sql('UPDATE outlets SET archived_at = now() WHERE id = $1', [t.outletB]);

  const seen: object[] = [];
  for (const code of ['AAAAAAAA', '', used, expired, archived]) {
    const res = await register(code);
    seen.push({ ...(await json<object>(res, 400)), request_id: '' });
  }
  expect(seen[0]).toMatchObject({ code: 'PAIRING_CODE_INVALID' });
  for (const body of seen) expect(body).toEqual(seen[0]);
});

it('kode milik bisnis yang ditangguhkan ditolak', async () => {
  const code = await newCode();
  await sql("UPDATE tenants SET status = 'suspended'");
  await expectProblem(await register(code), 400, 'PAIRING_CODE_INVALID');
});

it('membatasi 10 pairing gagal per IP, termasuk paralel, tanpa menghitung yang berhasil', async () => {
  await pair();
  const tries = await Promise.all(Array.from({ length: 12 }, () => register('AAAAAAAA')));
  const statuses = tries.map((r) => r.status);
  expect(statuses.filter((s) => s === 400)).toHaveLength(10);
  expect(statuses.filter((s) => s === 429)).toHaveLength(2);

  const code = await newCode();
  const blocked = await register(code);
  expect(Number(blocked.headers.get('retry-after'))).toBeGreaterThan(0);
  await expectProblem(blocked, 429, 'RATE_LIMITED');
  expect((await register(code, randomIp())).status).toBe(201);
});

it('kode yang dibuat bersamaan mendapat prefiks berurutan tanpa bentrok', async () => {
  const codes = await Promise.all(Array.from({ length: 8 }, () => newCode()));
  expect(new Set(codes).size).toBe(8);
  const { rows } = await sql('SELECT receipt_prefix FROM device_pairing_codes ORDER BY 1');
  expect(rows.map((r) => r.receipt_prefix).join('')).toBe('ABCDEFGH');
});

it('prefiks tidak dipakai ulang walau perangkat dicabut atau kode kedaluwarsa', async () => {
  const first = await pair();
  expect((await call('POST', `/devices/${first.device.id}/revoke`, t.token)).status).toBe(204);
  await newCode();
  await sql('UPDATE device_pairing_codes SET expires_at = now() WHERE used_at IS NULL');
  expect((await pair()).device.receipt_prefix).toBe('C');
  expect((await pair(t.outletB)).device.receipt_prefix).toBe('A');

  await sql(
    `INSERT INTO devices (outlet_id, name, platform, receipt_prefix)
     SELECT $1, 'Lama', 'android', chr(n) FROM generate_series(68, 90) n`,
    [t.outletA],
  );
  expect((await pair()).device.receipt_prefix).toBe('AA');
});

it('data perangkat yang tidak valid ditolak', async () => {
  const code = (body: unknown) => call('POST', '/devices/pairing-codes', t.token, body);
  for (const device_name of ['', '   ', 'x'.repeat(61), 'a\u0000b']) {
    await expectProblem(
      await code({ outlet_id: t.outletA, device_name }),
      400,
      'VALIDATION_FAILED',
    );
  }
  await expectProblem(
    await code({ outlet_id: 'bukan-uuid', device_name: 'x' }),
    400,
    'VALIDATION_FAILED',
  );
  const badPlatform = { code: 'AAAAAAAA', platform: 'linux', app_version: '1' };
  await expectProblem(
    await call('POST', '/devices/register', undefined, badPlatform),
    400,
    'VALIDATION_FAILED',
  );
});

// ---------------------------------------------------------------- kelola perangkat

it('ganti nama dan cabut berlaku seketika, dan pencabutan aman diulang', async () => {
  const { device, device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  const session = await cashierLogin(deviceToken, cashier);

  const renamed = await json<Schemas['Device']>(
    await call('PATCH', `/devices/${device.id}`, t.token, { name: 'Baru' }),
  );
  expect(renamed).toMatchObject({ id: device.id, name: 'Baru', status: 'active' });

  for (let i = 0; i < 2; i++) {
    expect((await call('POST', `/devices/${device.id}/revoke`, t.token)).status).toBe(204);
  }
  await expectProblem(await cashiersOf(deviceToken), 401, 'DEVICE_REVOKED');
  await expectProblem(await pinLogin(deviceToken, cashier), 401, 'DEVICE_REVOKED');
  await expectProblem(await me(session.access_token), 401, 'UNAUTHENTICATED');
  const active = await sql(
    'SELECT 1 FROM auth_sessions WHERE device_id IS NOT NULL AND revoked_at IS NULL',
  );
  expect(active.rowCount).toBe(0);
  const audit = await sql("SELECT 1 FROM audit_logs WHERE action = 'device.revoked'");
  expect(audit.rowCount).toBe(1);

  const list = await json<Schemas['DeviceList']>(await call('GET', '/devices', t.token));
  expect(list.data.map((d) => d.status)).toEqual(['revoked']);
});

it('login PIN yang berlangsung saat perangkat dicabut tidak meninggalkan sesi aktif', async () => {
  const { device, device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  await Promise.all([
    pinLogin(deviceToken, cashier),
    pinLogin(deviceToken, cashier),
    call('POST', `/devices/${device.id}/revoke`, t.token),
  ]);
  const active = await sql(
    'SELECT 1 FROM auth_sessions WHERE device_id IS NOT NULL AND revoked_at IS NULL',
  );
  expect(active.rowCount).toBe(0);
});

it('izin device.manage di satu outlet tidak berlaku di outlet lain', async () => {
  const inA = await pair(t.outletA);
  const inB = await pair(t.outletB);
  const manager = await webToken(['device.manage'], t.outletA);

  const list = await json<Schemas['DeviceList']>(await call('GET', '/devices', manager));
  expect(list.data.map((d) => d.id)).toEqual([inA.device.id]);
  expect((await createCode(t.outletA, manager)).status).toBe(201);
  await expectProblem(await createCode(t.outletB, manager), 403, 'FORBIDDEN');

  const rename = (id: string) => call('PATCH', `/devices/${id}`, manager, { name: 'X' });
  const revoke = (id: string) => call('POST', `/devices/${id}/revoke`, manager);
  await expectProblem(await rename(inB.device.id), 403, 'FORBIDDEN');
  await expectProblem(await revoke(inB.device.id), 403, 'FORBIDDEN');
  expect((await cashiersOf(inB.device_token)).status).toBe(200);
  expect((await rename(inA.device.id)).status).toBe(200);
  expect((await revoke(inA.device.id)).status).toBe(204);
});

it('tanpa izin device.manage di mana pun, semua endpoint perangkat menjawab 403', async () => {
  const { device } = await pair();
  const staff = await webToken(['stock.read'], null);
  const requests = [
    createCode(t.outletA, staff),
    createCode(randomUUID(), staff),
    call('GET', '/devices', staff),
    call('PATCH', `/devices/${device.id}`, staff, { name: 'X' }),
    call('POST', `/devices/${device.id}/revoke`, staff),
  ];
  for (const res of await Promise.all(requests)) await expectProblem(res, 403, 'FORBIDDEN');
});

it('perangkat dan outlet bisnis lain, tidak dikenal, atau diarsipkan dijawab 404', async () => {
  const other = await newTenant();
  const foreign = await pair(other.outletA, other.token);
  for (const id of [foreign.device.id, randomUUID(), 'bukan-uuid']) {
    await expectProblem(
      await call('PATCH', `/devices/${id}`, t.token, { name: 'X' }),
      404,
      'NOT_FOUND',
    );
    await expectProblem(await call('POST', `/devices/${id}/revoke`, t.token), 404, 'NOT_FOUND');
  }
  expect((await cashiersOf(foreign.device_token)).status).toBe(200);
  const list = await json<Schemas['DeviceList']>(await call('GET', '/devices', t.token));
  expect(list.data).toEqual([]);

  await sql('UPDATE outlets SET archived_at = now() WHERE id = $1', [t.outletB]);
  for (const outlet of [other.outletA, randomUUID(), t.outletB]) {
    await expectProblem(await createCode(outlet), 404, 'NOT_FOUND');
  }
});

// ---------------------------------------------------------------- jenis token

it('device token dan access token tidak bisa saling menggantikan', async () => {
  const { device, device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  const { access_token: cashierToken } = await cashierLogin(deviceToken, cashier);

  for (const token of [t.token, cashierToken, 'x.y.z']) {
    await expectProblem(await cashiersOf(token), 401, 'DEVICE_REVOKED');
    await expectProblem(await pinLogin(token, cashier), 401, 'DEVICE_REVOKED');
  }
  for (const [method, path] of [
    ['GET', '/me'],
    ['GET', '/devices'],
    ['POST', `/devices/${device.id}/revoke`],
    ['POST', '/auth/logout'],
  ] as const) {
    await expectProblem(await call(method, path, deviceToken), 401, 'UNAUTHENTICATED');
  }
  await expectProblem(await setPin(cashier, PIN, deviceToken), 401, 'UNAUTHENTICATED');
  await expectProblem(await call('GET', '/devices/me/cashiers'), 401, 'UNAUTHENTICATED');

  // Refresh token berformat sama dengan device token.
  const refresh = await fetch(`${base}/auth/refresh`, {
    method: 'POST',
    headers: { origin: env.CORS_ORIGIN, cookie: `simpul_refresh=${deviceToken}` },
  });
  expect(refresh.status).toBe(401);
});

it('device token yang diubah atau bisnis yang ditangguhkan dijawab DEVICE_REVOKED', async () => {
  const { device_token: deviceToken } = await pair();
  const other = await pair();
  const [tenantId, , secret] = deviceToken.split('.');
  for (const token of [
    `${tenantId}.${other.device.id}.${secret}`,
    `${randomUUID()}.${other.device.id}.${secret}`,
    `${deviceToken.slice(0, -4)}AAAA`,
  ]) {
    await expectProblem(await cashiersOf(token), 401, 'DEVICE_REVOKED');
  }
  await sql("UPDATE tenants SET status = 'suspended'");
  await expectProblem(await cashiersOf(deviceToken), 401, 'DEVICE_REVOKED');
});

it('last_seen_at diperbarui paling sering sekali semenit', async () => {
  const { device_token: deviceToken } = await pair();
  const seen = async () => (await sql('SELECT last_seen_at FROM devices')).rows[0].last_seen_at;
  const set = (age: string) => sql('UPDATE devices SET last_seen_at = now() - $1::interval', [age]);

  await set('30 seconds');
  const recent = await seen();
  await cashiersOf(deviceToken);
  expect(await seen()).toEqual(recent);

  await set('61 seconds');
  await cashiersOf(deviceToken);
  expect(Date.now() - (await seen()).getTime()).toBeLessThan(10_000);
});

// ---------------------------------------------------------------- kasir dan PIN

it('daftar kasir hanya berisi yang boleh berjualan di outlet ini, urut nama', async () => {
  const { device, device_token: deviceToken } = await pair();
  const citra = await addCashier('citra');
  const budi = await addCashier('Budi', null);
  const eligibleOwner = await addUser('Ani', ['*'], null);
  await setPin(eligibleOwner);
  await addUser('Tanpa PIN', ['pos.sell'], null);
  await addCashier('Outlet Lain', t.outletB);
  await setPin(await addUser('Gudang', ['stock.read'], null));
  const disabled = await addCashier('Nonaktif');
  await sql("UPDATE users SET status = 'disabled' WHERE id = $1", [disabled]);
  // Dua peran yang sama-sama memenuhi syarat tidak membuat nama muncul dua kali.
  await grant(citra, ['pos.sell'], null);

  expect(await json(await cashiersOf(deviceToken))).toEqual({
    device: { id: device.id, name: 'Tablet', receipt_prefix: 'A' },
    outlet: { id: t.outletA, code: 'A', name: 'Outlet A' },
    cashiers: [
      { id: eligibleOwner, full_name: 'Ani', pin_version: version },
      { id: budi, full_name: 'Budi', pin_version: version },
      { id: citra, full_name: 'citra', pin_version: version },
    ],
  });
});

it('login PIN memberi sesi 12 jam yang terikat ke perangkat dan outletnya', async () => {
  const { device, device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  await grant(cashier, ['order.void'], t.outletB);

  const res = await pinLogin(deviceToken, cashier);
  expect(res.headers.get('cache-control')).toBe('no-store');
  const session = await json<Schemas['CashierSession']>(res);
  expect(session).toMatchObject({
    expires_in: 43_200,
    user: { id: cashier, full_name: 'Kasir', pin_version: version },
    permissions: ['pos.hold', 'pos.sell'],
  });
  const claims = decodeJwt(session.access_token);
  expect(claims).toMatchObject({ sub: cashier, tid: t.id, oid: t.outletA, did: device.id });
  expect(claims.exp! - claims.iat!).toBe(43_200);

  const { rows } = await sql(
    `SELECT device_id, refresh_hash, extract(epoch FROM expires_at - created_at)::int AS ttl
     FROM auth_sessions WHERE id = $1`,
    [claims.sid],
  );
  expect(rows).toEqual([{ device_id: device.id, refresh_hash: null, ttl: 43_200 }]);

  const profile = await json<Schemas['Me']>(await me(session.access_token));
  expect(profile.outlets.map((o) => o.id)).toEqual([t.outletA]);
});

it('satu perangkat hanya punya satu sesi kasir aktif, juga saat login bersamaan', async () => {
  const first = await pair();
  const second = await pair();
  const [ani, budi] = [await addCashier('Ani'), await addCashier('Budi')];
  const elsewhere = await cashierLogin(second.device_token, ani);

  const old = await cashierLogin(first.device_token, ani);
  await cashierLogin(first.device_token, budi);
  expect((await me(old.access_token)).status).toBe(401);

  const both = await Promise.all([
    cashierLogin(first.device_token, ani),
    cashierLogin(first.device_token, budi),
  ]);
  const statuses = await Promise.all(both.map(async (s) => (await me(s.access_token)).status));
  expect(statuses.sort()).toEqual([200, 401]);
  expect((await me(elsewhere.access_token)).status).toBe(200);
});

it('PIN salah dan kasir yang tidak berhak dijawab sama persis', async () => {
  const { device_token: deviceToken } = await pair();
  const disabled = await addCashier('Nonaktif');
  await sql("UPDATE users SET status = 'disabled' WHERE id = $1", [disabled]);
  const warehouse = await addUser('Gudang', ['stock.read'], null);
  await setPin(warehouse);
  const attempts: [string, string][] = [
    [await addCashier(), '0000'],
    [await addCashier('Outlet Lain', t.outletB), PIN],
    [disabled, PIN],
    [warehouse, PIN],
    [await addUser('Tanpa PIN', ['pos.sell'], null), PIN],
    [randomUUID(), PIN],
  ];
  const seen: object[] = [];
  for (const [user, pin] of attempts) {
    seen.push({
      ...(await json<object>(await pinLogin(deviceToken, user, pin), 401)),
      request_id: '',
    });
  }
  expect(seen[0]).toMatchObject({ code: 'INVALID_PIN' });
  for (const body of seen) expect(body).toEqual(seen[0]);
});

it('kasir bisnis lain tidak bisa login di perangkat ini', async () => {
  const cashier = await addCashier();
  const other = await newTenant();
  const foreign = await pair(other.outletA, other.token);
  await expectProblem(await pinLogin(foreign.device_token, cashier), 401, 'INVALID_PIN');
});

it('PIN terkunci 5 menit setelah 5 kali salah, termasuk paralel, hanya di perangkat itu', async () => {
  const { device_token: deviceToken } = await pair();
  const other = await pair();
  const [cashier, colleague] = [await addCashier(), await addCashier('Rekan')];

  // Penulisan huruf besar pada ID tidak boleh membuka jatah percobaan baru.
  const ids = [cashier, cashier.toUpperCase()];
  const tries = await Promise.all(
    Array.from({ length: 8 }, (_, i) => pinLogin(deviceToken, ids[i % 2]!, '0000')),
  );
  const statuses = tries.map((r) => r.status);
  expect(statuses.filter((s) => s === 401)).toHaveLength(5);
  expect(statuses.filter((s) => s === 429)).toHaveLength(3);

  const blocked = await pinLogin(deviceToken, cashier);
  const retryAfter = Number(blocked.headers.get('retry-after'));
  expect(retryAfter).toBeGreaterThan(290);
  expect(retryAfter).toBeLessThanOrEqual(300);
  await expectProblem(blocked, 429, 'RATE_LIMITED');

  await cashierLogin(deviceToken, colleague);
  await cashierLogin(other.device_token, cashier);
});

it('kunci dihitung dari kegagalan kelima, bukan yang pertama', async () => {
  const { device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  for (let i = 0; i < 4; i++) await pinLogin(deviceToken, cashier, '0000');

  // Seolah-olah kegagalan pertama hampir 5 menit lalu.
  const { client } = app.get(RedisClient);
  const keys = await client.keys('ratelimit:pin:*');
  const latest = await Promise.all(keys.map(async (key) => ({ key, n: await client.get(key) })));
  for (const { key, n } of latest) if (n === '4') await client.expire(key, 5);

  await expectProblem(await pinLogin(deviceToken, cashier, '0000'), 401, 'INVALID_PIN');
  const blocked = await pinLogin(deviceToken, cashier);
  expect(blocked.status).toBe(429);
  expect(Number(blocked.headers.get('retry-after'))).toBeGreaterThan(290);
});

it('login berhasil mengembalikan jatah percobaan PIN', async () => {
  const { device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  for (let round = 0; round < 2; round++) {
    for (let i = 0; i < 4; i++) {
      expect((await pinLogin(deviceToken, cashier, '0000')).status).toBe(401);
    }
    await cashierLogin(deviceToken, cashier);
  }
});

it('mengganti PIN mencabut sesi kasir di semua perangkat, bukan sesi back office', async () => {
  const [one, two] = [await pair(), await pair()];
  expect((await setPin(t.ownerId)).status).toBe(204);
  const sessions = [
    await cashierLogin(one.device_token, t.ownerId),
    await cashierLogin(two.device_token, t.ownerId),
  ];
  expect(sessions[0]!.permissions).toEqual(['*']);

  expect((await setPin(t.ownerId, '135246')).status).toBe(204);
  for (const s of sessions) expect((await me(s.access_token)).status).toBe(401);
  expect((await me(t.token)).status).toBe(200);
  await expectProblem(await pinLogin(one.device_token, t.ownerId), 401, 'INVALID_PIN');
  expect((await pinLogin(one.device_token, t.ownerId, '135246')).status).toBe(200);
});

it('mengatur PIN butuh user.manage di seluruh bisnis dan PIN 4-6 digit', async () => {
  const cashier = await addCashier();
  for (const pin of ['123', '1234567', '12a4', '１２３４', '1234\n', 1234]) {
    const res = await call('PUT', `/users/${cashier}/pin`, t.token, { pin });
    await expectProblem(res, 400, 'VALIDATION_FAILED');
  }
  for (const id of [randomUUID(), 'bukan-uuid', (await newTenant()).ownerId]) {
    await expectProblem(await setPin(id), 404, 'NOT_FOUND');
  }
  const outletAdmin = await webToken(['user.manage'], t.outletA);
  await expectProblem(await setPin(t.ownerId, PIN, outletAdmin), 403, 'FORBIDDEN');

  // Manajer satu outlet yang masuk lewat tablet juga tidak boleh mengambil alih akun Owner.
  const { device_token: deviceToken } = await pair();
  const manager = await addUser('Manajer', ['*'], t.outletA);
  await setPin(manager);
  const { access_token: token } = await cashierLogin(deviceToken, manager);
  await expectProblem(await setPin(t.ownerId, PIN, token), 403, 'FORBIDDEN');
});

it('kasir yang dinonaktifkan atau kehilangan perannya langsung ditolak', async () => {
  const { device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  const { access_token: token } = await cashierLogin(deviceToken, cashier);
  await sql("UPDATE users SET status = 'disabled' WHERE id = $1", [cashier]);
  expect((await me(token)).status).toBe(401);

  const second = await addCashier('Kedua');
  await sql('DELETE FROM user_roles WHERE user_id = $1', [second]);
  await expectProblem(await pinLogin(deviceToken, second), 401, 'INVALID_PIN');
});

// ---------------------------------------------------------------- balapan dan batas sesi

it('login dengan PIN lama yang berlangsung saat PIN diganti tidak meninggalkan sesi', async () => {
  const devices = await Promise.all([pair(), pair(), pair()]);
  const cashier = await addCashier();
  // Login dimulai bertahap, supaya penggantian PIN jatuh di titik yang berbeda-beda.
  const logins = devices.flatMap((device, d) =>
    [0, 1].map(async (n) => {
      await sleep((d * 2 + n) * 8);
      return pinLogin(device.device_token, cashier);
    }),
  );
  const [changed, ...results] = await Promise.all([setPin(cashier, '777777'), ...logins]);
  expect(changed.status).toBe(204);
  for (const res of results) expect([200, 401]).toContain(res.status);

  const active = await sql(
    'SELECT 1 FROM auth_sessions WHERE device_id IS NOT NULL AND revoked_at IS NULL',
  );
  expect(active.rowCount).toBe(0);
});

it('login yang menunggu pencabutan perangkat selesai dijawab DEVICE_REVOKED', async () => {
  const { device, device_token: deviceToken } = await pair();
  const cashiers = [await addCashier('Ani'), await addCashier('Budi')];
  let logins!: Promise<Response[]>;
  await db.withTenant(t.id, async (tx) => {
    await tx.query("UPDATE devices SET status = 'revoked' WHERE id = $1", [device.id]);
    // Pencabutan belum ter-commit, jadi keduanya masih lolos pemeriksaan token.
    logins = Promise.all(cashiers.map((cashier) => pinLogin(deviceToken, cashier)));
    await sleep(500);
  });
  for (const res of await logins) await expectProblem(res, 401, 'DEVICE_REVOKED');
  const sessions = await sql('SELECT 1 FROM auth_sessions WHERE device_id IS NOT NULL');
  expect(sessions.rowCount).toBe(0);
});

it('kode tidak bisa dibuat saat pengarsipan outletnya belum selesai', async () => {
  let creating!: Promise<Response>;
  await db.withTenant(t.id, async (tx) => {
    await tx.query('UPDATE outlets SET archived_at = now() WHERE id = $1', [t.outletA]);
    creating = createCode();
    await sleep(300);
  });
  await expectProblem(await creating, 404, 'NOT_FOUND');
  expect((await sql('SELECT 1 FROM device_pairing_codes')).rowCount).toBe(0);
});

it('alamat palsu di X-Forwarded-For tidak membuka jatah pairing baru', async () => {
  for (let i = 0; i < 10; i++) {
    expect((await register('AAAAAAAA', `${randomIp()}, ${ip}`)).status).toBe(400);
  }
  expect((await register('AAAAAAAA', `${randomIp()}, ${ip}`)).status).toBe(429);
});

it('sesi kasir dengan izin back office tetap terbatas di outlet perangkatnya', async () => {
  const inA = await pair(t.outletA);
  const inB = await pair(t.outletB);
  const manager = await addUser('Manajer', ['*'], null);
  await setPin(manager);
  const { access_token: token } = await cashierLogin(inA.device_token, manager);

  const list = await json<Schemas['DeviceList']>(await call('GET', '/devices', token));
  expect(list.data.map((d) => d.id)).toEqual([inA.device.id]);
  await expectProblem(await createCode(t.outletB, token), 403, 'FORBIDDEN');
  const revokeB = await call('POST', `/devices/${inB.device.id}/revoke`, token);
  await expectProblem(revokeB, 403, 'FORBIDDEN');

  // Token kasir bukan refresh token, dan keluar hanya mengakhiri sesinya sendiri.
  const refresh = await fetch(`${base}/auth/refresh`, {
    method: 'POST',
    headers: { origin: env.CORS_ORIGIN, cookie: `simpul_refresh=${token}` },
  });
  expect(refresh.status).toBe(401);
  const elsewhere = await cashierLogin(inB.device_token, manager);
  expect((await call('POST', '/auth/logout', token)).status).toBe(204);
  expect((await me(token)).status).toBe(401);
  expect((await me(elsewhere.access_token)).status).toBe(200);
});

it('peran yang dicabut dan bisnis yang ditangguhkan berlaku di sesi kasir yang berjalan', async () => {
  const { device_token: deviceToken } = await pair();
  const manager = await addUser('Manajer', ['pos.sell', 'device.manage'], t.outletA);
  await setPin(manager);
  const { access_token: token } = await cashierLogin(deviceToken, manager);
  expect((await call('GET', '/devices', token)).status).toBe(200);

  await sql('DELETE FROM user_roles WHERE user_id = $1', [manager]);
  await expectProblem(await call('GET', '/devices', token), 403, 'FORBIDDEN');

  await sql("UPDATE tenants SET status = 'suspended'");
  await expectProblem(await me(token), 401, 'UNAUTHENTICATED');
});

// ---------------------------------------------------------------- audit dan seed

it('audit mencatat setiap tindakan tanpa rahasia', async () => {
  const code = await newCode();
  const { device, device_token: deviceToken } = await json<Schemas['RegisteredDevice']>(
    await register(code),
    201,
  );
  const cashier = await addUser('Kasir', ['pos.sell'], t.outletA);
  await setPin(cashier, '907153');
  await pinLogin(deviceToken, cashier, '618240');
  const session = await json<Schemas['CashierSession']>(
    await pinLogin(deviceToken, cashier, '907153'),
  );
  await call('PATCH', `/devices/${device.id}`, t.token, { name: 'Baru' });
  await call('POST', `/devices/${device.id}/revoke`, t.token);

  const { rows } = await sql("SELECT * FROM audit_logs WHERE action <> 'auth.login' ORDER BY id");
  const summary = rows.map((r) => [r.action, r.actor_user_id, r.device_id]);
  expect(summary).toEqual([
    ['device.pairing_code_created', t.ownerId, null],
    ['device.registered', null, device.id],
    ['user.pin_changed', t.ownerId, null],
    ['auth.pin_login_failed', null, device.id],
    ['auth.pin_login', cashier, device.id],
    ['device.renamed', t.ownerId, null],
    ['device.revoked', t.ownerId, null],
  ]);
  expect(rows[5]).toMatchObject({ before_data: { name: 'Tablet' }, after_data: { name: 'Baru' } });
  for (const row of rows) expect(row.ip_address).toBe(ip);

  const stored = await sql('SELECT pin_hash FROM users WHERE id = $1', [cashier]);
  const dump = JSON.stringify(rows);
  const secrets = [
    code,
    deviceToken.split('.')[2]!,
    session.access_token,
    '907153',
    '618240',
    stored.rows[0].pin_hash,
  ];
  for (const secret of secrets) expect(dump).not.toContain(secret);

  // Kode dan device token hanya tersimpan sebagai hash.
  const raw = await sql('SELECT c::text AS c, d::text AS d FROM device_pairing_codes c, devices d');
  expect(JSON.stringify(raw.rows)).not.toContain(code);
  expect(JSON.stringify(raw.rows)).not.toContain(deviceToken.split('.')[2]);
});

it('PIN demo yang tertulis di seed cocok dengan hash-nya', async () => {
  const { rows } = await sql(
    'SELECT full_name, pin_hash FROM users WHERE pin_hash IS NOT NULL ORDER BY full_name',
    [],
    DEMO,
  );
  expect(rows.map((r) => r.full_name)).toEqual(['Kasir Demo', 'Supervisor Demo']);
  const seed = await readFile(
    new URL('../../../database/seeds/0001_dev_seed.sql', import.meta.url),
    'utf8',
  );
  for (const { full_name, pin_hash } of rows) {
    const pin = new RegExp(`^-- PIN .*${full_name} (\\d{4,6})`, 'm').exec(seed)?.[1];
    expect(await verifySecret(pin!, pin_hash)).toBe(true);
  }
});

it('login PIN dan pairing ditolak dengan 503 saat Redis tidak bisa dihubungi', async () => {
  const { device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  const { client } = app.get(RedisClient);
  client.disconnect();
  await expectProblem(await pinLogin(deviceToken, cashier), 503, 'SERVICE_UNAVAILABLE');
  await expectProblem(await register('AAAAAAAA'), 503, 'SERVICE_UNAVAILABLE');
  await client.connect();
});

it('versi PIN sama di daftar kasir dan sesi, lalu berubah setelah PIN diatur ulang', async () => {
  const { device_token: deviceToken } = await pair();
  const cashier = await addCashier();
  const listed = async () => {
    const res = await call('GET', '/devices/me/cashiers', deviceToken);
    return ((await res.json()) as Schemas['DeviceCashiers']).cashiers[0]!.pin_version;
  };
  const before = await listed();
  const session = (await (
    await pinLogin(deviceToken, cashier)
  ).json()) as Schemas['CashierSession'];
  expect(session.user.pin_version).toBe(before);
  // PIN yang sama pun mendapat salt baru, jadi versinya tetap berubah.
  await sql('UPDATE users SET pin_hash = $2 WHERE id = $1', [cashier, await hashSecret(PIN)]);
  expect(await listed()).not.toBe(before);
});

it('database yang mati dijawab 503, supaya tablet beralih ke login offline', async () => {
  const { device_token: deviceToken } = await pair();
  const dead = await createApp(
    { ...env, DATABASE_URL: 'postgres://app_rw:x@127.0.0.1:1/simpul' },
    { logger: false },
  );
  try {
    await dead.listen(0, '127.0.0.1');
    const { port } = dead.getHttpServer().address() as AddressInfo;
    const res = await fetch(`http://127.0.0.1:${port}/api/v1/auth/pin-login`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${deviceToken}` },
      body: JSON.stringify({ user_id: randomUUID(), pin: PIN }),
    });
    await expectProblem(res, 503, 'SERVICE_UNAVAILABLE');
  } finally {
    await dead.close();
  }
});

it('kode milik pembuat yang sudah dinonaktifkan ditolak', async () => {
  const manager = await webToken(['device.manage'], t.outletA);
  const code = await newCode(t.outletA, manager);
  await sql("UPDATE users SET status = 'disabled' WHERE full_name = 'Staf'");
  await expectProblem(await register(code), 400, 'PAIRING_CODE_INVALID');
});

it('alamat IPv6 dalam satu /64 berbagi batas percobaan', async () => {
  const net = ip.slice(0, -1);
  for (let i = 1; i <= 10; i++) await register('AAAAAAAA', net + i);
  expect((await register('AAAAAAAA', `${net}11`)).status).toBe(429);
});
