'use client';

import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { type ReactNode, useEffect, useState } from 'react';
import { isRetryable, session } from '../lib/api';
import { useSession } from '../lib/use-session';

const createQueryClient = () =>
  new QueryClient({
    defaultOptions: {
      queries: {
        // Saat offline, permintaan harus gagal dengan pesan, bukan menunggu tanpa kabar.
        networkMode: 'always',
        refetchOnReconnect: true,
        retry: (failures, error) => failures < 2 && isRetryable(error),
      },
      mutations: { networkMode: 'always' },
    },
  });

function QueryScope({ children }: { children: ReactNode }) {
  const [client] = useState(createQueryClient);
  return <QueryClientProvider client={client}>{children}</QueryClientProvider>;
}

export function Providers({ children }: { children: ReactNode }) {
  const { epoch } = useSession();
  useEffect(() => session.start(), []);
  // Pengguna berganti berarti cache baru, jadi data akun sebelumnya tidak mungkin terbawa.
  return <QueryScope key={epoch}>{children}</QueryScope>;
}
