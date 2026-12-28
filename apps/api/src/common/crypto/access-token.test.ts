import { SignJWT, UnsecuredJWT } from 'jose';
import { afterEach, expect, it, vi } from 'vitest';
import { AccessTokens } from './access-token.js';

const id = (n: number) => `10000000-0000-0000-0000-00000000000${n}`;
const claims = { sub: id(1), tid: id(2), sid: id(3) };
const secret = 'x'.repeat(32);
const tokens = new AccessTokens(secret);

afterEach(() => {
  vi.useRealTimers();
});

it('mengembalikan klaim yang ditandatangani', async () => {
  expect(await tokens.verify(await tokens.sign(claims, 60))).toEqual(claims);
});

it('menolak token kedaluwarsa', async () => {
  const token = await tokens.sign(claims, 60);
  vi.useFakeTimers({ now: Date.now() + 61_000 });
  await expect(tokens.verify(token)).rejects.toMatchObject({ code: 'ERR_JWT_EXPIRED' });
});

it('menolak kunci lain, algoritma lain, dan token tanpa tanda tangan', async () => {
  await expect(
    tokens.verify(await new AccessTokens('y'.repeat(32)).sign(claims, 60)),
  ).rejects.toThrow();
  const hs512 = await new SignJWT(claims)
    .setProtectedHeader({ alg: 'HS512' })
    .setIssuer('simpul')
    .setExpirationTime('60s')
    .sign(new TextEncoder().encode(secret.repeat(2)));
  await expect(tokens.verify(hs512)).rejects.toMatchObject({ code: 'ERR_JOSE_ALG_NOT_ALLOWED' });
  const none = new UnsecuredJWT(claims).setIssuer('simpul').setExpirationTime('60s').encode();
  await expect(tokens.verify(none)).rejects.toThrow();
});

it('menolak token tanpa masa berlaku', async () => {
  const token = await new SignJWT(claims)
    .setProtectedHeader({ alg: 'HS256' })
    .setIssuer('simpul')
    .sign(new TextEncoder().encode(secret));
  await expect(tokens.verify(token)).rejects.toThrow(/exp/);
});

it('menolak secret yang terlalu pendek', () => {
  expect(() => new AccessTokens('pendek')).toThrow(/32 byte/);
});
