import {
  Body,
  Controller,
  Get,
  Header,
  HttpCode,
  Inject,
  Ip,
  Param,
  Post,
  Put,
} from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import { z } from 'zod';
import { uuidParam, validate } from '../../common/http/validate.js';
import { CurrentDevice, CurrentPrincipal, DeviceAuth } from './decorators.js';
import { PinService } from './pin.service.js';
import type { DeviceContext, Principal } from './principal.js';

const pin = z.string().regex(/^[0-9]{4,6}$/);
const setPinSchema = z.object({ pin });
const loginSchema = z.object({ user_id: z.guid().toLowerCase(), pin });

@Controller()
export class PinController {
  constructor(@Inject(PinService) private readonly pins: PinService) {}

  /** Izin `user.manage` diperiksa di service karena harus berlaku di seluruh bisnis. */
  @Put('users/:id/pin')
  @HttpCode(204)
  async setPin(
    @CurrentPrincipal() principal: Principal,
    @Param('id', uuidParam) id: string,
    @Body(validate(setPinSchema)) body: z.infer<typeof setPinSchema>,
    @Ip() ip: string,
  ) {
    await this.pins.setPin(principal, id, body.pin, ip);
  }

  @DeviceAuth()
  @Get('devices/me/cashiers')
  @Header('Cache-Control', 'no-store')
  cashiers(@CurrentDevice() device: DeviceContext): Promise<Schemas['DeviceCashiers']> {
    return this.pins.cashiers(device);
  }

  @DeviceAuth()
  @Post('auth/pin-login')
  @HttpCode(200)
  @Header('Cache-Control', 'no-store')
  login(
    @CurrentDevice() device: DeviceContext,
    @Body(validate(loginSchema)) body: z.infer<typeof loginSchema>,
    @Ip() ip: string,
  ): Promise<Schemas['CashierSession']> {
    return this.pins.login(device, body.user_id, body.pin, ip);
  }
}
