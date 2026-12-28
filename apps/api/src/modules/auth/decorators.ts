import { createParamDecorator, type ExecutionContext, SetMetadata } from '@nestjs/common';
import type { Request } from 'express';
import type { Principal } from './principal.js';

export const PUBLIC = 'auth:public';
export const PERMISSION = 'auth:permission';

export type AuthedRequest = Request & { principal?: Principal };

/** Endpoint tanpa login. Semua endpoint lain wajib login. */
export const Public = () => SetMetadata(PUBLIC, true);

/**
 * Wajib punya izin ini di semua outlet, atau di outlet perangkat untuk sesi kasir.
 * Endpoint yang bekerja pada satu outlet tertentu juga harus memeriksa
 * `principal.can(izin, outletId)`.
 */
export const RequirePermission = (permission: string) => SetMetadata(PERMISSION, permission);

export const CurrentPrincipal = createParamDecorator(
  (_: unknown, context: ExecutionContext) =>
    context.switchToHttp().getRequest<AuthedRequest>().principal!,
);
