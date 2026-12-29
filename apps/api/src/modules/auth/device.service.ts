import { randomUUID } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import type { PoolClient } from 'pg';
import { writeAudit } from '../../common/audit.js';
import { createOpaqueToken } from '../../common/crypto/opaque-token.js';
import { Database } from '../../common/database.js';
import { forbidden, notFound, ProblemException } from '../../common/http/problem.js';
import { generatePairingCode, hashPairingCode, nextReceiptPrefix } from './pairing-code.js';
import type { Principal } from './principal.js';
import { ipSubject, RateLimiter } from './rate-limiter.js';
import { SessionService } from './session.service.js';

const MANAGE = 'device.manage';
const CODE_TTL_SECONDS = 10 * 60;
const REGISTER_LIMIT = 10;
const REGISTER_WINDOW_SECONDS = 15 * 60;

type Device = Schemas['Device'];
type DeviceRow = Omit<Device, 'last_seen_at' | 'created_at'> & {
  last_seen_at: Date | null;
  created_at: Date;
};

const SELECT_DEVICE = `
  SELECT d.id, d.name, d.platform, d.app_version, d.receipt_prefix, d.status, d.last_seen_at,
         d.created_at, json_build_object('id', o.id, 'code', o.code, 'name', o.name) AS outlet
  FROM devices d JOIN outlets o ON o.id = d.outlet_id`;

const toDevice = (row: DeviceRow): Device => ({
  ...row,
  last_seen_at: row.last_seen_at?.toISOString() ?? null,
  created_at: row.created_at.toISOString(),
});

export interface Registration {
  code: string;
  platform: Device['platform'];
  app_version: string;
}

@Injectable()
export class DeviceService {
  constructor(
    @Inject(Database) private readonly db: Database,
    @Inject(SessionService) private readonly sessions: SessionService,
    @Inject(RateLimiter) private readonly limiter: RateLimiter,
  ) {}

  async createPairingCode(
    principal: Principal,
    outletId: string,
    deviceName: string,
    ip: string,
  ): Promise<Schemas['PairingCode']> {
    this.requireManager(principal);
    const code = generatePairingCode();
    return this.db.withTenant(principal.tenantId, async (tx) => {
      // Baris outlet dikunci, supaya dua kode yang dibuat bersamaan tidak berprefiks sama.
      const outlet = await tx.query<{ archived: boolean }>(
        `SELECT archived_at IS NOT NULL AS archived FROM outlets
         WHERE id = $1 FOR NO KEY UPDATE`,
        [outletId],
      );
      if (!outlet.rows[0]) throw notFound();
      if (!principal.can(MANAGE, outletId)) throw forbidden();
      if (outlet.rows[0].archived) throw notFound();

      const used = await tx.query<{ receipt_prefix: string }>(
        `SELECT receipt_prefix FROM devices WHERE outlet_id = $1
         UNION SELECT receipt_prefix FROM device_pairing_codes WHERE outlet_id = $1`,
        [outletId],
      );
      const prefix = nextReceiptPrefix(new Set(used.rows.map((row) => row.receipt_prefix)));
      const { rows } = await tx.query<{ id: string; expires_at: Date }>(
        `INSERT INTO device_pairing_codes
           (outlet_id, code_hash, device_name, receipt_prefix, created_by, expires_at)
         VALUES ($1, $2, $3, $4, $5, now() + make_interval(secs => $6))
         RETURNING id, expires_at`,
        [outletId, hashPairingCode(code), deviceName, prefix, principal.userId, CODE_TTL_SECONDS],
      );
      const created = rows[0]!;
      await writeAudit(tx, {
        action: 'device.pairing_code_created',
        entityType: 'device_pairing_code',
        entityId: created.id,
        actorUserId: principal.userId,
        deviceId: principal.deviceId,
        ip,
        after: { outlet_id: outletId, device_name: deviceName, receipt_prefix: prefix },
      });
      return { code, expires_at: created.expires_at.toISOString() };
    });
  }

  async register(input: Registration, ip: string): Promise<Schemas['RegisteredDevice']> {
    await this.limiter.hit('pairing-ip', ipSubject(ip), REGISTER_LIMIT, REGISTER_WINDOW_SECONDS);
    const registered = await this.redeem(input, ip);
    if (!registered) {
      throw new ProblemException(
        400,
        'PAIRING_CODE_INVALID',
        'Kode pairing salah atau sudah tidak berlaku',
      );
    }
    // Kodenya sudah terpakai: Redis yang mati saat ini tidak boleh menghilangkan tokennya.
    await this.limiter.refund('pairing-ip', ipSubject(ip)).catch(() => undefined);
    return registered;
  }

  async list(principal: Principal): Promise<Schemas['DeviceList']> {
    this.requireManager(principal);
    const { rows } = await this.db.withTenant(principal.tenantId, (tx) =>
      tx.query<DeviceRow>(`${SELECT_DEVICE} ORDER BY o.code, d.created_at, d.id`),
    );
    return { data: rows.filter((row) => principal.can(MANAGE, row.outlet.id)).map(toDevice) };
  }

  async rename(principal: Principal, id: string, name: string, ip: string): Promise<Device> {
    return this.db.withTenant(principal.tenantId, async (tx) => {
      const before = await this.lockManaged(tx, principal, id);
      await tx.query('UPDATE devices SET name = $2 WHERE id = $1', [id, name]);
      await writeAudit(tx, {
        action: 'device.renamed',
        entityType: 'device',
        entityId: id,
        actorUserId: principal.userId,
        deviceId: principal.deviceId,
        ip,
        before: { name: before.name },
        after: { name },
      });
      const { rows } = await tx.query<DeviceRow>(`${SELECT_DEVICE} WHERE d.id = $1`, [id]);
      return toDevice(rows[0]!);
    });
  }

  async revoke(principal: Principal, id: string, ip: string) {
    await this.db.withTenant(principal.tenantId, async (tx) => {
      const { status } = await this.lockManaged(tx, principal, id);
      if (status === 'revoked') return;
      await tx.query("UPDATE devices SET status = 'revoked' WHERE id = $1", [id]);
      await this.sessions.revokeForDevice(tx, id);
      await writeAudit(tx, {
        action: 'device.revoked',
        entityType: 'device',
        entityId: id,
        actorUserId: principal.userId,
        deviceId: principal.deviceId,
        ip,
      });
    });
  }

  /** null untuk kode yang salah, kedaluwarsa, atau sudah dipakai, tanpa membedakannya. */
  private async redeem(input: Registration, ip: string) {
    const codeHash = hashPairingCode(input.code);
    const found = await this.db.query<{ tenant_id: string | null }>(
      'SELECT auth_find_pairing_tenant($1) AS tenant_id',
      [codeHash],
    );
    const tenantId = found.rows[0]?.tenant_id;
    if (!tenantId) return null;

    return this.db.withTenant(tenantId, async (tx) => {
      // Satu UPDATE bersyarat: dari dua tablet yang bersamaan, yang kedua mendapat 0 baris.
      const { rows } = await tx.query<{
        id: string;
        device_name: string;
        receipt_prefix: string;
        outlet: Schemas['OutletRef'];
        tenant: Schemas['RegisteredDevice']['tenant'];
      }>(
        `UPDATE device_pairing_codes c SET used_at = now()
         FROM outlets o, tenants t, users u
         WHERE c.code_hash = $1 AND c.used_at IS NULL AND c.expires_at > now()
           AND o.id = c.outlet_id AND o.archived_at IS NULL
           AND t.id = c.tenant_id AND t.status = 'active'
           AND u.id = c.created_by AND u.status = 'active'
         RETURNING c.id, c.device_name, c.receipt_prefix,
                   json_build_object('id', o.id, 'code', o.code, 'name', o.name) AS outlet,
                   json_build_object('id', t.id, 'name', t.name) AS tenant`,
        [codeHash],
      );
      const pairing = rows[0];
      if (!pairing) return null;

      const deviceId = randomUUID();
      const { token, hash } = createOpaqueToken(tenantId, deviceId);
      await tx.query(
        `INSERT INTO devices
           (id, outlet_id, name, platform, app_version, receipt_prefix, token_hash, last_seen_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, now())`,
        [
          deviceId,
          pairing.outlet.id,
          pairing.device_name,
          input.platform,
          input.app_version,
          pairing.receipt_prefix,
          hash,
        ],
      );
      await tx.query('UPDATE device_pairing_codes SET device_id = $2 WHERE id = $1', [
        pairing.id,
        deviceId,
      ]);
      await writeAudit(tx, {
        action: 'device.registered',
        entityType: 'device',
        entityId: deviceId,
        actorUserId: null,
        actorType: 'system',
        deviceId,
        ip,
        after: { pairing_code_id: pairing.id, platform: input.platform },
      });
      return {
        device_token: token,
        device: {
          id: deviceId,
          name: pairing.device_name,
          receipt_prefix: pairing.receipt_prefix,
        },
        outlet: pairing.outlet,
        tenant: pairing.tenant,
      };
    });
  }

  private requireManager(principal: Principal) {
    if (!principal.canSomewhere(MANAGE)) throw forbidden();
  }

  private async lockManaged(tx: PoolClient, principal: Principal, id: string) {
    this.requireManager(principal);
    const { rows } = await tx.query<{ outlet_id: string; name: string; status: string }>(
      'SELECT outlet_id, name, status FROM devices WHERE id = $1 FOR NO KEY UPDATE',
      [id],
    );
    const device = rows[0];
    if (!device) throw notFound();
    if (!principal.can(MANAGE, device.outlet_id)) throw forbidden();
    return device;
  }
}
