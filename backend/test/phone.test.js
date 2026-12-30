// 手机遥控：只给 Tailscale 地址、要钥匙、只给清单上的文件、只能做几样事；网页里的 Markdown 不会把模型写的 HTML 当网页
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import http from 'node:http';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { Phone, tailscaleIp, newKey } from '../phone.js';

const here = path.dirname(fileURLToPath(import.meta.url)), web = path.join(here, '../../web');
const wait = ms => new Promise(r => setTimeout(r, ms));
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-phone-'));
const get = (url, headers = {}) => new Promise((ok, no) => http.get(url, { headers, agent: false }, r => { let b = ''; r.on('data', d => (b += d)); r.on('end', () => ok({ status: r.statusCode, headers: r.headers, body: b })); }).on('error', no));
const open = (url, origin) => new Promise((ok, no) => { const w = new WebSocket(url, origin ? { origin } : {}); w.on('open', () => ok(w)); w.on('error', no); });

test('Tailscale 地址和钥匙', () => {
  assert.equal(tailscaleIp({ eth: [{ family: 'IPv4', address: '192.168.1.5' }], ts: [{ family: 'IPv4', address: '100.100.10.20' }] }), '100.100.10.20');
  assert.equal(tailscaleIp({ eth: [{ family: 'IPv4', address: '100.200.1.1' }] }), null, '100.200 不是 Tailscale 的段');
  assert.equal(tailscaleIp({}), null);
  assert.match(newKey(), /^[2-9a-z]{4}-[2-9a-z]{4}-[2-9a-z]{4}$/); assert.notEqual(newKey(), newKey());
});

test('网页、文件、连线：钥匙、清单、同源、乱试会关', async t => {
  const dir = tmp(), made = path.join(dir, 'made.png'), page = path.join(dir, 'p.html'), secret = path.join(dir, 'secret.txt');
  fs.writeFileSync(made, 'PNG'); fs.writeFileSync(page, '<script>alert(1)</script>'); fs.writeFileSync(secret, 'x');
  const socks = [], port = 42000 + process.pid % 9000;
  const p = new Phone({ settings: path.join(dir, 'phone.json'), web, owns: f => f === made || f === page, onSocket: ws => socks.push(ws), host: '127.0.0.1', port });
  t.after(() => p.stop());
  assert.equal(p.state().on, false); assert.equal(p.server, null, '没打开就什么都不开');
  const st = await p.set(true); const key = st.key, base = `http://127.0.0.1:${port}`;
  assert.equal(st.url, base); assert.ok(key); const saved = fs.readFileSync(path.join(dir, 'phone.json'), 'utf8'); assert.ok(!saved.includes(key.replace(/-/g, '')) && !saved.includes(key) && JSON.parse(saved).print, 'phone.json 只存指纹，员工读到也没用');
  const p2 = new Phone({ settings: path.join(dir, 'phone.json'), web, owns: () => false, onSocket() {} }); assert.equal(p2.state().key, '', '重开以后电脑上不再显示钥匙'); assert.equal(p2.state().paired, true);
  const idx = await get(base + '/'); assert.equal(idx.status, 200); assert.match(idx.body, /动物工友会/);
  assert.equal((await get(base + '/app.js')).status, 200);
  assert.equal((await get(base + '/..%2Fbackend%2Fserver.js')).status, 404, '不能往 web 外面走');
  assert.equal((await get(base + '/phone.json')).status, 404);
  const f = (k, file) => get(`${base}/file?key=${encodeURIComponent(k)}&f=${encodeURIComponent(file)}`);
  assert.equal((await f('wrong', made)).status, 401);
  // 不用钥匙的设备（开发版 start.ps1 给的名单）：名单上的能进；这台电脑自己的地址写进名单也不算（员工在这台电脑上）
  p.trust = ['127.0.0.1'];
  assert.equal((await f('', made)).status, 401, '这台电脑自己的地址不能免钥匙');
  const nets = os.networkInterfaces; os.networkInterfaces = () => ({});
  try { assert.equal((await f('', made)).status, 200, '名单上的设备不用钥匙'); } finally { os.networkInterfaces = nets; p.trust = []; }
  assert.equal((await f('', made)).status, 401, '不在名单上照样要钥匙');
  assert.equal((await f(key, secret)).status, 404, '不在清单上的不给');
  const ok = await f(key.toUpperCase().replace(/-/g, ' '), made); assert.equal(ok.status, 200); assert.equal(ok.body, 'PNG'); assert.equal(ok.headers['content-type'], 'image/png');
  assert.match((await f(key, page)).headers['content-security-policy'], /sandbox/, '员工做的网页关在沙盒里');
  await assert.rejects(open(`ws://127.0.0.1:${port}/ws?key=wrong`));
  await assert.rejects(open(`ws://127.0.0.1:${port}/ws?key=${key}`, 'http://evil.example'), '别的网站的页面连不上');
  await assert.rejects(open(`ws://127.0.0.1:${port}/ws?key=${key}`), '不带 Origin 的（随手写的脚本）也不认');
  const w = await open(`ws://127.0.0.1:${port}/ws?key=${key}`, base); await wait(50);
  assert.equal(socks.length, 1); assert.equal(socks[0].phone, true); w.close();
  for (let i = 0; i < 20; i++) await f('bad' + i, made);
  assert.equal((await f(key, made)).status, 401, '错 20 次以后连对的也先不给');
  p.lockUntil = 0;
  const again = await p.set(true, true); assert.notEqual(again.key, key, '换钥匙'); assert.equal((await f(key, made)).status, 401, '旧钥匙不能用了');
  assert.equal((await p.set(false)).on, false); await assert.rejects(get(base + '/'), '关了就连不上');
});

test('整个后台：手机能连上、能派活，招人这些不行；游戏照常拿到手机遥控的状态', async t => {
  const dir = tmp(), port = 43000 + process.pid % 9000, pport = port + 1, said = [];
  fs.writeFileSync(path.join(dir, 'phone.json'), JSON.stringify({ on: true, key: 'abcd-efgh-jkmn' }));
  const p = spawn(process.execPath, [path.join(here, '../server.js'), '--mock'], { env: { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'k', OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws'), OFFICE_PHONE_HOST: '127.0.0.1', OFFICE_PHONE_PORT: pport, MOCK_MS: '20' } });
  p.stdout.on('data', d => said.push(d)); p.stderr.on('data', d => said.push(d)); t.after(() => p.kill());
  let game; for (let i = 0; i < 50 && !game; i++) { await wait(200); assert.equal(p.exitCode, null, said.join('')); game = await open(`ws://127.0.0.1:${port}/?key=k`).catch(() => null); }
  const g = []; game.on('message', m => g.push(JSON.parse(m))); await wait(300);
  const ps = g.find(m => m.type === 'phone'); assert.equal(ps?.on, true); assert.equal(ps.url, `http://127.0.0.1:${pport}`); assert.equal(ps.key, '', '旧的明文钥匙换成了指纹，不再显示'); assert.ok(!fs.readFileSync(path.join(dir, 'phone.json'), 'utf8').includes('abcd'));
  game.send(JSON.stringify({ type: 'hire', department: 'claude', name: '麻薯', look: 'cat', desk: { x: 0, z: 0, rot: 0 } })); await wait(400);
  const hired = g.find(m => m.type === 'employee' && m.hired)?.employee; assert.ok(hired, '电脑上能招人');
  const phone = await open(`ws://127.0.0.1:${pport}/ws?key=ABCD EFGH JKMN`, `http://127.0.0.1:${pport}`), got = []; phone.on('message', m => got.push(JSON.parse(m))); await wait(300);
  assert.equal(got[0].type, 'snapshot'); assert.ok(got[0].employees.some(e => e.id === hired.id));
  assert.ok(!got.some(m => m.type === 'phone'), '手机不拿钥匙那一条');
  for (const bad of [{ type: 'hire', department: 'claude' }, { type: 'bye' }, { type: 'reload' }, { type: 'fire', id: hired.id }, { type: 'phone_set', on: false }, { type: 'revoke', text: 'x' }]) phone.send(JSON.stringify(bad));
  await wait(300);
  assert.equal(got.filter(m => m.type === 'problem' && /电脑上做/.test(m.text)).length, 6, '招人、退出、开除、关手机遥控这些手机上做不了');
  assert.equal(p.exitCode, null, '后台还在');
  phone.send(JSON.stringify({ type: 'assign', id: hired.id, text: '从手机派的活', files: [{ path: 'C:/Windows/win.ini' }, { name: '照片.jpg', data: Buffer.from('jpg').toString('base64') }] }));
  for (let i = 0; i < 40 && !got.some(m => m.type === 'employee' && m.employee.task === '从手机派的活'); i++) await wait(100);
  assert.ok(got.some(m => m.type === 'employee' && /从手机派的活/.test(m.employee.task)), '手机派的活开工了，游戏和手机都收到');
  const att = path.join(dir, 'ws', hired.id, '附件'); assert.deepEqual(fs.readdirSync(att), ['照片.jpg'], '只带上拍的照片，电脑上的路径不认');
  phone.send(JSON.stringify({ type: 'detail', id: hired.id })); await wait(300); assert.ok(got.some(m => m.type === 'detail' && m.id === hired.id));
  phone.send(JSON.stringify({ type: 'auto', id: hired.id, on: true })); await wait(300);
  assert.ok(g.some(m => m.type === 'problem' && m.text === `📱 手机上把 ${hired.name} 设成了自动`), '手机上放权，游戏里说一声'); assert.ok(!got.some(m => m.type === 'problem' && /📱/.test(m.text)), '这句只给电脑');
  for (let i = 0; i < 60 && !got.some(m => m.type === 'employee' && m.employee.id === hired.id && m.employee.status === 'done'); i++) await wait(100);      // 等模拟的活交付
  got.length = 0; phone.send(JSON.stringify({ type: 'seen', id: hired.id }));
  for (let i = 0; i < 20 && !got.some(m => m.type === 'employee' && m.employee.id === hired.id && m.employee.status === 'idle'); i++) await wait(100);
  assert.ok(got.some(m => m.type === 'employee' && m.employee.id === hired.id && m.employee.status === 'idle'), '在手机上看过交付：回到空闲，“交付了”消掉（2026-12-28 用户要的）');
  phone.close(); game.close();
});

test('网页里的 Markdown 和文件名', () => {
  const dummy = new Proxy(function () {}, { get: (t, k) => (k === 'addEventListener' ? () => {} : dummy), set: () => true });
  const box = { module: { exports: {} }, document: { getElementById: () => dummy, addEventListener() {} }, window: {}, location: { href: 'http://x/', host: 'x', protocol: 'http:', pathname: '/' }, history: {}, localStorage: { getItem: () => '' }, URL, setTimeout, clearTimeout, console };
  vm.runInNewContext(fs.readFileSync(path.join(web, 'app.js'), 'utf8'), box);
  const { md, find, doing } = box.module.exports;
  const h = md('看 `design\\shots6\\sheet.png` 和 [报告](out/r.pdf)，网址 https://example.com/a 还有 out/fig.png\n<script>alert(1)</script> **粗** `Plan.expand`');
  assert.match(h, /data-file="design\\shots6\\sheet\.png"/); assert.match(h, /data-file="out\/r\.pdf"/); assert.match(h, /data-file="out\/fig\.png"/);
  assert.match(h, /href="https:\/\/example\.com\/a"/); assert.match(h, /<b>粗<\/b>/); assert.match(h, /<code>Plan\.expand<\/code>/);
  assert.ok(!h.includes('<script>'), '模型写的 HTML 只当字显示'); assert.match(h, /&lt;script&gt;/);
  assert.match(md('[x](javascript:alert(1))'), /data-file/, 'javascript: 链接不会变成能跑的链接');
  assert.match(md('| a | b |\n|---|---|\n| 1 | 2 |'), /<table>.*<td>1<\/td>/);
  // 中文文件名（2026-12-30）：不带反引号、不带文件夹的也能点；中文文件夹的路径也行；英文的 Node.js、普通句子、一整句话以 .png 结尾的不算；网址以图片结尾的不被拆坏
  assert.match(md('放在 `D:\\work\\proj\\out\\`\n\n宣传片_横屏_占位预览.mp4'), /<a href="#" data-file="宣传片_横屏_占位预览\.mp4">/);
  assert.match(md('成果：结果图.png，看看'), /：<a href="#" data-file="结果图\.png">结果图\.png<\/a>，/);
  assert.match(md('见 D:\\项目\\图表\\结果图.png 吧'), /data-file="D:\\项目\\图表\\结果图\.png"/);
  for (const plain of ['用 Node.js 跑', '我把结果存成了图片', '这一句很长很长很长很长很长很长很长很长很长很长的结论总结.png']) assert.ok(!md(plain).includes('data-file'), plain);
  assert.equal(md('https://example.com/图.png'), '<p><a href="https://example.com/图.png" target="_blank" rel="noopener">https://example.com/图.png</a></p>');
  assert.equal((md('[报告](out/报告.pdf)').match(/<a /g) ?? []).length, 1, 'markdown 链接里面不再套链接');
  assert.match(md('```\n<b>x</b>\n```'), /<pre><code>&lt;b&gt;x&lt;\/b&gt;<\/code><\/pre>/);
  const list = [{ file: 'C:/ws/design/shots6/sheet.png' }, { file: 'C:/ws/design/shots5/sheet.png' }, { file: 'C:/ws/远程/home/me/fig.pdf', far: '/home/me/fig.pdf' }];
  assert.equal(find(list, 'design\\shots6\\sheet.png'), list[0]); assert.equal(find(list, 'design/shots5/sheet.png'), list[1]);
  assert.equal(find(list, 'sheet.png'), list[0]); assert.equal(find(list, 'x/sheet.png'), null); assert.equal(find(list, '/home/me/fig.pdf'), list[2]); assert.equal(find(list, '/c/ws/design/shots6/sheet.png'), list[0]);
  assert.equal(doing({ id: 'a', presence: 'away' }), '空闲', '手机上下班和在公司一样（2026-12-29）'); assert.equal(doing({ id: 'a', status: 'waiting' }), '✋ 举手等你'); assert.equal(doing({ id: 'a', status: 'working' }), '在忙');
});
