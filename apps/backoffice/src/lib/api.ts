import { createApiClient } from '@simpul/contracts';
import { SessionGoneError, UnavailableError, createSession } from './session';

const BASE_URL = process.env.NEXT_PUBLIC_API_URL ?? 'http://localhost:3001/api/v1';

/** Untuk endpoint yang tidak butuh login. */
export const publicApi = createApiClient(BASE_URL);

export const session = createSession({
  client: publicApi,
  fetch: (request) => globalThis.fetch(request),
  openChannel: () => new BroadcastChannel('simpul-session'),
});

/** Untuk endpoint yang butuh login. Token dan pembaruannya diurus oleh session. */
export const api = createApiClient(BASE_URL);
api.use({ onRequest: ({ request }) => session.fetch(request) });

/** Jawaban API selain 2xx. */
export class ApiProblem extends Error {
  constructor(readonly status: number) {
    super(`HTTP ${status}`);
  }
}

/** Mengambil data, atau melempar ApiProblem supaya TanStack Query mencatatnya sebagai gagal. */
export async function unwrap<T>(call: Promise<{ data?: T; response: Response }>): Promise<T> {
  const { data, response } = await call;
  if (!response.ok) throw new ApiProblem(response.status);
  return data as T;
}

export function isRetryable(error: unknown): boolean {
  if (error instanceof SessionGoneError) return false;
  return !(error instanceof ApiProblem) || error.status >= 500;
}

export function errorMessage(error: unknown): string {
  if (error instanceof UnavailableError && error.kind === 'network') {
    return 'Tidak bisa terhubung ke server. Periksa koneksi internet, lalu coba lagi.';
  }
  if (error instanceof ApiProblem) {
    if (error.status === 403) return 'Anda tidak punya izin untuk melakukan ini.';
    if (error.status === 404) return 'Data ini sudah tidak ada. Muat ulang halaman.';
    if (error.status === 400) return 'Data yang diisi tidak diterima. Periksa kembali isiannya.';
    if (error.status === 429) return 'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.';
  }
  return 'Layanan sedang bermasalah. Coba lagi beberapa saat lagi.';
}
