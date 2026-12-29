import { randomUUID } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { writeAudit } from '../../common/audit.js';
import type { AccessClaims } from '../../common/crypto/access-token.js';
import {
  createOpaqueToken,
  deriveNextToken,
  parseOpaqueToken,
} from '../../common/crypto/opaque-token.js';
import { Database } from '../../common/database.js';
import { AUTH_OPTIONS, type AuthOptions } from './auth.options.js';
import { type DeviceContext, type Grant, Principal } from './principal.js';

export const REFRESH_TTL_SECONDS = 30 * 24 * 60 * 60;
export const CASHIER_TTL_SECONDS = 12 * 60 * 60;
/** Dua tab bisa me-refresh bersamaan dengan token yang sama. */
const REUSE_GRACE_SECONDS = 10;

interface Refreshed {
  userId: string;
  tenantId: string;
  sessionId: string;
  refreshToken: string;
}

@Injectable()
export class SessionService {
  constructor(
    @Inject(Database) private readonly db: Database,
    @Inject(AUTH_OPTIONS) private readonly options: AuthOptions,
  ) {}

  async createWebSession(tx: PoolClient, tenantId: string, userId: string) {
    const sessionId = randomUUID();
    const { token, hash } = createOpaqueToken(tenantId, sessionId);
    await tx.query(
      `INSERT INTO auth_sessions (id, user_id, refresh_hash, expires_at)
       VALUES ($1, $2, $3, now() + make_interval(secs => $4))`,
      [sessionId, userId, hash, REFRESH_TTL_SECONDS],
    );
    return { sessionId, refreshToken: token };
  }

  /**
   * Satu perangkat hanya punya satu sesi kasir. Pemanggil harus sudah mengunci baris
   * perangkatnya, supaya dua login bersamaan tidak sama-sama aktif.
   */
  async createCashierSession(tx: PoolClient, deviceId: string, userId: string) {
    await this.revokeForDevice(tx, deviceId);
    const sessionId = randomUUID();
    await tx.query(
      `INSERT INTO auth_sessions (id, user_id, device_id, expires_at)
       VALUES ($1, $2, $3, now() + make_interval(secs => $4))`,
      [sessionId, userId, deviceId, CASHIER_TTL_SECONDS],
    );
    return sessionId;
  }

  async revokeForDevice(tx: PoolClient, deviceId: string) {
    await tx.query(
      'UPDATE auth_sessions SET revoked_at = now() WHERE device_id = $1 AND revoked_at IS NULL',
      [deviceId],
    );
  }

  /** null bila tokennya salah, perangkatnya dicabut, atau bisnisnya tidak aktif. */
  async loadDevice(token: string): Promise<DeviceContext | null> {
    const parsed = parseOpaqueToken(token);
    if (!parsed) return null;
    const { tenantId, id, hash } = parsed;
    return this.db.withTenant(tenantId, async (tx) => {
      const { rows } = await tx.query<{
        name: string;
        receipt_prefix: string;
        outlet: DeviceContext['outlet'];
        is_stale: boolean;
      }>(
        `SELECT d.name, d.receipt_prefix,
                json_build_object('id', o.id, 'code', o.code, 'name', o.name) AS outlet,
                coalesce(d.last_seen_at < now() - interval '1 minute', true) AS is_stale
         FROM devices d
         JOIN outlets o ON o.id = d.outlet_id
         JOIN tenants t ON t.id = d.tenant_id AND t.status = 'active'
         WHERE d.id = $1 AND d.token_hash = $2 AND d.status = 'active'`,
        [id, hash],
      );
      const row = rows[0];
      if (!row) return null;
      if (row.is_stale) {
        await tx.query('UPDATE devices SET last_seen_at = now() WHERE id = $1', [id]);
      }
      return {
        id,
        tenantId,
        name: row.name,
        receiptPrefix: row.receipt_prefix,
        outlet: row.outlet,
      };
    });
  }

  /** null bila sesi, user, bisnis, atau perangkatnya sudah tidak aktif. */
  async loadPrincipal(claims: AccessClaims): Promise<Principal | null> {
    const row = await this.db.withTenant(claims.tid, async (tx) => {
      const { rows } = await tx.query<{
        device_id: string | null;
        outlet_id: string | null;
        grants: Grant[];
      }>(
        `SELECT s.device_id, d.outlet_id,
                (SELECT coalesce(json_agg(json_build_object(
                          'outletId', ur.outlet_id, 'permissions', r.permissions)), '[]')
                 FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                 WHERE ur.user_id = u.id) AS grants
         FROM auth_sessions s
         JOIN users u ON u.id = s.user_id AND u.status = 'active'
         JOIN tenants t ON t.id = s.tenant_id AND t.status = 'active'
         LEFT JOIN devices d ON d.id = s.device_id
         WHERE s.id = $1 AND s.user_id = $2
           AND s.revoked_at IS NULL AND s.expires_at > now()
           AND (s.device_id IS NULL OR d.status = 'active')`,
        [claims.sid, claims.sub],
      );
      return rows[0];
    });
    return row
      ? new Principal(claims.sub, claims.tid, claims.sid, row.device_id, row.outlet_id, row.grants)
      : null;
  }

  async refresh(token: string, ip: string): Promise<Refreshed | null> {
    const parsed = parseOpaqueToken(token);
    if (!parsed) return null;
    const { tenantId, id: sessionId, hash } = parsed;
    const next = deriveNextToken(token, tenantId, sessionId, this.options.jwtSecret);

    // Hasil dikembalikan, bukan dilempar, supaya pencabutan di bawah tetap ter-commit.
    return this.db.withTenant(tenantId, async (tx) => {
      const { rows } = await tx.query<{
        user_id: string;
        is_current: boolean;
        in_grace: boolean;
      }>(
        `SELECT s.user_id, s.refresh_hash = $2 AS is_current,
                coalesce(s.previous_refresh_hash = $2 AND s.refresh_hash = $4
                  AND s.rotated_at > now() - make_interval(secs => $3), false) AS in_grace
         FROM auth_sessions s
         JOIN users u ON u.id = s.user_id AND u.status = 'active'
         JOIN tenants t ON t.id = s.tenant_id AND t.status = 'active'
         WHERE s.id = $1 AND s.device_id IS NULL
           AND s.revoked_at IS NULL AND s.expires_at > now()
         FOR UPDATE OF s`,
        [sessionId, hash, REUSE_GRACE_SECONDS, next.hash],
      );
      const session = rows[0];
      if (!session) return null;
      const result = {
        userId: session.user_id,
        tenantId,
        sessionId,
        refreshToken: next.token,
      };

      if (session.is_current) {
        await tx.query(
          `UPDATE auth_sessions
           SET refresh_hash = $2, previous_refresh_hash = refresh_hash, rotated_at = now(),
               expires_at = now() + make_interval(secs => $3)
           WHERE id = $1`,
          [sessionId, next.hash, REFRESH_TTL_SECONDS],
        );
        return result;
      }
      // Tab lain, atau jawaban pertama tidak sampai: keduanya mendapat token pengganti yang sama.
      if (session.in_grace) return result;

      // Token yang sudah diganti dipakai lagi: kemungkinan salinannya dicuri.
      await this.revoke(tx, sessionId);
      await writeAudit(tx, {
        action: 'auth.refresh_reused',
        entityType: 'auth_session',
        entityId: sessionId,
        actorUserId: session.user_id,
        ip,
      });
      return null;
    });
  }

  async revoke(tx: PoolClient, sessionId: string) {
    await tx.query(
      'UPDATE auth_sessions SET revoked_at = now() WHERE id = $1 AND revoked_at IS NULL',
      [sessionId],
    );
  }
}
