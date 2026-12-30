// 远程电脑上的 Gemini 员工（2026-12-29）：ssh 过去起那边的 gemini --acp。
// 连接用本机的 sh 代替（和 far_codex 一样），那边的 gemini 是个小脚本，转给假的 Gemini CLI（fake/fake_gemini_acp.mjs，按行说 ACP）
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { Office } from '../office.js';
import { Places } from '../places.js';
import * as gemini from '../adapters/gemini.js';
import { BOOT, boot, q } from '../far.js';
import { far, noSh, tmp } from '../fake/far_home.js';

const node = process.execPath.replaceAll('\\', '/'), FAKE = fileURLToPath(new URL('../fake/fake_gemini_acp.mjs', import.meta.url)).replaceAll('\\', '/');
const KEYS = ['GEMINI_API_KEY', 'GOOGLE_API_KEY', 'GOOGLE_GENAI_USE_VERTEXAI', 'GOOGLE_GENAI_USE_GCA', 'GOOGLE_GEMINI_BASE_URL', 'GEMINI_CLI_HOME'];
/** 假的那台电脑：家目录里 bin/gemini 是个脚本；login 是在 ~/.gemini/.env 里放了密钥（不看内容，只看在不在） */
function machine({ login = true, installed = true } = {}) {
  const f = far(), log = path.join(f.home, 'gemini.log').replaceAll('\\', '/');
  if (installed) fs.writeFileSync(path.join(f.home, 'bin', 'gemini'), `#!/bin/sh\nexport MSYS2_ENV_CONV_EXCL='FAKE_LOG' FAKE_LOG='${log}'\nexec '${node}' '${FAKE}' "$@"\n`, { mode: 0o755 });
  if (login) { fs.mkdirSync(path.join(f.home, '.gemini')); fs.writeFileSync(path.join(f.home, '.gemini', '.env'), 'GEMINI_API_KEY=fake\n'); }
  const env = { ...Object.fromEntries(Object.entries(process.env).filter(([k]) => !KEYS.includes(k))), HOME: f.home.replaceAll('\\', '/') }, first = 'export PATH="$HOME/bin:$PATH"; ', lines = [];
  const start = (to, line) => { lines.push(line); const p = spawn('sh', ['-c', BOOT], { env, stdio: ['pipe', 'pipe', 'pipe'] }); p.stdin.on('error', () => {}); p.stdin.write(boot(first + line)); return p; };
  const send = (to, file, data) => new Promise(ok => { const p = start(to, `mkdir -p ${q(path.posix.dirname(file))} && cat > ${q(file)}`); p.on('close', ok); p.stdin.end(data); });
  const said = () => { try { return fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse); } catch { return []; } };
  return { ...f, start, send, lines, said };
}
const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); };
const to = { name: 'my-server', host: 'my-server' };

test('远程 Gemini：ssh 过去起那边的 gemini --acp，报到、请示规则、请示、写的文件都走同一条管道', { skip: noSh }, async () => {
  const m = machine(), ev = [], asked = [];
  const call = async (method, params) => { if (method === 'permission') { asked.push(params); return JSON.stringify({ behavior: 'allow' }); } return ''; };
  const fin = await new Promise(ok => gemini.run({ prompt: '写个报告', cwd: '~/animal_office/e1', make: true, place: to, open: m.start, call, agent: { url: 'ws://x', delegate: true }, model: 'pro', persona: '你是麻薯' }, e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  assert.equal(fin.ok, true, JSON.stringify(fin)); assert.equal(fin.text, '做好了。');
  assert.match(m.lines[0], /mkdir -p "\$HOME"\/'animal_office\/e1'/, '自己的文件夹没有就建'); assert.match(m.lines[0], /'--acp' '--skip-trust' '--policy' "\$HOME\/\.animal_office\/gemini_policy\.toml"/);
  const policy = fs.readFileSync(path.join(m.home, '.animal_office', 'gemini_policy.toml'), 'utf8');
  assert.match(policy, /run_shell_command/); assert.ok(!policy.includes('#'), '请示规则写到那边（去掉注释）');
  const arrived = ev.find(e => e.type === 'arrived'); assert.ok(arrived && arrived.at > 0 && arrived.home.endsWith(path.basename(m.home)), '那边报到：时间和家');
  const said = m.said(), made = said.find(x => x.method === 'session/new').params;
  assert.match(made.cwd, /animal_office\/e1$/, 'ACP 拿到那边的完整路径'); assert.ok(made.cwd.startsWith('/'));
  assert.deepEqual(made.mcpServers, [], '不让那边去起这台电脑上的对讲机');
  assert.equal(said.find(x => x.method === 'session/set_model')?.params.modelId, 'gemini-2.5-pro', '按招人时的档位挑模型');
  assert.equal(said.find(x => x.method === 'session/set_mode')?.params.modeId, 'autoEdit', '自己的文件夹里改文件不用问');
  const text = said.find(x => x.method === 'session/prompt').params.prompt[0].text;
  assert.match(text, /^（这次在远程电脑上干活，没有看名单、派活、带话的工具/); assert.match(text, /你是麻薯[\s\S]*写个报告/);
  assert.deepEqual(asked.map(a => a.tool_name), ['Bash'], '跑命令照公司的规则请示'); assert.equal(asked[0].input.command, 'touch made.txt');
  assert.equal(said.find(x => x.approval).approval.outcome.optionId, 'ok');
  assert.ok(fs.existsSync(path.join(m.home, 'animal_office', 'e1', 'made.txt')), '批准了，那边真的跑了');
  assert.ok(ev.some(e => e.type === 'activity' && e.tool === 'Write' && /report\.md$/.test(e.file ?? '')), '写的文件');
});

test('远程 Gemini：没装、没登录、文件夹没了，一句话说清楚', { skip: noSh }, async () => {
  const run = (mm, more = {}) => new Promise(ok => gemini.run({ prompt: 'x', cwd: '~', place: to, open: mm.start, call: async () => '{}', ...more }, e => e.type === 'finished' && ok(e)));
  const a = await run(machine({ installed: false }));
  assert.equal(a.ok, false); assert.match(a.text, /那边没有找到 Gemini CLI.*npm install -g @google\/gemini-cli.*my-server/);
  const b = await run(machine({ login: false }));
  assert.match(b.text, /那边的 Gemini CLI 还没登录.*GEMINI_API_KEY.*个人 Google 账号已经不能用.*my-server/);
  const c = await run(machine(), { cwd: '~/no/such/place' });
  assert.match(c.text, /原来的文件夹在那边已经不在了/);
});

test('整个公司：在远程电脑上招 Gemini 员工、派活、批准、拿回做好的文件；试连时认得出那边装了 Gemini', { skip: noSh }, async () => {
  const m = machine(), ws = tmp(), places = new Places(path.join(ws, 'r.json'), { run: m.run, send: m.send }); places.add({ host: 'my-server' });
  assert.deepEqual(await places.probe('my-server'), { claude: true, codex: false, gemini: true, opencode: false }, '试连：那边装了哪几家');
  const dep = { id: 'gemini', name: 'Gemini', runtime: 'gemini_cli', available: false, missing: true, models: [{ id: 'flash', tier: 1 }, { id: 'pro', tier: 2 }] };      // 这台电脑没装 Gemini CLI 也行
  const run = (job, emit) => gemini.run({ ...job, open: m.start }, emit);
  const o = new Office({ employees: [], departments: [dep], adapters: { gemini_cli: { run, words: gemini.words } }, workspace: ws, stateFile: path.join(ws, 's.json'), agentUrl: 'ws://x', places });
  o.pause = 0;
  const e = await o.hire({ department: 'gemini', name: '小蓝', desk: { x: 1, z: 1, rot: 0 }, place: 'my-server' });
  o.assign(e.id, '写个报告');
  await until(() => o.asks.size, '跑命令要请示'); const a = [...o.asks.values()][0]; assert.match(a.title, /my-server/); o.answer(a.id, 'once');
  await until(() => !o.jobs.has(e.id), `没做完：${e.label}`);
  assert.equal(e.status, 'done', e.result); assert.equal(e.result, '做好了。');
  await until(() => e.works.some(w => w.name === 'report.md'), '写的文件拿回来：' + JSON.stringify(e.works));
  const w = e.works.find(x => x.name === 'report.md'); assert.ok(w.file.startsWith(ws) && fs.readFileSync(w.file, 'utf8').startsWith('# 报告'), '拿回来放在公司这边');
});
