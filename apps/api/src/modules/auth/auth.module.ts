import { type DynamicModule } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { AccessTokens } from '../../common/crypto/access-token.js';
import { AuthController } from './auth.controller.js';
import { AuthGuard } from './auth.guard.js';
import { AUTH_OPTIONS, type AuthOptions } from './auth.options.js';
import { AuthService } from './auth.service.js';
import { DeviceController } from './device.controller.js';
import { DeviceService } from './device.service.js';
import { PinController } from './pin.controller.js';
import { PinService } from './pin.service.js';
import { RateLimiter } from './rate-limiter.js';
import { SessionService } from './session.service.js';

export class AuthModule {
  static register(options: AuthOptions): DynamicModule {
    return {
      module: AuthModule,
      controllers: [AuthController, DeviceController, PinController],
      providers: [
        { provide: AUTH_OPTIONS, useValue: options },
        { provide: AccessTokens, useValue: new AccessTokens(options.jwtSecret) },
        { provide: APP_GUARD, useClass: AuthGuard },
        AuthService,
        DeviceService,
        PinService,
        RateLimiter,
        SessionService,
      ],
    };
  }
}
