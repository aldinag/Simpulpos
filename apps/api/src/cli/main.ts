import 'reflect-metadata';
import { parseArgs } from 'node:util';
import pg from 'pg';
import { z } from 'zod';
import { Database } from '../common/database.js';
import { apiEnvSchema, loadEnv } from '../common/env.js';
import { createTenant, resetPassword } from './tenant.js';

const USAGE = `Pemakaian:
  pnpm cli tenant:create --name <bisnis> --type <retail|fnb|hybrid> --outlet-code <kode> \\
    --outlet-name <nama> --owner-name <nama> --owner-email <email>
  pnpm cli user:reset-password --email <email>`;

const text = z.string().trim().min(1);
const email = z.email();
const commands = {
  'tenant:create': z.object({
    name: text,
    type: z.enum(['retail', 'fnb', 'hybrid']),
    'outlet-code': text,
    'outlet-name': text,
    'owner-name': text,
    'owner-email': email,
  }),
  'user:reset-password': z.object({ email }),
};

const { DATABASE_URL } = loadEnv(apiEnvSchema.pick({ DATABASE_URL: true }));
const db = new Database(new pg.Pool({ connectionString: DATABASE_URL }));

try {
  const [command, ...args] = process.argv.slice(2).filter((arg) => arg !== '--');
  if (!command || !Object.hasOwn(commands, command)) throw new Error(USAGE);
  const schema = commands[command as keyof typeof commands];
  const { values } = parseArgs({
    args,
    options: Object.fromEntries(
      Object.keys(schema.shape).map((name) => [name, { type: 'string' as const }]),
    ),
  });

  if (command === 'tenant:create') {
    const input = loadArgs(commands['tenant:create'], values);
    const { tenantId, password } = await createTenant(db, {
      name: input.name,
      businessType: input.type,
      outletCode: input['outlet-code'],
      outletName: input['outlet-name'],
      ownerName: input['owner-name'],
      ownerEmail: input['owner-email'],
    });
    console.log(`Bisnis dibuat: ${tenantId}\nPassword Owner (hanya tampil sekali): ${password}`);
  } else {
    const input = loadArgs(commands['user:reset-password'], values);
    const { password } = await resetPassword(db, input.email);
    console.log(`Password baru (hanya tampil sekali): ${password}`);
  }
} catch (err) {
  const duplicate = err instanceof pg.DatabaseError && err.constraint === 'uq_users_email';
  console.error(
    duplicate ? 'Email itu sudah dipakai bisnis lain.' : err instanceof Error ? err.message : err,
  );
  process.exitCode = 1;
} finally {
  await db.onModuleDestroy();
}

function loadArgs<T extends z.ZodType>(schema: T, values: unknown): z.infer<T> {
  const result = schema.safeParse(values);
  if (!result.success) throw new Error(`${z.prettifyError(result.error)}\n\n${USAGE}`);
  return result.data;
}
