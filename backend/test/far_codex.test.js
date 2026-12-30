// 远程电脑上的 Codex 员工（2026-12-29）：ssh 过去起那边的 Codex app-server。
// 连接用本机的 sh 代替（和 far_work 测 Claude 远程一样），那边的 codex 是个小脚本：login status 说登录了，app-server 交给假的 Codex（fake/fake_codex_server.mjs）
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { Office } from '../office.js';
import { Places } from '../places.js';
import * as codex from '../adapters/codex.js';
import { BOOT, boot, q } from '../far.js';
import { far, noSh, tmp } from '../fake/far_home.js';

const node = process.execPath.replaceAll('\\', '/'), FAKE = fileURLToPath(new URL('../fake/fake_codex_server.mjs', import.meta.url)).replaceAll('\\', '/');
/** 假的那台电脑：家目录里 bin/codex 是个脚本；say 不是空的就假装没登录 */
function machine({ login = true } = {}) {
  const f = far(), log = path.join(f.home, 'codex.log').replaceAll('\\', '/');
  fs.writeFileSync(path.join(f.home, 'bin', 'codex'), `#!/bin/sh\ncase "$1" in login) ${login ? 'echo "Logged in using ChatGPT"; exit 0' : 'echo "Not logged in"; exit 1'};; esac\nexport MSYS2_ENV_CONV_EXCL='WORK;FAKE_HOME' WORK="$(pwd)" FAKE_HOME="$HOME" FAKE_LOG='${log}'\nexec '${node}' '${FAKE}' "$@"\n`, { mode: 0o755 });
  const env = { ...process.env, HOME: f.home.replaceAll('\\', '/') }, first = 'export PATH="$HOME/bin:$PATH"; ', lines = [];
  const start = (to, line) => { lines.push(line); const p = spawn('sh', ['-c', BOOT], { env, stdio: ['pipe', 'pipe', 'pipe'] }); p.stdin.on('error', () => {}); p.stdin.write(boot(first + line)); return p; };
  const send = (to, file, data) => new Promise(ok => { const p = start(to, `mkdir -p ${q(path.posix.dirname(file))} && cat > ${q(file)}`); p.on('close', ok); p.stdin.end(data); });
  const said = () => { try { return fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse); } catch { return []; } };
  return { ...f, start, send, lines, said };
}
const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); };

test('远程 Codex：ssh 过去起那边的 app-server，报到、请示、公司工具、写的文件、额度都走同一条管道', { skip: noSh }, async () => {
  const m = machine(), to = { name: 'my-server', host: 'my-server' }, ev = [], asked = [], used = [];
  const call = async (method, params) => { if (method === 'permission') { asked.push(params); return JSON.stringify({ behavior: 'allow' }); } used.push(method); return '麻薯｜研究员｜Claude｜haiku｜有空'; };
  const done = new Promise(ok => codex.run({ prompt: '跑一下', cwd: '~/animal_office/e1', make: true, place: to, open: m.start, call, agent: { url: 'ws://x', delegate: true }, model: 'gpt-fake' }, e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  const fin = await done;
  assert.equal(fin.ok, true, JSON.stringify(fin)); assert.equal(fin.text, '做好了。');
  assert.match(m.lines[0], /mkdir -p "\$HOME"\/'animal_office\/e1'/, '自己的文件夹没有就建'); assert.match(m.lines[0], /'app-server' '--disable' 'plugins'/); assert.match(m.lines[0], /login status/);
  const arrived = ev.find(e => e.type === 'arrived'); assert.ok(arrived && arrived.at > 0 && arrived.home.endsWith(path.basename(m.home)), '那边报到：时间和家');
  assert.deepEqual(asked.map(a => a.tool_name), ['Bash'], '跑命令照公司的规则请示'); assert.equal(asked[0].input.command, 'touch made.txt');
  assert.deepEqual(used, ['staff'], '公司工具从管道问回来');
  const said = m.said();
  assert.deepEqual(said.find(x => x.method === 'initialize').params.capabilities, { experimentalApi: true }, '要用 dynamicTools');
  assert.deepEqual(said.find(x => x.method === 'thread/start').params.dynamicTools.map(t => t.name), ['staff', 'assign', 'note'], '公司工具挂在对话上');
  assert.ok(!JSON.stringify(said.find(x => x.method === 'thread/start').params).includes('mcp_office'), '不让那边去起这台电脑上的对讲机');
  assert.equal(said.find(x => x.approval).approval.decision, 'accept');
  assert.match(said.find(x => x.tool).tool.contentItems[0].text, /麻薯/);
  assert.ok(ev.some(e => e.type === 'budget' && e.fiveHour === 0.3), '那边的额度');
  assert.ok(ev.some(e => e.type === 'activity' && e.tool === 'Write' && /report\.md$/.test(e.file ?? '')), '写的文件');
});

test('远程 Codex：没登录、没装，说清楚；原对话正在那边开着就另开分支', { skip: noSh }, async () => {
  const m = machine({ login: false }), to = { name: 'my-server', host: 'my-server' };
  const fin = await new Promise(ok => codex.run({ prompt: 'x', cwd: '~', place: to, open: m.start, call: async () => '{}' }, e => e.type === 'finished' && ok(e)));
  assert.equal(fin.ok, false); assert.match(fin.text, /那边的 Codex 还没登录.*codex login.*my-server/);
  const n = machine(); fs.rmSync(path.join(n.home, 'bin', 'codex'));
  const no = await new Promise(ok => codex.run({ prompt: 'x', cwd: '~', place: to, open: n.start, call: async () => '{}' }, e => e.type === 'finished' && ok(e)));
  assert.match(no.text, /那边没有找到 Codex/);
  const k = machine(), ev = [];
  const fin2 = await new Promise(ok => codex.run({ prompt: 'x', cwd: '~', place: to, open: k.start, sessionId: 'C-busy', call: async () => JSON.stringify({ behavior: 'allow' }) }, e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  assert.equal(fin2.ok, true); assert.ok(ev.some(e => e.type === 'forked'), '正开着：另开分支'); assert.equal(ev.find(e => e.type === 'session').sessionId, 'T-fork');
  assert.ok(k.said().some(x => x.method === 'thread/fork'));
});

test('整个公司：在远程电脑上招 Codex 员工、派活、批准、拿回做好的文件；请那边以前的 Codex 对话来上班，在原对话里接着说', { skip: noSh }, async () => {
  const m = machine(), ws = tmp(), places = new Places(path.join(ws, 'r.json'), { run: m.run, send: m.send, codexStart: m.start }); places.add({ host: 'my-server' });
  const dep = { id: 'chatgpt', name: 'Codex', runtime: 'codex', available: false, missing: true };      // 这台电脑没装 Codex 也行
  const run = (job, emit) => codex.run({ ...job, open: m.start }, emit);
  const o = new Office({ employees: [], departments: [dep], adapters: { codex: { run, words: codex.words } }, workspace: ws, stateFile: path.join(ws, 's.json'), agentUrl: 'ws://x', places,
    histories: { codex: { get: (id, at) => places.info(at, id, 'codex'), recent: async () => [], works: (id, cwd, at, into) => places.codexWorks(at, id, cwd, into).then(l => l.map(x => ({ file: x.file, name: path.basename(x.file), far: x.far, at: x.at }))) } } });
  o.pause = 0;
  const e = await o.hire({ department: 'chatgpt', name: '小绿', desk: { x: 1, z: 1, rot: 0 }, place: 'my-server' });
  assert.equal(o.publicState(e).purse, 'chatgpt@my-server', '额度记在那边登录的账号上');
  o.assign(e.id, '跑一下');
  await until(() => o.asks.size, '跑命令要请示'); const a = [...o.asks.values()][0]; assert.match(a.title, /my-server/); o.answer(a.id, 'once');
  await until(() => !o.jobs.has(e.id), `没做完：${e.label}`);
  assert.equal(e.status, 'done', e.result); assert.equal(e.result, '做好了。');
  await until(() => e.works.some(w => w.name === 'report.md'), '写的文件拿回来：' + JSON.stringify(e.works));
  const w = e.works.find(x => x.name === 'report.md'); assert.ok(w.file.startsWith(ws) && fs.readFileSync(w.file, 'utf8').startsWith('# 报告'), '拿回来放在公司这边');
  assert.equal(o.budgets['chatgpt@my-server']?.fiveHour, 0.3);
  // 那边以前的 Codex 对话
  await places.refresh('my-server', true);
  const items = places.items().filter(i => i.department === 'chatgpt');
  assert.deepEqual(items.map(i => [i.id, !!i.open]), [['C-old', false], ['C-busy', true]], '列出那边的 Codex 对话，正开着的标出来，员工自己文件夹里的不算');
  fs.mkdirSync(path.join(m.home, 'proj'), { recursive: true });
  const old = await o.hire({ department: 'chatgpt', desk: { x: 5, z: 1, rot: 0 }, place: 'my-server', resume: 'C-old' });
  assert.equal(old.sessionId, 'C-old'); assert.match(old.cwd, /\/proj$/);
  assert.equal(old.fork, false, '直接在原对话里说');
});
