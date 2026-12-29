import { type DynamicModule, Inject, Injectable, type OnModuleDestroy } from '@nestjs/common';
import pg from 'pg';

const POOL = Symbol('PG_POOL');

/** PostgreSQL mati atau tidak terjangkau. Dijawab 503, supaya tablet beralih ke login offline. */
export class DatabaseUnavailableError extends Error {}

/** Koneksi ditolak atau terputus: kode Node, kelas SQLSTATE 08, server berhenti, atau penuh. */
function isUnavailable(err: unknown) {
  if (!(err instanceof Error)) return false;
  const code = 'code' in err ? String(err.code) : '';
  return (
    /^(ECONN\w+|EPIPE|ETIMEDOUT|EHOSTUNREACH|EHOSTDOWN|ENETUNREACH|ENETDOWN|ENOTFOUND|EAI_AGAIN|08\w{3}|57P0[123]|53300)$/.test(
      code,
    ) ||
    /^(Connection terminated|timeout exceeded when trying to connect|Client has encountered a connection error)/.test(
      err.message,
    )
  );
}

function translate(err: unknown): never {
  if (!isUnavailable(err)) throw err;
  const { message } = err as Error;
  throw new DatabaseUnavailableError(`PostgreSQL tidak terjangkau: ${message}`, { cause: err });
}

@Injectable()
export class Database implements OnModuleDestroy {
  constructor(@Inject(POOL) private readonly pool: pg.Pool) {}

  /** Query tanpa konteks tenant. Lewat role API, tabel ber-RLS akan mengembalikan 0 baris. */
  query<T extends pg.QueryResultRow>(sql: string, params: unknown[] = []) {
    return this.pool.query<T>(sql, params).catch(translate);
  }

  /** Menjalankan `work` dalam satu transaksi yang terikat ke satu tenant (RLS). */
  async withTenant<T>(tenantId: string, work: (tx: pg.PoolClient) => Promise<T>): Promise<T> {
    const client = await this.pool.connect().catch(translate);
    let broken = false;
    // Pool hanya menangani error koneksi idle. Tanpa listener ini, koneksi yang putus di tengah
    // transaksi mematikan seluruh proses. Query yang sedang berjalan tetap gagal seperti biasa.
    const onError = () => {
      broken = true;
    };
    client.on('error', onError);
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
      return translate(err);
    } finally {
      // Koneksi yang gagal ROLLBACK dibuang, agar tenant-nya tidak terbawa ke request lain.
      client.release(broken);
      client.off('error', onError);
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
