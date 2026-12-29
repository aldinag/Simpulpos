import { Inject, Injectable } from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import { writeAudit } from '../../common/audit.js';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { hashSecret, verifySecret } from '../../common/crypto/secret-hash.js';
import { Database } from '../../common/database.js';
import { forbidden, notFound, ProblemException } from '../../common/http/problem.js';
import { deviceRevoked } from './auth.guard.js';
import type { DeviceContext, Principal } from './principal.js';
import { RateLimiter } from './rate-limiter.js';
import { CASHIER_TTL_SECONDS, SessionService } from './session.service.js';

const PIN_LIMIT = 5;
const PIN_LOCK_SECONDS = 5 * 60;

/** Kasir yang boleh login di outlet $1. Dipakai dengan `users u`. */
const ELIGIBLE = `u.status = 'active' AND u.pin_hash IS NOT NULL AND EXISTS (
  SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id
  WHERE ur.user_id = u.id AND (ur.outlet_id IS NULL OR ur.outlet_id = $1)
    AND r.permissions && ARRAY['pos.sell', '*'])`;

/**
 * Berubah setiap kali PIN diatur ulang, supaya tablet membuang verifier offline yang lama. Hash
 * dari hash Argon2id bersalt, jadi PIN tidak bisa ditebak darinya.
 */
const PIN_VERSION = `left(encode(sha256(convert_to(u.pin_hash, 'UTF8')), 'hex'), 32)`;

@Injectable()
export class PinService {
  constructor(
    @Inject(Database) private readonly db: Database,
    @Inject(AccessTokens) private readonly tokens: AccessTokens,
    @Inject(SessionService) private readonly sessions: SessionService,
    @Inject(RateLimiter) private readonly limiter: RateLimiter,
  ) {}

  async setPin(principal: Principal, userId: string, pin: string, ip: string) {
    // User berlaku untuk seluruh bisnis. `null` menolak izin per outlet dan sesi kasir, supaya
    // admin satu outlet atau pemegang tablet tidak bisa mengganti PIN Owner.
    if (!principal.can('user.manage', null)) throw forbidden();
    const hash = await hashSecret(pin);
    await this.db.withTenant(principal.tenantId, async (tx) => {
      const updated = await tx.query('UPDATE users SET pin_hash = $2 WHERE id = $1', [
        userId,
        hash,
      ]);
      if (updated.rowCount !== 1) throw notFound();
      await tx.query(
        `UPDATE auth_sessions SET revoked_at = now()
         WHERE user_id = $1 AND device_id IS NOT NULL AND revoked_at IS NULL`,
        [userId],
      );
      await writeAudit(tx, {
        action: 'user.pin_changed',
        entityType: 'user',
        entityId: userId,
        actorUserId: principal.userId,
        ip,
      });
    });
  }

  async cashiers(device: DeviceContext): Promise<Schemas['DeviceCashiers']> {
    const { rows } = await this.db.withTenant(device.tenantId, (tx) =>
      tx.query<Schemas['Cashier']>(
        `SELECT u.id, u.full_name, ${PIN_VERSION} AS pin_version FROM users u WHERE ${ELIGIBLE}
         ORDER BY lower(u.full_name), u.id`,
        [device.outlet.id],
      ),
    );
    return {
      device: { id: device.id, name: device.name, receipt_prefix: device.receiptPrefix },
      outlet: device.outlet,
      cashiers: rows,
    };
  }

  /** `userId` harus sudah huruf kecil, karena menjadi bagian dari kunci pembatas percobaan. */
  async login(
    device: DeviceContext,
    userId: string,
    pin: string,
    ip: string,
  ): Promise<Schemas['CashierSession']> {
    const subject = `${device.id}:${userId}`;
    await this.limiter.hit('pin', subject, PIN_LIMIT, PIN_LOCK_SECONDS, { lockout: true });

    const session = await this.authenticate(device, userId, pin, ip);
    if (!session) throw new ProblemException(401, 'INVALID_PIN', 'PIN salah');

    // Sesinya sudah dibuat: Redis yang mati saat ini tidak boleh menggagalkan login.
    await this.limiter.reset('pin', subject).catch(() => undefined);
    const accessToken = await this.tokens.sign(
      {
        sub: userId,
        tid: device.tenantId,
        sid: session.id,
        oid: device.outlet.id,
        did: device.id,
      },
      CASHIER_TTL_SECONDS,
    );
    return {
      access_token: accessToken,
      expires_in: CASHIER_TTL_SECONDS,
      user: { id: userId, full_name: session.fullName, pin_version: session.pinVersion },
      permissions: session.permissions,
    };
  }

  private async authenticate(device: DeviceContext, userId: string, pin: string, ip: string) {
    const outletId = device.outlet.id;
    const hash = await this.db.withTenant(device.tenantId, async (tx) => {
      const { rows } = await tx.query<{ pin_hash: string }>(
        `SELECT u.pin_hash FROM users u WHERE u.id = $2 AND ${ELIGIBLE}`,
        [outletId, userId],
      );
      return rows[0]?.pin_hash ?? null;
    });

    // Di luar transaksi: hashing sengaja lambat dan tidak boleh menahan koneksi database.
    const valid = await verifySecret(pin, hash);

    return this.db.withTenant(device.tenantId, async (tx) => {
      // Dikunci sampai selesai, supaya login lain dan pencabutan di perangkat ini bergiliran.
      const active = await tx.query(
        `SELECT 1 FROM devices WHERE id = $1 AND status = 'active' FOR NO KEY UPDATE`,
        [device.id],
      );
      if (active.rowCount !== 1) throw deviceRevoked();

      // Memastikan kasir masih berhak dan PIN-nya belum diganti selama hash dihitung.
      const updated = valid
        ? await tx.query<{ full_name: string; pin_version: string; permissions: string[] }>(
            `UPDATE users u SET last_login_at = now()
             WHERE u.id = $2 AND u.pin_hash = $3 AND ${ELIGIBLE}
             RETURNING u.full_name, ${PIN_VERSION} AS pin_version, ARRAY(
               SELECT DISTINCT p FROM user_roles ur JOIN roles r ON r.id = ur.role_id,
                 unnest(r.permissions) AS p
               WHERE ur.user_id = u.id AND (ur.outlet_id IS NULL OR ur.outlet_id = $1)
               ORDER BY p) AS permissions`,
            [outletId, userId, hash],
          )
        : null;
      const user = updated?.rows[0];
      await writeAudit(tx, {
        action: user ? 'auth.pin_login' : 'auth.pin_login_failed',
        entityType: 'user',
        entityId: userId,
        actorUserId: user ? userId : null,
        deviceId: device.id,
        ip,
      });
      if (!user) return null;
      const id = await this.sessions.createCashierSession(tx, device.id, userId);
      return {
        id,
        fullName: user.full_name,
        pinVersion: user.pin_version,
        permissions: user.permissions,
      };
    });
  }
}
