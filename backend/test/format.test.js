// 存档格式：版本号、一步步升级、新版游戏存的不破坏、不认识的字段原样留着、存档读回（规则见 PLAN.md“存档兼容规则”）
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { FORMAT, STEPS, upgrade, formatOf, TooNew } from '../format.js';
import { Office } from '../office.js';
import { Saves } from '../saves.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-format-'));
const read = f => JSON.parse(fs.readFileSync(f, 'utf8'));
const make = stateFile => new Office({ employees: [], departments: [{ id: 'd', name: 'D', available: true, models: [{ id: 'm', tier: 1 }] }], adapters: {}, workspace: path.dirname(stateFile), mode: 'mock', looks: ['cat'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }], stateFile });

test('版本号：没写的算第 1 版；现在是第 1 版，每一版都有升上来的步骤', () => {
  assert.equal(formatOf({}), 1); assert.equal(formatOf(null), 1); assert.equal(formatOf({ _format: 'x' }), 1); assert.equal(formatOf({ _format: 3 }), 3);
  assert.ok(Number.isInteger(FORMAT) && FORMAT >= 1);
  for (let v = 1; v < FORMAT; v++) assert.equal(typeof STEPS[v], 'function', `缺第 ${v} 版升到第 ${v + 1} 版的步骤`);
  assert.deepEqual(upgrade({ e0: { name: '甲' } }), { e0: { name: '甲' }, _format: FORMAT }, '第 1 版的名册：原样，加上版本号');
});

test('旧版名册一步步升上来（假装现在是第 3 版）：按顺序跑每一步，原来那份不动', () => {
  const ran = [], steps = {
    1: st => { ran.push(1); st._desks = st._desks ?? []; for (const [k, e] of Object.entries(st)) if (!k.startsWith('_') && e.seat) { e.desk = e.seat; delete e.seat; } return st; },
    2: st => { ran.push(2); st._layout ??= 'starter'; return st; },
  };
  const old = { e0: { name: '甲', seat: 'A1' } };
  const now = upgrade(old, { steps, now: 3 });
  assert.deepEqual(ran, [1, 2]);
  assert.deepEqual(now, { e0: { name: '甲', desk: 'A1' }, _desks: [], _layout: 'starter', _format: 3 });
  assert.deepEqual(old, { e0: { name: '甲', seat: 'A1' } }, '原来那份没被改');
  assert.deepEqual(upgrade({ _format: 2, e0: { name: '乙' } }, { steps, now: 3 }), { _format: 3, e0: { name: '乙' }, _layout: 'starter' }, '第 2 版的只跑最后一步');
  assert.throws(() => upgrade({}, { steps: { 1: st => st }, now: 3 }), /第 2 版升到第 3 版/, '少了一步就报错，不硬读');
});

test('新版游戏存的名册：照着读，不往回写，提示先升级游戏', () => {
  const f = path.join(tmp(), 'state.json');
  const text = JSON.stringify({ _format: FORMAT + 1, _desks: [{ id: 'A1', x: 0, z: 0, rot: 0 }], _brandNew: { x: 1 }, e0: { name: '甲', department: 'd', presence: 'away', future: 7 } }, null, 1);
  fs.writeFileSync(f, text);
  assert.throws(() => upgrade(JSON.parse(text)), e => e instanceof TooNew && /新版游戏存的，先升级游戏/.test(e.message));
  const o = make(f);
  assert.match(o.tooNew, /先升级游戏/);
  assert.equal(o.staff.get('e0')?.name, '甲', '能看的照样看');
  o.countTalk('e0'); o.setAuto('e0', true); o.rename?.('e0', '乙');
  assert.equal(fs.readFileSync(f, 'utf8'), text, '名册一个字都没改');
});

test('不认识的字段原样留着（以后新版加的，旧版读了再存不丢）；缺的字段给默认值', () => {
  const f = path.join(tmp(), 'state.json');
  fs.writeFileSync(f, JSON.stringify({ _desks: [{ id: 'A1', x: 0, z: 0, rot: 0 }], _future: { mood: 'sunny', list: [1, 2] }, e0: { name: '甲', department: 'd', hobby: 'tea', pet: { kind: 'fish' }, station: 'A1' } }));
  const o = make(f);
  const e = o.staff.get('e0');
  assert.equal(e.presence, 'here'); assert.equal(e.tasksDone, 0); assert.deepEqual(e.works, []); assert.equal(e.look, 'cat');
  o.setAuto('e0', true);
  const st = read(f);
  assert.equal(st._format, FORMAT, '存的时候写上版本号');
  assert.deepEqual(st._future, { mood: 'sunny', list: [1, 2] }, '不认识的顶层字段还在');
  assert.equal(st.e0.hobby, 'tea'); assert.deepEqual(st.e0.pet, { kind: 'fish' }, '员工身上不认识的字段还在');
  assert.equal(st.e0.auto, true, '认识的照常存');
  assert.ok(!('station' in st.e0), '已经换掉的老字段不再写回');
  const again = make(f); again.setAuto('e0', false);
  assert.equal(read(f).e0.hobby, 'tea', '再读再存还在');
});

test('存档：带版本号；读回来不认识的字段还在；新版游戏存的档读不了，现在的公司一点不动', () => {
  const home = tmp(), stateFile = path.join(home, 'state.json'), ws = path.join(home, 'workspace'); fs.mkdirSync(ws);
  fs.writeFileSync(stateFile, JSON.stringify({ _desks: [{ id: 'A1', x: 0, z: 0, rot: 0 }], _future: 1, e0: { name: '甲', department: 'd', hobby: 'tea' } }));
  make(stateFile);                                  // 读一遍、存一遍（写上版本号）
  const s = new Saves({ home, stateFile, workspace: ws });
  s.save('今天的', { scene: 'office', _format: FORMAT });
  const meta = read(path.join(home, '存档', '今天的', 'meta.json'));
  assert.equal(meta._format, FORMAT); assert.equal(read(path.join(home, '存档', '今天的', 'state.json'))._format, FORMAT);
  fs.writeFileSync(stateFile, JSON.stringify({ e1: { name: '乙', department: 'd' } }));      // 公司变了
  assert.deepEqual(s.load('今天的'), { scene: 'office', _format: FORMAT });
  const back = read(stateFile); assert.equal(back._future, 1); assert.equal(back.e0.hobby, 'tea'); assert.ok(!back.e1, '读回存的时候那份');
  // 别人用新版游戏存的档
  const newer = path.join(home, '存档', '新版的'); fs.cpSync(path.join(home, '存档', '今天的'), newer, { recursive: true });
  fs.writeFileSync(path.join(newer, 'meta.json'), JSON.stringify({ ...meta, name: '新版的', _format: FORMAT + 1 }));
  assert.equal(s.list().find(x => x.name === '新版的').newer, true, '列表里标出来');
  assert.ok(!s.list().find(x => x.name === '今天的').newer);
  const before = fs.readFileSync(stateFile, 'utf8');
  assert.throws(() => s.load('新版的'), e => e instanceof TooNew && /先升级游戏/.test(e.message));
  assert.equal(fs.readFileSync(stateFile, 'utf8'), before, '现在的公司没被动');
  fs.writeFileSync(path.join(newer, 'meta.json'), JSON.stringify(meta));                     // 只有名册是新版的、设置是新版的，也一样
  fs.writeFileSync(path.join(newer, 'state.json'), JSON.stringify({ _format: FORMAT + 1 }));
  assert.throws(() => s.check('新版的'), TooNew);
  fs.writeFileSync(path.join(newer, 'state.json'), '{}'); fs.writeFileSync(path.join(newer, 'settings.json'), JSON.stringify({ _format: FORMAT + 1 }));
  assert.throws(() => s.check('新版的'), TooNew);
});
