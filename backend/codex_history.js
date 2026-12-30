// 以前的 Codex 对话：问 Codex 自己要（不直接读它的文件）。只读，不会改动原来的对话。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { open, budget } from './adapters/codex_link.js';
import { makeTranslate, plain } from './adapters/codex.js';
import { collector, basesOf } from './works.js';
import { tt } from './lang.js';
import { isWin, pathOf } from './far.js';

/** 开一条连接，用完就关。home：另一个 Codex 文件夹（不填就是 Codex 自己默认的）；far：远程电脑 / WSL（ssh 过去问那边的 Codex，见 codex_link），start 测试用 */
export async function using(f, ms = 30000, home = '', far = null, start = null) {
  let bad; const broken = new Promise((_, no) => { bad = no; }); broken.catch(() => {});
  const link = far ? open({ cwd: '~', far, home, ...(start ? { start } : {}), closed: why => bad(new Error(why)) })
    : open({ cwd: os.homedir(), ...(home ? { env: { ...process.env, CODEX_HOME: home } } : {}), closed: why => bad(new Error(why)) });
  const late = setTimeout(() => bad(new Error(tt('Codex 没有回应'))), ms);
  try { return await Promise.race([f(link.call, t => new Promise(r => setTimeout(r, t))), broken]); } finally { clearTimeout(late); link.close(); }
}
const TIER = m => (/luna|mini|nano/.test(m) ? 'luna' : /astra/.test(m) ? 'astra' : 'sol');
const info = t => { const title = String(t.name || t.preview || '').replace(/\s+/g, ' ').trim().slice(0, 80); return title && { id: t.id, title, cwd: t.cwd, folder: path.win32.basename(t.cwd) || t.cwd, at: t.updatedAt * 1000, tokens: 0, model: TIER(t.model ?? '') }; };

/** 最近的对话，不含员工自己的；顺便带回额度 */
export const list = ({ skip = null, max = 100, home = '', keep = false, left = {}, far = null, start = null } = {}) => using(async call => {
  const [r, q] = await Promise.all([call('thread/list', { limit: max, sortKey: 'updated_at' }), call('account/rateLimits/read', {}).catch(() => null)]);
  const under = c => skip && (far ? (isWin(far) ? (r => !!r && !r.startsWith('..') && !path.win32.isAbsolute(r))(path.win32.relative(skip, String(c))) : String(c).startsWith(`${skip}/`)) : !path.relative(skip, c).startsWith('..') && !path.isAbsolute(path.relative(skip, c)));      // 员工自己文件夹里的不算以前的对话
  const all = r.data.map(t => { const i = info(t); if (i) i.recent = (t.recencyAt ?? t.updatedAt ?? 0) * 1000; return i; }).filter(i => i && !under(i.cwd)).map(i => (far || fs.existsSync(i.cwd) ? i : { ...i, gone: true })), items = all.filter(i => keep || !i.gone); left.gone = all.filter(i => i.gone).length;      // 远程的文件夹在那边，这里不查
  // 别处占着的：Codex 桌面版打开过的对话会一直被它占着（关了窗口也是），同一段对话只许一个程序写。
  // 试着接管一下（不写任何东西，马上放开）：被拒就是占着。只看最近的 15 段
  for (const i of items.slice(0, 15)) {
    try { await call('thread/resume', { threadId: i.id, excludeTurns: true }); await call('thread/unsubscribe', { threadId: i.id }).catch(() => {}); }
    catch (e) { if (/active writer/i.test(e.message)) i.open = true; }
  }
  for (const i of items) delete i.recent;
  return { items, budget: q && budget(q.rateLimits) };
}, 30000, home, far, start);
export const get = (id, home = '', far = null, start = null) => using(async call => { const t = info((await call('thread/read', { threadId: id })).thread); return t || null; }, 30000, home, far, start).catch(() => null);

async function items(call, id, max) {
  const out = []; let cursor = null;
  while (out.length < max) {
    const r = await call('thread/items/list', { threadId: id, limit: Math.min(200, max - out.length), sortDirection: 'desc', ...(cursor ? { cursor } : {}) });
    out.push(...r.data); cursor = r.nextCursor; if (!cursor || !r.data.length) break;
  }
  return out.reverse();
}
/** 对话最后一段，翻成过程记录 */
export const recent = (id, max = 60, home = '', far = null, start = null) => using(async call => {
  const translate = makeTranslate(id, { read: () => '' }), out = [];
  for (const { item: i, startedAtMs: t } of await items(call, id, max)) {
    if (i.type === 'userMessage') { const s = i.content.map(c => c.text ?? '').join('\n').trim(); if (s) out.push({ t, kind: 'task', label: s.slice(0, 3000), detail: '' }); continue; }
    for (const m of ['item/started', 'item/completed']) for (const e of translate(m, { item: i, threadId: id })) {
      if (e.type === 'text') out.push({ t, kind: 'text', label: e.text, detail: '' });
      else if (e.type === 'activity' && e.tool) out.push({ t, kind: e.kind, label: e.label, detail: '' });
    }
  }
  return out.slice(-max);
}, 30000, home, far, start);
/** 这段对话做过的图片和文件 */
export const works = (id, cwd, home = '', far = null, start = null) => using(async call => {
  const path_ = far ? pathOf(far) : path;                    // 远程的是那边的路径（Windows 那边是 C:\…）
  if (far) {                                                 // 远程的：文件在那边，这里查不到；先列出写过、生成过的，拿回来的时候再看在不在
    const m = new Map();
    for (const { item: i, startedAtMs: a, completedAtMs: b } of await items(call, id, 2000)) {
      const t = b ?? a ?? 0, add = f => { if (f) m.set(f, { file: f, at: Math.max(t, m.get(f)?.at ?? 0) }); };
      if (i.type === 'fileChange' && i.status === 'completed') for (const c of i.changes) { if (c.kind?.type !== 'delete') add(path_.resolve(cwd, c.kind?.move_path || c.path)); }
      else if (i.type === 'imageGeneration' && i.savedPath) add(i.savedPath);
    }
    return [...m.values()].sort((x, y) => x.at - y.at);
  }
  const got = collector();
  for (const { item: i, startedAtMs: a, completedAtMs: b } of await items(call, id, 2000)) {
    const t = b ?? a ?? 0; got.time(a); got.time(t);
    if (i.type === 'fileChange' && i.status === 'completed') for (const c of i.changes) { if (c.kind?.type !== 'delete') got.wrote(path_.resolve(cwd, c.kind?.move_path || c.path), t); }
    else if (i.type === 'imageGeneration' && i.savedPath) got.wrote(i.savedPath, t, 1);
    else if (i.type === 'imageView') got.see(path_.resolve(cwd, i.path), t);
    else if (i.type === 'commandExecution') { const c = plain(i.command, i.commandActions); got.ran(c, i.aggregatedOutput ?? '', basesOf(c, i.cwd || cwd), a ?? t, t); }
  }
  return got.list();
}, 30000, home, far, start);
