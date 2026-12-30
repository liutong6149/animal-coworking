// 一键导出日志（2026-12-30，发布前要有）：玩家报问题时，设置里点“导出日志”，打成一个 zip 放到桌面。
// 放进去的：后台的 log.txt（连同轮转下来的旧的）、游戏的 godot*.log 和 stall.txt、版本、系统、显卡、内存、画质设置、
// 哪几家装了 / 登录了（只有是 / 否）、远程电脑几台（不要地址）。
// 不放：对话内容、员工的任务原文、存档、设置里的私人东西、phone.json、push.json、钥匙。
// 所有文字都过一遍 scrub()：家目录换成 ~，用户名、电脑名、邮箱、Tailscale 地址和名字、局域网地址、ssh 主机名和用户名、会话编号、钥匙换成占位。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';

const esc = s => String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const word = s => `(?<![A-Za-z0-9])${esc(s)}(?![A-Za-z0-9])`;
/** 家目录的几种写法：C:\Users\<用户名>、C:/Users/<用户名>、JSON 里的 C:\\Users\\<用户名>、Git Bash 的 /c/Users/<用户名> */
function homes(h) {
  if (!h) return [];
  const f = h.replace(/\\/g, '/'), out = new Set([h, f, h.replace(/\\/g, '\\\\')]);
  const d = /^([A-Za-z]):\//.exec(f); if (d) out.add(`/${d[1].toLowerCase()}${f.slice(2)}`);
  return [...out].sort((a, b) => b.length - a.length);
}
/** 这台电脑上要藏起来的东西。remotes：远程电脑（{ name, host }）；keys：钥匙原文 */
export function secrets({ env = process.env, remotes = [], keys = [] } = {}) {
  let user = ''; try { user = os.userInfo().username; } catch { /* 拿不到就算了 */ }
  return { home: os.homedir(), users: [user, env.USERNAME, env.USER, env.LOGNAME].filter(Boolean), hosts: [os.hostname(), env.COMPUTERNAME].filter(Boolean),
    remotes: remotes.filter(r => r?.host || r?.name).map(r => ({ name: r.name ?? '', host: r.host ?? '' })), keys: [env.OFFICE_KEY, ...keys].filter(k => k && String(k).length >= 6) };
}
/** 脱敏：给玩家报问题用的日志里，认得出人、认得出电脑的东西都换成占位 */
export function scrub(text, s = secrets()) {
  let t = String(text ?? '');
  const sub = (re, to) => { t = t.replace(re, to); };
  for (const k of s.keys ?? []) sub(new RegExp(esc(k), 'gi'), '<key>');
  const hs = homes(s.home); if (hs.length) sub(new RegExp(hs.map(esc).join('|'), 'gi'), '~');
  for (const r of s.remotes ?? []) {                                         // 远程电脑：me@box、box、me，还有玩家起的名字
    const [u, h] = r.host.includes('@') ? r.host.split('@') : ['', r.host];
    for (const [x, to] of [[r.host, '<remote>'], [h, '<remote>'], [r.name, '<remote>'], [u, '<remote-user>']]) if (x && (x.length >= 3 || (x.length >= 2 && /[^\x00-\x7f]/.test(x)))) sub(new RegExp(word(x), 'gi'), to);      // 中文的名字两个字就算
  }
  sub(/[\w.-]+\.ts\.net\b/gi, '<tailscale-name>');
  sub(/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/g, '<email>');
  sub(/\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}\b/g, '<tailscale-ip>');
  sub(/\b(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b/g, '<lan-ip>');
  sub(/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi, '<id>');      // Claude Code、Codex 的会话编号
  sub(/\bses_[A-Za-z0-9]{8,}\b/g, '<id>');                                  // OpenCode 的会话编号
  sub(/([?&](?:key|k)=)[^&\s"'<>]+/gi, '$1<key>');                           // 地址里带的钥匙
  sub(/\b[0-9a-f]{32}\b/gi, '<key>');                                        // OFFICE_KEY 这种 32 位的
  sub(/\b[2-9a-hjkmnp-z]{4}-[2-9a-hjkmnp-z]{4}-[2-9a-hjkmnp-z]{4}\b/g, '<key>');      // 手机遥控的钥匙（ab3d-7fgh-k2mn）
  for (const x of [...new Set([...(s.users ?? []), ...(s.hosts ?? [])])].filter(x => String(x).length >= 3).sort((a, b) => b.length - a.length))
    sub(new RegExp(word(x), 'gi'), (s.users ?? []).includes(x) ? '<user>' : '<pc>');
  return t;
}

// ---- 一个小的 zip（deflate），不加依赖
const CRC = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc32 = b => { let c = 0xffffffff; for (const x of b) c = CRC[(c ^ x) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
/** files：[{ name, data }] → zip 的内容（文件名按 UTF-8） */
export function zip(files, when = new Date()) {
  const dt = ((when.getHours() << 11) | (when.getMinutes() << 5) | (when.getSeconds() >> 1)) & 0xffff, dd = (((when.getFullYear() - 1980) << 9) | ((when.getMonth() + 1) << 5) | when.getDate()) & 0xffff;
  const parts = [], dir = []; let at = 0;
  for (const f of files) {
    const name = Buffer.from(f.name, 'utf8'), raw = Buffer.isBuffer(f.data) ? f.data : Buffer.from(String(f.data), 'utf8'), body = zlib.deflateRawSync(raw), crc = crc32(raw);
    const head = Buffer.alloc(30); head.writeUInt32LE(0x04034b50, 0); head.writeUInt16LE(20, 4); head.writeUInt16LE(0x0800, 6); head.writeUInt16LE(8, 8); head.writeUInt16LE(dt, 10); head.writeUInt16LE(dd, 12);
    head.writeUInt32LE(crc, 14); head.writeUInt32LE(body.length, 18); head.writeUInt32LE(raw.length, 22); head.writeUInt16LE(name.length, 26);
    const c = Buffer.alloc(46); c.writeUInt32LE(0x02014b50, 0); c.writeUInt16LE(20, 4); c.writeUInt16LE(20, 6); c.writeUInt16LE(0x0800, 8); c.writeUInt16LE(8, 10); c.writeUInt16LE(dt, 12); c.writeUInt16LE(dd, 14);
    c.writeUInt32LE(crc, 16); c.writeUInt32LE(body.length, 20); c.writeUInt32LE(raw.length, 24); c.writeUInt16LE(name.length, 28); c.writeUInt32LE(at, 42);
    parts.push(head, name, body); dir.push(c, name); at += 30 + name.length + body.length;
  }
  const cd = Buffer.concat(dir), end = Buffer.alloc(22); end.writeUInt32LE(0x06054b50, 0); end.writeUInt16LE(files.length, 8); end.writeUInt16LE(files.length, 10); end.writeUInt32LE(cd.length, 12); end.writeUInt32LE(at, 16);
  return Buffer.concat([...parts, cd, end]);
}

const MAX = 2e6;                                                             // 每个日志最多放最后 2 MB
const tail = f => { try { const st = fs.statSync(f); if (!st.isFile()) return null; const fd = fs.openSync(f, 'r'), n = Math.min(st.size, MAX), b = Buffer.alloc(n); fs.readSync(fd, b, 0, n, st.size - n); fs.closeSync(fd); return b.toString('utf8'); } catch { return null; } };
const isDir = d => { try { return !!d && fs.statSync(d).isDirectory(); } catch { return false; } };
/** 要放进去的文件：后台的 log.txt、log.old.txt（home：存档那个文件夹），游戏日志文件夹里的 godot*.log（最新的 5 个）和 stall.txt。只认这几种名字 */
export function gather({ home = '', gameLogs = '' } = {}) {
  const out = [];
  for (const n of ['log.txt', 'log.old.txt']) { const t = home && tail(path.join(home, n)); if (t != null) out.push({ name: `backend/${n}`, text: t }); }
  let names = []; try { names = fs.readdirSync(gameLogs); } catch { /* 没有 */ }
  const godot = names.filter(n => /^godot.*\.log$/i.test(n)).map(n => ({ n, at: fs.statSync(path.join(gameLogs, n)).mtimeMs })).sort((a, b) => b.at - a.at).slice(0, 5).map(x => x.n);
  for (const n of [...godot, ...names.filter(n => /^stall\.txt$/i.test(n))]) { const t = tail(path.join(gameLogs, n)); if (t != null) out.push({ name: `game/${n}`, text: t }); }
  return out;
}
/** 打包、脱敏、放到桌面（desktop 不在就放家目录下的 Desktop，再不行放 home）。返回 zip 的完整路径 */
export function exportLogs({ home = '', gameLogs = '', desktop = '', info = {}, secret = secrets(), now = new Date() } = {}) {
  const files = gather({ home, gameLogs }), list = { ...info, files: files.map(f => f.name) };
  const entries = [{ name: 'info.json', data: scrub(JSON.stringify(list, null, 1), secret) }, ...files.map(f => ({ name: f.name, data: scrub(f.text, secret) }))];
  const where = [desktop, path.join(os.homedir(), 'Desktop'), home, os.tmpdir()].find(isDir), p2 = n => String(n).padStart(2, '0');
  const file = path.join(where, `AnimalCoworking-logs-${now.getFullYear()}${p2(now.getMonth() + 1)}${p2(now.getDate())}-${p2(now.getHours())}${p2(now.getMinutes())}${p2(now.getSeconds())}.zip`);
  fs.writeFileSync(file, zip(entries, now));
  return file;
}
