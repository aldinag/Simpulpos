export interface Grant {
  /** null = berlaku di semua outlet. */
  outletId: string | null;
  permissions: string[];
}

/** Perangkat POS yang memanggil dengan device token. */
export interface DeviceContext {
  id: string;
  tenantId: string;
  name: string;
  receiptPrefix: string;
  outlet: { id: string; code: string; name: string };
}

/** Pengguna yang sedang login. Dibaca dari database di setiap request. */
export class Principal {
  constructor(
    readonly userId: string,
    readonly tenantId: string,
    readonly sessionId: string,
    /** Terisi untuk sesi kasir: perangkat dan outlet tempat perangkat itu terdaftar. */
    readonly deviceId: string | null,
    readonly outletId: string | null,
    readonly grants: Grant[],
  ) {}

  /**
   * Tanpa `outletId`, hanya izin yang berlaku di semua outlet yang dihitung. Sesi kasir
   * selalu dinilai terhadap outlet perangkatnya.
   */
  can(permission: string, outletId: string | null = this.outletId): boolean {
    if (this.outletId && outletId !== this.outletId) return false;
    return this.grants.some(
      (grant) =>
        (grant.outletId === null || grant.outletId === outletId) &&
        (grant.permissions.includes('*') || grant.permissions.includes(permission)),
    );
  }

  /** Punya izin ini di semua outlet atau di salah satunya. Outletnya tetap harus diperiksa. */
  canSomewhere(permission: string): boolean {
    return (
      this.can(permission) || this.grants.some((grant) => this.can(permission, grant.outletId))
    );
  }
}
