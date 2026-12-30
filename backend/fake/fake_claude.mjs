// 假的 Claude Code，说的是真的那套标准输入输出：测试“在别处干活”用。老板说什么就照做：写 / 跑 / 带话 / 等
import fs from 'node:fs'; import path from 'node:path'; import readline from 'node:readline'; import { randomUUID as uid } from 'node:crypto';
const a = process.argv.slice(2), arg = k => a[a.indexOf(k) + 1], has = k => a.includes(k);
if (a[0] === 'agents') { process.stdout.write(fs.readFileSync(`${process.env.HOME}/open.json`, 'utf8')); process.exit(0); }
const out = m => process.stdout.write(JSON.stringify(m) + '\n'), wait = new Map(); let n = 0, stop = () => {};
const ask = request => new Promise(r => { const id = `r${++n}`; wait.set(id, r); out({ type: 'control_request', request_id: id, request }); });
const id = has('--resume') && !has('--fork-session') ? arg('--resume') : uid();
fs.appendFileSync(`${process.env.HOME}/ran.jsonl`, JSON.stringify({ args: a, cwd: process.cwd(), config: process.env.CLAUDE_CONFIG_DIR ?? '' }) + '\n');
out({ type: 'system', subtype: 'init', session_id: id, model: 'claude-haiku', cwd: process.cwd() });
const say = text => out({ type: 'assistant', message: { id: uid(), content: [{ type: 'text', text }] } });
async function tool(name, input, run) {
  const t = uid(); out({ type: 'assistant', message: { id: uid(), content: [{ type: 'tool_use', id: t, name, input }] } });
  const r = await ask({ subtype: 'can_use_tool', tool_name: name, input, tool_use_id: t }), text = r.behavior === 'allow' ? run() : r.message;
  out({ type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: t, content: text, is_error: r.behavior !== 'allow' }] } }); return text;
}
async function turn(text) {
  let last = '好了';
  if (text.includes('写')) { const f = path.posix.join(process.env.WORK, 'fig one.svg'); last = await tool('Write', { file_path: f, content: '<svg/>' }, () => { fs.writeFileSync('fig one.svg', '<svg xmlns="http://www.w3.org/2000/svg"/>'); return 'ok'; }); }
  if (text.includes('跑')) last = await tool('Bash', { command: 'python plot.py' }, () => { fs.mkdirSync('out', { recursive: true }); fs.writeFileSync('out/结果.pdf', '%PDF-1.4 x'); fs.writeFileSync('没提到.png', 'png'); return 'saved out/结果.pdf'; });
  if (text.includes('给乙带话')) { await ask({ subtype: 'mcp_message', server_name: 'office', message: { jsonrpc: '2.0', id: 0, method: 'initialize', params: { protocolVersion: '2025-11-25' } } }); const l = await ask({ subtype: 'mcp_message', server_name: 'office', message: { jsonrpc: '2.0', id: 1, method: 'tools/list' } });
    const r = await ask({ subtype: 'mcp_message', server_name: 'office', message: { jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'note', arguments: { name: '乙', text: '你好' } } } }); last = `${l.mcp_response.result.tools.map(t => t.name)}｜${r.mcp_response.result.content[0].text}`; }
  if (text.includes('等')) { say('在等'); await new Promise(r => { stop = r; }); last = '停了'; }
  if (text.includes('做 PDF')) last = await tool('Bash', { command: 'cd ~/deep/paper && pandoc a.md -o paper.pdf' }, () => { fs.writeFileSync(path.join(process.env.HOME, 'deep', 'paper', 'paper.pdf'), '%PDF-1.4 y'); return ''; });
  if (text.includes('发给你')) last = await tool('SendUserFile', { files: [path.posix.join(process.env.WORK, '早就写好的.md')] }, () => 'sent');
  if (text.includes('附件')) last = fs.readFileSync(text.match(/- (.+)/)[1].replace(process.env.SEEN, process.env.HOME), 'utf8');
  say(last); out({ type: 'result', subtype: 'success', is_error: false, result: last, duration_ms: 5 });
}
let line = Promise.resolve();
readline.createInterface({ input: process.stdin }).on('line', l => {
  const m = JSON.parse(l);
  if (m.type === 'control_response') { const r = wait.get(m.response.request_id); wait.delete(m.response.request_id); r?.(m.response.response); }
  else if (m.type === 'control_request') { if (m.request.subtype === 'interrupt') stop(); out({ type: 'control_response', response: { subtype: 'success', request_id: m.request_id, response: {} } }); }
  else if (m.type === 'user') line = line.then(() => turn(m.message.content[0].text));
}).on('close', () => line.then(() => process.exit(0)));
