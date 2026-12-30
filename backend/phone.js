// 手机遥控：手机通过 Tailscale 打开电脑上的一个小网页（web/），在上面看员工、说话、批请示。
// 只在 Tailscale 的地址上开（100.64.0.0/10），不开给局域网和外网；要在设置里打开才有，设置存在 phone.json。
// 网页本身谁都能打开（里面什么都没有），连上来指挥员工、看文件都要钥匙；钥匙错太多次先关一会儿。
// 开发版（tools/start.ps1）会给 Tailscale 的 HTTPS 证书（2026-12-29）：有就用 https（同一个口，地址是证书上的名字），还能开新消息提醒（push.js）；
// 证书没有、读不了、过期了，照旧 http，在日志里说一句。打包版没有证书，就是 http、没有提醒。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import https from 'node:https';
import { randomInt, randomBytes, scryptSync, timingSafeEqual, X509Certificate } from 'node:crypto';
import { WebSocketServer } from 'ws';
import { qr } from './qr.js';
import { tt, N, LANGS, readTable } from './lang.js';
import { Push } from './push.js';

export const PORT = 8762;
/** 这台电脑在 Tailscale 里的地址；没装、没连上返回 null */
export function tailscaleIp(nets = os.networkInterfaces()) {
  for (const list of Object.values(nets)) for (const a of list ?? []) if (a.family === 'IPv4' && /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(a.address)) return a.address;
  return null;
}
/** 钥匙：12 个好认的字母数字（不用 0 O 1 I L），三段，手机上好输 */
export function newKey() {
  const abc = '23456789abcdefghjkmnpqrstuvwxyz';
  const s = Array.from({ length: 12 }, () => abc[randomInt(abc.length)]).join('');
  return `${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8)}`;
}
const norm = k => String(k ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');
// phone.json 里只存钥匙的指纹，不存钥匙本身：员工能读文件、能跑命令，读到了也连不上手机口、批不了自己的请示
const print = (k, salt) => scryptSync(norm(k), Buffer.from(salt, 'hex'), 32).toString('hex');

// 手机能发的消息：说话、叫停、批请示、看记录、刷新做过的东西、看过交付（seen：消掉“交付了”）。招人、开除、盖房间、退出这些只在电脑上做
export const ALLOWED = new Set(['assign', 'stop', 'answer', 'detail', 'works_refresh', 'auto', 'presence', 'seen', 'push_sub', 'ping']);      // push_sub：点了“开提醒”，交来订阅；ping：网页回到前台时问一声连接还活着没有（回 pong）
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json; charset=utf-8', '.webmanifest': 'application/manifest+json' };
const FILE_TYPES = { ...TYPES, '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.gif': 'image/gif', '.webp': 'image/webp', '.bmp': 'image/bmp', '.pdf': 'application/pdf', '.htm': 'text/html; charset=utf-8', '.mp4': 'video/mp4', '.webm': 'video/webm', '.mov': 'video/quicktime' };

export class Phone {
  /** settings：phone.json 的位置；web：网页文件夹；owns(file)：这个文件是不是员工做的（只给这些）；
   *  onSocket(ws)：连上了、钥匙对，交给 server.js 收发；host：测试时用 127.0.0.1；
   *  tls：{ cert, key } 证书和私钥文件（只有开发版给）；pushFile：新消息提醒的钥匙对和订阅存在哪；pushSend：测试时换成假的推送服务 */
  constructor({ settings, web, owns, onSocket, host = null, port = PORT, log = () => {}, tls = null, pushFile = '', pushSend = null }) {
    Object.assign(this, { settings, web, owns, onSocket, host, port, log, tls, pushFile, pushSend, secure: false, name: '', push: null });
    this.conf = this.#read(); this.server = null; this.why = null; this.wrong = 0; this.lockUntil = 0;
    this.trust = (process.env.OFFICE_PHONE_TRUST ?? '').split(/[\s,]+/).filter(Boolean);      // 不用钥匙的设备（只有开发用的 start.ps1 会给，2026-12-29）：老板自己手机的 Tailscale 地址
    this.key = ''; this.good = new Set();          // 钥匙本身只在这次开着时记在内存里（刚打开、刚换的时候给设置页看）；good：对过的，不用每次都算
    if (this.conf.key) { this.#lock(this.conf.key); delete this.conf.key; this.#write(); }      // 以前直接存的钥匙：换成指纹
  }
  #lock(k) { this.conf.salt = randomBytes(16).toString('hex'); this.conf.print = print(k, this.conf.salt); this.good = new Set([norm(k)]); }
  #fresh() { this.key = newKey(); this.#lock(this.key); }
  #read() { try { return JSON.parse(fs.readFileSync(this.settings, 'utf8')); } catch { return { on: false }; } }
  #write() { fs.mkdirSync(path.dirname(this.settings), { recursive: true }); fs.writeFileSync(this.settings, JSON.stringify(this.conf, null, 1)); }
  /** 给游戏设置页看：开没开、地址、钥匙、出了什么问题 */
  /** 出了什么问题：记下原文和占位，要看的时候按现在的语言翻（后台开门时还不知道游戏用什么语言） */
  get error() { return this.why ? tt(...this.why) : ''; }
  state() {
    const at = this.server && this.addr;
    const url = at ? `${this.secure ? 'https' : 'http'}://${this.secure && this.name ? this.name : at}:${this.port}` : '', key = this.conf.on ? this.key : '';
    return { type: 'phone', on: !!this.conf.on, url, key, paired: !!this.conf.print, error: this.error, qr: url ? qr(key ? `${url}/?k=${key}` : `${url}/`) : null };      // 二维码：刚换的钥匙也带上，扫一下就连上
  }
  /** 打开 / 关掉；again：换一把新钥匙（以前记住钥匙的手机要重新输） */
  async set(on, again = false) {
    if (on && (!this.conf.print || again)) this.#fresh();
    this.conf.on = !!on; this.#write();
    await this.stop(); if (on) await this.start();
    return this.state();
  }
  async start() {
    this.why = null;
    if (!this.conf.on) return;
    if (!this.conf.print) { this.#fresh(); this.#write(); }
    const addr = this.host ?? tailscaleIp();
    if (!addr) { this.why = [N('这台电脑现在没连上 Tailscale：连上以后在设置里再打开一次')]; return; }
    this.addr = addr;
    const tls = this.#cert(); this.secure = !!tls;
    if (tls && this.pushFile && !this.push) try { this.push = new Push(this.pushFile, { log: this.log, ...(this.pushSend ? { send: this.pushSend } : {}) }); } catch (e) { this.log(`新消息提醒开不了：${e.message}`); }
    const server = tls ? https.createServer(tls, (req, res) => this.#http(req, res)) : http.createServer((req, res) => this.#http(req, res));
    const wss = new WebSocketServer({ noServer: true, maxPayload: 60e6 });
    server.on('upgrade', (req, sock, head) => {
      if (!this.#ok(req, new URL(req.url, 'http://x').searchParams.get('key')) || !this.#sameSite(req)) { sock.write('HTTP/1.1 401 Unauthorized\r\n\r\n'); return sock.destroy(); }
      wss.handleUpgrade(req, sock, head, ws => { ws.phone = true; this.onSocket(ws); if (this.secure && this.push) ws.send(JSON.stringify({ type: 'push', key: this.push.key })); });      // https 才有提醒：给网页订阅用的公钥
    });
    await new Promise(ok => { server.once('error', e => { this.why = e.code === 'EADDRINUSE' ? [N('端口 {port} 被别的程序占着'), { port: this.port }] : [N('手机遥控没开起来：{message}'), { message: e.message }]; ok(); }); server.listen(this.port, addr, () => { this.server = server; this.wss = wss; this.log(`手机遥控 ${this.state().url}`); ok(); }); });
  }
  /** 证书：给了、读得到、没过期才用，返回 { cert, key }；名字（地址里用）从证书上读。不行就说一句，照旧 http */
  #cert() {
    if (!this.tls) return null;
    try {
      const cert = fs.readFileSync(this.tls.cert), key = fs.readFileSync(this.tls.key), x = new X509Certificate(cert);
      if (Date.parse(x.validTo) < Date.now()) throw new Error(tt('证书过期了'));
      this.name = (x.subjectAltName ?? '').match(/DNS:([^,\s]+)/)?.[1] ?? '';
      return { cert, key };
    } catch (e) { this.log(`手机遥控：没用上 HTTPS 证书（${e.code === 'ENOENT' ? 'Tailscale 后台的 HTTPS 还没打开，或者还没拿到证书' : e.message}），先用 http，没有新消息提醒`); this.name = ''; return null; }
  }
  /** 手机点了“开提醒”交来的订阅 */
  subscribe(sub) { if (!this.secure || !this.push) throw new Error(tt('提醒没开成')); this.push.add(sub); }
  /** 后台的消息：该提醒的就推给开了提醒的手机（只有 https 时有） */
  alert(m, name) { if (!this.secure || !this.push?.count) { this.push?.watch(m, name); return; } const a = this.push.watch(m, name); if (a) this.push.notify(a).catch(() => {}); }
  async stop() {
    if (!this.server) return;
    for (const c of this.wss.clients) c.terminate();
    await new Promise(ok => { this.server.close(() => ok()); this.server.closeAllConnections(); }); this.server = null;
  }
  // 钥匙对不对；错太多次（20 次）关 10 分钟，挡住乱试
  #ok(req, k) {
    if (this.#trusted(req)) return true;
    if (Date.now() < this.lockUntil) return false;
    const n = norm(k);
    if (n && (this.good.has(n) || (this.conf.print && timingSafeEqual(Buffer.from(print(n, this.conf.salt), 'hex'), Buffer.from(this.conf.print, 'hex'))))) { this.good.add(n); this.wrong = 0; return true; }
    if (++this.wrong >= 20) { this.wrong = 0; this.lockUntil = Date.now() + 600000; this.log('手机遥控：钥匙错太多次，关 10 分钟'); }
    return false;
  }
  // 网页只能是从这里打开的那一页（Origin 和 Host 对得上），别的网站的页面连不上来
  /** 从信得过的设备来的。这台电脑自己的地址永远不算：员工就在这台电脑上跑，不能不用钥匙连进来批自己的请示 */
  #trusted(req) {
    const a = String(req.socket?.remoteAddress ?? '').replace(/^::ffff:/, '');
    return !!a && this.trust.includes(a) && !Object.values(os.networkInterfaces()).flat().some(n => n?.address === a);
  }
  #sameSite(req) { const o = req.headers.origin; return !!o && o === `${this.secure ? 'https' : 'http'}://${req.headers.host}`; }      // 浏览器一定带 Origin；不带的（随手写的脚本）不认
  #http(req, res) {
    const u = new URL(req.url, 'http://x'), no = (code, text) => { res.writeHead(code, { 'Content-Type': 'text/plain; charset=utf-8' }); res.end(text); };
    if (req.method !== 'GET' && req.method !== 'HEAD') return no(405, tt('不支持'));
    if (u.pathname === '/lang.json') {                       // 网页的英文表（公开的字，不用钥匙）；只认 LANGS 里的，不能拿它去读别的文件
      const l = u.searchParams.get('l'), body = JSON.stringify(LANGS.includes(l) ? readTable(l, 'web') : {});
      res.writeHead(200, { 'Content-Type': TYPES['.json'], 'Cache-Control': 'no-cache', 'X-Content-Type-Options': 'nosniff' });
      return res.end(req.method === 'HEAD' ? undefined : body);
    }
    if (u.pathname === '/file') {                           // 员工做的文件：要钥匙，只给清单上的
      if (!this.#ok(req, u.searchParams.get('key'))) return no(401, tt('钥匙不对'));
      const f = u.searchParams.get('f') ?? '';
      if (!this.owns(f)) return no(404, tt('不在做过的东西里'));
      let st; try { st = fs.statSync(f); } catch { return no(404, tt('文件不见了')); }
      const type = FILE_TYPES[path.extname(f).toLowerCase()] ?? 'text/plain; charset=utf-8';
      if (!st.isFile() || st.size > (type.startsWith('video/') ? 4e9 : 200e6)) return no(404, tt('太大或不是文件'));
      const page = /\.(html?|svg)$/i.test(f);                // 员工做的网页、SVG 关在沙盒里：不能读这个网站记下的钥匙
      // 按段给（Range）：iPhone 的 Safari 放视频一定要（2026-12-30）；不要段的照旧整个给
      const r = /^bytes=(\d*)-(\d*)$/.exec(String(req.headers.range ?? '').trim()); let from = 0, to = st.size - 1;
      if (r && (r[1] || r[2])) {
        from = r[1] ? Number(r[1]) : Math.max(0, st.size - Number(r[2])); to = r[1] && r[2] ? Math.min(Number(r[2]), st.size - 1) : st.size - 1;
        if (from > to || from >= st.size) { res.writeHead(416, { 'Content-Range': `bytes */${st.size}` }); return res.end(); }
      }
      const part = !!r && (r[1] || r[2]);
      res.writeHead(part ? 206 : 200, { 'Content-Type': type, 'Content-Length': st.size ? to - from + 1 : 0, 'Accept-Ranges': 'bytes', ...(part ? { 'Content-Range': `bytes ${from}-${to}/${st.size}` } : {}), 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...(page ? { 'Content-Security-Policy': 'sandbox allow-scripts' } : {}), 'Content-Disposition': `inline; filename*=UTF-8''${encodeURIComponent(path.basename(f))}` });
      if (req.method === 'HEAD' || !st.size) return res.end();
      return fs.createReadStream(f, { start: from, end: to }).pipe(res);
    }
    const name = u.pathname === '/' ? 'index.html' : u.pathname.slice(1);
    if (!/^[\w.-]+$/.test(name)) return no(404, tt('没有'));     // 只给 web/ 下面的一层文件，不能往外走
    const f = path.join(this.web, name), type = TYPES[path.extname(name)];
    if (!type || !fs.existsSync(f)) return no(404, tt('没有'));
    res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-cache', 'X-Content-Type-Options': 'nosniff' });
    let body = fs.readFileSync(f);
    if (name === 'manifest.webmanifest') { const m = JSON.parse(body); m.name = m.short_name = tt('动物工友会'); body = JSON.stringify(m); }      // 加到主屏幕时的名字跟着语言（英文是 Animal Coworking）
    res.end(req.method === 'HEAD' ? undefined : body);
  }
}
