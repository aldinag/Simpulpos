import { BullModule } from '@nestjs/bullmq';

/** Job terjadwal internal. Antrean channel ditambahkan bersama adapternya (docs/08-integrations). */
export const MAINTENANCE_QUEUE = 'maintenance';

export const queueModules = (redisUrl: string) => [
  BullModule.forRoot({ connection: { url: redisUrl } }),
  BullModule.registerQueue({
    name: MAINTENANCE_QUEUE,
    defaultJobOptions: { removeOnComplete: 100, removeOnFail: 1000 },
  }),
];
