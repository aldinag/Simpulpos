'use client';

import { useQuery } from '@tanstack/react-query';
import { api } from '../lib/api';

export function SystemStatus() {
  const { data, isPending } = useQuery({
    queryKey: ['health'],
    retry: false,
    refetchInterval: 10_000,
    queryFn: async () => {
      // Respons 503 tetap berisi status tiap dependensi.
      const { data, error } = await api.GET('/health/ready');
      return data ?? error;
    },
  });

  if (isPending) return <p className="mt-4">Memeriksa layanan…</p>;
  if (!data) return <p className="mt-4 text-red-700">API tidak bisa dijangkau.</p>;

  return (
    <dl className="mt-4 grid grid-cols-2 gap-y-2">
      <dt>Database</dt>
      <dd>{data.database === 'up' ? 'Terhubung' : 'Terputus'}</dd>
      <dt>Redis</dt>
      <dd>{data.redis === 'up' ? 'Terhubung' : 'Terputus'}</dd>
    </dl>
  );
}
