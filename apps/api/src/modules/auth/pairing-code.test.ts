import { expect, it } from 'vitest';
import {
  generatePairingCode,
  hashPairingCode,
  nextReceiptPrefix,
  receiptPrefix,
} from './pairing-code.js';

it('kode berisi 8 karakter tanpa huruf dan angka yang mirip', () => {
  const codes = Array.from({ length: 500 }, generatePairingCode);
  for (const code of codes) expect(code).toMatch(/^[34679ACDEFGHJKMNPQRTVWXY]{8}$/);
  expect(new Set(codes).size).toBe(codes.length);
});

it('huruf kecil, spasi, dan tanda hubung tidak mengubah hash', () => {
  const hash = hashPairingCode('ACDE3467');
  expect(hashPairingCode(' acde-3467 ')).toEqual(hash);
  expect(hashPairingCode('ac de – 34\u00a067')).toEqual(hash);
  expect(hashPairingCode('ACDE3469')).not.toEqual(hash);
});

it('prefiks struk berurutan melewati Z dan ZZ', () => {
  expect([1, 26, 27, 52, 53, 702, 703].map(receiptPrefix)).toEqual([
    'A',
    'Z',
    'AA',
    'AZ',
    'BA',
    'ZZ',
    'AAA',
  ]);
});

it('prefiks yang pernah dipakai dilewati', () => {
  expect(nextReceiptPrefix(new Set())).toBe('A');
  expect(nextReceiptPrefix(new Set(['A', 'B', 'KASIR']))).toBe('C');
});
