export interface Grant {
  /** null = berlaku di semua outlet. */
  outletId: string | null;
  permissions: string[];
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
}
