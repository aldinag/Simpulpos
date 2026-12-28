/** Peran bawaan setiap bisnis baru. Izin mengikuti docs/07-api/api-spec.md. */
export const SYSTEM_ROLES = [
  { code: 'owner', name: 'Owner', permissions: ['*'] },
  {
    code: 'admin_gudang',
    name: 'Admin Gudang',
    permissions: [
      'catalog.read',
      'catalog.write',
      'stock.read',
      'stock.adjust',
      'stock.receive',
      'stock.transfer',
      'stock.opname',
      'channel.mapping',
    ],
  },
  {
    code: 'kasir',
    name: 'Kasir',
    permissions: [
      'pos.sell',
      'pos.hold',
      'pos.split',
      'shift.open',
      'shift.close',
      'cash.move',
      'order.read',
      'order.online.accept',
      'menu.toggle',
    ],
  },
  {
    code: 'supervisor',
    name: 'Supervisor',
    permissions: [
      'pos.sell',
      'order.read',
      'order.void',
      'order.refund',
      'discount.override',
      'shift.close',
    ],
  },
] as const;
