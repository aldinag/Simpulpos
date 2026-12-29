import { isIPv6 } from 'node:net';
import { Inject, Injectable } from '@nestjs/common';
import { sha256 } from '../../common/crypto/opaque-token.js';
import { ProblemException } from '../../common/http/problem.js';
import { RedisClient } from '../../common/redis.js';

// Satu langkah atomik, supaya kunci tidak pernah tertinggal tanpa masa berlaku.
const HIT = `
local n = redis.call('INCR', KEYS[1])
if n == 1 or n <= tonumber(ARGV[2]) then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
return { n, redis.call('TTL', KEYS[1]) }`;

const REFUND = `
if redis.call('EXISTS', KEYS[1]) == 1 then redis.call('DECR', KEYS[1]) end`;

/**
 * Kunci batas per IP. Satu pelanggan IPv6 biasanya memegang seluruh blok /64, jadi alamat di
 * dalamnya dihitung sebagai satu.
 */
export function ipSubject(ip: string) {
  const mapped = /^::ffff:(\d+\.\d+\.\d+\.\d+)$/i.exec(ip)?.[1];
  if (mapped || !isIPv6(ip)) return mapped ?? ip;
  const [head = '', tail] = ip.toLowerCase().split('::');
  const left = head ? head.split(':') : [];
  const right = tail ? tail.split(':') : [];
  const zeros = tail === undefined ? 0 : 8 - left.length - right.length;
  const groups = [...left, ...Array<string>(Math.max(zeros, 0)).fill('0'), ...right];
  return groups
    .slice(0, 4)
    .map((group) => group.replace(/^0+(?=.)/, ''))
    .join(':');
}

@Injectable()
export class RateLimiter {
  constructor(@Inject(RedisClient) private readonly redis: RedisClient) {}

  /**
   * Mencatat satu percobaan. Dicatat sebelum diperiksa, jadi percobaan paralel ikut terhitung.
   * Masa berlaku dihitung dari percobaan pertama, atau dengan `lockout` dari percobaan
   * terakhir yang diizinkan, sehingga kuncinya selalu berlaku penuh.
   */
  async hit(
    scope: string,
    subject: string,
    limit: number,
    windowSeconds: number,
    { lockout = false } = {},
  ) {
    const [count, ttl] = (await this.run((client) =>
      client.eval(HIT, 1, this.key(scope, subject), windowSeconds, lockout ? limit : 0),
    )) as [number, number];
    if (count > limit) {
      throw new ProblemException(
        429,
        'RATE_LIMITED',
        'Terlalu banyak percobaan. Coba lagi nanti.',
        {},
        { 'Retry-After': String(Math.max(ttl, 1)) },
      );
    }
  }

  /** Membatalkan satu percobaan, dipakai saat percobaannya ternyata berhasil. */
  async refund(scope: string, subject: string) {
    await this.run((client) => client.eval(REFUND, 1, this.key(scope, subject)));
  }

  async reset(scope: string, subject: string) {
    await this.run((client) => client.del(this.key(scope, subject)));
  }

  // Di-hash agar email tidak tersimpan apa adanya di Redis.
  private key(scope: string, subject: string) {
    return `ratelimit:${scope}:${sha256(subject).toString('hex')}`;
  }

  /** Redis mati berarti batas percobaan tidak bisa ditegakkan, jadi login ditolak. */
  private async run<T>(command: (client: RedisClient['client']) => Promise<T>): Promise<T> {
    try {
      return await command(this.redis.client);
    } catch {
      throw new ProblemException(503, 'SERVICE_UNAVAILABLE', 'Login sedang tidak tersedia');
    }
  }
}
