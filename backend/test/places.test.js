// 远程电脑上的对话。那边跑的 sh 是真的（用本机的 sh 代替登录过去），文件都是假的
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { randomUUID as uid } from 'node:crypto';
import { Places, detect, unpack } from '../places.js';
import { allowed, describe, risky, there } from '../permits.js';
import { explain, known, okHost, parse, run as ssh } from '../far.js';
import { far, msg, noSh, tmp } from '../fake/far_home.js';

test('主机名只收普通的名字：不会被当成 ssh 的选项或别的命令', async () => {
  for (const h of ['my-server', 'me@192.168.1.5', 'a.b.example.com', 'node_1']) assert.ok(okHost(h), h);
  for (const h of ['-oProxyCommand=calc', '', ' x', 'a b', 'a;ls', 'a$(ls)', 'me@-x', 'a\nb', '../x', null, 'x'.repeat(300)]) assert.ok(!okHost(h), String(h));
  await assert.rejects(ssh({ host: '-oProxyCommand=calc' }, 'true'), /地址不对/);
});
test('加一台时填的东西：带不带 ssh 都行；端口、密钥文件不对就说清楚', () => {
  const k = path.join(tmp(), 'id_test'); fs.writeFileSync(k, 'x');
  assert.deepEqual(parse({ host: 'ssh me@10.0.0.2', port: ' 22 ', key: `"${k}"` }), { name: 'me@10.0.0.2', host: 'me@10.0.0.2', port: 22, key: k });
  for (const [m, why] of [[{ host: 'x', port: '99999' }, /端口/], [{ host: 'x', port: '-1' }, /端口/], [{ host: 'x', key: 'id_rsa' }, /密钥/], [{ host: 'x', key: k + '不在' }, /密钥/], [{ host: 'x -p 22' }, /地址/], [{}, /地址/]]) assert.throws(() => parse(m), why, JSON.stringify(m));
  fs.writeFileSync(k + '.pub', 'x'); assert.throws(() => parse({ host: 'x', key: k + '.pub' }), /私钥/);
});
test('登录不上时说人话', () => {
  assert.match(explain('ssh: Could not resolve hostname x: Name or service not known'), /VPN/); assert.match(explain('me@x: Permission denied (publickey).'), /免密登录/);
  assert.match(explain('Host key verification failed.'), /终端里连一次/); assert.match(explain('ssh: connect to host x port 22: Connection timed out'), /连不上/); assert.match(explain('** 欢迎\nsomething odd'), /something odd/);
});
test('列出那边的对话：标题、文件夹、模型；没变过的不再取；只读不写', { skip: noSh }, async () => {
  const f = far(), a = uid(), b = uid(), big = uid(), r = new Places(path.join(tmp(), 'remotes.json'), { run: f.run });
  f.put(a, [msg('user', '改一下配色'), msg('assistant', '好的'), JSON.stringify({ type: 'ai-title', aiTitle: '网页配色' })], 1.70e9);
  f.put(b, [msg('user', '带"引号"和 $(rm x) 的第一句'), msg('assistant', '好')], 1.71e9);
  f.put(big, [msg('user', '很长的一段'), msg('assistant', '字'.repeat(300000)), msg('assistant', '最后一句')], 1.72e9);      // 中间那行比头尾两段加起来还长
  fs.writeFileSync(path.join(f.dir, 'notes.jsonl'), '{}'); fs.mkdirSync(path.join(f.dir, a, 'subagents'), { recursive: true }); fs.writeFileSync(path.join(f.dir, a, 'subagents', 'agent-1.jsonl'), msg('user', '帮手的'));
  fs.writeFileSync(path.join(f.home, 'open.json'), JSON.stringify([{ sessionId: b, status: 'idle' }]));
  const before = fs.readdirSync(f.home, { recursive: true }).sort();
  r.add({ host: 'my-server' }); await r.refresh('my-server'); assert.deepEqual(r.items().map(i => [i.title, i.host, i.folder, i.model]), [['很长的一段', 'my-server', 'proj', 'opus'], ['带"引号"和 $(rm x) 的第一句', 'my-server', 'proj', 'opus'], ['网页配色', 'my-server', 'proj', 'opus']]);
  assert.deepEqual(r.items().map(i => i.open), [false, true, false], '那边正开着的'); assert.equal(r.items()[2].tokens, 20005); assert.equal(f.ran.length, 2);
  await r.refresh('my-server'); assert.equal(f.ran.length, 2, '刚看过不再连'); await r.refresh('my-server', true); assert.equal(f.ran.length, 3, '都没变：只列一遍，不再取内容');
  f.put(a, [msg('user', '改一下配色'), JSON.stringify({ type: 'custom-title', customTitle: '新名字' })], 1.73e9); await r.refresh('my-server', true); assert.equal(r.items()[0].title, '新名字'); assert.ok(!f.ran.at(-1).includes(b), '只取变了的那段');
  const l = await r.log('my-server', big); assert.deepEqual(l.log.map(x => x.label.slice(0, 5)), ['很长的一段', '字字字字字', '最后一句']); assert.deepEqual(await r.log('my-server', big, l.size), { same: true });
  assert.deepEqual((await r.log('my-server', b)).log.map(x => [x.kind, x.label]), [['task', '带"引号"和 $(rm x) 的第一句'], ['text', '好']]);
  await assert.rejects(r.log('my-server', uid()), /没有这段/); await assert.rejects(r.log('my-server', '../../etc/passwd'), /没有这段/); await assert.rejects(r.log('other', b), /不在名单里/);
  assert.deepEqual(fs.readdirSync(f.home, { recursive: true }).sort(), before, '那边一个文件都没多');
});
test('连不上的不自己一直试，点刷新才再试；名单记得住，不看了就去掉', async () => {
  const file = path.join(tmp(), 'remotes.json'); let n = 0, bad = true; const run = async () => { n++; if (bad) throw new Error('连不上'); return Buffer.from('none\n'); }, r = new Places(file, { run });
  assert.throws(() => r.add({ host: 'a b' }), /地址不对/); r.add({ host: ' my-server ' }); r.add({ host: 'my-server' }); assert.deepEqual(r.hosts, [{ name: 'my-server', host: 'my-server' }]);
  await r.refresh('my-server'); assert.equal(r.status()[0].error, '连不上'); await r.refresh('my-server'); assert.equal(n, 1); bad = false; await r.refresh('my-server', true); assert.deepEqual([n, r.status()[0].error, r.status()[0].count], [2, '', 0]);
  const p = r.refresh('my-server', true), q = r.refresh('my-server', true); assert.equal(p, q, '正在看的时候不重复连'); await p;
  r.add({ host: 'me@10.0.0.2', port: '2222', name: '  机房  那台 ' }); assert.deepEqual(new Places(file, { run }).hosts, [{ name: 'my-server', host: 'my-server' }, { name: '机房 那台', host: 'me@10.0.0.2', port: 2222 }]);
  r.add({ host: 'me@10.0.0.3', name: '机房 那台' }); assert.deepEqual(r.hosts[1], { name: '机房 那台', host: 'me@10.0.0.3' }, '名字一样就是改它'); r.remove('机房 那台'); r.remove('my-server'); assert.deepEqual(new Places(file, { run }).hosts, []);
});
test('传到一半断了：认得出的留下，剩下的不硬猜', () => {
  const b = Buffer.from('F 3 0 3 ./a/x.jsonl\n{}\n\nF 99 0 99 ./a/y.jsonl\n{}'); assert.deepEqual([...unpack(b).keys()], ['./a/x.jsonl']); assert.equal(unpack(Buffer.from('乱七八糟')).size, 0);
});
test('ssh 设置里已有的名字：去掉通配符和重复的', () => {
  const f = path.join(tmp(), 'config'); fs.writeFileSync(f, 'Host my-server other\n  HostName 1.2.3.4\nHost *\nhost my-server\nHost a?b !c\n'); assert.deepEqual(known(f), ['my-server', 'other']); assert.deepEqual(known(f + 'x'), []);
});

test('那边的文件夹：填的、常见的几处；写法不对说清楚；引号不会被解释', { skip: noSh }, async () => {
  for (const [d, want] of [['/data/me/.claude/', '/data/me/.claude'], ['~/x/projects', '~/x'], ['', undefined], ['C:\\Users\\me\\.claude\\', 'C:\\Users\\me\\.claude'], ['D:\\', 'D:\\']]) assert.equal(parse({ host: 'x', dir: d }).dir, want);      // Windows 那边的也收（2026-12-29）
  for (const d of ['x/y', 'C:a', '$(rm x)', '/a\nb']) assert.throws(() => parse({ host: 'x', dir: d }), /完整/); assert.deepEqual(parse({ wsl: 'Ubuntu-24.04' }), { name: 'WSL Ubuntu-24.04', wsl: 'Ubuntu-24.04' }); assert.throws(() => parse({ wsl: '-x' }), /WSL/);
  const f = far(), id = uid(), odd = path.join(f.home, "it's $(x)", 'projects', '-home-me-proj'); fs.mkdirSync(odd, { recursive: true }); fs.writeFileSync(path.join(odd, `${id}.jsonl`), msg('user', '挪过位置的') + '\n' + msg('assistant', '好') + '\n');
  const r = new Places(path.join(tmp(), 'r.json'), { run: f.run }); r.add({ host: 'a', dir: "~/it's $(x)" }); r.add({ host: 'b', dir: '/没有/这里' });
  await Promise.all([r.refresh('a'), r.refresh('b')]); assert.deepEqual(r.items().map(i => [i.title, i.host, i.far, i.department]), [['挪过位置的', 'a', true, 'claude']]); assert.match(r.status()[1].error, /没有这个对话文件夹/); assert.match(r.status()[0].where, /it's \$\(x\)$/);
});
test('这台电脑上另一个文件夹：选到上下一层也认；文件夹没了的只能看；重名、重复、默认的说清楚', async () => {
  const d = tmp(), id = uid(), old = uid(), dir = path.join(d, '.claude', 'projects', 'x'); fs.mkdirSync(dir, { recursive: true }); fs.mkdirSync(path.join(d, '.codex', 'sessions'), { recursive: true });
  const row = (cwd, t) => [msg('user', t, { cwd }), msg('assistant', '好', { cwd })].join('\n') + '\n'; fs.writeFileSync(path.join(dir, `${id}.jsonl`), row(d, '还在的')); fs.writeFileSync(path.join(dir, `${old}.jsonl`), row('Q:\\没了\\的', '旧电脑的'));
  for (const x of [d, path.join(d, '.claude'), path.join(d, '.claude', 'projects')]) assert.deepEqual(detect(x), { kind: 'claude', folder: path.join(d, '.claude') }); assert.equal(detect(path.join(d, '.codex')).kind, 'codex'); assert.equal(detect(path.join(dir)), null);
  const r = new Places(path.join(d, 'r.json')); assert.throws(() => r.add({ folder: dir }), /没有找到对话/); assert.throws(() => r.add({ folder: 'x' }), /没有这个/); const to = r.add({ folder: d, name: '旧电脑' }); assert.throws(() => r.add({ folder: path.join(d, '.claude'), name: '又一个' }), /已经加过/);
  const l = (await import('../history.js')).list({ root: path.join(to.folder, 'projects'), keep: true }); assert.deepEqual(l.map(i => [i.title, !!i.gone]).sort(), [['旧电脑的', true], ['还在的', false]].sort()); const left = {}; assert.equal((await import('../history.js')).list({ root: path.join(to.folder, 'projects'), left }).length, 1); assert.equal(left.gone, 1);
  const g = await r.log('旧电脑', old); assert.deepEqual(g.log.map(x => x.label), ['旧电脑的', '好']); assert.deepEqual(await r.log('旧电脑', old, g.size), { same: true }); assert.equal((await r.info('旧电脑', id)).cwd, d);
  r.add({ host: 'my-server', name: '机房' }); r.add({ host: 'me@10.0.0.2', name: '新机房', was: '机房' }); assert.deepEqual(r.hosts.map(h => h.name), ['旧电脑', '新机房']); assert.throws(() => r.add({ host: 'x', name: '旧电脑', was: '新机房' }), /换个名字/); assert.deepEqual(new Places(path.join(d, 'r.json')).hosts, r.hosts);
  const home = tmp(); fs.mkdirSync(path.join(home, '.claude-work', 'projects'), { recursive: true }); fs.mkdirSync(path.join(home, '.claude-empty')); fs.mkdirSync(path.join(home, '.config', 'claude', 'projects'), { recursive: true });
  assert.deepEqual((await r.search(home, async () => ['Ubuntu'])).map(x => x.m), [{ folder: path.join(home, '.claude-work') }, { folder: path.join(home, '.config', 'claude') }, { wsl: 'Ubuntu' }]);
});
test('很长的旧对话：前面发过的文件也找得到，文档也算，代码只算明着发的', { skip: noSh }, async () => {
  const f = far(), id = uid(), r = new Places(path.join(tmp(), 'r.json'), { run: f.run }), cwd = '/home/me/proj', use = (name, input) => JSON.stringify({ type: 'assistant', uuid: uid(), cwd, timestamp: '2026-12-20T01:00:00Z', message: { content: [{ type: 'tool_use', id: uid(), name, input }] } });
  f.put(id, [msg('user', '开始'), use('SendUserFile', { files: ['/home/me/proj/RESULTS.md', '/home/me/proj/run.py'] }), use('Write', { file_path: '/home/me/proj/plot.py', content: 'x' }), msg('assistant', '字'.repeat(5000000)), msg('assistant', '完')]);
  r.add({ host: 'my-server' }); let asked = []; r.fetch = async (name, files) => { asked = files; return { got: [], big: [] }; };
  await r.old('my-server', id, cwd, tmp(), (await import('../works.js')).mentioned); assert.deepEqual(asked, ['/home/me/proj/RESULTS.md', '/home/me/proj/run.py', '/home/me/proj/plot.py']);
});
test('那边的旧对话：游戏写的几行来源改回原来的；那边正开着就不动', { skip: noSh }, async () => {
  const f = far(), id = uid(), r = new Places(path.join(tmp(), 'r.json'), { run: f.run });
  const file = f.put(id, [msg('user', '原来的', { entrypoint: 'claude-vscode' }), msg('user', '游戏的', { entrypoint: 'sdk-cli' })]); r.add({ host: 'my-server' });
  fs.writeFileSync(path.join(f.home, 'open.json'), JSON.stringify([{ sessionId: id }])); await r.visible('my-server', id, true); assert.ok(fs.readFileSync(file, 'utf8').includes('sdk-cli'), '开着：不动');
  fs.writeFileSync(path.join(f.home, 'open.json'), '[]'); await r.visible('my-server', id, true);
  assert.deepEqual(fs.readFileSync(file, 'utf8').split('\n').filter(Boolean).map(l => JSON.parse(l).entrypoint), ['claude-vscode', 'claude-vscode']);
});
test('那边的命令里 cd ~/… 以后做的文件：按那边的家目录认；不知道家在哪就不猜', async () => {
  const { named, mentioned } = await import('../works.js'), cmd = 'cd ~/llm/uq && pandoc S.md -o S.pdf && cp ~/llm/uq/S.pdf ~/out/T.pdf';
  const got = named(cmd, '', '/home/me', '/home/me'); for (const f of ['/home/me/llm/uq/S.pdf', '/home/me/out/T.pdf']) assert.ok(got.includes(f), f);
  assert.ok(!named(cmd, '', '/home/me').some(f => f.includes('~')), '不知道家在哪：带 ~ 的不收');
  assert.ok(!named(cmd, '', '/home/me').some(f => f.includes('/llm/uq/')), '不知道家在哪：不会猜成别的地方');
  const t = 'x1', rows = [{ cwd: '/home/me', message: { content: [{ type: 'tool_use', id: t, name: 'Bash', input: { command: cmd } }] } }, { cwd: '/home/me', message: { content: [{ type: 'tool_result', tool_use_id: t, content: 'ok' }] } }];
  assert.ok(mentioned(rows, '/home/me', '/home/me').includes('/home/me/llm/uq/S.pdf'));
});
test('许可分电脑：在这里允许过的，在别处不算；别处的路径按 Linux 的来', () => {
  const w = there('my-server', '/home/me'), cwd = '/home/me/proj', g = (t, i, x = w) => describe(t, i, cwd, x).grant, ok = (gs, t, i, x = w) => allowed(gs, '/home/me/animal_office', t, i, cwd, x);
  const run = g('Bash', { command: 'git status' }); assert.deepEqual(run, { type: 'heads', heads: ['git status'], place: 'my-server' }); assert.ok(ok([run], 'Bash', { command: 'git status -s' })); assert.ok(!ok([{ type: 'heads', heads: ['git status'] }], 'Bash', { command: 'git status' })); assert.ok(!ok([run], 'Bash', { command: 'git status' }, there('other', '/home/me')));
  assert.ok(!allowed([run], tmp(), 'Bash', { command: 'git status' }, 'E:\\x'), '那边允许过的，这里也不算');
  const ed = g('Edit', { file_path: '/home/me/proj/a.py', old_string: 'a', new_string: 'b' }); assert.equal(ed.dir, '/home/me/proj'); assert.ok(ok([ed], 'Edit', { file_path: '/home/me/proj/sub/b.py' })); assert.ok(!ok([ed], 'Edit', { file_path: '/home/me/proj/../other/b.py' })); assert.ok(!ok([ed], 'Edit', { file_path: '/home/me/proj/.git/config' }));
  assert.equal(g('Read', { file_path: '/home/me/.bashrc' }), null, '整个家目录不能一次放开'); assert.equal(g('Read', { file_path: '/etc/passwd' }), null); assert.ok(ok([], 'Read', { file_path: '/home/me/animal_office/e1/a.md' })); assert.match(describe('Bash', { command: 'ls' }, cwd, w).title, /^想在 my-server 上运行/);
  for (const [t, i, want] of [['Bash', { command: 'rm -rf build' }, false], ['Bash', { command: 'rm -rf /home/me/other' }, true], ['Bash', { command: 'python a.py' }, false], ['Read', { file_path: '/home/me/.ssh/id_rsa' }, true], ['Edit', { file_path: '/home/me/proj/a.py' }, false], ['Bash', { command: 'ls' }, false]]) assert.equal(risky(t, i, cwd, w), want, JSON.stringify(i));
});
