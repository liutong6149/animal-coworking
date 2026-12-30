// 整个后台真的能启动，界面连得上，拿到名册；带着网页来源的一律拒绝。用临时名册和临时端口
import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { nick } from '../nick.js';
import { present, logged } from '../vendors.js';
import { Office } from '../office.js';

const here = path.dirname(fileURLToPath(import.meta.url)), port = 41000 + process.pid % 9000;
const wait = ms => new Promise(r => setTimeout(r, ms));
const first = (url, opt) => new Promise((ok, no) => { const w = new WebSocket(url, opt); w.on('message', m => { ok(JSON.parse(m)); w.close(); }); w.on('error', no); });

test('后台能启动，界面连上就拿到名册', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-')), said = [];
  const p = spawn(process.execPath, [path.join(here, '../server.js'), '--mock'], { env: { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws') } });
  p.stdout.on('data', d => said.push(d)); p.stderr.on('data', d => said.push(d));
  t.after(() => p.kill());
  let m; for (let i = 0; i < 40 && !m; i++) { await wait(200); assert.equal(p.exitCode, null, `后台自己退出了：${said.join('')}`); m = await first(`ws://127.0.0.1:${port}/?key=k`).catch(() => null); }
  assert.equal(m?.type, 'snapshot'); assert.ok(m.departments.length >= 3);
  assert.deepEqual([m.layout, m.employees.length, m.desks.length, m.rooms ?? null], ['starter', 2, 3, null], '新公司：开局户型，三张桌，两位示例员工（2026-12-29）');
  assert.ok(m.employees.every(e => e.sample && e.presence === 'here' && e.desk && e.status === 'idle' && e.department === 'claude' && e.model === 'sonnet' && e.title), '示例员工：坐默认工位、不派活、模拟模式用 Claude 均衡档、有职位');
  assert.notEqual(m.employees[0].name, m.employees[1].name);
  await assert.rejects(first(`ws://127.0.0.1:${port}/?key=k`, { origin: 'https://example.com' }));
  await assert.rejects(first(`ws://127.0.0.1:${port}/?key=wrong`));
});

test('没装的选不了；装了没登录的，说清楚去哪里登录', async () => {
  const deps = [{ id: 'a', name: 'A', runtime: 'x', available: true }, { id: 'b', name: 'B', runtime: 'y', available: true }, { id: 'c', name: 'C', runtime: 'z', available: true }, { id: 'd', name: 'D', runtime: 'w', available: false }];
  const say = code => [`-e`, `process.exit(${code})`], tools = { x: { find: () => process.execPath, ask: say(1), login: '去登录' }, y: { find: () => null, get: '先安装' }, z: { find: () => process.execPath, ask: say(2), login: '去登录' } };
  const l = present(deps, tools); assert.deepEqual(l.map(d => [d.available, d.missing ?? false]), [[true, false], [false, true], [true, false], [false, false]]); assert.equal(l[1].how, '先安装');
  assert.deepEqual(await Promise.all(l.map(d => logged(d, tools))), ['去登录', '', '', ''], '只有明确说没登录才提示');
  const o = new Office({ employees: [], departments: l, adapters: { x: { run: (j, emit) => { emit({ type: 'finished', ok: false, text: 'Not logged in' }); return { stop() {} }; } } }, workspace: fs.mkdtempSync(path.join(os.tmpdir(), 'office-')), looks: ['cat'], names: ['甲'] }), said = []; o.on('message', m => said.push(m));
  assert.throws(() => o.hire({ department: 'b' }), /没有安装 B/); o.setLogin('a', '去登录'); o.setLogin('a', '去登录'); assert.equal(said.filter(m => m.type === 'departments').length, 1); assert.equal(said[0].departments[0].login, '去登录');
  const e = o.hire({ department: 'a', desk: { x: 0, z: 0, rot: 0 } }); o.assign(e.id, '试试'); assert.match(e.result, /^去登录\n/); o.setLogin('a', ''); o.assign(e.id, '再试'); assert.equal(e.result, 'Not logged in');
});

test('封装版：存档放在用户文件夹；端口被上次的后台占着就等它；一家都没装也是真实模式（2026-12-29 起不再自动模拟），说一声怎么办', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-')), p2 = port + 1, held = net.createServer().listen(p2, '127.0.0.1');
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(PATH|APPDATA|USERPROFILE|OFFICE_.*|CLAUDE_BIN|CODEX_BIN|OPENCODE_BIN|GEMINI_BIN)$/i.test(k)));
  const p = spawn(process.execPath, [path.join(here, '../server.js')], { env: { ...env, PATH: 'C:\\nowhere', APPDATA: dir, USERPROFILE: dir, HOME: dir, OFFICE_NOTOOLS: '1', OFFICE_HOME: path.join(dir, 'AnimalOffice'), OFFICE_AUTO: '1', OFFICE_PORT: p2, OFFICE_KEY: 'k' }, windowsHide: true });
  t.after(() => p.kill()); await wait(900); assert.equal(p.exitCode, null, '占着时先等'); held.close();
  let m; for (let i = 0; i < 40 && !m; i++) { await wait(200); m = await first(`ws://127.0.0.1:${p2}/?key=k`).catch(() => null); }
  assert.deepEqual([m?.layout, m.mode, m.alone, m.departments.filter(d => d.missing).length, m.employees.length], ['starter', 'real', true, 4, 2], '真实模式；各家没有安装；没有能跑的：两位示例员工是“模拟”的');
  assert.ok(m.employees.every(e => e.department === 'demo' && e.sample), '示例员工用“模拟”');
  assert.ok(fs.existsSync(path.join(dir, 'AnimalOffice/state.json')) && !fs.existsSync(path.join(dir, 'AnimalOffice/state_mock.json')), '用的是真的名册');
  assert.match(fs.readFileSync(path.join(dir, 'AnimalOffice/log.txt'), 'utf8'), /启动，Node/);
});

test('没取名的小动物：名字取自第一件活或对话标题', () => {
  for (const [t, n] of [['Camping 清单的 8 条建议', 'Camping 清单'], ['帮我画一只小猫，要橘色的', '小猫'], ['写一个贪吃蛇游戏', '贪吃蛇游戏'], ['**重构** `office.js` 的 save', '重构'], ['Fix login button on mobile', 'Fix login'], ['https://a.b/c', ''], ['你好', ''], ['', '']]) assert.equal(nick(t), n, t);
  assert.ok(!nick('打开 E:\\私人\\账单.xlsx').includes('私人'), '不把整条路径摆出来');
});
