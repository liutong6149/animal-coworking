// 讲 ACP（Agent Client Protocol）的 agent 都从这里接：把它的事件翻译成公司通用的事件，把它的请示转给老板。
// 每一家自己的启动办法写在各自的文件里（比如 opencode.js），这里不认识任何一家。
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { classify } from '../activity.js';
import { connect } from './stdio_rpc.js';
import { tt, N, getLang } from '../lang.js';

const MCP = fileURLToPath(new URL('../mcp_office.js', import.meta.url));
export const FAIL = { max_tokens: N('话太长，没说完就断了'), max_turn_requests: N('步骤太多，停在半路了'), refusal: N('模型拒绝了这个任务') };

/** 各家工具名不同，先换成公司通用的说法：[名字, 参数] */
export function toolOf(title, kind, i = {}) {
  const file = i.filePath ?? i.filepath ?? i.path ?? i.file_path ?? '';
  switch (title) {
    case 'write': return ['Write', { file_path: file, content: i.content ?? '' }];
    case 'edit': case 'multiedit': case 'patch': case 'apply_patch': return ['Edit', { file_path: file, content: i.newString ?? i.patchText ?? i.diff ?? '' }];
    case 'read': return ['Read', { file_path: file }];
    case 'grep': return ['Grep', { pattern: i.pattern ?? '', path: i.path }];
    case 'glob': case 'list': return ['Glob', { pattern: i.pattern ?? '', path: i.path }];
    case 'bash': case 'shell': return ['Bash', { command: i.command ?? '', description: i.description ?? '' }];
    case 'webfetch': return ['WebFetch', { url: i.url ?? '' }];
    case 'websearch': case 'codesearch': return ['WebSearch', { query: i.query ?? '' }];
    case 'todowrite': return ['TodoWrite', i];
    case 'task': return ['Task', i];
    case 'office_staff': return ['mcp__office__staff', i];
    case 'office_assign': return ['mcp__office__assign', i];
    case 'office_note': return ['mcp__office__note', i];
  }
  if (i.command) return ['Bash', { command: i.command, description: i.description ?? '' }];
  if (kind === 'edit' && file) return ['Edit', { file_path: file, content: i.newString ?? i.diff ?? '' }];
  if (kind === 'read' && file) return ['Read', { file_path: file }];
  if (kind === 'fetch') return i.url ? ['WebFetch', { url: i.url }] : ['WebSearch', { query: i.query ?? '' }];
  return [title, i];
}
const textOf = c => (c ?? []).map(x => x?.content?.text ?? '').join('\n');
const todo = i => (i.todos ?? []).map(t => `${t.status === 'completed' ? '✓' : '·'} ${t.content}`).join('\n');

/** 一次任务里的事件。工具名只在第一条里可靠（后面会变成文件名之类的标题），所以记下来。
 *  shape(u)：有的家不给 rawInput、标题也不是工具名（比如 Gemini），由它自己说出 { name, input } */
export function makeTranslate(shape) {
  const calls = new Map(); let said = '', id = null, last = '';
  // 一段话是一小块一小块来的：说完了才一起交出去
  const flush = () => { const t = said.trim(); said = ''; id = null; if (!t) return []; last = t; return [{ type: 'text', text: t, parent: null }]; };
  const think = () => ({ type: 'activity', kind: 'think', label: tt('在想'), file: '', tool: '', toolId: null, parent: null, detail: '' });
  let thinking = false;
  function call(u) {
    const own = shape?.(u), c = calls.get(u.toolCallId) ?? { name: own?.name ?? u.title ?? '', kind: u.kind, input: {}, shown: false }; calls.set(u.toolCallId, c);
    if (u.rawInput) c.input = { ...c.input, ...u.rawInput };
    if (own?.input) c.input = { ...c.input, ...Object.fromEntries(Object.entries(own.input).filter(([, v]) => v !== '' && v != null)) };
    const [tool, input] = toolOf(c.name, c.kind, c.input), out = [], base = { toolId: u.toolCallId, parent: null };
    if (!c.shown && (Object.keys(c.input).some(k => k !== 'cwd') || ['completed', 'failed'].includes(u.status))) {
      c.shown = true; const a = classify(tool, input);
      if (tool === 'Task') out.push({ type: 'subagent_start', subId: u.toolCallId, title: input.description || tt('帮忙'), agentType: input.subagent_type ?? '', model: '', task: input.prompt ?? '' });
      if (['Write', 'Edit'].includes(tool) && input.content && (a.kind !== 'draw' || tool === 'Write')) out.push({ type: 'live', ...a, tool, parent: null, body: input.content });
      out.push({ type: 'activity', ...a, tool, ...base, detail: tool === 'Bash' ? input.command : tool === 'TodoWrite' ? todo(input) : input.content ?? (tool.startsWith('mcp__') || tool === 'Task' ? JSON.stringify(input, null, 1) : input.url ?? input.query ?? input.pattern ?? input.file_path ?? '') });
    }
    const text = u.rawOutput?.output ?? textOf(u.content);
    if (u.status === 'completed' || u.status === 'failed') {
      const ok = u.status === 'completed' && !(u.rawOutput?.metadata?.exit > 0);
      if (tool === 'Task') { const r = String(text).match(/<task_result>\s*([\s\S]*?)\s*<\/task_result>/)?.[1] ?? text; if (r) out.push({ type: 'text', text: r, parent: u.toolCallId }); }
      out.push({ type: 'tool_result', ...base, ok, text: String(u.rawOutput?.error ?? text ?? '').slice(0, 4000) });
    } else if (tool === 'Bash' && text) out.push({ type: 'output', ...base, text: String(text).slice(-4000) });
    return out;
  }
  const translate = u => {
    switch (u.sessionUpdate) {
      case 'agent_message_chunk': { thinking = false; const out = id && u.messageId !== id ? flush() : []; id = u.messageId; said += u.content?.text ?? ''; return out; }
      case 'agent_thought_chunk': { const out = flush(); if (thinking) return out; thinking = true; return [...out, think()]; }
      case 'tool_call': case 'tool_call_update': thinking = false; return [...flush(), ...call(u)];
      default: return [];
    }
  };
  return Object.assign(translate, { flush, calls, last: () => last });
}

/** ACP 的请示 -> 问老板 -> 答复 */
export function makeAsk(call, calls, shape) {
  const said = new Map();                                    // 同一步里同一件事只问一次
  const ok = (tool_name, input, tool_use_id) => {
    const k = `${tool_use_id}|${tool_name}|${JSON.stringify(input)}`;
    if (!said.has(k)) said.set(k, (async () => { try { return JSON.parse(await call('permission', { tool_name, input, tool_use_id })).behavior === 'allow'; } catch { return false; } })());
    return said.get(k);
  };
  return async (method, p) => {
    if (method === 'fs/write_text_file') return {};           // 它自己会写，这里只是知会一声
    if (method !== 'session/request_permission') throw new Error(tt('不支持'));
    const t = p.toolCall, known = calls.get(t.toolCallId), own = shape?.(t), i = { ...known?.input, ...own?.input, ...t.rawInput };
    let [tool, input] = toolOf(known?.name || own?.name || t.title, known?.kind ?? t.kind, i);
    const pick = kind => { const o = p.options?.find(o => o.kind === kind); return { outcome: o ? { outcome: 'selected', optionId: o.optionId } : { outcome: 'cancelled' } }; };
    if (tool.startsWith('mcp__office__')) return pick('allow_once');      // 公司自己的工具（看名单、派活、带话）不用问
    // 要碰外面的文件夹时，它报的是文件夹；写清楚到底是哪个文件
    if (['Write', 'Edit'].includes(tool)) input = { file_path: input.file_path || t.locations?.[0]?.path || '', content: t.content?.find(c => c.type === 'diff')?.newText ?? input.content };
    else if (tool === 'Read') input = { file_path: input.file_path || t.locations?.[0]?.path || '' };
    return pick(await ok(tool, input, t.toolCallId) ? 'allow_once' : 'reject_once');
  };
}

export const office = agent => (agent ? [{ name: 'office', command: process.execPath, args: [MCP], env: Object.entries({ OFFICE_AGENT_URL: agent.url, OFFICE_DELEGATE: agent.delegate ? '1' : '0', OFFICE_ASK: '0', OFFICE_LANG: getLang() }).map(([name, value]) => ({ name, value })) }] : []);

/** proc：已经起好的进程（比如 ssh 到远程电脑上起的，2026-12-29），不用再起 */
export function open({ bin, args, env, name, cwd, note, ask, closed, proc = null }) {
  const link = connect(bin, args, { cwd, env: { ...env, PWD: cwd }, name, extra: { jsonrpc: '2.0' }, note, ask, closed, proc });
  const ready = link.call('initialize', { protocolVersion: 1, clientCapabilities: {}, clientInfo: { name: 'agent_office', title: '动物工友会', version: '1' } });
  ready.catch(() => {});
  return { ...link, call: async (m, p) => { await ready; return link.call(m, p); } };
}

/** how(job) 给出 { bin, args, env, name, options, done, shape, load, pickModel, prompt, explain }（远程的还有 proc、where、mcpServers，见 open 和下面 about）：
 *  options 是开工前要拨好的开关；mode：用 session/set_mode 换的模式（Gemini 的 autoEdit）；shape 见 makeTranslate；load：接着旧对话用的方法（默认 session/resume，Gemini 是 session/load）；
 *  pickModel(可用的, 想要的)：用 session/set_model 换模型的家（Gemini）挑一个；prompt(任务)：要发的话（比如第一句前面加人设）；explain(报错)：换成老板看得懂的话 */
export function run(job, emit, how) {
  const at = Date.now(); let translate = makeTranslate(), over = false, link, main, live = false, stopped = false, set = null;
  const end = e => { if (over) return; over = true; for (const x of translate.flush()) emit(x); emit(e); link?.close(); set?.done?.(); };
  const fail = text => end({ type: 'finished', ok: false, text: set?.explain?.(text) ?? text, ms: Date.now() - at, denied: [] });
  (async () => {
    set = how(job); translate = makeTranslate(set.shape);
    link = open({ ...set, cwd: job.cwd, closed: fail, ask: makeAsk(job.call, translate.calls, set.shape),
      note: (m, p) => { if (!live || over || m !== 'session/update' || p.sessionId !== main) return; for (const e of translate(p.update)) emit(e); } });      // 接上旧对话时会先重播一遍，不算
    // where()：在远程电脑上时，等那边报到后的真实文件夹（ACP 要完整路径，job.cwd 可能是 ~/ 开头的）；mcpServers：远程那边起不了这台电脑上的对讲机，给空的
    const about = { cwd: (await set.where?.()) ?? job.cwd, mcpServers: set.mcpServers ?? office(job.agent) };
    const s = job.sessionId ? await link.call(job.fork ? 'session/fork' : set.load ?? 'session/resume', { sessionId: job.sessionId, ...about }) : await link.call('session/new', about);
    main = s?.sessionId ?? job.sessionId;
    const want = set.options?.model, have = s?.models?.availableModels?.map(m => m.modelId);
    if (want && have && set.pickModel) {                     // 用 session/set_model 换模型的家：挑一个现在能用的
      const m = set.pickModel(have, want); if (!m) throw new Error(tt('现在用不了 {value} 这个模型', { value: want }));
      if (m !== s.models.currentModelId) await link.call('session/set_model', { sessionId: main, modelId: m });
    }
    if (set.mode && s?.modes?.availableModes?.some(m => m.id === set.mode) && s.modes.currentModeId !== set.mode) await link.call('session/set_mode', { sessionId: main, modeId: set.mode });
    for (const [configId, value] of Object.entries(set.options ?? {})) {
      const o = s?.configOptions?.find(o => o.id === configId); if (!o || !value || o.currentValue === value) continue;
      if (configId === 'model' && !o.options.some(x => x.value === value)) throw new Error(tt('现在用不了 {value} 这个模型', { value }));
      await link.call('session/set_config_option', { sessionId: main, configId, value });
    }
    if (stopped) return fail(tt('被叫停了'));
    emit({ type: 'session', sessionId: main, model: set.options?.model ?? '' }); live = true;
    const r = await link.call('session/prompt', { sessionId: main, prompt: [{ type: 'text', text: set.prompt?.(job) ?? job.prompt }] });
    for (const x of translate.flush()) emit(x);
    if (stopped || r.stopReason === 'cancelled') return fail(tt('被叫停了'));
    end({ type: 'finished', ok: r.stopReason === 'end_turn', text: FAIL[r.stopReason] ? tt(FAIL[r.stopReason]) : translate.last(), ms: Date.now() - at, denied: [] });
  })().catch(e => fail(e.message));
  return { stop: () => {
    stopped = true;
    if (live && !over) link.tell('session/cancel', { sessionId: main });
    setTimeout(() => { if (!over) { fail(tt('被叫停了')); link?.kill(); } }, 2500).unref();
  } };
}
