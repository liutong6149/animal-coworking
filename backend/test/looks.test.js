// 花色和配饰：界面给的核对一遍，没给就随机；存进名册
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Office } from '../office.js';

const styles = { coats: { cat: ['base', 'calico'], duck: ['base', 'white'] }, items: { beret: { at: 'top' }, glasses: { at: 'face' }, scarf: { at: 'neck' } } };
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'looks-'));
const make = (stateFile = null, employees = []) => new Office({ employees, departments: [{ id: 'claude', name: 'Claude', available: true, models: [{ id: 'haiku', tier: 1 }] }], adapters: {}, workspace: dir, mode: 'mock', looks: ['cat', 'duck'], styles, stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }], stateFile });

const seat = (i = 0) => ({ x: i * 3, z: 0, rot: 0 });
test('招人时带来的打扮原样留下，不认识的去掉', () => {
  const o = make();
  const e = o.hire({ desk: seat(), name: '甲', look: 'cat', style: { coat: 'calico', wear: ['beret', '../x', 'constructor', 'glasses', 'scarf'], seed: 42.7 } });
  assert.deepEqual(e.style, { coat: 'calico', wear: ['beret', 'glasses'], seed: 42 });
  assert.deepEqual(o.hire({ desk: seat(1), name: '乙', look: 'duck', style: { coat: 'calico', wear: 'beret' } }).style, { coat: 'base', wear: [], seed: 0 });
});
test('没给打扮就随机，花色是这种动物有的', () => {
  const o = make();
  for (let i = 0; i < 20; i++) {
    const e = o.hire({ desk: seat(i) }); assert.ok(styles.coats[e.look].includes(e.style.coat)); assert.ok(e.style.wear.every(w => styles.items[w])); o.fire(e.id);
  }
});
test('换装存进名册；老员工没有打扮这一项也不变样', () => {
  const f = path.join(dir, 'state.json');
  const o = make(f, [{ id: 'old', name: '老员工', role: 'staff', look: 'cat', department: 'claude', model: 'haiku', station: 'A1' }]);
  assert.equal(o.publicState(o.staff.get('old')).style, undefined);
  o.setLook('old', 'duck', { coat: 'white', wear: ['scarf'], seed: 9 });
  assert.deepEqual(make(f).staff.get('old').style, { coat: 'white', wear: ['scarf'], seed: 9 });
  assert.throws(() => o.setLook('old', 'dragon'));
});
