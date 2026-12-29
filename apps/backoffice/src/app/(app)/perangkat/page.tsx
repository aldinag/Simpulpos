import type { Metadata } from 'next';
import { RequirePermission } from '../me';
import { DevicesScreen } from './devices-screen';

export const metadata: Metadata = { title: 'Perangkat' };

export default function DevicesPage() {
  return (
    <RequirePermission permission="device.manage">
      <DevicesScreen />
    </RequirePermission>
  );
}
