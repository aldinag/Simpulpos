'use client';

import type { Schemas } from '@simpul/contracts';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { type FormEvent, useState } from 'react';
import { Dialog } from '../../../components/dialog';
import { Button, ErrorText } from '../../../components/ui';
import { api, errorMessage, unwrap } from '../../../lib/api';
import { DeviceNameField } from './device-name-field';
import { devicesQuery } from './queries';

interface RenameDialogProps {
  device: Schemas['Device'];
  onClose: () => void;
  onDone: (name: string) => void;
}

export function RenameDialog({ device, onClose, onDone }: RenameDialogProps) {
  const queryClient = useQueryClient();
  const [name, setName] = useState(device.name);
  const [invalid, setInvalid] = useState(false);
  const rename = useMutation({
    mutationFn: async (newName: string) => {
      // Hasil pemuatan daftar yang dimulai sebelum perubahan ini sudah basi.
      await queryClient.cancelQueries(devicesQuery);
      return unwrap(
        api.PATCH('/devices/{id}', {
          params: { path: { id: device.id } },
          body: { name: newName },
        }),
      );
    },
    onSuccess: (updated) => {
      queryClient.setQueryData(devicesQuery.queryKey, (list) =>
        list?.map((d) => (d.id === updated.id ? updated : d)),
      );
      onDone(updated.name);
    },
    onSettled: () => queryClient.invalidateQueries(devicesQuery),
  });

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (rename.isPending) return;
    const trimmed = name.trim();
    setInvalid(!trimmed);
    if (!trimmed) return event.currentTarget.querySelector('input')?.focus();
    if (trimmed === device.name) return onClose();
    rename.mutate(trimmed);
  }

  return (
    <Dialog title="Ubah nama perangkat" onClose={onClose} busy={rename.isPending}>
      <form noValidate onSubmit={submit} className="mt-4 space-y-4">
        <DeviceNameField value={name} onChange={setName} invalid={invalid} />
        {rename.isError && <ErrorText>{errorMessage(rename.error)}</ErrorText>}
        <div className="flex justify-end gap-2">
          <Button onClick={onClose} disabled={rename.isPending}>
            Batal
          </Button>
          <Button type="submit" variant="primary" aria-disabled={rename.isPending}>
            {rename.isPending ? 'Menyimpan…' : 'Simpan'}
          </Button>
        </div>
      </form>
    </Dialog>
  );
}
