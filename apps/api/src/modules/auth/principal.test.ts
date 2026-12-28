import { expect, it } from 'vitest';
import { type Grant, Principal } from './principal.js';

const principal = (grants: Grant[], outletId: string | null = null) =>
  new Principal('user', 'tenant', 'sesi', outletId && 'perangkat', outletId, grants);

it('bintang memberi semua izin di semua outlet', () => {
  const owner = principal([{ outletId: null, permissions: ['*'] }]);
  expect(owner.can('apa.saja')).toBe(true);
  expect(owner.can('apa.saja', 'A')).toBe(true);
});

it('izin satu outlet tidak berlaku di outlet lain maupun di tingkat bisnis', () => {
  const user = principal([{ outletId: 'A', permissions: ['stock.adjust'] }]);
  expect(user.can('stock.adjust', 'A')).toBe(true);
  expect(user.can('stock.read', 'A')).toBe(false);
  expect(user.can('stock.adjust', 'B')).toBe(false);
  expect(user.can('stock.adjust')).toBe(false);
});

it('sesi kasir terkunci ke outlet perangkatnya', () => {
  const cashier = principal([{ outletId: null, permissions: ['pos.sell'] }], 'A');
  expect(cashier.can('pos.sell')).toBe(true);
  expect(cashier.can('pos.sell', 'B')).toBe(false);
  expect(cashier.can('pos.sell', null)).toBe(false);
});
