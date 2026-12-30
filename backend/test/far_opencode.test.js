// 远程电脑上的 OpenCode 员工（2026-12-29）：ssh 过去起那边的 `opencode acp`，输入输出走 ssh 的管道，别的和本机一样走 ACP（adapters/acp.js）。
// 连接用本机的 sh 代替（和 far_codex 测 Codex 远程一样），那边的 opencode 是个小脚本，交给假的 OpenCode（fake/fake_opencode_acp.mjs）
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { Office } from '../office.js';
import { Places } from '../places.js';
import * as opencode from '../adapters/opencode.js';
import { BOOT, boot, OPENCODE, q } from '../far.js';
import { far, noSh, tmp } from '../fake/far_home.js';

const node = process.execPath.replaceAll('\\', '/'), FAKE = fileURLToPath(new URL('../fake/fake_opencode_acp.mjs', import.meta.url)).replaceAll('\\', '/');
/** 假的那台电脑：家目录里 bin/opencode 是个脚本，交给假的 OpenCode；sessions 是那边以前的对话 */
export function machine({ sessions = [] } = {}) {
  const f = far(), log = path.join(f.home, 'opencode.log').replaceAll('\\', '/');
  fs.writeFileSync(path.join(f.home, 'bin', 'opencode'), `#!/bin/sh\nexport MSYS2_ENV_CONV_EXCL='WORK;FAKE_HOME;FAKE_SESSIONS' WORK="$(pwd)" FAKE_HOME="$HOME" FAKE_LOG='${log}' FAKE_SESSIONS='${JSON.stringify(sessions)}'\nexec '${node}' '${FAKE}' "$@"\n`, { mode: 0o755 });
  const env = { ...process.env, HOME: f.home.replaceAll('\\', '/') }, first = 'export PATH="$HOME/bin:$PATH"; ', lines = [];
  const start = (to, line) => { lines.push(line); const p = spawn('sh', ['-c', BOOT], { env, stdio: ['pipe', 'pipe', 'pipe'] }); p.stdin.on('error', () => {}); p.stdin.write(boot(first + line)); return p; };
  const send = (to, file, data) => new Promise(ok => { const p = start(to, `mkdir -p ${q(path.posix.dirname(file))} && cat > ${q(file)}`); p.on('close', ok); p.stdin.end(data); });
  const said = () => { try { return fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse); } catch { return []; } };
  return { ...f, start, send, lines, said };
}
const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); };

test('远程 OpenCode：ssh 过去起那边的 opencode acp，报到、请示、写的文件都走同一条管道；人设和“没有公司工具”放在第一句前面', { skip: noSh }, async () => {
  const m = machine(), to = { name: 'my-server', host: 'my-server' }, ev = [], asked = [];
  const call = async (method, params) => { if (method === 'permission') { asked.push(params); return JSON.stringify({ behavior: 'allow' }); } return ''; };
  const fin = await new Promise(ok => opencode.run({ prompt: '跑一下', cwd: '~/animal_office/e1', make: true, place: to, open: m.start, call, agent: { url: 'ws://x', delegate: true }, model: 'opencode/deepseek-v4.1-flash-free', persona: '你叫麻薯。' },
    e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  assert.equal(fin.ok, true, JSON.stringify(fin)); assert.equal(fin.text, '做好了。');
  assert.match(m.lines[0], /mkdir -p "\$HOME"\/'animal_office\/e1'/, '自己的文件夹没有就建'); assert.match(m.lines[0], /exec "\$c" 'acp'$/);
  assert.match(m.lines[0], /OPENCODE_DISABLE_CLAUDE_CODE=1 OPENCODE_PURE=1/, '和本机一样：不读写给 Claude 的说明、不带插件');
  const cfg = JSON.parse(m.lines[0].match(/OPENCODE_CONFIG_CONTENT='([^']*)'/)[1]);
  assert.equal(cfg.permission.bash, 'ask', '跑命令要问'); assert.equal(cfg.model, 'opencode/deepseek-v4.1-flash-free'); assert.ok(!cfg.instructions, '人设不写成那边没有的文件');
  const arrived = ev.find(e => e.type === 'arrived'); assert.ok(arrived && arrived.at > 0 && arrived.home.endsWith(path.basename(m.home)), '那边报到：时间和家');
  assert.deepEqual(asked.map(a => a.tool_name), ['Bash'], '跑命令照公司的规则请示'); assert.equal(asked[0].input.command, 'touch made.txt');
  assert.ok(ev.some(e => e.type === 'activity' && e.tool === 'Write' && /report\.md$/.test(e.file ?? '')), '写的文件');
  const said = m.said(), made = said.find(x => x.method === 'session/new');
  assert.deepEqual(made.params.mcpServers, [], '不让那边去起这台电脑上的对讲机');
  assert.ok(made.params.cwd.startsWith('/') || /^[A-Za-z]:/.test(made.params.cwd), `用那边报到的完整路径：${made.params.cwd}`); assert.match(made.params.cwd, /animal_office\/e1$/);
  const first = said.find(x => x.method === 'session/prompt').params.prompt[0].text;
  assert.match(first, /^（这次在远程电脑上干活，没有看名单、派活、带话的工具，活自己做完。）\n\n你叫麻薯。\n\n---\n\n跑一下$/);
  assert.deepEqual(said.find(x => x.permission).permission, { outcome: { outcome: 'selected', optionId: 'once' } });
});

test('远程 OpenCode：那边没装就说清楚；接着旧对话不再带人设', { skip: noSh }, async () => {
  const to = { name: 'my-server', host: 'my-server' }, n = machine(); fs.rmSync(path.join(n.home, 'bin', 'opencode'));
  const no = await new Promise(ok => opencode.run({ prompt: 'x', cwd: '~', place: to, open: n.start, call: async () => '{}' }, e => e.type === 'finished' && ok(e)));
  assert.equal(no.ok, false); assert.match(no.text, /那边没有找到 OpenCode.*opencode\.ai\/install.*my-server/);
  const m = machine(), ev = [];
  const fin = await new Promise(ok => opencode.run({ prompt: '接着做', cwd: '~', place: to, open: m.start, sessionId: 'ses_old', persona: '你叫麻薯。', agent: { url: 'ws://x' }, call: async () => JSON.stringify({ behavior: 'allow' }) }, e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  assert.equal(fin.ok, true, JSON.stringify(fin));
  assert.ok(m.said().some(x => x.method === 'session/resume' && x.params.sessionId === 'ses_old'), '接着那边的旧对话');
  assert.equal(m.said().find(x => x.method === 'session/prompt').params.prompt[0].text, '接着做', '旧对话里人设早就有了，不再带');
});

test('整个公司：在远程电脑上招 OpenCode 员工、派活、批准、拿回做好的文件；列出那边以前的 OpenCode 对话，请来上班、找回写过的文件、在原对话里接着说', { skip: noSh }, async () => {
  const m = machine({ sessions: [
    { sessionId: 'ses_old', title: '整理  笔记', cwd: '~/proj', updatedAt: '2026-12-20T10:00:00Z' },
    { sessionId: 'ses_mine', title: '员工自己的', cwd: '~/animal_office/e1', updatedAt: '2026-12-21T10:00:00Z' },
    { sessionId: 'ses_blank', title: '', cwd: '~/proj', updatedAt: '2026-12-22T10:00:00Z' }] });
  const ws = tmp(), places = new Places(path.join(ws, 'r.json'), { run: m.run, send: m.send, codexStart: m.start, openCodeStart: m.start }); places.add({ host: 'my-server' });      // codexStart 也换掉：不让列 Codex 对话时真的 ssh 出去
  const dep = { id: 'opencode', name: 'OpenCode', runtime: 'opencode', available: false, missing: true };      // 这台电脑没装 OpenCode 也行
  const run = (job, emit) => opencode.run({ ...job, open: m.start }, emit);
  const o = new Office({ employees: [], departments: [dep], adapters: { opencode: { run, words: opencode.words } }, workspace: ws, stateFile: path.join(ws, 's.json'), agentUrl: 'ws://x', places,
    histories: { opencode: { get: (id, at) => places.info(at, id, 'opencode'), recent: (id, at) => places.log(at, id, 0, 'opencode').then(r => r.log),
      works: (id, cwd, at, into) => places.openCodeWorks(at, id, cwd, into).then(l => l.map(x => ({ file: x.file, name: path.basename(x.file), far: x.far, at: x.at }))) } } });
  o.pause = 0;
  assert.deepEqual(await places.probe('my-server'), { claude: true, codex: false, gemini: false, opencode: true }, '试连：认得出那边装了 OpenCode');
  const e = await o.hire({ department: 'opencode', name: '小绿', desk: { x: 1, z: 1, rot: 0 }, place: 'my-server' });
  o.assign(e.id, '跑一下');
  await until(() => o.asks.size, '跑命令要请示'); const a = [...o.asks.values()][0]; assert.match(a.title, /my-server/); o.answer(a.id, 'once');
  await until(() => !o.jobs.has(e.id), `没做完：${e.label}`);
  assert.equal(e.status, 'done', e.result); assert.equal(e.result, '做好了。'); assert.equal(e.sessionId, 'ses_new1');
  await until(() => e.works.some(w => w.name === 'report.md'), '写的文件拿回来：' + JSON.stringify(e.works));
  const w = e.works.find(x => x.name === 'report.md'); assert.ok(w.file.startsWith(ws) && fs.readFileSync(w.file, 'utf8').startsWith('# 报告'), '拿回来放在公司这边');
  // 那边以前的 OpenCode 对话
  await places.refresh('my-server', true);
  const items = places.items().filter(i => i.department === 'opencode');
  assert.deepEqual(items.map(i => [i.id, i.title, i.far, i.host]), [['ses_old', '整理 笔记', true, 'my-server']], '列出那边的 OpenCode 对话；员工自己文件夹里的、没标题的不算');
  const log = await places.log('my-server', 'ses_old');
  assert.deepEqual(log.log.map(x => [x.kind, x.label]), [['task', '整理一下笔记'], ['write', '在写 notes.md'], ['text', '整理好了。']], '看得到以前说过什么、做过什么');
  fs.mkdirSync(path.join(m.home, 'proj'), { recursive: true }); fs.writeFileSync(path.join(m.home, 'proj', 'notes.md'), '# 笔记\n');
  const old = await o.hire({ department: 'opencode', desk: { x: 5, z: 1, rot: 0 }, place: 'my-server', resume: 'ses_old' });
  assert.equal(old.sessionId, 'ses_old'); assert.match(old.cwd, /\/proj$/);
  await until(() => old.works.some(x => x.name === 'notes.md'), '以前写的文件也拿回来：' + JSON.stringify(old.works));
  assert.equal(fs.readFileSync(old.works.find(x => x.name === 'notes.md').file, 'utf8'), '# 笔记\n');
  o.assign(old.id, '接着做');
  await until(() => o.asks.size, '又要请示'); o.answer([...o.asks.values()][0].id, 'once');
  await until(() => !o.jobs.has(old.id), `没做完：${old.label}`);
  assert.equal(old.status, 'done', old.result);
  const said = m.said(), resumed = said.find(x => x.method === 'session/resume');
  assert.equal(resumed?.params.sessionId, 'ses_old', '在那边的原对话里接着说'); assert.match(resumed.params.cwd, /\/proj$/);
  assert.ok(!said.filter(x => x.method === 'session/prompt').at(-1).params.prompt[0].text.includes('---'), '原对话不再带人设');
});

test('那边找 OpenCode 的那段 sh：npm 装的命令是脚本时，到包里找真身', { skip: noSh }, async () => {
  const f = far(), lib = path.join(f.home, 'lib', 'node_modules', 'opencode-ai'), real = path.join(lib, 'node_modules', 'opencode-linux-x64', 'bin');
  fs.mkdirSync(path.join(lib, 'bin'), { recursive: true }); fs.mkdirSync(real, { recursive: true });
  fs.writeFileSync(path.join(lib, 'bin', 'opencode'), '#!/usr/bin/env node\n', { mode: 0o755 });
  fs.writeFileSync(path.join(real, 'opencode'), '#!/bin/sh\necho real\n', { mode: 0o755 });      // 真的是程序；Windows 的 sh 只认 #! 开头的算能运行，测试里用脚本顶替
  fs.rmSync(path.join(f.home, 'bin', 'opencode'), { force: true }); fs.symlinkSync(path.join(lib, 'bin', 'opencode'), path.join(f.home, 'bin', 'opencode'));
  const got = (await f.run(null, `${OPENCODE}\necho '@@office@@'; echo "$c"\n`)).toString().trim();
  assert.match(got.replaceAll('\\', '/'), /opencode-linux-x64\/bin\/opencode$/, got);
});
