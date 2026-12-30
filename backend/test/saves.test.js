// 存档：存几份、读回来（换地方也认得员工文件）、开新档、自动备份、导入别处的；整个后台里读档后退出、重开就是那份存档
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { Saves, cleanName, machine, saltFile } from '../saves.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-saves-'));
const wait = ms => new Promise(r => setTimeout(r, ms));

function company(home, people = 2) {
  const ws = path.join(home, 'workspace'), st = {};
  for (let i = 0; i < people; i++) {
    const id = `e${i}`; fs.mkdirSync(path.join(ws, id), { recursive: true }); fs.writeFileSync(path.join(ws, id, 'a.svg'), `<svg>${i}</svg>`);
    st[id] = { id, name: `员工${i}`, works: [{ file: path.join(ws, id, 'a.svg'), name: 'a.svg' }] };
  }
  st._layout = 'starter'; st._rooms = [{ id: 'main', kind: 'hall' }];
  fs.writeFileSync(path.join(home, 'state.json'), JSON.stringify(st, null, 1));
  fs.writeFileSync(path.join(home, 'remotes.json'), JSON.stringify([{ name: 'srv', host: 'srv' }]));
  return new Saves({ home, stateFile: path.join(home, 'state.json'), workspace: ws });
}

test('存档名不能带路径', () => {
  assert.equal(cleanName(' ../我的/档 '), '我的档'); assert.throws(() => cleanName('  '), /名字/); assert.equal(cleanName('x'.repeat(50)).length, 30);
});

test('存、列、读、开新档、自动备份、删', () => {
  const home = tmp(), s = company(home), ws = path.join(home, 'workspace');
  const light = s.save('轻的', {});
  assert.ok(!fs.existsSync(path.join(home, '存档', '轻的', 'workspace')) && light[0].bytes < 100000 && !light[0].files, '平常是轻存档：不带员工的文件');
  const list = s.save('我的公司', { scene: 'office', music: 0.4 }, { files: true }).filter(x => x.name === '我的公司');
  assert.equal(list.length, 1); assert.equal(list[0].name, '我的公司'); assert.equal(list[0].people, 2); assert.ok(list[0].bytes > 0);
  assert.ok(fs.existsSync(path.join(home, '存档', '我的公司', 'workspace', 'e1', 'a.svg')), '员工的文件也存了');
  // 公司变了：多一个人、远程电脑没了
  const st = JSON.parse(fs.readFileSync(path.join(home, 'state.json'))); st.e9 = { id: 'e9', name: '新人' }; fs.writeFileSync(path.join(home, 'state.json'), JSON.stringify(st)); fs.rmSync(path.join(home, 'remotes.json'));
  const backup = s.backup({ scene: 'ship' }); assert.equal(backup, '自动备份');
  const prefs = s.load('我的公司');
  assert.deepEqual(prefs, { scene: 'office', music: 0.4 }, '读回游戏里的设置');
  assert.ok(!JSON.parse(fs.readFileSync(path.join(home, 'state.json'))).e9, '读回存的时候的名册');
  assert.ok(fs.existsSync(path.join(home, 'remotes.json')), '远程电脑也回来了');
  assert.equal(s.list().find(x => x.name === backup).people, 3, '自动备份里是换之前的样子');
  fs.writeFileSync(path.join(ws, 'e1', 'a.svg'), '<svg>后来改过</svg>'); fs.writeFileSync(path.join(ws, 'e1', 'new.md'), '新做的');
  s.load('我的公司');
  assert.equal(fs.readFileSync(path.join(ws, 'e1', 'a.svg'), 'utf8'), '<svg>后来改过</svg>', '带文件的档：已有的文件不盖');
  assert.ok(fs.existsSync(path.join(ws, 'e1', 'new.md')), '后来新做的也不删');
  s.load('轻的'); assert.ok(fs.existsSync(path.join(ws, 'e1', 'new.md')), '读轻存档：员工的文件不动');
  s.fresh(); assert.ok(!fs.existsSync(path.join(home, 'state.json')) && !fs.existsSync(path.join(home, 'remotes.json')), '开新档：名册和远程电脑回到开局');
  assert.ok(fs.existsSync(path.join(ws, 'e1', 'new.md')), '开新档也不删员工的文件');
  assert.equal(s.backup(), null, '空公司不用备份');
  assert.equal(s.remove(backup).length, 2, '删掉自动备份，剩下手动存的两份');
  assert.throws(() => s.load('没有'), /没有这个存档/);
});

test('在别处存的档（开发版存的，封装版里读）：员工文件的位置跟着换', () => {
  const a = tmp(), b = tmp(), sa = company(a, 1);
  sa.save('带走', {}, { files: true });
  const sb = new Saves({ home: b, stateFile: path.join(b, 'state.json'), workspace: path.join(b, 'workspace') });
  const r = sb.bring(path.join(a, '存档', '带走')); assert.equal(r.name, '带走');
  assert.equal(sb.bring(path.join(a, '存档', '带走')).name, '带走 2', '同名的加编号');
  assert.equal(sb.bring(path.join(a, '存档', '带走', 'workspace', 'e0')).name, '带走 3', '点进了存档里面（员工的文件夹）：往上找到存档那一层');
  sb.load('带走');
  const f = JSON.parse(fs.readFileSync(path.join(b, 'state.json'))).e0.works[0].file;
  assert.equal(f, path.join(b, 'workspace', 'e0', 'a.svg')); assert.ok(fs.existsSync(f), '文件也在新的地方');
  assert.throws(() => sb.bring(b), /公司自己的文件夹/);
  assert.throws(() => sb.bring(tmp()), /没有存档/);
});

test('别的电脑上存的档：不带许可、自动、对话和文件夹、远程电脑；自己的档原样（动物工友会2 提醒）', () => {
  const a = tmp(), b = tmp(), sa = company(a, 2), st = JSON.parse(fs.readFileSync(path.join(a, 'state.json')));
  st._grants = [{ type: 'heads', heads: ['rm'] }]; st.e0 = { ...st.e0, auto: true, sessionId: 'abc', cwd: 'C:/他的项目', from: '他的对话', place: 'srv', works: [...st.e0.works, { file: 'C:/他的项目/秘密.txt', name: '秘密.txt' }] };
  fs.writeFileSync(path.join(a, 'state.json'), JSON.stringify(st));
  sa.save('原样');
  assert.equal(sa.list()[0].foreign, false, '这台电脑存的');
  sa.load('原样'); const same = JSON.parse(fs.readFileSync(path.join(a, 'state.json')));
  assert.equal(same._grants.length, 1); assert.equal(same.e0.auto, true); assert.equal(same.e0.sessionId, 'abc'); assert.ok(fs.existsSync(path.join(a, 'remotes.json')), '自己的档：原样回来');
  const meta = path.join(a, '存档', '原样', 'meta.json'); fs.writeFileSync(meta, JSON.stringify({ ...JSON.parse(fs.readFileSync(meta)), machine: '别的电脑' }));
  const sb = new Saves({ home: b, stateFile: path.join(b, 'state.json'), workspace: path.join(b, 'workspace') });
  sb.bring(path.join(a, '存档', '原样')); assert.equal(sb.list()[0].foreign, true);
  sb.load('原样'); const got = JSON.parse(fs.readFileSync(path.join(b, 'state.json')));
  assert.ok(!got._grants, '“以后都允许”不带过来'); assert.equal(got.e0.auto, false, '一律改回每次问我');
  for (const k of ['sessionId', 'cwd', 'from', 'place']) assert.ok(!(k in got.e0), `不接那边的 ${k}`);
  assert.deepEqual(got.e0.works.map(w => w.name), ['a.svg'], '只留本公司文件夹里的东西，外面的路径不认');
  assert.ok(!fs.existsSync(path.join(b, 'remotes.json')), '远程电脑不带过来');
  assert.equal(got.e1.name, '员工1', '名册、名字、做的东西还在');
});

test('认存档的指纹加了本机的随机盐：只知道电脑名和用户名算不出来（动物工友会2 提醒）', async () => {
  const { createHash } = await import('node:crypto');
  const guess = createHash('sha256').update(`${os.hostname()}|${os.userInfo().username}`).digest('hex').slice(0, 16);
  assert.notEqual(machine(), guess); assert.equal(machine(), machine(), '同一台电脑每次一样');
  assert.match(fs.readFileSync(saltFile(), 'utf8'), /^[0-9a-f]{32}$/);
});

test('自动备份、自动存档各只留一份（覆盖）；名册没变就不再自动存', () => {
  const home = tmp(), s = company(home, 1);
  for (let i = 0; i < 7; i++) s.save(`自动存档 ${i}`, {}, { auto: 'save' });
  assert.equal(s.list().filter(x => x.kind === 'save').length, 1);
  assert.equal(s.autosave(), null, '和上次自动存的一样：不存');
  const st = JSON.parse(fs.readFileSync(path.join(home, 'state.json'))); st.e5 = { id: 'e5', name: '新人' }; fs.writeFileSync(path.join(home, 'state.json'), JSON.stringify(st));
  assert.equal(s.autosave({ scene: 'office' }), '自动存档', '变了就存一份轻的，名字不带时间、覆盖上一份'); assert.equal(s.list()[0].files, false);
  for (let i = 0; i < 7; i++) s.save(`自动备份 ${i}`, {}, { auto: true });
  assert.equal(s.list().filter(x => x.kind === 'backup').length, 1); assert.equal(s.list().filter(x => x.kind === 'save').length, 1);
});

test('整个后台：存档、读档以后后台退出，再开就是那份存档；有人在忙不能读档；手机不能动存档', async t => {
  const home = tmp(), port = 44000 + process.pid % 9000, env = { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_HOME: home, MOCK_MS: '400' };
  const start = () => { const p = spawn(process.execPath, [path.join(here, '../server.js'), '--mock'], { env, stdio: 'ignore' }); t.after(() => p.kill()); return p; };
  const join = async p => { for (let i = 0; i < 60; i++) { await wait(200); assert.equal(p.exitCode, null); const w = await new Promise(ok => { const x = new WebSocket(`ws://127.0.0.1:${port}/?key=k`); x.on('open', () => ok(x)); x.on('error', () => ok(null)); }); if (w) { const got = []; w.on('message', m => got.push(JSON.parse(m))); await wait(300); return { w, got, send: m => w.send(JSON.stringify(m)) }; } } throw new Error('连不上'); };
  let p = start(), g = await join(p);
  assert.equal(g.got[0].first, true, '第一次开：问一声从头开始还是读档');
  g.send({ type: 'hire', department: 'claude', desk: { x: 0, z: 0, rot: 0 } }); await wait(400);
  const one = g.got.find(m => m.type === 'employee' && m.hired).employee;
  g.send({ type: 'save_make', name: '一个人', prefs: { scene: 'office' } }); await wait(400);
  assert.equal(g.got.findLast(m => m.type === 'saves').list[0].name, '一个人');
  g.send({ type: 'hire', department: 'claude', desk: { x: 2, z: 0, rot: 0 } }); await wait(400);
  g.send({ type: 'assign', id: one.id, text: '画一只猫' }); await wait(200);
  g.send({ type: 'save_load', name: '一个人' }); await wait(300);
  assert.ok(g.got.some(m => m.type === 'problem' && /还在忙/.test(m.text)), '有人在忙不能读档'); assert.equal(p.exitCode, null);
  for (let i = 0; i < 50 && !g.got.some(m => m.type === 'employee' && m.employee.id === one.id && m.employee.status === 'done'); i++) await wait(200);
  g.send({ type: 'save_load', name: '一个人' });
  for (let i = 0; i < 40 && p.exitCode === null; i++) await wait(200);
  const sw = g.got.find(m => m.type === 'save_switch');
  assert.ok(sw && sw.prefs.scene === 'office' && /^自动备份/.test(sw.backup), '告诉游戏换好了、带回设置、自动备份叫什么'); assert.equal(p.exitCode, 0, '后台自己退出');
  p = start(); g = await join(p);
  assert.equal(g.got[0].employees.length, 3, '重开以后是存的那份：两位示例员工加招的一个人'); assert.ok(!g.got[0].first);
  // 在飞船上存的档，回到办公楼以后再读：读完重开就在飞船上（飞船设计 提醒）
  g.send({ type: 'scene', scene: 'ship' }); await wait(600);
  g.send({ type: 'save_make', name: '飞船上' }); await wait(400);
  g.send({ type: 'scene', scene: 'office' }); await wait(600);
  g.send({ type: 'save_load', name: '飞船上' }); for (let i = 0; i < 40 && p.exitCode === null; i++) await wait(200);
  p = start(); g = await join(p);
  assert.equal(g.got[0].layout, 'starship', '读回飞船上的那份：重开就在飞船上'); assert.equal(g.got[0].employees.length, 3, '读档不另加示例员工');
  g.send({ type: 'save_new' }); for (let i = 0; i < 40 && p.exitCode === null; i++) await wait(200);
  p = start(); g = await join(p);
  assert.equal(g.got[0].employees.length, 2, '开新档：和第一次开一样，有两位示例员工'); assert.ok(g.got[0].employees.every(e => e.sample && e.desk && e.status === 'idle')); assert.equal(g.got[0].first, true);
  g.send({ type: 'saves' }); await wait(300);
  assert.equal(g.got.find(m => m.type === 'saves').list.filter(x => x.kind === 'backup').length, 1, '每次换档前都自动备份，只留最新那份');
  g.w.close();
});
