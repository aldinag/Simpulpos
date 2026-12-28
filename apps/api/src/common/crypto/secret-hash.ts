import { argon2, type Argon2Parameters, randomBytes, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify<'argon2id', Argon2Parameters, Buffer>(argon2);

// Rekomendasi OWASP untuk Argon2id. Hash lama tetap terbaca karena parameternya ikut tersimpan.
const MEMORY = 19_456;
const PASSES = 2;
const PARALLELISM = 1;
const PATTERN = /^\$argon2id\$v=19\$m=(\d+),t=(\d+),p=(\d+)\$([A-Za-z0-9+/]+)\$([A-Za-z0-9+/]+)$/;

const encode = (bytes: Buffer) => bytes.toString('base64').replace(/=+$/, '');

/** Hash password atau PIN dalam format PHC. */
export async function hashSecret(secret: string): Promise<string> {
  const nonce = randomBytes(16);
  const tag = await derive('argon2id', {
    message: secret,
    nonce,
    memory: MEMORY,
    passes: PASSES,
    parallelism: PARALLELISM,
    tagLength: 32,
  });
  return `$argon2id$v=19$m=${MEMORY},t=${PASSES},p=${PARALLELISM}$${encode(nonce)}$${encode(tag)}`;
}

let dummy: Promise<string> | undefined;

/**
 * Tanpa hash yang valid (user tidak ada, password belum diatur), tetap menghitung hash
 * tiruan supaya waktu respons tidak membocorkan apakah akunnya terdaftar.
 */
export async function verifySecret(secret: string, hash: string | null): Promise<boolean> {
  const stored = hash ? PATTERN.exec(hash) : null;
  const [, memory, passes, parallelism, nonce, tag] =
    stored ?? PATTERN.exec(await (dummy ??= hashSecret(randomBytes(16).toString('hex'))))!;
  const expected = Buffer.from(tag!, 'base64');
  const actual = await derive('argon2id', {
    message: secret,
    nonce: Buffer.from(nonce!, 'base64'),
    memory: Number(memory),
    passes: Number(passes),
    parallelism: Number(parallelism),
    tagLength: expected.length,
  });
  return timingSafeEqual(actual, expected) && stored !== null;
}
