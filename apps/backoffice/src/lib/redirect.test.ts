import { expect, it } from 'vitest';
import { loginPath, safeNext } from './redirect';

it.each(['/perangkat', '/perangkat?a=1&b=2#c', '/'])('menerima halaman internal %s', (path) => {
  expect(safeNext(path)).toBe(path);
});

it.each([
  null,
  '',
  'perangkat',
  'https://situs.lain',
  'javascript:alert(1)',
  '//situs.lain',
  '///situs.lain',
  '/\\situs.lain',
  '/\t/situs.lain',
  '/\n//situs.lain',
  '/.//situs.lain',
  '/x/..//situs.lain',
  '/login',
  '/login?next=/login',
])('menolak %j', (value) => {
  expect(safeNext(value)).toBe('/');
});

it('membawa halaman asal ke halaman login', () => {
  expect(loginPath('/perangkat?a=1')).toBe('/login?next=%2Fperangkat%3Fa%3D1');
  expect(loginPath('/')).toBe('/login');
});
