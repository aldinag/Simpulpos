import type { Schemas } from '@simpul/contracts';

type Me = Pick<Schemas['Me'], 'grants' | 'outlets'>;

const grantsWith = (me: Me, permission: string) =>
  me.grants.filter((g) => g.permissions.includes('*') || g.permissions.includes(permission));

/** Punya izin ini di outlet mana pun. Hanya untuk tampilan; server tetap memeriksa sendiri. */
export const canAnywhere = (me: Me, permission: string) => grantsWith(me, permission).length > 0;

export function outletsWith(me: Me, permission: string) {
  const grants = grantsWith(me, permission);
  return me.outlets.filter((outlet) =>
    grants.some((g) => g.outlet_id === null || g.outlet_id === outlet.id),
  );
}
