'use client';

import type { Schemas } from '@simpul/contracts';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { Dialog } from '../../../components/dialog';
import { Button, ErrorText } from '../../../components/ui';
import { api, errorMessage, unwrap } from '../../../lib/api';
import { devicesQuery } from './queries';

interface RevokeDialogProps {
  device: Schemas['Device'];
  onClose: () => void;
  onDone: () => void;
}

export function RevokeDialog({ device, onClose, onDone }: RevokeDialogProps) {
  const queryClient = useQueryClient();
  const revoke = useMutation({
    mutationFn: async () => {
      await queryClient.cancelQueries(devicesQuery);
      await unwrap(api.POST('/devices/{id}/revoke', { params: { path: { id: device.id } } }));
    },
    onSuccess: () => {
      queryClient.setQueryData(devicesQuery.queryKey, (list) =>
        list?.map((d) => (d.id === device.id ? { ...d, status: 'revoked' as const } : d)),
      );
      onDone();
    },
    onSettled: () => queryClient.invalidateQueries(devicesQuery),
  });

  return (
    <Dialog title={`Cabut ${device.name}?`} onClose={onClose} busy={revoke.isPending}>
      <p className="mt-3 text-neutral-700">
        Kasir yang sedang masuk di tablet ini akan dikeluarkan. Untuk dipakai lagi, tablet harus
        dihubungkan ulang dengan kode baru.
      </p>
      {revoke.isError && (
        <div className="mt-4">
          <ErrorText>{errorMessage(revoke.error)}</ErrorText>
        </div>
      )}
      <div className="mt-6 flex justify-end gap-2">
        <Button onClick={onClose} disabled={revoke.isPending}>
          Batal
        </Button>
        <Button
          variant="danger"
          aria-disabled={revoke.isPending}
          onClick={() => !revoke.isPending && revoke.mutate()}
        >
          {revoke.isPending ? 'Mencabut…' : 'Cabut perangkat'}
        </Button>
      </div>
    </Dialog>
  );
}
