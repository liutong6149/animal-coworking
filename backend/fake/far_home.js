// 测试用的“别处”：一个假的家目录，那边跑的 sh 是真的（用本机的 sh 代替登录过去）
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { randomUUID as uid } from 'node:crypto';

export const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-far-'));
export const noSh = spawnSync('sh', ['-c', 'echo ok']).status !== 0 && '这台电脑上没有 sh';
export const msg = (type, text, more = {}) => JSON.stringify({ type, uuid: uid(), cwd: '/home/me/proj', timestamp: '2026-12-28T01:00:00Z', message: type === 'user' ? { content: text } : { model: 'claude-opus-5', usage: { input_tokens: 5, cache_read_input_tokens: 20000 }, content: [{ type: 'text', text }] }, ...more });
/** 假的那台电脑：run 和 ssh() 一样只交回记号后面的 */
export function far() {
  const home = tmp(), dir = path.join(home, '.claude', 'projects', '-home-me-proj'), ran = []; fs.mkdirSync(dir, { recursive: true });
  fs.mkdirSync(path.join(home, 'bin')); fs.writeFileSync(path.join(home, 'bin', 'claude'), '#!/bin/sh\ncat "$HOME/open.json"\n', { mode: 0o755 }); fs.writeFileSync(path.join(home, 'open.json'), '[]');      // 假的 claude agents
  const run = async (host, script) => {
    ran.push(script); const r = spawnSync('sh', ['-s'], { input: `PATH="$HOME/bin:$PATH"\n${script}`, env: { ...process.env, HOME: home.replaceAll('\\', '/'), CLAUDE_CONFIG_DIR: '', PATH: process.env.PATH }, maxBuffer: 1e8 });
    const i = r.stdout.indexOf('@@office@@\n'); assert.ok(i >= 0, String(r.stderr)); return r.stdout.subarray(i + 11);
  };
  const put = (id, rows, at = 1e9) => { const f = path.join(dir, `${id}.jsonl`); fs.writeFileSync(f, rows.join('\n') + '\n'); fs.utimesSync(f, at, at); return f; };
  return { home, dir, run, ran, put };
}
