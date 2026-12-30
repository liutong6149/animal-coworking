// 员工做出来的东西：从工具调用、命令和旧对话里认出图片和文件，屏幕上翻页看的就是这些。只读，不改任何文件。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';

const TYPES = {
  image: 'png jpg jpeg webp svg gif bmp', pdf: 'pdf', web: 'html htm', video: 'mp4 webm mov mkv', office: 'docx pptx xlsx',
  doc: 'md txt tex csv tsv bib', code: 'py js mjs ts tsx jsx css c h cpp cs rs go java jl m r sh ps1 gd gdshader lua sql json yaml yml toml ipynb',
};
const KIND = new Map(Object.entries(TYPES).flatMap(([k, v]) => v.split(' ').map(x => [x, k])));
const LOOKS = ['image', 'pdf', 'web', 'video', 'office'];            // 一眼能看的，排在文字和代码前面
const SKIP = /[\\/](node_modules|\.git|\.godot|__pycache__|\.?venv|site-packages|\.test_shell|\.claude|附件)([\\/]|$)/i;
export const MAX = 60;
export const kindOf = f => KIND.get(path.extname(f).slice(1).toLowerCase()) ?? null;
export const visual = f => LOOKS.includes(kindOf(f));
const stat = f => { try { const s = fs.statSync(f); return s.isFile() && s.size > 0 ? s : null; } catch { return null; } };

// 命令里常见的几种写法：E:\x、E:/x、/e/x（Git Bash）、~/x、相对路径
export function resolve(p, bases) {
  const g = p.match(/^\/([a-z])\/(.*)$/i);
  const q = g && process.platform === 'win32' ? `${g[1]}:/${g[2]}` : p.startsWith('~/') ? path.join(os.homedir(), p.slice(2)) : p;
  return path.isAbsolute(q) ? [path.resolve(q)] : bases.map(b => path.resolve(b, q));
}
// 先找扩展名，再往回找到这个路径的开头；带空格的路径要有引号
const ENDS = new RegExp(`\\.(?:${[...KIND.keys()].sort((a, b) => b.length - a.length).join('|')})(?![\\w.])`, 'gi'), STOP = /[\s"'`<>|*?(){}[\],;=]/;
function mentions(s) {
  const out = new Set();
  for (const m of s.matchAll(ENDS)) {
    const end = m.index + m[0].length, q = s[end]; let i = m.index;
    if (q === '"' || q === "'") { i = s.lastIndexOf(q, end - 1) + 1; if (i > 0 && m.index - i < 300 && !s.slice(i, end).includes('\n')) out.add(s.slice(i, end).replace(/\\\\/g, '\\')); i = m.index; }
    while (i > 0 && m.index - i < 300 && !STOP.test(s[i - 1])) i--;
    if (i < m.index) out.add(s.slice(i, end).replace(/\\\\/g, '\\'));
  }
  return out;
}
/** 一段话里提到的完整路径（E:\x\y、E:/x、/home/<用户名>/x、~/x，反引号里的可以带空格）：点对话里只写了名字的文件时，按同一条、前几条消息里的文件夹去找（2026-12-30） */
export function pathsIn(text) {
  const s = String(text ?? ''), out = new Set(), tidy = p => p.trim().replace(/[，。、；：,;:)）\]】"'`]+$/, '');
  for (const m of s.matchAll(/`([^`\n]+)`/g)) if (/^([A-Za-z]:[\\/]|\/|~[\\/])/.test(m[1].trim())) out.add(tidy(m[1]));
  for (const m of s.replace(/`[^`\n]+`/g, ' ').matchAll(/(?:^|[\s(（"'`：:])((?:[A-Za-z]:[\\/]|~[\\/]|\/(?!\/))[^\s"'`<>|*?，。；（）()]*)/g)) if (m[1].length > 2) out.add(tidy(m[1]));
  return [...out].filter(Boolean);
}
const cds = s => [...s.matchAll(/(?:^|[\s;&|(])(?:cd|pushd|Set-Location)\s+(?:"([^"\n]+)"|'([^'\n]+)'|([^\s;&|)]+))/g)].map(m => m[1] ?? m[2] ?? m[3]);

/** 一条命令用到的文件夹：当前文件夹，加上 cd 过去的 */
export const basesOf = (command, cwd) => [...new Set([...cds(command).flatMap(d => resolve(d, [cwd])), cwd])];
/** 命令和输出里提到、并且是这次运行之后才有的图片和文件（代码文件多半只是被运行，不算）。
 *  until：翻旧对话时，文件得是那条命令前后改的；后来被别人（别的员工）又改过的不算是这条命令做的（2026-12-30） */
export function made(text, bases, since, until = Infinity) {
  const out = new Set();
  for (const p of mentions(text)) for (const f of resolve(p, bases)) {
    if (kindOf(f) === 'code' || SKIP.test(f)) continue;
    const s = stat(f); if (s && s.mtimeMs >= since - 2000 && s.mtimeMs <= until) { out.add(f); break; }
  }
  return [...out];
}
/** 别处那台电脑上的：一条命令和它的输出里提到的图片和文件（在不在、新不新，到那边再看）。P：那边的路径怎么算（Windows 那边是 path.win32） */
export function named(command, output, cwd, home = '', P = path.posix) {
  // ~ 是那边的家目录：知道在哪才认，不知道就不猜
  const w = P === path.win32, tilde = d => (d === '~' || d.startsWith('~/') || (w && d.startsWith('~\\')) ? (home ? home + d.slice(1) : null) : d);
  const at = p => P.normalize(p), dirs = [...new Set([...cds(command).map(tilde).filter(Boolean).map(d => at(P.resolve(cwd, d))), cwd])], out = new Set();
  for (const p0 of mentions(`${command}\n${output}`)) { const p = tilde(p0); if (p && kindOf(p) !== 'code' && !(w ? /^[a-z]+:\/\//i : /^([a-z]+:\/\/|[A-Za-z]:\\)/).test(p)) for (const d of P.isAbsolute(p) ? [''] : dirs) { const f = d ? P.resolve(d, p) : at(p); if (!SKIP.test(f)) out.add(f); } }
  return [...out];
}
/** 别处的对话记录里做过的、一眼能看的东西（按提到的先后） */
export function mentioned(rows, cwd, home = '', P = path.posix) {
  // 和本机的一样：直接写的、命令做出来的（代码文件除外）、用“发文件给你”发过来的，都算
  const full = f => (P === path.win32 ? /^[A-Za-z]:\\/.test(f) : f.startsWith('/'));
  const out = new Map(), runs = new Map(), add = (f, code = false) => { if (f && full(f) && kindOf(f) && (code || kindOf(f) !== 'code') && !SKIP.test(f)) { out.delete(f); out.set(f, 1); } };
  for (const m of rows) for (const c of Array.isArray(m.message?.content) ? m.message.content : []) {
    if (c.type === 'tool_use' && c.name === 'SendUserFile') for (const f of [c.input?.files ?? []].flat()) { if (typeof f === 'string') add(P.resolve(m.cwd ?? cwd, f), true); }
    else if (c.type === 'tool_use' && /^(Write|Edit|MultiEdit|NotebookEdit)$/.test(c.name)) add(P.resolve(m.cwd ?? cwd, c.input?.file_path ?? c.input?.notebook_path ?? '/'), true);
    else if (c.type === 'tool_use' && c.name === 'Bash') runs.set(c.id, [String(c.input?.command ?? ''), m.cwd ?? cwd]);
    else if (c.type === 'tool_result' && runs.has(c.tool_use_id)) { const [cmd, at] = runs.get(c.tool_use_id); for (const f of named(cmd, typeof c.content === 'string' ? c.content : (c.content ?? []).map(x => x.text ?? '').join('\n'), at, home, P)) add(f); }
  }
  return [...out.keys()];
}
export const skip = f => SKIP.test(f);
/** 文件夹里某段时间内出现的文件 */
export function scan(dir, { from = 0, to = Infinity, deep = 0, keep = visual, left = { n: 3000 } } = {}) {
  let list; try { list = fs.readdirSync(dir, { withFileTypes: true }); } catch { return []; }
  const out = [];
  for (const d of list) {
    if (left.n-- <= 0) break;
    const f = path.join(dir, d.name); if (SKIP.test(f)) continue;
    if (d.isDirectory()) { if (deep > 0) out.push(...scan(f, { from, to, deep: deep - 1, keep, left })); }
    else if (keep(f)) { const s = stat(f); if (s && s.mtimeMs >= from && s.mtimeMs <= to) out.push({ file: f, at: s.mtimeMs }); }
  }
  return out;
}

export const make = (file, task = '', more = {}) => ({ file, name: path.basename(file), kind: kindOf(file) ?? 'other', task, at: Date.now(), ...more });
const same = process.platform === 'win32' ? f => f.toLowerCase() : f => f;
// 命令弄出来的网页多半是下载的资料，排到最后
const loose = f => (kindOf(f) === 'web' ? { loose: 1 } : {});
// 先放 PDF，再放图片，再放别的（用户 2026-12-28 定的）
const group = w => (w.kind === 'pdf' ? 0 : w.kind === 'image' ? 1 : 2);
/** 并进清单：同一个文件只留一条。PDF、图片、其他分三组，每组里最新的在最前。
 *  “新”按文件真正的最后修改时间：后来又被命令重新生成过的，也算新的；文件不在了才用记下的时间 */
export function merge(list, fresh, task = '') {
  const m = new Map(), tie = new Map();             // 同一时刻的：新来的在前（后来的更前），清单里原有的保持原来的次序
  list.forEach((w, i) => tie.set(w, i)); fresh.forEach((w, j) => tie.set(w, -1 - j));
  for (const w of [...list, ...fresh]) { const k = same(w.file), o = m.get(k); if (!o || (w.at ?? 0) >= (o.at ?? 0)) m.set(k, w); }
  const out = [...m.values()].map(w => { const s = stat(w.file), at = s && s.mtimeMs > (w.at ?? 0) + 1000 ? s.mtimeMs : w.at; return { w: at === w.at ? w : { ...w, at }, k: tie.get(w) }; });
  return out.sort((a, b) => group(a.w) - group(b.w) || (b.w.at ?? 0) - (a.w.at ?? 0) || a.k - b.k).map(x => x.w).slice(0, MAX);
}

/** 从旧对话里收集做过的东西：只算有证据是 ta 做的（2026-12-30，老板：别人做的 PDF 挂到了 ta 名下）。
 *  wrote：直接写、发给老板的文件；ran：运行过的命令，命令和输出里提到、而且是那时候才有的；
 *  see（只是看过的图）和“文件夹里这段时间新出现的都算”只在 own 里算：own 是游戏给 ta 建的专属文件夹（workspace/<编号>）。
 *  共用的文件夹（老板自己的项目、放着很多项目的上一级文件夹）不扫：别人同时做的东西会被算进来 */
export function collector({ own = '' } = {}) {
  const got = new Map(), dirs = new Set(), mine = f => !!own && (r => !!r && !r.startsWith('..') && !path.isAbsolute(r))(path.relative(own, f)); let from = Infinity, to = 0;
  const add = (f, at, sent = 0, more = {}) => { const s = at && !SKIP.test(f) && kindOf(f) && stat(f); if (!s) return; const o = got.get(same(f)); got.set(same(f), make(f, '', { at: Math.max(at, o?.at ?? 0), ...(sent || o?.sent ? { sent: 1 } : {}), ...(o ? {} : more) })); dirs.add(path.dirname(f)); };
  return {
    time: t => { if (t) { from = Math.min(from, t); to = Math.max(to, t); } },
    wrote: add,
    ran: (command, output, bases, since, at) => { for (const f of made(`${command}\n${output}`, bases, since, (at || since) + 6e4)) add(f, at, 0, loose(f)); },
    see: (f, t) => { if (kindOf(f) !== 'image' || !mine(f)) return; const s = stat(f); if (s && s.birthtimeMs >= from - 2000) add(f, t); },
    // 脚本生成的图常常不在命令里写名字：ta 自己的文件夹里，做过东西的那几层、这段对话期间出现的图也算（共用的文件夹不扫）
    list: () => { for (const d of dirs) if (mine(d) || same(d) === same(own)) for (const f of scan(d, { from, to: to + 6e4 })) if (!got.has(same(f.file))) add(f.file, f.at, 0, loose(f.file)); return merge([], [...got.values()]); },
  };
}
/** Claude Code 的对话记录；files 是对话文件和它的帮手的记录；own：游戏给 ta 建的专属文件夹（有的话） */
export async function fromHistory(files, cwd, own = '') {
  const got = collector({ own }), runs = new Map();
  for (const file of files) for await (const line of readline.createInterface({ input: fs.createReadStream(file) })) {
    if (!line.includes('"tool_use')) continue;
    let m; try { m = JSON.parse(line); } catch { continue; }
    const t = Date.parse(m.timestamp) || 0, here = m.cwd ?? cwd; got.time(t);
    for (const c of Array.isArray(m.message?.content) ? m.message.content : []) {
      const i = c.input ?? {};
      if (c.type === 'tool_result' && runs.has(c.tool_use_id)) {
        const r = runs.get(c.tool_use_id), text = typeof c.content === 'string' ? c.content : (c.content ?? []).map(x => x.text ?? '').join('\n'); runs.delete(c.tool_use_id);
        got.ran(r.command, text, r.bases, r.t, t);
      } else if (c.type === 'tool_use') {
        if (['Write', 'Edit', 'MultiEdit', 'NotebookEdit'].includes(c.name)) { const f = i.file_path ?? i.notebook_path; if (f) got.wrote(path.resolve(here, f), t); }
        else if (c.name === 'Bash' || c.name === 'PowerShell') runs.set(c.id, { command: String(i.command ?? ''), t, bases: basesOf(String(i.command ?? ''), here) });
        else if (c.name === 'SendUserFile') for (const f of [i.files ?? []].flat()) { if (typeof f === 'string') got.wrote(path.resolve(here, f), t, 1); }
        else if (c.name === 'Read' && i.file_path) got.see(path.resolve(here, i.file_path), t);
      }
    }
  }
  return got.list();
}
