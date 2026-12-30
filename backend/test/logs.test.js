// 一键导出日志（2026-12-30）：脱敏、zip 里只有该有的几个文件、整个后台从游戏点一下到桌面上出现 zip
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import zlib from 'node:zlib';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocket } from 'ws';
import { scrub, secrets, zip, exportLogs, gather } from '../logs.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-logs-'));
const wait = ms => new Promise(r => setTimeout(r, ms));
/** 读回 zip：按中央目录一个个解开，核对 crc */
function unzip(b) {
  const end = b.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06])), n = b.readUInt16LE(end + 10), out = {}; let at = b.readUInt32LE(end + 16);
  for (let i = 0; i < n; i++) {
    const len = b.readUInt16LE(at + 28), name = b.toString('utf8', at + 46, at + 46 + len), off = b.readUInt32LE(at + 42), size = b.readUInt32LE(at + 20), crc = b.readUInt32LE(at + 16);
    const lh = off + 30 + b.readUInt16LE(off + 26) + b.readUInt16LE(off + 28), data = zlib.inflateRawSync(b.subarray(lh, lh + size));
    assert.equal(zlib.crc32 ? zlib.crc32(data) : crc, crc, `${name} 的 crc`); out[name] = data.toString('utf8'); at += 46 + len;
  }
  return out;
}
const S = { home: 'C:\\Users\\bob', users: ['bob'], hosts: ['BOB-DESK'], remotes: [{ name: '机房', host: 'alice@lab-box' }, { name: 'gpu', host: 'gpu-7.corp' }], keys: ['9f8e7d6c5b4a39281706f5e4d3c2b1a0'] };

test('脱敏：家目录、用户名、电脑名、邮箱、Tailscale、局域网地址、ssh 主机和用户、会话编号、钥匙都换成占位；版本号、显卡这些不动', () => {
  const t = scrub([
    'C:\\Users\\bob\\AnimalOffice\\log.txt', 'C:/Users/bob/AppData/Roaming/x', '"C:\\\\Users\\\\bob\\\\proj"', '/c/Users/bob/z', 'c:\\users\\BOB\\Desktop',
    'mail bob.smith+x@example.co.uk', 'host BOB-DESK and bob-desk', 'ssh alice@lab-box ok; lab-box down; user alice', 'gpu-7.corp timed out', '机房 连不上',
    'http://100.64.0.10:8762', 'https://desktop-test01.tail0000.ts.net:8762', 'lan 192.168.1.5 10.0.0.2 172.20.3.4',
    'session 0a1b2c3d-11e8-04d1-a9a2-f0b3dbe6a9e4 and ses_AbCdEf123456', '/?k=ab3d-7fgh-k2mn&x=1 ws://127.0.0.1:8761/?key=9f8e7d6c5b4a39281706f5e4d3c2b1a0', 'phone key ab3d-7fgh-k2mn',
    'Node v24.16.0 Godot 4.7.2.stable Windows 10.0.26300 driver 31.0.15.5222 NVIDIA GeForce RTX 4060 127.0.0.1 bobby'].join('\n'), S);
  for (const bad of ['bob\\', 'Users\\bob', 'Users/bob', '/c/Users/bob', 'BOB-DESK', 'bob-desk', 'alice', 'lab-box', 'gpu-7', 'example.co.uk', '100.64.0.10', 'tail0000', 'desktop-test01', '192.168.1.5', '10.0.0.2', '172.20.3.4', '0a1b2c3d', 'ses_AbCdEf', 'ab3d-7fgh', '9f8e7d6c', '机房'])
    assert.ok(!t.toLowerCase().includes(bad.toLowerCase()), `还有 ${bad}：\n${t}`);
  for (const keep of ['~\\AnimalOffice\\log.txt', '~/AppData/Roaming/x', '<email>', '<pc>', '<remote>', '<remote-user>', '<tailscale-ip>', '<tailscale-name>', '<lan-ip>', '<id>', '<key>',
    'v24.16.0', '4.7.2.stable', '10.0.26300', '31.0.15.5222', 'RTX 4060', '127.0.0.1', 'bobby']) assert.ok(t.includes(keep), `${keep} 应该在：\n${t}`);
  const me = secrets(); assert.equal(me.home, os.homedir()); assert.equal(scrub(path.join(os.homedir(), 'x.txt'), me), `~${path.sep}x.txt`, '默认用这台电脑的家目录');
  if (os.hostname().length >= 3) assert.ok(!scrub(`on ${os.hostname()}`, me).includes(os.hostname()), '这台电脑的名字');
  process.env.OFFICE_KEY_TEST = ''; assert.ok(secrets({ env: { OFFICE_KEY: 'k'.repeat(32) } }).keys.includes('k'.repeat(32)), '界面钥匙也藏');
});

test('zip：只放后台日志、游戏日志和卡顿记录（最新的几个），设置、存档、手机钥匙这些不放；里面的字都脱敏过', () => {
  const home = tmp(), logs = tmp(), desk = tmp(), id = '11111111-2222-3333-4444-555555555555';
  fs.writeFileSync(path.join(home, 'log.txt'), `启动 ${os.homedir()}\\AnimalOffice\n会话 ${id}\n`); fs.writeFileSync(path.join(home, 'log.old.txt'), '旧的');
  for (const n of ['phone.json', 'push.json', 'state.json', 'settings.json', 'machine.key', 'remotes.json', 'tools.json']) { fs.writeFileSync(path.join(home, n), '{"key":"secret-xyz"}'); fs.writeFileSync(path.join(logs, n), '{"key":"secret-xyz"}'); }
  for (let i = 0; i < 7; i++) { const f = path.join(logs, i ? `godot2026-12-2${i}.log` : 'godot.log'); fs.writeFileSync(f, `godot ${i} ${os.homedir()}`); fs.utimesSync(f, 1e9 + i * 1000, 1e9 + i * 1000); }
  fs.writeFileSync(path.join(logs, 'stall.txt'), '卡了 3 秒'); fs.writeFileSync(path.join(logs, 'notes.txt'), '别的');
  assert.equal(gather({ home, gameLogs: logs }).filter(f => f.name.startsWith('game/godot')).length, 5, '游戏日志只要最新的 5 个');
  const file = exportLogs({ home, gameLogs: logs, desktop: desk, info: { game: { version: '0.2.4', gpu: 'Test GPU', settings: { quality: 'medium' } } }, now: new Date(2026, 11, 30, 9, 5, 7) });
  assert.equal(path.dirname(file), desk, '放在给的桌面上'); assert.equal(path.basename(file), 'AnimalCoworking-logs-20261230-090507.zip');
  const z = unzip(fs.readFileSync(file)), names = Object.keys(z).sort();
  assert.deepEqual(names, ['backend/log.old.txt', 'backend/log.txt', 'game/godot2026-12-22.log', 'game/godot2026-12-23.log', 'game/godot2026-12-24.log', 'game/godot2026-12-25.log', 'game/godot2026-12-26.log', 'game/stall.txt', 'info.json'].sort());
  const all = Object.values(z).join('\n'); assert.ok(!all.includes('secret-xyz') && !all.includes(id) && !all.includes(os.homedir()), '设置、钥匙、会话编号、家目录都不在');
  assert.match(z['backend/log.txt'], /^启动 ~\\AnimalOffice/); assert.deepEqual(JSON.parse(z['info.json']).game.settings, { quality: 'medium' }); assert.ok(JSON.parse(z['info.json']).files.includes('game/stall.txt'));
  const tar = spawnSync('tar', ['-tf', file], { encoding: 'utf8' }); if (tar.status === 0) assert.deepEqual(tar.stdout.trim().split(/\r?\n/).sort(), names, '系统自带的解压也认得');
  const nowhere = exportLogs({ home, gameLogs: logs, desktop: path.join(desk, '没有这个') }); assert.ok(fs.existsSync(nowhere), '桌面不在：放到别处也要导出来'); fs.rmSync(nowhere);
  assert.equal(unzip(zip([{ name: '中文 名字.txt', data: '你好' }]))['中文 名字.txt'], '你好');
});

test('整个后台：游戏点“导出日志”，桌面上出现 zip，里面有版本、几家装没装登没登录（只有是 / 否）、远程几台（没有地址）；手机叫不了', async t => {
  const dir = tmp(), home = tmp(), desk = tmp(), logs = tmp(), port = 20000 + process.pid % 9000;
  fs.writeFileSync(path.join(dir, 'remotes.json'), JSON.stringify([{ name: '我的机房', host: 'carol@secret-box', os: 'posix' }, { name: 'WSL Ubuntu', wsl: 'Ubuntu' }]));
  fs.writeFileSync(path.join(logs, 'godot.log'), 'Godot Engine v4.7.2\n');
  const b = spawn(process.execPath, ['server.js', '--mock'], { cwd: path.join(here, '..'), env: { ...process.env, OFFICE_PORT: port, OFFICE_KEY: 'a'.repeat(32), OFFICE_HOME: home, OFFICE_STATE: path.join(dir, 'state.json'), OFFICE_WORKSPACE: path.join(dir, 'ws'), OFFICE_NOSYNC: '1' }, stdio: 'ignore' });
  t.after(() => b.kill());
  let g; for (let i = 0; i < 60 && !g; i++) { await wait(200); g = await new Promise(ok => { const w = new WebSocket(`ws://127.0.0.1:${port}/?key=${'a'.repeat(32)}`); const got = []; w.on('message', m => got.push(JSON.parse(m))); w.on('open', () => ok({ w, got })); w.on('error', () => ok(null)); }); }
  t.after(() => g?.w.close()); assert.ok(g, '连上后台');
  g.w.send(JSON.stringify({ type: 'export_logs', desktop: desk, logs, info: { version: '0.2.4', os: 'Windows', gpu: 'Test GPU', ram_gb: 16, settings: { quality: 'low', fps: '60' } } }));
  let done; for (let i = 0; i < 100 && !(done = g.got.find(m => m.type === 'logs_exported' || m.type === 'problem')); i++) await wait(50);
  assert.equal(done?.type, 'logs_exported', JSON.stringify(done)); assert.equal(path.dirname(done.file), desk);
  const z = unzip(fs.readFileSync(done.file)), info = JSON.parse(z['info.json']), all = Object.values(z).join('\n');
  assert.ok(z['backend/log.txt']?.includes('启动'), '后台的 log.txt'); assert.equal(z['game/godot.log'], 'Godot Engine v4.7.2\n');
  assert.equal(info.game.version, '0.2.4'); assert.equal(info.game.settings.quality, 'low'); assert.equal(info.backend.mode, 'mock'); assert.ok(info.backend.node.startsWith('v'));
  assert.deepEqual({ count: info.remotes.count, ssh: info.remotes.ssh, wsl: info.remotes.wsl }, { count: 2, ssh: 1, wsl: 1 }, '远程几台');
  for (const v of Object.values(info.agents)) { assert.equal(typeof v.installed, 'boolean'); assert.ok(v.logged_in === null || typeof v.logged_in === 'boolean', '只有是 / 否'); }
  assert.ok(!all.includes('secret-box') && !all.includes('carol') && !all.includes('我的机房') && !all.includes('a'.repeat(32)), '远程的地址、用户名、名字和界面钥匙都不在');
});
