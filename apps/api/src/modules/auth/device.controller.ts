import {
  Body,
  Controller,
  Get,
  Header,
  HttpCode,
  Inject,
  Ip,
  Param,
  Patch,
  Post,
} from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import { z } from 'zod';
import { textSchema, uuidParam, validate } from '../../common/http/validate.js';
import { CurrentPrincipal, Public } from './decorators.js';
import { DeviceService } from './device.service.js';
import type { Principal } from './principal.js';

const nameSchema = textSchema(1, 60);
const pairingSchema = z.object({
  outlet_id: z.guid().toLowerCase(),
  device_name: nameSchema,
});
const registerSchema = z.object({
  code: z.string(),
  platform: z.enum(['android', 'windows', 'ios', 'web']),
  app_version: textSchema(0, 40),
});
const renameSchema = z.object({ name: nameSchema });

/** Izin `device.manage` bisa berlaku per outlet, jadi diperiksa di service, bukan di guard. */
@Controller('devices')
export class DeviceController {
  constructor(@Inject(DeviceService) private readonly devices: DeviceService) {}

  @Post('pairing-codes')
  @Header('Cache-Control', 'no-store')
  createPairingCode(
    @CurrentPrincipal() principal: Principal,
    @Body(validate(pairingSchema)) body: z.infer<typeof pairingSchema>,
    @Ip() ip: string,
  ): Promise<Schemas['PairingCode']> {
    return this.devices.createPairingCode(principal, body.outlet_id, body.device_name, ip);
  }

  @Public()
  @Post('register')
  @Header('Cache-Control', 'no-store')
  register(
    @Body(validate(registerSchema)) body: z.infer<typeof registerSchema>,
    @Ip() ip: string,
  ): Promise<Schemas['RegisteredDevice']> {
    return this.devices.register(body, ip);
  }

  @Get()
  list(@CurrentPrincipal() principal: Principal): Promise<Schemas['DeviceList']> {
    return this.devices.list(principal);
  }

  @Patch(':id')
  rename(
    @CurrentPrincipal() principal: Principal,
    @Param('id', uuidParam) id: string,
    @Body(validate(renameSchema)) body: z.infer<typeof renameSchema>,
    @Ip() ip: string,
  ): Promise<Schemas['Device']> {
    return this.devices.rename(principal, id, body.name, ip);
  }

  @Post(':id/revoke')
  @HttpCode(204)
  async revoke(
    @CurrentPrincipal() principal: Principal,
    @Param('id', uuidParam) id: string,
    @Ip() ip: string,
  ) {
    await this.devices.revoke(principal, id, ip);
  }
}
