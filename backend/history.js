// 读本机 Claude Code 存下的对话，用来"请回以前的对话"和重启后找回过程记录。只读，不改原文件。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { translate } from './adapters/claude_code.js';
import { fromHistory } from './works.js';
import { tt } from './lang.js';

export const ROOT = path.join(process.env.CLAUDE_CONFIG_DIR ?? path.join(os.homedir(), '.claude'), 'projects');
const PIECE = 256 * 1024;                       // 有的对话上百 MB，只看头尾
function pieces(file, most = PIECE) {
  const fd = fs.openSync(file, 'r');
  try {
    const size = fs.fstatSync(fd).size, read = (n, at) => { const b = Buffer.alloc(n); return b.toString('utf8', 0, fs.readSync(fd, b, 0, n, at)); };
    return { size, head: lines(read(Math.min(most, size), 0)), tail: size > most ? lines(read(most, size - most)) : [] };
  } finally { fs.closeSync(fd); }
}
export const lines = s => s.split('\n').flatMap(l => { try { const m = JSON.parse(l); return m && typeof m === 'object' ? [m] : []; } catch { return []; } });
const said = m => { const c = m.message?.content; return typeof c === 'string' ? c : Array.isArray(c) ? c.filter(x => x.type === 'text').map(x => x.text).join('\n') : ''; };
const plain = s => s.replace(/<(system-reminder|ide_\w+|command-\w+|local-command-\w+)[^>]*>[\s\S]*?<\/\1>/g, '').trim();
const TIER = m => ['haiku', 'sonnet', 'opus', 'fable'].find(t => String(m).includes(t));

export const info = file => describe(pieces(file), path.basename(file, '.jsonl'), fs.statSync(file).mtimeMs);
/** 从对话的头尾两段看出标题、文件夹、模型。别处的对话也用它（places.js） */
export function describe({ head, tail }, id, at) {
  const all = [...head, ...tail], back = [...all].reverse();
  const cwd = all.find(m => m.cwd)?.cwd; if (!cwd) return null;
  const first = head.filter(m => m.type === 'user' && !m.isMeta && !m.isSidechain).map(m => plain(said(m))).find(Boolean);
  const title = back.find(m => m.customTitle)?.customTitle ?? back.find(m => m.aiTitle)?.aiTitle ?? first;
  if (!title) return null;
  const last = back.find(m => m.type === 'assistant' && !m.isSidechain && m.message?.usage && TIER(m.message.model)), u = last?.message.usage;
  return { id, title: title.replace(/\s+/g, ' ').slice(0, 80), cwd, folder: path.win32.basename(cwd) || cwd, at,
    tokens: u ? (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) : 0, model: TIER(last?.message.model) ?? 'sonnet' };
}
export const ID = /^[0-9a-f-]{36}$/;
export function find(id, root = ROOT) {
  if (!ID.test(id ?? '') || !fs.existsSync(root)) return null;
  return fs.readdirSync(root).map(d => path.join(root, d, `${id}.jsonl`)).find(f => fs.existsSync(f)) ?? null;
}
/** 最近的对话，不含员工自己的。文件夹已经不在这台电脑上的，平时不列，只数一数（left.gone）；keep：也列出来，标上 gone，只能看 */
export function list({ root = ROOT, skip = null, max = 150, keep = false, left = {} } = {}) {
  if (!fs.existsSync(root)) return [];
  const files = fs.readdirSync(root, { withFileTypes: true }).filter(d => d.isDirectory()).flatMap(d => fs.readdirSync(path.join(root, d.name)).filter(f => ID.test(f.replace(/\.jsonl$/, '')) && f.endsWith('.jsonl')).map(f => path.join(root, d.name, f)));
  const out = files.flatMap(f => { try { const i = info(f); return i ? [i] : []; } catch { return []; } });
  const under = c => skip && !path.relative(skip, c).startsWith('..') && !path.isAbsolute(path.relative(skip, c));
  const mine = out.filter(i => !under(i.cwd)).map(i => (fs.existsSync(i.cwd) ? i : { ...i, gone: true })); left.gone = mine.filter(i => i.gone).length;
  return mine.filter(i => keep || !i.gone).sort((a, b) => b.at - a.at).slice(0, max);
}
/** 从记录末尾往前取，取到够 turns 轮（老板说一句算一轮）或者够 most 条为止。
 *  只按条数取的话，一轮里读文件、跑命令几百步，就只剩最后一两轮（2026-12-28 老板在面板里翻不到以前的对话） */
export function pick(log, turns = 30, most = 3000) {
  let i = log.length, n = 0, from = -1;
  while (i > 0 && log.length - i < most) { i--; if (log[i].kind === 'task') { if (++n > turns) break; from = i; } }
  return log.slice(n > turns ? from : i);                  // 够了轮数：从第 turns 轮那句话开始；没够：能取多少取多少
}
/** 对话最后一段，翻成过程记录：读尾巴 16 MB（工具输出很占地方，2 MB 只够十来轮；178 MB 的对话读 16 MB 约 60 毫秒），取最近 30 轮 */
export function recent(id, root = ROOT) {
  const f = find(id, root); return f ? pick(replay(pieces(f, 16 * 1024 * 1024), Infinity)) : [];
}
/** 看记录用：多读一些。seen：上次读到多大，没变就只回 { same } */
export function record(id, root = ROOT, seen = 0) {
  const f = find(id, root); if (!f) throw new Error(tt('没有这段对话，刷新一下再看'));
  if (seen && fs.statSync(f).size === seen) return { same: true };
  const p = pieces(f, 2 * 1024 * 1024); return { size: p.size, log: replay(p, 300) };
}
export function replay({ head, tail }, max = 60) {
  const out = [];
  for (const m of tail.length ? tail : head) {
    if (m.isSidechain || m.isMeta) continue;
    const t = Date.parse(m.timestamp) || 0;
    if (m.type === 'user' && plain(said(m))) out.push({ t, kind: 'task', label: plain(said(m)).slice(0, 3000), detail: '' });
    else if (m.type === 'assistant') for (const e of translate({ ...m, parent_tool_use_id: null })) {
      if (e.type === 'text') out.push({ t, kind: 'text', label: e.text, detail: '' });
      else if (e.type === 'activity' && e.tool) out.push({ t, kind: e.kind, label: e.label, detail: '' });
    }
  }
  return out.slice(-max);
}
/** 这段对话（连同它的帮手）做过的图片和文件。own：对话的文件夹是游戏给员工建的专属文件夹时给它（只有那里“新出现的都算”） */
export async function works(id, cwd, root = ROOT, own = '') {
  const f = find(id, root); if (!f) return [];
  const sub = path.join(f.slice(0, -'.jsonl'.length), 'subagents');
  return fromHistory([f, ...(fs.existsSync(sub) ? fs.readdirSync(sub).filter(x => x.endsWith('.jsonl')).map(x => path.join(sub, x)) : [])], cwd, own);
}
