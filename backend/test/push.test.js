// 手机遥控的 https 和新消息提醒（2026-12-29，只给开发版）：有证书就 https、没有就照旧 http；推送按标准加密、签名，交付、举手、出错、额度用完时发出。
// 推送服务用假的（记进文件），证书用 openssl 现做一张给 phone.test / 127.0.0.1 的。
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import crypto from 'node:crypto';
import https from 'node:https';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { Push, okSub, encrypt, vapid } from '../push.js';
import { Phone } from '../phone.js';

const here = path.dirname(fileURLToPath(import.meta.url)), web = path.join(here, '../../web');
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-push-'));
const wait = ms => new Promise(r => setTimeout(r, ms));
const until = async (ok, why, n = 400) => { for (let i = 0; i < n; i++) { if (await ok()) return; await wait(25); } assert.fail(why); };
/** 一台假手机的订阅：手机自己的钥匙对和 auth，地址是 Apple 推送服务的样子 */
function device(name = 'dev1') { const e = crypto.createECDH('prime256v1'); e.generateKeys(); const auth = crypto.randomBytes(16); return { e, auth, sub: { endpoint: `https://web.push.apple.com/${name}`, keys: { p256dh: e.getPublicKey().toString('base64url'), auth: auth.toString('base64url') } } }; }
/** 手机那边按 RFC 8291 解开 */
function open(d, body) {
  const salt = body.subarray(0, 16), n = body[20], as = body.subarray(21, 21 + n), data = body.subarray(21 + n), ua = d.e.getPublicKey();
  const kdf = (ikm, s, info, l) => Buffer.from(crypto.hkdfSync('sha256', ikm, s, info, l));
  const ikm = kdf(d.e.computeSecret(as), d.auth, Buffer.concat([Buffer.from('WebPush: info\0'), ua, as]), 32);
  const dc = crypto.createDecipheriv('aes-128-gcm', kdf(ikm, salt, Buffer.from('Content-Encoding: aes128gcm\0'), 16), kdf(ikm, salt, Buffer.from('Content-Encoding: nonce\0'), 12));
  dc.setAuthTag(data.subarray(-16)); const p = Buffer.concat([dc.update(data.subarray(0, -16)), dc.final()]);
  assert.equal(p.at(-1), 2, '最后一段的分隔符'); return JSON.parse(p.subarray(0, -1).toString('utf8'));
}
/** 推送服务那边核对 VAPID：签名对得上公钥，aud 是推送服务的地址 */
function checkVapid(header, endpoint) {
  const [, t, k] = header.match(/^vapid t=([^,]+), k=(.+)$/), [h, c, s] = t.split('.'), pub = Buffer.from(k, 'base64url');
  const key = crypto.createPublicKey({ key: { kty: 'EC', crv: 'P-256', x: pub.subarray(1, 33).toString('base64url'), y: pub.subarray(33).toString('base64url') }, format: 'jwk' });
  assert.ok(crypto.verify('sha256', Buffer.from(`${h}.${c}`), { key, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')), 'VAPID 签名对得上');
  const claims = JSON.parse(Buffer.from(c, 'base64url')); assert.equal(claims.aud, new URL(endpoint).origin); assert.ok(claims.exp > Date.now() / 1000 && /^mailto:|^https:/.test(claims.sub)); return k;
}
const noSsl = spawnSync('openssl', ['version']).status !== 0 && '这台电脑上没有 openssl，做不了测试用的证书';
/** 现做一张测试用的证书（phone.test、127.0.0.1） */
function cert(dir) {
  const c = path.join(dir, 'c.pem'), k = path.join(dir, 'k.pem');
  const r = spawnSync('openssl', ['req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-keyout', k, '-out', c, '-days', '2', '-subj', '/CN=phone.test', '-addext', 'subjectAltName=DNS:phone.test,IP:127.0.0.1'], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stderr); return { cert: c, key: k };
}

test('推送：按标准加密和签名；只收厂商推送服务的订阅；手机取消了就不再发', async () => {
  const dir = tmp(), file = path.join(dir, 'push.json'), sent = [], a = device('a'), b = device('b');
  let code = 201; const logs = [], p = new Push(file, { send: async (u, o) => { sent.push({ u, o }); return code; }, log: x => logs.push(x) });
  const saved = JSON.parse(fs.readFileSync(file, 'utf8')); assert.equal(Buffer.from(saved.pub, 'base64url').length, 65); assert.equal(Buffer.from(saved.priv, 'base64url').length, 32); assert.equal(new Push(file).key, p.key, '钥匙对只生成一次');
  for (const bad of [{ endpoint: 'http://web.push.apple.com/x', keys: a.sub.keys }, { endpoint: 'https://evil.example/x', keys: a.sub.keys }, { endpoint: 'https://127.0.0.1/x', keys: a.sub.keys }, { endpoint: a.sub.endpoint, keys: { p256dh: 'AAAA', auth: a.sub.keys.auth } }, null])
    { assert.equal(okSub(bad), false, JSON.stringify(bad)); assert.throws(() => p.add(bad), /提醒没开成/); }
  for (const h of ['fcm.googleapis.com', 'updates.push.services.mozilla.com', 'wns2-par02p.notify.windows.com']) assert.ok(okSub({ ...a.sub, endpoint: `https://${h}/x` }), h);
  p.add(a.sub); p.add(a.sub); p.add(b.sub); assert.equal(p.count, 2, '同一台手机算一个');
  await p.notify({ id: 'e1', title: '麻薯', body: '交付了：画一只猫 🐱', kind: '交付', who: '麻薯' });
  assert.deepEqual(logs, ['新消息提醒发出：麻薯 · 交付（2 台手机）'], '发出去了记一行：谁、哪一类，不记内容');
  assert.equal(sent.length, 2);
  for (const s of sent) {
    const d = s.u.endsWith('/a') ? a : b; assert.deepEqual(open(d, s.o.body), { id: 'e1', title: '麻薯', body: '交付了：画一只猫 🐱' }, '只有那台手机解得开');
    assert.equal(checkVapid(s.o.headers.Authorization, s.u), p.key); assert.equal(s.o.headers['Content-Encoding'], 'aes128gcm'); assert.ok(Number(s.o.headers.TTL) > 0);
  }
  assert.notDeepEqual(sent[0].o.body.subarray(0, 16), encrypt(a.sub, 'x').subarray(0, 16), '每次的 salt 都不一样');
  code = 410; sent.length = 0; await p.notify({ id: '', title: 't', body: 'b' }); assert.equal(p.count, 0, '手机那边取消了（410）就不再发'); assert.deepEqual(JSON.parse(fs.readFileSync(file, 'utf8')).subs, []);
  assert.match(vapid('https://fcm.googleapis.com/x', saved, 'mailto:a@example.com'), /^vapid t=[\w-]+\.[\w-]+\.[\w-]+, k=[\w-]+$/);
});

test('什么时候提醒：员工交付了、出错了、举手等批准、额度用完；只看“变成”的那一下，刚连上时的名单不算', () => {
  const p = new Push(path.join(tmp(), 'push.json')), e = (status, more = {}) => ({ type: 'employee', employee: { id: 'e1', name: '麻薯', status, task: '画一只   小猫', ...more } });
  assert.equal(p.watch(e('done')), null, '第一次见到的（刚连上时的名单）不提醒');
  assert.equal(p.watch(e('working')), null);
  assert.deepEqual(p.watch(e('done')), { id: 'e1', title: '麻薯', body: '交付了：画一只 小猫', kind: '交付', who: '麻薯' }); assert.equal(p.watch(e('done')), null, '还是交付了：不重复');
  p.watch(e('working')); assert.deepEqual(p.watch(e('error')), { id: 'e1', title: '麻薯', body: '出错了', kind: '出错', who: '麻薯' });
  const ask = { type: 'ask', ask: { id: 'a1', who: 'e1', name: '麻薯', title: '想运行 rm -rf build' } };
  assert.deepEqual(p.watch(ask), { id: 'e1', title: '麻薯', body: '举手等你批准：想运行 rm -rf build', kind: '举手', who: '麻薯' }); assert.equal(p.watch(ask), null, '同一个请示只提醒一次');
  const b = out => ({ type: 'budgets', budgets: { claude: { out, until: Date.now() + 3600e3 }, 'codex@box': { out: false } } });
  assert.equal(p.watch(b(false)), null); assert.deepEqual(p.watch(b(true), k => (k === 'claude' ? 'Claude' : k)), { id: '', title: '动物工友会', body: 'Claude 额度用完了', kind: '额度用完', who: 'Claude' }); assert.equal(p.watch(b(true)), null, '一直用完着：不重复');
  assert.equal(p.watch({ type: 'works', id: 'e1' }), null);
});

test('手机遥控：有证书就开 https（地址是证书上的名字，同源检查跟着换），给网页提醒用的公钥；没有、读不了就照旧 http，日志里说一句', { skip: noSsl }, async t => {
  const dir = tmp(), c = cert(dir), port = 52000 + process.pid % 9000, logs = [], socks = [];
  const p = new Phone({ settings: path.join(dir, 'phone.json'), web, owns: () => false, onSocket: ws => socks.push(ws), host: '127.0.0.1', port, tls: c, pushFile: path.join(dir, 'push.json'), log: x => logs.push(x) });
  t.after(() => p.stop());
  const st = await p.set(true); assert.equal(st.url, `https://phone.test:${port}`, '地址用证书上的名字'); assert.match(st.qr ? 'qr' : '', /qr/); assert.ok(p.secure && p.push?.key);
  const get = u => new Promise((ok, no) => https.get(u, { rejectUnauthorized: false, agent: false }, r => { let s = ''; r.on('data', d => (s += d)); r.on('end', () => ok({ status: r.statusCode, type: r.headers['content-type'], body: s })); }).on('error', no));
  const sw = await get(`https://127.0.0.1:${port}/sw.js`); assert.equal(sw.status, 200); assert.match(sw.type, /javascript/); assert.match(sw.body, /notificationclick/);
  const ws = origin => new Promise((ok, no) => { const w = new WebSocket(`wss://127.0.0.1:${port}/ws?key=${st.key}`, { origin, rejectUnauthorized: false }); const got = []; w.on('message', m => got.push(JSON.parse(m))); w.on('open', () => ok({ w, got })); w.on('error', no); });
  await assert.rejects(ws(`http://127.0.0.1:${port}`), 'https 时 http 的页面连不上');
  const { w, got } = await ws(`https://127.0.0.1:${port}`); await until(() => got.length, '给网页提醒用的公钥'); assert.deepEqual(got[0], { type: 'push', key: p.push.key }); w.close();
  const d = device(), sent = []; p.push.send = async (u, o) => { sent.push(open(d, o.body)); return 201; };
  p.subscribe(d.sub); p.alert({ type: 'employee', employee: { id: 'e9', name: '奶糖', status: 'working' } }); p.alert({ type: 'employee', employee: { id: 'e9', name: '奶糖', status: 'done', task: '写小结' } }); await until(() => sent.length, '交付了就推一条');
  assert.deepEqual(sent, [{ id: 'e9', title: '奶糖', body: '交付了：写小结' }]);
  await p.stop();
  // 证书不在（Tailscale 后台的 HTTPS 还没打开）：照旧 http，没有提醒
  const q = new Phone({ settings: path.join(dir, 'phone2.json'), web, owns: () => false, onSocket() {}, host: '127.0.0.1', port: port + 1, tls: { cert: path.join(dir, 'none.crt'), key: path.join(dir, 'none.key') }, pushFile: path.join(dir, 'push2.json'), log: x => logs.push(x) });
  t.after(() => q.stop());
  const s2 = await q.set(true); assert.equal(s2.url, `http://127.0.0.1:${port + 1}`); assert.equal(q.push, null); assert.ok(!fs.existsSync(path.join(dir, 'push2.json')), 'http 时不生成提醒的钥匙');
  assert.ok(logs.some(l => /没用上 HTTPS 证书.*先用 http/.test(l)), logs.join('\n')); assert.throws(() => q.subscribe(device().sub), /提醒没开成/);
  // 打包版：什么都不给，就是原来的样子
  const r = new Phone({ settings: path.join(dir, 'phone3.json'), web, owns: () => false, onSocket() {}, host: '127.0.0.1', port: port + 2 }); t.after(() => r.stop());
  assert.equal((await r.set(true)).url, `http://127.0.0.1:${port + 2}`); assert.equal(r.push, null);
});

test('整个后台（开发版带证书）：手机点“开提醒”交来订阅，员工举手、交付时推送发出去，点开进那位的对话', { skip: noSsl }, async t => {
  const dir = tmp(), c = cert(dir), port = 56000 + process.pid % 9000, pport = port + 1, log = path.join(dir, 'pushed.jsonl');
  fs.writeFileSync(path.join(dir, 'phone.json'), JSON.stringify({ on: true, key: 'abcd-efgh-jkmn' }));
  const b = spawn(process.execPath, ['server.js', '--mock'], { cwd: path.join(here, '..'), env: { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws'), OFFICE_PHONE_HOST: '127.0.0.1', OFFICE_PHONE_PORT: pport, MOCK_MS: '30', OFFICE_NOSYNC: '1', OFFICE_PHONE_CERT: c.cert, OFFICE_PHONE_CERT_KEY: c.key, OFFICE_PUSH_FAKE: log }, stdio: 'ignore' });
  t.after(() => b.kill());
  const conn = (url, o = {}) => new Promise(ok => { const w = new WebSocket(url, o); const got = []; w.on('message', m => got.push(JSON.parse(m))); w.on('open', () => ok({ w, got })); w.on('error', () => ok(null)); });
  let g; for (let i = 0; i < 60 && !g; i++) { await wait(200); g = await conn(`ws://127.0.0.1:${port}/?key=k`); }
  let ph; for (let i = 0; i < 30 && !ph; i++) { ph = await conn(`wss://127.0.0.1:${pport}/ws?key=abcd-efgh-jkmn`, { origin: `https://127.0.0.1:${pport}`, rejectUnauthorized: false }); if (!ph) await wait(200); }
  t.after(() => { g?.w.close(); ph?.w.close(); });
  assert.ok(g && ph, '游戏和手机（https）都连上了');
  await until(() => ph.got.some(m => m.type === 'push' && m.key), '手机收到提醒用的公钥'); const key = ph.got.find(m => m.type === 'push').key;
  assert.equal(JSON.parse(fs.readFileSync(path.join(dir, 'push.json'), 'utf8')).pub, key, '钥匙对存在名册旁边');
  const d = device(); ph.w.send(JSON.stringify({ type: 'push_sub', sub: d.sub })); await until(() => ph.got.some(m => m.type === 'push' && m.on), '订阅收下了');
  ph.w.send(JSON.stringify({ type: 'push_sub', sub: { endpoint: 'https://evil.example/x', keys: d.sub.keys } })); await until(() => ph.got.some(m => m.type === 'problem'), '不认的推送地址不收');
  assert.equal(JSON.parse(fs.readFileSync(path.join(dir, 'push.json'), 'utf8')).subs.length, 1);
  g.w.send(JSON.stringify({ type: 'hire', department: 'claude', name: '麻薯', title: '研究员', look: 'cat', desk: { x: 1, z: 1, rot: 0 } }));
  await until(() => g.got.some(m => m.type === 'employee' && m.hired), '招到了'); const id = g.got.find(m => m.type === 'employee' && m.hired).employee.id;
  g.w.send(JSON.stringify({ type: 'assign', id, text: '看看那个文件夹' })); await until(() => g.got.some(m => m.type === 'ask'), '举手了', 800);
  const pushed = () => { try { return fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean).map(l => { const x = JSON.parse(l); checkVapid(x.headers.Authorization, x.u); return { u: x.u, ...open(d, Buffer.from(x.body, 'base64')) }; }); } catch { return []; } };
  await until(() => pushed().length, '举手时推了一条', 800);
  assert.deepEqual(pushed()[0], { u: d.sub.endpoint, id, title: '麻薯', body: pushed()[0].body }); assert.match(pushed()[0].body, /^举手等你批准：/);
  g.w.send(JSON.stringify({ type: 'answer', id: g.got.find(m => m.type === 'ask').ask.id, how: 'once' }));
  await until(() => pushed().some(p => /^交付了/.test(p.body)), '交付了推一条', 1200);
  assert.ok(pushed().every(p => p.id === id && p.title === '麻薯'), '点开进那位的对话（带员工编号）');
});
