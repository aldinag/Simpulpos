import { randomInt } from 'node:crypto';
import { sha256 } from '../../common/crypto/opaque-token.js';

/** Tanpa 0/O, 1/I/L, 2/Z, 5/S, 8/B, dan U/V, yang mudah tertukar saat diketik ulang. */
const ALPHABET = '34679ACDEFGHJKMNPQRTVWXY';
const LENGTH = 8;

export const generatePairingCode = () =>
  Array.from({ length: LENGTH }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');

/** Hash kode apa pun cara pengguna mengetiknya: huruf kecil, spasi, atau tanda hubung. */
export const hashPairingCode = (input: string) =>
  sha256(input.replace(/[\s\p{Pd}]/gu, '').toUpperCase());

/** Urutan ke-n: 1 = A, 26 = Z, 27 = AA. */
export function receiptPrefix(n: number): string {
  let prefix = '';
  for (let rest = n; rest > 0; rest = Math.floor((rest - 1) / 26)) {
    prefix = String.fromCharCode(65 + ((rest - 1) % 26)) + prefix;
  }
  return prefix;
}

/** Prefiks pertama dalam urutan yang belum pernah dipakai. */
export function nextReceiptPrefix(used: ReadonlySet<string>): string {
  let n = 1;
  while (used.has(receiptPrefix(n))) n++;
  return receiptPrefix(n);
}
