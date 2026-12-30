// 测试用的假 Codex app-server（远程员工的测试）：当成 ssh 到了那边、起好了 Codex。按行说 JSON-RPC，只会测试里用到的那几个方法。
// 一轮活：跑一条命令（先请示）→ 用一次公司工具（item/tool/call）→ 写一个文件 → 说一句话 → 做完。
// FAKE_LOG：把收到的请求和答复记在这个文件里（一行一条 JSON），测试拿来核对；
// FAKE_MARK=1：自己先像真的那样报到一行（直接起它时用；走真的启动那一行时由那一行报到）；FAKE_HOME：报到时说的家；FAKE_SAY：报到说什么（nocodex、nologin……）；
// WORK：那边的工作文件夹（报的路径用它；文件写在当前文件夹）
import fs from 'node:fs';
import readline from 'node:readline';
const log = process.env.FAKE_LOG, home = process.env.FAKE_HOME || '/home/me', say = process.env.FAKE_SAY || 'ok';
const note = o => { if (log) fs.appendFileSync(log, JSON.stringify(o) + '\n'); };
const out = m => process.stdout.write(JSON.stringify(m) + '\n');
if (process.env.FAKE_MARK === '1') {
  process.stdout.write('欢迎登录\n');                                   // 登录时打印的欢迎词：不该当成消息
  if (say !== 'ok') { process.stdout.write(`@@office@@ ${say}\n`); process.exit(0); }
  process.stdout.write(`@@office@@ ok ${Math.floor(Date.now() / 1000)} ${home}\n`);
}
const work = process.env.WORK || `${home}/animal_office/x`;
let n = 1000; const wait = new Map();
const ask = (method, params) => new Promise(ok => { const id = ++n; wait.set(id, ok); out({ id, method, params }); });
const ITEMS = [{ item: { type: 'userMessage', id: 'u0', content: [{ type: 'text', text: '画一张图' }] }, startedAtMs: 1798000000000 },
  { item: { type: 'fileChange', id: 'f0', status: 'completed', changes: [{ path: 'old.png', kind: { type: 'add' }, diff: '' }] }, startedAtMs: 1798000001000, completedAtMs: 1798000002000 }];
async function turn(threadId, turnId) {
  const cmd = { type: 'commandExecution', id: 'c1', command: 'touch made.txt', commandActions: [{ type: 'unknown', command: 'touch made.txt' }] };
  out({ method: 'item/started', params: { threadId, item: { ...cmd, status: 'inProgress' } } });
  const r = await ask('item/commandExecution/requestApproval', { threadId, turnId, itemId: 'c1', command: 'touch made.txt', commandActions: cmd.commandActions });
  note({ approval: r });
  out({ method: 'item/completed', params: { threadId, item: { ...cmd, status: r?.decision === 'accept' ? 'completed' : 'declined', exitCode: 0, aggregatedOutput: '' } } });
  const t = await ask('item/tool/call', { threadId, turnId, callId: 'd1', namespace: null, tool: 'staff', arguments: {} });
  note({ tool: t });
  out({ method: 'item/started', params: { threadId, item: { type: 'fileChange', id: 'w1', status: 'inProgress', changes: [{ path: `${work}/report.md`, kind: { type: 'add' }, diff: '# 报告' }] } } });
  try { fs.writeFileSync('report.md', '# 报告\n'); } catch { /* 只测协议时没有文件夹 */ }
  out({ method: 'item/completed', params: { threadId, item: { type: 'fileChange', id: 'w1', status: 'completed', changes: [{ path: `${work}/report.md`, kind: { type: 'add' }, diff: '# 报告' }] } } });
  out({ method: 'account/rateLimits/updated', params: { rateLimits: { primary: { usedPercent: 30, windowDurationMins: 300, resetsAt: 1798003600 }, secondary: { usedPercent: 5, windowDurationMins: 10080, resetsAt: 1798600000 } } } });
  out({ method: 'item/completed', params: { threadId, item: { type: 'agentMessage', id: 'a1', text: '做好了。', phase: 'final_answer' } } });
  out({ method: 'turn/completed', params: { threadId, turn: { id: turnId, status: 'completed', durationMs: 5 } } });
}
readline.createInterface({ input: process.stdin }).on('line', line => {
  let m; try { m = JSON.parse(line); } catch { return; }
  if (m.method === undefined) { const w = wait.get(m.id); wait.delete(m.id); return w?.(m.result ?? m.error); }
  note({ method: m.method, params: m.params });
  if (m.id === undefined) return;
  const ok = result => out({ id: m.id, result }), no = message => out({ id: m.id, error: { code: -1, message } });
  switch (m.method) {
    case 'initialize': return ok({ userAgent: 'fake' });
    case 'config/read': return ok({ config: {} });
    case 'thread/start': return ok({ thread: { id: 'T-new' }, model: 'gpt-fake' });
    case 'thread/resume': return m.params.threadId === 'C-busy' ? no('thread has an active writer') : ok({ thread: { id: m.params.threadId }, model: 'gpt-fake' });
    case 'thread/fork': return ok({ thread: { id: 'T-fork' }, model: 'gpt-fake' });
    case 'thread/unsubscribe': return ok({});
    case 'thread/turns/list': return ok({ data: [], nextCursor: null });
    case 'thread/list': return ok({ data: [{ id: 'C-old', name: '那边的旧对话', cwd: `${home}/proj`, updatedAt: 1798000000, model: 'gpt-5.2-sol' }, { id: 'C-busy', name: '正开着的', cwd: `${home}/proj`, updatedAt: 1797990000 }, { id: 'C-own', name: '员工自己的', cwd: `${home}/animal_office/e1`, updatedAt: 1797980000 }] });
    case 'thread/read': return ok({ thread: { id: m.params.threadId, name: '那边的旧对话', cwd: `${home}/proj`, updatedAt: 1798000000, model: 'gpt-5.2-sol' } });
    case 'thread/items/list': return ok({ data: ITEMS, nextCursor: null });
    case 'account/rateLimits/read': return ok({ rateLimits: { primary: { usedPercent: 12, windowDurationMins: 300, resetsAt: 1798003600 } } });
    case 'turn/start': ok({ turn: { id: 'U1' } }); return void turn(m.params.threadId, 'U1');
    case 'turn/interrupt': return ok({});
    default: return no(`fake: ${m.method}`);
  }
});
