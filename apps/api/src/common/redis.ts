import { type DynamicModule, Inject, Injectable, type OnModuleDestroy } from '@nestjs/common';
import { Redis } from 'ioredis';

const CLIENT = Symbol('REDIS_CLIENT');

/** Koneksi untuk request HTTP. Gagal cepat saat Redis mati, berbeda dari koneksi BullMQ. */
@Injectable()
export class RedisClient implements OnModuleDestroy {
  constructor(@Inject(CLIENT) readonly client: Redis) {}

  onModuleDestroy() {
    this.client.disconnect();
  }
}

export class RedisModule {
  static forRoot(url: string): DynamicModule {
    const client = new Redis(url, { maxRetriesPerRequest: 1, commandTimeout: 1000 });
    client.on('error', (err) => console.error('Redis:', err.message));
    return {
      module: RedisModule,
      global: true,
      providers: [{ provide: CLIENT, useValue: client }, RedisClient],
      exports: [RedisClient],
    };
  }
}
