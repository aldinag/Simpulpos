import { type DynamicModule, Inject, Injectable, type OnModuleDestroy } from '@nestjs/common';
import pg from 'pg';

const POOL = Symbol('PG_POOL');

@Injectable()
export class Database implements OnModuleDestroy {
  constructor(@Inject(POOL) private readonly pool: pg.Pool) {}

  /** Query tanpa konteks tenant. Lewat role API, tabel ber-RLS akan mengembalikan 0 baris. */
  query<T extends pg.QueryResultRow>(sql: string, params: unknown[] = []) {
    return this.pool.query<T>(sql, params);
  }

  /** Menjalankan `work` dalam satu transaksi yang terikat ke satu tenant (RLS). */
  async withTenant<T>(tenantId: string, work: (tx: pg.PoolClient) => Promise<T>): Promise<T> {
    const client = await this.pool.connect();
    let broken = false;
    try {
      await client.query('BEGIN');
      await client.query("SELECT set_config('app.tenant_id', $1, true)", [tenantId]);
      const result = await work(client);
      await client.query('COMMIT');
      return result;
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {
        broken = true;
      });
      throw err;
    } finally {
      // Koneksi yang gagal ROLLBACK dibuang, agar tenant-nya tidak terbawa ke request lain.
      client.release(broken);
    }
  }

  async onModuleDestroy() {
    await this.pool.end();
  }
}

export class DatabaseModule {
  static forRoot(connectionString: string): DynamicModule {
    const pool = new pg.Pool({ connectionString, connectionTimeoutMillis: 5000 });
    // Tanpa listener, koneksi idle yang putus akan mematikan proses.
    pool.on('error', (err) => console.error('Koneksi PostgreSQL idle terputus:', err.message));
    return {
      module: DatabaseModule,
      global: true,
      providers: [{ provide: POOL, useValue: pool }, Database],
      exports: [Database],
    };
  }
}
