// Gemini CLI 的员工：没有账号也能测。
// 前几个只看翻译和小工具；最后一个用真的 Gemini CLI（装了才跑，或者 GEMINI_BIN 指过去），模型换成 fake/fake_gemini.mjs 这个假 API
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { shape, pickModel, loggedIn, findGemini, run } from '../adapters/gemini.js';
import { makeTranslate, makeAsk } from '../adapters/acp.js';
import { fakeGemini } from '../fake/fake_gemini.mjs';

// 下面这些是照着 Gemini CLI 0.74 真发出来的样子写的（路径换成了假的）
const W = 'C:\\w\\proj';
const write = { sessionUpdate: 'tool_call', toolCallId: 'write_file__write_file_1_0', status: 'pending', title: 'Writing to hello.md', kind: 'edit',
  content: [{ type: 'diff', path: `${W}\\hello.md`, oldText: '', newText: '# 你好\n' }], locations: [{ path: `${W}\\hello.md` }] };
const shell = { sessionUpdate: 'tool_call', toolCallId: 'run_shell_command__run_shell_command_2_0', status: 'in_progress', title: 'npm test', kind: 'execute',
  content: [{ type: 'content', content: { type: 'text', text: `[current working directory ${W}] (跑一下测试)` } }], locations: [] };
const search = { sessionUpdate: 'tool_call', toolCallId: 'google_web_search__google_web_search_3_0', status: 'in_progress', title: 'Searching the web for: "today news"', kind: 'search', content: [], locations: [] };
const staff = { sessionUpdate: 'tool_call', toolCallId: 'mcp_office_staff__mcp_office_staff_4_0', status: 'pending', title: 'staff (office MCP Server)', kind: 'other', content: [], locations: [] };

test('Gemini：从编号、标题、改动里认出是什么工具、动的是哪个文件', () => {
  assert.deepEqual(shape(write), { name: 'write', input: { filePath: `${W}\\hello.md`, content: '# 你好\n' } });
  assert.deepEqual(shape(shell), { name: 'bash', input: { command: 'npm test', description: '跑一下测试' } });
  assert.deepEqual(shape(search), { name: 'websearch', input: { query: 'today news' } });
  assert.equal(shape(staff).name, 'office_staff');
  const tr = makeTranslate(shape), ev = [write, { ...write, sessionUpdate: 'tool_call_update', status: 'completed' }, shell, { ...shell, sessionUpdate: 'tool_call_update', status: 'completed', content: [{ type: 'content', content: { type: 'text', text: 'ok' } }] },
    { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: '写好了。' } }].flatMap(u => tr(u));
  const acts = ev.filter(e => e.type === 'activity');
  assert.deepEqual(acts.map(a => [a.tool, a.kind]), [['Write', 'write'], ['Bash', 'run']]);
  assert.equal(acts[0].file, `${W}\\hello.md`); assert.equal(acts[1].detail, 'npm test');
  assert.ok(ev.some(e => e.type === 'live' && e.body === '# 你好\n'), '写的内容实时显示');
  assert.deepEqual(ev.filter(e => e.type === 'tool_result').map(e => e.ok), [true, true]);
  assert.deepEqual(tr.flush(), [{ type: 'text', text: '写好了。', parent: null }]);
});

test('Gemini：请示照公司的规则问老板；公司自己的工具直接放行', async () => {
  const asked = [], call = async (m, p) => { asked.push(p); return JSON.stringify({ behavior: p.tool_name === 'Write' ? 'allow' : 'deny' }); };
  const opts = [{ optionId: 'proceed_always', kind: 'allow_always' }, { optionId: 'proceed_once', kind: 'allow_once' }, { optionId: 'cancel', kind: 'reject_once' }];
  const ask = makeAsk(call, new Map(), shape);
  assert.deepEqual(await ask('session/request_permission', { toolCall: write, options: opts }), { outcome: { outcome: 'selected', optionId: 'proceed_once' } });
  assert.deepEqual(asked[0], { tool_name: 'Write', input: { file_path: `${W}\\hello.md`, content: '# 你好\n' }, tool_use_id: write.toolCallId });
  assert.deepEqual(await ask('session/request_permission', { toolCall: search, options: opts }), { outcome: { outcome: 'selected', optionId: 'cancel' } });
  assert.equal(asked[1].tool_name, 'WebSearch'); assert.equal(asked[1].input.query, 'today news');
  assert.deepEqual(await ask('session/request_permission', { toolCall: staff, options: [{ optionId: 'proceed_always_server', kind: 'allow_always' }, { optionId: 'proceed_once', kind: 'allow_once' }, { optionId: 'cancel', kind: 'reject_once' }] }), { outcome: { outcome: 'selected', optionId: 'proceed_once' } });
  assert.equal(asked.length, 2, '公司的工具不问老板');
});

test('Gemini：档位挑现在能用的模型；登录看有没有留下的文件', () => {
  const have = ['auto', 'gemini-2.5-pro', 'gemini-3.8-flash', 'gemini-3.5-flash-lite'];
  assert.equal(pickModel(have, 'flash'), 'gemini-3.8-flash'); assert.equal(pickModel(have, 'flash-lite'), 'gemini-3.5-flash-lite'); assert.equal(pickModel(have, 'pro'), 'gemini-2.5-pro');
  assert.equal(pickModel(have, 'gemini-2.5-pro'), 'gemini-2.5-pro'); assert.equal(pickModel(have, 'ultra'), 'auto'); assert.equal(pickModel(['x'], 'ultra'), null);
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'office-gemini-'));
  try {
    assert.equal(loggedIn({ GEMINI_CLI_HOME: home }), false);
    assert.equal(loggedIn({ GEMINI_CLI_HOME: home, GEMINI_API_KEY: 'x' }), true);
    fs.mkdirSync(path.join(home, '.gemini')); fs.writeFileSync(path.join(home, '.gemini', 'oauth_creds.json'), '{}');
    assert.equal(loggedIn({ GEMINI_CLI_HOME: home }), true);
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

// 真的 Gemini CLI：把模型换成假 API，家目录换成临时的（不碰这台电脑上的 Gemini 设置）
const bin = findGemini();
for (const careful of [true, false]) test(`Gemini：真的 Gemini CLI 跑一轮（${careful ? '别人的项目：写文件也先请示' : '自己的文件夹：写文件不用问'}）：跑命令、上网先请示，说话、人设带在第一句前面、换档位`, { skip: !bin && '这台电脑上没装 Gemini CLI（可以用 GEMINI_BIN 指过去）', timeout: 180000 }, async t => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'office-gemini-home-')), cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'office-gemini-ws-'));
  const api = await fakeGemini({ script: [
    { call: 'write_file', args: { file_path: path.join(cwd, 'hello.md'), content: '# 你好\n' } },
    { call: 'run_shell_command', args: { command: 'node -e "console.log(1+1)"', description: '算一下' } },
    { call: 'google_web_search', args: { query: 'news' } },
    { text: '写好了 hello.md。' }] });
  const keep = { ...process.env };
  for (const k of Object.keys(process.env)) if (/^(GEMINI_API|GOOGLE_)/.test(k)) delete process.env[k];
  Object.assign(process.env, { GEMINI_CLI_HOME: home, GOOGLE_GEMINI_BASE_URL: api.url, GEMINI_API_KEY: 'fake-key', NO_BROWSER: '1' });
  t.after(() => { process.env = keep; api.close(); setTimeout(() => { for (const d of [home, cwd]) try { fs.rmSync(d, { recursive: true, force: true }); } catch { /* Windows 上进程刚退出时还占着 */ } }, 1500); });
  const ev = [], asked = [];
  const call = async (m, p) => { asked.push(p); return JSON.stringify({ behavior: 'allow' }); };
  const done = new Promise(ok => run({ prompt: '写个 hello.md', cwd, call, persona: '你叫麻薯。', model: 'flash', careful }, e => { ev.push(e); if (e.type === 'finished') ok(e); }));
  const fin = await done;
  assert.equal(fin.ok, true, JSON.stringify(fin)); assert.equal(fin.text, '写好了 hello.md。');
  assert.ok(ev.find(e => e.type === 'session')?.sessionId);
  assert.ok(fs.existsSync(path.join(cwd, 'hello.md')), '文件真的写了');
  assert.deepEqual(asked.map(a => a.tool_name), [...(careful ? ['Write'] : []), 'Bash', 'WebSearch'], '跑命令、上网都先问公司（上网 Gemini 本来不问，靠 gemini_policy.toml）；写文件只在别人的项目里问');
  assert.equal(asked.find(a => a.tool_name === 'Bash').input.command, 'node -e "console.log(1+1)"');
  assert.deepEqual(ev.filter(e => e.type === 'activity').map(e => e.tool), ['Write', 'Bash', 'WebSearch']);
  const main = api.seen.filter(x => /:streamGenerateContent/.test(x.url) && (x.body.tools ?? []).length);      // 主对话（上网搜索它另外用一个模型）
  assert.match(JSON.stringify(main[0].body.contents[0] ?? {}) + JSON.stringify(main[0].body.contents), /你叫麻薯。[\s\S]*写个 hello\.md/, '人设在第一句前面');
  assert.ok(main.every(x => /gemini-[\d.]+-flash:/.test(x.url) && !/lite/.test(x.url)), `用的是 flash：${main.map(x => x.url).join(' ')}`);
});
