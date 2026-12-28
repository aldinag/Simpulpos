import { createParamDecorator, type ExecutionContext, SetMetadata } from '@nestjs/common';
import type { Request } from 'express';
import type { DeviceContext, Principal } from './principal.js';

export const PUBLIC = 'auth:public';
export const PERMISSION = 'auth:permission';
export const DEVICE = 'auth:device';

export type AuthedRequest = Request & { principal?: Principal; device?: DeviceContext };

/** Endpoint tanpa login. Semua endpoint lain wajib login. */
export const Public = () => SetMetadata(PUBLIC, true);

/**
 * Endpoint yang dipanggil tablet dengan device token, sebelum ada kasir yang login.
 * Access token ditolak di sini, dan device token ditolak di semua endpoint lain.
 */
export const DeviceAuth = () => SetMetadata(DEVICE, true);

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

/** Hanya terisi di endpoint `@DeviceAuth()`. */
export const CurrentDevice = createParamDecorator(
  (_: unknown, context: ExecutionContext) =>
    context.switchToHttp().getRequest<AuthedRequest>().device!,
);
