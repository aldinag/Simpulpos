import { createHash, randomBytes } from 'node:crypto';

const UUID = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const PATTERN = new RegExp(`^(${UUID})\\.[A-Za-z0-9_-]{43}$`);

export const sha256 = (value: string) => createHash('sha256').update(value).digest();

/**
 * Refresh token dan device token: `<tenant_id>.<256 bit acak>`. Hanya hash-nya yang disimpan.
 * Tenant ikut di dalam token agar pencariannya bisa berjalan di bawah RLS; mengubahnya
 * tidak berguna karena hash seluruh token ikut berubah.
 */
export function createOpaqueToken(tenantId: string) {
  const token = `${tenantId}.${randomBytes(32).toString('base64url')}`;
  return { token, hash: sha256(token) };
}

export function parseOpaqueToken(token: string): { tenantId: string; hash: Buffer } | null {
  const tenantId = PATTERN.exec(token)?.[1];
  return tenantId ? { tenantId, hash: sha256(token) } : null;
}
