// 测试用的假 Gemini CLI（gemini --acp）：按行说 ACP。远程 Gemini 的测试里，假的那台电脑上的 gemini 转到这里（2026-12-29）。
// 一轮的剧本：写 report.md（报告写了文件）→ 请示跑 touch made.txt → 批准了就跑 → 说“做好了。”。收到的每条消息记在 FAKE_LOG 里
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';

const log = x => { if (process.env.FAKE_LOG) fs.appendFileSync(process.env.FAKE_LOG, `${JSON.stringify(x)}\n`); };
const send = m => process.stdout.write(`${JSON.stringify({ jsonrpc: '2.0', ...m })}\n`);
const waiting = new Map(); let n = 0;
const ask = (method, params) => new Promise(ok => { const id = `f${++n}`; waiting.set(id, ok); send({ id, method, params }); });
const update = (sessionId, u) => send({ method: 'session/update', params: { sessionId, update: u } });
log({ args: process.argv.slice(2), cwd: process.cwd() });

async function prompt(p) {
  const s = p.sessionId, cwd = process.cwd(), file = path.join(cwd, 'report.md').replaceAll('\\', '/');
  fs.writeFileSync(file, '# 报告\n做好了。\n');
  update(s, { sessionUpdate: 'tool_call', toolCallId: 'write_file__1', title: 'report.md', kind: 'edit', status: 'completed', locations: [{ path: file }], content: [{ type: 'diff', path: file, newText: '# 报告\n做好了。\n' }] });
  const r = await ask('session/request_permission', { sessionId: s, toolCall: { toolCallId: 'run_shell_command__2', title: 'touch made.txt', kind: 'execute' }, options: [{ optionId: 'ok', name: 'Allow', kind: 'allow_once' }, { optionId: 'no', name: 'Reject', kind: 'reject_once' }] });
  log({ approval: r });
  const yes = r?.outcome?.optionId === 'ok';
  if (yes) fs.writeFileSync(path.join(cwd, 'made.txt'), '');
  update(s, { sessionUpdate: 'tool_call', toolCallId: 'run_shell_command__2', title: 'touch made.txt', kind: 'execute', status: yes ? 'completed' : 'failed', content: [] });
  update(s, { sessionUpdate: 'agent_message_chunk', messageId: 'm1', content: { type: 'text', text: '做好了。' } });
  return { stopReason: 'end_turn' };
}

readline.createInterface({ input: process.stdin }).on('line', async line => {
  let m; try { m = JSON.parse(line); } catch { return; }
  if (m.method === undefined) { const w = waiting.get(m.id); waiting.delete(m.id); return w?.(m.result); }
  log({ method: m.method, params: m.params });
  if (m.id === undefined) return;
  const reply = result => send({ id: m.id, result });
  switch (m.method) {
    case 'initialize': return reply({ protocolVersion: 1, agentCapabilities: { loadSession: true } });
    case 'session/new': case 'session/load': return reply({ sessionId: m.params.sessionId ?? 'G-1', modes: { currentModeId: 'default', availableModes: [{ id: 'default', name: 'Default' }, { id: 'autoEdit', name: 'Auto Edit' }] }, models: { currentModelId: 'gemini-2.5-flash', availableModels: [{ modelId: 'gemini-2.5-flash', name: 'flash' }, { modelId: 'gemini-2.5-pro', name: 'pro' }] } });
    case 'session/set_mode': case 'session/set_model': return reply({});
    case 'session/prompt': return reply(await prompt(m.params));
    default: return send({ id: m.id, error: { code: -32601, message: 'not here' } });
  }
});
