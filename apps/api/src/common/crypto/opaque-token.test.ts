import { expect, it } from 'vitest';
import { createOpaqueToken, parseOpaqueToken } from './opaque-token.js';

const TENANT = '10000000-0000-0000-0000-000000000001';
const ID = '20000000-0000-0000-0000-000000000001';

it('token yang dibuat bisa dibaca kembali dan selalu unik', () => {
  const { token, hash } = createOpaqueToken(TENANT, ID);
  expect(parseOpaqueToken(token)).toEqual({ tenantId: TENANT, id: ID, hash });
  expect(createOpaqueToken(TENANT, ID).token).not.toBe(token);
});

it.each(['', TENANT, `${TENANT}.${ID}.pendek`, `bukan-uuid.${ID}.${'a'.repeat(43)}`])(
  'menolak format yang salah: %j',
  (token) => expect(parseOpaqueToken(token)).toBeNull(),
);
