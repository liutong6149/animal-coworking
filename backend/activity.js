// 把各家 agent 的工具调用归成游戏认识的几种"活动"。屏幕画什么只看这里的 kind。
import path from 'node:path';
import { tt, sep } from './lang.js';
const DOC = new Set(['.md', '.tex', '.txt', '.docx', '.pdf', '.html', '.bib']);
const IMG = new Set(['.png', '.jpg', '.jpeg', '.svg', '.webp', '.gif']);
export const KINDS = ['idle', 'draw', 'think', 'read', 'search', 'code', 'write', 'run', 'plan', 'delegate', 'waiting', 'done', 'error'];

export const isImage = f => IMG.has(path.extname(f).toLowerCase());

export function classify(tool, input = {}) {
  const file = input.file_path || input.notebook_path || input.path || '';
  const base = file ? path.win32.basename(file) : '';
  const ext = path.extname(base).toLowerCase();
  switch (tool) {
    case 'Read': return { kind: 'read', label: tt('在读 {base}', { base }), file };
    case 'Glob': case 'Grep': return { kind: 'search', label: tt('在找 {1}', { 1: input.pattern ?? '' }), file: '' };
    case 'WebSearch': return { kind: 'search', label: tt('在搜 {1}', { 1: input.query ?? '' }), file: '' };
    case 'WebFetch': return { kind: 'read', label: tt('在看网页 {1}', { 1: input.url ?? '' }), file: '' };
    case 'Write': case 'Edit': case 'MultiEdit': case 'NotebookEdit':
      if (IMG.has(ext)) return { kind: 'draw', label: tt('在画 {base}', { base }), file };
      return { kind: DOC.has(ext) ? 'write' : 'code', label: tt('在写 {base}', { base }), file };
    case 'Bash': case 'PowerShell':
      return { kind: 'run', label: input.description || String(input.command ?? '').slice(0, 80), file: '' };
    case 'Task': case 'Agent': return { kind: 'delegate', label: tt('派活：{1}', { 1: input.description ?? '' }), file: '' };
    case 'mcp__office__assign': return { kind: 'delegate', label: tt('派活：{1}', { 1: (Array.isArray(input.jobs) ? input.jobs : []).map(j => j?.name).filter(Boolean).join(sep()) }), file: '' };
    case 'mcp__office__note': return { kind: 'delegate', label: tt('给{1}带话', { 1: input.name ?? tt('同事') }), file: '' };
    case 'mcp__office__staff': return { kind: 'plan', label: tt('看看谁有空'), file: '' };
    case 'TodoWrite': case 'TaskCreate': case 'TaskUpdate': return { kind: 'plan', label: tt('在列计划'), file: '' };
    default: return { kind: 'think', label: tt('在用 {tool}', { tool }), file };
  }
}
