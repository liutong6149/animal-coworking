import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { makeTranslate, makeAsk, office } from '../adapters/acp.js';
import { config, env, readModels, words } from '../adapters/opencode.js';
import { Office } from '../office.js';

const sample = fs.readFileSync(new URL('./sample_opencode.jsonl', import.meta.url), 'utf8').trim().split('\n').map(JSON.parse);
const play = from => { const tr = makeTranslate(), ev = sample.filter(m => m.from === from && m.method === 'session/update').flatMap(m => tr(m.params.update)); return { tr, ev: [...ev, ...tr.flush()], of: k => ev.filter(e => e.type === k) }; };
const asks = from => sample.filter(m => m.from === from && m.method === 'session/request_permission');

test('翻译真实的 OpenCode 记录：写文件、跑命令、汇报', () => {
  const { tr, ev, of } = play('probe'), acts = of('activity').filter(e => e.tool);
  assert.deepEqual(acts.map(a => [a.tool, a.kind]), [['Write', 'code'], ['Bash', 'run']]); assert.ok(acts[0].file.endsWith('hello.py') && acts[1].detail === 'python hello.py');
  assert.ok(of('live')[0].body.startsWith('for i in range')); assert.ok(of('output').length && of('tool_result').at(-1).text.startsWith('1'));
  for (const a of acts) assert.equal(of('tool_result').filter(r => r.toolId === a.toolId && r.ok).length, 1, `${a.label} 有且只有一个结果`);
  assert.equal(ev.filter(e => e.type === 'text').length, 1, '一段话只说一次，不是一个字一个字'); assert.ok(tr.last().startsWith('已创建 hello.py'));
});
test('OpenCode 派帮手：开始、结果、收工都算在帮手头上；待办写成清单', () => {
  const { of } = play('w2'), s = of('subagent_start'); assert.equal(s.length, 1); assert.ok(s[0].title.includes('1 到 5') && s[0].task.length > 5);
  const r = of('text').find(e => e.parent === s[0].subId); assert.equal(r.text, '15'); assert.ok(of('tool_result').some(e => e.toolId === s[0].subId && e.ok));
  const p = of('activity').filter(e => e.kind === 'plan'); assert.equal(p.length, 2); assert.ok(p[1].detail.startsWith('✓ '));
});
test('OpenCode 的请示变成举手；外面的文件报出是哪个；同一步只问一次', async () => {
  const seen = []; let say = 'allow'; const call = async (m, p) => { seen.push(p); if (say === 'boom') throw new Error('x'); return JSON.stringify({ behavior: say }); };
  const w = play('w1'), ask = makeAsk(call, w.tr.calls), [read, web] = asks('w1');
  assert.deepEqual(await ask(read.method, read.params), { outcome: { outcome: 'selected', optionId: 'once' } }); assert.equal(seen[0].tool_name, 'Read'); assert.ok(seen[0].input.file_path.endsWith('note.txt'));
  await ask(read.method, read.params); assert.equal(seen.length, 1);
  await ask(web.method, web.params); assert.deepEqual([seen[1].tool_name, seen[1].input.url], ['WebFetch', 'https://example.com']);
  const pr = play('probe'), [write, run] = asks('probe'); say = 'deny'; const no = makeAsk(call, pr.tr.calls);
  assert.equal((await no(write.method, write.params)).outcome.optionId, 'reject'); assert.equal(seen[2].tool_name, 'Write'); assert.ok(seen[2].input.content.startsWith('for i in range'));
  say = 'boom'; assert.equal((await no(run.method, run.params)).outcome.optionId, 'reject', '问不到老板就当不同意'); assert.equal(seen[3].input.command, 'python hello.py');
  assert.deepEqual(await no('fs/write_text_file', {}), {}); await assert.rejects(no('terminal/create', {}));
});
test('开工设置：不读写给 Claude 的说明；没见过的工具先问；别人的项目改文件也要问', () => {
  process.env.OFFICE_KEY = 'secret'; const e = env(config({ model: 'a/b', persona: 'C:/t/p.md' })); delete process.env.OFFICE_KEY; const c = JSON.parse(e.OPENCODE_CONFIG_CONTENT);
  assert.equal(e.OPENCODE_DISABLE_CLAUDE_CODE, '1'); assert.equal(e.OFFICE_KEY, undefined); assert.deepEqual([c.model, c.small_model, c.share, c.permission['*'], c.permission.edit, c.permission.bash], ['a/b', 'a/b', 'disabled', 'ask', 'allow', 'ask']); assert.deepEqual(c.instructions, ['C:/t/p.md']);
  assert.equal(Object.keys(c.permission)[0], '*', '后写的规则压过先写的，所以通用规则要在最前面'); assert.equal(config({ careful: true }).permission.edit, 'ask');
  assert.deepEqual(office(null), []); assert.ok(office({ url: 'ws://x', delegate: false })[0].env.some(v => v.name === 'OFFICE_DELEGATE' && v.value === '0'), '同事派的活：只能带话，不能派活'); assert.ok(office({ url: 'ws://x', delegate: true })[0].env.some(v => v.name === 'OFFICE_AGENT_URL'));
});
test('模型名单：免费的在前，下架的不要', () => {
  const v = (id, o) => `${id}\n${JSON.stringify(o, null, 2)}\n`, l = readModels(v('g/pro', { name: '专业', cost: { input: 1, output: 2 }, status: 'active' }) + v('o/x-free', { name: '免费的', cost: { input: 0, output: 0 }, status: 'active' }) + v('o/old', { status: 'deprecated' }) + 'o/bare-free\n');
  assert.deepEqual(l, [{ id: 'o/bare-free', name: 'bare-free', free: true }, { id: 'o/x-free', name: '免费的', free: true }, { id: 'g/pro', name: '专业', free: false }]);
});
test('名单之外的模型也能用；换模型', () => {
  const jobs = [], deps = [{ id: 'o', name: 'OpenCode', runtime: 'opencode', available: true, more: true, models: [{ id: 'ds', tier: 1, model: 'opencode/ds-free' }] }, { id: 'c', name: '丙', runtime: 'claude_code', available: true, models: [{ id: 'haiku', tier: 1 }] }];
  const o = new Office({ employees: [], departments: deps, mode: 'real', adapters: { opencode: { words, run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: fs.mkdtempSync(path.join(os.tmpdir(), 'office-')), looks: ['cat'], agentUrl: 'ws://x/agent', stations: [1, 2, 3].map(i => ({ id: `A${i}`, x: i * 3, z: 0, rot: 0 })) });
  const e = o.hire({ department: 'o', model: 'google/gemini-x', desk: { id: 'A1' } }); assert.equal(o.publicState(e).tier, 2); o.assign(e.id, '写诗'); assert.equal(jobs[0].j.model, 'google/gemini-x'); assert.ok(jobs[0].j.persona.includes('office_staff'));
  assert.throws(() => o.hire({ department: 'o', model: 'x; rm', desk: { id: 'A2' } })); assert.throws(() => o.hire({ department: 'c', model: 'a/b', desk: { id: 'A2' } }), /没有这个模型/);
  jobs[0].emit({ type: 'finished', ok: true, text: '好' }); o.setModel(e.id, 'ds'); assert.equal(o.publicState(e).tier, 1); o.assign(e.id, '再写'); assert.equal(jobs[1].j.model, 'opencode/ds-free'); assert.throws(() => o.setModel(e.id, 'nope'));
});
