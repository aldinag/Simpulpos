import { InjectQueue } from '@nestjs/bullmq';
import { Controller, Get, Inject, ServiceUnavailableException } from '@nestjs/common';
import type { Schemas } from '@simpul/contracts';
import type { Queue } from 'bullmq';
import { Database } from '../../common/database.js';
import { MAINTENANCE_QUEUE } from '../../common/queues.js';

const TIMEOUT_MS = 2000;

async function probe(check: () => Promise<unknown>): Promise<Schemas['DependencyStatus']> {
  let timer: NodeJS.Timeout | undefined;
  try {
    await Promise.race([
      check(),
      new Promise((_, reject) => {
        timer = setTimeout(() => reject(new Error('timeout')), TIMEOUT_MS);
      }),
    ]);
    return 'up';
  } catch {
    return 'down';
  } finally {
    clearTimeout(timer);
  }
}

@Controller('health')
export class HealthController {
  constructor(
    @Inject(Database) private readonly db: Database,
    @InjectQueue(MAINTENANCE_QUEUE) private readonly queue: Queue,
  ) {}

  @Get('live')
  live(): Schemas['Liveness'] {
    return { status: 'ok' };
  }

  @Get('ready')
  async ready(): Promise<Schemas['Readiness']> {
    const [database, redis] = await Promise.all([
      probe(() => this.db.query('SELECT 1')),
      probe(() => this.queue.getJobCounts()),
    ]);
    const ok = database === 'up' && redis === 'up';
    const body: Schemas['Readiness'] = { status: ok ? 'ok' : 'unavailable', database, redis };
    if (!ok) throw new ServiceUnavailableException(body);
    return body;
  }
}
