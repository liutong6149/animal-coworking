// 每个 Claude 员工身边的"对讲机"（MCP，走标准输入输出）：向老板请示权限、看同事名单、派活。
// 只能提请求，不能替老板批准。
import readline from 'node:readline';
import { WebSocket } from 'ws';
import { tools } from './office_tools.js';
import { tt } from './lang.js';

const delegate = process.env.OFFICE_DELEGATE === '1', ws = new WebSocket(process.env.OFFICE_AGENT_URL), wait = new Map(); let n = 0;
const open = new Promise(r => ws.on('open', r));
ws.on('close', () => process.exit(0)); ws.on('error', () => process.exit(1));
ws.on('message', raw => { const m = JSON.parse(raw); wait.get(m.id)?.(m); wait.delete(m.id); });
const ask = async (method, params) => { await open; return new Promise(r => { const id = ++n; wait.set(id, r); ws.send(JSON.stringify({ id, method, params })); }); };

const TOOLS = tools({ delegate, ask: process.env.OFFICE_ASK !== '0', note: process.env.OFFICE_NOTE !== '0' });

const out = m => process.stdout.write(JSON.stringify({ jsonrpc: '2.0', ...m }) + '\n');
readline.createInterface({ input: process.stdin }).on('line', async line => {
  let m; try { m = JSON.parse(line); } catch { return; }
  if (m.id === undefined) return;
  switch (m.method) {
    case 'initialize': return out({ id: m.id, result: { protocolVersion: m.params.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: 'office', version: '1' } } });
    case 'ping': return out({ id: m.id, result: {} });
    case 'tools/list': return out({ id: m.id, result: { tools: TOOLS } });
    case 'tools/call': {
      const r = await ask(m.params.name, m.params.arguments ?? {});
      return out({ id: m.id, result: { content: [{ type: 'text', text: r.error ?? r.text }], isError: !!r.error } });
    }
    default: out({ id: m.id, error: { code: -32601, message: tt('不支持') } });
  }
}).on('close', () => process.exit(0));
