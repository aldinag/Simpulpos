import { jwtVerify, SignJWT } from 'jose';
import { z } from 'zod';

const ISSUER = 'simpul';

const claimsSchema = z.object({
  sub: z.guid(),
  tid: z.guid(),
  sid: z.guid(),
  oid: z.guid().optional(),
  did: z.guid().optional(),
});

/** sub = user, tid = tenant, sid = sesi, oid = outlet, did = perangkat. */
export type AccessClaims = z.infer<typeof claimsSchema>;

export class AccessTokens {
  private readonly key: Uint8Array;

  constructor(secret: string) {
    this.key = new TextEncoder().encode(secret);
    if (this.key.length < 32) throw new Error('Secret JWT minimal 32 byte');
  }

  sign(claims: AccessClaims, ttlSeconds: number): Promise<string> {
    return new SignJWT(claims)
      .setProtectedHeader({ alg: 'HS256' })
      .setIssuer(ISSUER)
      .setIssuedAt()
      .setExpirationTime(`${ttlSeconds}s`)
      .sign(this.key);
  }

  /** Melempar error dari `jose` bila tanda tangan, algoritma, issuer, atau masa berlakunya salah. */
  async verify(token: string): Promise<AccessClaims> {
    const { payload } = await jwtVerify(token, this.key, {
      algorithms: ['HS256'],
      issuer: ISSUER,
      requiredClaims: ['exp'],
    });
    return claimsSchema.parse(payload);
  }
}
