'use client';

import type { Schemas } from '@simpul/contracts';
import { useQuery } from '@tanstack/react-query';
import { type ReactNode, useRef, useState } from 'react';
import { Button, ErrorText, Retry } from '../../../components/ui';
import { ApiProblem, errorMessage } from '../../../lib/api';
import { formatLastSeen } from '../../../lib/devices';
import { outletsWith } from '../../../lib/permissions';
import { NoAccess, useMe } from '../me';
import { PairDialog } from './pair-dialog';
import { devicesQuery } from './queries';
import { RenameDialog } from './rename-dialog';
import { RevokeDialog } from './revoke-dialog';

type Device = Schemas['Device'];
type OpenDialog = { kind: 'pair' } | { kind: 'rename' | 'revoke'; device: Device } | null;

const PLATFORM: Record<Device['platform'], string> = {
  android: 'Android',
  windows: 'Windows',
  ios: 'iOS',
  web: 'Web',
};

export function DevicesScreen() {
  const me = useMe();
  const devices = useQuery({ ...devicesQuery, refetchInterval: 60_000 });
  const [dialog, setDialog] = useState<OpenDialog>(null);
  const [notice, setNotice] = useState('');
  const heading = useRef<HTMLHeadingElement>(null);

  if (devices.error instanceof ApiProblem && devices.error.status === 403) return <NoAccess />;

  const open = (next: OpenDialog) => {
    setNotice('');
    setDialog(next);
  };
  const close = () => setDialog(null);
  const active = devices.data?.filter((d) => d.status === 'active') ?? [];
  const revoked = devices.data?.filter((d) => d.status === 'revoked') ?? [];

  return (
    <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 ref={heading} tabIndex={-1} className="text-2xl font-semibold">
          Perangkat
        </h1>
        <Button variant="primary" onClick={() => open({ kind: 'pair' })}>
          Hubungkan tablet
        </Button>
      </div>
      <p role="status" className={notice ? 'mt-4 text-sm font-medium text-teal-900' : ''}>
        {notice}
      </p>

      <div className="mt-6">
        {devices.isPending && (
          <p role="status" className="text-neutral-700">
            Memuat daftar perangkat…
          </p>
        )}
        {devices.isError && !devices.data && (
          <Retry message={errorMessage(devices.error)} onRetry={() => void devices.refetch()} />
        )}
        {devices.isError && devices.data && (
          <div className="mb-4 max-w-xl">
            <ErrorText>Daftar ini mungkin belum terbaru. {errorMessage(devices.error)}</ErrorText>
          </div>
        )}
        {devices.data && active.length === 0 && (
          <p className="max-w-prose text-neutral-700">
            Belum ada tablet yang terhubung. Pilih “Hubungkan tablet”, lalu masukkan kodenya di
            aplikasi kasir.
          </p>
        )}
        {active.length > 0 && (
          <DeviceList
            devices={active}
            timeZone={me.tenant.timezone}
            actions={(device) => (
              <div className="flex gap-2">
                <Button
                  aria-label={`Ubah nama ${device.name}`}
                  onClick={() => open({ kind: 'rename', device })}
                >
                  Ubah nama
                </Button>
                <Button
                  aria-label={`Cabut ${device.name}`}
                  className="text-red-800"
                  onClick={() => open({ kind: 'revoke', device })}
                >
                  Cabut
                </Button>
              </div>
            )}
          />
        )}
      </div>

      {revoked.length > 0 && (
        <section aria-labelledby="perangkat-dicabut" className="mt-10">
          <h2 id="perangkat-dicabut" className="mb-3 font-semibold">
            Sudah dicabut
          </h2>
          <DeviceList devices={revoked} timeZone={me.tenant.timezone} />
        </section>
      )}

      {dialog?.kind === 'pair' && (
        <PairDialog outlets={outletsWith(me, 'device.manage')} onClose={close} />
      )}
      {dialog?.kind === 'rename' && (
        <RenameDialog
          device={dialog.device}
          onClose={close}
          onDone={(name) => {
            close();
            setNotice(`Nama perangkat diubah menjadi ${name}.`);
          }}
        />
      )}
      {dialog?.kind === 'revoke' && (
        <RevokeDialog
          device={dialog.device}
          onClose={close}
          onDone={() => {
            close();
            setNotice(`${dialog.device.name} sudah dicabut.`);
            // Tombol pembukanya ikut hilang, jadi fokus dipindahkan ke judul halaman.
            requestAnimationFrame(() => heading.current?.focus());
          }}
        />
      )}
    </>
  );
}

interface DeviceListProps {
  devices: Device[];
  timeZone: string;
  actions?: (device: Device) => ReactNode;
}

const COLUMNS = ['Nama', 'Outlet', 'Platform', 'Prefiks struk', 'Terakhir terhubung', 'Status'];

/** Tabel di layar lebar, daftar bertumpuk di ponsel. Hanya salah satu yang dirender terlihat. */
function DeviceList({ devices, timeZone, actions }: DeviceListProps) {
  const rows = devices.map((device) => ({
    device,
    values: [
      device.outlet.name,
      `${PLATFORM[device.platform]}${device.app_version ? ` ${device.app_version}` : ''}`,
      device.receipt_prefix,
      formatLastSeen(device.last_seen_at, timeZone),
      device.status === 'active' ? 'Aktif' : 'Dicabut',
    ],
  }));

  return (
    <>
      <table className="hidden w-full border-collapse text-left text-sm lg:table">
        <thead>
          <tr className="border-b border-neutral-400">
            {COLUMNS.map((column) => (
              <th key={column} scope="col" className="py-2 pr-4 font-medium text-neutral-700">
                {column}
              </th>
            ))}
            {actions && (
              <th scope="col">
                <span className="sr-only">Tindakan</span>
              </th>
            )}
          </tr>
        </thead>
        <tbody>
          {rows.map(({ device, values }) => (
            <tr key={device.id} className="border-b border-neutral-200">
              <th scope="row" className="py-3 pr-4 font-medium wrap-anywhere">
                {device.name}
              </th>
              {values.map((value, index) => (
                <td key={COLUMNS[index + 1]} className="py-3 pr-4">
                  {value}
                </td>
              ))}
              {actions && (
                <td className="py-3">
                  <div className="flex justify-end whitespace-nowrap">{actions(device)}</div>
                </td>
              )}
            </tr>
          ))}
        </tbody>
      </table>

      <ul className="divide-y divide-neutral-300 border-y border-neutral-300 lg:hidden">
        {rows.map(({ device, values }) => (
          <li key={device.id} className="py-4">
            <h3 className="font-medium wrap-anywhere">{device.name}</h3>
            <dl className="mt-2 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm">
              {values.map((value, index) => (
                <div key={COLUMNS[index + 1]} className="contents">
                  <dt className="text-neutral-700">{COLUMNS[index + 1]}</dt>
                  <dd>{value}</dd>
                </div>
              ))}
            </dl>
            {actions && <div className="mt-3">{actions(device)}</div>}
          </li>
        ))}
      </ul>
    </>
  );
}
