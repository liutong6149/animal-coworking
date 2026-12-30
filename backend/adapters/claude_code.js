// 每个任务启动一个原版 Claude Code 进程；登录和额度由 Claude Code 自己管，这里不碰任何凭证。
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import { classify } from '../activity.js';
import { partialField } from '../partial.js';
import { MARK, WHY, explain, isFar, launch, open } from '../far.js';
import { tools } from '../office_tools.js';
import { tt, getLang } from '../lang.js';
import { dirs, first, customOf, wingetFind } from '../tools_find.js';

/** 这几个文件夹里的 Claude Code：原生安装（~/.local/bin、WinGet 链接）是 claude.exe；npm 全局装的，命令是 claude.cmd，真身在 node_modules 里 */
export function claudeIn(ds) {
  const win = process.platform === 'win32', name = win ? 'claude.exe' : 'claude', npm = path.join('node_modules', '@anthropic-ai', 'claude-code', 'bin', win ? 'claude.exe' : 'claude');
  return first(ds.flatMap(d => [path.join(d, name), path.join(d, npm)]));
}
/** 找 Claude Code：环境变量 CLAUDE_BIN、玩家指定的、常见装法（见 tools_find.js）、WinGet 的包文件夹 */
export function findClaude() {
  if (process.env.CLAUDE_BIN) return process.env.CLAUDE_BIN;
  return customOf('claude_code') || claudeIn(dirs()) || wingetFind('Anthropic.ClaudeCode', n => n.toLowerCase() === 'claude.exe');
}

/** 逐字输出：工具调用刚开始、内容还在生成时就报告，屏幕才能"边写边显示"。 */
export function makeLive(now = Date.now) {
  const open = new Map();                          // 主线和各 subagent 各自独立
  return msg => {
    if (msg.type !== 'stream_event') return [];
    const e = msg.event, parent = msg.parent_tool_use_id ?? null, key = `${parent}:${e.index}`;
    if (e.type === 'content_block_start' && e.content_block?.type === 'tool_use') {
      open.set(key, { tool: e.content_block.name, json: '', last: 0, parent });
      return [];
    }
    if (e.type === 'content_block_stop') { const b = open.get(key); open.delete(key); return b ? report(b) : []; }
    if (e.type !== 'content_block_delta' || e.delta?.type !== 'input_json_delta') return [];
    const b = open.get(key);
    if (!b) return [];
    b.json += e.delta.partial_json;
    if (now() - b.last < 150) return [];           // 每秒最多报几次，省流量
    b.last = now();
    return report(b);
  };
}
function report(b) {
  if (/"file_path"\s*:\s*"(?:[^"\\]|\\.)*$/.test(b.json)) return [];      // 文件名还没写完，先不猜类型
  const input = {};
  for (const k of ['file_path', 'pattern', 'query', 'url', 'description', 'command', 'notebook_path']) {
    const v = partialField(b.json, k); if (v) input[k] = v;
  }
  if (!Object.keys(input).length) return [];
  const body = partialField(b.json, 'content') ?? partialField(b.json, 'new_string') ?? input.command ?? '';
  return [{ type: 'live', ...classify(b.tool, input), tool: b.tool, parent: b.parent, body }];
}

/** 把一行 stream-json 翻译成统一事件；纯函数，方便测试。 */
export function translate(msg) {
  const out = [];
  const parent = msg.parent_tool_use_id ?? null;
  if (msg.type === 'system' && msg.subtype === 'init') out.push({ type: 'session', sessionId: msg.session_id, model: msg.model });
  else if (msg.type === 'system' && msg.subtype === 'task_notification' && msg.tool_use_id) out.push({ type: 'subagent_end', subId: msg.tool_use_id });
  else if (msg.type === 'rate_limit_event') {
    const i = msg.rate_limit_info ?? {}, w = i.unifiedWindows ?? {}, full = [w.five_hour, w.seven_day].filter(x => x && (x.utilization >= 1 || x.status === 'rejected')).sort((a, b) => (b.resetsAt ?? 0) - (a.resetsAt ?? 0))[0];
    const outNow = !!full || i.status === 'rejected';
    out.push({ type: 'budget', fiveHour: w.five_hour?.utilization ?? null, sevenDay: w.seven_day?.utilization ?? null, out: outNow, until: outNow ? ((full ?? i).resetsAt ?? 0) * 1000 || null : null });
  } else if (msg.type === 'assistant') {
    for (const c of msg.message?.content ?? []) {
      if (c.type === 'tool_use') {
        const a = classify(c.name, c.input);
        out.push({ type: 'activity', ...a, tool: c.name, toolId: c.id, parent, detail: detailOf(c.name, c.input) });
        if (c.name === 'Task' || c.name === 'Agent')
          out.push({ type: 'subagent_start', subId: c.id, title: c.input?.description ?? '', agentType: c.input?.subagent_type ?? '', model: c.input?.model ?? '', task: c.input?.prompt ?? '' });
      } else if (c.type === 'text' && c.text.trim()) out.push({ type: 'text', text: c.text, parent });
      else if (c.type === 'thinking') out.push({ type: 'activity', kind: 'think', label: tt('在想'), file: '', tool: '', parent, detail: '' });
    }
  } else if (msg.type === 'user') {
    for (const c of Array.isArray(msg.message?.content) ? msg.message.content : []) {
      if (c.type !== 'tool_result') continue;
      const text = typeof c.content === 'string' ? c.content : (c.content ?? []).map(x => x.text ?? '').join('\n');
      const later = msg.tool_use_result?.isAsync === true || msg.tool_use_result?.status === 'async_launched';      // 后台帮手：只是刚派出去
      out.push({ type: 'tool_result', toolId: c.tool_use_id, ok: !c.is_error, text: text.slice(0, 4000), parent, later });
    }
  } else if (msg.type === 'result') {
    out.push({ type: 'finished', ok: !msg.is_error, text: msg.result ?? '', ms: msg.duration_ms ?? 0,
      denied: (msg.permission_denials ?? []).map(d => d.tool_name) });
  }
  return out;
}

function detailOf(tool, i = {}) {
  if (tool === 'Write') return i.content ?? '';
  if (tool === 'Edit') return `- ${i.old_string ?? ''}\n+ ${i.new_string ?? ''}`;
  if (tool === 'Bash' || tool === 'PowerShell') return i.command ?? '';
  return JSON.stringify(i, null, 1);
}

const MCP = fileURLToPath(new URL('../mcp_office.js', import.meta.url));

/** agent = {url, delegate}：对讲机的地址，能不能派活。careful：在别人的项目里干活，改文件也要先问。
 *  far：在别处干活，那边连不到这台电脑，请示和公司工具都走标准输入输出（见 desk） */
export function command({ model, sessionId, fork, persona, careful, agent, name, effort, far = false }) {
  const args = ['-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose', '--include-partial-messages', '--model', model,
    '--permission-mode', careful ? 'manual' : 'acceptEdits', '--strict-mcp-config'];
  if (agent) {
    if (far) args.push('--mcp-config', JSON.stringify({ mcpServers: { office: { type: 'sdk', name: 'office' } } }), '--permission-prompt-tool', 'stdio');
    else args.push('--mcp-config', JSON.stringify({ mcpServers: { office: { command: process.execPath, args: [MCP], env: { OFFICE_AGENT_URL: agent.url, OFFICE_DELEGATE: agent.delegate ? '1' : '0', OFFICE_LANG: getLang() } } } }));
    if (!far) args.push('--permission-prompt-tool', 'mcp__office__permission');
    args.push('--allowedTools', agent.delegate ? 'mcp__office__staff,mcp__office__assign,mcp__office__note' : 'mcp__office__staff,mcp__office__note');
  }
  if (sessionId) { args.push('--resume', sessionId); if (fork) args.push('--fork-session'); }
  if (persona) args.push('--append-system-prompt', persona);
  if (effort) args.push('--effort', effort);
  if (name) args.push('--name', String(name).slice(0, 40));          // 会话的显示名：别的会话找同事时看到的是小动物的名字
  return args;
}

/** 把 Claude Code 一行行的输出变成游戏里的事件。"做完了"要等后台帮手和后台命令都完了才算 */
export function relay(emit, quiet = 3000) {
  const live = makeLive(), helpers = new Set();
  let bg = [];                               // 后台命令（run_in_background、Monitor）：跑完后 Claude Code 会自己接着干
  let finished = false, err = '', held = null, timer = null;
  const end = e => { clearTimeout(timer); if (!finished) { finished = true; emit(e); } };
  // 这一轮说完了、只剩后台的事（跑测试、等训练）：单独一个“在等结果”的样子，不再显示成在思考（用户 2026-12-28）
  const name = t => String(t?.description ?? t?.command ?? tt('后台的事')).replace(/\s+/g, ' ').slice(0, 60);
  const waitBg = () => emit({ type: 'activity', kind: 'bg', label: tt('在等结果：{1}{2}', { 1: name(bg[0]), 2: bg.length > 1 ? tt('（一共 {length} 件）', { length: bg.length }) : '' }), detail: bg.map(name).join('\n'), file: '' });
  return {
    end,
    waiting: () => !!held && !finished && bg.length > 0 && !helpers.size,
    deliver: () => { if (held) end(held); },     // 不等后台了：这一轮就算交付
    err: d => { err = (err + d).slice(-2000); },
    line(m) {
      clearTimeout(timer);                   // 又有动静：刚才那次"做完了"还不算
      for (const e of live(m)) emit(e);
      if (m.type === 'system' && m.subtype === 'background_tasks_changed') { bg = Array.isArray(m.tasks) ? m.tasks : []; if (held && !finished && bg.length && !helpers.size) waitBg(); }
      for (const e of translate(m)) {
        if (e.type === 'subagent_start') helpers.add(e.subId);
        else if (e.type === 'subagent_end' || (e.type === 'tool_result' && !e.later)) helpers.delete(e.subId ?? e.toolId);
        if (e.type !== 'finished') emit(e);
        else if (helpers.size || bg.length) {  // 还没完：这一段先不算交付，等它们完了、接着说完那段再算
          held = e;
          if (bg.length && !helpers.size) waitBg();
        }
          else if (quiet > 0) { held = e; timer = setTimeout(() => end(held), quiet); }     // 保险：说完以后静一会儿、没再接着干才算交付；进程退出也算
        else end(e);
      }
    },
    close: code => end(held ?? { type: 'finished', ok: false, text: err || tt('进程退出，代码 {code}', { code }), ms: 0, denied: [] }),
  };
}

/** 在别处干活时，Claude Code 从标准输出问过来的事：请示、用公司工具。answer 把答复写回去 */
export function desk(job, answer) {
  const list = tools({ delegate: !!job.agent?.delegate, ask: false });
  const tool = async m => {
    switch (m.method) {
      case 'initialize': return { result: { protocolVersion: m.params.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: 'office', version: '1' } } };
      case 'tools/list': return { result: { tools: list } };
      case 'tools/call': try { return { result: { content: [{ type: 'text', text: await job.call(m.params.name, m.params.arguments ?? {}) }] } }; } catch (e) { return { result: { content: [{ type: 'text', text: e.message }], isError: true } }; }
      default: return m.method === 'ping' || m.id === undefined ? { result: {} } : { error: { code: -32601, message: tt('不支持') } };
    }
  };
  return async ({ request_id, request: r = {} }) => {
    const ok = response => answer({ type: 'control_response', response: { subtype: 'success', request_id, response } });
    if (r.subtype === 'can_use_tool') { let x; try { x = JSON.parse(await job.call('permission', { tool_name: r.tool_name, input: r.input, tool_use_id: r.tool_use_id })); } catch (e) { x = { behavior: 'deny', message: e.message }; } return ok(x); }
    if (r.subtype === 'mcp_message') return ok({ mcp_response: { jsonrpc: '2.0', id: r.message?.id ?? 0, ...(await tool(r.message ?? {})) } });
    answer({ type: 'control_response', response: { subtype: 'error', request_id, error: tt('不支持') } });
  };
}

export const hears = true;                   // 不同意时说的话，员工当场就能听到
/** place：在哪里干活。没有就是这台电脑、默认的位置；{ folder } 是这台电脑上另一个存对话的文件夹；远程电脑和 WSL 见 far.js */
export function run(job, emit) {
  const far = isFar(job.place) ? job.place : null, fail = text => { emit({ type: 'finished', ok: false, text, ms: 0, denied: [] }); return { stop() {} }; };
  // 员工拿不到界面钥匙（OFFICE_KEY），没法自己批准自己；请示可以等很久
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith('OFFICE_')));
  env.MCP_TOOL_TIMEOUT = String(24 * 3600e3);
  if (job.place?.folder) env.CLAUDE_CONFIG_DIR = job.place.folder;
  const bin = far ? '' : findClaude(); if (!far && !bin) return fail(tt('没有找到 Claude Code。先安装它，并在里面登录一次。'));
  // 输入也是一行一条消息：干活时老板再说的话直接送进去，像在 Claude Code 里一样，模型下一步就能看到。
  // 交付了才关上输入，Claude Code 才会退出
  let p, done = false, last = '', there = !far, stopping = false;
  const pending = [];                        // 送进去了、模型还没开始回应的话（这时停下，这些话不会进对话记录）
  const r = relay(e => { if (e.type === 'finished') { done = true; p?.stdin.end(); } emit(e); }, job.quiet);
  const put = o => p.stdin.write(JSON.stringify(o) + '\n'), write = text => put({ type: 'user', message: { role: 'user', content: [{ type: 'text', text }] } });
  const reply = desk(job, put);
  const start = fork => {
    const me = p = far ? (job.open ?? open)(far, launch(far, { cwd: job.cwd, make: job.make, mine: fork ? '' : job.sessionId, args: command({ ...job, fork, far: true }) })) : spawn(bin, command(job), { cwd: job.cwd, env, windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
    let err = ''; p.stdin.on('error', () => {});
    if (far && job.agent) put({ type: 'control_request', request_id: 'office', request: { subtype: 'initialize', sdkMcpServers: ['office'] } });
    write(job.prompt);                       // 任务内容走 stdin，不进命令行
    p.stderr.on('data', d => { err = (err + d).slice(-2000); if (!far) r.err(d); });
    p.on('error', e => r.end({ type: 'finished', ok: false, text: tt('启动失败：{message}', { message: e.message }), ms: 0, denied: [] }));
    readline.createInterface({ input: p.stdout }).on('line', line => {
      if (!there) {                          // 那边先报到，之前打印的欢迎词不看
        const [mark, how, at, ...rest] = line.split(' '), home = rest.join(' '); if (mark !== MARK) return;      // 家目录可能带空格（Windows 的用户名可以带空格）
        if (how === 'open') { emit({ type: 'forked' }); start(true); return; }                 // 原对话正在那边开着：另开一条分支，不打乱它
        if (how !== 'ok') return r.end({ type: 'finished', ok: false, text: tt('{1}（{name}）', { 1: WHY[how] ?? how, name: far.name }), ms: 0, denied: [] });
        there = true; for (const x of pending) write(x.text); emit({ type: 'arrived', at: Number(at) || 0, home }); return;
      }
      let m; try { m = JSON.parse(line); } catch { return; }
      if (m.type === 'control_request') return void reply(m);
      if (/^control_/.test(m.type)) return;
      if (m.type === 'assistant' && m.message?.id && m.message.id !== last) {            // 模型开始了新的一段回应：之前送进去的话它都看到了
        last = m.message.id; for (let i = pending.length - 1; i >= 0; i--) if (pending[i].after !== last) pending.splice(i, 1);
      }
      if (far && stopping && m.type === 'result') return r.end({ type: 'finished', ok: false, text: tt('停下了'), ms: 0, denied: [] });      // 那边确认停了，不用再等
      r.line(m);
    });
    p.on('close', code => {
      if (me !== p) return;                  // 换了一个接着做，这个不算
      if (far && !done && !stopping) r.err(there ? tt('和 {name} 的连接断了{1}。已经做的都在那边，再说一句话就能接着做。', { name: far.name, 1: err.trim() ? tt('：{1}', { 1: explain(err) }) : '' }) : tt('没能连上 {name}：{1}', { name: far.name, 1: explain(err) }));
      r.close(code);
    });
  };
  // 直接接着原对话说（不分副本）：先问一下它是不是正在别处开着（VS Code、终端、桌面版），开着就另开一条分支，不和那边一起写
  const first = () => { try { start(!!job.fork); } catch (e) { r.end({ type: 'finished', ok: false, text: tt('启动失败：{message}', { message: e.message }), ms: 0, denied: [] }); } };
  if (!far && job.busy && job.sessionId && !job.fork) Promise.resolve().then(job.busy).catch(() => null).then(on => { if (stopping) return r.end({ type: 'finished', ok: false, text: tt('停下了'), ms: 0, denied: [] }); if (on?.has(job.sessionId)) { emit({ type: 'forked' }); job = { ...job, fork: true }; } first(); });
  else first();
  return {
    // 别处的：光断开的话，那边会把手上这一步做完才停，所以先叫它停
    // 只在等后台的事（测试、训练）：叫停 = 不等了，这一轮照常算交付
    stop: () => { stopping = true; if (r.waiting()) r.deliver(); if (!p) return; if (!far || !there) return p.kill(); const me = p; put({ type: 'control_request', request_id: 'stop', request: { subtype: 'interrupt' } }); setTimeout(() => me.stdin.end(), 1500); setTimeout(() => me.kill(), 4000); },
    say: async text => { if (done) return false; pending.push({ text, after: last }); if (there) write(text); return true; },
    left: () => pending.map(x => x.text),    // 停下时还没被看到的话
  };
}
