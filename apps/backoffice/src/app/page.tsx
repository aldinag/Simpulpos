import { SystemStatus } from './system-status';

export default function Home() {
  return (
    <main className="mx-auto max-w-xl px-6 py-16">
      <h1 className="text-2xl font-semibold">Simpul Back Office</h1>
      <SystemStatus />
    </main>
  );
}
