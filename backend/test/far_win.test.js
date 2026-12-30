// 远程电脑是 Windows（2026-12-29）：用这台电脑上的 PowerShell 当成那边（fake/fake_ssh_win.mjs 当 ssh：收一样的参数，像 Windows 的 OpenSSH 服务那样
// 用登录 shell 跑——PowerShell -c 或 cmd /c），走真的连接、真的 PowerShell 版脚本（far_win.js）。那边的家是个临时文件夹，假的 Claude Code、Codex、
// Gemini CLI、OpenCode 放在 Windows 上常见的位置（npm 全局、~\.local\bin、WinGet……），这台电脑上真装的那些看不到。
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { randomUUID as uid } from 'node:crypto';
import { Office } from '../office.js';
import { Places } from '../places.js';
import * as claude from '../adapters/claude_code.js';
import * as codex from '../adapters/codex.js';
import * as gemini from '../adapters/gemini.js';
import * as opencode from '../adapters/opencode.js';
import { detect } from '../far.js';
import { mentioned } from '../works.js';

const skip = process.platform !== 'win32' && '要 Windows 自带的 PowerShell';
const W = path.win32, fake = n => fileURLToPath(new URL(`../fake/${n}`, import.meta.url)), url = n => JSON.stringify(pathToFileURL(fake(n)).href);
Object.assign(process.env, { OFFICE_SSH: fake('fake_ssh_win.mjs'), FAKE_SSH_PATH: path.dirname(process.execPath), FAKE_SSH_HOSTS: 'pc', FAKE_SSH_ENV: '' });
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-win-'));
const until = async (ok, why) => { for (let i = 0; i < 1200; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); };
const msg = (type, text, more = {}) => JSON.stringify({ type, uuid: uid(), timestamp: '2026-12-28T01:00:00Z', message: type === 'user' ? { content: text } : { model: 'claude-opus-5', usage: { input_tokens: 5 }, content: [{ type: 'text', text }] }, ...more });

/** 那台假的 Windows：家（USERPROFILE）是临时文件夹。装了哪几家就在那几家的常见位置放上假的（.js 的由那边找到的 node 来跑） */
function machine({ shell = 'powershell', claude = true, codex = true, gemini = true, opencode = true, login = true } = {}) {
  const home = tmp(), npm = W.join(home, 'AppData', 'Roaming', 'npm', 'node_modules'), log = n => W.join(home, `${n}.log`);
  const put = (f, body = '') => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, body); return f; };
  if (claude) put(W.join(npm, '@anthropic-ai', 'claude-code', 'cli.js'), `process.env.WORK = process.cwd(); process.env.SEEN = process.env.USERPROFILE; import(${url('fake_claude.mjs')});`);      // npm 全局装的老版本是个 node 脚本
  put(W.join(home, 'open.json'), '[]');                                                         // 假的 claude agents --json
  if (codex) put(W.join(npm, '@openai', 'codex', 'bin', 'codex.js'), `if (process.argv[2] === 'login') process.exit(${login ? 0 : 1}); Object.assign(process.env, { WORK: process.cwd(), FAKE_HOME: process.env.USERPROFILE, FAKE_LOG: ${JSON.stringify(log('codex'))} }); import(${url('fake_codex_server.mjs')});`);
  if (gemini) put(W.join(npm, '@google', 'gemini-cli', 'bundle', 'gemini.js'), `process.env.FAKE_LOG = ${JSON.stringify(log('gemini'))}; import(${url('fake_gemini_acp.mjs')});`);
  if (gemini && login) put(W.join(home, '.gemini', '.env'), 'GEMINI_API_KEY=fake\n');
  const oc = opencode ? put(W.join(home, 'tools', 'opencode.js'), `Object.assign(process.env, { WORK: process.cwd(), FAKE_HOME: process.env.USERPROFILE, FAKE_LOG: ${JSON.stringify(log('opencode'))} }); import(${url('fake_opencode_acp.mjs')});`) : '';
  Object.assign(process.env, { FAKE_SSH_HOME: home, FAKE_SSH_SHELL: shell, FAKE_SSH_ENV: JSON.stringify(oc ? { OPENCODE_BIN: oc } : {}) });      // OpenCode 只有 .exe：用 OPENCODE_BIN 指到假的
  const said = n => { try { return fs.readFileSync(log(n), 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse); } catch { return []; } };
  const ran = () => fs.readFileSync(W.join(home, 'ran.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  return { home, put, said, ran };
}

test('试连认得出 Windows（登录 shell 是 PowerShell 或 cmd 都行），记进 remotes.json；各家装在 Windows 常见位置的都找得到', { skip }, async () => {
  for (const shell of ['powershell', 'cmd']) {
    const m = machine({ shell, claude: false, codex: false, gemini: false, opencode: false }), file = W.join(tmp(), 'remotes.json'), r = new Places(file); r.add({ host: 'pc' });
    assert.deepEqual(await r.probe('pc'), { claude: false, codex: false, gemini: false, opencode: false }, '什么都没装');
    assert.equal(r.get('pc').os, 'windows'); assert.equal(JSON.parse(fs.readFileSync(file, 'utf8'))[0].os, 'windows', '记进 remotes.json'); assert.equal(new Places(file).get('pc').os, 'windows', '重开还记得'); assert.equal(r.home('pc'), m.home);
    m.put(W.join(m.home, '.local', 'bin', 'claude.exe')); m.put(W.join(m.home, 'AppData', 'Local', 'Microsoft', 'WinGet', 'Links', 'codex.exe'));
    m.put(W.join(m.home, 'AppData', 'Roaming', 'npm', 'node_modules', '@google', 'gemini-cli', 'bundle', 'gemini.js')); m.put(W.join(m.home, '.opencode', 'bin', 'opencode.exe'));
    assert.deepEqual(await r.probe('pc'), { claude: true, codex: true, gemini: true, opencode: true }, `${shell}：官方安装脚本、WinGet、npm 全局的都认得`);
  }
  const m = machine(), r = new Places(W.join(tmp(), 'r.json'));
  m.put(W.join(m.home, 'scoop', 'shims', 'codex.exe'));
  const v = W.join(m.home, 'AppData', 'Roaming', 'npm', 'node_modules', '@openai', 'codex', 'node_modules', '@openai', 'codex-win32-x64', 'vendor', 'x86_64-pc-windows-msvc', 'bin', 'codex.exe'); m.put(v);
  r.add({ host: 'pc' }); await r.probe('pc'); assert.equal((await r.ready('pc', '~\\.claude').catch(e => e)).message, `pc 上没有这个文件夹：~\\.claude`);
  assert.equal((await r.ready('pc', W.join(m.home, 'scoop'))).dir.toLowerCase(), W.join(m.home, 'scoop').toLowerCase(), 'Windows 的完整路径也认');
  r.add({ host: 'nowhere', name: '别处' }); await assert.rejects(r.probe('别处'), /找不到这台电脑/);
  process.env.FAKE_SSH_SHELL = 'sh'; assert.equal(await detect({ host: 'pc' }), 'posix', '登录 shell 是 sh 的照旧用 sh 脚本');
});

const D = { x: 1, z: 1, rot: 0 };
async function company(m) {
  const ws = tmp(), said = [], places = new Places(W.join(ws, 'r.json')); places.add({ host: 'pc' });
  const dep = { id: 'claude', name: 'Claude', runtime: 'claude_code', available: false, missing: true };
  const o = new Office({ employees: [], departments: [dep], adapters: { claude_code: { run: (job, emit) => claude.run({ ...job, quiet: 60 }, emit), hears: true } }, workspace: ws, stateFile: W.join(ws, 's.json'), agentUrl: 'ws://x', places,
    histories: { claude_code: { get: (id, at) => places.info(at, id), recent: () => [], works: async () => [] } } });
  o.on('message', x => said.push(x)); o.pause = 0;
  return { o, ws, said, places, idle: e => until(() => !o.jobs.has(e.id), `${e.name} 没有做完：${e.label}`) };
}
test('在 Windows 那边新招一位 Claude：报到、派活、请示、用公司工具，做好的东西拿回来，附件送过去；路径都是 Windows 的写法', { skip }, async () => {
  const m = machine(), { o, ws, places, idle } = await company(m), e = await o.hire({ name: '甲', desk: D, place: 'pc' }), s = o.publicState(e);
  assert.equal(places.get('pc').os, 'windows'); assert.equal(s.dir, W.join(m.home, 'animal_office', e.id), 'ta 的文件夹在那边的 %USERPROFILE%\\animal_office 下'); assert.deepEqual([s.far, s.code], [true, 'ssh-remote+pc']);
  const b = await o.hire({ name: '乙', desk: { x: 5, z: 1, rot: 0 }, place: 'pc' });
  o.assign(e.id, '写一张图'); await until(() => o.asks.size); const a = [...o.asks.values()][0]; assert.match(a.title, /^想在 pc 上写文件 fig one\.svg/); assert.equal(a.grant.dir, s.dir); o.answer(a.id, 'always'); await idle(e); assert.equal(e.status, 'done', e.result);
  await until(() => e.works.length); assert.ok(fs.readFileSync(e.works[0].file, 'utf8').startsWith('<svg')); assert.equal(e.works[0].far, W.join(s.dir, 'fig one.svg')); assert.ok(e.works[0].file.startsWith(W.join(ws, e.id)));
  e.auto = true; o.assign(e.id, '跑一下程序，再给乙带话'); await idle(e); assert.match(e.result, /staff/); assert.match(e.result, /乙收到了/); await idle(b); assert.equal(b.result, '好了');
  await until(() => e.works.length === 3, '命令做出来的，提到名字的和没提到的都拿回来：' + e.works.map(w => w.name)); assert.deepEqual(e.works.map(w => w.name).sort(), ['fig one.svg', '没提到.png', '结果.pdf'].sort());
  const [one, two] = m.ran(); assert.equal(one.cwd.toLowerCase(), s.dir.toLowerCase(), '在 ta 的文件夹里起'); assert.ok(!one.args.includes('--resume')); assert.equal(two.args[two.args.indexOf('--resume') + 1], e.sessionId, '第二次接着说');
  assert.deepEqual(JSON.parse(one.args[one.args.indexOf('--mcp-config') + 1]), { mcpServers: { office: { type: 'sdk', name: 'office' } } }, '带引号的 JSON 参数原样到了那边'); assert.ok(one.args.includes('stdio')); assert.equal(one.config, '', '默认的位置不写明');
  assert.ok(one.args[one.args.indexOf('--append-system-prompt') + 1].includes('甲'), '人设（多行、带标点）原样到了那边');
  fs.writeFileSync(W.join(ws, '说明 1.txt'), '附件里的字'); const more = await o.attach(e.id, [{ path: W.join(ws, '说明 1.txt') }]); assert.ok(more.includes(W.join(s.dir, '附件', '说明 1.txt')), more); o.assign(e.id, '看附件' + more); await idle(e); assert.equal(e.result, '附件里的字');
  const early = W.join(m.home, 'animal_office', e.id, '早就写好的.md'); fs.writeFileSync(early, '# 以前写的'); fs.utimesSync(early, new Date('2026-01-01'), new Date('2026-01-01'));
  e.auto = false; o.assign(e.id, '把结果发给你'); await idle(e); await until(() => e.works.some(w => w.name === '早就写好的.md'), '用“发文件给你”发的，以前写的也拿回来');
  fs.mkdirSync(W.join(m.home, 'deep', 'paper'), { recursive: true }); e.auto = true; o.assign(e.id, '到家目录下的文件夹里做 PDF'); await idle(e); await until(() => e.works.some(w => w.name === 'paper.pdf'), 'cd ~/… 以后做的 PDF 也拿回来：' + e.works.map(w => w.name));
  o.assign(e.id, '等着'); await until(() => e.say === '在等'); o.stop(e.id); await idle(e); assert.equal(e.result, '停下了');
});
test('列 Windows 那边以前的 Claude 对话，请来上班在原对话里接着说，正开着就另开分支；以前做的文件拿得回来', { skip }, async () => {
  const m = machine(), { o, places, ws, idle } = await company(m), id = uid(), own = uid(), work = W.join(m.home, 'proj'), mine = W.join(m.home, 'animal_office', 'e9');
  fs.mkdirSync(work); fs.writeFileSync(W.join(work, 'notes.md'), '# 笔记');
  const dir = W.join(m.home, '.claude', 'projects', 'C--fake-proj'); fs.mkdirSync(dir, { recursive: true });
  const write = JSON.stringify({ type: 'assistant', uuid: uid(), cwd: work, timestamp: '2026-12-28T01:00:01Z', message: { content: [{ type: 'tool_use', id: 't1', name: 'Write', input: { file_path: W.join(work, 'notes.md'), content: '# 笔记' } }] } });
  fs.writeFileSync(W.join(dir, `${id}.jsonl`), [msg('user', '整理笔记', { cwd: work }), write, msg('assistant', '好', { cwd: work })].join('\n') + '\n');
  fs.writeFileSync(W.join(dir, `${own}.jsonl`), [msg('user', '员工自己的', { cwd: mine }), msg('assistant', '好', { cwd: mine })].join('\n') + '\n');
  await places.refresh('pc', true); assert.equal(places.status()[0].error, ''); assert.deepEqual(places.items().filter(i => i.department === 'claude').map(i => [i.title, i.cwd, i.folder, i.host, i.far]), [['整理笔记', work, 'proj', 'pc', true]], '员工自己文件夹里的不算');
  assert.deepEqual(places.items().filter(i => i.department === 'chatgpt').map(i => i.title), ['那边的旧对话', '正开着的'], '那边 Codex 的旧对话也列出来，员工自己的不算');
  const log = await places.log('pc', id); assert.deepEqual(log.log.map(x => x.label).slice(0, 1), ['整理笔记']); assert.deepEqual(await places.log('pc', id, log.size), { same: true }, '没变就不再取');
  const got = await places.old('pc', id, work, W.join(ws, '拿回来'), mentioned); assert.deepEqual(got.map(g => [g.far, fs.readFileSync(g.file, 'utf8')]), [[W.join(work, 'notes.md'), '# 笔记']], '以前写的文件拿得回来');
  const vis = uid(), vf = W.join(dir, `${vis}.jsonl`), rows = '{"entrypoint":"sdk-cli","t":"中文 ü"}\n{"entrypoint":"cli","n":1}\n'; fs.writeFileSync(vf, rows);
  await places.visible('pc', vis); assert.equal(fs.readFileSync(vf, 'utf8'), rows.replace('sdk-cli', 'cli'), '“程序调用”改成原来的来源，别的字一个不动'); assert.ok(!fs.existsSync(`${vf}.office-tmp`));
  fs.writeFileSync(vf, rows); fs.writeFileSync(W.join(m.home, 'open.json'), JSON.stringify([{ sessionId: vis }])); await places.visible('pc', vis, true); assert.equal(fs.readFileSync(vf, 'utf8'), rows, '那边正开着的旧对话不动'); fs.writeFileSync(W.join(m.home, 'open.json'), '[]');
  const e = await o.hire({ resume: id, desk: D, place: 'pc' }); assert.equal(e.from, '整理笔记'); assert.equal(o.publicState(e).dir, work);
  o.assign(e.id, '你好'); await idle(e); assert.equal(e.sessionId, id, '还是原来那段'); assert.ok(!m.ran()[0].args.includes('--fork-session')); assert.ok(m.ran()[0].args.includes('manual'), '在别人的项目里：改文件先问'); assert.equal(m.ran()[0].cwd.toLowerCase(), work.toLowerCase());
  fs.writeFileSync(W.join(m.home, 'open.json'), JSON.stringify([{ sessionId: id }])); o.assign(e.id, '再说一句'); await idle(e); assert.notEqual(e.sessionId, id); assert.ok(e.branch); assert.ok(m.ran()[1].args.includes('--fork-session'), '正开着：另开分支');
  e.cwd = W.join(m.home, '没有了'); o.assign(e.id, '还在吗'); await idle(e); assert.match(e.result, /文件夹在那边已经不在了/);
});
test('Windows 那边的 Codex、Gemini CLI、OpenCode：起得来、报到、在 ta 的文件夹里干活；没装、没登录说清楚', { skip }, async () => {
  const m = machine({ shell: 'cmd' }), to = { name: 'pc', host: 'pc', os: 'windows' }, cwd = W.join(m.home, 'animal_office', 'e1'), call = async method => (method === 'permission' ? JSON.stringify({ behavior: 'allow' }) : '麻薯｜研究员｜Claude｜haiku｜有空');
  const go = (a, job) => { const ev = []; return new Promise(ok => a.run({ prompt: '跑一下', cwd, make: true, place: to, call, agent: { url: 'ws://x', delegate: true }, ...job }, x => { ev.push(x); if (x.type === 'finished') ok({ fin: x, ev }); })); };
  let r = await go(codex, { model: 'gpt-fake' }); assert.equal(r.fin.ok, true, JSON.stringify(r.fin)); assert.equal(r.ev.find(x => x.type === 'arrived').home, m.home, '报到：那边的家');
  assert.ok(fs.existsSync(W.join(cwd, 'made.txt')) || fs.existsSync(W.join(cwd, 'report.md')), 'Codex 在 ta 的文件夹里干了活'); assert.ok(m.said('codex').some(x => x.method === 'thread/start'));
  r = await go(gemini, { model: 'pro' }); assert.equal(r.fin.ok, true, JSON.stringify(r.fin)); assert.equal(m.said('gemini').find(x => x.method === 'session/new').params.cwd.toLowerCase(), cwd.toLowerCase(), 'ACP 拿到那边的完整路径');
  assert.match(fs.readFileSync(W.join(m.home, '.animal_office', 'gemini_policy.toml'), 'utf8'), /run_shell_command/, '请示规则写到那边');
  r = await go(opencode, { model: 'opencode/deepseek-v4.1-flash-free' }); assert.equal(r.fin.ok, true, JSON.stringify(r.fin)); assert.equal(m.said('opencode').find(x => x.method === 'session/new').params.cwd.toLowerCase(), cwd.toLowerCase());
  machine({ shell: 'cmd', codex: true, login: false, gemini: false, opencode: false });
  assert.match((await go(codex, { model: 'gpt-fake' })).fin.text, /Codex 还没登录/); assert.match((await go(gemini, { model: 'pro' })).fin.text, /没有找到 Gemini CLI/); assert.match((await go(opencode, {})).fin.text, /没有找到 OpenCode/);
  machine({ shell: 'cmd', claude: false, codex: false }); const c = []; await new Promise(ok => claude.run({ prompt: '你好', cwd, make: true, place: to, model: 'haiku' }, x => { c.push(x); if (x.type === 'finished') ok(); })); assert.match(c.at(-1).text, /没有找到 Claude Code/);
});
