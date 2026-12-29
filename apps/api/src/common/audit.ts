import type { PoolClient } from 'pg';

export interface AuditEntry {
  action: string;
  entityType: string;
  entityId: string;
  actorUserId: string | null;
  actorType?: 'user' | 'system';
  deviceId?: string | null;
  ip?: string;
  before?: Record<string, unknown>;
  after?: Record<string, unknown>;
}

/** Ditulis dalam transaksi yang sama dengan perubahannya. Jangan pernah menyertakan rahasia. */
export async function writeAudit(tx: PoolClient, entry: AuditEntry) {
  await tx.query(
    `INSERT INTO audit_logs (action, entity_type, entity_id, actor_user_id, actor_type, device_id,
                             ip_address, before_data, after_data)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`,
    [
      entry.action,
      entry.entityType,
      entry.entityId,
      entry.actorUserId,
      entry.actorType ?? 'user',
      entry.deviceId ?? null,
      entry.ip ?? null,
      entry.before ?? null,
      entry.after ?? null,
    ],
  );
}
