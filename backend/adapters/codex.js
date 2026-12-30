// Codex 分部的员工：每个任务开一条连接，把 Codex 的事件翻译成公司通用的事件，把它的请示转给老板。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { classify } from '../activity.js';
import { big } from '../danger.js';
import { open, budget } from './codex_link.js';
import { tt, N, getLang } from '../lang.js';
import { isFar } from '../far.js';
import { tools as officeTools } from '../office_tools.js';

export const words = { hint: N('用户提到同事，或者要你把活交给别人时：用 office 的 staff 工具 看名单，用 office 的 assign 工具 派给 ta，做完会把结果交回来；只是带一句话，用 office 的 note 工具。'),
  staff: N('office 的 staff 工具'), assign: N('office 的 assign 工具'), helper: N('你自己的子 agent（spawn_agent）'),
  note: N('新建或修改文本文件（包括 svg）时用 apply_patch，不要用命令去写。写比较长的东西之前，先用一句话说说打算怎么做。') };
const MCP = fileURLToPath(new URL('../mcp_office.js', import.meta.url));

/** 去掉 Windows 上套在外面的 powershell -Command "…"，只留真正的命令 */
export function plain(command, actions) {
  const a = (actions ?? []).map(x => x.command).filter(Boolean);
  if (a.length) return a.join('; ');
  const m = String(command ?? '').match(/^"?[^"]*(?:powershell|pwsh|cmd|bash)(?:\.exe)?"?\s+(?:-NoProfile\s+)?(?:-Command|\/c|-lc|-c)\s+([\s\S]+)$/i);
  return m ? m[1].trim().replace(/^(['"])([\s\S]*)\1$/, '$2') : String(command ?? '');
}
function commandOf(i) {
  const a = i.commandActions ?? [], command = plain(i.command, a);
  if (a.length && a.every(x => x.type === 'read')) return { tool: 'Read', ...classify('Read', { file_path: a.at(-1).path || a.at(-1).name }), detail: command };
  if (a.length && a.every(x => x.type !== 'unknown')) {
    const s = a.find(x => x.type === 'search');
    return s ? { tool: 'Grep', ...classify('Grep', { pattern: s.query ?? '' }), detail: command } : { tool: 'Glob', kind: 'search', label: tt('在翻文件夹 {1}', { 1: a[0].path ? path.basename(a[0].path) : '' }).trim(), file: '', detail: command };
  }
  return { tool: 'Bash', ...classify('Bash', { command }), detail: command };
}
// 新文件给的是全文，改文件给的是差异：差异里只看新写的行
const added = c => (c.kind?.type === 'add' ? c.diff : c.diff.split('\n').filter(l => l.startsWith('+') && !l.startsWith('+++')).map(l => l.slice(1)).join('\n'));
const textOf = r => (r?.content ?? []).map(x => x?.text ?? '').join('\n');
// Codex 爱把文件名写成带长路径的链接：只留名字，网址保留
const unlink = s => String(s ?? '').replace(/\[([^\]\n]+)\]\((?!https?:)[^)\n]*\)/g, '$1');
const short = s => String(s ?? '').replace(/\s+/g, ' ').trim().slice(0, 40);

/** main 是这个员工自己的对话编号；别的编号是 ta 的帮手。now、read 只为方便测试 */
export function makeTranslate(main, { now = Date.now, read = f => { try { return fs.readFileSync(f, 'utf8').slice(0, 60000); } catch { return ''; } } } = {}) {
  const subs = new Set(), files = new Map(), out = new Map(); let said = '', final = '', error = '', plans = 0;
  const helper = (id, task, model = '') => { if (id === main || subs.has(id)) return []; subs.add(id); return [{ type: 'subagent_start', subId: id, title: short(task) || tt('帮忙'), agentType: '', model: model ?? '', task: task ?? '' }]; };
  const gone = id => (subs.has(id) ? [{ type: 'subagent_end', subId: id }] : []);
  function item(i, parent, over) {
    const act = a => ({ type: 'activity', toolId: i.id, parent, detail: '', ...a }), res = (ok, text = '', toolId = i.id) => ({ type: 'tool_result', toolId, ok, text: String(text ?? '').slice(0, 4000), parent });
    switch (i.type) {
      case 'reasoning': return over ? [] : [act({ kind: 'think', label: tt('在想'), file: '', tool: '' })];
      case 'agentMessage': { const text = unlink(i.text); if (!over || !text.trim()) return []; if (!parent) { said = text; if (i.phase === 'final_answer') final = text; } return [{ type: 'text', text, parent }, ...(i.phase === 'commentary' ? [act({ kind: 'think', label: tt('在忙'), file: '', tool: '' })] : [])]; }      // 说完打算就动手；写的过程 Codex 不外传，写完才给
      case 'commandExecution': out.delete(i.id); return over ? [res(i.status === 'completed' && !i.exitCode, i.aggregatedOutput)] : [act(commandOf(i))];
      case 'fileChange': {
        files.set(i.id, i.changes);
        return i.changes.flatMap((c, k) => {
          const a = classify('Write', { file_path: c.path }), toolId = `${i.id}#${k}`, ok = i.status === 'completed', live = body => (body ? [{ type: 'live', ...a, tool: 'Write', parent, body }] : []);
          if (c.kind?.type === 'delete') return over ? [res(ok, tt('删掉了'), toolId)] : [act({ tool: 'Delete', toolId, kind: 'code', label: tt('删掉 {1}', { 1: path.win32.basename(c.path) }), file: '', detail: c.path })];
          if (over) return [...(ok && a.kind !== 'draw' ? live(read(c.path)) : ok && c.path.toLowerCase().endsWith('.svg') ? live(read(c.path)) : []), res(ok, '', toolId)];
          return [...(a.kind === 'draw' && c.kind?.type !== 'add' ? [] : live(added(c))), act({ ...a, tool: 'Write', toolId, detail: c.diff })];
        });
      }
      case 'dynamicToolCall': return over ? [res(i.status === 'completed' && i.success !== false, (i.contentItems ?? []).map(x => x?.text ?? '').join('\n'))] : [act({ ...classify(`mcp__office__${i.tool}`, i.arguments ?? {}), tool: `mcp__office__${i.tool}`, detail: JSON.stringify(i.arguments ?? {}, null, 1) })];      // 远程员工的公司工具
      case 'mcpToolCall': return over ? [res(i.status === 'completed' && !i.error, i.error?.message ?? textOf(i.result))] : [act({ ...classify(`mcp__${i.server}__${i.tool}`, i.arguments ?? {}), tool: `mcp__${i.server}__${i.tool}`, detail: JSON.stringify(i.arguments ?? {}, null, 1) })];
      case 'webSearch': {
        if (!over) return [];                                    // 开始时还不知道要搜什么
        const url = i.action?.url, q = i.query || i.action?.query || i.action?.queries?.[0] || '';
        return [act({ ...(url ? classify('WebFetch', { url }) : classify('WebSearch', { query: q })), tool: url ? 'WebFetch' : 'WebSearch', detail: url ?? q }), res(true)];
      }
      case 'imageView': return over ? [] : [act({ ...classify('Read', { file_path: i.path }), tool: 'Read' })];
      case 'imageGeneration':
        if (!over) return [act({ kind: 'draw', label: tt('在画图'), file: '', tool: 'ImageGen' })];
        return i.savedPath ? [act({ ...classify('Write', { file_path: i.savedPath }), tool: 'Write' }), res(true)] : [res(false, tt('图没有画成'))];
      case 'collabAgentToolCall':
        return [...(i.tool === 'spawnAgent' ? (i.receiverThreadIds ?? []).flatMap(t => helper(t, i.prompt, i.model)) : []),
          ...Object.entries(i.agentsStates ?? {}).flatMap(([t, s]) => (['completed', 'errored', 'shutdown', 'interrupted'].includes(s?.status) ? gone(t) : []))];
      case 'subAgentActivity': return i.kind === 'started' ? helper(i.agentThreadId, path.posix.basename(i.agentPath ?? ''), i.model) : ['completed', 'interrupted'].includes(i.kind) ? gone(i.agentThreadId) : [];
      case 'contextCompaction': return over ? [] : [act({ kind: 'think', label: tt('在整理记忆'), file: '', tool: '' })];
      default: return [];
    }
  }
  const translate = (method, p) => {
    const parent = p.threadId && p.threadId !== main ? p.threadId : null;
    switch (method) {
      case 'item/started': return item(p.item, parent, false);
      case 'item/completed': return item(p.item, parent, true);
      case 'thread/started': return p.thread?.parentThreadId ? helper(p.thread.id, p.thread.agentNickname ?? p.thread.preview, p.thread.model) : [];
      case 'item/commandExecution/outputDelta': {
        const o = out.get(p.itemId) ?? { text: '', last: 0 }; out.set(p.itemId, o); o.text = (o.text + p.delta).slice(-4000);
        if (now() - o.last < 300) return []; o.last = now(); return [{ type: 'output', toolId: p.itemId, parent, text: o.text }];
      }
      case 'item/fileChange/patchUpdated': files.set(p.itemId, p.changes); return p.changes.slice(-1).flatMap(c => (c.kind?.type === 'add' ? [{ type: 'live', ...classify('Write', { file_path: c.path }), tool: 'Write', parent, body: c.diff }] : []));
      case 'turn/plan/updated': return [{ type: 'activity', kind: 'plan', label: tt('在列计划'), file: '', tool: 'TodoWrite', toolId: `plan${++plans}`, parent, detail: (p.plan ?? []).map(s => `${s.status === 'completed' ? '✓' : '·'} ${s.step}`).join('\n') }];
      case 'account/rateLimits/updated': return [budget(p.rateLimits)];
      case 'error': if (!p.willRetry && !parent) error = p.error?.message ?? ''; return [];
      case 'turn/completed': {
        if (parent) return gone(parent);
        const t = p.turn, ok = t.status === 'completed';
        return [{ type: 'finished', ok, text: ok ? final || said : t.status === 'interrupted' ? tt('被叫停了') : t.error?.message || error || tt('没有做完'), ms: t.durationMs ?? 0, denied: [] }];
      }
      default: return [];
    }
  };
  return Object.assign(translate, { files });
}

/** 开工时的设置。别人的项目里（careful）改文件也要先问 */
/** auto：员工设成“自动”，像 Codex 自己的自动模式：工作文件夹里直接改，不再每写一次都申请（careful 的只读不用）。
 *  干活的文件夹是“大地方”（D:\\work、家目录这种）时不放开：沙盒里的命令不经过我们的规则，整个项目一句话就能删 */
export function settings({ model, effort, persona, careful, agent, cwd, web, auto = false, place }, others = []) {
  const config = { web_search: web ? 'live' : 'cached', ...(effort ? { model_reasoning_effort: effort } : {}) };
  for (const n of others) config[`mcp_servers.${/^[\w-]+$/.test(n) ? n : JSON.stringify(n)}.enabled`] = false;      // 只留公司自己的对讲机
  if (agent && !isFar(place)) config['mcp_servers.office'] = { command: process.execPath, args: [MCP], tool_timeout_sec: 86400, env: { OFFICE_AGENT_URL: agent.url, OFFICE_DELEGATE: agent.delegate ? '1' : '0', OFFICE_ASK: '0', OFFICE_LANG: getLang() } };
  return { model, cwd, approvalPolicy: 'on-request', approvalsReviewer: 'user', sandbox: careful && !(auto && !big(cwd)) ? 'read-only' : 'workspace-write', ...(persona ? { developerInstructions: persona } : {}), config };
}

/** Codex 的请示 -> 问老板 -> 答复 */
export function makeAsk(call, files) {
  const ok = async (tool_name, input, tool_use_id) => { try { return JSON.parse(await call('permission', { tool_name, input, tool_use_id })).behavior === 'allow'; } catch { return false; } };
  return async (method, p) => {
    switch (method) {
      case 'item/commandExecution/requestApproval': {
        const n = p.networkApprovalContext;
        const yes = n ? await ok('WebFetch', { url: `${n.protocol}://${n.host}` }, p.itemId) : await ok('Bash', { command: plain(p.command, p.commandActions), description: p.reason ?? '' }, p.itemId);
        return { decision: yes ? 'accept' : 'decline' };
      }
      case 'item/fileChange/requestApproval': {
        const list = files.get(p.itemId) ?? [];
        if (!list.length) return { decision: (await ok(tt('改文件'), { 原因: p.reason ?? tt('没有说明'), 位置: p.grantRoot ?? '' }, p.itemId)) ? 'accept' : 'decline' };
        for (const [k, c] of list.entries()) if (!(await ok('Write', { file_path: c.path, content: c.kind?.type === 'delete' ? tt('（删掉这个文件）') : c.diff }, `${p.itemId}#${k}`))) return { decision: 'decline' };
        return { decision: 'accept' };
      }
      case 'item/permissions/requestApproval': return { permissions: (await ok(tt('更多权限'), { 原因: p.reason ?? tt('没有说明'), 权限: p.permissions }, p.itemId)) ? p.permissions : {}, scope: 'turn' };
      case 'mcpServer/elicitation/request': return { action: p.serverName === 'office' ? 'accept' : 'decline', content: p.serverName === 'office' ? {} : null, _meta: null };
      case 'item/tool/call': {                                  // 远程员工用公司工具（看名单、派活、带话）：那边连不到这台电脑，走这条管道
        try { return { contentItems: [{ type: 'inputText', text: String(await call(p.tool, p.arguments ?? {})) }], success: true }; }
        catch (e) { return { contentItems: [{ type: 'inputText', text: e.message }], success: false }; }
      }
      case 'item/tool/requestUserInput': return { answers: {} };                    // 不在这里答题：让 ta 按自己的判断做，或在汇报里问
      default: throw new Error(tt('不支持'));
    }
  };
}

/** 远程员工的公司工具：那边起不了这台电脑上的对讲机，用 Codex 的 dynamicTools（工具调用从同一条管道问回来，见 makeAsk 的 item/tool/call） */
export const farTools = agent => (agent ? officeTools({ delegate: !!agent.delegate, ask: false }).map(t => ({ type: 'function', name: t.name, description: t.description, inputSchema: t.inputSchema })) : []);

export function run(job, emit) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith('OFFICE_')));      // 员工拿不到界面钥匙
  const far = isFar(job.place) ? job.place : null;                         // 在远程电脑 / WSL 上（2026-12-29）：ssh 过去起那边的 Codex
  if (job.place?.folder) env.CODEX_HOME = job.place.folder;                  // 这段对话在另一个 Codex 文件夹里
  let over = false, link, main, turn, stopped = false, translate = null; const early = [];
  const end = e => { if (over) return; over = true; emit(e); link?.close(); };
  const fail = text => end({ type: 'finished', ok: false, text: /active writer/i.test(text) ? tt('这段对话被 Codex 桌面版占着（同一段对话只能一个地方写）。桌面版看过的对话会一直挂着，关掉窗口不够：等那边的任务做完，从右下角托盘里退出 ChatGPT，再派一次。') : text, ms: 0, denied: [] });
  const note = (method, p) => {
    if (!translate) return void early.push([method, p]);
    for (const e of translate(method, p)) if (e.type === 'finished') end(e); else if (!over) emit(e);
  };
  (async () => {
    let ask = null;
    link = open({ cwd: job.cwd, env, note, ask: (m, p) => ask(m, p), closed: fail, ...(far ? { far, make: !!job.make, home: far.codexHome ?? '', arrived: (at, home) => emit({ type: 'arrived', at, home }), experimental: !!job.agent, ...(job.open ? { start: job.open } : {}) } : {}) });
    const { config } = await link.call('config/read', { includeLayers: false, cwd: job.cwd });
    const set = settings(job, Object.keys(config?.mcp_servers ?? {}));
    // 从以前的对话分出副本：记下分开时说到哪一轮，以后接回去用
    const last = async id => (await link.call('thread/turns/list', { threadId: id, limit: 1, sortDirection: 'desc', itemsView: 'notLoaded' }).catch(() => null))?.data[0]?.id ?? null;
    const tail = job.fork ? await last(job.sessionId) : null;
    const resume = p => link.call('thread/resume', p).catch(e => {      // 远程那边的原对话正开着（同一段对话只能一个地方写）：另开一条分支，不打乱它
      if (!far || !/active writer/i.test(e.message)) throw e; emit({ type: 'forked' }); return link.call('thread/fork', p);
    });
    const t = job.sessionId ? await (job.fork ? link.call('thread/fork', { threadId: job.sessionId, excludeTurns: true, ...set }) : resume({ threadId: job.sessionId, excludeTurns: true, ...set })) : await link.call('thread/start', { ...set, serviceName: 'agent_office', ...(far && job.agent ? { dynamicTools: farTools(job.agent) } : {}) });
    main = t.thread.id; translate = makeTranslate(main); ask = makeAsk(job.call, translate.files);
    emit({ type: 'session', sessionId: main, model: t.model, ...(tail ? { tail, mine: await last(main) } : {}) });
    for (const x of early.splice(0)) note(...x);
    if (stopped) return fail(tt('被叫停了'));
    const r = await link.call('turn/start', { threadId: main, input: [{ type: 'text', text: job.prompt, text_elements: [] }], ...(job.effort ? { effort: job.effort } : {}) });
    turn = r.turn.id;
  })().catch(e => { fail(e.message); });
  // 干到一半插一句话；插不进去返回 false
  const say = async text => { if (!turn || over) return false; try { await link.call('turn/steer', { threadId: main, expectedTurnId: turn, input: [{ type: 'text', text, text_elements: [] }] }); return true; } catch { return false; } };
  return { say, stop: () => {
    stopped = true;
    if (turn && !over) link.call('turn/interrupt', { threadId: main, turnId: turn }).catch(() => {});
    setTimeout(() => { if (!over) { fail(tt('被叫停了')); link?.kill(); } }, 2500).unref();
  } };
}
