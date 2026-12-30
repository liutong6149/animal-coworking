// 把副本里新说的话接回原来的 Claude Code 对话（游戏退出时、下次开门时各看一次）。
// 副本沿用原对话每条消息的编号，新消息正好接在原来最后一条后面，所以只要把新的几条添到原文件末尾。
// 对话文件是 Claude Code 的内部格式，随版本会变。所以规矩是：先备份、只在末尾添、不改旧内容；
// 原对话在别处改过、正开着、或者有一点看不懂，就一个字都不写。
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { find, ROOT } from './history.js';
import { findClaude } from './adapters/claude_code.js';
import { tt } from './lang.js';

const TALK = new Set(['user', 'assistant', 'system', 'attachment']);           // 认识的消息种类
// 有的文件最后一行没有换行；真没写完的那半行放进 half
const read = f => {
  const b = fs.readFileSync(f), l = b.toString('utf8').split('\n'), end = l.pop(), rows = l.filter(Boolean).map(x => JSON.parse(x)); let half = false;
  if (end) try { rows.push(JSON.parse(end)); } catch { half = true; }
  return { size: b.length, rows, half, gap: end ? '\n' : '' };
};
const talk = rows => rows.filter(m => m.uuid && !m.isSidechain);
/** 是老板说的话，不是工具的结果 */
const asked = m => m.type === 'user' && !m.isMeta && (typeof m.message?.content === 'string' || m.message?.content?.some?.(c => c.type === 'text'));

/** 对话现在说到哪一条。有的对话上百 MB，从末尾往前找，找到就停 */
export function tail(id, root = ROOT) {
  const f = find(id, root); if (!f) return null;
  const fd = fs.openSync(f, 'r');
  try {
    const size = fs.fstatSync(fd).size;
    for (let n = 256 * 1024; ; n *= 4) {
      const len = Math.min(n, size), b = Buffer.alloc(len); fs.readSync(fd, b, 0, len, size - len);
      const l = b.toString('utf8').split('\n').slice(len < size ? 1 : 0);
      for (const s of l.reverse()) { if (!s.includes('"uuid"')) continue; try { const m = JSON.parse(s); if (talk([m]).length) return m.uuid; } catch { /* 没写完的一行 */ } }
      if (len === size) return null;
    }
  } finally { fs.closeSync(fd); }
}

/** 哪些对话正开着：问 Claude Code 自己。问不到就返回 null，当作不能确定。root：对话在另一个文件夹里时，问用那个文件夹的 */
export const running = (root = ROOT) => new Promise(ok => {
  const bin = findClaude(); if (!bin) return ok(null);
  execFile(bin, ['agents', '--json'], { windowsHide: true, ...(root === ROOT ? {} : { env: { ...process.env, CLAUDE_CONFIG_DIR: path.dirname(root) } }), timeout: 20000, maxBuffer: 8e6 }, (e, out) => { try { const l = JSON.parse(out); ok(!e && Array.isArray(l) ? new Set(l.map(x => x.sessionId)) : null); } catch { ok(null); } });
});

/** 原对话和副本比一比，决定要添什么。只看不写 */
export function compare(a, b, { from, into, tail }) {
  const old = talk(a.rows), ids = new Set(old.map(m => m.uuid)), at = old.findIndex(m => m.uuid === tail);
  if (at < 0) return { state: 'strange', why: tt('找不到当初分开的地方') };
  const moved = old.length - 1 > at, fresh = talk(b.rows).filter(m => !ids.has(m.uuid));
  if (!fresh.length) return { state: moved ? 'behind' : 'same' };
  if (moved) return { state: 'changed' };
  const known = new Set(ids);
  for (const m of fresh) {
    if (!TALK.has(m.type)) return { state: 'strange', why: tt('不认识的记录 {type}', { type: m.type }) };
    if (m.sessionId !== from) return { state: 'strange', why: tt('编号对不上') };
    if (!known.has(m.parentUuid) && !(m.parentUuid === null && known.has(m.logicalParentUuid))) return { state: 'strange', why: tt('接不上原来的话') };
    known.add(m.uuid);
  }
  const same = old.findLast(m => m.entrypoint)?.entrypoint;                     // 照原对话的来源写，免得在列表里被当成别的程序的对话藏起来
  const rows = fresh.map(m => ({ ...m, sessionId: into, ...(same && m.entrypoint ? { entrypoint: same } : {}) }));
  // 标题和“最后一句”官方每隔一段就在末尾重写一次，列表靠它们显示；这里照做
  const last = b.rows.findLast(m => m.type === 'last-prompt' && known.has(m.leafUuid)); if (last) rows.push({ ...last, sessionId: into });
  for (const t of ['custom-title', 'agent-name', 'ai-title']) { const m = a.rows.findLast(x => x.type === t); if (m) rows.push(m); }
  return { state: 'ready', rows, tail: fresh.at(-1).uuid, count: fresh.filter(asked).length };
}

/** 游戏写进去的几行，Claude Code 记成“程序调用”（sdk-cli），VS Code 的对话列表会把整段藏起来。
 *  改成和这段对话原来的来源一样（原来就是游戏的，改成普通的 cli）。新招的员工每说完一轮改一次；请回来的旧对话直接在原对话里说，也这样改（见 tidy）。
 *  以前的说明：游戏里新招的员工的对话：Claude Code 记成“程序调用”（sdk-cli），VS Code 的对话列表会把它藏起来。
 *  每说完一轮，把这份对话的来源改成普通的 cli，打开员工的文件夹就能在列表里看到。只改员工自己的对话，不碰请回来的旧对话。
 *  整份重写：先写临时文件再替换；读的时候文件变了就不动。 */
export function visible(id, root = ROOT) {
  const f = find(id, root); if (!f) return false;
  const b = fs.readFileSync(f), s = b.toString('utf8');
  if (!s.includes('"entrypoint":"sdk-cli"')) return false;
  const was = [...s.matchAll(/"entrypoint":"([\w-]+)"/g)].map(m => m[1]).find(x => x !== 'sdk-cli') ?? 'cli';
  const t = s.replaceAll('"entrypoint":"sdk-cli"', `"entrypoint":"${was}"`), tmp = `${f}.office-tmp`;
  fs.writeFileSync(tmp, t);
  if (fs.statSync(f).size !== b.length) { fs.rmSync(tmp, { force: true }); return false; }      // 刚刚有人写过
  fs.renameSync(tmp, f); return true;
}

/** 请回来的旧对话：先看它是不是正在别处开着，开着就不动（那边的程序会接着往里写） */
export async function tidy(id, root = ROOT, open = running) { const on = await open(root); return on && !on.has(id) ? visible(id, root) : false; }

const tailOf = tail;
export async function merge({ from, into, tail, backups, root = ROOT, open = running }) {
  const fa = find(into, root), fb = find(from, root);
  if (!fa || !fb) return { state: 'gone' };
  if (tailOf(from, root) === tail) return { state: tailOf(into, root) === tail ? 'same' : 'behind' };      // 副本里没有新话：不用细看
  let a, b; try { a = read(fa); b = read(fb); } catch { return { state: 'strange', why: tt('文件读不懂') }; }
  const r = compare(a, b, { from, into, tail });
  if (r.state !== 'ready') return r;
  if (a.half) return { state: 'strange', why: tt('原对话最后一行没写完') };
  const on = await open(root);
  if (!on) return { state: 'unsure' };
  if (on.has(into) || on.has(from)) return { state: 'open' };
  fs.mkdirSync(backups, { recursive: true }); fs.copyFileSync(fa, path.join(backups, `${into}.jsonl`));
  const add = Buffer.from(a.gap + r.rows.map(m => JSON.stringify(m) + '\n').join(''), 'utf8');
  if (fs.statSync(fa).size !== a.size) return { state: 'open' };                 // 刚刚有人写过
  fs.appendFileSync(fa, add);
  const now = fs.readFileSync(fa);
  if (now.length !== a.size + add.length || !now.subarray(a.size).equals(add)) {  // 没写对：如果只多了我们写的，就退回去
    if (add.subarray(0, Math.max(0, now.length - a.size)).equals(now.subarray(a.size))) fs.truncateSync(fa, a.size);
    return { state: 'strange', why: tt('没写成，已经退回原样') };
  }
  return { state: 'synced', tail: r.tail, count: r.count };
}
