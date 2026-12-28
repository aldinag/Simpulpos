import { type CanActivate, type ExecutionContext, Inject, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { errors } from 'jose';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { ProblemException } from '../../common/http/problem.js';
import { type AuthedRequest, PERMISSION, PUBLIC } from './decorators.js';
import { SessionService } from './session.service.js';

export const unauthenticated = () =>
  new ProblemException(401, 'UNAUTHENTICATED', 'Perlu login kembali');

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
    if (permission && !principal.can(permission)) {
      throw new ProblemException(403, 'FORBIDDEN', 'Tidak punya izin');
    }
    return true;
  }
}
