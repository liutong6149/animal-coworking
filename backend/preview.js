// 给文件"拍照"：PDF、网页、视频、Office 文件变成图片，屏幕才能像图片一样显示和翻页。
// 界面要看哪个才拍哪个；拍过的存在 dir 里，文件没变就不重拍。
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { kindOf } from './works.js';
import { tt } from './lang.js';

const PS1 = fileURLToPath(new URL('./page_shot.ps1', import.meta.url)), EACH = 4, KEEP = 1500;
const EDGE = [process.env['ProgramFiles(x86)'], process.env.ProgramFiles].filter(Boolean).map(d => path.join(d, 'Microsoft/Edge/Application/msedge.exe')).find(f => fs.existsSync(f));
const FANCY = /<text|<foreignObject|<filter|<image|<style/i;            // 游戏自带的 SVG 画法不认这些，交给 Edge
/** 这个文件要不要先拍成图 */
export function needsShot(file) {
  if (process.platform !== 'win32') return false;
  const ext = path.extname(file).toLowerCase(), kind = kindOf(file);
  if (ext === '.svg') try { return !!EDGE && FANCY.test(fs.readFileSync(file, 'utf8')); } catch { return false; }
  return ['pdf', 'video', 'office'].includes(kind) || ['.gif', '.bmp'].includes(ext) || (kind === 'web' && !!EDGE);
}

export class Previews {
  #waiting = new Map(); #busy = 0;
  constructor(dir) { this.dir = path.resolve(dir); }
  /** 第 page 页附近的图；{total, pages: {页号: 图片路径}}。拍不成时 total 为 0 */
  get(file, page = 0) {
    file = path.resolve(file); const s = fs.statSync(file), block = Math.floor(Math.max(0, page) / EACH), id = createHash('sha1').update(`${file}|${s.mtimeMs}|${s.size}`).digest('hex').slice(0, 20), out = path.join(this.dir, id);
    const seen = this.#saved(out, block); if (seen) return Promise.resolve(seen);
    const key = `${id}:${block}`; let w = this.#waiting.get(key);
    if (!w) { w = { key, run: () => this.#shoot(file, out, block) }; w.done = new Promise(r => (w.tell = r)); }
    else if (!w.going) this.#waiting.delete(key);
    if (!w.going) this.#waiting.set(key, w);                       // 最后要看的最先拍
    this.#next(); return w.done;
  }
  #saved(out, block) {
    let total; try { total = JSON.parse(fs.readFileSync(`${out}.json`, 'utf8')).total; } catch { return null; }
    const pages = {}; for (let i = block * EACH; i < Math.min(total, (block + 1) * EACH); i++) { const f = `${out}-p${i}.png`; if (!fs.existsSync(f)) return null; pages[i] = f; }
    return { total, pages };
  }
  async #next() {
    if (this.#busy >= 2) return;
    const w = [...this.#waiting.values()].filter(w => !w.going).at(-1); if (!w) return;
    w.going = true; this.#busy++;
    let r = { total: 0, pages: {} }; try { r = await w.run(); } catch { /* 拍不成就显示文件名 */ }
    this.#busy--; this.#waiting.delete(w.key); w.tell(r); this.#next();
  }
  async #shoot(file, out, block) {
    fs.mkdirSync(this.dir, { recursive: true }); this.#tidy();
    let total = 1;
    if (kindOf(file) === 'web') await edge(this.dir, pathToFileURL(file).href, `${out}-p0.png`, 1280, 800);
    else if (path.extname(file).toLowerCase() === '.svg') {
      const m = fs.readFileSync(file, 'utf8').match(/viewBox\s*=\s*["']\s*[-\d.e]+[\s,]+[-\d.e]+[\s,]+([\d.e]+)[\s,]+([\d.e]+)/i), k = m ? Math.min(3, Math.max(0.2, m[2] / m[1])) : 0.75;
      fs.writeFileSync(`${out}.html`, `<body style="margin:0;background:#fff"><img style="display:block;width:100vw;height:100vh;object-fit:contain" src="${pathToFileURL(file).href.replaceAll('"', '%22')}">`);
      await edge(this.dir, pathToFileURL(`${out}.html`).href, `${out}-p0.png`, 1280, Math.round(1280 * k)); fs.rmSync(`${out}.html`, { force: true });
    } else total = Number((await quiet('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', PS1, '-File', file, '-Out', out, '-From', block * EACH, '-Count', EACH])).trim().split(/\s+/).at(-1)) || 0;
    if (total && !fs.existsSync(`${out}-p${block * EACH}.png`)) total = 0;
    fs.writeFileSync(`${out}.json`, JSON.stringify({ total }));
    return this.#saved(out, block) ?? { total: 0, pages: {} };
  }
  #tidy() {                                                        // 只清自己拍的旧图
    const all = fs.readdirSync(this.dir).filter(f => /^[0-9a-f]{20}(-p\d+\.png|\.json)$/.test(f)); if (all.length < KEEP) return;
    for (const { f } of all.map(f => ({ f: path.join(this.dir, f) })).map(x => ({ ...x, t: fs.statSync(x.f).mtimeMs })).sort((a, b) => a.t - b.t).slice(0, KEEP / 3)) fs.rmSync(f, { force: true });
  }
}
function quiet(exe, args, ms = 30000) {
  return new Promise((ok, no) => {
    const p = spawn(exe, args.map(String), { windowsHide: true, stdio: ['ignore', 'pipe', 'ignore'] }); let out = '';
    const t = setTimeout(() => { spawn('taskkill', ['/T', '/F', '/PID', String(p.pid)], { windowsHide: true, stdio: 'ignore' }); }, ms);
    p.stdout.on('data', d => { out += d; }); p.on('error', e => { clearTimeout(t); no(e); }); p.on('close', c => { clearTimeout(t); c === 0 ? ok(out) : no(new Error(tt('退出代码 {c}', { c }))); });
  });
}
// 没有窗口、单独的空白用户资料；所有网络（连本机在内）都指向一个不通的代理，员工写的网页没法借机联网
let turn = Promise.resolve();                                        // 同一份用户资料一次只能开一个
const edge = (dir, url, png, w, h) => (turn = turn.catch(() => {}).then(() => quiet(EDGE, ['--headless=new', '--no-first-run', '--disable-extensions', '--disable-sync', '--disable-background-networking', '--mute-audio', '--hide-scrollbars',
  '--proxy-server=http://127.0.0.1:9', '--proxy-bypass-list=<-loopback>', '--host-resolver-rules=MAP * ~NOTFOUND', '--force-device-scale-factor=1', `--user-data-dir=${path.join(dir, 'edge')}`, `--window-size=${w},${h}`, '--virtual-time-budget=4000', `--screenshot=${png}`, url])));
