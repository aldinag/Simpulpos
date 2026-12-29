import type { Schemas } from '@simpul/contracts';

type Device = Schemas['Device'];

const CODE_LIFETIME_MS = 10 * 60 * 1000;

/**
 * Sisa umur kode saat baru diterima. Jam komputer pengguna bisa salah; sisa waktu yang tidak
 * masuk akal diganti dengan umur kode menurut kontrak.
 */
export function codeLifetime(expiresAt: string, now: number): number {
  const remaining = Date.parse(expiresAt) - now;
  return remaining > 0 && remaining <= CODE_LIFETIME_MS ? remaining : CODE_LIFETIME_MS;
}

export const groupCode = (code: string) => `${code.slice(0, 4)} ${code.slice(4)}`;

export function formatCountdown(ms: number): string {
  const seconds = Math.max(0, Math.round(ms / 1000));
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

/** Perangkat yang muncul setelah kode dibuat, untuk outlet dan nama yang sama. */
export const findPaired = (
  devices: Device[],
  known: ReadonlySet<string>,
  outletId: string,
  name: string,
) =>
  devices.find(
    (d) => !known.has(d.id) && d.status === 'active' && d.outlet.id === outletId && d.name === name,
  );

export function formatLastSeen(value: string | null, timeZone: string): string {
  if (!value) return 'Belum pernah';
  const options: Intl.DateTimeFormatOptions = {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    timeZoneName: 'short',
  };
  return new Intl.DateTimeFormat('id-ID', { ...options, timeZone }).format(new Date(value));
}
