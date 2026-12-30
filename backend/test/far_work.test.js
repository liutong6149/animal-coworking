// 员工在别处（远程电脑、WSL）干活：从派活到把做好的东西拿回来，走一遍真的启动脚本
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { randomUUID as uid } from 'node:crypto';
import { Office } from '../office.js';
import { Places } from '../places.js';
import * as claude from '../adapters/claude_code.js';
import { BOOT, boot, q } from '../far.js';
import { far, msg, noSh, tmp } from '../fake/far_home.js';

/** 假的那台电脑，上面有假的 Claude Code；连接用本机的 sh 代替，其余都是真的 */
async function office(more = {}) {
  const f = far(), node = process.execPath.replaceAll('\\', '/'), fake = fileURLToPath(new URL('../fake/fake_claude.mjs', import.meta.url)).replaceAll('\\', '/');
  fs.writeFileSync(path.join(f.home, 'bin', 'claude'), `#!/bin/sh\nexport MSYS2_ENV_CONV_EXCL='WORK;SEEN' WORK="$(pwd)" SEEN="$HOME"\nexec '${node}' '${fake}' "$@"\n`, { mode: 0o755 });
  const env = { ...process.env, HOME: f.home.replaceAll('\\', '/'), CLAUDE_CONFIG_DIR: '' }, first = 'export PATH="$HOME/bin:$PATH"; ';
  const start = line => { const p = spawn('sh', ['-c', BOOT], { env, stdio: ['pipe', 'pipe', 'pipe'] }); p.stdin.on('error', () => {}); p.stdin.write(boot(first + line)); return p; };
  const send = (to, file, data) => new Promise(ok => { const p = start(`mkdir -p ${q(path.posix.dirname(file))} && cat > ${q(file)}`); p.on('close', ok); p.stdin.end(data); });
  const ws = tmp(), said = [], places = new Places(path.join(ws, 'r.json'), { run: f.run, send }); places.add({ host: 'my-server' });
  const run = (job, emit) => claude.run({ ...job, quiet: 60, open: (to, line) => start(line) }, emit), dep = { id: 'claude', name: 'Claude', runtime: 'claude_code', available: false, missing: true };
  const o = new Office({ employees: [], departments: [dep], adapters: { claude_code: { run, hears: true } }, workspace: ws, stateFile: path.join(ws, 's.json'), agentUrl: 'ws://x', places, histories: { claude_code: { get: (id, at) => places.info(at, id), recent: () => [], works: async () => [] } }, ...more });
  o.on('message', m => said.push(m)); o.pause = 0; const home = (await places.ready('my-server')).home;
  const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); }, ran = () => fs.readFileSync(path.join(f.home, 'ran.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  return { ...f, o, said, places, ws, far: home, until, ran, idle: e => until(() => !o.jobs.has(e.id), `${e.name} 没有做完：${e.label}`) };
}
const D = { x: 1, z: 1, rot: 0 };
test('在别处新招一位：在那边干活、请示、用公司工具，做好的东西自己拿回来；这台电脑没装 Claude Code 也行', { skip: noSh }, async () => {
  const t = await office(), { o, until } = t, e = await o.hire({ name: '甲', desk: D, place: 'my-server' }), s = o.publicState(e);
  assert.equal(s.dir, `${t.far}/animal_office/${e.id}`); assert.deepEqual([s.far, s.purse, s.code], [true, 'claude@my-server', 'ssh-remote+my-server']); assert.doesNotThrow(() => JSON.stringify(o.snapshot()));
  const b = await o.hire({ name: '乙', desk: { x: 5, z: 1, rot: 0 }, place: 'my-server' });
  o.assign(e.id, '写一张图'); await until(() => o.asks.size); const a = [...o.asks.values()][0]; assert.match(a.title, /^想在 my-server 上写文件 fig one\.svg/); assert.equal(a.grant.dir, s.dir); assert.doesNotThrow(() => JSON.stringify(o.snapshot())); o.answer(a.id, 'always'); await t.idle(e); assert.equal(e.status, 'done', e.result);
  await until(() => e.works.length); assert.ok(fs.readFileSync(e.works[0].file, 'utf8').startsWith('<svg')); assert.equal(e.works[0].far, `${s.dir}/fig one.svg`); assert.ok(e.works[0].file.startsWith(path.join(t.ws, e.id))); assert.ok(o.owns(e.works[0].file));
  e.auto = true; o.assign(e.id, '跑一下程序，再给乙带话'); await t.idle(e); assert.equal(e.result, 'note,staff｜乙收到了，正在看。'.replace('note,staff', e.result.split('｜')[0])); assert.match(e.result, /staff/); assert.match(e.result, /assign/); assert.ok(!/permission/.test(e.result)); await t.idle(b); assert.equal(b.result, '好了');
  await until(() => e.works.length === 3, '命令做出来的，提到名字的和没提到的都拿回来：' + e.works.map(w => w.name)); assert.deepEqual(e.works.map(w => w.name).sort(), ['fig one.svg', '没提到.png', '结果.pdf'].sort());
  const [one, two] = t.ran(); assert.ok(!one.args.includes('--resume')); assert.equal(two.args[two.args.indexOf('--resume') + 1], e.sessionId, '第二次接着说'); assert.equal(one.config, '', '默认的位置不写明，不然那边会当成没登录'); assert.ok(one.args.includes('stdio')); assert.ok(!one.args.join(' ').includes('写一张图'), '说的话不进命令行');
  fs.writeFileSync(path.join(t.ws, '说明.txt'), '附件里的字'); const more = await o.attach(e.id, [{ path: path.join(t.ws, '说明.txt') }]); assert.match(more, /\/animal_office\/.+\/附件\/说明\.txt/); o.assign(e.id, '看附件' + more); await t.idle(e); assert.equal(e.result, '附件里的字');
  fs.writeFileSync(path.join(t.home, 'animal_office', e.id, '早就写好的.md'), '# 以前写的'); const old = new Date('2026-01-01'); fs.utimesSync(path.join(t.home, 'animal_office', e.id, '早就写好的.md'), old, old);
  e.auto = false; o.assign(e.id, '把结果发给你'); await t.idle(e); assert.ok(!o.asks.size, '发文件给老板看不用请示'); await until(() => e.works.some(w => w.name === '早就写好的.md'), '用“发文件给你”发的，以前写的也拿回来');
  fs.mkdirSync(path.join(t.home, 'deep', 'paper'), { recursive: true }); e.auto = true; o.assign(e.id, '到家目录下的文件夹里做 PDF'); await t.idle(e); await until(() => e.works.some(w => w.name === 'paper.pdf'), 'cd ~/… 以后做的 PDF 也拿回来：' + e.works.map(w => w.name));
  o.assign(e.id, '等着'); await until(() => e.say === '在等'); o.stop(e.id); await t.idle(e); assert.equal(e.result, '停下了');
  assert.deepEqual(o.at('my-server'), ['甲', '乙']); const again = new Office({ employees: [], departments: [...o.departments.values()], adapters: {}, workspace: t.ws, stateFile: path.join(t.ws, 's.json'), places: t.places }); assert.equal(again.publicState(again.staff.get(e.id)).dir, s.dir, '重启后还在那边');
});
test('请那边以前的对话来上班：直接在原对话里说；正开着就另开分支；文件夹没了、没装 Claude Code 说清楚', { skip: noSh }, async () => {
  const t = await office(), { o } = t, id = uid(), gone = uid(), work = `${t.far}/proj`; fs.mkdirSync(path.join(t.home, 'proj')); t.put(id, [msg('user', '画相图', { cwd: work }), msg('assistant', '好', { cwd: work })]); t.put(gone, [msg('user', '没了的', { cwd: '/没有/了' }), msg('assistant', '好', { cwd: '/没有/了' })]);
  await assert.rejects(o.hire({ resume: gone, desk: D, place: 'my-server' }), /没有这个文件夹/); assert.throws(() => o.hire({ resume: id, desk: D, place: 'other' }), /不在名单里/);
  const e = await o.hire({ resume: id, desk: D, place: 'my-server' }); assert.equal(e.from, '画相图'); assert.equal(o.publicState(e).dir, work); assert.equal(o.publicState(e).link, ''); assert.deepEqual(o.takenBy(id), [e.name]);
  o.assign(e.id, '你好'); await t.idle(e); assert.equal(e.sessionId, id, '还是原来那段'); assert.ok(!t.ran()[0].args.includes('--fork-session')); assert.ok(t.ran()[0].args.includes('manual'), '在别人的项目里：改文件先问');
  fs.writeFileSync(path.join(t.home, 'open.json'), JSON.stringify([{ sessionId: id }])); o.assign(e.id, '再说一句'); await t.idle(e); assert.notEqual(e.sessionId, id); assert.ok(e.branch); assert.ok(t.ran()[1].args.includes('--fork-session')); assert.ok(t.said.some(m => /另开一条分支/.test(m.text ?? ''))); assert.equal(o.publicState(e).link, '');
  e.cwd = '/没有/了'; o.assign(e.id, '还在吗'); await t.idle(e); assert.match(e.result, /文件夹在那边已经不在了/);
  t.places.remove('my-server'); assert.throws(() => o.assign(e.id, '在吗'), /不在名单里/);
});
