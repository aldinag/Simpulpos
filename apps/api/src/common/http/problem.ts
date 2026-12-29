import { randomUUID } from 'node:crypto';
import {
  type ArgumentsHost,
  Catch,
  type ExceptionFilter,
  HttpException,
  Logger,
} from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import type { Request, Response } from 'express';
import { DatabaseUnavailableError } from '../database.js';

type Problem = Schemas['Problem'];

/** Error yang sengaja dikirim ke klien. `code` dan `status` mengikuti api-spec.md §1.5. */
export class ProblemException extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    readonly title: string,
    readonly extra: Pick<Problem, 'detail' | 'errors'> = {},
    readonly headers: Record<string, string> = {},
  ) {
    super(title);
  }
}

const HTTP_PROBLEMS: Record<number, [code: string, title: string]> = {
  400: ['BAD_REQUEST', 'Permintaan tidak bisa dibaca'],
  401: ['UNAUTHENTICATED', 'Perlu login'],
  403: ['FORBIDDEN', 'Tidak punya izin'],
  404: ['NOT_FOUND', 'Tidak ditemukan'],
  413: ['PAYLOAD_TOO_LARGE', 'Data terlalu besar'],
};

export const forbidden = () => new ProblemException(403, 'FORBIDDEN', 'Tidak punya izin');
export const notFound = () => new ProblemException(404, 'NOT_FOUND', 'Tidak ditemukan');

function toProblem(error: unknown): ProblemException {
  if (error instanceof ProblemException) return error;
  if (error instanceof HttpException && error.getStatus() < 500) {
    const status = error.getStatus();
    const [code, title] = HTTP_PROBLEMS[status] ?? ['REQUEST_FAILED', 'Permintaan ditolak'];
    return new ProblemException(status, code, title);
  }
  if (error instanceof DatabaseUnavailableError) {
    return new ProblemException(503, 'SERVICE_UNAVAILABLE', 'Layanan sedang tidak tersedia');
  }
  return new ProblemException(500, 'INTERNAL_ERROR', 'Terjadi kesalahan di server');
}

/** Mengubah semua error menjadi `application/problem+json` (RFC 7807). */
@Catch()
export class ProblemFilter implements ExceptionFilter {
  private readonly logger = new Logger(ProblemFilter.name);

  catch(error: unknown, host: ArgumentsHost) {
    const req = host.switchToHttp().getRequest<Request>();
    const res = host.switchToHttp().getResponse<Response>();
    const { status, code, title, extra, headers } = toProblem(error);

    // originalUrl memuat prefix /api/v1. Query string dibuang karena bisa berisi data pribadi.
    const path = req.originalUrl.replace(/\?.*$/, '');
    const given = req.get('x-request-id');
    const requestId = given && /^[\w-]{1,64}$/.test(given) ? given : randomUUID();
    if (status >= 500) {
      this.logger.error(
        `${requestId} ${req.method} ${path}`,
        error instanceof Error ? error.stack : String(error),
      );
    }

    const body: Problem = {
      type: `/errors/${code.toLowerCase().replaceAll('_', '-')}`,
      title,
      status,
      code,
      instance: path,
      request_id: requestId,
      ...extra,
    };
    res.status(status).set(headers).type('application/problem+json').send(JSON.stringify(body));
  }
}
