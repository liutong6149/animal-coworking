import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { randomUUID as uid } from 'node:crypto';
import * as claude from '../claude_sync.js';
import * as codex from '../codex_sync.js';
import { Office } from '../office.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-sync-'));
const none = async () => new Set();
/** 一段原对话和从它分出来的副本，都是假的 */
function pair({ end = '\n' } = {}) {
  const root = tmp(), bk = tmp(), dir = path.join(root, 'p'), A = uid(), B = uid(), fa = path.join(dir, `${A}.jsonl`), fb = path.join(dir, `${B}.jsonl`); fs.mkdirSync(dir);
  const msg = (type, parentUuid, sessionId, text, more = {}) => ({ type, uuid: uid(), parentUuid, sessionId, isSidechain: false, entrypoint: sessionId === A ? 'claude-vscode' : 'sdk-cli', cwd: 'E:\\x', message: { role: type, content: type === 'user' ? text : [{ type: 'text', text }] }, ...more });
  const u = msg('user', null, A, '记住 7'), a = msg('assistant', u.uuid, A, '记住了'), title = { type: 'ai-title', aiTitle: '数字', sessionId: A };
  const put = (f, rows, tail = '\n') => fs.writeFileSync(f, rows.map(r => JSON.stringify(r)).join('\n') + tail), add = (f, ...rows) => fs.appendFileSync(f, rows.map(r => JSON.stringify(r) + '\n').join(''));
  put(fa, [u, title, a, { type: 'mode', mode: 'default', sessionId: A }], end); put(fb, [{ ...u, sessionId: B }, { ...a, sessionId: B }]);
  const say = (f, id, p, text) => { const q = msg('user', p, id, text), r = msg('assistant', q.uuid, id, `${text}：好`); add(f, q, r, { type: 'last-prompt', lastPrompt: text, leafUuid: r.uuid, sessionId: id }); return r.uuid; };
  const go = (tail, more = {}) => claude.merge({ from: B, into: A, tail, backups: bk, root, open: none, ...more });
  return { root, bk, A, B, fa, fb, end: a.uuid, msg, add, say, go, rows: f => fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l)) };
}

test('Claude：新说的话接到原对话末尾，旧内容一字不动，编号和来源改成原来的，标题还在', async () => {
  for (const end of ['\n', '']) {
    const p = pair({ end }), before = fs.readFileSync(p.fa, 'utf8'), t = claude.tail(p.A, p.root); assert.equal(t, p.end);
    assert.equal((await p.go(t)).state, 'same'); const last = p.say(p.fb, p.B, p.end, '蓝色');
    const r = await p.go(t); assert.deepEqual([r.state, r.count, r.tail], ['synced', 1, last]);
    const now = fs.readFileSync(p.fa, 'utf8'), rows = p.rows(p.fa); assert.ok(now.startsWith(before)); assert.equal(fs.readFileSync(path.join(p.bk, `${p.A}.jsonl`), 'utf8'), before, '先留了备份');
    assert.ok(rows.every(m => m.sessionId === p.A) && rows.filter(m => m.uuid).every(m => m.entrypoint === 'claude-vscode')); assert.equal(rows.filter(m => m.uuid).length, 4);
    assert.equal(rows.findLast(m => m.type === 'ai-title').aiTitle, '数字'); assert.equal(rows.findLast(m => m.type === 'last-prompt').lastPrompt, '蓝色'); assert.equal(claude.tail(p.A, p.root), last);
    assert.equal((await p.go(last)).state, 'same', '再同步一次不会加两遍'); assert.equal(fs.readFileSync(p.fa, 'utf8'), now);
    p.say(p.fb, p.B, last, '第三句'); assert.equal((await p.go(last)).count, 1); assert.equal(p.rows(p.fa).filter(m => m.uuid).length, 6);
  }
});
test('Claude：不该动的时候一个字都不写', async () => {
  const quiet = async (name, state, change, more = {}) => {
    const p = pair(), t = p.end; p.say(p.fb, p.B, t, '蓝色'); change?.(p); const before = fs.readFileSync(p.fa);
    const r = await p.go(t, typeof more === 'function' ? more(p) : more); assert.equal(r.state, state, `${name} ${r.why ?? ''}`); assert.ok(before.equals(fs.readFileSync(p.fa)), name);
  };
  await quiet('原对话在别处往下说了', 'changed', p => p.say(p.fa, p.A, p.end, '别处'));
  await quiet('原对话正开着', 'open', null, p => ({ open: async () => new Set([p.A]) }));
  await quiet('副本还在跑', 'open', null, p => ({ open: async () => new Set([p.B]) }));
  await quiet('问不到有没有开着', 'unsure', null, { open: async () => null });
  await quiet('不认识的记录', 'strange', p => p.add(p.fb, p.msg('robot', p.end, p.B, 'x')));
  await quiet('接不上', 'strange', p => p.add(p.fb, p.msg('user', uid(), p.B, 'x')));
  await quiet('编号对不上', 'strange', p => p.add(p.fb, p.msg('user', p.end, uid(), 'x')));
  await quiet('副本里有坏行', 'strange', p => fs.appendFileSync(p.fb, '坏{\n{}\n'));
  await quiet('原对话最后半行', 'strange', p => fs.appendFileSync(p.fa, '{"type":"us'));
  await quiet('找不到分开的地方', 'strange', p => { const rows = p.rows(p.fa).filter(m => m.uuid !== p.end); fs.writeFileSync(p.fa, rows.map(r => JSON.stringify(r) + '\n').join('')); });
  const p = pair(); p.say(p.fb, p.B, p.end, '蓝色'); const r = await p.go(p.end, { open: async () => { p.say(p.fa, p.A, p.end, '刚写的'); return new Set(); } }); assert.equal(r.state, 'open', '最后一刻有人写了，也不动'); assert.equal(p.rows(p.fa).filter(m => m.uuid).length, 4);
  const q = pair(); q.say(q.fa, q.A, q.end, '别处'); assert.equal((await q.go(q.end)).state, 'behind', '只有原对话往下说了'); fs.rmSync(q.fa); assert.equal((await q.go(q.end)).state, 'gone');
});
test('Claude：整理过记忆的、带帮手的、很长的对话也接得上', async () => {
  const p = pair(), c = p.msg('system', null, p.B, '', { subtype: 'compact_boundary', logicalParentUuid: p.end }), s = p.msg('user', c.uuid, p.B, '前情提要', { isMeta: true }), side = p.msg('user', null, p.B, '帮手', { isSidechain: true });
  p.add(p.fb, c, side, s); const last = p.say(p.fb, p.B, s.uuid, '接着说'); const r = await p.go(p.end); assert.deepEqual([r.state, r.count], ['synced', 1]); assert.ok(!p.rows(p.fa).some(m => m.isSidechain)); assert.equal(claude.tail(p.A, p.root), last);
  p.add(p.fa, ...Array.from({ length: 9 }, () => ({ type: 'cost-state', pad: 'x'.repeat(200000), sessionId: p.A }))); assert.equal(claude.tail(p.A, p.root), last, '最后一条离末尾很远也找得到');
});

/** 假的 Codex：两段对话，各有几轮 */
function link({ busy = false, moved = false, fail = '' } = {}) {
  const turn = (id, me, it) => ({ id, status: 'completed', items: [{ type: 'userMessage', content: [{ type: 'text', text: me }] }, { type: 'agentMessage', text: it }, { type: 'fileChange', status: 'completed', changes: [{ path: 'E:\\x\\a.txt' }] }] });
  const T = { A: [turn('a1', '7', '好')], B: [turn('b1', '7', '好'), turn('b2', '蓝色', '记住了'), turn('b3', '三', '也好')] }, sent = []; if (moved) T.A.push(turn('a2', '别处', '好'));
  const call = async (m, p) => {
    sent.push([m, p]);
    if (m === 'thread/turns/list') { const l = [...T[p.threadId]].reverse(), at = Number(p.cursor ?? 0); return { data: l.slice(at, at + Math.min(p.limit, 2)), nextCursor: at + 2 < l.length ? String(at + 2) : null }; }
    if (m === 'thread/resume' && busy) throw new Error('thread already has an active writer');
    if (m === fail) throw new Error('断了');
    if (m === 'thread/shellCommand') T[p.threadId].push({ id: 'a-echo', status: 'completed', items: [] });
    return {};
  };
  return { sent, T, using: f => f(call, async () => {}) };
}
test('Codex：新的几轮加进原对话的记忆，再留一行看得见的记录；开着或改过就不动', async () => {
  const job = { from: 'B', into: 'A', tail: 'a1', mine: 'b1', name: "花'卷; rm" }, l = link(), r = await codex.merge(job, l.using); assert.deepEqual(r, { state: 'synced', tail: 'a-echo', mine: 'b3', count: 2 });
  const { items } = l.sent.find(s => s[0] === 'thread/inject_items')[1]; assert.deepEqual(items.map(i => i.role), ['user', 'assistant', 'user', 'assistant']); assert.match(items[0].content[0].text, /另一个窗口[\s\S]*蓝色/); assert.match(items[1].content[0].text, /记住了[\s\S]*a\.txt/); assert.equal(items[2].content[0].text, '三');
  assert.equal(l.sent.find(s => s[0] === 'thread/shellCommand')[1].command, "echo '动物工友会：花卷rm带回了 2 轮对话，内容已经记下'", '名字里的符号不会进命令行');
  assert.equal((await codex.merge({ ...job, tail: r.tail, mine: r.mine }, l.using)).state, 'same');
  for (const [o, state] of [[{ busy: true }, 'open'], [{ moved: true }, 'changed']]) { const l = link(o); assert.equal((await codex.merge(job, l.using)).state, state); assert.ok(!l.sent.some(s => s[0] === 'thread/inject_items'), state); }
  assert.equal((await codex.merge({ ...job, mine: 'b3' }, link({ moved: true }).using)).state, 'behind'); assert.equal((await codex.merge({ ...job, mine: '没有' }, link().using)).state, 'strange');
  assert.equal((await codex.merge(job, link({ fail: 'thread/shellCommand' }).using)).state, 'synced', '没留下那一行也算做完，不会加两遍'); await assert.rejects(codex.merge(job, link({ fail: 'thread/inject_items' }).using), /断了/);
  assert.ok(codex.words(Array.from({ length: 30 }, (_, i) => ({ status: 'completed', items: [{ type: 'userMessage', content: [{ text: 'x'.repeat(50000) }] }] }))).reduce((n, i) => n + i.content[0].text.length, 0) < 130000, '太长的会截短');
});

test('公司：退出时把新话带回去；离职的也带；改过的只说一次；开着的下次再试；关掉开关就不带', async () => {
  const home = tmp(), state = path.join(home, 's.json'), cwd = tmp(); let answer = { state: 'synced', tail: 't2', count: 2 }; const asked = [], jobs = [];
  const sync = { tail: id => `end-${id}`, merge: async j => { asked.push(j); if (answer instanceof Error) throw answer; return answer; } };
  const mk = () => new Office({ employees: [], departments: [{ id: 'd', name: '丁', runtime: 'x', available: true }], adapters: { x: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() { emit({ type: 'finished', ok: false, text: '停' }); } }; } } }, workspace: home, stateFile: state, syncs: { x: sync }, histories: { x: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] } } });
  let o = mk(); const said = []; o.on('message', m => said.push(m)); const D = i => ({ x: i, z: 0, rot: 0 }), run = (e, id) => { o.assign(e.id, '做'); jobs.at(-1).emit({ type: 'session', sessionId: id }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' }); };
  const e = o.hire({ department: 'd', name: '花卷', resume: 'A', desk: D(1) }), link = () => o.publicState(o.staff.get(e.id)).link; assert.equal(link(), ''); assert.deepEqual(await o.syncBack(), [], '还没开始做，没什么可带');
  run(e, 'B'); assert.equal(link(), '', '平常不解释'); assert.ok(!('origin' in o.publicState(e))); assert.ok(o.copies().has('B'));
  o.setSync(false); assert.equal(link(), ''); assert.deepEqual(await o.goodbye(), []); assert.equal(asked.length, 0); o = mk(); assert.equal(o.snapshot().sync, false, '开关记得住'); o.setSync(true);
  assert.deepEqual(await o.goodbye(), ['花卷的 2 轮新对话接回了“对话A”']); assert.deepEqual({ ...asked[0], backups: 0 }, { from: 'B', into: 'A', tail: 'end-A', mine: 'end-A', name: '花卷', backups: 0 }); assert.equal(link(), '');
  o = mk(); assert.equal(o.takeNews().length, 1, '下次开门说一次'); assert.equal(o.takeNews().length, 0); assert.equal(mk().news.length, 0);
  answer = { state: 'same' }; assert.deepEqual(await o.syncBack(), []); assert.equal(asked.at(-1).tail, 't2'); assert.equal(link(), '');
  answer = { state: 'open' }; run(o.staff.get(e.id), 'B'); assert.equal(link(), ''); assert.match((await o.syncBack())[0], /正开着/); assert.deepEqual(await o.syncBack(), [], '同样的话不重复说'); assert.match(link(), /正开着/);
  answer = new Error('没连上'); assert.match((await o.syncBack())[0], /没连上/); assert.match(link(), /没连上/);
  answer = { state: 'behind' }; assert.match((await o.syncBack())[0], /接着最新的做/); assert.deepEqual([o.staff.get(e.id).sessionId, o.staff.get(e.id).fork, link()], ['A', true, '']); assert.ok(o.copies().has('B')); o.assign(e.id, '再来'); assert.equal(jobs.at(-1).j.fork, true);
  // 正在忙的先停下再带；离职的人也带
  jobs.at(-1).emit({ type: 'session', sessionId: 'B2', tail: 'x9', mine: 'm9' }); assert.deepEqual(await o.syncBack(), [], '忙着的不动'); answer = { state: 'synced', tail: 't3', mine: 'm10', count: 1 }; assert.equal((await o.goodbye()).length, 1); assert.deepEqual([asked.at(-1).tail, asked.at(-1).mine], ['x9', 'm9']);
  run(o.staff.get(e.id), 'B2'); o.fire(e.id); o = mk(); assert.equal(o.owed.length, 1); assert.ok(o.copies().has('B2')); assert.match((await o.syncBack())[0], /花卷/); assert.equal(asked.at(-1).tail, 't3'); assert.equal(o.owed.length, 0); assert.ok(mk().copies().has('B2'));
  // 两边都改过：说一次，以后不再碰，副本留在历史列表里
  const f = o.hire({ department: 'd', name: '椰果', resume: 'C', desk: D(2) }); run(f, 'C2'); answer = { state: 'changed' }; assert.match((await o.syncBack())[0], /没有动它/); const n = asked.length; run(f, 'C2'); assert.deepEqual(await o.syncBack(), []); assert.equal(asked.length, n); assert.match(o.publicState(f).link, /各留一份/); assert.ok(!o.copies().has('C2')); o.fire(f.id); assert.equal(o.owed.length, 0);
  // 到点就不再开始新的
  const g = o.hire({ department: 'd', name: '泡芙', resume: 'E', desk: D(3) }); run(g, 'E2'); assert.deepEqual(await o.goodbye(-1), []); assert.equal(asked.length, n);
});

test('公司：Claude 请回来的对话直接在原对话里说，不用接回；那边正开着就另开分支；以前留下的副本接回去以后换回原对话', async () => {
  const home = tmp(), cwd = tmp(); const asked = [], jobs = [], open = new Set(['zz']);
  const sync = { tail: id => `end-${id}`, merge: async j => { asked.push(j); return { state: 'synced', tail: 't2', count: 1 }; }, running: async () => open };
  const o = new Office({ employees: [], departments: [{ id: 'c', name: 'Claude', runtime: 'claude_code', available: true }], adapters: { claude_code: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: home, stateFile: path.join(home, 's.json'), syncs: { claude_code: sync }, histories: { claude_code: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] } } });
  const said = []; o.on('message', m => (m.type === 'news' || m.type === 'problem') && said.push(...(m.lines ?? [m.text])));
  const e = o.hire({ department: 'c', name: '花卷', resume: 'A', desk: { x: 1, z: 0, rot: 0 } }), link = () => o.publicState(o.staff.get(e.id)).link;
  assert.equal(link(), '');
  o.assign(e.id, '做'); const j = jobs.at(-1).j; assert.deepEqual([j.sessionId, j.fork], ['A', false], '不分副本'); assert.equal(await j.busy(), open, '开工前先问原对话是不是正开着');
  jobs.at(-1).emit({ type: 'session', sessionId: 'A' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' });
  await new Promise(r => setTimeout(r, 650)); assert.equal(asked.length, 0, '直接写在原对话里，不用接'); assert.equal(e.origin, undefined); assert.deepEqual(await o.syncBack(), []);
  o.assign(e.id, '再来'); jobs.at(-1).emit({ type: 'forked' }); jobs.at(-1).emit({ type: 'session', sessionId: 'A9' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' });
  assert.equal(e.branch, true); assert.equal(link(), ''); assert.ok(said.some(t => /别处.*开着/.test(t)), '那边正开着：另开分支，并说一声');
  const f = o.hire({ department: 'c', name: '豆包', resume: 'C', desk: { x: 2, z: 0, rot: 0 } }); Object.assign(f, { sessionId: 'COPY', fork: false, origin: { id: 'C', tail: 'end-C' } });      // 旧版留下的副本
  assert.deepEqual(await o.syncBack(), ['豆包的 1 轮新对话接回了“对话C”']); assert.deepEqual([f.sessionId, f.fork, f.origin], ['C', false, undefined], '接回去以后换回原对话'); assert.ok(o.copies().has('COPY'), '副本不再出现在以前的对话里');
  o.syncOn = false; const g = o.hire({ department: 'c', name: '年糕', resume: 'D', desk: { x: 3, z: 0, rot: 0 } }); assert.deepEqual([g.fork, g.branch], [true, true], '关了“接回原对话”：另开分支，原对话不动');
});

test('Claude：员工自己的对话改成普通来源，VS Code 列表看得见；只改来源，别的一字不动', () => {
  const root = tmp(), dir = path.join(root, 'p'), id = uid(), f = path.join(dir, `${id}.jsonl`); fs.mkdirSync(dir);
  const rows = [{ type: 'custom-title', customTitle: '荔枝', sessionId: id }, { type: 'user', uuid: 'u1', entrypoint: 'sdk-cli', sessionId: id, message: { content: '你好 "entrypoint" 这几个字不算' } }, { type: 'assistant', uuid: 'a1', parentUuid: 'u1', entrypoint: 'sdk-cli', sessionId: id }];
  fs.writeFileSync(f, rows.map(r => JSON.stringify(r)).join('\n') + '\n');
  assert.equal(claude.visible(id, root), true);
  const now = fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l));
  assert.deepEqual(now.map(r => r.entrypoint), [undefined, 'cli', 'cli']); assert.deepEqual(now.map(({ entrypoint, ...r }) => r), rows.map(({ entrypoint, ...r }) => r));
  assert.equal(claude.visible(id, root), false, '改过的不再改'); assert.ok(!fs.existsSync(`${f}.office-tmp`));
});

test('Claude：直接在原对话里说以后，游戏写的几行来源改回原对话的（VS Code 列表不藏）；那边正开着就不动', async () => {
  const root = tmp(), dir = path.join(root, 'p'), id = uid(), f = path.join(dir, `${id}.jsonl`); fs.mkdirSync(dir);
  const rows = [{ type: 'user', uuid: 'u1', entrypoint: 'claude-vscode', sessionId: id }, { type: 'user', uuid: 'u2', entrypoint: 'sdk-cli', sessionId: id }, { type: 'assistant', uuid: 'a2', entrypoint: 'sdk-cli', sessionId: id }];
  fs.writeFileSync(f, rows.map(r => JSON.stringify(r)).join('\n') + '\n');
  assert.equal(await claude.tidy(id, root, async () => new Set([id])), false, '开着：不动'); assert.ok(fs.readFileSync(f, 'utf8').includes('sdk-cli'));
  assert.equal(await claude.tidy(id, root, async () => null), false, '问不到开没开：也不动');
  assert.equal(await claude.tidy(id, root, async () => new Set()), true);
  assert.deepEqual(fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l).entrypoint), ['claude-vscode', 'claude-vscode', 'claude-vscode']);
});
test('同步原对话按钮：还没开口的重新读一遍；原对话往下说了就换成从最新的接着；一样的说一样；在忙、不是请回来的不行', async () => {
  const home = tmp(), cwd = tmp(); let answer = { state: 'same' }; const asked = [], jobs = []; let reads = 0;
  const sync = { tail: id => `end-${id}`, merge: async j => { asked.push(j); return answer; } };
  const o = new Office({ employees: [], departments: [{ id: 'c', name: 'Claude', runtime: 'claude_code', available: true }], adapters: { claude_code: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: home, stateFile: path.join(home, 's.json'), syncs: { claude_code: sync },
    histories: { claude_code: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [{ t: 1, kind: 'text', label: '原对话里的话', detail: '' }], works: async () => { reads++; return []; } } } });
  const e = o.hire({ department: 'c', name: '花卷', resume: 'A', desk: { x: 1, z: 0, rot: 0 } }), n = o.hire({ department: 'c', name: '新人', desk: { x: 3, z: 0, rot: 0 } });
  await new Promise(r => setTimeout(r, 20)); const r0 = reads;
  assert.match(await o.resync(e.id), /重新读了一遍/); assert.equal(reads, r0 + 1); assert.equal(asked.length, 0, '还没开口，不用接');
  await assert.rejects(o.resync(n.id), /不是请回来的/);
  o.assign(e.id, '做'); jobs.at(-1).emit({ type: 'session', sessionId: 'A' }); await assert.rejects(o.resync(e.id), /在忙/);
  jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' }); await new Promise(r => setTimeout(r, 700)); const k = asked.length;
  assert.match(await o.resync(e.id), /重新读了一遍/); assert.equal(asked.length, k, '直接在原对话里说的：不用接，重读一遍就行');
  Object.assign(e, { sessionId: 'B', origin: { id: 'A', tail: 'end-A' } });      // 旧版留下的副本
  answer = { state: 'behind' }; const r1 = reads; assert.match(await o.resync(e.id), /接着最新的做/); assert.deepEqual([o.staff.get(e.id).sessionId, o.staff.get(e.id).fork, o.staff.get(e.id).origin], ['A', false, undefined]); assert.equal(reads, r1 + 1, '换过来后把记录和做过的东西重读一遍');
});

test('Codex：以前分出来的副本，新内容接回去以后换回原对话，副本归档；以后直接在原对话里说', async () => {
  const home = tmp(), cwd = tmp(); const archived = [], jobs = []; let answer = { state: 'synced', tail: 'T2', mine: 'm2', count: 1 };
  const sync = { merge: async () => answer, archive: async id => { archived.push(id); } };
  const o = new Office({ employees: [], departments: [{ id: 'g', name: 'Codex', runtime: 'codex', available: true }], adapters: { codex: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: home, stateFile: path.join(home, 's.json'), syncs: { codex: sync }, histories: { codex: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] } } });
  const e = o.hire({ department: 'g', name: '豆包', resume: 'ORIG', desk: { x: 1, z: 0, rot: 0 } });
  Object.assign(e, { sessionId: 'COPY', fork: false, origin: { id: 'ORIG', tail: 'T1' } });        // 旧版留下的副本
  assert.deepEqual(await o.syncBack(), ['豆包的 1 轮新对话接回了“对话ORIG”']);
  assert.deepEqual([e.sessionId, e.fork, e.origin, archived], ['ORIG', false, undefined, ['COPY']]); assert.ok(o.copies().has('COPY'), '副本不再出现在以前的对话里');
  o.assign(e.id, '接着做'); assert.deepEqual([jobs.at(-1).j.sessionId, jobs.at(-1).j.fork], ['ORIG', false]);
  jobs.at(-1).emit({ type: 'session', sessionId: 'ORIG' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' });
  assert.equal(e.origin, undefined); assert.deepEqual(await o.syncBack(), [], '直接写在原对话里，不用再接');
  const f = o.hire({ department: 'g', name: '椰果', resume: 'B', desk: { x: 2, z: 0, rot: 0 } }); Object.assign(f, { sessionId: 'COPY2', fork: false, origin: { id: 'B', tail: 'x' } });
  answer = { state: 'changed' }; await o.syncBack(); assert.equal(f.sessionId, 'COPY2', '两边都改过：副本留着，不换'); assert.ok(!archived.includes('COPY2'));
});

test('Codex：最后一轮还挂着“在做”（比如额度用完被打断）：前面做完的先接回去，只剩这一轮时才算占着', async () => {
  const l = link(); l.T.B.push({ id: 'b4', status: 'inProgress', items: [{ type: 'userMessage', content: [{ type: 'text', text: '没做完' }] }] });
  const r = await codex.merge({ from: 'B', into: 'A', tail: 'a1', mine: 'b1', name: '花卷' }, l.using);
  assert.equal(r.state, 'synced'); assert.equal(r.mine, 'b3', '接到最后一轮做完的'); assert.equal(r.count, 2);
  const l2 = link(); l2.T.B.push({ id: 'b4', status: 'inProgress', items: [] });
  assert.equal((await codex.merge({ from: 'B', into: 'A', tail: 'a1', mine: 'b3', name: '花卷' }, l2.using)).state, 'open', '只剩没做完的一轮');
});

test('已经有员工的对话：列表里标出来；再请一位就是另一条分支，各说各的，不接回原对话', async () => {
  const home = tmp(), cwd = tmp(); const jobs = [], asked = [];
  const sync = { tail: id => `end-${id}`, merge: async j => { asked.push(j); return { state: 'synced', tail: 't2', count: 1 }; } };
  const o = new Office({ employees: [], departments: [{ id: 'c', name: 'Claude', runtime: 'claude_code', available: true }, { id: 'g', name: 'Codex', runtime: 'codex', available: true }], adapters: { claude_code: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } }, codex: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: home, stateFile: path.join(home, 's.json'), syncs: { claude_code: sync, codex: sync },
    histories: { claude_code: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] }, codex: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] } } });
  assert.deepEqual(o.takenBy('A'), []);
  const a = o.hire({ department: 'c', name: '花卷', resume: 'A', desk: { x: 1, z: 0, rot: 0 } }); assert.deepEqual(o.takenBy('A'), ['花卷'], '还没开口也算');
  o.assign(a.id, '做'); assert.equal(jobs.at(-1).j.fork, false, 'Claude 第一位也直接在原对话里'); jobs.at(-1).emit({ type: 'session', sessionId: 'A' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' }); assert.deepEqual(o.takenBy('A'), ['花卷'], '在原对话里说着也算');
  const b = o.hire({ department: 'c', name: '豆包', resume: 'A', desk: { x: 2, z: 0, rot: 0 } }); assert.equal(b.branch, true); assert.deepEqual(o.takenBy('A'), ['花卷'], '分支不算占着');
  o.assign(b.id, '另一个方向'); assert.equal(jobs.at(-1).j.fork, true); assert.equal(b.origin, undefined, '分支不记原对话，不接回去');
  jobs.at(-1).emit({ type: 'session', sessionId: 'A3' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' }); assert.equal(o.publicState(b).link, ''); assert.ok(o.copies().has('A3'), '分支的副本不出现在以前的对话里');
  await assert.rejects(o.resync(b.id), /分支/);
  const g1 = o.hire({ department: 'g', name: '椰果', resume: 'X', desk: { x: 3, z: 0, rot: 0 } }); o.assign(g1.id, '做'); assert.equal(jobs.at(-1).j.fork, false, 'Codex 第一位直接在原对话里');
  jobs.at(-1).emit({ type: 'session', sessionId: 'X' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' }); assert.deepEqual(o.takenBy('X'), ['椰果']);
  const g2 = o.hire({ department: 'g', name: '芋圆', resume: 'X', desk: { x: 4, z: 0, rot: 0 } }); o.assign(g2.id, '做'); assert.equal(jobs.at(-1).j.fork, true, 'Codex 第二位：另开一条分支，不和第一位写同一段');
});

test('走了的员工留下没接回去的副本：再请这段对话，从副本接着（有最新内容），列表里标出来', async () => {
  const home = tmp(), cwd = tmp(); const jobs = [], merged = []; let answer = { state: 'open' };
  const sync = { merge: async j => { merged.push(j); return answer; }, archive: async () => {} };
  const mk = () => new Office({ employees: [], departments: [{ id: 'g', name: 'Codex', runtime: 'codex', available: true }], adapters: { codex: { run: (j, emit) => { jobs.push({ j, emit }); return { stop() {} }; } } }, workspace: home, stateFile: path.join(home, 's.json'), syncs: { codex: sync }, histories: { codex: { get: id => ({ id, cwd, title: `对话${id}` }), recent: () => [] } } });
  let o = mk(); const e = o.hire({ department: 'g', name: '旧人', resume: 'ORIG', desk: { x: 1, z: 0, rot: 0 } });
  Object.assign(e, { sessionId: 'COPY', fork: false, origin: { id: 'ORIG', tail: 'T1' } });            // 在副本里说过话
  o.fire(e.id); await o.syncBack(); assert.equal(o.owed.length, 1, '原对话被占着：副本留着等接回去'); assert.ok(o.copies().has('COPY'));
  o = mk(); assert.equal(!!o.newerCopy('ORIG'), true, '列表里能标出“游戏里有新内容”');
  const f = o.hire({ department: 'g', name: '新人', resume: 'ORIG', desk: { x: 2, z: 0, rot: 0 } });
  assert.deepEqual([f.sessionId, f.fork, f.origin.id, f.origin.tail], ['COPY', false, 'ORIG', 'T1'], '从副本接着'); assert.equal(o.owed.length, 0); assert.deepEqual(o.takenBy('ORIG'), ['新人']);
  o.assign(f.id, '接着做'); assert.deepEqual([jobs.at(-1).j.sessionId, jobs.at(-1).j.fork], ['COPY', false]);
  answer = { state: 'synced', tail: 'T2', mine: 'm', count: 3 }; jobs.at(-1).emit({ type: 'session', sessionId: 'COPY' }); jobs.at(-1).emit({ type: 'finished', ok: true, text: '好' });
  assert.match((await o.syncBack())[0], /接回了/); assert.deepEqual([f.sessionId, f.origin], ['ORIG', undefined], '接回去以后换回原对话');
});
