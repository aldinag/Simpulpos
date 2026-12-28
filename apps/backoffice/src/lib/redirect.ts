const ORIGIN = 'http://internal.invalid';

/** Tujuan setelah login. Apa pun selain halaman di aplikasi ini diganti dengan beranda. */
export function safeNext(value: string | null): string {
  if (!value?.startsWith('/')) return '/';
  let url: URL;
  try {
    url = new URL(value, ORIGIN);
  } catch {
    return '/';
  }
  const target = url.pathname + url.search + url.hash;
  // "/.//situs.lain" tetap satu origin, tetapi path hasilnya menjadi "//situs.lain".
  if (url.origin !== ORIGIN || target.startsWith('//')) return '/';
  return /^\/login(\/|$)/.test(url.pathname) ? '/' : target;
}

export function loginPath(from: string): string {
  const next = safeNext(from);
  return next === '/' ? '/login' : `/login?next=${encodeURIComponent(next)}`;
}
