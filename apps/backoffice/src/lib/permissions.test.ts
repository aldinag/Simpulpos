import { expect, it } from 'vitest';
import { canAnywhere, outletsWith } from './permissions';

const outlets = ['a', 'b'].map((id) => ({ id, code: id, name: id }));
const me = (outlet_id: string | null, ...permissions: string[]) => ({
  outlets,
  grants: [{ outlet_id, permissions }],
});
const ids = (value: ReturnType<typeof me>) =>
  outletsWith(value, 'device.manage').map((outlet) => outlet.id);

it('izin di satu outlet tidak berlaku di outlet lain', () => {
  expect(canAnywhere(me('b', 'device.manage'), 'device.manage')).toBe(true);
  expect(ids(me('b', 'device.manage'))).toEqual(['b']);
});

it('* dan outlet null berlaku menyeluruh', () => {
  expect(ids(me(null, '*'))).toEqual(['a', 'b']);
  expect(ids(me('a', '*'))).toEqual(['a']);
});

it('tanpa izin tidak ada outlet', () => {
  expect(canAnywhere(me(null, 'report.view'), 'device.manage')).toBe(false);
  expect(ids(me(null, 'report.view'))).toEqual([]);
});
