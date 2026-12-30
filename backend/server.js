import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { Office } from './office.js';
import * as claude from './adapters/claude_code.js';
import * as codex from './adapters/codex.js';
import * as opencode from './adapters/opencode.js';
import * as gemini from './adapters/gemini.js';
import * as mock from './adapters/mock.js';
import * as history from './history.js';
import { math } from './math.js';
import * as codexHistory from './codex_history.js';
import * as opencodeHistory from './opencode_history.js';
import * as claudeSync from './claude_sync.js';
import { Places, isFar, known } from './places.js';
import { make, mentioned } from './works.js';
import * as codexSync from './codex_sync.js';
import { Previews } from './preview.js';
import { nick } from './nick.js';
import { present, logged, loadPicked, pick, rescan, toolName } from './vendors.js';
import { fixPath } from './tools_find.js';
fixPath();                                     // Mac：从访达双击打开时 PATH 很短，补上 Homebrew、npm 这些（Windows 不动）
import { Phone, ALLOWED } from './phone.js';
import { exportLogs, secrets } from './logs.js';
import { Saves } from './saves.js';
import { tt, sep, setLang, getLang } from './lang.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const port = Number(process.env.OFFICE_PORT ?? 8761);
// 封装好的游戏把存档放在用户文件夹里（OFFICE_HOME），出错时记一笔，方便试玩的人发给我们
const home = process.env.OFFICE_HOME;
if (home) {
  const log = path.join(home, 'log.txt'); fs.mkdirSync(home, { recursive: true });
  try { if (fs.statSync(log).size > 400e3) fs.renameSync(log, path.join(home, 'log.old.txt')); } catch { /* 还没有 */ }
  fs.appendFileSync(log, `${new Date().toLocaleString()} 启动，Node ${process.version}\n`);      // 接着往后写，不覆盖：重开以后还看得到上一次出了什么事
  process.on('uncaughtExceptionMonitor', e => fs.appendFileSync(log, `${new Date().toLocaleString()} ${e.stack}\n`));
  // 上次的后台可能还在收尾（把新内容接回原对话），等它走了再读存档
  const free = () => new Promise(ok => { const s = net.createServer().once('error', () => ok(false)).listen(port, '127.0.0.1', () => s.close(() => ok(true))); });
  for (let i = 0; i < 260 && !(await free()); i++) await new Promise(r => setTimeout(r, 500));
}
const load = f => JSON.parse(fs.readFileSync(path.join(here, f), 'utf8'));
// 玩家自己指定的程序位置（招人面板里“指定位置…”）：这台电脑的事，记在名册旁边的 tools.json，不进存档、不进包
const toolsFile = path.join(path.dirname(process.env.OFFICE_STATE ?? path.join(home ?? here, 'state.json')), 'tools.json');
loadPicked(toolsFile);
const departments = present(load('departments.json').departments);
// 模拟模式只给开发和测试用（--mock）。打包版不管装没装都是真实模式：一家都没装时人事里写“没有安装”，能指定位置、重新找、加远程电脑
// （用户 2026-12-29：以前一家都没装就自动模拟，用的是另一份名册，装好以后再开变成另一家公司）
const remotesFile = path.join(path.dirname(process.env.OFFICE_STATE ?? path.join(home ?? here, 'state.json')), 'remotes.json');
const isMock = process.argv.includes('--mock');
const looks = fs.readdirSync(path.join(here, '../game/data/looks')).filter(f => f.endsWith('.json')).map(f => f.slice(0, -5));
// 每种动物有哪些花色、能戴什么：给没指定打扮的新人（比如临时帮手）随机挑
const art = f => JSON.parse(fs.readFileSync(path.join(here, '../game/data', f), 'utf8'));
// outfit 的配饰（战舰的头盔、徽章）只跟着场景的制服戴，不随机给
const styles = { items: Object.fromEntries(Object.entries(art('wears.json').items).filter(([, w]) => !w.outfit)), coats: Object.fromEntries(looks.map(l => [l, (art(`looks/${l}.json`).coats ?? []).map(c => c.id)])) };
const own = path.join(home ?? path.join(here, '..'), 'workspace');
const workspace = process.env.OFFICE_WORKSPACE ?? path.join(own, ...(isMock ? ['_mock'] : []));
/** 是不是游戏给员工建的专属文件夹（workspace/<编号>）：只有这种“文件夹里新出现的都算 ta 做的”；老板自己的项目文件夹是共用的，不扫（2026-12-30） */
const yard = c => (r => (r && !r.startsWith('..') && !path.isAbsolute(r) ? c : ''))(path.relative(workspace, String(c ?? '')));
const stateFile = process.env.OFFICE_STATE ?? path.join(home ?? here, isMock ? 'state_mock.json' : 'state.json');
// 模拟模式有自己的名册和工作目录，测试时怎么折腾都不影响真实员工
// 开局户型：新公司用 starter（一间大办公室加老板办公室），以前就有的名册还用当初那份
const data = path.join(here, '../game/data'), layout = fs.existsSync(stateFile) ? JSON.parse(fs.readFileSync(stateFile, 'utf8'))._layout ?? 'studio' : process.env.OFFICE_LAYOUT ?? 'starter';
const { stations, version: plan, employees = load('employees.json').employees } = art(`layouts/${layout}.json`), { names } = art('names.json');
// 起名字用的名单：英文版读 game/data/i18n/en/names.json（格式一样），没有这个文件就照旧用中文的
const namesOf = l => { if (l && l !== 'zh') try { const n = art(`i18n/${l}/names.json`).names; if (Array.isArray(n) && n.length) return n; } catch { /* 没有英文名单 */ } return names; };
const titlesOf = l => { if (l && l !== 'zh') try { const n = art(`i18n/${l}/names.json`).titles; if (Array.isArray(n) && n.length) return n; } catch { /* 没有英文名单 */ } return art('names.json').titles ?? []; };
const kinds = Object.fromEntries(fs.readdirSync(path.join(data, 'rooms')).map(f => [f.slice(0, -5), JSON.parse(fs.readFileSync(path.join(data, 'rooms', f), 'utf8'))]));
// 换场景时现读：户型文件（stations、version、scene、boss、span）和场景文件（默认用哪张户型）
const dataFile = (dir, id) => /^[\w-]{1,40}$/.test(String(id ?? '')) && fs.existsSync(path.join(data, dir, `${id}.json`)) ? art(`${dir}/${id}.json`) : null;
const layouts = id => dataFile('layouts', id), sceneDefs = name => dataFile('scenes', name);
// 对话还在哪些地方（玩家自己加的远程电脑、WSL、别的文件夹）；模拟模式不连
const firstRun = !fs.existsSync(stateFile);      // 这台电脑上第一次开（还没有名册）：游戏问一声从头开始还是读档
const saves = new Saves({ home: path.dirname(stateFile), stateFile, workspace });
const places = new Places(remotesFile, { skip: own });      // 模拟模式也有：只用来加、改、试连远程电脑（加好以后重开就是真实模式）
const rootOf = at => { const p = at && places?.get(at); return p?.folder ? path.join(p.folder, 'projects') : undefined; }, away = at => !!at && isFar(places?.get(at)), homeOf = at => (at && places?.get(at)?.folder) || '';
const office = new Office({ stations, plan, layout, names, kinds, layouts, sceneDefs, employees, departments, looks, styles, mode: isMock ? 'mock' : 'real', adapters: { claude_code: claude, codex, opencode, gemini_cli: gemini, mock },
  workspace, agentUrl: `ws://127.0.0.1:${port}/agent`, stateFile,
  syncs: process.env.OFFICE_NOSYNC ? {} : { claude_code: claudeSync, codex: codexSync },      // 拿名册副本做测试时关掉，免得写进真的对话
  places: isMock ? null : places, histories: {
    claude_code: {
      get: (id, at) => { if (at) return places.info(at, id); const f = history.find(id); return f && history.info(f); },
      recent: (id, at) => (away(at) ? places.log(at, id).then(r => history.pick(r.log)) : history.recent(id, rootOf(at))),
      works: (id, cwd, at, into) => (away(at) ? places.old(at, id, cwd, into, mentioned).then(l => l.map(x => make(x.file, '', { at: x.at, far: x.far }))) : history.works(id, cwd, rootOf(at), yard(cwd))) },
    codex: {                                                       // 远程电脑上的 Codex 对话（2026-12-29）：问那边的 Codex，做过的东西拿回来
      get: (id, at) => (away(at) ? places.info(at, id, 'codex') : codexHistory.get(id, homeOf(at))),
      recent: (id, at) => (away(at) ? places.log(at, id, 0, 'codex') : codexHistory.recent(id, 3000, homeOf(at)).then(l => ({ log: l }))).then(r => history.pick(r.log)),
      works: (id, cwd, at, into) => (away(at) ? places.codexWorks(at, id, cwd, into).then(l => l.map(x => make(x.file, '', { at: x.at, far: x.far }))) : codexHistory.works(id, cwd, homeOf(at))) },
    opencode: {                                                    // 远程电脑上的 OpenCode 对话（2026-12-29）：问那边的 OpenCode，做过的东西拿回来；这台电脑上的照旧
      get: (id, at) => (away(at) ? places.info(at, id, 'opencode') : opencodeHistory.get(id)),
      recent: (id, at) => (away(at) ? places.log(at, id, 0, 'opencode').then(r => r.log) : opencodeHistory.recent(id)),
      works: (id, cwd, at, into) => (away(at) ? places.openCodeWorks(at, id, cwd, into).then(l => l.map(x => make(x.file, '', { at: x.at, far: x.far }))) : opencodeHistory.works(id)) } } });
// 人事页“在哪里找对话”那一块：默认的位置各有多少，玩家加的几处各自怎样，还能加什么
const spots = { claude: { dir: path.dirname(history.ROOT), count: 0, gone: 0 }, codex: null };
// 远程电脑上装了哪几家（2026-12-29）：人事页选“在那边干活”时，只让点那边装了的。名字和地址一起当钥匙，改了地址就重新问
const farTools = new Map(), toolKey = h => `${h.name}|${h.host ?? ''}|${h.wsl ?? ''}`;
const farStatus = ws => places && send(ws, { type: 'remotes', hosts: places.status(), known: known().filter(h => !places.hosts.some(x => x.host === h)), here: spots, found: places.found,
  tools: Object.fromEntries(places.hosts.filter(h => farTools.has(toolKey(h))).map(h => [h.name, farTools.get(toolKey(h))])) });
const askTools = async (h, again) => { if (!isFar(h) || (!again && farTools.has(toolKey(h)))) return false; const r = await places.probe(h.name).catch(() => null); if (r) farTools.set(toolKey(h), r); return !!r; };
// 以前的对话：先给 Claude 的（很快），别家的问到一家补一家，远程的登录过去看到了再补上。again：点了“刷新”，上次没连上的也再试
async function past(ws, again = false) {
  // 游戏分出来、已经接回去的副本：Claude 的藏起来（原对话里看得到全部）；Codex 的不藏（接回去的话原对话里看不见，副本才看得全，玩家也可能在 Codex 里接着用它）
  const copies = office.copies(), done = new Set(office.merged), using = new Set([...office.staff.values()].map(e => e.sessionId)),
    hide = h => copies.has(h.id) && !(h.department !== 'claude' && done.has(h.id) && !using.has(h.id));
  const left = {}, mine = history.list({ skip: own, left }).map(h => ({ ...h, department: 'claude' })), all = () => send(ws, { type: 'history', items: [...mine, ...(places?.items() ?? []).filter(h => !mine.some(m => m.id === h.id))].filter(h => !hide(h)).sort((a, b) => b.at - a.at).map(h => ({ ...h, nick: nick(h.title), taken: office.takenBy(h.id), newer: !!office.newerCopy(h.id), copy: done.has(h.id) })) });
  Object.assign(spots.claude, { count: mine.length, gone: left.gone }); all(); if (isMock) return farStatus(ws);      // 模拟模式：只给“在哪里找对话”看加过的远程电脑（能加、能改），不连过去看对话
  const cx = departments.find(d => d.runtime === 'codex'); spots.codex ??= { dir: '', count: 0, gone: 0, missing: !cx?.available };
  const far = Promise.all(places.hosts.map(h => { const p = places.refresh(h.name, again); farStatus(ws); return p.then(() => { all(); farStatus(ws); return askTools(h, again); }).then(got => got && farStatus(ws)); })); farStatus(ws);
  // 正在别处开着的 Claude 对话（VS Code、终端、桌面版）：照样能请，列表里标出来
  const busy = claudeSync.running().then(on => { if (!on?.size) return; for (const h of mine) if (h.department === 'claude' && on.has(h.id)) h.open = true; all(); }).catch(() => {});
  await Promise.all([busy, far, ...[['codex', codexHistory], ['opencode', opencodeHistory]].map(async ([runtime, h]) => {
    const dep = departments.find(d => d.runtime === runtime && d.available); if (!dep) return;
    const left = {};
    try { const r = await h.list({ skip: own, left }); if (runtime === 'codex') { Object.assign(spots.codex, { count: r.items.length, gone: left.gone ?? 0 }); farStatus(ws); } if (r.budget) office.setBudget(dep.id, r.budget); if (r.items.length) { mine.push(...r.items.map(i => ({ ...i, department: dep.id }))); all(); } } catch { /* 没装或没登录：就没有这家的 */ }
  })]);
}
// 装了但没登录的，告诉玩家去哪里登录。打开人事面板时，没登录的再问一遍
// 新公司（这台电脑上第一次开、或者开新档以后，初始户型）：先招两位示例员工，不派活、不花额度（用户 2026-12-29）。
// 哪家：这台电脑上装了的，Claude 优先，再是 Codex、Gemini、OpenCode；本机一家都没装就试连远程电脑，招在第一台能用的那边；
// 都用不了就招两位“模拟”员工（假装干活，什么都没装的人进来也有小动物在干活）。名字、职位按现在的语言，样子随机
const seed = async () => {
  if (office.staff.size || layout !== 'starter') return false;
  const titles = titlesOf(getLang()), free = [...office.desks.values()].filter(d => !d.big && !office.sitter(d.id)).slice(0, 2), title = () => titles[Math.floor(Math.random() * titles.length)];
  const dep = ['claude', 'chatgpt', 'gemini', 'opencode'].map(id => office.departments.get(id)).find(d => d && (isMock || (d.available && !d.missing)));
  let at = null, id = dep?.id;
  if (!id && !isMock) for (const h of places.hosts.filter(isFar)) {
    const r = await places.probe(h.name).catch(() => null); if (r) farTools.set(toolKey(h), r); const got = r?.claude ? 'claude' : r?.codex ? 'chatgpt' : r?.gemini ? 'gemini' : r?.opencode ? 'opencode' : null;
    if (got) { id = got; at = h.name; break; }
  }
  if (!id && office.departments.has('demo')) id = 'demo';
  if (!id || office.staff.size) return false;
  for (const d of free) await (async () => office.hire({ department: id, desk: { id: d.id }, title: title(), sample: true, ...(at ? { place: at } : {}) }))().catch(e => console.error(`示例员工没招成：${e.message}`));
  return true;
};
if (firstRun && layout === 'starter' && !office.staff.size) seed().catch(e => console.error(`示例员工没招成：${e.message}`));
/** 一家能用的都没有（本机没装、也没加远程电脑）：游戏里说一句怎么办 */
const lonely = () => !isMock && ![...office.departments.values()].some(d => d.runtime !== 'mock' && d.available && !d.missing) && !places.hosts.some(isFar);      // “模拟”不算
const logins = again => isMock ? null : Promise.all(departments.filter(d => !again || office.departments.get(d.id)?.login).map(async d => office.setLogin(d.id, await logged(d))));
/** 重新找一遍各家的程序：装好的标成可用（不用重开游戏），再问一遍登录了没有。返回给玩家看的一句话 */
const refind = () => {
  rescan();
  const now = present(load('departments.json').departments), changed = isMock ? [] : office.setReady(now);
  if (!isMock) logins();
  const have = now.filter(d => d.available && !d.missing).map(d => d.name), lack = now.filter(d => d.missing).map(d => d.name);
  return [changed.length ? tt('新找到：{1}', { 1: changed.map(id => office.departments.get(id)?.name ?? id).join(sep()) }) : '', lack.length ? tt('还没找到：{1}', { 1: lack.join(sep()) }) : tt('各家都找到了')].filter(Boolean).join(tt('；'));
};
// 模型很多的那几家：现问现在能用哪些
const modelsOf = async id => { const d = departments.find(d => d.id === id), a = { opencode }[d?.runtime]; return isMock || !a ? [{ id: 'demo/small-free', name: tt('示例小模型'), free: true }, { id: 'demo/large', name: tt('示例大模型'), free: false }] : a.models(); };
// 测试用：重新载入（只有 tools/start.ps1 开的才有，它设了 OFFICE_RELOAD）。后台读的文件有没有改过：看最新的修改时间
const newest = (dir = here, n = { t: 0, left: 4000 }) => {
  let l = []; try { l = fs.readdirSync(dir, { withFileTypes: true }); } catch { return n.t; }
  for (const d of l) {
    if (n.left-- <= 0) break;
    const f = path.join(dir, d.name);
    if (d.isDirectory()) { if (!/^(node_modules|test|fake|cache|sync_backup|workspace|\..*)$/.test(d.name)) newest(f, n); }
    else if (/\.(js|mjs|json)$/.test(d.name) && !/^(state|remotes)/.test(d.name)) try { n.t = Math.max(n.t, fs.statSync(f).mtimeMs); } catch { /* 刚好被删 */ }
  }
  return n.t;
};
const born = Math.max(newest(), newest(path.join(here, '../game/data')));
let draining = false, said = '';
const changed = () => process.env.OFFICE_RELOAD_TEST === 'changed' || Math.max(newest(), newest(path.join(here, '../game/data'))) > born;
const all = m => { for (const c of uis) send(c, m); };
const games = m => { for (const c of uis) if (!c.phone) send(c, m); };      // 只给电脑上的游戏（手机遥控的钥匙这些）
// 后台改过了：等大家这一轮做完，叫画面也换，再自己收好退出（start.ps1 会把两个都重新开起来）
function drain() {
  if (!draining || leaving) return;
  const busy = [...office.jobs.keys()].map(id => office.staff.get(id)?.name).filter(Boolean);
  if (busy.length) {
    const text = tt('后台也改过了：等 {1} 这一轮做完，再一起重新载入（设置里可以“先只换界面”，或者不等了）', { 1: busy.join(sep()) });
    if (text !== said) { said = text; all({ type: 'reload', wait: true, text }); }
    setTimeout(drain, 1000); return;
  }
  all({ type: 'reload', now: 'both' });
  leaving = office.goodbye().catch(() => []).then(() => setTimeout(() => process.exit(0), 300));
}
const previews = new Previews(path.join(path.dirname(stateFile), 'cache'));

// 在资源管理器里复制的文件：游戏自己读不到剪贴板里的文件，问一下 Windows；Mac 上问访达（osascript 跑一小段 JavaScript 读剪贴板里的文件网址，没有真机验证过）
const MAC_CLIP = "ObjC.import('AppKit'); const pb = $.NSPasteboard.generalPasteboard, got = pb.readObjectsForClassesOptions($([$.NSURL]), $({})), out = []; if (got) for (let i = 0; i < got.count; i++) { const u = got.objectAtIndex(i); if (u.isFileURL) out.push(ObjC.unwrap(u.path)); } out.join('\\n')";
const clipFiles = () => new Promise(ok => {
  if (process.platform === 'darwin') return execFile('osascript', ['-l', 'JavaScript', '-e', MAC_CLIP], { timeout: 8000 }, (e, out) => ok(e ? [] : String(out).split('\n').map(s => s.trim()).filter(Boolean)));
  if (process.platform !== 'win32') return ok([]);
  execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', '[Console]::OutputEncoding=[Text.Encoding]::UTF8; Get-Clipboard -Format FileDropList | ForEach-Object { $_.FullName }'], { windowsHide: true, timeout: 8000 }, (e, out) => ok(e ? [] : String(out).split(/\r?\n/).map(s => s.trim()).filter(Boolean).slice(0, 20)));
});
// 只监听本机；浏览器网页都会带 Origin，一律拒绝，免得随便一个网页就能指挥员工。
// 界面要带钥匙（start.ps1 每次随机生成）；员工用自己的一次性编号，只能走 /agent，只能提请求。
const key = process.env.OFFICE_KEY ?? '', q = req => new URL(req.url, 'http://x');
const wss = new WebSocketServer({ host: '127.0.0.1', port, verifyClient: ({ req }) => !req.headers.origin && (q(req).pathname === '/agent' ? office.tokens.has(q(req).searchParams.get('t')) : (q(req).searchParams.get('key') ?? '') === key) });
const uis = new Set(); let alone, leaving;
// 关门：停下手里的活，把新说的话接回原来的对话，然后退出
// 关门时顺手自动存一份轻存档（名册没变就不存）
const leave = ws => (leaving ??= office.goodbye().catch(e => [e.message]).then(l => { try { saves.autosave(lastPrefs); } catch { /* 存不了不耽误关门 */ } return l; })).then(lines => { if (ws) send(ws, { type: 'bye', lines }); setTimeout(() => process.exit(0), 300); });
let lastPrefs = {};                          // 游戏的设置：自动存档时一起存（游戏连上、关设置面板时发过来）
setInterval(() => { if (!leaving) try { saves.autosave(lastPrefs); } catch { /* 下次再存 */ } }, Number(process.env.OFFICE_AUTOSAVE_MS || 30 * 60e3)).unref();      // 每 30 分钟自动存一份轻存档
// 发给界面前去掉字符串里的 NUL（PowerShell 这类命令的输出常是 UTF-16，夹着 NUL）：游戏解析 JSON 时每个 NUL 都会往控制台和日志里报一行错（用户 2026-12-28 看到满屏 Unexpected NUL character）
const noNul = (k, v) => (typeof v === 'string' && v.includes(String.fromCharCode(0)) ? v.replaceAll(String.fromCharCode(0), '') : v);
const send = (ws, m) => ws.readyState === 1 && ws.send(JSON.stringify(m, noNul));
office.on('message', m => { for (const c of uis) send(c, m); });
wss.on('connection', (ws, req) => ui(ws, req));
// 一个界面连上来：游戏（本机），或者手机网页（ws.phone，只能做 ALLOWED 里的那几样）
function ui(ws, req) {
  if (!ws.phone && q(req).pathname === '/agent') {
    const t = q(req).searchParams.get('t');
    return void ws.on('message', async raw => {
      const m = JSON.parse(raw);
      try { send(ws, { id: m.id, text: await office.agent(t, m.method, m.params) }); } catch (e) { send(ws, { id: m.id, error: e.message }); }
    });
  }
  const gamesOn = () => [...uis].filter(c => !c.phone).length;      // 手机连着不算：游戏关了，后台照样收尾
  uis.add(ws); if (!ws.phone) clearTimeout(alone); ws.on('close', () => { uis.delete(ws); if (key && !ws.phone && !gamesOn()) alone = setTimeout(leave, 60000); });      // 游戏没了、也没人来关后台：自己收尾
  send(ws, { ...office.snapshot(), alone: lonely(), ...(firstRun && !ws.phone ? { first: true } : {}) });
  if (!ws.phone) send(ws, phone.state());
  if (!ws.phone && office.tooNew) send(ws, { type: 'problem', text: office.tooNew });      // 名册是新版游戏存的：照着读，但不往回写
  ws.on('message', raw => {
    try {
      const m = JSON.parse(raw);
      if (ws.phone) {
        if (!ALLOWED.has(m.type)) throw new Error(tt('这件事要在电脑上做'));
        const who = id => office.staff.get(id)?.name ?? '';      // 手机上放了权，游戏里也说一声（在 P 许可、员工面板里都能收回）
        if (m.type === 'answer' && office.asks.has(m.id)) { const a = office.asks.get(m.id); games({ type: 'problem', text: tt('📱 手机上{1}：{name}{title}', { 1: { once: tt('允许了'), always: tt('以后都允许了'), auto: tt('设成自动了'), no: tt('没有允许') }[m.how] ?? tt('答复了'), name: a.name, title: a.title }) }); }
        if (m.type === 'auto') games({ type: 'problem', text: tt('📱 手机上把 {1} {2}', { 1: who(m.id), 2: m.on ? tt('设成了自动') : tt('关掉了自动') }) });
        if (m.type === 'assign') m.files = (Array.isArray(m.files) ? m.files : []).filter(f => f?.data && f?.name).map(f => ({ name: f.name, data: f.data }));      // 手机只能带拍的照片，不能指电脑上的路径
      }
      switch (m.type) {
        case 'phone_set': phone.set(!!m.on, !!m.again).then(games); break;
        case 'export_logs': {                                     // 一键导出日志（2026-12-30）：只有电脑上的游戏能叫（手机发不了，不在 ALLOWED 里）。哪几家装了、登录了只记是 / 否，远程电脑只记几台
          const deps = [...office.departments.values()].filter(d => d.runtime !== 'mock'), far = places.hosts.filter(isFar), game = m.info && typeof m.info === 'object' && JSON.stringify(m.info).length < 20000 ? m.info : {};
          const info = { game, backend: { node: process.version, os: `${os.platform()} ${os.release()} ${os.arch()}`, ram_gb: Math.round(os.totalmem() / 2 ** 30 * 10) / 10, cpu: os.cpus()[0]?.model ?? '', mode: isMock ? 'mock' : 'real', made: new Date().toISOString() },
            agents: Object.fromEntries(deps.map(d => { const have = !!d.available && !d.missing; return [d.id, { installed: have, logged_in: have ? !d.login : null }]; })),
            remotes: { count: far.length, ssh: far.filter(h => h.host).length, wsl: far.filter(h => h.wsl).length, windows: far.filter(h => h.os === 'windows').length, folders: places.hosts.filter(h => h.folder).length },
            phone: { on: !!phone.conf.on, https: !!phone.secure, alerts: !!phone.push?.count }, staff: office.staff.size };
          const file = exportLogs({ home: home ?? '', gameLogs: String(m.logs ?? ''), desktop: String(m.desktop ?? ''), info, secret: secrets({ remotes: places.hosts, keys: [phone.key] }) });
          send(ws, { type: 'logs_exported', file }); break;
        }
        case 'ping': send(ws, { type: 'pong' }); break;      // 手机网页回到前台：问一声这条连接还活着没有（iPhone 冻结后台网页，旧连接常常死了也不报）
        case 'push_sub': if (ws.phone) { phone.subscribe(m.sub); send(ws, { type: 'push', key: phone.push.key, on: true }); } break;      // 手机点了“开提醒”
        // ---- 各家的程序：重新找一遍、玩家自己指定位置（只在电脑上的游戏里，手机不能用：ALLOWED 里没有）
        case 'tools_rescan': send(ws, { type: 'problem', text: refind() }); break;
        case 'tool_path': {
          const d = office.departments.get(m.department); if (!d) throw new Error(tt('没有这一家'));
          pick(toolsFile, d.runtime, typeof m.path === 'string' ? m.path : '').then(r => {      // 核对能不能运行要一会儿
            if (!r.ok) { send(ws, { type: 'problem', text: r.error }); return send(ws, { type: 'tool_path', department: d.id, ok: false, error: r.error }); }      // problem：游戏里弹一句
            refind();
            const text = r.file ? tt('{name} 用 {file}（{version}）', { name: toolName(d.runtime), file: r.file, version: r.version || '?' }) : tt('{name} 改回自动找', { name: toolName(d.runtime) });
            send(ws, { type: 'problem', text }); send(ws, { type: 'tool_path', department: d.id, ok: true, file: r.file, text });
          }, e => send(ws, { type: 'tool_path', department: d.id, ok: false, error: e.message }));
          break;
        }
        // ---- 存档：存几份、读回来、开新档、导入别处的（只在电脑上的游戏里，手机不能用）
        case 'saves': send(ws, { type: 'saves', list: saves.list(), home: saves.dir }); break;
        case 'save_make': send(ws, { type: 'saves', list: saves.save(m.name, m.prefs, { files: !!m.files }), done: tt('存好了：{name}', { name: m.name }), home: saves.dir }); break;
        case 'prefs': if (m.prefs && typeof m.prefs === 'object') { lastPrefs = m.prefs; office.statsOn = m.prefs.stats !== false; if (setLang(m.prefs.lang)) { office.names = namesOf(getLang()); office.renameSamples(office.names, titlesOf(getLang())); for (const c of uis) send(c, office.snapshot()); games(phone.state()); } } break;      // 换了语言：游戏和手机都重发一遍（员工状态、各家的说明按新语言）
        case 'save_drop': send(ws, { type: 'saves', list: saves.remove(m.name), home: saves.dir }); break;
        case 'save_bring': { const r = saves.bring(m.path); send(ws, { type: 'saves', list: r.list, done: tt('导入了：{name}', { name: r.name }), home: saves.dir }); break; }
        case 'save_load': case 'save_new': {
          if (leaving) break;
          const busy = [...office.jobs.keys()].map(id => office.staff.get(id)?.name).filter(Boolean);
          if (busy.length) throw new Error(tt('{1}还在忙：等 ta 做完，或者先叫停，再{2}', { 1: busy.join(sep()), 2: m.type === 'save_new' ? tt('开新档') : tt('读档') }));
          if (m.type === 'save_load' && !saves.list().some(x => x.name === m.name)) throw new Error(tt('没有这个存档'));
          if (m.type === 'save_load') saves.check(m.name);                            // 新版游戏存的：先说一声，不换档（format.js）
          // 先把新说的话接回原对话、存一份自动备份，再换成那份存档；然后后台退出，游戏重开（开发版 start.ps1、封装版游戏自己会把后台再开起来）
          leaving = office.goodbye().catch(e => [e.message]).then(() => {
            office.stateFile = null;                  // 从这里起不再往名册里写，免得把换进来的存档盖掉
            const backup = saves.backup(m.prefs);
            const prefs = m.type === 'save_new' ? null : saves.load(m.name);
            if (m.type === 'save_new') saves.fresh();
            games({ type: 'save_switch', prefs, backup, name: m.name ?? '' });
            setTimeout(() => process.exit(0), 600);
          }).catch(e => { games({ type: 'problem', text: tt('换存档出错了：{message}（换之前的公司存在“自动备份”里）', { message: e.message }) }); setTimeout(() => process.exit(1), 600); });
          break;
        }
        case 'assign': {
          if (draining) { send(ws, { type: 'unsent', id: m.id, text: m.text, files: m.files }); send(ws, { type: 'problem', text: tt('正在等大家这一轮做完好重新载入：这句话先放回输入框，载入后再发') }); break; }
          office.countTalk(m.id);                                                     // 工作统计：老板说了一句（手机上说的也算；员工之间派活不走这里）
          const oops = e => send(ws, { type: 'problem', text: e.message }), more = office.attach(m.id, m.files), go = t => { const text = String(m.text ?? '') + t; if (!office.jobs.has(m.id)) office.assign(m.id, text); else if (m.queue) office.later(m.id, text); else office.tell(m.id, text).catch(oops); };      // queue：会议室群发，忙的记下来做完再看
          if (more?.then) more.then(go).catch(oops); else go(more); break;                   // ta 在别处上班：附件先送过去
        }
        case 'clipfiles': clipFiles().then(files => send(ws, { type: 'clipfiles', files })); break;
        case 'hire': office.hire(m)?.catch?.(e => send(ws, { type: 'problem', text: e.message })); break;
        case 'fire': office.fire(m.id); break;
        case 'sit': office.sit(m.id, m.desk); break;
        case 'desk_move': office.moveDesk(m.desk, m.to); break;
        case 'desks_arrange': office.arrange(m.desks, m.plan); break;
        case 'rooms_set': office.setRooms(m.rooms, m.drop); break;
        case 'scene': office.scene(m.scene); break;
        case 'desk_remove': office.removeDesk(m.desk); break;
        case 'look': office.setLook(m.id, m.look, m.style); break;
        case 'model': office.setModel(m.id, m.model); break;
        case 'effort': office.setEffort(m.id, m.effort); break;
        case 'rename': office.rename(m.id, m.name); break;
        case 'models': modelsOf(m.department).then(items => send(ws, { type: 'models', department: m.department, items }), e => send(ws, { type: 'models', department: m.department, items: [], error: e.message })); break;
        case 'auto': office.setAuto(m.id, m.on); break;
        case 'presence': office.setPresence(m.id, m.value); break;
        case 'remote': office.setRemote(m.id, m.on === true); break;      // 远程办公 / 回公司（只收游戏的：手机的 ALLOWED 里没有）
        case 'stop': office.stop(m.id); break;
        case 'seen': office.seen(m.id); break;
        case 'answer': office.answer(m.id, m.how); break;
        case 'revoke': office.revoke(m.text); break;
        case 'history': past(ws, m.again === true); logins(true); break;
        case 'remote_add': {
          const to = places.add(m); if (m.was && m.was !== to.name) office.moved(m.was, to.name); places.found = places.found.filter(f => f.m.wsl !== to.wsl || f.m.folder !== to.folder); send(ws, { type: 'remote_added', name: to.name }); past(ws, true);
          break;
        }
        case 'remote_remove': { const on = office.at(m.name); if (on.length) throw new Error(tt('{1}在“{name}”上班，先请 ta 离职', { 1: on.join(sep()), name: m.name })); places?.remove(m.name); past(ws); break; }
        case 'remote_find': if (places) places.search().then(l => { farStatus(ws); if (m.say && !l.length) send(ws, { type: 'problem', text: tt('没有找到别的地方。知道在哪的话，用“加一个文件夹”自己选') }); }); break;
        case 'remote_log': (places ? places.log(m.host, m.id, m.seen) : Promise.reject(new Error(tt('模拟模式不连别的地方')))).then(r => send(ws, { type: 'remote_log', host: m.host, id: m.id, ...r }), e => send(ws, { type: 'remote_log', host: m.host, id: m.id, error: e.message })); break;
        case 'sync_set': office.setSync(m.on); break;
        case 'works_refresh': office.refreshWorks(m.id, { far: !!m.far, add: m.add ?? [] }).then(n => m.quiet || send(ws, { type: 'works_fresh', id: m.id, n, add: m.add ?? [] }), e => m.quiet || send(ws, { type: 'problem', text: tt('没能刷新做过的东西：{message}', { message: e.message }) })); break;
        case 'resync':office.resync(m.id).then(t => t && send(ws, { type: 'problem', text: t }), e => send(ws, { type: 'problem', text: e.message })); break;
        case 'reload':
          if (!process.env.OFFICE_RELOAD) throw new Error(tt('只有用 tools/start.ps1 开的游戏能重新载入'));
          if (m.cancel) { draining = false; said = ''; all({ type: 'reload', wait: false, text: m.quiet ? '' : tt('不等了，先不重新载入') }); break; }      // quiet：画面先自己换（先只换界面）
          { const ps = path.join(here, '../tools/start.ps1'), since = Number(process.env.OFFICE_STARTED || 0); let t = 0; try { t = fs.statSync(ps).mtimeMs; } catch { /* 没有 */ }
            if (since && t > since) { send(ws, { type: 'problem', text: tt('这次连启动脚本 start.ps1 也改了，重新载入换不了它：请关掉游戏，再运行一次 tools\\start.ps1') }); break; } }
          if (!changed()) { all({ type: 'reload', now: 'ui' }); break; }      // 只改了画面：马上换画面，后台和员工照常
          draining = true; drain(); break;
        case 'hello': { const n = office.takeNews(); if (n.length) send(ws, { type: 'news', lines: n }); break; }
        case 'bye': leave(ws); break;
        case 'preview':
          if (office.owns(m.file)) Promise.resolve().then(() => previews.get(m.file, m.page)).catch(() => ({ total: 0, pages: {} })).then(r => send(ws, { type: 'preview', file: m.file, page: m.page, ...r }));
          break;
        case 'detail': { const d = office.detail(m.id); if (d) send(ws, d); break; }
        // ---- 工作统计：游戏的统计页要数据、每分钟报一次员工面板开着的秒数（只在电脑上的游戏里，手机的 ALLOWED 里没有）
        case 'stats': send(ws, { type: 'stats', ...office.statsData() }); break;
        case 'worktime': office.addWork(m.seconds); break;
        case 'math': math(m.tex, m.display).then(r => send(ws, { type: 'math', key: m.key, ...r })); break;
      }
    } catch (e) { send(ws, { type: 'problem', text: e.message }); }
  });
}
// 手机遥控（设置里打开才有）：只开在 Tailscale 的地址上，网页在 web/
// 开发版（tools/start.ps1）给 Tailscale 的 HTTPS 证书（OFFICE_PHONE_CERT、OFFICE_PHONE_CERT_KEY）：有就用 https、能开新消息提醒，钥匙对和订阅存在名册旁边的 push.json；打包版没有这两个，照旧 http
const phoneLog = t => { console.log(t); if (home) try { fs.appendFileSync(path.join(home, 'log.txt'), `${new Date().toLocaleString()} ${t}\n`); } catch { /* 写不了日志就算了 */ } };
const phone = new Phone({ settings: path.join(path.dirname(stateFile), 'phone.json'), web: path.join(here, '../web'), owns: f => office.owns(f), onSocket: ws => ui(ws, null),
  host: process.env.OFFICE_PHONE_HOST || null, port: Number(process.env.OFFICE_PHONE_PORT || 8762), log: phoneLog,
  tls: process.env.OFFICE_PHONE_CERT ? { cert: process.env.OFFICE_PHONE_CERT, key: process.env.OFFICE_PHONE_CERT_KEY ?? '' } : null, pushFile: path.join(path.dirname(stateFile), 'push.json'),
  pushSend: process.env.OFFICE_PUSH_FAKE ? async (u, o) => { fs.appendFileSync(process.env.OFFICE_PUSH_FAKE, JSON.stringify({ u, headers: o.headers, body: Buffer.from(o.body).toString('base64') }) + '\n'); return 201; } : null });      // OFFICE_PUSH_FAKE：测试时不真的发给推送服务，记进这个文件
office.on('message', m => phone.alert(m, k => { const [id, at] = k.split('@'); return String(office.departments.get(id)?.name ?? id).split(' ')[0] + (at ? `@${at}` : ''); }));      // 新消息提醒：只有开发版的 https 才发
wss.on('listening', () => {
  console.log(`后台已启动 127.0.0.1:${port}${isMock ? '（模拟模式）' : ''}`);
  logins();
  phone.start().then(() => { if (phone.error) games(phone.state()); });
  // 上次没有正常关门的，现在补上
  setTimeout(async () => { if (leaving) return; const n = await office.syncBack(); if (n.length) { if (uis.size) for (const c of uis) send(c, { type: 'news', lines: n }); else office.news.push(...n); } }, 2000);
});
wss.on('error', e => { console.error(e.message); process.exit(1); });
setInterval(() => { if (!leaving) office.syncIdle(); }, 20000).unref();            // 闲着时看看原对话，Claude 的随时对齐
for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => { office.stopAll(); process.exit(0); });
