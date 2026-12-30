// 找各家程序：npm 全局、官方安装脚本、WinGet 这些装法的文件都认得；玩家自己指定位置、重新找一遍。
// 文件布局照着 2026-12-29 在临时文件夹里真装出来的样子摆（@openai/codex 0.180、@anthropic-ai/claude-code 2.1、@google/gemini-cli 0.74、opencode-ai 1.19）
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { claudeIn } from '../adapters/claude_code.js';
import { codexIn, findCodex } from '../adapters/codex_link.js';
import { geminiIn } from '../adapters/gemini.js';
import { openCodeIn } from '../adapters/opencode.js';
import { dirs } from '../tools_find.js';
import { resolvePick, pick, loadPicked } from '../vendors.js';

const here = path.dirname(fileURLToPath(import.meta.url)), win = process.platform === 'win32';
const put = (root, rel) => { const f = path.join(root, rel); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, ''); return f; };
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-tools-'));

test('npm 全局装的：命令只是个 .cmd，真身在 node_modules 里也找得到', { skip: !win && '按 Windows 的布局摆的' }, () => {
  const g = tmp();
  try {
    put(g, 'codex.cmd');
    const codex = put(g, 'node_modules/@openai/codex/node_modules/@openai/codex-win32-x64/vendor/x86_64-pc-windows-msvc/bin/codex.exe');
    put(g, 'node_modules/@openai/codex/node_modules/@openai/codex-win32-x64/vendor/x86_64-pc-windows-msvc/codex-resources/codex-command-runner.exe');
    assert.equal(codexIn([g]), codex, 'Codex：平台子包 vendor/…/bin/codex.exe');
    const h = tmp(); const hoisted = put(h, 'node_modules/@openai/codex-win32-x64/vendor/x86_64-pc-windows-msvc/bin/codex.exe');
    assert.equal(codexIn([h]), hoisted, 'Codex：平台包摆在上一层的'); fs.rmSync(h, { recursive: true, force: true });
    const o = tmp(); const old = put(o, 'node_modules/@openai/codex/vendor/x86_64-pc-windows-msvc/codex/codex.exe');
    assert.equal(codexIn([o]), old, 'Codex：老版本的布局'); fs.rmSync(o, { recursive: true, force: true });
    const claude = put(g, 'node_modules/@anthropic-ai/claude-code/bin/claude.exe');
    assert.equal(claudeIn([g]), claude, 'Claude Code：bin/claude.exe');
    const gem = put(g, 'node_modules/@google/gemini-cli/bundle/gemini.js');
    assert.equal(geminiIn([g]), gem, 'Gemini：bundle/gemini.js（不要求旁边有 gemini.cmd）');
    const oc = put(g, 'node_modules/opencode-ai/bin/opencode.exe');
    assert.equal(openCodeIn([g]), oc, 'OpenCode：bin/opencode.exe');
    const direct = tmp(); const c2 = put(direct, 'codex.exe');
    assert.equal(codexIn([direct, g]), c2, '直接放着的 codex.exe（独立下载、WinGet 链接、Scoop）先用'); fs.rmSync(direct, { recursive: true, force: true });
  } finally { fs.rmSync(g, { recursive: true, force: true }); }
});

test('要找的文件夹：PATH 以外，npm 全局、WinGet 链接、Scoop、官方安装脚本的位置都在', () => {
  const ds = dirs({ PATH: '', APPDATA: 'C:\\A', LOCALAPPDATA: 'C:\\L' }).map(d => d.replace(/\\/g, '/'));
  if (win) for (const want of ['C:/A/npm', 'C:/L/Microsoft/WinGet/Links']) assert.ok(ds.includes(want), want);
  for (const want of ['.local/bin', '.opencode/bin']) assert.ok(ds.some(d => d.endsWith(want)), want);
  assert.equal(new Set(ds.map(d => d.toLowerCase())).size, ds.length, '不重复');
});

test('自己指定位置：.cmd、文件夹都顺着找到真身；不存在、相对路径、不对的文件不收；记下来，清掉就回到自动找', { skip: !win && '按 Windows 的布局摆的' }, async () => {
  const g = tmp(), store = path.join(g, 'tools.json'), keep = process.env.CODEX_BIN;
  delete process.env.CODEX_BIN;
  try {
    const cmd = put(g, 'gemini.cmd'), js = put(g, 'node_modules/@google/gemini-cli/bundle/gemini.js');
    assert.deepEqual(resolvePick('gemini_cli', cmd), { file: js });
    assert.deepEqual(resolvePick('gemini_cli', g), { file: js });
    assert.match(resolvePick('codex', path.join(g, 'nope.exe')).error, /不存在/);
    assert.match(resolvePick('codex', 'codex.exe').error, /程序文件/);
    assert.match(resolvePick('codex', put(g, 'readme.txt')).error, /codex\.exe/);
    assert.match(resolvePick('nobody', g).error, /不认识/);
    // 用 node.exe 冒充一个 codex.exe：真的跑一下 --version
    const r = await pick(store, 'codex', process.execPath);
    assert.equal(r.ok, true); assert.match(r.version, /^v\d+/);
    assert.deepEqual(JSON.parse(fs.readFileSync(store, 'utf8')), { codex: process.execPath });
    assert.equal(findCodex(), process.execPath, '指定的优先');
    const bad = await pick(store, 'codex', put(g, 'broken.exe'));
    assert.equal(bad.ok, false, '跑不起来的不收'); assert.match(bad.error, /运行不起来/);
    assert.deepEqual(loadPicked(store), { codex: process.execPath }, '跑不起来的没记下');
    assert.deepEqual(await pick(store, 'codex', ''), { ok: true, file: '' });
    assert.deepEqual(loadPicked(store), {}, '清掉了');
    assert.notEqual(findCodex(), process.execPath);
  } finally { if (keep) process.env.CODEX_BIN = keep; loadPicked(path.join(g, 'none.json')); fs.rmSync(g, { recursive: true, force: true }); }
});

test('整个后台：游戏里指定位置以后那家马上能用、记在 tools.json；重新找一遍有回话；手机不能指定', { skip: !win && '用 node.exe 冒充 codex.exe' }, async t => {
  const dir = tmp(), port = 47000 + process.pid % 9000, said = [];
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(PATH|APPDATA|LOCALAPPDATA|USERPROFILE|HOME|OFFICE_.*|CLAUDE_BIN|CODEX_BIN|OPENCODE_BIN|GEMINI_BIN)$/i.test(k)));
  const p = spawn(process.execPath, [path.join(here, '../server.js')], { env: { ...env, PATH: 'C:\\nowhere', APPDATA: dir, LOCALAPPDATA: dir, USERPROFILE: dir, HOME: dir, OFFICE_NOREG: '1', OFFICE_NOLOCAL: '1', OFFICE_NOSYNC: '1', OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws') }, windowsHide: true });
  p.stdout.on('data', d => said.push(d)); p.stderr.on('data', d => said.push(d));
  t.after(() => { p.kill(); setTimeout(() => fs.rmSync(dir, { recursive: true, force: true }), 800); });
  const wait = ms => new Promise(r => setTimeout(r, ms));
  let ws, got = [];
  for (let i = 0; i < 40 && !ws; i++) { await wait(200); assert.equal(p.exitCode, null, said.join('')); ws = await new Promise(ok => { const w = new WebSocket(`ws://127.0.0.1:${port}/?key=k`); w.on('open', () => ok(w)); w.on('error', () => ok(null)); }); }
  ws.on('message', m => got.push(JSON.parse(m)));
  const next = async (f, ms = 8000) => { for (let i = 0; i < ms / 50; i++) { const m = got.find(f); if (m) { got = got.filter(x => x !== m); return m; } await wait(50); } return null; };
  const snap = await next(m => m.type === 'snapshot');
  assert.equal(snap.departments.find(d => d.id === 'chatgpt').missing, true, '一开始找不到 Codex');
  ws.send(JSON.stringify({ type: 'tools_rescan' }));
  assert.match((await next(m => m.type === 'problem'))?.text ?? '', /还没找到：.*Codex/);
  ws.send(JSON.stringify({ type: 'tool_path', department: 'chatgpt', path: path.join(dir, 'nope.exe') }));
  const no = await next(m => m.type === 'tool_path'); assert.equal(no.ok, false); assert.match(no.error, /不存在/);
  ws.send(JSON.stringify({ type: 'tool_path', department: 'chatgpt', path: process.execPath }));
  const yes = await next(m => m.type === 'tool_path'); assert.equal(yes.ok, true, JSON.stringify(yes)); assert.match(yes.text, /Codex 用 .*node\.exe/);
  const deps = await next(m => m.type === 'departments');
  assert.equal(deps?.departments.find(d => d.id === 'chatgpt').available, true, '不用重开游戏就能招 Codex 了');
  assert.equal(deps.departments.find(d => d.id === 'chatgpt').missing, undefined);
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(dir, 'tools.json'), 'utf8')), { codex: process.execPath });
  // 新公司开门时一家能用的都没有：两位示例员工是“模拟”的；之后 Codex 能用了也不再补招（2026-12-29）
  assert.deepEqual(snap.employees.map(e => e.department), ['demo', 'demo']);
  assert.equal(await next(m => m.type === 'employee' && m.hired, 800), null, '不补招');
  ws.close();
  const { ALLOWED } = await import('../phone.js');
  assert.ok(!ALLOWED.has('tool_path') && !ALLOWED.has('tools_rescan'), '手机网页发不了');
});

test('Mac 上选了 Codex.app 这种程序包：在包里面找（在 Windows 上用 .exe 的名字摆一样的布局测）', () => {
  const g = tmp();
  try {
    const exe = put(g, `Codex.app/Contents/Resources/${win ? 'codex.exe' : 'codex'}`);
    assert.deepEqual(resolvePick('codex', path.join(g, 'Codex.app')), { file: exe });
  } finally { fs.rmSync(g, { recursive: true, force: true }); }
});
