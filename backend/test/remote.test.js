// 远程办公（用户 2026-12-29）：presence 还是 here（能派活、能干活），只是没有工位。
// 两种：自己选的（remote: true，有空位也不回来）和坐不下的（desk 空着，界面看到空位就发 sit）。和下班（away）是两回事
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { Office } from '../office.js';
import { ALLOWED } from '../phone.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-remote-'));
const deps = [{ id: 'c', name: '丙', runtime: 'x', available: true, models: [{ id: 'haiku', tier: 1 }] }];
const STATIONS = [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 3, z: 0, rot: 0 }];
const mk = (more = {}) => { const jobs = []; const o = new Office({ employees: [], departments: deps, mode: 'real', adapters: { x: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: tmp(), looks: ['cat'], stations: STATIONS, ...more }); o.jobs_ = jobs; return o; };

test('设成远程办公：收拾东西回家，桌子留着变空工位，正在干的活不停；能派活；改回来等界面安排座位', () => {
  const stateFile = path.join(tmp(), 's.json'), o = mk({ stateFile }), said = [];
  o.on('message', m => said.push(m));
  const e = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } });
  o.assign(e.id, '写点东西');
  o.setRemote(e.id, true);
  assert.deepEqual([e.presence, e.desk, e.remote], ['here', null, true], '还在岗，只是没工位');
  assert.ok(o.desks.has('A1') && !o.sitter('A1'), '桌子留着，空着');
  assert.ok(o.jobs.has(e.id), '活不停');
  assert.equal(said.findLast(m => m.type === 'employee').employee.remote, true, '发给界面的带 remote');
  assert.ok(said.some(m => m.type === 'desks'), '桌子空出来了：告诉界面');
  assert.equal(JSON.parse(fs.readFileSync(stateFile, 'utf8'))[e.id].remote, true, '记进名册（存档也带着）');
  o.jobs_[0].emit({ type: 'finished', ok: true, text: '好了' });
  o.assign(e.id, '再来一件'); assert.equal(o.jobs.has(e.id), true, '远程的照样能派活');
  o.jobs_[1].emit({ type: 'finished', ok: true, text: '好了' });
  o.setPresence(e.id, 'here'); assert.equal(e.desk, null, '自己选了远程：有空位也不自动回来');
  o.setRemote(e.id, false);
  assert.deepEqual([e.presence, e.desk, e.remote], ['here', null, undefined], '改回来：desk 还空着，等界面找空位');
  o.sit(e.id, { id: 'A2' }); assert.equal(e.desk, 'A2');
  o.setRemote(e.id, true); o.sit(e.id, { id: 'A1' }); assert.equal(e.remote, undefined, '坐下了就不是远程了');
});

test('下班的设成远程办公：以远程的身份叫回来；远程的也算在岗（同事名单、带话）', async () => {
  const o = mk(), a = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } }), b = o.hire({ department: 'c', name: '乙', desk: { id: 'A2' } });
  o.setPresence(b.id, 'away'); o.setRemote(b.id, true);
  assert.deepEqual([b.presence, b.desk, b.remote], ['here', null, true]);
  o.assign(a.id, '看看谁有空');
  const list = await o.jobs_[0].j.call('staff');
  assert.match(list, /乙｜.*｜有空/, '远程的在同事名单里是有空');
  assert.match(await o.jobs_[0].j.call('note', { name: '乙', text: '你好' }), /乙收到了/, '能给远程的带话');
});

test('开门：在岗的坐不下就远程办公（不再变成下班）；自己选了远程的不给桌子', () => {
  const dir = tmp(), stateFile = path.join(dir, 's.json');
  const o = mk({ stateFile });
  const a = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } }), b = o.hire({ department: 'c', name: '乙', desk: { id: 'A2' } });
  o.hire({ department: 'c', name: '丙丙', desk: { x: 6, z: 0, rot: 0 } }); o.hire({ department: 'c', name: '丁丁', desk: { x: 9, z: 0, rot: 0 } });
  o.setRemote(a.id, true);
  const s = JSON.parse(fs.readFileSync(stateFile, 'utf8')); delete s._desks; fs.writeFileSync(stateFile, JSON.stringify(s));      // 桌子只剩户型里那两张：丙丙、丁丁自己的桌子没了，只空着一张 A1
  const o2 = mk({ stateFile }), got = n => [...o2.staff.values()].find(e => e.name === n);
  assert.deepEqual([got('甲').presence, got('甲').desk, got('甲').remote], ['here', null, true], '自己选了远程的：A1 空着也不给');
  assert.equal(got('乙').desk, 'A2', '坐得下的坐回原位');
  assert.deepEqual([got('丙丙').desk, got('丁丁').desk].sort(), [null, 'A1'].sort(), '丙丙、丁丁一个坐 A1，另一个坐不下');
  assert.ok([...o2.staff.values()].every(e => e.presence === 'here'), '坐不下的是远程办公，没有人被改成下班');
});

test('换场景：远程办公的不分座位，换回来也不分', () => {
  const LAYOUTS = { lo: { scene: 'office', version: 1, stations: STATIONS }, ls: { scene: 'ship', version: 1, stations: [{ id: 'S1', x: 0, z: -5, rot: 0 }] } };
  const o = mk({ layout: 'lo', layouts: id => LAYOUTS[id] ?? null, sceneDefs: n => ({ office: { layout: 'lo' }, ship: { layout: 'ls' } })[n] ?? null, kinds: {} });
  const a = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } }), b = o.hire({ department: 'c', name: '乙', desk: { id: 'A2' } });
  o.setRemote(a.id, true);
  o.scene('ship'); assert.deepEqual([a.desk, b.desk], [null, null]);
  o.scene('office');
  assert.equal(a.desk, null, '远程的换回来也不坐回去'); assert.equal(b.desk, 'A2', '别人照旧坐回原位');
  assert.equal(a.presence, 'here');
});

test('新公司的示例员工：还没用过时换语言，名字职位跟着换；派过活、改过名的不动', () => {
  const o = mk();
  const s = o.hire({ department: 'c', name: '麻薯', title: '研究员', desk: { id: 'A1' }, sample: true }), t = o.hire({ department: 'c', name: '豆包', title: '编辑', desk: { id: 'A2' }, sample: true });
  assert.equal(s.sample, true);
  o.assign(t.id, '干活'); assert.equal(t.sample, undefined, '派过活就是正式员工');
  o.renameSamples(['Mochi', 'Bun'], ['Researcher']);
  assert.ok(['Mochi', 'Bun'].includes(s.name) && s.title === 'Researcher', '没用过的换成英文名');
  assert.equal(t.name, '豆包', '用过的不动');
  o.rename(s.id, '小白'); o.renameSamples(['Mochi', 'Bun'], ['Researcher']); assert.equal(s.name, '小白', '改过名的不动');
});

test('远程办公的开关只在电脑上的游戏里：手机发不了', () => {
  assert.ok(!ALLOWED.has('remote'));
});

test('下班的人：派活、说话、同事带话都会远程唤醒（变成远程办公，照常干活）；离职的不行', async () => {
  const o = mk(), said = [];
  o.on('message', m => said.push(m));
  const a = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } }), b = o.hire({ department: 'c', name: '乙', desk: { id: 'A2' } });
  o.setPresence(a.id, 'away');
  o.assign(a.id, '写个总结');
  assert.deepEqual([a.presence, a.desk, a.remote], ['here', null, true], '派活：远程唤醒');
  assert.ok(o.jobs.has(a.id), '照常干活');
  assert.ok(said.some(m => m.type === 'problem' && /远程工作/.test(m.text)), '游戏里说一声');
  assert.ok(o.desks.has('A1') && !o.sitter('A1'), '原来的桌子空着');
  o.jobs_[0].emit({ type: 'finished', ok: true, text: '好了' });
  o.setPresence(b.id, 'away');
  await o.tell(b.id, '在吗'); assert.equal(b.presence, 'here', '说话（没在忙就是派活）也唤醒');
  o.jobs_[1].emit({ type: 'finished', ok: true, text: '在' });
  o.setPresence(b.id, 'away'); o.assign(a.id, '让乙也看看');
  assert.match(await o.jobs_[2].j.call('staff'), /乙｜.*｜下班了（找 ta 会叫醒/);
  assert.match(await o.jobs_[2].j.call('note', { name: '乙', text: '看一下' }), /乙收到了/, '同事带话：唤醒以后收到');
  assert.equal(b.presence, 'here');
  o.jobs_[2].emit({ type: 'finished', ok: true, text: '' }); o.jobs_[3].emit({ type: 'finished', ok: true, text: '' });
  o.fire(b.id);
  assert.throws(() => o.assign(b.id, '回来'), /没有这个员工/, '离职的叫不回来');
  assert.match(await (o.assign(a.id, 'x'), o.jobs_[4].j.call('note', { name: '乙', text: 'hi' })), /没有叫“乙”的同事/);
});

test('不删对话：离职、开新档都不碰 Claude Code / Codex 的对话文件和员工的文件夹', async () => {
  const { Saves } = await import('../saves.js');
  const home = tmp(), ws = path.join(home, 'workspace'), stateFile = path.join(home, 'state.json');
  const talk = path.join(home, '.claude', 'projects', 'C--w', 'abc.jsonl'), roll = path.join(home, '.codex', 'sessions', '2026', 'rollout-x.jsonl');
  for (const f of [talk, roll]) { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, '{"x":1}\n'); }
  const o = mk({ stateFile, workspace: ws }), e = o.hire({ department: 'c', name: '甲', desk: { id: 'A1' } });
  fs.mkdirSync(path.join(ws, e.id), { recursive: true }); fs.writeFileSync(path.join(ws, e.id, 'out.md'), '做的东西');
  Object.assign(e, { sessionId: 'abc', cwd: path.dirname(talk) });
  o.fire(e.id);
  new Saves({ home, stateFile, workspace: ws }).fresh();
  assert.ok(fs.existsSync(talk) && fs.existsSync(roll), '对话文件都在');
  assert.ok(fs.existsSync(path.join(ws, e.id, 'out.md')), '员工做的东西在');
  assert.ok(!fs.existsSync(stateFile), '开新档只换名册');
});
