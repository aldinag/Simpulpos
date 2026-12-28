// Menjalankan database/migrations/*.sql yang belum diterapkan, berurutan.
// Riwayat disimpan di simpul_migrations.applied, di luar schema public agar tidak masuk data dictionary.
import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

const envFile = fileURLToPath(new URL('../../.env', import.meta.url));
if (existsSync(envFile)) process.loadEnvFile(envFile);

const connectionString = process.env.MIGRATOR_DATABASE_URL;
if (!connectionString) {
  console.error('MIGRATOR_DATABASE_URL belum diisi. Salin .env.example ke .env.');
  process.exit(1);
}

const dir = new URL('../migrations/', import.meta.url);
const client = new pg.Client({ connectionString });
await client.connect();

try {
  // Mencegah dua proses deploy bermigrasi bersamaan.
  await client.query("SELECT pg_advisory_lock(hashtext('simpul_migrations'))");
  await client.query(`
    CREATE SCHEMA IF NOT EXISTS simpul_migrations;
    CREATE TABLE IF NOT EXISTS simpul_migrations.applied (
      name text PRIMARY KEY, checksum text NOT NULL, applied_at timestamptz NOT NULL DEFAULT now()
    )`);
  const { rows } = await client.query('SELECT name, checksum FROM simpul_migrations.applied');
  const applied = new Map(rows.map((r) => [r.name, r.checksum]));

  let count = 0;
  for (const name of readdirSync(dir)
    .filter((f) => f.endsWith('.sql'))
    .sort()) {
    const sql = readFileSync(new URL(name, dir), 'utf8');
    const checksum = createHash('sha256').update(sql).digest('hex');
    if (applied.has(name)) {
      if (applied.get(name) !== checksum) {
        throw new Error(`${name} berubah setelah dijalankan. Buat file migrasi baru.`);
      }
      continue;
    }
    // Catatan riwayat ikut dalam transaksi file, jadi keduanya berhasil atau gagal bersama.
    const parts = sql.split(/^COMMIT;[ \t]*$/m);
    if (parts.length !== 2 || !/^BEGIN;/m.test(parts[0]) || parts[1].trim()) {
      throw new Error(`${name} harus berisi satu blok BEGIN; ... COMMIT; dan diakhiri COMMIT;`);
    }
    const record = `INSERT INTO simpul_migrations.applied (name, checksum) VALUES (${pg.escapeLiteral(name)}, '${checksum}');`;
    try {
      await client.query(`${parts[0]}\n${record}\nCOMMIT;`);
    } catch (err) {
      await client.query('ROLLBACK');
      throw new Error(`${name}: ${err.message}`, { cause: err });
    }
    console.log(`diterapkan ${name}`);
    count++;
  }
  console.log(count ? `${count} migrasi diterapkan.` : 'Skema sudah terbaru.');
} catch (err) {
  console.error(err.message);
  process.exitCode = 1;
} finally {
  await client.end();
}
