// 测试用的假 OpenCode（`opencode acp`，远程员工的测试）：当成 ssh 到了那边、起好了 OpenCode。按行说 ACP（JSON-RPC），只会测试里用到的几个方法，
// 消息的样子照真的 OpenCode 记下来的（test/sample_opencode.jsonl）。
// 一轮活：跑一条命令（先请示）→ 写一个文件（不请示，自己文件夹里随便写）→ 说一句话 → 做完。
// FAKE_LOG：把收到的请求和请示的答复记在这个文件里（一行一条 JSON），测试拿来核对；
// FAKE_MARK=1：自己先像真的那样报到一行（直接起它时用；走真的启动那一行时由那一行报到）；FAKE_HOME：报到时说的家；
// WORK：那边的工作文件夹（报的路径用它；文件写在当前文件夹）；FAKE_SESSIONS：session/list 回的对话（JSON 数组）
import fs from 'node:fs';
import readline from 'node:readline';
const log = process.env.FAKE_LOG, home = process.env.FAKE_HOME || '/home/me';
const note = o => { if (log) fs.appendFileSync(log, JSON.stringify(o) + '\n'); };
const out = m => process.stdout.write(JSON.stringify({ jsonrpc: '2.0', ...m }) + '\n');
if (process.env.FAKE_MARK === '1') process.stdout.write(`@@office@@ ok ${Math.floor(Date.now() / 1000)} ${home}\n`);
const work = process.env.WORK || `${home}/animal_office/x`;
let n = 1000; const wait = new Map();
const ask = (method, params) => new Promise(ok => { const id = ++n; wait.set(id, ok); out({ id, method, params }); });
const up = (sessionId, update) => out({ method: 'session/update', params: { sessionId, update } });
const sessions = () => { try { return JSON.parse(process.env.FAKE_SESSIONS || '[]').map(s => ({ ...s, cwd: String(s.cwd ?? '').replace(/^~(?=\/|$)/, home) })); } catch { return []; } };      // ~ 换成那边的家
/** 重播以前的对话（session/load）：用户说了一句 → 写了 notes.md → 回了一句 */
function again(sessionId) {
  const cwd = sessions().find(s => s.sessionId === sessionId)?.cwd || work, w = 'call_old_write';
  up(sessionId, { sessionUpdate: 'user_message_chunk', messageId: 'u_old', content: { type: 'text', text: '整理一下笔记' } });
  up(sessionId, { sessionUpdate: 'tool_call', toolCallId: w, title: 'write', kind: 'edit', status: 'pending', locations: [], rawInput: {} });
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: w, status: 'in_progress', kind: 'edit', title: 'write', locations: [{ path: `${cwd}/notes.md` }], rawInput: { content: '# 笔记\n', filePath: `${cwd}/notes.md` } });
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: w, status: 'completed', title: 'notes.md', rawOutput: { output: 'Wrote file successfully.' } });
  up(sessionId, { sessionUpdate: 'agent_message_chunk', messageId: 'm_old', content: { type: 'text', text: '整理好了。' } });
}

async function turn(sessionId) {
  const c = 'call_bash1', w = 'call_write1';
  up(sessionId, { sessionUpdate: 'tool_call', toolCallId: c, title: 'bash', kind: 'execute', status: 'pending', locations: [{ path: work }], rawInput: { cwd: work } });
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: c, status: 'in_progress', kind: 'execute', title: 'touch made.txt', rawInput: { command: 'touch made.txt', cwd: work } });
  const r = await ask('session/request_permission', { sessionId, toolCall: { toolCallId: c, title: 'touch made.txt', kind: 'execute', status: 'pending', locations: [], rawInput: { command: 'touch made.txt' } },
    options: [{ optionId: 'once', kind: 'allow_once', name: 'Allow once' }, { optionId: 'always', kind: 'allow_always', name: 'Always allow' }, { optionId: 'reject', kind: 'reject_once', name: 'Reject' }] });
  note({ permission: r });
  const yes = r?.outcome?.optionId === 'once';
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: c, status: yes ? 'completed' : 'failed', kind: 'execute', title: 'touch made.txt', rawOutput: { output: '', metadata: { exit: yes ? 0 : 1 } } });
  up(sessionId, { sessionUpdate: 'tool_call', toolCallId: w, title: 'write', kind: 'edit', status: 'pending', locations: [], rawInput: {} });
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: w, status: 'in_progress', kind: 'edit', title: 'write', locations: [{ path: `${work}/report.md` }], rawInput: { content: '# 报告\n', filePath: `${work}/report.md` } });
  try { fs.writeFileSync('report.md', '# 报告\n'); } catch { /* 只测协议时没有文件夹 */ }
  up(sessionId, { sessionUpdate: 'tool_call_update', toolCallId: w, status: 'completed', title: 'report.md', content: [{ type: 'content', content: { type: 'text', text: 'Wrote file successfully.' } }], rawOutput: { output: 'Wrote file successfully.' } });
  up(sessionId, { sessionUpdate: 'agent_message_chunk', messageId: 'm1', content: { type: 'text', text: '做好' } });
  up(sessionId, { sessionUpdate: 'agent_message_chunk', messageId: 'm1', content: { type: 'text', text: '了。' } });
  return { stopReason: 'end_turn', usage: { inputTokens: 10, outputTokens: 5, totalTokens: 15 } };
}

readline.createInterface({ input: process.stdin }).on('line', async line => {
  let m; try { m = JSON.parse(line); } catch { return; }
  if (m.method === undefined) { const w = wait.get(m.id); wait.delete(m.id); return w?.(m.result); }
  note({ method: m.method, params: m.params ?? {} });
  const reply = result => out({ id: m.id, result });
  switch (m.method) {
    case 'initialize': return reply({ protocolVersion: 1, agentCapabilities: { loadSession: true, sessionCapabilities: { list: {}, resume: {} } }, agentInfo: { name: 'OpenCode', version: 'fake' } });
    case 'session/new': return reply({ sessionId: 'ses_new1', models: { currentModelId: 'opencode/deepseek-v4.1-flash-free', availableModels: [] } });
    case 'session/resume': return reply({});
    case 'session/load': again(m.params.sessionId); return reply({});
    case 'session/list': return reply({ sessions: sessions() });
    case 'session/set_config_option': return reply({});
    case 'session/prompt': return reply(await turn(m.params.sessionId));
    case 'session/cancel': return;
    default: return out({ id: m.id, error: { code: -32601, message: `fake: ${m.method}` } });
  }
});
