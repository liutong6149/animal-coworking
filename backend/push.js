// 手机遥控的新消息提醒（Web Push，2026-12-29）：只有开发版（tools/start.ps1 拿到了 Tailscale 的 HTTPS 证书）才有，打包版没有。
// iPhone 只有“添加到主屏幕”的 https 网页才收得到推送（iOS 16.4 起）。
// 自己按标准写（RFC 8291 加密、RFC 8292 VAPID 签名），只用 Node 自带的 crypto，不加依赖（常用的 web-push 包是 MPL-2.0）。
// 钥匙对（VAPID）和手机的订阅存在名册旁边的 push.json（开发版是 play\，不进包、不进开源）。推送服务只认几家浏览器厂商的地址，别的不发。
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { tt } from './lang.js';

const b64u = b => Buffer.from(b).toString('base64url'), unb = s => Buffer.from(String(s ?? ''), 'base64url');
// Apple（iPhone、Mac 的 Safari）、Google（Chrome、Android）、Mozilla（Firefox）、微软（Edge）的推送服务
const HOSTS = /(^|\.)(push\.apple\.com|fcm\.googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)$/i;
/** 手机给的订阅是不是正经的：https、厂商的推送服务、钥匙长度对 */
export function okSub(s) {
  try { const u = new URL(s.endpoint); return u.protocol === 'https:' && HOSTS.test(u.hostname) && unb(s.keys.p256dh).length === 65 && unb(s.keys.auth).length === 16; } catch { return false; }
}
/** 一对新的 VAPID 钥匙（P-256）：pub 是 65 字节的公钥，priv 是 32 字节的私钥，都是 base64url */
export function newKeys() { const e = crypto.createECDH('prime256v1'); e.generateKeys(); return { pub: b64u(e.getPublicKey()), priv: b64u(e.getPrivateKey()) }; }
const privKey = ({ pub, priv }) => { const p = unb(pub); return crypto.createPrivateKey({ key: { kty: 'EC', crv: 'P-256', d: priv, x: b64u(p.subarray(1, 33)), y: b64u(p.subarray(33, 65)) }, format: 'jwk' }); };
/** VAPID：告诉推送服务“是这把钥匙的主人在发”（RFC 8292）。12 小时有效 */
export function vapid(endpoint, keys, sub, now = Date.now()) {
  const h = b64u(JSON.stringify({ typ: 'JWT', alg: 'ES256' })), c = b64u(JSON.stringify({ aud: new URL(endpoint).origin, exp: Math.floor(now / 1000) + 12 * 3600, sub }));
  const sig = crypto.sign('sha256', Buffer.from(`${h}.${c}`), { key: privKey(keys), dsaEncoding: 'ieee-p1363' });
  return `vapid t=${h}.${c}.${b64u(sig)}, k=${keys.pub}`;
}
/** 加密成 aes128gcm（RFC 8291）：只有那台手机能解开，推送服务看不到内容。salt、ecdh 测试时可以给定 */
export function encrypt(s, data, { salt = crypto.randomBytes(16), ecdh = null } = {}) {
  const ua = unb(s.keys.p256dh), auth = unb(s.keys.auth), e = ecdh ?? crypto.createECDH('prime256v1'); if (!ecdh) e.generateKeys();
  const as = e.getPublicKey(), kdf = (ikm, salt2, info, n) => Buffer.from(crypto.hkdfSync('sha256', ikm, salt2, info, n));
  const ikm = kdf(e.computeSecret(ua), auth, Buffer.concat([Buffer.from('WebPush: info\0'), ua, as]), 32);
  const cek = kdf(ikm, salt, Buffer.from('Content-Encoding: aes128gcm\0'), 16), nonce = kdf(ikm, salt, Buffer.from('Content-Encoding: nonce\0'), 12);
  const c = crypto.createCipheriv('aes-128-gcm', cek, nonce), body = Buffer.concat([c.update(Buffer.concat([Buffer.from(data), Buffer.from([2])])), c.final(), c.getAuthTag()]);
  const head = Buffer.alloc(21); salt.copy(head, 0); head.writeUInt32BE(4096, 16); head[20] = as.length;
  return Buffer.concat([head, as, body]);
}

export class Push {
  /** file：push.json；send(地址, 请求)：发出去，返回 HTTP 状态（测试时换成假的推送服务）；sub：VAPID 里写的联系方式 */
  constructor(file, { send = (u, o) => fetch(u, o).then(r => r.status), log = () => {}, sub = process.env.OFFICE_PUSH_SUB || 'mailto:animal-office@example.com' } = {}) {
    Object.assign(this, { file, send, log, sub, seen: new Map(), asked: new Set(), out: new Set() });
    try { this.conf = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { this.conf = {}; }
    if (!this.conf.pub || !this.conf.priv) { this.conf = { ...newKeys(), subs: [] }; this.#save(); }
    if (!Array.isArray(this.conf.subs)) this.conf.subs = [];
  }
  #save() { fs.mkdirSync(path.dirname(this.file), { recursive: true }); fs.writeFileSync(this.file, JSON.stringify(this.conf, null, 1), { mode: 0o600 }); }
  /** 给手机网页的公钥（订阅时要） */
  get key() { return this.conf.pub; }
  get count() { return this.conf.subs.length; }
  /** 手机点了“开提醒”：记下它的订阅（同一个地址算一个，最多留 8 个） */
  add(s) {
    if (!okSub(s)) throw new Error(tt('提醒没开成'));
    const one = { endpoint: s.endpoint, keys: { p256dh: s.keys.p256dh, auth: s.keys.auth } };
    this.conf.subs = [...this.conf.subs.filter(x => x.endpoint !== one.endpoint), one].slice(-8); this.#save();
  }
  /** 发给每台开了提醒的手机。手机那边取消了（404、410）就不再发 */
  async notify(msg) {
    const { kind = '', who = '', ...show } = msg, data = JSON.stringify(show).slice(0, 3000), gone = []; let sent = 0;      // kind、who 只用来记日志，不发给手机
    await Promise.all(this.conf.subs.map(async s => {
      try {
        const code = await this.send(s.endpoint, { method: 'POST', headers: { 'Content-Encoding': 'aes128gcm', 'Content-Type': 'application/octet-stream', TTL: '86400', Urgency: 'high', Authorization: vapid(s.endpoint, this.conf, this.sub) }, body: encrypt(s, data) });
        if (code === 404 || code === 410) gone.push(s.endpoint); else if (code >= 400) this.log(`新消息提醒没发出去：${code}`); else sent++;
      } catch (e) { this.log(`新消息提醒没发出去：${e.message}`); }
    }));
    if (gone.length) { this.conf.subs = this.conf.subs.filter(s => !gone.includes(s.endpoint)); this.#save(); }
    if (sent) this.log(`新消息提醒发出：${who || show.title} · ${kind || '提醒'}（${sent} 台手机）`);      // 只记谁、哪一类，不记内容（2026-12-30：查有没有发出去）
  }
  /** 后台的一条消息要不要提醒：员工交付了、出错了、举手等批准、额度用完。返回 { id, title, body } 或 null（id：点开进哪位的对话）。
   *  只看“变成”这样的那一下；第一次见到的员工不算（刚连上时的名单不提醒）。name(purse)：额度是谁家的 */
  watch(m, name = k => k) {
    const short = s => String(s ?? '').replace(/\s+/g, ' ').trim().slice(0, 60);
    if (m.type === 'employee' && m.employee?.id) {
      const e = m.employee, was = this.seen.get(e.id); this.seen.set(e.id, e.status);
      if (was === undefined || was === e.status) return null;
      if (e.status === 'done') return { id: e.id, title: e.name, body: short(e.task) ? tt('交付了：{task}', { task: short(e.task) }) : tt('交付了'), kind: '交付', who: e.name };
      if (e.status === 'error') return { id: e.id, title: e.name, body: tt('出错了'), kind: '出错', who: e.name };
      return null;
    }
    if (m.type === 'ask' && m.ask?.id && !this.asked.has(m.ask.id)) { this.asked.add(m.ask.id); return { id: m.ask.who, title: m.ask.name, body: tt('举手等你批准：{title}', { title: short(m.ask.title) }), kind: '举手', who: m.ask.name }; }
    if (m.type === 'budgets') {
      const now = Object.entries(m.budgets ?? {}).filter(([, b]) => b?.out && (!b.until || b.until > Date.now())).map(([k]) => k), fresh = now.filter(k => !this.out.has(k));
      this.out = new Set(now);
      if (fresh.length) return { id: '', title: tt('动物工友会'), body: tt('{name} 额度用完了', { name: fresh.map(name).join('、') }), kind: '额度用完', who: fresh.map(name).join('、') };
    }
    return null;
  }
}
