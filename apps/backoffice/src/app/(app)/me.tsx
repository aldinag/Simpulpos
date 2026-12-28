'use client';

import type { Schemas } from '@simpul/contracts';
import { createContext, type ReactNode, useContext } from 'react';
import { canAnywhere } from '../../lib/permissions';

const MeContext = createContext<Schemas['Me'] | null>(null);
export const MeProvider = MeContext.Provider;

export function useMe(): Schemas['Me'] {
  const me = useContext(MeContext);
  if (!me) throw new Error('useMe hanya bisa dipakai di dalam AppShell');
  return me;
}

export function NoAccess() {
  return (
    <>
      <h1 className="text-2xl font-semibold">Tidak ada akses</h1>
      <p className="mt-2 max-w-prose text-neutral-700">
        Akun Anda tidak punya izin untuk membuka halaman ini. Minta pemilik bisnis menambahkan
        izinnya jika Anda membutuhkannya.
      </p>
    </>
  );
}

export function RequirePermission(props: { permission: string; children: ReactNode }) {
  return canAnywhere(useMe(), props.permission) ? props.children : <NoAccess />;
}
