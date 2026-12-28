import 'reflect-metadata';
import type { AddressInfo } from 'node:net';
import { Body, Controller, Get, type INestApplication, Post } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { afterAll, beforeAll, expect, it } from 'vitest';
import { z } from 'zod';
import { ProblemException, ProblemFilter } from './problem.js';
import { validate } from './validate.js';

const schema = z.object({ pin: z.string().regex(/^\d{4,6}$/) });

@Controller()
class ProbeController {
  @Post('pin')
  pin(@Body(validate(schema)) body: z.infer<typeof schema>) {
    return { length: body.pin.length };
  }

  @Get('conflict')
  conflict() {
    throw new ProblemException(409, 'INVALID_STATE_TRANSITION', 'Sudah dipakai');
  }

  @Get('crash')
  crash() {
    throw new Error('password=rahasia');
  }
}

let app: INestApplication;
let base: string;

beforeAll(async () => {
  const module = await Test.createTestingModule({ controllers: [ProbeController] }).compile();
  app = module.createNestApplication({ logger: false });
  app.setGlobalPrefix('api/v1');
  app.useGlobalFilters(new ProblemFilter());
  await app.listen(0, '127.0.0.1');
  base = `http://127.0.0.1:${(app.getHttpServer().address() as AddressInfo).port}/api/v1`;
});
afterAll(() => app.close());

const post = (body: string) =>
  fetch(`${base}/pin`, { method: 'POST', headers: { 'content-type': 'application/json' }, body });

it('meneruskan data yang valid', async () => {
  const res = await post('{"pin":"1234"}');
  expect(res.status).toBe(201);
  expect(await res.json()).toEqual({ length: 4 });
});

it('menyebut field yang salah tanpa mengulang nilainya', async () => {
  const res = await post('{"pin":"98x"}');
  expect(res.status).toBe(400);
  expect(res.headers.get('content-type')).toContain('application/problem+json');
  const text = await res.text();
  expect(text).not.toContain('98x');
  expect(JSON.parse(text)).toMatchObject({
    code: 'VALIDATION_FAILED',
    errors: [{ field: 'pin', code: 'INVALID_FORMAT' }],
  });
});

it.each([
  ['/conflict', 409, 'INVALID_STATE_TRANSITION'],
  ['/tidak-ada', 404, 'NOT_FOUND'],
])('%s menjadi problem %i %s', async (path, status, code) => {
  const res = await fetch(base + path);
  expect(res.status).toBe(status);
  expect(await res.json()).toMatchObject({ status, code, instance: `/api/v1${path}` });
});

it('JSON rusak menjadi 400', async () => {
  const res = await post('{');
  expect(res.status).toBe(400);
  expect(await res.json()).toMatchObject({ code: 'BAD_REQUEST' });
});

it('menyembunyikan isi error internal dan query string', async () => {
  const res = await fetch(`${base}/crash?email=a@b.c`, { headers: { 'x-request-id': 'req-1' } });
  const text = await res.text();
  expect(res.status).toBe(500);
  expect(text).not.toMatch(/rahasia|a@b\.c/);
  expect(JSON.parse(text)).toMatchObject({ code: 'INTERNAL_ERROR', request_id: 'req-1' });
});
