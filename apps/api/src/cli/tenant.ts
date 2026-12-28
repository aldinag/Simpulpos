import { randomBytes, randomUUID } from 'node:crypto';
import { writeAudit } from '../common/audit.js';
import { hashSecret } from '../common/crypto/secret-hash.js';
import type { Database } from '../common/database.js';
import { SYSTEM_ROLES } from '../modules/auth/index.js';

export interface NewTenant {
  name: string;
  businessType: 'retail' | 'fnb' | 'hybrid';
  outletCode: string;
  outletName: string;
  ownerName: string;
  ownerEmail: string;
}

const generatePassword = () => randomBytes(15).toString('base64url');

/** Membuat bisnis, satu outlet dengan lokasi stok, peran bawaan, dan akun Owner. */
export async function createTenant(db: Database, input: NewTenant) {
  const tenantId = randomUUID();
  const password = generatePassword();
  const passwordHash = await hashSecret(password);

  await db.withTenant(tenantId, async (tx) => {
    await tx.query('INSERT INTO tenants (id, name, business_type) VALUES ($1, $2, $3)', [
      tenantId,
      input.name,
      input.businessType,
    ]);
    const outlet = await tx.query<{ id: string }>(
      'INSERT INTO outlets (code, name) VALUES ($1, $2) RETURNING id',
      [input.outletCode, input.outletName],
    );
    await tx.query(
      `INSERT INTO locations (outlet_id, code, name, type) VALUES ($1, $2, $3, 'store')`,
      [outlet.rows[0]!.id, `${input.outletCode}-STORE`, `${input.outletName} - Toko`],
    );
    for (const role of SYSTEM_ROLES) {
      await tx.query(
        'INSERT INTO roles (code, name, permissions, is_system) VALUES ($1, $2, $3, true)',
        [role.code, role.name, role.permissions],
      );
    }
    const owner = await tx.query<{ id: string }>(
      'INSERT INTO users (full_name, email, password_hash) VALUES ($1, $2, $3) RETURNING id',
      [input.ownerName, input.ownerEmail, passwordHash],
    );
    await tx.query(
      `INSERT INTO user_roles (user_id, role_id) SELECT $1, id FROM roles WHERE code = 'owner'`,
      [owner.rows[0]!.id],
    );
  });
  return { tenantId, password };
}

/** Mengganti password dan mengeluarkan user dari semua sesi back office. */
export async function resetPassword(db: Database, email: string) {
  const found = await db.query<{ tenant_id: string; user_id: string }>(
    'SELECT tenant_id, user_id FROM auth_find_login($1)',
    [email],
  );
  const account = found.rows[0];
  if (!account) throw new Error(`Tidak ada user dengan email ${email}`);

  const password = generatePassword();
  const passwordHash = await hashSecret(password);
  await db.withTenant(account.tenant_id, async (tx) => {
    await tx.query('UPDATE users SET password_hash = $2 WHERE id = $1', [
      account.user_id,
      passwordHash,
    ]);
    await tx.query(
      `UPDATE auth_sessions SET revoked_at = now()
       WHERE user_id = $1 AND device_id IS NULL AND revoked_at IS NULL`,
      [account.user_id],
    );
    await writeAudit(tx, {
      action: 'user.password_reset',
      entityType: 'user',
      entityId: account.user_id,
      actorUserId: null,
      actorType: 'system',
    });
  });
  return { password };
}
