import { type CanActivate, type ExecutionContext, Inject, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { errors } from 'jose';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { forbidden, ProblemException } from '../../common/http/problem.js';
import { type AuthedRequest, DEVICE, PERMISSION, PUBLIC } from './decorators.js';
import { SessionService } from './session.service.js';

export const unauthenticated = () =>
  new ProblemException(401, 'UNAUTHENTICATED', 'Perlu login kembali');

/** Tanda bagi tablet untuk kembali ke layar pairing, berbeda dari sesi kasir yang habis. */
export const deviceRevoked = () =>
  new ProblemException(401, 'DEVICE_REVOKED', 'Perangkat tidak terhubung lagi');

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(
    @Inject(Reflector) private readonly reflector: Reflector,
    @Inject(AccessTokens) private readonly tokens: AccessTokens,
    @Inject(SessionService) private readonly sessions: SessionService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const targets = [context.getHandler(), context.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(PUBLIC, targets)) return true;

    const req = context.switchToHttp().getRequest<AuthedRequest>();
    const token = /^Bearer (\S+)$/i.exec(req.get('authorization') ?? '')?.[1];
    if (!token) throw unauthenticated();

    if (this.reflector.getAllAndOverride<boolean>(DEVICE, targets)) {
      const device = await this.sessions.loadDevice(token);
      if (!device) throw deviceRevoked();
      req.device = device;
      return true;
    }

    const claims = await this.tokens.verify(token).catch((err: unknown) => {
      // Klien memakai kode ini sebagai tanda untuk memanggil /auth/refresh.
      if (err instanceof errors.JWTExpired) {
        throw new ProblemException(401, 'TOKEN_EXPIRED', 'Token kedaluwarsa');
      }
      throw unauthenticated();
    });

    const principal = await this.sessions.loadPrincipal(claims);
    if (!principal) throw unauthenticated();
    req.principal = principal;

    const permission = this.reflector.getAllAndOverride<string>(PERMISSION, targets);
    if (permission && !principal.can(permission)) throw forbidden();
    return true;
  }
}
