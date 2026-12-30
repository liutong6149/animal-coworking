import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { Office } from '../office.js';

// 两个场景：办公楼（户型 lo）和战舰（户型 ls）。户型、场景文件用假的，不读 game/data
const LAYOUTS = {
  lo: { scene: 'office', version: 2, stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 3, z: 0, rot: 0 }] },
  lo2: { version: 1, stations: [{ id: 'B1', x: 9, z: 9, rot: 0 }] },
  ls: { scene: 'ship', version: 1, boss: 'bridge', span: [-30, 30], stations: [{ id: 'S1', x: 0, z: -5, rot: 0 }, { id: 'S2', x: 1.5, z: -5, rot: 0 }, { id: 'S3', x: 5, z: 1.5, rot: 90 }] },
};
const SCENES = { office: { layout: 'lo' }, ship: { layout: 'ls' }, broken: { layout: 'nope' } };
const kinds = {
  boss: { name: '老板办公室', w: 6, most: 1 }, office: { name: '小办公室', w: 7 },
  bridge: { name: '舰桥', w: 12, most: 1, scene: 'ship' }, cabin: { name: '小工作舱', w: 6, scene: 'ship' },
};
const deps = [{ id: 'c', name: '丙', runtime: 'mock', available: true, models: [{ id: 'haiku', tier: 1 }] }];

function setup() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-scene-')), stateFile = path.join(dir, 's.json'), out = [];
  const mk = layout => new Office({ employees: [], departments: deps, mode: 'mock', adapters: { mock: {} }, workspace: dir, looks: ['cat'], stations: LAYOUTS.lo.stations, plan: 2, kinds, stateFile, layout,
    layouts: id => LAYOUTS[id] ?? null, sceneDefs: n => SCENES[n] ?? null });
  return { dir, stateFile, out, mk };
}
const seats = o => Object.fromEntries([...o.staff.values()].map(e => [e.name, e.desk]));

test('换到战舰：桌子换成那边的，员工都还在岗、只是没座位；换回来各回各的座位', () => {
  const { dir, stateFile, out, mk } = setup(), o = mk('lo');
  o.on('message', m => out.push(m));
  o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } }); o.hire({ department: 'c', name: '乙', desk: { id: 'A2' } });
  const before = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
  assert.equal(o.scene('office'), false, '已经在办公楼：什么都不做');
  assert.equal(o.scene('ship'), true);
  assert.equal(o.layout, 'ls'); assert.deepEqual([...o.desks.keys()], ['S1', 'S2', 'S3']); assert.equal(o.plan, 1);
  assert.deepEqual(seats(o), { 甲: null, 乙: null });
  assert.ok([...o.staff.values()].every(e => e.presence === 'here'), '换场景不是下班');
  const snap = out.at(-1); assert.equal(snap.type, 'snapshot'); assert.equal(snap.layout, 'ls'); assert.equal(snap.desks.length, 3);
  const bak = fs.readdirSync(dir).filter(f => f.startsWith('s.json.bak-'));
  assert.equal(bak.length, 1, '头一回换场景留一份原来的名册'); assert.deepEqual(JSON.parse(fs.readFileSync(path.join(dir, bak[0]), 'utf8')), before);
  // 在战舰上坐下、加一张桌子，再换回去
  const jia = [...o.staff.values()].find(e => e.name === '甲'), yi = [...o.staff.values()].find(e => e.name === '乙');
  o.sit(jia.id, { id: 'S2' }); o.sit(yi.id, { x: 2, z: 2, rot: 0 });
  const newDesk = yi.desk;
  assert.equal(o.scene('office'), true);
  assert.equal(o.layout, 'lo'); assert.deepEqual([...o.desks.keys()], ['A1', 'A2']); assert.equal(o.plan, 2);
  assert.deepEqual(seats(o), { 甲: 'A1', 乙: 'A2' });
  assert.deepEqual(Object.keys(o.scenes), ['ls']); assert.equal(o.scenes.ls._seats[jia.id], 'S2');
  assert.equal(fs.readdirSync(dir).filter(f => f.startsWith('s.json.bak-')).length, 1, '只备份第一次');
  // 重启以后：顶层是办公楼，战舰那份还在，换过去座位也还在
  const again = mk('lo');
  assert.equal(again.layout, 'lo'); assert.deepEqual(Object.keys(again.scenes), ['ls']); assert.ok(!again.staff.has('_scenes'), '_scenes 不是员工');
  again.scene('ship');
  assert.deepEqual(seats(again), { 甲: 'S2', 乙: newDesk }); assert.equal(again.desks.size, 4);
});

test('房间按场景：战舰上只能盖战舰的房间，舰桥不能拆，位置范围按户型', () => {
  const { mk } = setup(), o = mk('lo');
  assert.throws(() => o.setRooms([{ id: 'b', kind: 'bridge', side: 'north', x: 0 }]), /没有这种房间/, '办公楼里没有舰桥');
  o.setRooms([{ id: 'boss', kind: 'boss', side: 'south', x: 0 }, { id: 'o1', kind: 'office', side: 'north', x: 50 }]);
  o.scene('ship');
  assert.equal(o.rooms, null, '第一次来：用户型文件里的房间');
  assert.throws(() => o.setRooms([{ id: 'boss', kind: 'boss', side: 'south', x: 0 }]), /没有这种房间/);
  assert.throws(() => o.setRooms([{ id: 'c1', kind: 'cabin', side: 'north', x: 0 }]), /舰桥不能拆/);
  assert.throws(() => o.setRooms([{ id: 'b', kind: 'bridge', side: 'north', x: 0 }, { id: 'c1', kind: 'cabin', side: 'north', x: 26 }]), /位置不对/);
  o.setRooms([{ id: 'b', kind: 'bridge', side: 'north', x: -6 }, { id: 'c1', kind: 'cabin', side: 'south', x: 0 }]);
  o.scene('office');
  assert.deepEqual(o.rooms.map(r => r.kind), ['boss', 'office'], '办公楼的房间原样回来');
  o.scene('ship');
  assert.deepEqual(o.rooms.map(r => r.kind), ['bridge', 'cabin']);
});

test('不认识的场景、户型文件不在的场景都不换；没写 scene 的户型算办公楼', () => {
  const { mk } = setup(), o = mk('lo2');
  assert.throws(() => o.scene('moon'), /没有这个场景/); assert.throws(() => o.scene('broken'), /没有这个场景/);
  assert.equal(o.layout, 'lo2'); assert.equal(o.scene('office'), false, 'lo2 没写 scene，就是办公楼');
  o.scene('ship'); o.scene('office');
  assert.equal(o.layout, 'lo2', '回办公楼回的是这家自己的那张户型，不是场景文件里的默认');
});

test('星际战舰的真实户型：四边都能盖，气闸那格、舰桥和别的场景的房间不行，可以一间都不盖', () => {
  const data = path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, '$1')), '../../game/data'), read = f => JSON.parse(fs.readFileSync(path.join(data, f), 'utf8'));
  const all = Object.fromEntries(fs.readdirSync(path.join(data, 'rooms')).map(f => [f.slice(0, -5), read(`rooms/${f}`)]));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-ship-'));
  const o = new Office({ employees: [], departments: deps, mode: 'mock', adapters: { mock: {} }, workspace: dir, looks: ['cat'], stations: read('layouts/starter.json').stations, plan: 1, kinds: all, stateFile: path.join(dir, 's.json'), layout: 'starter',
    layouts: id => ['starter', 'starship'].includes(id) ? read(`layouts/${id}.json`) : null, sceneDefs: n => ['office', 'ship'].includes(n) ? read(`scenes/${n}.json`) : null });
  o.hire({ department: 'c', name: '戊', desk: { id: 'A1' } });
  o.scene('ship');
  assert.equal(o.layout, 'starship'); assert.deepEqual([...o.desks.keys()], read('layouts/starship.json').stations.map(s => s.id));
  o.setRooms([]);
  assert.deepEqual(o.rooms, [], '战舰可以一间舱室都没有（舰桥、走廊、气闸是户型自带的）');
  const ok = [{ id: 'a', kind: 'ship_cabin', side: 'north', x: 0 }, { id: 'b', kind: 'ship_lead', side: 'east', x: -6 }, { id: 'c', kind: 'ship_lead', side: 'east', x: -3 }, { id: 'd', kind: 'ship_hall', side: 'west', x: -6 }, { id: 'e', kind: 'ship_cabin', side: 'south', x: 0 }];
  o.setRooms(ok); assert.equal(o.rooms.length, 5);
  assert.throws(() => o.setRooms([...ok, { id: 'f', kind: 'ship_cabin', side: 'south', x: -6 }]), /压到大门/);
  assert.throws(() => o.setRooms([{ id: 'f', kind: 'ship_bridge', side: 'north', x: -6 }]), /不能另盖/);
  assert.throws(() => o.setRooms([{ id: 'f', kind: 'office', side: 'north', x: -6 }]), /没有这种房间/);
  assert.throws(() => o.setRooms([{ id: 'f', kind: 'ship_hall', side: 'north', x: 0 }]), /位置不对/, '12 米的大工作舱只能从一边的头上盖');
  assert.throws(() => o.setRooms([{ id: 'f', kind: 'ship_cabin', side: 'up', x: 0 }]), /位置不对/);
  for (const k of Object.values(all).filter(k => k.scene === 'ship' && !k.fixed)) assert.ok(k.w <= 12 && 12 % k.w === 0, `${k.name}的宽度要能整齐排进 12 米的一边`);
});

test('正在干活、请示中的员工不受影响：只换座位', () => {
  const { mk } = setup(), o = mk('lo');
  o.hire({ department: 'c', name: '丁', desk: { id: 'A1' } });
  const e = [...o.staff.values()][0]; e.sessionId = 'sess-1'; o.jobs.set(e.id, { fake: true });
  o.scene('ship');
  assert.equal(e.sessionId, 'sess-1'); assert.ok(o.jobs.has(e.id)); assert.equal(e.desk, null);
});
