import { createHash, randomBytes } from 'node:crypto';

const UUID = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const PATTERN = new RegExp(`^(${UUID})\\.(${UUID})\\.[A-Za-z0-9_-]{43}$`);

export const sha256 = (value: string) => createHash('sha256').update(value).digest();

/**
 * Refresh token dan device token: `<tenant_id>.<id sesi/perangkat>.<256 bit acak>`.
 * Hanya hash-nya yang disimpan. Tenant ikut di dalam token agar pencariannya bisa berjalan
 * di bawah RLS, dan id-nya membuat token lama tetap dikenali sebagai milik sesi yang sama.
 */
export function createOpaqueToken(tenantId: string, id: string) {
  const token = `${tenantId}.${id}.${randomBytes(32).toString('base64url')}`;
  return { token, hash: sha256(token) };
}

export function parseOpaqueToken(token: string) {
  const match = PATTERN.exec(token);
  return match ? { tenantId: match[1]!, id: match[2]!, hash: sha256(token) } : null;
}
