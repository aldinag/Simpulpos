'use client';

import type { Schemas } from '@simpul/contracts';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { type FormEvent, useEffect, useRef, useState } from 'react';
import { Dialog } from '../../../components/dialog';
import { Button, ErrorText, Field, inputClass } from '../../../components/ui';
import { api, errorMessage, unwrap } from '../../../lib/api';
import { codeLifetime, findPaired, formatCountdown, groupCode } from '../../../lib/devices';
import { DeviceNameField } from './device-name-field';
import { devicesQuery } from './queries';

interface Pairing {
  code: string;
  /** Menurut jam komputer ini. */
  deadline: number;
  outlet: Schemas['OutletRef'];
  name: string;
  /** Perangkat yang sudah ada sebelum kode pertama dibuat. */
  known: ReadonlySet<string>;
}

interface PairDialogProps {
  outlets: Schemas['OutletRef'][];
  onClose: () => void;
}

export function PairDialog({ outlets, onClose }: PairDialogProps) {
  const queryClient = useQueryClient();
  const [pairing, setPairing] = useState<Pairing | null>(null);
  const create = useMutation({
    mutationFn: async (input: Pick<Pairing, 'outlet' | 'name'>) => {
      const known =
        pairing?.known ??
        new Set((await queryClient.fetchQuery({ ...devicesQuery, staleTime: 0 })).map((d) => d.id));
      const { code, expires_at } = await unwrap(
        api.POST('/devices/pairing-codes', {
          body: { outlet_id: input.outlet.id, device_name: input.name },
        }),
      );
      const now = Date.now();
      return { ...input, known, code, deadline: now + codeLifetime(expires_at, now) };
    },
    onSuccess: setPairing,
  });

  return (
    <Dialog title="Hubungkan tablet" onClose={onClose} busy={create.isPending}>
      {pairing ? (
        <CodeStep
          pairing={pairing}
          renewing={create.isPending}
          renewError={create.error}
          onRenew={() => create.mutate(pairing)}
          onClose={onClose}
        />
      ) : (
        <SetupForm
          outlets={outlets}
          pending={create.isPending}
          error={create.error}
          onSubmit={create.mutate}
          onClose={onClose}
        />
      )}
    </Dialog>
  );
}

interface SetupFormProps extends PairDialogProps {
  pending: boolean;
  error: Error | null;
  onSubmit: (input: Pick<Pairing, 'outlet' | 'name'>) => void;
}

function SetupForm({ outlets, pending, error, onSubmit, onClose }: SetupFormProps) {
  const [outletId, setOutletId] = useState(outlets.length === 1 ? outlets[0]!.id : '');
  const [name, setName] = useState('');
  const [invalid, setInvalid] = useState({ outlet: false, name: false });

  if (outlets.length === 0) {
    return (
      <>
        <p className="mt-3 text-neutral-700">Belum ada outlet yang bisa Anda kelola.</p>
        <div className="mt-6 flex justify-end">
          <Button onClick={onClose}>Tutup</Button>
        </div>
      </>
    );
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    const outlet = outlets.find((o) => o.id === outletId);
    const trimmed = name.trim();
    setInvalid({ outlet: !outlet, name: !trimmed });
    if (outlet && trimmed) onSubmit({ outlet, name: trimmed });
    else
      event.currentTarget.querySelector<HTMLElement>(outlet ? '#device-name' : '#outlet')?.focus();
  }

  return (
    <form noValidate onSubmit={submit} className="mt-4 space-y-4">
      <Field id="outlet" label="Outlet" error={invalid.outlet ? 'Pilih outlet.' : undefined}>
        <select
          id="outlet"
          value={outletId}
          onChange={(event) => setOutletId(event.target.value)}
          aria-invalid={invalid.outlet}
          aria-describedby={invalid.outlet ? 'outlet-error' : undefined}
          className={inputClass}
        >
          <option value="" disabled>
            Pilih outlet
          </option>
          {outlets.map((outlet) => (
            <option key={outlet.id} value={outlet.id}>
              {outlet.name}
            </option>
          ))}
        </select>
      </Field>
      <DeviceNameField value={name} onChange={setName} invalid={invalid.name} />
      {error && <ErrorText>{errorMessage(error)}</ErrorText>}
      <div className="flex justify-end gap-2">
        <Button onClick={onClose} disabled={pending}>
          Batal
        </Button>
        <Button type="submit" variant="primary" aria-disabled={pending}>
          {pending ? 'Membuat kode…' : 'Buat kode'}
        </Button>
      </div>
    </form>
  );
}

function useNow(intervalMs: number) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), intervalMs);
    return () => clearInterval(timer);
  }, [intervalMs]);
  return now;
}

interface CodeStepProps {
  pairing: Pairing;
  renewing: boolean;
  renewError: Error | null;
  onRenew: () => void;
  onClose: () => void;
}

function CodeStep({ pairing, renewing, renewError, onRenew, onClose }: CodeStepProps) {
  const remaining = pairing.deadline - useNow(500);
  const expired = remaining <= 0;
  // Tablet bisa mendaftar tepat sebelum kode habis, jadi pemeriksaan tidak langsung berhenti.
  const devices = useQuery({ ...devicesQuery, refetchInterval: expired ? 15_000 : 3_000 });
  const paired = findPaired(devices.data ?? [], pairing.known, pairing.outlet.id, pairing.name);

  const focusTarget = useRef<HTMLParagraphElement>(null);
  const isPaired = Boolean(paired);
  useEffect(() => focusTarget.current?.focus(), [isPaired, pairing.code]);

  if (paired) {
    return (
      <>
        <p ref={focusTarget} tabIndex={-1} className="mt-4 font-medium text-teal-900">
          {paired.name} sudah terhubung ke {paired.outlet.name}.
        </p>
        <p className="mt-2 text-neutral-700">
          Prefiks struk: {paired.receipt_prefix}. Kasir sekarang bisa masuk dengan PIN di tablet
          itu.
        </p>
        <div className="mt-6 flex justify-end">
          <Button variant="primary" onClick={onClose}>
            Selesai
          </Button>
        </div>
      </>
    );
  }

  return (
    <>
      <p ref={focusTarget} tabIndex={-1} aria-live="polite" className="mt-3 text-neutral-700">
        {expired
          ? `Kode untuk ${pairing.name} di ${pairing.outlet.name} sudah kedaluwarsa. Buat kode baru untuk melanjutkan.`
          : `Buka aplikasi kasir di tablet, lalu masukkan kode ini untuk menghubungkan ${pairing.name} ke ${pairing.outlet.name}.`}
      </p>
      {!expired && (
        <>
          <p className="mt-6 text-center font-mono text-4xl font-semibold tracking-wider whitespace-nowrap sm:text-5xl">
            {groupCode(pairing.code)}
          </p>
          <p className="mt-3 text-center text-sm text-neutral-700">
            Berlaku{' '}
            <span role="timer" className="tabular-nums">
              {formatCountdown(remaining)}
            </span>{' '}
            lagi
          </p>
          <p role="status" className="mt-4 text-center text-sm text-neutral-700">
            {devices.isError
              ? 'Koneksi terputus. Daftar perangkat akan diperiksa lagi secara otomatis.'
              : 'Menunggu tablet terhubung…'}
          </p>
        </>
      )}
      {renewError && (
        <div className="mt-4">
          <ErrorText>{errorMessage(renewError)}</ErrorText>
        </div>
      )}
      <div className="mt-6 flex justify-end gap-2">
        <Button onClick={onClose} disabled={renewing}>
          {expired ? 'Batal' : 'Tutup'}
        </Button>
        {expired && (
          <Button variant="primary" aria-disabled={renewing} onClick={() => !renewing && onRenew()}>
            {renewing ? 'Membuat kode…' : 'Buat kode baru'}
          </Button>
        )}
      </div>
    </>
  );
}
