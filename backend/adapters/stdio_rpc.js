// 和一个本机程序按行说 JSON-RPC（Codex、OpenCode 都是这样）。只管收发，不懂内容。
import { spawn } from 'node:child_process';
import readline from 'node:readline';
import { tt } from '../lang.js';

/** note(方法, 参数) 收通知；ask(方法, 参数) 回答对方的提问，返回结果或抛错；extra 是每条消息都要带的字段；
 *  proc：已经起好的进程（比如 ssh 到远程电脑上起的），不用再起 */
export function connect(bin, args, { cwd, env, name, extra = {}, note = () => {}, ask = async () => { throw new Error(tt('不支持')); }, closed = () => {}, proc = null }) {
  const p = proc ?? spawn(bin, args, { cwd, env, windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
  const wait = new Map(); let n = 0, err = '', over = false;
  const send = m => { if (!over) p.stdin.write(`${JSON.stringify({ ...extra, ...m })}\n`); };
  const end = why => { if (over) return; over = true; for (const w of wait.values()) w.no(new Error(why)); wait.clear(); closed(why); };
  p.stdin.on('error', () => {});
  p.stderr.on('data', d => { err = (err + d).slice(-1500); });
  p.on('error', e => end(tt('启动失败：{message}', { message: e.message })));
  p.on('close', code => end(err.trim() || tt('{name} 退出了，代码 {code}', { name, code })));
  readline.createInterface({ input: p.stdout }).on('line', async line => {
    let m; try { m = JSON.parse(line); } catch { return; }
    if (m.method === undefined) { const w = wait.get(m.id); wait.delete(m.id); return m.error ? w?.no(new Error(m.error.data?.message || m.error.message)) : w?.yes(m.result); }
    if (m.id === undefined) return note(m.method, m.params ?? {});
    try { send({ id: m.id, result: await ask(m.method, m.params ?? {}) }); } catch (e) { send({ id: m.id, error: { code: -32601, message: e.message } }); }
  });
  return {
    call: (method, params = {}) => new Promise((yes, no) => { if (over) return no(new Error(tt('连接已经断开'))); const id = ++n; wait.set(id, { yes, no }); send({ id, method, params }); }),
    tell: (method, params) => send({ method, ...(params ? { params } : {}) }),
    close: () => { if (over) return; p.stdin.end(); setTimeout(() => p.kill(), 1500).unref(); }, kill: () => p.kill(),
  };
}
