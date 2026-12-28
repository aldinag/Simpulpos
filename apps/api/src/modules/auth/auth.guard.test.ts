import 'reflect-metadata';
import type { AddressInfo } from 'node:net';
import { Controller, Get, type INestApplication } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { Test } from '@nestjs/testing';
import { afterAll, beforeAll, expect, it } from 'vitest';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { ProblemFilter } from '../../common/http/problem.js';
import { AuthGuard } from './auth.guard.js';
import { CurrentPrincipal, RequirePermission } from './decorators.js';
import { Principal } from './principal.js';
import { SessionService } from './session.service.js';

const id = (n: number) => `10000000-0000-0000-0000-00000000000${n}`;
const tokens = new AccessTokens('x'.repeat(32));
let permissions: string[] = [];

@Controller()
class ProbeController {
  @RequirePermission('device.manage')
  @Get('devices')
  devices(@CurrentPrincipal() principal: Principal) {
    return { user: principal.userId };
  }
}

let app: INestApplication;
let request: () => Promise<Response>;

beforeAll(async () => {
  const sessions: Pick<SessionService, 'loadPrincipal'> = {
    loadPrincipal: async (c) =>
      new Principal(c.sub, c.tid, c.sid, null, null, [{ outletId: null, permissions }]),
  };
  const module = await Test.createTestingModule({
    controllers: [ProbeController],
    providers: [
      { provide: APP_GUARD, useClass: AuthGuard },
      { provide: AccessTokens, useValue: tokens },
      { provide: SessionService, useValue: sessions },
    ],
  }).compile();
  app = module.createNestApplication({ logger: false });
  app.useGlobalFilters(new ProblemFilter());
  await app.listen(0, '127.0.0.1');
  const { port } = app.getHttpServer().address() as AddressInfo;
  const token = await tokens.sign({ sub: id(1), tid: id(2), sid: id(3) }, 60);
  request = () =>
    fetch(`http://127.0.0.1:${port}/devices`, { headers: { authorization: `Bearer ${token}` } });
});
afterAll(() => app.close());

it('menolak user yang login tetapi tidak punya izinnya', async () => {
  permissions = ['stock.read'];
  const res = await request();
  expect(res.status).toBe(403);
  expect(await res.json()).toMatchObject({ code: 'FORBIDDEN' });
});

it('meneruskan pengguna ke endpoint bila izinnya ada', async () => {
  permissions = ['device.manage'];
  const res = await request();
  expect(res.status).toBe(200);
  expect(await res.json()).toEqual({ user: id(1) });
});
