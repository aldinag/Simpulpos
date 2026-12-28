import { expect, it } from 'vitest';
import { createOpaqueToken, parseOpaqueToken } from './opaque-token.js';

const TENANT = '10000000-0000-0000-0000-000000000001';

it('token yang dibuat bisa dibaca kembali dan selalu unik', () => {
  const { token, hash } = createOpaqueToken(TENANT);
  expect(parseOpaqueToken(token)).toEqual({ tenantId: TENANT, hash });
  expect(createOpaqueToken(TENANT).token).not.toBe(token);
});

it.each(['', TENANT, `${TENANT}.pendek`, `bukan-uuid.${'a'.repeat(43)}`])(
  'menolak format yang salah: %j',
  (token) => expect(parseOpaqueToken(token)).toBeNull(),
);
