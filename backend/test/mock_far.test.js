// 本机一家都没装、只用远程电脑的人（2026-12-29，老板在 Mac 上只 ssh 到服务器干活）：
// 一家都没装也是真实模式（2026-12-29 起打包版不再自动模拟）；能加远程电脑；示例员工招在能跑的地方，都跑不了就是“模拟”的
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import net from 'node:net';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { Places } from '../places.js';
import { far, noSh } from '../fake/far_home.js';
const staffOf = f => { const s = JSON.parse(fs.readFileSync(f, 'utf8')); return Object.entries(s).filter(([k]) => !k.startsWith('_')).map(([, v]) => v); };

const here = path.dirname(fileURLToPath(import.meta.url)), wait = ms => new Promise(r => setTimeout(r, ms));
const freePort = () => new Promise(ok => { const s = net.createServer().listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => ok(p)); }); });
async function start(t, dir, port) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(PATH|APPDATA|USERPROFILE|OFFICE_.*|CLAUDE_BIN|CODEX_BIN|OPENCODE_BIN|GEMINI_BIN)$/i.test(k)));
  const p = spawn(process.execPath, [path.join(here, '../server.js')], { env: { ...env, PATH: 'C:\\nowhere', APPDATA: dir, USERPROFILE: dir, HOME: dir, OFFICE_NOTOOLS: '1', OFFICE_NOREG: '1', OFFICE_NOSYNC: '1', OFFICE_HOME: dir, OFFICE_AUTO: '1', OFFICE_PORT: port, OFFICE_KEY: 'k' }, windowsHide: true });
  t.after(() => p.kill());
  let ws; for (let i = 0; i < 50 && !ws; i++) { await wait(200); ws = await new Promise(ok => { const w = new WebSocket(`ws://127.0.0.1:${port}/?key=k`); w.on('open', () => ok(w)); w.on('error', () => ok(null)); }); }
  const got = []; ws.on('message', m => got.push(JSON.parse(m)));
  const next = async (f, ms = 15000) => { for (let i = 0; i < ms / 50; i++) { const m = got.find(f); if (m) { got.splice(got.indexOf(m), 1); return m; } await wait(50); } return null; };
  return { ws, next, send: m => ws.send(JSON.stringify(m)) };
}

test('本机一家都没装，但加过远程电脑：照样是真实模式（本机的几家写“没有安装”），远程连不上时示例员工是“模拟”的', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-mockfar-'));
  fs.writeFileSync(path.join(dir, 'remotes.json'), JSON.stringify([{ name: 'srv', host: 'no-such-host.invalid' }]));
  const g = await start(t, dir, await freePort()), m = await g.next(x => x.type === 'snapshot');
  assert.equal(m.mode, 'real', '有远程电脑：不自动进模拟模式');
  assert.ok(m.departments.filter(d => d.missing).length >= 3, '本机的几家都是没有安装');
  await wait(1500);
  assert.deepEqual(staffOf(path.join(dir, 'state.json')).map(e => e.department), ['demo', 'demo'], '远程电脑连不上：不招成跑不了的，招“模拟”的');
  g.ws.close();
});

test('一家都没装、也没远程电脑：照样真实模式，说一声怎么办；示例员工是“模拟”的；能加远程电脑', async t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-mockfar-'));
  const g = await start(t, dir, await freePort()), m = await g.next(x => x.type === 'snapshot');
  assert.deepEqual([m.mode, m.alone, m.employees.map(e => e.department)], ['real', true, ['demo', 'demo']], '真实模式；没有能跑的：游戏里提示；两位“模拟”员工在干活');
  g.send({ type: 'history' });
  assert.ok(await g.next(x => x.type === 'remotes'), '“在哪里找对话”那一块照样有');
  g.send({ type: 'remote_add', host: 'no-such-host.invalid', name: 'srv' });
  assert.equal((await g.next(x => x.type === 'remote_added'))?.name, 'srv');
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(dir, 'remotes.json'), 'utf8')).map(h => h.host), ['no-such-host.invalid'], '记进 remotes.json');
  await wait(1000);
  assert.equal(staffOf(path.join(dir, 'state.json')).length, 2, '加了远程电脑也不再补招');
  g.ws.close();
});

test('试连：看那边装了 Claude Code、Codex 还是 Gemini', { skip: noSh }, async () => {
  const f = far(), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'office-mockfar-')), pl = new Places(path.join(dir, 'r.json'), { run: f.run });
  pl.add({ host: 'my-server' });
  assert.deepEqual(await pl.probe('my-server'), { claude: true, codex: false, gemini: false, opencode: false });
  fs.writeFileSync(path.join(f.home, 'bin', 'codex'), '#!/bin/sh\nexit 0\n', { mode: 0o755 });
  assert.deepEqual(await pl.probe('my-server'), { claude: true, codex: true, gemini: false, opencode: false });
  fs.writeFileSync(path.join(f.home, 'bin', 'gemini'), '#!/bin/sh\nexit 0\n', { mode: 0o755 });      // 远程 Gemini（2026-12-29）
  assert.deepEqual(await pl.probe('my-server'), { claude: true, codex: true, gemini: true, opencode: false });
});
