import type { Metadata } from 'next';
import { SystemStatus } from './system-status';

export const metadata: Metadata = { title: 'Beranda' };

export default function HomePage() {
  return (
    <>
      <h1 className="text-2xl font-semibold">Beranda</h1>
      <section aria-labelledby="status-sistem" className="mt-6 max-w-sm">
        <h2 id="status-sistem" className="font-semibold">
          Status sistem
        </h2>
        <SystemStatus />
      </section>
    </>
  );
}
