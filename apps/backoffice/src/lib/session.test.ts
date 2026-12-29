import { createApiClient } from '@simpul/contracts';
import { beforeEach, expect, it, vi } from 'vitest';
import { SessionGoneError, UnavailableError, createSession } from './session';

const BASE = 'http://api.test/api/v1';

const jwt = (sub: string, n: number) =>
  `h.${Buffer.from(JSON.stringify({ tid: 't1', sub, n })).toString('base64url')}.s`;
const json = (status: number, body: unknown, headers = {}) =>
  new Response(JSON.stringify(body), { status, headers });
const issued = (token: string) => json(200, { access_token: token, expires_in: 900 });
const problem = (status: number, code: string) => json(status, { status, code });

type Handler = (request: Request) => Response | Promise<Response>;
let routes: Record<string, Handler>;
let calls: { path: string; authorization: string | null; request: Request }[];

/** Saluran antar-tab tiruan: pesan sampai ke semua tab lain secara sinkron. */
let tabs: { onmessage: ((event: MessageEvent) => unknown) | null }[];

function openTab() {
  const session = createSession({
    client: createApiClient(BASE),
    fetch: async (request) => {
      const path = request.url.slice(BASE.length);
      calls.push({ path, authorization: request.headers.get('authorization'), request });
      return routes[path]!(request);
    },
    openChannel: () => {
      const self = {
        onmessage: null,
        postMessage: (data: unknown) => {
          for (const tab of tabs) if (tab !== self) tab.onmessage?.({ data } as MessageEvent);
        },
      };
      tabs.push(self);
      return self;
    },
  });
  return session;
}

async function signedInTab() {
  const session = openTab();
  session.start();
  await vi.waitFor(() => expect(session.getState().status).toBe('signed-in'));
  return session;
}

const count = (path: string) => calls.filter((c) => c.path === path).length;
const get = (path: string) => new Request(BASE + path);

beforeEach(() => {
  let n = 0;
  calls = [];
  tabs = [];
  routes = {
    '/auth/refresh': () => issued(jwt('u1', ++n)),
    '/auth/logout': () => new Response(null, { status: 204 }),
    '/devices': (r) =>
      r.headers.get('authorization') === `Bearer ${jwt('u1', 1)}`
        ? problem(401, 'TOKEN_EXPIRED')
        : json(200, { data: [] }),
  };
});

it('memulihkan sesi lewat cookie, hanya untuk /auth/*', async () => {
  const session = await signedInTab();
  expect(calls[0]!.request.credentials).toBe('include');
  await session.fetch(get('/devices'));
  expect(calls[1]!.request.credentials).not.toBe('include');
});

it('permintaan bersamaan berbagi satu refresh, lalu masing-masing diulang sekali', async () => {
  const session = await signedInTab();
  const { epoch } = session.getState();
  const responses = await Promise.all([1, 2, 3].map(() => session.fetch(get('/devices'))));

  expect(responses.map((r) => r.status)).toEqual([200, 200, 200]);
  expect(count('/auth/refresh')).toBe(2); // satu saat memulihkan, satu untuk ketiganya
  expect(count('/devices')).toBe(6);
  expect(calls.at(-1)!.authorization).toBe(`Bearer ${jwt('u1', 2)}`);
  expect(session.getState()).toEqual({ status: 'signed-in', epoch, endedBy: null });
});

it('401 yang datang terlambat memakai token yang sudah diperbarui', async () => {
  const session = await signedInTab();
  let release = () => {};
  const held = new Promise<void>((resolve) => (release = resolve));
  routes['/slow'] = async (r) => {
    if (r.headers.get('authorization') !== `Bearer ${jwt('u1', 1)}`) return json(200, {});
    await held;
    return problem(401, 'TOKEN_EXPIRED');
  };
  const slow = session.fetch(get('/slow'));
  await session.fetch(get('/devices'));
  release();
  expect((await slow).status).toBe(200);
  expect(count('/auth/refresh')).toBe(2);
});

it('mengulang permintaan lengkap dengan isinya', async () => {
  const session = await signedInTab();
  const bodies: string[] = [];
  routes['/x'] = async (r) => {
    bodies.push(await r.text());
    return bodies.length === 1 ? problem(401, 'TOKEN_EXPIRED') : json(200, {});
  };
  await session.fetch(new Request(`${BASE}/x`, { method: 'POST', body: '{"name":"Kasir"}' }));
  expect(bodies).toEqual(['{"name":"Kasir"}', '{"name":"Kasir"}']);
});

it('hanya mengulang sekali bila token baru tetap ditolak', async () => {
  const session = await signedInTab();
  routes['/devices'] = () => problem(401, 'TOKEN_EXPIRED');
  await expect(session.fetch(get('/devices'))).rejects.toThrow(SessionGoneError);
  expect(count('/devices')).toBe(2);
  expect(session.getState()).toMatchObject({ status: 'signed-out', endedBy: 'expired' });
});

it('401 selain TOKEN_EXPIRED langsung mengakhiri sesi tanpa refresh', async () => {
  const session = await signedInTab();
  routes['/devices'] = () => problem(401, 'UNAUTHENTICATED');
  await expect(session.fetch(get('/devices'))).rejects.toThrow(SessionGoneError);
  expect(count('/auth/refresh')).toBe(1);
  expect(session.getState().status).toBe('signed-out');
});

it('refresh yang ditolak 401 mengakhiri sesi', async () => {
  const session = await signedInTab();
  routes['/auth/refresh'] = () => problem(401, 'UNAUTHENTICATED');
  await expect(session.fetch(get('/devices'))).rejects.toThrow(SessionGoneError);
  expect(session.getState()).toMatchObject({ status: 'signed-out', endedBy: 'expired' });
});

const FAILURES: [string, Handler][] = [
  ['jaringan putus', () => Promise.reject(new TypeError('Failed to fetch'))],
  ['503', () => problem(503, 'SERVICE_UNAVAILABLE')],
  ['502 berisi HTML', () => new Response('<html>', { status: 502 })],
  ['403', () => problem(403, 'FORBIDDEN')],
];

it.each(FAILURES)('refresh gagal karena %s tidak mengeluarkan pengguna', async (_, failure) => {
  const session = await signedInTab();
  const working = routes['/auth/refresh']!;
  routes['/auth/refresh'] = failure;
  await expect(session.fetch(get('/devices'))).rejects.toThrow(UnavailableError);
  expect(session.getState().status).toBe('signed-in');

  routes['/auth/refresh'] = working;
  expect((await session.fetch(get('/devices'))).status).toBe(200);
});

it.each(FAILURES)('pemulihan awal gagal karena %s bisa dicoba lagi', async (_, failure) => {
  const working = routes['/auth/refresh']!;
  routes['/auth/refresh'] = failure;
  const session = openTab();
  session.start();
  await vi.waitFor(() => expect(session.getState().status).toBe('unreachable'));

  routes['/auth/refresh'] = working;
  await session.restore();
  expect(session.getState().status).toBe('signed-in');
});

it('keluar di satu tab mengeluarkan tab lain dan membuang cache-nya', async () => {
  const first = await signedInTab();
  const second = await signedInTab();
  const { epoch } = second.getState();
  await first.logout();
  for (const tab of [first, second]) {
    expect(tab.getState()).toMatchObject({ status: 'signed-out', endedBy: 'logout' });
  }
  expect(second.getState().epoch).toBeGreaterThan(epoch);
});

it('gagal keluar karena jaringan tidak berpura-pura berhasil', async () => {
  const session = await signedInTab();
  routes['/auth/logout'] = () => Promise.reject(new TypeError('Failed to fetch'));
  await expect(session.logout()).rejects.toThrow(UnavailableError);
  expect(session.getState().status).toBe('signed-in');
});

it('refresh yang selesai setelah keluar tidak menghidupkan sesi lagi', async () => {
  const session = await signedInTab();
  let release: (response: Response) => void = () => {};
  routes['/auth/refresh'] = () => new Promise((resolve) => (release = resolve));
  const pending = session.fetch(get('/devices'));
  await vi.waitFor(() => expect(count('/auth/refresh')).toBe(2));
  await session.logout();
  release(issued(jwt('u1', 9)));
  await expect(pending).rejects.toThrow(SessionGoneError);
  expect(session.getState().status).toBe('signed-out');
});

it('permintaan tidak diulang atas nama akun lain bila cookie sudah berganti pemilik', async () => {
  const session = await signedInTab();
  const { epoch } = session.getState();
  routes['/auth/refresh'] = () => issued(jwt('u2', 1));
  await expect(session.fetch(get('/devices'))).rejects.toThrow(SessionGoneError);
  expect(count('/devices')).toBe(1);
  expect(session.getState()).toMatchObject({ status: 'signed-in', epoch: epoch + 1 });
});

it('login akun lain di satu tab memindahkan tab lain ke akun itu dengan cache baru', async () => {
  const first = await signedInTab();
  const second = openTab();
  routes['/auth/refresh'] = () => issued(jwt('u2', 1));
  routes['/auth/login'] = () => issued(jwt('u2', 1));
  second.start();
  const { epoch } = first.getState();
  expect(await second.login('b@toko.id', 'x')).toEqual({ kind: 'ok' });
  await vi.waitFor(() => expect(first.getState().status).toBe('signed-in'));
  expect(first.getState().epoch).toBeGreaterThan(epoch);
});

it('pemulihan yang masih berjalan dibuang bila akun lain masuk di tab lain', async () => {
  const second = openTab();
  let release: (response: Response) => void = () => {};
  routes['/auth/refresh'] = () => new Promise((resolve) => (release = resolve));
  second.start();
  await vi.waitFor(() => expect(count('/auth/refresh')).toBe(1));

  const stale = release;
  const first = openTab();
  first.start();
  await vi.waitFor(() => expect(count('/auth/refresh')).toBe(2));
  routes['/auth/refresh'] = () => issued(jwt('u2', 2));
  routes['/auth/login'] = () => issued(jwt('u2', 1));
  await first.login('b@toko.id', 'x');
  await vi.waitFor(() => expect(second.getState().status).toBe('signed-in'));
  const state = second.getState();

  stale(issued(jwt('u1', 1)));
  await new Promise((resolve) => setTimeout(resolve, 20));
  expect(second.getState()).toBe(state);
  await second.fetch(get('/devices'));
  expect(calls.at(-1)!.authorization).toBe(`Bearer ${jwt('u2', 2)}`);
});

it.each<[string, Handler, unknown]>([
  ['401', () => problem(401, 'INVALID_CREDENTIALS'), { kind: 'wrong-credentials' }],
  [
    '429 dengan Retry-After',
    () => json(429, {}, { 'Retry-After': '90' }),
    { kind: 'rate-limited', retryAfterSeconds: 90 },
  ],
  [
    '429 tanpa Retry-After',
    () => problem(429, 'RATE_LIMITED'),
    { kind: 'rate-limited', retryAfterSeconds: null },
  ],
  ['503', () => problem(503, 'SERVICE_UNAVAILABLE'), { kind: 'server' }],
  ['offline', () => Promise.reject(new TypeError('Failed to fetch')), { kind: 'network' }],
])('login gagal: %s', async (_, handler, expected) => {
  routes['/auth/login'] = handler;
  expect(await openTab().login('a@toko.id', 'x')).toEqual(expected);
});

it('login ulang akun yang sama di satu tab memperbarui token tab lain', async () => {
  const first = await signedInTab();
  const second = await signedInTab();
  const isNew = (r: Request) => r.headers.get('authorization') === `Bearer ${jwt('u1', 50)}`;
  routes['/devices'] = (r) =>
    isNew(r) ? json(200, { data: [] }) : problem(401, 'UNAUTHENTICATED');
  routes['/auth/login'] = routes['/auth/refresh'] = () => issued(jwt('u1', 50));

  await expect(first.fetch(get('/devices'))).rejects.toThrow(SessionGoneError);
  expect(await first.login('a@toko.id', 'x')).toEqual({ kind: 'ok' });
  expect((await second.fetch(get('/devices'))).status).toBe(200);
  expect(second.getState().status).toBe('signed-in');
});

it('refresh dengan cookie lama tidak mengeluarkan tab saat akun yang sama login ulang', async () => {
  const first = await signedInTab();
  const second = await signedInTab();
  let failOld!: () => void;
  routes['/auth/refresh'] = () =>
    new Promise((resolve) => {
      failOld = () => resolve(problem(401, 'UNAUTHENTICATED'));
    });
  routes['/devices'] = () => problem(401, 'TOKEN_EXPIRED');
  const pending = second.fetch(get('/devices')).catch((error: unknown) => error);
  await vi.waitFor(() => expect(failOld).toBeTypeOf('function'));

  routes['/auth/login'] = routes['/auth/refresh'] = () => issued(jwt('u1', 50));
  await first.login('a@toko.id', 'x');
  failOld();
  expect(await pending).toBeInstanceOf(SessionGoneError);
  await vi.waitFor(() => expect(second.getState().status).toBe('signed-in'));
});
