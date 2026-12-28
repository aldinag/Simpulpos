import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Inject, Logger, type OnApplicationBootstrap } from '@nestjs/common';
import type { Queue } from 'bullmq';
import { Database } from '../../common/database.js';
import { MAINTENANCE_QUEUE } from '../../common/queues.js';

/** Setiap menit melepas reservasi stok yang kedaluwarsa (database/README.md, "Job Terjadwal"). */
@Processor(MAINTENANCE_QUEUE)
export class ReleaseReservationsProcessor extends WorkerHost implements OnApplicationBootstrap {
  private readonly logger = new Logger(ReleaseReservationsProcessor.name);

  constructor(
    @Inject(Database) private readonly db: Database,
    @InjectQueue(MAINTENANCE_QUEUE) private readonly queue: Queue,
  ) {
    super();
  }

  async onApplicationBootstrap() {
    // Id tetap: menjalankan banyak worker tidak menggandakan jadwal.
    await this.queue.upsertJobScheduler('release-expired-reservations', { every: 60_000 });
  }

  async process(): Promise<number> {
    const { rows } = await this.db.query<{ released: number }>(
      'SELECT release_expired_reservations() AS released',
    );
    const released = rows[0]?.released ?? 0;
    if (released > 0) this.logger.log(`${released} reservasi kedaluwarsa dilepas`);
    return released;
  }
}
