import type { Schemas } from '@simpul/contracts';
import { expect, it } from 'vitest';
import { codeLifetime, findPaired, formatCountdown, formatLastSeen, groupCode } from './devices';

const NOW = Date.parse('2026-12-28T07:00:00Z');

it('memakai umur kode dari server, kecuali jam komputer jelas salah', () => {
  expect(codeLifetime('2026-12-28T07:09:00Z', NOW)).toBe(540_000);
  expect(codeLifetime('2026-12-28T06:00:00Z', NOW)).toBe(600_000);
  expect(codeLifetime('2026-12-28T09:00:00Z', NOW)).toBe(600_000);
});

it('memformat kode dan hitung mundur', () => {
  expect(groupCode('K7QM4XWP')).toBe('K7QM 4XWP');
  expect(formatCountdown(600_000)).toBe('10:00');
  expect(formatCountdown(65_000)).toBe('1:05');
  expect(formatCountdown(-1)).toBe('0:00');
});

it('memakai zona waktu bisnis, bukan komputer', () => {
  expect(formatLastSeen('2026-12-28T17:05:00Z', 'Asia/Jakarta')).toMatch(/29 Des 2026.*00\.05 WIB/);
  expect(formatLastSeen('2026-12-28T17:05:00Z', 'Asia/Makassar')).toMatch(/01\.05 WITA/);
  expect(formatLastSeen(null, 'Asia/Jakarta')).toBe('Belum pernah');
});

it('hanya mengenali perangkat baru dengan outlet dan nama yang diminta', () => {
  const device = (id: string, extra: Partial<Schemas['Device']> = {}): Schemas['Device'] => ({
    id,
    name: 'Kasir 1',
    outlet: { id: 'a', code: 'a', name: 'A' },
    platform: 'android',
    app_version: null,
    receipt_prefix: 'A',
    status: 'active',
    last_seen_at: null,
    created_at: '2026-12-28T07:00:00Z',
    ...extra,
  });
  const find = (...list: Schemas['Device'][]) =>
    findPaired(list, new Set(['lama']), 'a', 'Kasir 1');
  expect(find(device('lama'))).toBeUndefined();
  expect(find(device('x', { name: 'Kasir 2' }))).toBeUndefined();
  expect(find(device('x', { outlet: { id: 'b', code: 'b', name: 'B' } }))).toBeUndefined();
  expect(find(device('x', { status: 'revoked' }))).toBeUndefined();
  expect(find(device('lama'), device('baru'))?.id).toBe('baru');
});
