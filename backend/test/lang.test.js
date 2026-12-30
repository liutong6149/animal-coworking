// 英文版：后台和手机网页里要翻的字，表里都有、占位对得上；换了语言真的换
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';
import http from 'node:http';
import { WebSocket } from 'ws';
import { tt, setLang, getLang, sep, readTable } from '../lang.js';
import { Phone } from '../phone.js';
import { Office } from '../office.js';
import { describe, there } from '../permits.js';

const here = path.dirname(fileURLToPath(import.meta.url)), back = path.join(here, '..'), web = path.join(here, '../../web');
const cook = raw => JSON.parse('"' + raw.replace(/"/g, '\\"').replace(/\\'/g, "'") + '"');
/** 代码里 fn('…') 包着的键 */
const keysIn = (files, fn) => {
  const re = new RegExp(`(?<![\\w$.#])(?:${fn})\\('((?:[^'\\\\\\n]|\\\\.)*)'`, 'g'), out = new Map();
  for (const f of files) for (const m of fs.readFileSync(f, 'utf8').matchAll(re)) if (!out.has(cook(m[1]))) out.set(cook(m[1]), path.basename(f));
  return out;
};
const holes = s => [...s.matchAll(/\{(\w+)\}/g)].map(m => m[1]).sort().join(',');
const table = name => JSON.parse(fs.readFileSync(path.join(here, `../../game/data/i18n/en/${name}.json`), 'utf8'));
const CJK = /[\u3400-\u9fff]/;

function check(keys, t, name) {
  const missing = [...keys].filter(([k]) => !t[k]).map(([k, f]) => `${f}：${k}`);
  assert.deepEqual(missing, [], `${name}.json 里缺这些`);
  const bad = [...keys.keys()].filter(k => holes(k) !== holes(t[k])).map(k => `${k} → ${t[k]}`);
  assert.deepEqual(bad, [], `${name}.json 里占位对不上`);
  const stale = Object.keys(t).filter(k => !k.startsWith('_') && !keys.has(k));
  assert.deepEqual(stale, [], `${name}.json 里有代码已经不用的`);
  const left = Object.entries(t).filter(([k, v]) => !k.startsWith('_') && CJK.test(v)).map(([k]) => k);
  assert.deepEqual(left, [], `${name}.json 里还有没翻的中文`);
}

test('后台：每句 tt / N 都有英文，占位一样，没有多余的', () => {
  const files = [...fs.readdirSync(back).filter(f => f.endsWith('.js') && f !== 'lang.js').map(f => path.join(back, f)), ...fs.readdirSync(path.join(back, 'adapters')).filter(f => f.endsWith('.js')).map(f => path.join(back, 'adapters', f))];
  const keys = keysIn(files, 'tt|N');
  // departments.json 里的档位名、说明、about：发出去时 office.#deps 按表翻
  for (const d of JSON.parse(fs.readFileSync(path.join(back, 'departments.json'), 'utf8')).departments) for (const s of [d.about, ...(d.models ?? []).flatMap(m => [m.name, m.note])]) if (typeof s === 'string' && CJK.test(s)) keys.set(s, 'departments.json');
  check(keys, table('backend'), 'backend');
});

test('手机网页：每句 tt 都有英文', () => {
  const keys = keysIn([path.join(web, 'app.js')], 'tt');
  for (const m of fs.readFileSync(path.join(web, 'index.html'), 'utf8').matchAll(/data-t(?:-\w+)?="([^"]+)"/g)) keys.set(m[1].replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&amp;/g, '&'), 'index.html');
  check(keys, table('web'), 'web');
});

test('换语言：英文时按表换、填占位，中文时原样；不认识的语言当中文', () => {
  try {
    assert.equal(getLang(), 'zh');
    assert.equal(tt('{name}还在忙', { name: '麻薯' }), '麻薯还在忙');
    assert.equal(setLang('en'), true); assert.equal(setLang('en'), false, '没换不算');
    assert.equal(tt('{name}还在忙', { name: 'Mochi' }), 'Mochi is still busy');
    assert.equal(tt('表里没有的'), '表里没有的', '表里没有的照旧');
    assert.equal(sep(), ', ');
    assert.equal(describe('Read', { file_path: 'C:/w/a.txt' }, 'C:/w').title, 'Wants to read file a.txt');
    assert.match(describe('Read', { file_path: '/home/me/a.txt' }, '/home/me', there('srv', '/home/me')).title, /^Wants to read file a\.txt \(on srv\)$/);
    setLang('fr'); assert.equal(getLang(), 'zh');
    assert.deepEqual(readTable('zh'), {});
  } finally { setLang('zh'); }
});

test('换语言：员工的报错、状态、给员工的人设跟着换；snapshot 里带 lang', async () => {
  const deps = [{ id: 'c', name: 'Claude', runtime: 'claude_code', available: true, models: [{ id: 'haiku', tier: 1 }] }];
  let job; const run = (j, emit) => { job = { j, emit }; return { stop() {} }; };
  const ws = fs.mkdtempSync(path.join(os.tmpdir(), 'office-lang-'));
  const o = new Office({ employees: [], departments: deps, mode: 'real', adapters: { claude_code: { run } }, workspace: ws, looks: ['cat'] });
  try {
    setLang('en');
    assert.equal(o.snapshot().lang, 'en');
    const e = o.hire({ department: 'c', desk: { x: 1, z: 2, rot: 90 }, model: 'haiku', name: 'Mochi', title: 'Researcher' });
    assert.throws(() => o.assign(e.id, ' '), /The task is empty/);
    o.assign(e.id, 'hi');
    assert.match(job.j.persona, /Your name is Mochi and your title is Researcher/);
    job.emit({ type: 'finished', ok: true, text: 'ok', ms: 1, denied: [] });
    assert.equal(o.publicState(o.staff.get(e.id)).label, 'Delivered');
    setLang('zh');
    assert.equal(o.snapshot().lang, 'zh');
  } finally { setLang('zh'); fs.rmSync(ws, { recursive: true, force: true }); }
});

test('整个后台：游戏发来 lang:en，游戏和手机都重收一份带 lang 的名册，之后的报错是英文', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-lang-')), port = 43000 + process.pid % 9000, said = [];
  const p = spawn(process.execPath, [path.join(back, 'server.js'), '--mock'], { env: { ...process.env, OFFICE_NOSYNC: '1', OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws') } });
  p.stdout.on('data', d => said.push(d)); p.stderr.on('data', d => said.push(d));
  t.after(() => { p.kill(); fs.rmSync(dir, { recursive: true, force: true }); });
  const wait = ms => new Promise(r => setTimeout(r, ms));
  let ws, got = [];
  for (let i = 0; i < 40 && !ws; i++) {
    await wait(200); assert.equal(p.exitCode, null, `后台自己退出了：${said.join('')}`);
    ws = await new Promise(ok => { const w = new WebSocket(`ws://127.0.0.1:${port}/?key=k`); w.on('open', () => ok(w)); w.on('error', () => ok(null)); });
  }
  ws.on('message', m => got.push(JSON.parse(m)));
  const next = async (f, ms = 12000) => { for (let i = 0; i < ms / 50; i++) { const m = got.find(f); if (m) { got = got.filter(x => x !== m); return m; } await wait(50); } return null; };
  assert.equal((await next(m => m.type === 'snapshot'))?.lang, 'zh');
  ws.send(JSON.stringify({ type: 'prefs', prefs: { lang: 'en' } }));
  const en = await next(m => m.type === 'snapshot'); assert.equal(en?.lang, 'en', '换了语言重发名册');
  assert.equal(en.departments.find(d => d.id === 'claude').models[0].name, 'Light', '档位名也翻');
  ws.send(JSON.stringify({ type: 'assign', id: 'nobody', text: 'hi' }));
  assert.equal((await next(m => m.type === 'problem'))?.text, 'No such staff member');
  ws.send(JSON.stringify({ type: 'prefs', prefs: { lang: 'en', music: 1 } }));
  assert.equal(await next(m => m.type === 'snapshot', 600), null, '语言没变不重发');
  ws.close();
});

test('手机网页拿英文表：只认 zh / en，别的给空表', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-lang-')), port = 45000 + process.pid % 9000;
  const ph = new Phone({ settings: path.join(dir, 'phone.json'), web: web, owns: () => false, onSocket: () => {}, host: '127.0.0.1', port });
  t.after(async () => { await ph.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
  await ph.set(true);
  const get = q => new Promise((ok, no) => http.get(`http://127.0.0.1:${port}/lang.json${q}`, r => { let b = ''; r.on('data', d => (b += d)); r.on('end', () => ok(JSON.parse(b))); }).on('error', no));
  assert.equal((await get('?l=en'))['已连上'], 'Connected');
  assert.deepEqual(await get('?l=zh'), {});
  assert.deepEqual(await get('?l=../../backend'), {});
});
