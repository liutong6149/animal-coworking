// 工作统计：老板说了几句、跟几位员工说过话、员工面板开着多久。按本地日期记；关掉不计；跨天分开；存进名册，存档带上；只在电脑上的游戏里能要数据
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { Office } from '../office.js';
import { Saves, tame } from '../saves.js';
import { ALLOWED } from '../phone.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-stats-'));
const wait = ms => new Promise(r => setTimeout(r, ms));
const people = [{ id: 'a', name: '甲', title: 't', department: 'd', model: 'm' }, { id: 'b', name: '乙', title: 't', department: 'd', model: 'm' }];
const make = (stateFile, more = {}) => new Office({ employees: people, departments: [{ id: 'd', name: 'D', available: true, models: [{ id: 'm', tier: 1 }] }], adapters: {}, workspace: path.dirname(stateFile), mode: 'mock', looks: ['cat'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 2, z: 0, rot: 0 }], stateFile, ...more });
const at = (y, mo, d, h = 12, mi = 0) => () => new Date(y, mo - 1, d, h, mi);

test('数老板说的话：条数、跟几位说过；不认识的人不算；工作时长一次最多算 15 分钟', () => {
  const o = make(path.join(tmp(), 'state.json')); o.clock = at(2026, 12, 28);
  o.countTalk('a'); o.countTalk('a'); o.countTalk('b'); o.countTalk('nobody');
  o.addWork(61.4); o.addWork(-5); o.addWork('abc'); o.addWork(5000);
  const s = o.statsData();
  assert.equal(s.today, '2026-12-28'); assert.equal(s.on, true);
  assert.deepEqual(s.days['2026-12-28'], { messages: 3, sessions: ['a', 'b'], seconds: 61 + 900 });
});

test('跨天：过了半夜记到新的一天，前一天的还在', () => {
  const o = make(path.join(tmp(), 'state.json'));
  o.clock = at(2026, 12, 28, 23, 59); o.countTalk('a'); o.addWork(30);
  o.clock = at(2026, 12, 29, 0, 1); o.countTalk('b'); o.countTalk('b');
  assert.deepEqual(o.statsData().days, { '2026-12-28': { messages: 1, sessions: ['a'], seconds: 30 }, '2026-12-29': { messages: 2, sessions: ['b'], seconds: 0 } });
  assert.equal(o.statsData().today, '2026-12-29');
});

test('关掉不计，开回来接着计；以前的记录留着', () => {
  const o = make(path.join(tmp(), 'state.json')); o.clock = at(2026, 12, 28);
  o.countTalk('a'); o.statsOn = false; o.countTalk('a'); o.countTalk('b'); o.addWork(100);
  assert.deepEqual(o.statsData().days['2026-12-28'], { messages: 1, sessions: ['a'], seconds: 0 }); assert.equal(o.statsData().on, false);
  o.statsOn = true; o.countTalk('b'); assert.equal(o.statsData().days['2026-12-28'].messages, 2);
});

test('存进名册：重开后台还在；存档、读档、导入别处的存档都带着；只有数字和员工 id', () => {
  const home = tmp(), stateFile = path.join(home, 'state.json'), ws = path.join(home, 'workspace'); fs.mkdirSync(ws);
  const o = make(stateFile); o.clock = at(2026, 12, 27); o.countTalk('a'); o.addWork(120);
  const raw = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
  assert.deepEqual(raw._stats, { '2026-12-27': { messages: 1, sessions: ['a'], seconds: 120 } });
  assert.deepEqual(Object.keys(raw._stats['2026-12-27']).sort(), ['messages', 'seconds', 'sessions'], '不记说了什么');
  assert.deepEqual(make(stateFile).statsData().days, raw._stats, '重开后台还在');
  const s = new Saves({ home, stateFile, workspace: ws });
  s.save('有统计的', {});
  const o2 = make(stateFile); o2.clock = at(2026, 12, 28); o2.countTalk('b');      // 存完又说了话
  s.load('有统计的');
  assert.deepEqual(make(stateFile).statsData().days, { '2026-12-27': { messages: 1, sessions: ['a'], seconds: 120 } }, '读档回到存的时候的统计');
  assert.deepEqual(tame(raw, ws)._stats, raw._stats, '导入别处的存档：统计照旧带着');
});

test('没有记录时名册里不多写 _stats', () => {
  const stateFile = path.join(tmp(), 'state.json'); make(stateFile).addWork(0);
  assert.ok(!('_stats' in JSON.parse(fs.readFileSync(stateFile, 'utf8'))));
});

test('整个后台：游戏里说的话从 assign 进来就算；设置里关掉就不算；要数据、报时间只在电脑上', async t => {
  assert.ok(!ALLOWED.has('stats') && !ALLOWED.has('worktime'), '手机网页不能要统计、不能报时间');
  const dir = tmp(), port = 52000 + process.pid % 5000, said = [];
  fs.writeFileSync(path.join(dir, 'state.json'), JSON.stringify({ e0: { name: '甲', department: 'claude', presence: 'away' } }));
  const p = spawn(process.execPath, [path.join(here, '../server.js'), '--mock'], { env: { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws') } });
  p.stdout.on('data', d => said.push(d)); p.stderr.on('data', d => said.push(d));
  t.after(() => p.kill());
  let w; for (let i = 0; i < 40 && !w; i++) { await wait(200); assert.equal(p.exitCode, null, `后台自己退出了：${said.join('')}`); w = await new Promise(ok => { const x = new WebSocket(`ws://127.0.0.1:${port}/?key=k`); x.on('open', () => ok(x)); x.on('error', () => ok(null)); }); }
  t.after(() => w.close());
  const got = []; w.on('message', m => got.push(JSON.parse(m)));
  const ask = async () => { got.length = 0; w.send(JSON.stringify({ type: 'stats' })); for (let i = 0; i < 50; i++) { const s = got.find(m => m.type === 'stats'); if (s) return s; await wait(40); } throw new Error('没回统计'); };
  const today = (await ask()).today;
  w.send(JSON.stringify({ type: 'assign', id: 'e0', text: '你好' })); w.send(JSON.stringify({ type: 'assign', id: 'e0', text: '再说一句', queue: true })); w.send(JSON.stringify({ type: 'worktime', seconds: 42 }));
  await wait(200);
  let s = await ask(); assert.equal(s.on, true); assert.deepEqual(s.days[today], { messages: 2, sessions: ['e0'], seconds: 42 });
  w.send(JSON.stringify({ type: 'prefs', prefs: { stats: false } })); w.send(JSON.stringify({ type: 'assign', id: 'e0', text: '关了以后说的' })); w.send(JSON.stringify({ type: 'worktime', seconds: 60 }));
  await wait(200);
  s = await ask(); assert.equal(s.on, false); assert.deepEqual(s.days[today], { messages: 2, sessions: ['e0'], seconds: 42 }, '关掉以后不计');
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(dir, 'state.json'), 'utf8'))._stats[today], { messages: 2, sessions: ['e0'], seconds: 42 }, '写进了名册');
});
