import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { classify } from '../activity.js';
import { translate, makeLive, relay } from '../adapters/claude_code.js';
import { partialField } from '../partial.js';
import * as mock from '../adapters/mock.js';
import { Office } from '../office.js';
import { allowed, describe, inside } from '../permits.js';
import { command } from '../adapters/claude_code.js';
import * as history from '../history.js';
import * as works from '../works.js';
import { Previews, needsShot } from '../preview.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-'));
const mk = (run, mode = 'real', available = true, more = {}) => new Office({ employees: [{ id: 'a', name: '甲', title: 't', department: 'd', model: 'haiku' }],
  departments: [{ id: 'd', name: '丁部', runtime: 'x', available }], mode, adapters: { x: { run }, mock }, workspace: tmp(), looks: ['cat', 'fox'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }], ...more });
const hang = () => ({ stop() {} });
const tick = () => new Promise(r => setTimeout(r, 5));
const sample = f => fs.readFileSync(new URL(f, import.meta.url), 'utf8').trim().split('\n').map(JSON.parse);
const D = { x: 1, z: 2, rot: 90 };

test('文件类型决定屏幕画什么', () => {
  assert.equal(classify('Write', { file_path: 'C:\\x\\a.py' }).kind, 'code');
  assert.equal(classify('Write', { file_path: '/x/a.tex' }).kind, 'write');
  assert.equal(classify('Write', { file_path: '/x/a.svg' }).kind, 'draw');
  assert.equal(classify('Read', { file_path: 'C:\\x\\a.py' }).label, '在读 a.py');
});
test('翻译真实的 stream-json 样本', () => {
  const ev = sample('./sample.jsonl').flatMap(translate), t = ev.map(e => e.type);
  assert.deepEqual(ev.filter(e => e.type === 'activity').map(e => e.kind), ['read', 'write']);
  assert.equal(t[0], 'session'); assert.equal(t.at(-1), 'finished'); assert.ok(ev.at(-1).ok);
  assert.equal(ev.find(e => e.type === 'budget').fiveHour, 0.17);
});
test('没写完的 JSON 也能取出字段', () => {
  assert.equal(partialField('{"file_path": "C:\\\\a', 'file_path'), 'C:\\a');
  assert.equal(partialField('{"content": "一行\\n两', 'content'), '一行\n两');
  assert.equal(partialField('{"content": "断在转义\\', 'content'), '断在转义');
  assert.equal(partialField('{"content": "断\\u4e', 'content'), '断');
  assert.equal(partialField('{"content": "说 \\"好\\" 完", "x": 1}', 'content'), '说 "好" 完');
  assert.equal(partialField('{"conte', 'content'), null);
});
test('真实逐字输出：画图过程中就能看到越来越完整的图', () => {
  let t = 0; const live = makeLive(() => (t += 200));
  const ev = sample('./sample_live.jsonl').flatMap(live).filter(e => e.body);
  assert.ok(ev.length > 5); assert.ok(ev.every(e => e.kind === 'draw' && e.label === '在画 star.svg'));
  for (let i = 1; i < ev.length; i++) assert.ok(ev[i].body.startsWith(ev[i - 1].body));
  assert.match(ev.at(-1).body, /<\/svg>\s*$/);
});
test('模拟任务：各种活动、实时内容、成果', async () => {
  const o = mk((a, emit) => mock.run(a, emit, 30)); const kinds = new Set(); let partial = 0;
  const done = new Promise(r => o.on('message', m => { const e = m.employee; if (!e) return; kinds.add(e.kind); if (e.kind === 'draw' && e.body && !e.body.includes('</svg>')) partial++; if (e.status === 'done') r(e); }));
  o.assign('a', '试一下'); assert.throws(() => o.assign('a', '再来'), /还在忙/); const e = await done;
  for (const k of ['plan', 'search', 'read', 'code', 'run', 'write', 'draw', 'done']) assert.ok(kinds.has(k), k);
  assert.ok(partial > 3); const w = o.snapshot().works.a; assert.deepEqual(w.map(x => x.name), ['小猫.svg', 'report.md', 'scan.py'], '图片排最前'); assert.ok(w[0].kind === 'image' && fs.existsSync(w[0].file)); assert.ok(!('works' in e));
  assert.equal(o.jobs.size, 0); o.assign('a', '第二个'); o.stop('a');
});
test('图片成果不被后写的说明盖掉；写失败的不算成果', () => {
  let emit; const o = mk((a, e) => { emit = e; return hang(); }); o.assign('a', 'x'); const a = o.staff.get('a');
  const w = (id, file, ok) => { emit({ type: 'activity', ...classify('Write', { file_path: file }), tool: 'Write', toolId: id }); emit({ type: 'tool_result', toolId: id, ok, text: '' }); };
  w('1', 'bad.png', false); assert.equal(a.works.length, 0);
  w('2', 'pic.svg', true); w('3', 'readme.md', true); assert.equal(a.works[0].name, 'pic.svg', '图片排在文字前面');
  emit({ type: 'finished', ok: true, text: '' }); o.assign('a', 'y'); w('4', 'b.md', true); assert.deepEqual(a.works.map(x => x.name), ['pic.svg', 'b.md', 'readme.md'], '先图片，同一组里最新的在前，以前的留着');
});
test('刷新做过的东西：改过的换新；对话里点到的文件找来加上；钥匙和看不了的不加', async () => {
  const o = mk(() => hang()), a = o.staff.get('a'), dir = path.join(o.workspace, 'a', 'design');
  fs.mkdirSync(dir, { recursive: true });
  const pic = path.join(dir, 'sheet.svg'); fs.writeFileSync(pic, '<svg/>'); fs.utimesSync(pic, new Date(1e12), new Date(1e12));
  a.works = [works.make(pic, '', { at: 1e12 })];
  const sent = []; o.on('message', m => m.type === 'works' && sent.push(m));
  assert.equal(await o.refreshWorks('a'), 0, '没改过：一样也没换');
  fs.writeFileSync(pic, '<svg>新</svg>');
  assert.equal(await o.refreshWorks('a'), 1, '改过的按修改时间换新'); assert.ok(a.works[0].at > 1e12 + 1000); assert.equal(sent.length, 2);
  fs.writeFileSync(path.join(dir, 'b.png'), 'x'); fs.writeFileSync(path.join(dir, 'auth.json'), '{}'); fs.writeFileSync(path.join(dir, 'notes.xyz'), 'x');
  assert.equal(await o.refreshWorks('a', { add: ['design\\b.png', 'design/auth.json', 'design/notes.xyz', 'design/none.png'] }), 1, '真有、能看的才加');
  assert.deepEqual(a.works.map(w => w.name).sort(), ['b.png', 'sheet.svg']);
  assert.equal(await o.refreshWorks('a', { add: ['design/b.png'] }), 0, '已经在清单上的不重复加');
  await assert.rejects(o.refreshWorks('nobody'), /没有这个员工/);
});
test('subagent 出现、工作、结束', () => {
  let emit; const o = mk((a, e) => { emit = e; return hang(); }); o.assign('a', 'x');
  emit({ type: 'subagent_start', subId: 's1', title: '查文献' });
  emit({ type: 'live', kind: 'search', label: '在搜', parent: 's1' }); emit({ type: 'live', kind: 'code', label: '别人的', parent: '不认识' });
  const s = o.staff.get('a').subs[0]; assert.equal(s.kind, 'search'); assert.equal(o.staff.get('a').kind, 'think');
  emit({ type: 'tool_result', toolId: 's1', ok: true, text: '' }); assert.equal(s.status, 'done');
});
test('启动就失败也不会卡在忙碌', () => {
  const o = mk((a, e) => { e({ type: 'finished', ok: false, text: '坏了' }); return hang(); });
  o.assign('a', 'x'); assert.equal(o.staff.get('a').status, 'error'); assert.equal(o.jobs.size, 0);
});
test('状态广播不泄露会话号和完整日志', () => { const e = mk(hang).snapshot().employees[0]; assert.ok(!('sessionId' in e) && !('log' in e)); });
test('没接入的部门：真实模式拒绝，模拟模式照常', () => {
  assert.throws(() => mk(hang, 'real', false).assign('a', 'x'), /还没接入/);
  const o = mk(() => { throw new Error('不该走真实接入'); }, 'mock', false); o.assign('a', 'x'); assert.equal(o.jobs.size, 1); o.stop('a');
  assert.throws(() => mk(hang, 'real', false).hire({ department: 'd', desk: D }), /筹备/);
});
test('忙的时候下班：离开楼里接着干（远程工作）；不能离职；给下班的派活是远程唤醒（2026-12-29）', () => {
  const o = mk(hang); o.assign('a', 'x'); o.setPresence('a', 'away'); assert.deepEqual([o.staff.get('a').presence, o.staff.get('a').desk, o.staff.get('a').remote, o.jobs.has('a')], ['here', null, true, true], '活不停，桌子空出来'); assert.throws(() => o.fire('a'), /还在忙/);
  const q = mk(hang); q.setPresence('a', 'away'); q.assign('a', 'x'); assert.deepEqual([q.staff.get('a').presence, q.staff.get('a').remote, q.jobs.has('a')], ['here', true, true]);
});
test('招聘：随机形象和名字，存盘后重开还在；离职后不再出现，文件保留', () => {
  const stateFile = path.join(tmp(), 's.json'), workspace = tmp(), more = { stateFile, workspace };
  const o = mk(hang, 'real', true, more);
  const e = o.hire({ department: 'd', desk: D, model: 'opus', look: '不存在' });
  assert.ok(['cat', 'fox'].includes(e.look)); assert.ok(e.name); assert.equal(e.title, '员工'); assert.equal(e.role, 'staff');
  const st = path.join(tmp(), 's.json'); fs.writeFileSync(st, JSON.stringify({ c: { name: '丙', title: 'work', cwd: 'D:/work', department: 'chatgpt', look: 'cat' }, d: { name: '丁', title: 'Claude', cwd: 'D:/work', look: 'cat' } }));
  const old = new Office({ employees: [], departments: [{ id: 'chatgpt', name: 'Codex', runtime: 'x', available: true }], adapters: {}, workspace: tmp(), stateFile: st, looks: ['cat'] }); assert.equal(old.staff.get('c').title, '', '自动拿文件夹名当的职位去掉'); assert.equal(old.staff.get('d').title, 'Claude', '自己改过的不动');
  assert.throws(() => o.hire({ department: 'd' }), /位置/); assert.throws(() => o.hire({ department: 'd', desk: D, model: 'gpt' }), /档次/);
  o.moveDesk(e.desk, { x: 3, z: 4, rot: 180 }); o.setLook('a', 'fox');
  fs.mkdirSync(path.join(workspace, 'a')); fs.writeFileSync(path.join(workspace, 'a', 'x.svg'), '<svg/>');
  const p = mk(hang, 'real', true, more); assert.deepEqual(p.desks.get(p.staff.get(e.id).desk), { id: e.desk, x: 3, z: 4, rot: 180, big: false }); assert.equal(p.staff.get('a').look, 'fox');
  assert.equal(p.staff.get('a').works[0].name, 'x.svg'); assert.equal(p.staff.get(e.id).status, 'idle');
  p.fire('a'); p.fire(e.id); assert.equal(mk(hang, 'real', true, more).staff.size, 0); assert.ok(fs.existsSync(path.join(workspace, 'a', 'x.svg')));
});
test('能读旧版存档', () => {
  const stateFile = path.join(tmp(), 's.json'); fs.writeFileSync(stateFile, '{"a":{"sessionId":"S","tasksDone":2,"presence":"here"}}');
  const a = mk(hang, 'real', true, { stateFile }).staff.get('a'); assert.equal(a.sessionId, 'S'); assert.equal(a.tasksDone, 2); assert.equal(a.name, '甲');
});

// ---- 举手请示
const until = async f => { for (let i = 0; i < 400 && !f(); i++) await new Promise(r => setTimeout(r, 5)); assert.ok(f(), '等太久'); };
test('许可范围：文件夹内外、绕路写法、敏感位置', () => {
  const ws = tmp(), out = tmp(), cwd = path.join(ws, 'a'), g = [{ type: 'read', dir: out }]; fs.mkdirSync(cwd);
  const ok = (tool, input, gr = g) => allowed(gr, ws, tool, input, cwd);
  assert.ok(ok('Read', { file_path: path.join(ws, 'b', 'x.md') }, []), '同事的文件夹可以互相看');
  assert.ok(ok('Read', { file_path: path.join(out, 'sub', 'x.md') })); assert.ok(ok('Glob', { path: out, pattern: '**/*.tex' }));
  assert.ok(!ok('Read', { file_path: out + '2/x.md' }), '名字相近的文件夹不算'); assert.ok(!ok('Glob', { path: out, pattern: '../**' })); assert.ok(!ok('Glob', { path: out, pattern: '*/../../x' }));
  assert.ok(!ok('Glob', { pattern: path.join(path.dirname(out), '*').replaceAll('\\', '/') })); assert.ok(!ok('Write', { file_path: path.join(out, 'x.md') }), '能看不等于能改');
  const e = [{ type: 'edit', dir: out }]; assert.ok(ok('Edit', { file_path: path.join(out, 'x.md') }, e)); assert.ok(ok('Read', { file_path: path.join(out, 'x.md') }, e));
  assert.ok(!ok('Edit', { file_path: path.join(out, '.git', 'config') }, e)); assert.ok(!ok('Write', { file_path: path.join(out, '.claude', 'settings.json') }, e)); assert.ok(!ok('Read', { file_path: path.join(out, '.env') }));
  const r = [{ type: 'run', command: 'python a.py', cwd }]; assert.ok(ok('Bash', { command: 'python a.py' }, r)); assert.ok(!ok('Bash', { command: 'python a.py && del x' }, r));
  assert.equal(describe('Read', { file_path: path.join(os.homedir(), 'x.txt') }, cwd).grant, null, '整个用户目录不能一次放开'); assert.equal(describe('Glob', { path: 'C:\\', pattern: '*' }, cwd).grant, null);
  assert.ok(!inside(out, path.dirname(out)));
});
test('举手：等老板点头；以后都允许会记住；停下时自动作罢；员工不能批准自己', async () => {
  const stateFile = path.join(tmp(), 's.json'), more = { stateFile, workspace: tmp(), agentUrl: 'ws://x/agent' }; let job, emit; const run = (j, e) => { job = j; emit = e; return { stop: () => e({ type: 'finished', ok: false, text: '已停止' }) }; };
  const o = mk(run, 'real', true, more), out = tmp(); o.assign('a', 'x'); const token = new URL(job.agent.url).searchParams.get('t');
  const ask = f => o.agent(token, 'permission', { tool_name: 'Read', input: { file_path: path.join(out, f) }, tool_use_id: 'u1' }).then(JSON.parse);
  let p = ask('1.txt'); const a = o.snapshot().asks[0]; assert.match(a.title, /1\.txt/); assert.match(a.always, /看/); assert.equal(o.snapshot().employees[0].kind, 'waiting'); assert.ok(!('token' in a) && !('resolve' in a));
  o.answer(a.id, 'no'); assert.equal((await p).behavior, 'deny'); assert.equal(o.snapshot().employees[0].kind, 'think');
  p = ask('2.txt'); const p3 = ask('3.txt'); o.answer(o.snapshot().asks[0].id, 'always'); assert.equal((await p).behavior, 'allow'); assert.equal((await p3).behavior, 'allow'); assert.equal((await ask('4.txt')).behavior, 'allow');
  assert.equal(mk(hang, 'real', true, more).grants.length, 1); o.revoke(o.snapshot().grants[0]); p = ask('5.txt'); assert.equal(o.asks.size, 1);
  await assert.rejects(o.agent(token, 'answer', { id: 'x' }), /不支持/); await assert.rejects(o.agent(token, 'assign', { jobs: [] }), /没有写/);
  o.stop('a'); assert.equal((await p).behavior, 'deny'); assert.equal(o.asks.size, 0); await assert.rejects(ask('6.txt'), /已经结束/);
});
// ---- 领导派活
const team = run => new Office({ employees: [{ id: 'L', name: '枫糖', title: '策划', role: 'staff', department: 'd', model: 'opus' }, { id: 'a', name: '甲', title: '研究员', role: 'staff', department: 'd', model: 'haiku' }, { id: 'b', name: '乙', title: '编辑', role: 'staff', department: 'd', model: 'haiku' }],
  departments: [{ id: 'd', name: '丁部', runtime: 'x', available: true }], mode: 'real', adapters: { x: { run } }, workspace: tmp(), looks: ['cat'], agentUrl: 'ws://x/agent', stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 2, z: 0, rot: 0 }, { id: 'L1', x: 9, z: 0, rot: 90, big: true }, { id: 'A3', x: 4, z: 0, rot: 0 }] });
test('带人就升为领导；派给同事：同事在自己工位开工，做完结果交回；领导停下，同事也停', async () => {
  const jobs = {}; const o = team((j, emit) => { const id = path.basename(j.cwd); jobs[id] = { j, emit }; return { stop: () => emit({ type: 'finished', ok: false, text: '已停止' }) }; });
  o.assign('L', '让大家写诗'); assert.match(jobs.L.j.persona, /mcp__office__assign/); assert.equal(jobs.L.j.name, o.staff.get('L').name, '会话用小动物的名字'); assert.equal(jobs.L.j.prompt, '让大家写诗'); assert.ok(jobs.L.j.agent.delegate); const call = jobs.L.j.call; assert.equal(o.staff.get('L').role, 'staff');
  assert.equal((await call('staff')).split('\n').length, 2);
  let p = call('assign', { jobs: [{ name: '甲', task: '写诗' }, { name: '丙', task: 'x' }, { name: '乙', task: '校对' }] });
  assert.equal(o.staff.get('a').status, 'working'); assert.equal(o.staff.get('a').by, '枫糖'); assert.match(jobs.a.j.prompt, /^（同事枫糖派来的活[\s\S]*写诗$/); assert.equal(o.staff.get('a').task, '写诗'); assert.equal(o.staff.get('L').role, 'lead'); assert.equal(o.staff.get('a').role, 'staff'); assert.ok(!jobs.a.j.agent.delegate); await assert.rejects(jobs.a.j.call('assign', { jobs: [{ name: '乙', task: 'x' }] }), /自己完成/); assert.equal(o.publicState(o.staff.get('L')).subs.length, 2);
  const f = path.join(jobs.a.j.cwd, 'poem.md'); fs.writeFileSync(f, '# 灯火'); jobs.a.emit({ type: 'activity', ...classify('Write', { file_path: f }), tool: 'Write', toolId: '1' }); jobs.a.emit({ type: 'tool_result', toolId: '1', ok: true, text: '' });
  jobs.a.emit({ type: 'finished', ok: true, text: '诗写好了' }); jobs.b.emit({ type: 'finished', ok: true, text: '校对好了' });
  const r = await p; assert.match(r, /诗写好了/); assert.match(r, /没有这个同事/); assert.equal(o.staff.get('L').works[0].name, 'poem.md'); assert.equal(o.staff.get('L').works[0].by, '甲');
  p = call('assign', { jobs: [{ name: '甲', task: '再写' }] }); o.stop('L'); assert.equal(o.staff.get('a').status, 'error'); await p; assert.equal(o.jobs.size, 0);
});
test('临时帮手：有名字和形象，自己的动作不混进领导，成果记给两边', () => {
  let emit; const o = team((j, e) => { emit = e; return hang(); }), seen = []; o.on('message', m => m.type === 'helper' && seen.push(m.helper)); o.assign('L', 'x');
  emit({ type: 'subagent_start', subId: 's1', title: '写诗', task: '写一首诗' }); assert.equal(o.staff.get('L').role, 'lead'); assert.equal(o.snapshot().helpers.length, 1); assert.ok(seen[0].name && seen[0].look === 'cat' && seen[0].lead === 'L');
  emit({ type: 'live', kind: 'write', label: '在写 p.md', file: 'p.md', body: '# 诗', parent: 's1' }); assert.equal(seen.at(-1).body, '# 诗');
  emit({ type: 'activity', kind: 'write', label: '', file: 'p.md', tool: 'Write', toolId: 'w', parent: 's1' }); emit({ type: 'tool_result', toolId: 'w', ok: true, text: '', parent: 's1' });
  emit({ type: 'tool_result', toolId: 's1', ok: true, text: '', later: true }); assert.equal(o.staff.get('L').subs[0].status, 'working', '后台帮手刚派出去不算做完');
  emit({ type: 'subagent_end', subId: 's1' }); assert.equal(seen.at(-1).kind, 'done'); assert.equal(o.staff.get('L').works[0].name, 'p.md'); assert.ok(o.staff.get('L').works[0].by); assert.equal(o.staff.get('L').subs[0].works.length, 1); assert.equal(o.snapshot().helpers.length, 0); assert.equal(o.detail('s1').log[0].label, '写一首诗');
});
test('模拟模式：领导走完派活流程，员工会举手', async () => {
  const o = new Office({ employees: [{ id: 'L', name: '枫糖', title: '策划', role: 'staff', department: 'd', model: 'opus' }, { id: 'a', name: '甲', title: 't', role: 'staff', department: 'd', model: 'haiku' }], departments: [{ id: 'd', name: 'D', runtime: 'x', available: false }], mode: 'mock',
    adapters: { mock: { run: (a, e) => mock.run(a, e, 12) } }, workspace: tmp(), agentUrl: 'ws://x/agent', stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }, { id: 'A2', x: 2, z: 0, rot: 0 }] });
  o.assign('a', '看看那个文件夹'); await until(() => o.asks.size); o.answer([...o.asks.keys()][0], 'once'); await until(() => o.staff.get('a').status === 'done');
  o.assign('L', '让大家写诗'); await until(() => o.staff.get('L').status === 'done'); assert.equal(o.staff.get('a').tasksDone, 2); assert.ok(o.staff.get('L').works.some(w => w.name === '小猫.svg')); assert.equal(o.staff.get('L').role, 'lead');
});
// ---- 以前的对话
test('请回以前的对话：读标题和文件夹，只在副本上继续，改文件要先问', () => {
  const root = tmp(), proj = tmp(), id = '11111111-2222-3333-4444-555555555555', L = (o, i) => JSON.stringify({ sessionId: id, cwd: proj, timestamp: `2026-12-01T10:00:0${i}Z`, ...o });
  fs.mkdirSync(path.join(root, 'p')); const f = path.join(root, 'p', `${id}.jsonl`);
  fs.writeFileSync(f, [L({ type: 'user', message: { content: '<system-reminder>x</system-reminder>帮我看论文' } }, 1), L({ type: 'assistant', message: { model: 'claude-opus-5', content: [{ type: 'text', text: '好的' }], usage: { input_tokens: 5, cache_read_input_tokens: 1000 } } }, 2), JSON.stringify({ type: 'ai-title', aiTitle: '读论文', sessionId: id }), '坏行{'].join('\n'));
  const [i] = history.list({ root }); assert.equal(i.title, '读论文'); assert.equal(i.cwd, proj); assert.equal(i.tokens, 1005); assert.equal(i.model, 'opus'); assert.equal(history.list({ root, skip: path.dirname(proj) }).length, 0);
  assert.deepEqual(history.recent(id, root).map(x => x.label), ['帮我看论文', '好的']); assert.equal(history.find('../../x', root), null);
  let job, emit; const o = mk((j, e) => { job = j; emit = e; return hang(); }, 'real', true, { agentUrl: 'ws://x/agent', histories: { x: { get: x => { const f = history.find(x, root); return f && history.info(f); }, recent: x => history.recent(x, root) } } });
  assert.throws(() => o.hire({ department: 'd', desk: D, resume: '99999999-2222-3333-4444-555555555555' }), /找不到/);
  const e = o.hire({ department: 'd', desk: D, resume: id }); assert.equal(o.publicState(e).from, '读论文'); assert.ok(!('cwd' in o.publicState(e))); assert.equal(o.detail(e.id).log.length, 2);
  o.assign(e.id, '继续'); assert.equal(job.cwd, proj); let c = command(job); assert.ok(c.includes('--fork-session') && c.includes('manual') && !c.includes('acceptEdits'));
  emit({ type: 'session', sessionId: 'NEW' }); emit({ type: 'finished', ok: true, text: '' }); o.assign(e.id, '再来'); c = command(job); assert.ok(c.includes('NEW') && !c.includes('--fork-session'));
  assert.equal(job.persona, '', '请回来的历史对话不加人设'); emit({ type: 'finished', ok: true, text: '好' }); assert.ok(!c.includes('--append-system-prompt')); assert.equal(job.prompt, '再来');
});

test('工位是家具：人走桌子还在，可以挪、撤、给别人坐；升为领导只通知，搬不搬画面定', () => {
  const o = team(hang), L = o.staff.get('L'), a = o.staff.get('a'), b = o.staff.get('b'); assert.deepEqual([L.desk, a.desk, b.desk], ['A1', 'A2', 'A3'], '开局先坐小桌，大桌空着');
  o.setPresence('a', 'away'); assert.ok(o.desks.has('A2')); assert.throws(() => o.removeDesk('A3'), /还坐在那里/); assert.throws(() => o.sit('b', { id: 'A1' }), /坐在那里/);
  const n = o.hire({ department: 'd', desk: { id: 'A2' } }); assert.equal(n.desk, 'A2');
  o.sit('b', { id: 'L1' }); o.removeDesk('A3'); o.setPresence('a', 'here'); assert.deepEqual([a.presence, a.desk], ['here', null], '没有空桌：以远程办公的身份回来，不报错（2026-12-29）'); o.setPresence('a', 'away');
  o.sit('b', { x: 5, z: 5, rot: 0 }); assert.equal(o.desks.size, 4); o.setPresence('a', 'here'); assert.equal(a.desk, null, '大桌留给领导：普通员工回来也不坐，远程办公'); o.setPresence('a', 'away'); o.sit('a', { x: 6, z: 6, rot: 0 }); assert.equal(a.presence, 'here'); let said; o.on('message', m => m.type === 'promoted' && (said = m)); const t = o.staff.get('L');
  o.adapters.x.run = (j, emit) => { emit({ type: 'subagent_start', subId: 's', title: 'x' }); return hang(); }; o.assign('L', 'x'); assert.equal(t.role, 'lead'); assert.equal(t.desk, 'A1', '后台不自己搬，画面看有没有空着的领导办公室'); assert.ok(said && !said.moved);
});
test('一次重排所有工位：有一张不对就都不动', () => {
  const o = team(hang), before = JSON.stringify([...o.desks.values()]); assert.throws(() => o.arrange([{ id: 'A1', x: 9, z: 9, rot: 0 }, { id: '没有', x: 1, z: 1, rot: 0 }]), /没有这个工位/); assert.throws(() => o.arrange([{ id: 'A1', x: 9, z: 9, rot: 0 }, { id: 'A2', x: 'a', z: 1, rot: 0 }]), /位置不对/); assert.equal(JSON.stringify([...o.desks.values()]), before);
  let n = 0; o.on('message', m => { if (m.type === 'desks') n++; }); o.arrange([{ id: 'A1', x: 9, z: 8, rot: 90, big: true }, { id: 'A2', x: 7, z: 7, rot: 0 }]); assert.deepEqual(o.desks.get('A1'), { id: 'A1', x: 9, z: 8, rot: 90, big: true }, '挪到领导的位置：桌子跟着变大（2026-12-29）'); o.arrange([{ id: 'A1', x: 9, z: 8, rot: 90 }]); assert.equal(o.desks.get('A1').big, true, '没写 big 就不动大小'); assert.equal(n, 2); assert.equal(o.staff.get('L').desk, 'A1');
});
test('旧存档里的工位位置搬到新格式', () => {
  const stateFile = path.join(tmp(), 's.json'); fs.writeFileSync(stateFile, JSON.stringify({ _fired: [], a: { station: 'A1', desk: { x: 7, z: 8, rot: 90 }, presence: 'away' }, z: { id: 'z', name: '汤圆', title: 't', role: 'staff', department: 'd', model: 'haiku', look: 'cat', station: null, desk: { x: 1, z: 1, rot: 270 }, presence: 'here' } }));
  const o = mk(hang, 'real', true, { stateFile }); assert.equal(o.desks.get('A1').x, 7); assert.equal(o.desks.get(o.staff.get('z').desk).rot, 270);
  const p = mk(hang, 'real', true, { stateFile }); assert.deepEqual([...p.desks.values()], [...o.desks.values()]); assert.equal(p.staff.get('z').desk, o.staff.get('z').desk);
});
// ---- 成果：图片和文件
const put = (f, body = 'x') => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, body); return f; };
test('从命令和输出里认出新做的图和文件；旧文件、代码、不相干的不算', () => {
  const d = tmp(), out = tmp(), old = put(path.join(d, 'old.png')); fs.utimesSync(old, 1, 1); put(path.join(d, 'a.png')); put(path.join(d, 'run.py')); put(path.join(out, 'b c.pdf')); put(path.join(out, 'n.png')); put(path.join(d, 'node_modules', 'z.png'));
  const cmd = `cd "${out}" && python run.py --out=n.png`, bases = works.basesOf(cmd, d), names = works.made(`${cmd}\n保存到 "${path.join(out, 'b c.pdf')}" a.png old.png run.py node_modules/z.png 没有.png`, bases, Date.now() - 5000).map(f => path.basename(f)).sort();
  assert.deepEqual(names, ['a.png', 'b c.pdf', 'n.png']); if (process.platform === 'win32') assert.equal(works.resolve('/e/x/y.png', [])[0], 'E:\\x\\y.png'.replace('E:', path.resolve('e:/').slice(0, 2)));
  const t = Date.now(); works.made('A'.repeat(3e6) + '/b.png ' + '/x'.repeat(5e5), [d], 0); assert.ok(Date.now() - t < 1500, '很长的输出也要快');
});
test('命令生成的图：自己文件夹里的自动找到，成果存盘，重开还在；文件没了就不列', () => {
  const stateFile = path.join(tmp(), 's.json'), more = { stateFile, workspace: tmp() }; let emit, cwd; const o = mk((j, e) => { emit = e; cwd = j.cwd; return hang(); }, 'real', true, more), sent = []; o.on('message', m => m.type === 'works' && sent.push(m)); o.assign('a', '画图');
  emit({ type: 'activity', ...classify('Bash', { command: 'python p.py' }), tool: 'Bash', toolId: '1', detail: 'python p.py' }); put(path.join(cwd, 'figs', 'f1.png')); put(path.join(cwd, 'f2.csv')); emit({ type: 'tool_result', toolId: '1', ok: true, text: '好了' });
  assert.deepEqual(sent.at(-1).works.map(w => w.name), ['f1.png', 'f2.csv']); put(path.join(cwd, 'late.png')); emit({ type: 'finished', ok: true, text: '' }); assert.equal(sent.at(-1).works.length, 3);
  assert.ok(o.owns(path.join(cwd, 'late.png')) && !o.owns(stateFile), '只能看清单上的文件'); fs.rmSync(path.join(cwd, 'late.png')); assert.deepEqual(mk(hang, 'real', true, more).snapshot().works.a.map(w => w.name).sort(), ['f1.png', 'f2.csv']);
});
test('请回以前的对话：连帮手做的一起找回，按时间排', async () => {
  const root = tmp(), proj = tmp(), id = '11111111-2222-3333-4444-555555555555', now = Date.now(), at = k => new Date(now + k * 1000).toISOString(), use = (k, name, input, uid = `u${k}`) => JSON.stringify({ cwd: proj, timestamp: at(k), type: 'assistant', message: { content: [{ type: 'tool_use', id: uid, name, input }] } }), res = (k, uid, text) => JSON.stringify({ cwd: proj, timestamp: at(k), type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: uid, content: [{ type: 'text', text }] }] } });
  for (const f of ['r/final.png', 'r/draft.png', 'r/unnamed.png', 'note.md', 'sub.pdf', 'page.html']) put(path.join(proj, f)); const before = put(path.join(proj, 'r', 'before.png')); fs.utimesSync(before, 1, 1);
  const f = put(path.join(root, 'p', `${id}.jsonl`), [JSON.stringify({ cwd: proj, timestamp: at(-9), type: 'user', message: { content: '画房间' } }), use(-8, 'Write', { file_path: path.join(proj, 'note.md') }), use(-7, 'Bash', { command: 'blender -b' }), res(-6, 'u-7', 'Saved: r/draft.png'), use(-5, 'SendUserFile', { files: ['r/final.png'] }), use(-4, 'Bash', { command: 'curl -o page.html x' }), res(5, 'u-4', '')].join('\n'));
  put(path.join(root, 'p', id, 'subagents', 'a.jsonl'), use(-3, 'Write', { file_path: path.join(proj, 'sub.pdf') })); assert.ok(f);
  const got = await history.works(id, proj, root), names = got.map(w => w.name); assert.deepEqual([...names].sort(), ['draft.png', 'final.png', 'note.md', 'page.html', 'sub.pdf'], '命令里没提到的 unnamed.png 不算：对话的文件夹是老板自己的，不扫（2026-12-30）'); const g = w => (w.kind === 'pdf' ? 0 : w.kind === 'image' ? 1 : 2); assert.ok(got.every((w, i) => !i || g(got[i - 1]) < g(w) || (g(got[i - 1]) === g(w) && got[i - 1].at >= w.at)), '先 PDF，再图片，再其他；每组里最新的在前'); assert.equal(got[0].name, 'sub.pdf');
  const o = mk(hang, 'real', true, { histories: { x: { get: x => { const f = history.find(x, root); return f && history.info(f); }, recent: () => [], works: (x, c) => history.works(x, c, root) } } }), e = o.hire({ department: 'd', desk: D, resume: id }); await until(() => e.works.length === 5); assert.equal(e.status, 'idle'); assert.equal(o.snapshot().works[e.id][0].name, names[0]);
});
const PDF = n => { let s = '%PDF-1.4\n'; const at = [], add = x => { at.push(s.length); s += `${at.length} 0 obj\n${x}\nendobj\n`; }; add('<</Type/Catalog/Pages 2 0 R>>'); add(`<</Type/Pages/Count ${n}/Kids[${Array.from({ length: n }, (_, i) => `${i + 3} 0 R`).join(' ')}]>>`); for (let i = 0; i < n; i++) add('<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 280]>>'); const x = s.length; return `${s}xref\n0 ${at.length + 1}\n0000000000 65535 f \n${at.map(a => `${String(a).padStart(10, '0')} 00000 n \n`).join('')}trailer<</Size ${at.length + 1}/Root 1 0 R>>\nstartxref\n${x}\n%%EOF`; };
test('给文件拍照：PDF 分段拍、拍过不重拍、坏文件不出错', { skip: process.platform !== 'win32' }, async () => {
  const d = tmp(), p = new Previews(path.join(d, 'c')), f = put(path.join(d, '六 页.pdf'), PDF(6)), bad = put(path.join(d, 'bad.pdf'), '不是 PDF'); assert.ok(needsShot(f) && !needsShot('a.png') && !needsShot('a.md')); assert.ok(needsShot(put(path.join(d, 'a.svg'), '<svg><text>x</text></svg>')) && !needsShot(put(path.join(d, 'b.svg'), '<svg><rect/></svg>')));
  const [a, b, c, again] = await Promise.all([p.get(f), p.get(f, 5), p.get(bad), p.get(f)]); assert.deepEqual([a.total, Object.keys(a.pages).join(), Object.keys(b.pages).join(), c.total], [6, '0,1,2,3', '4,5', 0]); assert.deepEqual(again, a); assert.equal(fs.readFileSync(a.pages[3]).subarray(1, 4).toString(), 'PNG');
  const t = Date.now(); await p.get(f); assert.ok(Date.now() - t < 100);
});

test('名字不重复；不取名的没有人设；看过交付就回到空闲', async () => {
  const state = path.join(tmp(), 's.json'); let job, emit; const mk2 = () => new Office({ employees: [], departments: [{ id: 'd', name: 'Claude', runtime: 'x', available: true }], adapters: { x: { run: (j, e) => { job = j; emit = e; return hang(); }, words: { hint: '同事工具的用法' } } }, workspace: tmp(), stateFile: state, looks: ['cat'], names: ['甲', '乙'] });
  let o = mk2(); const D2 = i => ({ x: i, z: 0, rot: 0 }), hire = (i, w = {}) => o.hire({ department: 'd', desk: D2(i), ...w }), a = hire(1, { name: '甲', title: '画师' }), b = hire(2, { name: '甲' }), c = hire(3), d = hire(4);
  assert.deepEqual([a.name, b.name, c.name, d.name], ['甲', '甲2', '乙', '员工'], '打了一样的名字就编号，随机取的避开用过的'); assert.equal(hire(5).name, '员工2');
  const p = hire(6, { plain: true, name: '忽略', title: '忽略' }), q = hire(7, { plain: true }); assert.deepEqual([p.name, p.title, q.name], ['Claude', '', 'Claude2']);
  o.assign(p.id, '你好'); assert.equal(job.persona, '同事工具的用法'); assert.equal(job.prompt, '你好'); assert.equal(p.name, 'Claude', '一句你好看不出是什么事'); emit({ type: 'finished', ok: true, text: '做好了' }); assert.equal(p.status, 'done');
  o.seen(p.id); assert.deepEqual([p.status, p.kind, p.result], ['idle', 'idle', '做好了']); o.assign(p.id, '再来'); o.seen(p.id); assert.equal(p.status, 'working', '在忙的不受影响'); o.assign(a.id, '画'); assert.match(job.persona, /名字叫甲，职位是画师/); assert.equal(mk2().staff.get(p.id).plain, true);
  const s = JSON.parse(fs.readFileSync(state, 'utf8')); s[a.id].name = s[b.id].name = '薯条'; s[a.id].cwd = tmp(); fs.writeFileSync(state, JSON.stringify(s)); o = mk2(); assert.deepEqual([o.staff.get(a.id).name, o.staff.get(b.id).name], ['薯条2', '薯条'], '旧名册里重名的，改没有人设的那位'); assert.equal(o.snapshot().layout, 'studio');
});
test('没取名的：显示的名字跟着活和对话标题走，模型不知道；旧名字还能叫到', async () => {
  let title = '帮我画一只小猫'; const jobs = [], o = new Office({ employees: [], departments: [{ id: 'd', name: 'Claude', runtime: 'x', available: true }], adapters: { x: { run: (j, e) => { jobs.push([j, e]); return hang(); } } }, workspace: tmp(), looks: ['cat'], names: ['甲'], histories: { x: { get: () => ({ title }) } } });
  const D2 = i => ({ x: i, z: 0, rot: 0 }), lead = o.hire({ department: 'd', desk: D2(1), name: '头儿' }), p = o.hire({ department: 'd', desk: D2(2), plain: true }), q = o.hire({ department: 'd', desk: D2(3), plain: true });
  o.assign(lead.id, '分活'); const token = [...o.tokens.keys()][0], back = o.agent(token, 'assign', { jobs: [{ name: 'Claude', task: '帮我画一只小猫' }] }); await tick();
  assert.equal(p.name, '小猫'); assert.equal(jobs[1][0].persona, '做出来的文件放在当前目录。', '只说文件放哪，没有名字和身份'); assert.match(await o.agent(token, 'staff', {}), /小猫｜/);
  title = '橘猫海报'; jobs[1][1]({ type: 'session', sessionId: 's1', model: 'm' }); jobs[1][1]({ type: 'finished', ok: true, text: '好了' }); assert.match(await back, /【Claude】做完了/, '回话用派活时叫的名字'); await tick(); assert.equal(p.name, '橘猫海报');
  o.agent(token, 'assign', { jobs: [{ name: '小猫', task: '再画一张' }] }); await tick(); assert.equal(jobs.length, 3, '旧名字还能叫到'); assert.equal(p.name, '橘猫海报', '后面的活不再改名'); o.assign(q.id, '橘猫海报'); assert.equal(q.name, '橘猫海报2');
});

test('只剩后台的事时叫停：不等了，这一轮照常交付（用户 2026-12-28：远程电脑上等不完的后台监视一直显示在思考）', () => {
  const got = [], r = relay(e => got.push(e), 0), sid = 's1';
  r.line({ type: 'system', subtype: 'background_tasks_changed', tasks: [{ task_id: 'b1', description: 'until ! pgrep -f q3 (永远等不完)' }], session_id: sid });
  r.line({ type: 'result', subtype: 'success', is_error: false, result: '做完了，在等测试', session_id: sid, duration_ms: 5 });
  assert.equal(r.waiting(), true); assert.equal(got.filter(e => e.type === 'finished').length, 0);
  r.deliver(); const f = got.filter(e => e.type === 'finished');
  assert.equal(f.length, 1); assert.equal(f[0].ok, true); assert.equal(f[0].text, '做完了，在等测试'); assert.equal(r.waiting(), false);
});
test('后台命令跑完后 Claude Code 自己接着干：中间那次"做完了"不算交付', () => {
  const got = [], r = relay(e => got.push(e), 0), sid = 's1';
  const say = text => ({ type: 'assistant', session_id: sid, message: { content: [{ type: 'text', text }] } });
  const done = text => ({ type: 'result', subtype: 'success', is_error: false, result: text, session_id: sid, duration_ms: 5 });
  const tasks = list => ({ type: 'system', subtype: 'background_tasks_changed', tasks: list, session_id: sid });
  r.line({ type: 'system', subtype: 'init', session_id: sid, model: 'haiku' });
  r.line(tasks([{ task_id: 'b1', task_type: 'local_bash', description: '打包' }]));
  r.line(say('started'));
  r.line(done('started'));
  assert.equal(got.filter(e => e.type === 'finished').length, 0, '后台还有命令，先不交付');
  assert.ok(got.some(e => e.type === 'activity' && e.kind === 'bg' && e.label === '在等结果：打包'), '单独一个“在等结果”，不是在思考');
  assert.equal(r.waiting(), true);
  r.line(tasks([{ task_id: 'b1', description: '打包' }, { task_id: 'b2', description: '跑测试' }]));
  assert.equal(got.at(-1).label, '在等结果：打包（一共 2 件）', '后台的事变了也跟着说');
  r.line(tasks([]));
  r.line({ type: 'system', subtype: 'init', session_id: sid, model: 'haiku' });
  r.line(say('打包好了'));
  r.line(done('打包好了'));
  const fin = got.filter(e => e.type === 'finished');
  assert.equal(fin.length, 1); assert.equal(fin[0].text, '打包好了');
  r.close(0);
  assert.equal(got.filter(e => e.type === 'finished').length, 1, '进程退出不再报第二次');
});

test('后台命令没等到下一段进程就退出了：用最后那次结果交付', () => {
  const got = [], r = relay(e => got.push(e), 0);
  r.line({ type: 'system', subtype: 'background_tasks_changed', tasks: [{ description: 'x' }] });
  r.line({ type: 'result', subtype: 'success', is_error: false, result: '先这样', duration_ms: 1 });
  r.close(0);
  const fin = got.filter(e => e.type === 'finished');
  assert.equal(fin.length, 1); assert.equal(fin[0].text, '先这样'); assert.equal(fin[0].ok, true);
});

test('公式排成 SVG：尺寸换成像素，写错的退回原文', async () => {
  const { math } = await import('../math.js');
  const r = await math(String.raw`\frac{a}{b} + \begin{pmatrix} 1 & 2 \ 3 & 4 \end{pmatrix}`, true);
  assert.ok(r.ok, r.error); assert.ok(r.w > 40 && r.h > 20 && r.down > 0); assert.match(r.svg, /^<svg[^>]*width="[\d.]+"/); assert.ok(!r.svg.includes('currentColor') && !r.svg.includes('ex"'));
  const bad = await math(String.raw`\frac{a}{`, false);
  assert.equal(bad.ok, false);
});

test('给同事带话：在忙的记下来，做完接着看；有空的马上看；下班的、没有这个人的说清楚', async () => {
  const jobs = {}; const o = mk((j, e) => { const id = [...o.staff.values()].find(s => path.basename(j.cwd) === s.id)?.id; jobs[id] = { j, e }; return hang(); });
  o.pause = 0; const said = []; o.on('message', m => m.type === 'problem' && said.push(m.text));
  o.hire({ department: 'd', name: '乙', desk: D }); const L = [...o.staff.values()].find(s => s.name === '乙');
  o.assign('a', '先干活'); o.assign(L.id, '帮我跟甲说一声'); jobs.L = jobs[L.id];
  const call = jobs.L.j.call, a = o.staff.get('a');
  assert.match(await call('note', { name: a.name, text: '老板发现输入框会被挤掉' }), /正在忙.*记下了/);
  assert.equal(a.next.length, 1); assert.match(a.next[0], /替老板带话[\s\S]*输入框/); assert.ok(said.some(t => /带了话/.test(t)));
  jobs.a.e({ type: 'finished', ok: true, text: '好' }); for (let i = 0; i < 100 && a.status !== 'working'; i++) await new Promise(r => setTimeout(r, 20));
  assert.equal(a.status, 'working'); assert.match(a.task, /输入框/);
  assert.match(await call('note', { name: '没这个人', text: 'x' }), /没有叫/);
  await assert.rejects(call('note', { name: a.name, text: ' ' }), /空/);
});

test('做完了以后静一会儿才算交付；中间又有动静就接着等', async () => {
  const got = [], r = relay(e => got.push(e), 40), fin = () => got.filter(e => e.type === 'finished');
  r.line({ type: 'result', subtype: 'success', is_error: false, result: '第一段', duration_ms: 1 });
  assert.equal(fin().length, 0); await new Promise(x => setTimeout(x, 20));
  r.line({ type: 'system', subtype: 'init' }); r.line({ type: 'result', subtype: 'success', is_error: false, result: '第二段', duration_ms: 1 });
  await new Promise(x => setTimeout(x, 30)); assert.equal(fin().length, 0, '又说了一段，从头再等');
  await new Promise(x => setTimeout(x, 30)); assert.equal(fin().length, 1); assert.equal(fin()[0].text, '第二段');
  r.close(0); assert.equal(fin().length, 1);
});

test('和员工说话时带文件：复制进 ta 的附件文件夹，重名的另起名字；粘贴的图片也行；读不到、太大的说一声', () => {
  const o = mk(hang), src = tmp(), a = path.join(src, 'notes.md'); fs.writeFileSync(a, '# 笔记');
  const said = []; o.on('message', m => m.type === 'problem' && said.push(m.text));
  const t1 = o.attach('a', [{ path: a }, { name: '粘贴的图片.png', data: Buffer.from('PNGDATA').toString('base64') }, { path: path.join(src, '没有.txt') }]);
  const dir = path.join(o.workspace, 'a', '附件');
  assert.equal(fs.readFileSync(path.join(dir, 'notes.md'), 'utf8'), '# 笔记'); assert.equal(fs.readFileSync(path.join(dir, '粘贴的图片.png'), 'utf8'), 'PNGDATA');
  assert.match(t1, /附件[\s\S]*notes\.md[\s\S]*粘贴的图片\.png/); assert.ok(!t1.includes('没有.txt')); assert.match(said[0], /没带上：没有\.txt/);
  const t2 = o.attach('a', [{ path: a }, { name: '../../坏:名字.png', data: 'AA==' }]);
  assert.ok(fs.existsSync(path.join(dir, 'notes (2).md'))); assert.ok(t2.includes('notes (2).md')); assert.ok(fs.readdirSync(dir).some(f => f.startsWith('_') || f.includes('坏_名字')) && !fs.existsSync(path.join(o.workspace, '坏')));
  assert.equal(o.attach('a', []), '');
});

test('附件文件夹里的东西不算员工做的成果', () => {
  const d = tmp(); fs.mkdirSync(path.join(d, '附件')); fs.writeFileSync(path.join(d, '附件', 'a.png'), 'x'); fs.writeFileSync(path.join(d, 'b.png'), 'x');
  const got = works.scan(d, { deep: 3, keep: f => !!works.kindOf(f) }).map(w => path.basename(w.file));
  assert.deepEqual(got, ['b.png']);
});

test('额度记在名册里：下次开门先显示上次看到的，带上时间', () => {
  const stateFile = path.join(tmp(), 's.json'), more = { stateFile };
  const o = mk(hang, 'real', true, more); o.setBudget('d', { fiveHour: 0.41, sevenDay: 0.2 });
  const b = mk(hang, 'real', true, more).snapshot().budgets.d;
  assert.equal(b.fiveHour, 0.41); assert.equal(b.sevenDay, 0.2); assert.ok(Date.now() - b.at < 5000);
});

test('成果顺序：先 PDF，再图片，再其他；同一组按文件真正的修改时间，后来重新生成过的算新的', () => {
  const d = tmp(), put = (n, ago) => { const f = path.join(d, n); fs.writeFileSync(f, 'x'); const t = (Date.now() - ago * 1000) / 1000; fs.utimesSync(f, t, t); return f; };
  const old = put('a.pdf', 500), b = put('b.png', 400), c = put('c.md', 10), e = put('e.pdf', 100), f2 = put('f.png', 300);
  const list = works.merge([], [old, b, c, e, f2].map(f => works.make(f, '', { at: Date.now() - 900e3 })));
  assert.deepEqual(list.map(w => w.name), ['e.pdf', 'a.pdf', 'f.png', 'b.png', 'c.md']);
  const again = put('b.png', 1); const l2 = works.merge(list, []);
  assert.deepEqual(l2.map(w => w.name).slice(2, 4), ['b.png', 'f.png'], '重新生成的图排到图片组最前'); assert.ok(Date.now() - l2[2].at < 5000);
});

test('额度：新消息没带数字时留着以前的；用完了记下几点恢复，报错里看出用完了也记下', () => {
  const o = mk(hang); o.setBudget('d', { fiveHour: 0.4, sevenDay: 0.2, out: false });
  o.setBudget('d', { fiveHour: null, sevenDay: null, out: false }); assert.deepEqual([o.budgets.d.fiveHour, o.budgets.d.sevenDay], [0.4, 0.2], '没带数字不清掉');
  o.setBudget('d', { fiveHour: 1, out: true, until: 1798457247000 }); assert.deepEqual([o.budgets.d.out, o.budgets.d.until], [true, 1798457247000]);
  o.setBudget('d', { fiveHour: 0.1, out: false }); assert.deepEqual([o.budgets.d.out, o.budgets.d.until], [false, null], '恢复了');
  let emit; const p = mk((j, e) => { emit = e; return hang(); }); p.assign('a', '做'); emit({ type: 'finished', ok: false, text: "You've hit your usage limit. Try again at 1798457247" });
  assert.deepEqual([p.budgets.d.out, p.budgets.d.until], [true, 1798457247000]);
});
test('Claude 的额度消息：用完了的窗口和恢复时间', () => {
  const [b] = translate({ type: 'rate_limit_event', rate_limit_info: { status: 'rejected', resetsAt: 1798440600, unifiedWindows: { five_hour: { utilization: 1, resetsAt: 1798440600, status: 'rejected' }, seven_day: { utilization: 0.5, resetsAt: 1798790400 } } } });
  assert.deepEqual(b, { type: 'budget', fiveHour: 1, sevenDay: 0.5, out: true, until: 1798440600000 });
  assert.equal(translate({ type: 'rate_limit_event', rate_limit_info: { status: 'allowed', unifiedWindows: { five_hour: { utilization: 0.4 } } } })[0].out, false);
});

test('干活时说的话：能直接送进去的就送（模型下一步看到）；叫停时还没被看到的放回“接下来”，叫停后不自己接着干', async () => {
  let emit, heard = [], left = []; const o = mk((j, e) => { emit = e; return { stop() { e({ type: 'finished', ok: false, text: '停' }); }, say: async t => { heard.push(t); left.push(t); return true; }, left: () => left }; });
  o.pause = 0; const said = []; o.on('message', m => m.type === 'problem' && said.push(m.text));
  o.assign('a', '先做 A'); await o.tell('a', '顺便做 B');
  assert.deepEqual(heard, ['顺便做 B']); assert.match(said.at(-1), /听到了/); assert.equal(o.publicState(o.staff.get('a')).next, '', '送进去了，不用排');
  left = [];                                                                     // 模型已经看到了
  await o.tell('a', '还有 C'); o.stop('a'); await new Promise(r => setTimeout(r, 30));
  const a = o.staff.get('a'); assert.equal(a.status, 'error'); assert.deepEqual(a.next, ['还有 C'], '叫停时还没被看到的放回接下来'); assert.ok(!o.jobs.has('a'), '叫停后不自己接着干');
  o.assign('a', a.next.join('\n') + '\n再做 D'); assert.ok(o.jobs.has('a'));
});
test('会议室群发给正在忙的人：不插话，记进接下来，做完手上的接着做', async () => {
  let emit, heard = []; const o = mk((j, e) => { emit = e; return { stop() {}, say: async t => { heard.push(t); return true; } }; });
  o.pause = 0; o.assign('a', '先做 A'); o.later('a', '各自说说进度');
  assert.deepEqual(heard, [], '不插话'); assert.deepEqual(o.staff.get('a').next, ['各自说说进度']); assert.equal(o.publicState(o.staff.get('a')).next, '各自说说进度');
  emit({ type: 'finished', ok: true, text: '做完了' }); await new Promise(r => setTimeout(r, 30));
  assert.ok(o.jobs.has('a'), '做完手上的接着做'); assert.match(o.staff.get('a').task, /各自说说进度/);
});
test('Claude 的输入一行一条消息（干活时能接着送）', () => {
  const c = command({ model: 'haiku' }); assert.ok(c.includes('--input-format') && c[c.indexOf('--input-format') + 1] === 'stream-json');
});

test('想多深（effort）：招人时选、随时换、存得住；这一家没有的不行；不选就按模型自己的', () => {
  const jobs = [], stateFile = path.join(tmp(), 's.json'), dep = { id: 'd', name: '丁部', runtime: 'x', available: true, efforts: ['low', 'high'], models: [{ id: 'haiku', tier: 1, effort: 'medium' }] }, more = { stateFile, departments: [dep, { ...dep, id: 'n', efforts: undefined }] };
  const o = mk(j => { jobs.push(j); return hang(); }, 'real', true, more); o.assign('a', '做'); assert.equal(jobs[0].effort, 'medium', '没选：模型档位里写的');
  o.setEffort('a', 'high'); assert.throws(() => o.setEffort('a', 'ultra'), /没有这个深浅/); assert.equal(o.publicState(o.staff.get('a')).effort, 'high');
  const b = o.hire({ department: 'd', name: '乙', desk: D, effort: 'low' }), c = o.hire({ department: 'n', name: '丙', desk: { x: 5, z: 2, rot: 0 }, effort: 'low' }); assert.equal(c.effort, undefined);
  o.assign(b.id, '做'); assert.equal(jobs[1].effort, 'low'); assert.equal(mk(hang, 'real', true, more).staff.get('a').effort, 'high'); o.setEffort('a', ''); assert.equal(o.staff.get('a').effort, undefined);
  const args = command({ model: 'opus', effort: 'max' }); assert.equal(args[args.indexOf('--effort') + 1], 'max'); assert.ok(!command({ model: 'opus' }).includes('--effort'));
});

test('改名：只改游戏里的名字；重名不行；同事用旧名字带话照样找得到；新招的下一件活听到新名字；请回来的不把名字写成原对话的标题', async () => {
  const jobs = [], o = mk(j => { jobs.push(j); return hang(); }, 'real', true);
  const b = o.hire({ department: 'd', name: '乙', desk: { x: 5, z: 2, rot: 0 } });
  assert.throws(() => o.rename('a', ''), /空/); assert.throws(() => o.rename('a', '乙'), /已经有人/);
  const old = o.staff.get('a').name; o.rename('a', '  新名字\n'); const a = o.staff.get('a');
  assert.equal(a.name, '新名字'); assert.ok(a.aka.includes(old)); assert.equal(o.publicState(a).name, '新名字');
  o.assign('a', '做'); assert.match(jobs.at(-1).prompt, /改了名字，现在叫新名字/); assert.equal(jobs.at(-1).name, '新名字');
  o.assign(b.id, '再做'); assert.doesNotMatch(jobs.at(-1).prompt, /改了名字/);
});

test('请回来的对话不把小动物的名字写成原对话的标题；以前写了的，下次说话时用当初的标题改回去', async () => {
  const ws = tmp(), st = path.join(ws, 's.json'), jobs = [], cwd = tmp();
  fs.writeFileSync(st, JSON.stringify({ r: { name: '花卷', title: '', look: 'cat', department: 'c', model: 'haiku', cwd, sessionId: 'S', from: '原来的标题', desk: null, presence: 'away' }, q: { name: '豆包', look: 'cat', department: 'c', model: 'haiku', cwd, sessionId: 'Q', from: '另一段', presence: 'away' } }));
  const o = new Office({ employees: [], departments: [{ id: 'c', name: 'Claude', runtime: 'x', available: true }], adapters: { x: { run: j => { jobs.push(j); return hang(); } } }, workspace: ws, stateFile: st, looks: ['cat'], stations: [{ id: 'A', x: 0, z: 0, rot: 0 }, { id: 'B', x: 3, z: 0, rot: 0 }],
    histories: { x: { get: async id => ({ id, cwd, title: id === 'S' ? '花卷' : '另一段' }), recent: () => [] } } });
  await new Promise(r => setTimeout(r, 30));
  assert.equal(o.staff.get('r').retitle, true, '标题被改成了小动物的名字'); assert.equal(o.staff.get('q').retitle, undefined, '没被改过的不动');
  for (const id of ['r', 'q']) o.setPresence(id, 'here');
  o.assign('r', '做'); assert.equal(jobs.at(-1).name, '原来的标题', '用当初的标题改回去'); o.stop('r'); jobs.length = 0;
  o.jobs.delete('r'); o.assign('r', '再做'); assert.equal(jobs.at(-1).name, '', '改回去以后就不再带名字');
  o.assign('q', '做'); assert.equal(jobs.at(-1).name, '', '请回来的对话不带名字');
});

test('新人可以在指定的文件夹里干活：对话记在那个文件夹名下；有人设、带名字；改文件先问；不当成请回来的对话', () => {
  const jobs = [], dir = tmp(), o = mk(j => { jobs.push(j); return hang(); }, 'real', true);
  assert.throws(() => o.hire({ department: 'd', name: '丙', desk: { x: 5, z: 2, rot: 0 }, folder: path.join(dir, '没有') }), /没有这个文件夹/);
  const e = o.hire({ department: 'd', name: '丙', title: '编辑', desk: { x: 5, z: 2, rot: 0 }, folder: dir });
  assert.equal(e.cwd, path.resolve(dir)); assert.equal(o.publicState(e).dir, path.resolve(dir));
  o.assign(e.id, '做'); const j = jobs.at(-1);
  assert.equal(j.cwd, path.resolve(dir)); assert.equal(j.careful, true, '别人的文件夹：改文件先问'); assert.equal(j.name, '丙'); assert.match(j.persona, /名字叫丙/);
  assert.ok(!/直接在原来的/.test(o.publicState(e).link)); return assert.rejects(o.resync(e.id), /不是请回来的/);
});
