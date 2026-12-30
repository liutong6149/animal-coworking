import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkRooms } from '../rooms.js';
import { Office } from '../office.js';

const data = fileURLToPath(new URL('../../game/data', import.meta.url)), read = f => JSON.parse(fs.readFileSync(path.join(data, f), 'utf8'));
const kinds = Object.fromEntries(fs.readdirSync(path.join(data, 'rooms')).map(f => [f.slice(0, -5), read(`rooms/${f}`)])), plan = read('layouts/studio.json'), base = plan.rooms;
const add = (kind, x, side = 'north', more = {}) => [...base, { id: 'r1', kind, name: '', side, x, ...more }];

test('默认平面图合格；可选房间默认都没有', () => { assert.equal(checkRooms(base, kinds).length, base.length); for (const [k, v] of Object.entries(kinds)) if (v.optional) assert.ok(!base.some(r => r.kind === k), k); assert.deepEqual(Object.keys(kinds).filter(k => kinds[k].optional).sort(), ['gym', 'library', 'restaurant']); });
test('盖房间：没写名字用默认名；重叠、多一间会议室、没有的种类、拆老板办公室都不行', () => {
  assert.equal(checkRooms(add('gym', 14), kinds).at(-1).name, '健身房'); assert.deepEqual(Object.keys(checkRooms(add('gym', 14, 'north', { evil: 1 }), kinds).at(-1)).sort(), ['id', 'kind', 'name', 'side', 'x']);
  assert.throws(() => checkRooms(add('gym', 10), kinds), /重叠/); assert.throws(() => checkRooms(add('meeting', 14), kinds), /只能有/); assert.throws(() => checkRooms(add('pool', 14), kinds), /没有这种/); assert.throws(() => checkRooms(add('gym', 14, 'up'), kinds), /位置/); assert.throws(() => checkRooms(add('gym', NaN), kinds), /位置/);
  assert.throws(() => checkRooms(base.filter(r => r.kind !== 'boss'), kinds), /老板办公室/); assert.throws(() => checkRooms([...base, base[0]], kinds)); assert.throws(() => checkRooms([], kinds)); assert.throws(() => checkRooms(null, kinds));
});
test('拆房间连空工位一起撤，有人的不行；重启后还在', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-')), stateFile = path.join(dir, 's.json'), out = [];
  const mk = () => new Office({ employees: [], departments: [{ id: 'c', name: '丙', runtime: 'mock', available: true, models: [{ id: 'haiku', tier: 1 }] }], mode: 'mock', adapters: { mock: {} }, workspace: dir, looks: ['cat'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 3, z: 0, rot: 0 }], plan: 2, kinds, stateFile });
  const o = mk(); o.on('message', m => out.push(m)); assert.equal(o.snapshot().rooms, null); o.hire({ department: 'c', desk: { id: 'A1' } });
  assert.throws(() => o.setRooms(base, ['A1']), /还坐在那里/); assert.throws(() => o.setRooms(base, ['nope'])); assert.equal(o.snapshot().rooms, null, '不成就什么都不改');
  o.setRooms(add('library', 14), ['A2']); assert.equal(out.at(-1).type, 'rooms'); assert.ok(!o.desks.has('A2') && o.desks.has('A1'));
  const again = mk(); assert.equal(again.snapshot().rooms.at(-1).kind, 'library'); assert.equal(again.snapshot().plan, 2); assert.equal(again.desks.size, 1);
});
