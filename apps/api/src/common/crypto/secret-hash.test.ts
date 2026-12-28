import { expect, it } from 'vitest';
import { hashSecret, verifySecret } from './secret-hash.js';

it('menerima secret yang benar dan menolak yang salah', async () => {
  const hash = await hashSecret('rahasia');
  expect(hash).not.toContain('rahasia');
  expect(await verifySecret('rahasia', hash)).toBe(true);
  expect(await verifySecret('Rahasia', hash)).toBe(false);
  expect(await hashSecret('rahasia')).not.toBe(hash);
});

it('memverifikasi hash dari implementasi Argon2 referensi', async () => {
  // Vektor uji dari phc-winner-argon2 (test.c): m=65536, t=2, p=1.
  const hash =
    '$argon2id$v=19$m=65536,t=2,p=1$c29tZXNhbHQ$CTFhFdXPJO1aFaMaO6Mm5c8y7cJHAph8ArZWb2GRPPc';
  expect(await verifySecret('password', hash)).toBe(true);
});

it('menolak bila hash kosong atau tidak dikenal', async () => {
  expect(await verifySecret('apa saja', null)).toBe(false);
  expect(await verifySecret('apa saja', 'dev-placeholder-hash')).toBe(false);
});
