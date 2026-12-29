'use client';

import { session } from '../lib/api';
import { useSession } from '../lib/use-session';
import { CenteredPage, Retry } from './ui';

/** Tampilan selama sesi belum pasti: masih dipulihkan, atau server tidak terjangkau. */
export function SessionPending() {
  const { status } = useSession();
  return (
    <CenteredPage>
      {status === 'unreachable' ? (
        <>
          <h1 className="mb-4 text-xl font-semibold">Belum bisa memuat Simpul</h1>
          <Retry
            message="Server tidak bisa dijangkau. Periksa koneksi internet, lalu coba lagi. Anda tidak perlu masuk ulang jika sebelumnya sudah masuk."
            onRetry={() => void session.restore()}
          />
        </>
      ) : (
        <p role="status" className="text-neutral-700">
          Memuat…
        </p>
      )}
    </CenteredPage>
  );
}
