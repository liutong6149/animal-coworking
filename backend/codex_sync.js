// 把副本里新说的话接回原来的 Codex 对话。全走 Codex 自己的接口，不碰它的文件：
// thread/inject_items 把话加进原对话的记忆（不调用模型，不花额度）；界面上看不到加进去的话，
// 所以再用 thread/shellCommand 跑一句 echo，留一行看得见的记录。
// 原对话开着时 Codex 自己会拒绝（同一段对话只许一个程序写）。
import { using } from './codex_history.js';
import { tt, sep } from './lang.js';

/** 从最后一轮往前要，直到遇见 stop 那一轮（不含） */
async function turns(call, id, stop, view = 'full') {
  const out = []; let cursor = null;
  for (;;) {
    const r = await call('thread/turns/list', { threadId: id, limit: 50, sortDirection: 'desc', itemsView: view, ...(cursor ? { cursor } : {}) });
    for (const t of r.data) { if (t.id === stop) return { list: out.reverse(), met: true }; out.push(t); }
    cursor = r.nextCursor; if (!cursor || !r.data.length) return { list: out.reverse(), met: false };
  }
}
/** 对话现在说到哪一轮 */
export const last = async (call, id) => (await call('thread/turns/list', { threadId: id, limit: 1, sortDirection: 'desc', itemsView: 'notLoaded' })).data[0]?.id ?? null;

const cut = (s, n) => (s.length > n ? tt('{1}……（后面省略）', { 1: s.slice(0, n) }) : s);
/** 几轮对话 -> 要加进去的话。做过的事写成一句说明，不照搬工具的细节 */
export function words(list) {
  const out = []; let room = 120000;
  const say = (role, text) => { text = cut(text.trim(), Math.min(20000, room)); if (!text || room <= 0) return; room -= text.length; out.push({ type: 'message', role, content: [{ type: role === 'user' ? 'input_text' : 'output_text', text }] }); };
  for (const [n, t] of list.entries()) {
    const me = t.items.filter(i => i.type === 'userMessage').map(i => i.content.map(c => c.text ?? '').join('\n')).join('\n\n');
    say('user', (n ? '' : tt('（下面几轮是在另一个窗口里接着这段对话做的。）\n')) + me);
    const files = [...new Set(t.items.filter(i => i.type === 'fileChange' && i.status === 'completed').flatMap(i => i.changes.map(c => c.path)))], ran = t.items.filter(i => i.type === 'commandExecution').length;
    const did = [files.length && tt('改了文件：{1}', { 1: files.slice(0, 40).join(sep()) }), ran && tt('运行了 {ran} 条命令', { ran })].filter(Boolean).join(tt('；'));
    say('assistant', [t.items.filter(i => i.type === 'agentMessage').map(i => i.text).join('\n\n'), did && tt('（{did}）', { did }), t.status !== 'completed' && tt('（这一轮没有做完）')].filter(Boolean).join('\n\n'));
  }
  return out;
}

/** 把游戏以前分出来的副本归档：Codex 的列表里不再显示，“已归档”里还能找到 */
export const archive = (id, link = using) => link(call => call('thread/archive', { threadId: id }), 30000);

export async function merge(job, link = using) {
  const put = {};                                                               // 已经加进去了的话，后面再出什么错都算做完，免得下次加两遍
  try { return await link((call, wait) => back(call, wait, job, put), 60000); } catch (e) { if (put.done) return put.done; throw e; }
}
async function back(call, wait, { from, into, tail, mine = tail, name = '' }, put) {
  const now = await last(call, into);
  if (!tail || !now) return { state: 'strange', why: tt('不知道当初从哪里分开') };
  const { list: all, met } = await turns(call, from, mine);
  if (!met) return { state: 'strange', why: tt('副本里找不到上次同步到哪里') };
  // 最后一轮还“在做”：可能真在做，也可能是额度用完、被打断后没收尾。先把前面做完的接回去，这一轮以后再说
  const list = all.at(-1)?.status === 'inProgress' ? all.slice(0, -1) : all;
  if (!list.length) return { state: all.length ? 'open' : now === tail ? 'same' : 'behind' };
  if (now !== tail) return { state: 'changed' };
  const items = words(list); if (!items.length) return { state: 'same' };
  try { await call('thread/resume', { threadId: into, excludeTurns: true }); } catch (e) { if (/active writer/i.test(e.message)) return { state: 'open' }; throw e; }
  if (await last(call, into) !== tail) return { state: 'changed' };
  await call('thread/inject_items', { threadId: into, items });
  put.done = { state: 'synced', tail, mine: list.at(-1).id, count: list.length };
  let end = tail; const who = name.replace(/[^\p{L}\p{N}]/gu, '').slice(0, 12) || tt('员工');                              // 只留字和数字，这句要交给命令行
  try {
    await call('thread/shellCommand', { threadId: into, command: tt('echo \'动物工友会：{who}带回了 {length} 轮对话，内容已经记下\'', { who, length: list.length }), timeoutMs: 10000 });
    for (let i = 0; i < 40; i++) { await wait(250); const t = (await call('thread/turns/list', { threadId: into, limit: 1, sortDirection: 'desc', itemsView: 'notLoaded' })).data[0]; if (t && t.id !== tail && t.status !== 'inProgress') { end = t.id; break; } }
  } catch { /* 没留下记录也不要紧，话已经加进去了 */ }
  if (end === tail) end = await last(call, into);
  return { ...put.done, tail: end };
}
