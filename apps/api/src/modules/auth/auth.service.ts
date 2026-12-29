import { setTimeout as sleep } from 'node:timers/promises';
import { Inject, Injectable } from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import { writeAudit } from '../../common/audit.js';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { verifySecret } from '../../common/crypto/secret-hash.js';
import { Database } from '../../common/database.js';
import { ProblemException } from '../../common/http/problem.js';
import { unauthenticated } from './auth.guard.js';
import type { Principal } from './principal.js';
import { ipSubject, RateLimiter } from './rate-limiter.js';
import { SessionService } from './session.service.js';

const ACCESS_TTL_SECONDS = 15 * 60;
const LOGIN_LIMIT = 10;
const LOGIN_WINDOW_SECONDS = 15 * 60;
/** Semua login gagal dijawab paling cepat setelah ini, agar durasinya tidak membocorkan email. */
const FAILED_LOGIN_MS = 400;

interface Issued {
  body: Schemas['AccessToken'];
  refreshToken?: string;
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(Database) private readonly db: Database,
    @Inject(AccessTokens) private readonly tokens: AccessTokens,
    @Inject(SessionService) private readonly sessions: SessionService,
    @Inject(RateLimiter) private readonly limiter: RateLimiter,
  ) {}

  async login(email: string, password: string, ip: string): Promise<Issued> {
    const account = email.toLowerCase();
    await this.limiter.hit('login-ip', ipSubject(ip), LOGIN_LIMIT, LOGIN_WINDOW_SECONDS);
    await this.limiter.hit('login-email', account, LOGIN_LIMIT, LOGIN_WINDOW_SECONDS);

    const earliestFailure = sleep(FAILED_LOGIN_MS);
    const session = await this.authenticate(account, password, ip);
    if (!session) {
      await earliestFailure;
      throw new ProblemException(401, 'INVALID_CREDENTIALS', 'Email atau password salah');
    }

    await this.limiter.refund('login-ip', ipSubject(ip));
    await this.limiter.reset('login-email', account);
    return this.issue(session);
  }

  async refresh(token: string | undefined, ip: string): Promise<Issued> {
    const session = token ? await this.sessions.refresh(token, ip) : null;
    if (!session) throw unauthenticated();
    return this.issue(session);
  }

  async logout(principal: Principal, ip: string) {
    await this.db.withTenant(principal.tenantId, async (tx) => {
      await this.sessions.revoke(tx, principal.sessionId);
      await writeAudit(tx, {
        action: 'auth.logout',
        entityType: 'auth_session',
        entityId: principal.sessionId,
        actorUserId: principal.userId,
        deviceId: principal.deviceId,
        ip,
      });
    });
  }

  async me(principal: Principal): Promise<Schemas['Me']> {
    return this.db.withTenant(principal.tenantId, async (tx) => {
      const user = await tx.query(
        `SELECT u.id, u.full_name, u.email, t.id AS tenant_id, t.name AS tenant_name, t.timezone
         FROM users u JOIN tenants t ON t.id = u.tenant_id WHERE u.id = $1`,
        [principal.userId],
      );
      const outlets = await tx.query<Schemas['OutletRef']>(
        'SELECT id, code, name FROM outlets WHERE archived_at IS NULL ORDER BY code',
      );
      const row = user.rows[0];
      const reachable = (id: string) =>
        principal.outletId
          ? id === principal.outletId
          : principal.grants.some((g) => g.outletId === null || g.outletId === id);
      return {
        user: { id: row.id, full_name: row.full_name, email: row.email },
        tenant: { id: row.tenant_id, name: row.tenant_name, timezone: row.timezone },
        outlets: outlets.rows.filter((outlet) => reachable(outlet.id)),
        grants: principal.grants.map((g) => ({
          outlet_id: g.outletId,
          permissions: g.permissions,
        })),
      };
    });
  }

  private async authenticate(email: string, password: string, ip: string) {
    const found = await this.db.query<{ tenant_id: string; user_id: string }>(
      'SELECT tenant_id, user_id FROM auth_find_login($1)',
      [email],
    );
    const account = found.rows[0];
    const hash = account
      ? await this.db.withTenant(account.tenant_id, async (tx) => {
          const { rows } = await tx.query<{ password_hash: string | null }>(
            `SELECT u.password_hash FROM users u
             JOIN tenants t ON t.id = u.tenant_id AND t.status = 'active'
             WHERE u.id = $1 AND u.status = 'active'`,
            [account.user_id],
          );
          return rows[0]?.password_hash ?? null;
        })
      : null;

    // Di luar transaksi: hashing sengaja lambat dan tidak boleh menahan koneksi database.
    const valid = await verifySecret(password, hash);
    if (!account) return null;
    const { tenant_id: tenantId, user_id: userId } = account;

    return this.db.withTenant(tenantId, async (tx) => {
      // Memastikan user belum dinonaktifkan atau berganti password selama hash dihitung.
      const updated = valid
        ? await tx.query(
            `UPDATE users SET last_login_at = now()
             WHERE id = $1 AND status = 'active' AND password_hash = $2`,
            [userId, hash],
          )
        : null;
      const ok = updated?.rowCount === 1;
      await writeAudit(tx, {
        action: ok ? 'auth.login' : 'auth.login_failed',
        entityType: 'user',
        entityId: userId,
        actorUserId: ok ? userId : null,
        ip,
      });
      if (!ok) return null;
      const session = await this.sessions.createWebSession(tx, tenantId, userId);
      return { ...session, tenantId, userId };
    });
  }

  private async issue(session: {
    userId: string;
    tenantId: string;
    sessionId: string;
    refreshToken?: string;
  }): Promise<Issued> {
    const accessToken = await this.tokens.sign(
      { sub: session.userId, tid: session.tenantId, sid: session.sessionId },
      ACCESS_TTL_SECONDS,
    );
    return {
      body: { access_token: accessToken, expires_in: ACCESS_TTL_SECONDS },
      refreshToken: session.refreshToken,
    };
  }
}
