// 以前的 OpenCode 对话：问 OpenCode 自己要。只读，不会改动原来的对话。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { open, openFar } from './adapters/opencode.js';
import { makeTranslate } from './adapters/acp.js';
import { collector } from './works.js';
import { tt } from './lang.js';
import { absOn, pathOf } from './far.js';

// 远程电脑上的（2026-12-29）：far 是那一处（{ name, host, … }），ssh 过去问那边自己装的 OpenCode（`opencode acp`，只读）；start：怎么连过去（测试时换成本机的假程序）。
// 那边的路径是 / 开头的，不在这台电脑上，不查在不在
// 从来没用过 OpenCode 的话，不为了问一句就启动它
const used = () => fs.existsSync(path.join(process.env.XDG_DATA_HOME ?? path.join(os.homedir(), '.local/share'), 'opencode'));
async function using(f, note, far = null, start = undefined) {
  let bad; const broken = new Promise((_, no) => { bad = no; }); broken.catch(() => {});
  const closed = why => bad(new Error(why));
  const link = far ? openFar(far, { note, closed, ...(start ? { start } : {}) }).link : open({ cwd: os.homedir(), note, closed }), late = setTimeout(() => bad(new Error(tt('OpenCode 没有回应'))), far ? 60000 : 30000);
  try { return await Promise.race([f(link.call), broken]); } finally { clearTimeout(late); link.close(); }
}
const info = (s, far = null) => ({ id: s.sessionId, title: String(s.title ?? '').replace(/\s+/g, ' ').trim().slice(0, 80), cwd: s.cwd, folder: (far ? pathOf(far).basename(s.cwd) : path.win32.basename(s.cwd)) || s.cwd, at: Date.parse(s.updatedAt) || 0, tokens: 0, model: '' });

/** 最近的对话，不含员工自己的（skip 下面的） */
export async function list({ skip = null, max = 100, far = null, start } = {}) {
  if (!far && !used()) return { items: [] };
  const P = far ? pathOf(far) : path, under = c => { const r = P.relative(skip ?? '', c); return skip && !r.startsWith('..') && !P.isAbsolute(r); };
  const r = await using(call => call('session/list', {}), undefined, far, start);
  return { items: (r.sessions ?? []).map(s => info(s, far)).filter(i => i.title && i.cwd && !under(i.cwd) && (far ? absOn(far, i.cwd) : fs.existsSync(i.cwd))).sort((a, b) => b.at - a.at).slice(0, max) };
}
const find = async (call, id) => ((await call('session/list', {})).sessions ?? []).find(s => s.sessionId === id);
export const get = (id, far = null, start = undefined) => (far || used() ? using(async call => { const s = await find(call, id); return s ? info(s, far) : null; }, undefined, far, start).catch(() => null) : Promise.resolve(null));

/** 重播整段对话 */
async function replay(id, far = null, start = undefined) {
  const seen = []; let at = 0, cwd = '';
  await using(async call => { const s = await find(call, id); if (!s) throw new Error(tt('找不到这段对话')); at = Date.parse(s.updatedAt) || Date.now(); cwd = s.cwd; await call('session/load', { sessionId: id, cwd: s.cwd, mcpServers: [] }); await new Promise(r => setTimeout(r, 150)); },
    (m, p) => { if (m === 'session/update' && p.sessionId === id) seen.push(p.update); }, far, start);
  return { seen, at, cwd };
}
/** 对话最后一段，翻成过程记录（OpenCode 重播时不带每一步的时间，都算最后更新的时间） */
export async function recent(id, max = 60, far = null, start = undefined) {
  const { seen, at: t } = await replay(id, far, start), tr = makeTranslate(), out = [];
  let asked = '', who = null;
  const put = l => { for (const e of l) if (e.type === 'text' && !e.parent) out.push({ t, kind: 'text', label: e.text, detail: '' }); else if (e.type === 'activity' && e.tool) out.push({ t, kind: e.kind, label: e.label, detail: '' }); };
  const say = () => { if (asked.trim()) out.push({ t, kind: 'task', label: asked.trim().slice(0, 3000), detail: '' }); asked = ''; who = null; };
  for (const u of seen) {
    if (u.sessionUpdate === 'user_message_chunk') { put(tr.flush()); if (who && who !== u.messageId) say(); who = u.messageId; asked += u.content?.text ?? ''; continue; }
    say(); put(tr(u));
  }
  say(); put(tr.flush());
  return out.slice(-max);
}
/** 这段对话写过的文件。far：远程电脑上的，只交回那边的路径 [{ file }]（由 places.fetch 拿回来，见 places.openCodeWorks） */
export async function works(id, far = null, start = undefined) {
  if (far) {
    const { seen, cwd } = await replay(id, far, start), tr = makeTranslate(), files = new Set();
    for (const u of seen) for (const e of tr(u)) if (e.type === 'activity' && ['Write', 'Edit'].includes(e.tool) && e.file) files.add(pathOf(far).resolve(cwd, e.file));
    return [...files].map(file => ({ file }));
  }
  const { seen, cwd } = await replay(id), got = collector(), tr = makeTranslate();
  for (const u of seen) for (const e of tr(u)) if (e.type === 'activity' && ['Write', 'Edit'].includes(e.tool) && e.file) { const f = path.resolve(cwd, e.file); try { got.wrote(f, fs.statSync(f).mtimeMs); } catch { /* 文件不在了 */ } }
  return got.list();
}
