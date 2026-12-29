import type { createApiClient } from '@simpul/contracts';

/** Server tidak terjangkau atau sedang bermasalah. Sesi pengguna tetap dipertahankan. */
export class UnavailableError extends Error {
  constructor(readonly kind: 'network' | 'server') {
    super(kind);
  }
}

/** Sesi berakhir atau berganti pengguna saat permintaan berjalan, jadi hasilnya dibuang. */
export class SessionGoneError extends Error {}

export interface SessionState {
  status: 'restoring' | 'unreachable' | 'signed-in' | 'signed-out';
  /** Berubah setiap kali pengguna berganti. Cache data dibuat ulang mengikuti nilai ini. */
  epoch: number;
  endedBy: 'logout' | 'expired' | null;
}

export type LoginResult =
  | { kind: 'ok' }
  | { kind: 'wrong-credentials' }
  | { kind: 'rate-limited'; retryAfterSeconds: number | null }
  | { kind: 'server' }
  | { kind: 'network' };

type Message = { type: 'signed-in' | 'signed-out'; identity: string };

interface Channel {
  postMessage(message: Message): void;
  onmessage: ((event: MessageEvent<Message>) => unknown) | null;
}

interface Options {
  /** Klien tanpa middleware sesi, khusus untuk /auth/*. */
  client: ReturnType<typeof createApiClient>;
  fetch: (request: Request) => Promise<Response>;
  openChannel: () => Channel;
}

const AUTH_TIMEOUT_MS = 15_000;

/** Bisnis dan pengguna pemilik token. Hanya untuk mendeteksi pergantian akun, bukan otorisasi. */
function identityOf(token: string): string {
  try {
    const payload = token.split('.')[1]!.replaceAll('-', '+').replaceAll('_', '/');
    const { tid, sub } = JSON.parse(atob(payload));
    if (tid && sub) return `${tid}:${sub}`;
  } catch {
    // Token yang tidak terbaca dianggap milik pengguna lain: cache dibuang, bukan dipakai ulang.
  }
  return token;
}

export const INITIAL_SESSION: SessionState = { status: 'restoring', epoch: 0, endedBy: null };

/**
 * Sesi back office. Access token hanya ada di closure ini; refresh token ada di cookie httpOnly
 * yang tidak bisa dibaca JavaScript.
 */
export function createSession({ client, fetch, openChannel }: Options) {
  let state = INITIAL_SESSION;
  let token: string | null = null;
  let identity: string | null = null;
  let refreshing: Promise<void> | null = null;
  let channel: Channel | null = null;
  const listeners = new Set<() => void>();

  const set = (next: Partial<SessionState>) => {
    state = { ...state, ...next };
    for (const listener of listeners) listener();
  };

  const begin = (accessToken: string, freshLogin: boolean) => {
    const owner = identityOf(accessToken);
    const changed = freshLogin || (identity !== null && identity !== owner);
    token = accessToken;
    identity = owner;
    if (changed || state.status !== 'signed-in') {
      set({ status: 'signed-in', epoch: state.epoch + (changed ? 1 : 0), endedBy: null });
    }
  };

  const drop = (next: Pick<SessionState, 'status' | 'endedBy'>) => {
    token = null;
    identity = null;
    refreshing = null;
    set({ ...next, epoch: state.epoch + 1 });
  };

  const assertCurrent = (epoch: number) => {
    if (state.epoch !== epoch) throw new SessionGoneError();
  };

  async function requestRefresh() {
    const { epoch } = state;
    const result = await client
      .POST('/auth/refresh', {
        credentials: 'include',
        fetch,
        signal: AbortSignal.timeout(AUTH_TIMEOUT_MS),
      })
      .catch(() => null);
    assertCurrent(epoch);
    if (result?.data) {
      begin(result.data.access_token, false);
      assertCurrent(epoch);
      return;
    }
    if (result?.response.status === 401) {
      drop({ status: 'signed-out', endedBy: identity ? 'expired' : null });
      throw new SessionGoneError();
    }
    // Selain 401, server tidak pernah menyatakan sesinya habis.
    throw new UnavailableError(result ? 'server' : 'network');
  }

  /** Semua pemanggil yang datang bersamaan menunggu satu permintaan yang sama. */
  function refresh(): Promise<void> {
    if (refreshing) return refreshing;
    const current = requestRefresh().finally(() => {
      if (refreshing === current) refreshing = null;
    });
    refreshing = current;
    return current;
  }

  async function restore() {
    if (state.status !== 'restoring') set({ status: 'restoring' });
    try {
      await refresh();
    } catch (error) {
      if (error instanceof UnavailableError) set({ status: 'unreachable' });
    }
  }

  async function send(request: Request) {
    const attempt = request.clone();
    attempt.headers.set('Authorization', `Bearer ${token}`);
    try {
      return await fetch(attempt);
    } catch {
      throw new UnavailableError('network');
    }
  }

  /** Mengirim permintaan dengan access token, memperbaruinya sekali bila kedaluwarsa. */
  async function authorizedFetch(request: Request): Promise<Response> {
    if (state.status === 'signed-out') throw new SessionGoneError();
    const { epoch } = state;
    if (!token) await refresh();
    const used = token;
    let response = await send(request);
    assertCurrent(epoch);
    if (response.status !== 401) return response;

    const problem = await response.json().catch(() => null);
    assertCurrent(epoch);
    // Token yang sudah diganti tab lain bisa ditolak dengan kode apa pun, jadi dicoba lagi.
    if (problem?.code === 'TOKEN_EXPIRED' || token !== used) {
      // Permintaan lain mungkin sudah memperbarui token selagi yang ini berjalan.
      if (!token || token === used) await refresh();
      assertCurrent(epoch);
      response = await send(request);
      assertCurrent(epoch);
      if (response.status !== 401) return response;
    }
    drop({ status: 'signed-out', endedBy: 'expired' });
    throw new SessionGoneError();
  }

  async function login(email: string, password: string): Promise<LoginResult> {
    const result = await client
      .POST('/auth/login', {
        body: { email, password },
        credentials: 'include',
        fetch,
        signal: AbortSignal.timeout(AUTH_TIMEOUT_MS),
      })
      .catch(() => null);
    if (!result) return { kind: 'network' };
    if (result.data) {
      refreshing = null;
      begin(result.data.access_token, true);
      channel?.postMessage({ type: 'signed-in', identity: identity! });
      return { kind: 'ok' };
    }
    const { status, headers } = result.response;
    if (status === 400 || status === 401) return { kind: 'wrong-credentials' };
    if (status === 429) {
      const seconds = Number(headers.get('Retry-After'));
      return { kind: 'rate-limited', retryAfterSeconds: seconds > 0 ? seconds : null };
    }
    return { kind: 'server' };
  }

  /** Melempar UnavailableError bila server belum mencabut sesi: cookie-nya masih berlaku. */
  async function logout() {
    const owner = identity;
    try {
      const { response } = await client.POST('/auth/logout', {
        credentials: 'include',
        fetch: authorizedFetch,
      });
      if (!response.ok) throw new UnavailableError('server');
      drop({ status: 'signed-out', endedBy: 'logout' });
    } catch (error) {
      if (!(error instanceof SessionGoneError)) throw error;
      // Sesinya ternyata sudah berakhir. Bila yang terjadi pergantian akun, biarkan akun barunya.
      if (state.status !== 'signed-out') return;
      set({ endedBy: 'logout' });
    }
    if (owner) channel?.postMessage({ type: 'signed-out', identity: owner });
  }

  /** Dipanggil sekali di browser: memulihkan sesi dan mendengarkan tab lain. */
  function start() {
    if (channel) return;
    channel = openChannel();
    channel.onmessage = ({ data }) => {
      if (data.type === 'signed-out') {
        if (data.identity === identity) drop({ status: 'signed-out', endedBy: 'logout' });
      } else if (data.identity !== identity) {
        // Cookie sekarang milik akun yang baru login, jadi data akun lama harus hilang.
        drop({ status: 'restoring', endedBy: null });
        void restore();
      } else {
        // Akun yang sama login lagi, dan itu bisa mencabut sesi lama. Ambil token dari cookie baru.
        token = null;
      }
    };
    void restore();
  }

  return {
    start,
    restore,
    login,
    logout,
    fetch: authorizedFetch,
    getState: () => state,
    subscribe: (listener: () => void) => {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
  };
}
