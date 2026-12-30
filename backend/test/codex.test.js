import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { plain, makeTranslate, makeAsk, settings, words } from '../adapters/codex.js';
import { Office } from '../office.js';

const sample = fs.readFileSync(new URL('./sample_codex.jsonl', import.meta.url), 'utf8').trim().split('\n').map(JSON.parse);
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-'));
const D = { x: 1, z: 2, rot: 90 };
const deps = [{ id: 'c', name: '丙部', runtime: 'claude_code', available: true, models: [{ id: 'haiku', tier: 1 }, { id: 'sonnet', tier: 2 }] },
  { id: 'g', name: '庚部', runtime: 'codex', available: true, models: [{ id: 'luna', tier: 1, model: 'gpt-l', effort: 'low' }, { id: 'sol', tier: 2, model: 'gpt-s', effort: 'medium' }, { id: 'sol+', tier: 4, model: 'gpt-s', effort: 'xhigh' }] }];
const mk = (jobs, more = {}) => { const run = (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; }; return new Office({ employees: [], departments: deps, mode: 'real', adapters: { claude_code: { run }, codex: { run, words } }, workspace: tmp(), looks: ['cat'], agentUrl: 'ws://x/agent', stations: [1, 2, 3].map(i => ({ id: `A${i}`, x: i * 3, z: 0, rot: 0 })), ...more }); };

test('命令去掉外面那层 powershell', () => {
  assert.equal(plain('"C:\\\\Windows\\\\powershell.exe" -Command "git status"'), 'git status');
  assert.equal(plain("bash -lc 'ls -la'"), 'ls -la'); assert.equal(plain('git status'), 'git status'); assert.equal(plain('x', [{ command: 'a' }, { command: 'b' }]), 'a; b');
});
test('翻译真实的 Codex 记录：画图、失败的命令、改图、额度、汇报', () => {
  let t = 0; const tr = makeTranslate('MAIN', { now: () => (t += 1000), read: () => '<svg>改过</svg>' }), ev = sample.flatMap(m => tr(m.method, m.params)), of = k => ev.filter(e => e.type === k);
  const live = of('live'); assert.ok(live[0].kind === 'draw' && live[0].body.startsWith('<svg') && live[0].file.endsWith('star.svg')); assert.equal(live.at(-1).body, '<svg>改过</svg>', '改图后显示整张新图，不显示差异');
  assert.deepEqual(of('activity').filter(e => e.kind === 'run').map(e => e.detail.slice(0, 9))[0], 'Copy-Item'); assert.ok(of('text')[0].text.startsWith('我会按顺序')); assert.ok(of('output')[0].text.includes('denied')); assert.ok(of('tool_result').some(r => !r.ok) && of('tool_result').some(r => r.ok && r.text.includes('200 OK')));
  assert.deepEqual(of('budget').map(b => [b.fiveHour, b.sevenDay]), [[0.01, 0.21]]); const f = ev.at(-1); assert.ok(f.type === 'finished' && f.ok && f.text.startsWith('已创建'), '汇报用最后那段话');
  for (const a of of('activity').filter(e => e.tool)) assert.ok(of('tool_result').some(r => r.toolId === a.toolId), `${a.label} 要有结果`);
});
test('Codex 派帮手：两种通知只算一个，帮手的活不算在自己头上', () => {
  const tr = makeTranslate('M'), go = (m, p) => tr(m, { threadId: 'M', ...p });
  const a = [...go('item/completed', { item: { type: 'subAgentActivity', id: '1', kind: 'started', agentThreadId: 'S', agentPath: '/root/count_primes' } }), ...go('item/completed', { item: { type: 'collabAgentToolCall', id: '2', tool: 'spawnAgent', receiverThreadIds: ['S'], prompt: '数质数', agentsStates: {} } })];
  assert.equal(a.length, 1); assert.ok(a[0].type === 'subagent_start' && a[0].subId === 'S');
  const b = tr('item/completed', { threadId: 'S', item: { type: 'agentMessage', id: '3', text: '8 个', phase: 'final_answer' } }); assert.equal(b[0].parent, 'S'); assert.equal(go('item/completed', { item: { type: 'agentMessage', id: '4', text: '画好了：[a.svg](E:/x/a.svg)，参考 [站点](https://a.com)' } })[0].text, '画好了：a.svg，参考 [站点](https://a.com)');
  assert.deepEqual(tr('turn/completed', { threadId: 'S', turn: { status: 'completed' } }), [{ type: 'subagent_end', subId: 'S' }]);
  const f = go('turn/completed', { turn: { status: 'failed', error: { message: '额度用完了' } } })[0]; assert.ok(!f.ok && f.text === '额度用完了');
});
test('Codex 的请示变成举手；批准、拒绝、问不到老板', async () => {
  const seen = []; let say = 'allow'; const call = async (m, p) => { seen.push(p); if (say === 'boom') throw new Error('x'); return JSON.stringify({ behavior: say }); };
  const files = new Map([['f', [{ path: 'C:\\p\\a.md', kind: { type: 'add' }, diff: '你好' }]]]), ask = makeAsk(call, files), r = sample.find(m => m.method.endsWith('commandExecution/requestApproval'));
  assert.deepEqual(await ask(r.method, r.params), { decision: 'accept' }); assert.equal(seen[0].tool_name, 'Bash'); assert.ok(seen[0].input.command.startsWith('Copy-Item') && seen[0].input.description.includes('上一级'));
  await ask('item/commandExecution/requestApproval', { itemId: 'n', networkApprovalContext: { protocol: 'https', host: 'a.com' } }); assert.equal(seen[1].input.url, 'https://a.com');
  say = 'deny'; assert.deepEqual(await ask('item/fileChange/requestApproval', { itemId: 'f' }), { decision: 'decline' }); assert.deepEqual([seen[2].tool_name, seen[2].input.content], ['Write', '你好']);
  assert.deepEqual((await ask('item/permissions/requestApproval', { itemId: 'q', permissions: { network: true } })).permissions, {});
  say = 'boom'; assert.equal((await ask(r.method, r.params)).decision, 'decline', '问不到老板就当不同意');
});
test('开工设置：问老板、关掉别的外接工具、别人的项目只读', () => {
  const s = settings({ model: 'm', effort: 'low', persona: 'p', cwd: 'c', agent: { url: 'ws://x', delegate: true } }, ['node_repl', 'a b']);
  assert.deepEqual([s.approvalPolicy, s.approvalsReviewer, s.sandbox, s.config.web_search, s.config.model_reasoning_effort], ['on-request', 'user', 'workspace-write', 'cached', 'low']); assert.equal(s.config['mcp_servers.node_repl.enabled'], false); assert.equal(s.config['mcp_servers."a b".enabled'], false); assert.equal(s.config['mcp_servers.office'].env.OFFICE_ASK, '0');
  const c = settings({ model: 'm', cwd: 'c', careful: true, web: true }); assert.equal(c.sandbox, 'read-only'); assert.equal(settings({ model: 'm', cwd: 'E:/work/proj', careful: true, auto: true }).sandbox, 'workspace-write', '设成自动：工作文件夹里直接改，不再每写一次都申请'); for (const d of ['D:\\work', 'E:/', os.homedir()]) assert.equal(settings({ model: 'm', cwd: d, careful: true, auto: true }).sandbox, 'read-only', `大文件夹 ${d} 里不放开：命令要经过我们的规则`); assert.equal(c.config.web_search, 'live'); assert.ok(!c.config['mcp_servers.office']);
});
test('每个部门有自己的模型档位和额度；跨部门派活', async () => {
  const jobs = [], o = mk(jobs), got = []; o.on('message', m => got.push(m));
  assert.throws(() => o.hire({ department: 'g', desk: D, model: 'haiku' }), /没有这个模型/); const a = o.hire({ department: 'g', desk: { id: 'A1' }, model: 'sol+' }), b = o.hire({ department: 'c', desk: { id: 'A2' }, model: 'haiku' });
  assert.equal(o.publicState(a).tier, 4); assert.equal(o.hire({ department: 'g', desk: { id: 'A3' } }).model, 'sol'); assert.equal(o.snapshot().departments[1].models.length, 3);
  o.assign(a.id, '干活'); const { j, emit } = jobs[0]; assert.deepEqual([j.model, j.effort], ['gpt-s', 'xhigh']); assert.ok(j.persona.includes('office 的 assign'));
  emit({ type: 'budget', fiveHour: 0.3, sevenDay: 0.5 }); { const { at, ...b } = got.at(-1).budgets.g; assert.equal(got.at(-1).type, 'budgets'); assert.deepEqual(b, { fiveHour: 0.3, sevenDay: 0.5, out: false, until: null }); assert.ok(at > 0); }
  emit({ type: 'text', text: '我先看看' }); assert.equal(o.publicState(a).say, '我先看看'); emit({ type: 'activity', kind: 'run', label: 'x', file: '', tool: 'Bash', toolId: '1', detail: 'x' }); emit({ type: 'output', toolId: '1', text: '一半' }); assert.equal(o.publicState(a).output, '一半');
  const list = await j.call('staff', {}); assert.match(list, /丙部/); const w = j.call('assign', { jobs: [{ name: b.name, task: '写诗' }] }); assert.equal(jobs[1].j.model, 'haiku'); jobs[1].emit({ type: 'finished', ok: true, text: '写好了' }); assert.match(await w, /写好了/); assert.equal(a.role, 'lead');
});
test('请回 Codex 的对话：查到才入职，查不到不占工位', async () => {
  const jobs = [], cwd = tmp(), o = mk(jobs, { syncs: { codex: {} }, histories: { codex: { get: async id => (id === 'ok' ? { id, title: '改网页', cwd, folder: 'x', model: 'luna' } : null), recent: async () => [{ t: 1, kind: 'text', label: '好的', detail: '' }], works: async () => [] } } });
  await assert.rejects(async () => o.hire({ department: 'g', desk: { id: 'A1' }, resume: 'no' }), /找不到/); assert.equal(o.staff.size, 0);
  const [e, again] = await Promise.allSettled([o.hire({ department: 'g', desk: { id: 'A1' }, resume: 'ok', model: 'luna' }), o.hire({ department: 'g', desk: { id: 'A1' }, resume: 'ok' })]); assert.equal(e.status, 'fulfilled'); assert.equal(again.status, 'rejected', '同一张桌子只坐一个');
  o.detail(e.value.id); await new Promise(r => setTimeout(r, 20)); assert.equal(o.detail(e.value.id).log[0].label, '好的'); o.assign(e.value.id, '继续'); const { j } = jobs[0]; assert.deepEqual([j.cwd, j.fork, j.careful, j.sessionId, j.model], [cwd, false, true, 'ok', 'gpt-l'], 'Codex：直接在原对话里接着说，不分副本'); assert.equal(o.publicState(o.staff.get(e.value.id)).link, '');
});
