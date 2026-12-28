import {
  Body,
  Controller,
  Get,
  Header,
  HttpCode,
  Inject,
  Ip,
  Post,
  Req,
  Res,
} from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import type { CookieOptions, Request, Response } from 'express';
import { z } from 'zod';
import { ProblemException } from '../../common/http/problem.js';
import { validate } from '../../common/http/validate.js';
import { AUTH_OPTIONS, type AuthOptions } from './auth.options.js';
import { AuthService } from './auth.service.js';
import { CurrentPrincipal, Public } from './decorators.js';
import type { Principal } from './principal.js';
import { REFRESH_TTL_SECONDS } from './session.service.js';

const REFRESH_COOKIE = 'simpul_refresh';

const loginSchema = z.object({
  email: z.string().trim().min(3).max(254),
  password: z.string().min(1).max(200),
});

@Controller()
export class AuthController {
  private readonly cookie: CookieOptions;

  constructor(
    @Inject(AUTH_OPTIONS) private readonly options: AuthOptions,
    @Inject(AuthService) private readonly auth: AuthService,
  ) {
    this.cookie = {
      httpOnly: true,
      secure: options.webOrigin.startsWith('https:'),
      sameSite: 'strict',
      path: '/api/v1/auth',
    };
  }

  @Public()
  @Post('auth/login')
  @HttpCode(200)
  @Header('Cache-Control', 'no-store')
  async login(
    @Body(validate(loginSchema)) body: z.infer<typeof loginSchema>,
    @Ip() ip: string,
    @Res({ passthrough: true }) res: Response,
  ): Promise<Schemas['AccessToken']> {
    return this.respond(res, await this.auth.login(body.email, body.password, ip));
  }

  @Public()
  @Post('auth/refresh')
  @HttpCode(200)
  @Header('Cache-Control', 'no-store')
  async refresh(
    @Req() req: Request,
    @Ip() ip: string,
    @Res({ passthrough: true }) res: Response,
  ): Promise<Schemas['AccessToken']> {
    // Satu-satunya endpoint yang mengandalkan cookie, jadi satu-satunya yang rawan CSRF.
    if (req.get('origin') !== this.options.webOrigin) {
      throw new ProblemException(403, 'FORBIDDEN', 'Asal permintaan tidak dikenal');
    }
    const token = new RegExp(`(?:^|;\\s*)${REFRESH_COOKIE}=([^;]+)`).exec(
      req.get('cookie') ?? '',
    )?.[1];
    return this.respond(res, await this.auth.refresh(token, ip));
  }

  @Post('auth/logout')
  @HttpCode(204)
  async logout(
    @CurrentPrincipal() principal: Principal,
    @Ip() ip: string,
    @Res({ passthrough: true }) res: Response,
  ) {
    await this.auth.logout(principal, ip);
    res.clearCookie(REFRESH_COOKIE, this.cookie);
  }

  @Get('me')
  @Header('Cache-Control', 'no-store')
  me(@CurrentPrincipal() principal: Principal): Promise<Schemas['Me']> {
    return this.auth.me(principal);
  }

  private respond(res: Response, issued: Awaited<ReturnType<AuthService['login']>>) {
    if (issued.refreshToken) {
      res.cookie(REFRESH_COOKIE, issued.refreshToken, {
        ...this.cookie,
        maxAge: REFRESH_TTL_SECONDS * 1000,
      });
    }
    return issued.body;
  }
}
