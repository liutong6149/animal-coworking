// 存档：把整个公司（名册、房间、工位、许可、连过的远程电脑、员工做的东西）存成一份，可以存好几份、读回来、开新档。
// 公司在 home 里：state.json（名册和房间）、remotes.json（远程电脑）、workspace（员工的文件）。存档放在 home/存档/<名字>/，
// 另外带一份 meta.json（什么时候存的、几个人、原来放在哪）和 settings.json（游戏里的设置：场景、窗外、装潢、音量……，游戏给的）。
// 读档前先把现在的公司自动存一份“自动备份”，所以读错了也能找回来。手机遥控的配对（phone.json）、缓存这些是这台电脑的，不进存档。
// 别的电脑上存的档（别人给的）读进来时只当“看看他们的公司”：不带“以后都允许”、不带自动、不接那边的对话和文件夹、不带远程电脑
// （动物工友会2 提醒：存档就是一份名册，里面有能放权的东西）。哪台电脑存的看 meta.json 的 machine。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createHash, randomBytes } from 'node:crypto';
import { tt } from './lang.js';
import { FORMAT, formatOf, TooNew } from './format.js';

export const FOLDER = '存档';
const FILES = ['state.json', 'remotes.json'];
const KEEP_AUTO = 1;                         // 自动存档、自动备份各只留一份，新的覆盖旧的；只有手动存档会一份份留着（用户 2026-12-29）
/** 这台电脑、这个用户的记号（只存一段指纹，不存电脑名和用户名） */
// 加一把这台电脑自己的随机盐（第一次用时生成，放在用户的程序设置文件夹里，不进存档）：别人知道你的电脑名和用户名也算不出来（动物工友会2 提醒）。
// 开发版和打包版读的是同一个文件，所以开发版存的档在打包版里还认得
export const saltFile = () => process.env.OFFICE_MACHINE_KEY || (process.env.APPDATA ? path.join(process.env.APPDATA, 'AnimalOffice', 'machine.key') : process.platform === 'darwin' ? path.join(os.homedir(), 'Library', 'Application Support', 'AnimalOffice', 'machine.key') : path.join(os.homedir(), '.config', 'AnimalOffice', 'machine.key'));
function salt() {
  const f = saltFile();
  try { const s = fs.readFileSync(f, 'utf8').trim(); if (/^[0-9a-f]{32}$/.test(s)) return s; } catch { /* 还没有 */ }
  const s = randomBytes(16).toString('hex');
  fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, s);
  return s;
}
export const machine = () => createHash('sha256').update(`${salt()}|${os.hostname()}|${os.userInfo().username}`).digest('hex').slice(0, 16);
// 员工身上指向那台电脑的东西：对话编号、干活的文件夹、原对话、在哪台电脑上干活……别的电脑来的档里这些都去掉
const ELSEWHERE = ['sessionId', 'cwd', 'fork', 'from', 'origin', 'place', 'base', 'branch', 'gathered', 'retitle', 'named', 'renamed'];

/** 别的电脑来的名册：去掉能放权的和指向那台电脑的，员工做的东西只留本公司文件夹里的 */
export function tame(state, workspace) {
  const st = { ...state };
  for (const k of ['_grants', '_owed', '_merged']) delete st[k];
  const inside = f => { const r = path.relative(workspace, String(f ?? '')); return !!r && !r.startsWith('..') && !path.isAbsolute(r); };
  for (const [k, e] of Object.entries(st)) {
    if (k.startsWith('_') || !e || typeof e !== 'object') continue;
    const x = { ...e, auto: false };
    for (const f of ELSEWHERE) delete x[f];
    x.works = (Array.isArray(e.works) ? e.works : []).filter(w => inside(w?.file)).map(({ far, ...w }) => w);
    st[k] = x;
  }
  return st;
}

/** 存档名：不能有路径符号，不能太长 */
export function cleanName(n) {
  const s = String(n ?? '').trim().replace(/[\\/:*?"<>|\u0000-\u001f]/g, '').replace(/^[.\s]+/, '').trim().slice(0, 30);
  if (!s) throw new Error(tt('存档要有个名字'));
  return s;
}
const stamp = (t = new Date()) => `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')} ${String(t.getHours()).padStart(2, '0')}.${String(t.getMinutes()).padStart(2, '0')}.${String(t.getSeconds()).padStart(2, '0')}`;
const json = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch { return null; } };
const size = d => { let n = 0; try { for (const e of fs.readdirSync(d, { withFileTypes: true })) n += e.isDirectory() ? size(path.join(d, e.name)) : fs.statSync(path.join(d, e.name)).size; } catch { /* 读不到的不算 */ } return n; };

/** 名册里有几个人、在哪个场景：给存档列表看 */
function sum(state) {
  if (!state) return { people: 0, layout: '' };
  return { people: Object.keys(state).filter(k => !k.startsWith('_')).length, layout: state._layout ?? '' };
}

export class Saves {
  /** home：公司放在哪；stateFile、workspace：名册文件和员工文件夹（一般就在 home 里） */
  constructor({ home, stateFile, workspace }) {
    Object.assign(this, { home, stateFile, workspace, dir: path.join(home, FOLDER) });
  }
  #at(name) { return path.join(this.dir, cleanName(name)); }

  list() {
    let names = []; try { names = fs.readdirSync(this.dir, { withFileTypes: true }).filter(e => e.isDirectory()).map(e => e.name); } catch { /* 还没有存档 */ }
    return names.map(n => {
      const d = path.join(this.dir, n), m = json(path.join(d, 'meta.json')) ?? {};
      if (!fs.existsSync(path.join(d, 'state.json'))) return null;
      return { name: n, at: m.at ?? fs.statSync(path.join(d, 'state.json')).mtimeMs, people: m.people ?? 0, layout: m.layout ?? '', auto: !!m.auto, kind: m.auto === true ? 'backup' : m.auto || '', files: m.files ?? fs.existsSync(path.join(d, 'workspace')), bytes: m.bytes ?? 0, foreign: m.machine !== machine(), ...(formatOf(m) > FORMAT ? { newer: true } : {}) };      // newer：新版游戏存的，这一版读不了
    }).filter(Boolean).sort((a, b) => b.at - a.at);
  }

  /** 把现在的公司存成 name（同名的就覆盖）。prefs：游戏里的设置。
   *  平常是轻存档：名册、房间、工位、许可、远程电脑、设置，不到 1 MB；files 才连员工做的东西一起存（用户 2026-12-28：存档太大）。
   *  auto：'save' 是定时的自动存档，'backup' 是换档前的自动备份，各只留一份（新的覆盖旧的） */
  save(name, prefs = {}, { auto = false, files = false } = {}) {
    const to = this.#at(name), tmp = `${to}.saving`;
    fs.rmSync(tmp, { recursive: true, force: true }); fs.mkdirSync(tmp, { recursive: true });
    for (const f of FILES) { const src = f === 'state.json' ? this.stateFile : path.join(this.home, f); if (fs.existsSync(src)) fs.copyFileSync(src, path.join(tmp, f)); }
    if (!fs.existsSync(path.join(tmp, 'state.json'))) fs.writeFileSync(path.join(tmp, 'state.json'), '{}');      // 还是新公司：存一份空的，读回来就是新的
    if (files && fs.existsSync(this.workspace)) fs.cpSync(this.workspace, path.join(tmp, 'workspace'), { recursive: true, filter: s => !/[\\/]_mock([\\/]|$)/.test(s) });
    fs.writeFileSync(path.join(tmp, 'settings.json'), JSON.stringify(prefs ?? {}, null, 1));
    const s = sum(json(path.join(tmp, 'state.json')));
    fs.writeFileSync(path.join(tmp, 'meta.json'), JSON.stringify({ name: path.basename(to), at: Date.now(), ...s, auto, files: !!files, home: this.home, workspace: this.workspace, machine: machine(), bytes: size(tmp), version: 1, _format: FORMAT }, null, 1));      // _format：存档格式第几版（format.js）
    fs.rmSync(to, { recursive: true, force: true }); fs.renameSync(tmp, to);       // 存好了才替换旧的，存到一半出错原来的还在
    if (auto) this.#trim(auto === true ? 'backup' : auto);
    return this.list();
  }
  #trim(kind) {
    const autos = this.list().filter(x => x.kind === kind);
    for (const x of autos.slice(KEEP_AUTO)) fs.rmSync(path.join(this.dir, x.name), { recursive: true, force: true });
  }
  /** 定时自动存档（轻的）：名册和上次自动存的一样就不存 */
  autosave(prefs = {}) {
    const st = json(this.stateFile);
    if (!st || !sum(st).people) return null;
    const last = this.list().find(x => x.kind === 'save');
    if (last && fs.readFileSync(path.join(this.dir, last.name, 'state.json'), 'utf8') === fs.readFileSync(this.stateFile, 'utf8')) return null;
    const name = tt('自动存档');
    this.save(name, prefs, { auto: 'save' });
    return name;
  }
  /** 读档、开新档之前先把现在的存一份；公司是空的就不用 */
  backup(prefs = {}) {
    const st = json(this.stateFile);
    if (!st || !sum(st).people) return null;
    const name = tt('自动备份');
    this.save(name, prefs, { auto: 'backup' });
    return name;
  }

  /** 把存档 name 放回公司（后台要先收好、读完马上重开）。返回存档里的游戏设置；别的电脑来的档按 tame 收拾过，远程电脑不带 */
  load(name) {
    const from = this.check(name), m = json(path.join(from, 'meta.json')) ?? {};
    let text = fs.readFileSync(path.join(from, 'state.json'), 'utf8');
    // 存档是在别的地方存的（比如开发版的 play 文件夹，带到封装版里读）：名册里记的员工文件位置跟着换过来
    for (const [a, b] of [[m.workspace, this.workspace], [m.home, this.home]]) {
      if (!a || !b || a === b) continue;
      for (const [x, y] of [[a, b], [a.replace(/\\/g, '/'), b.replace(/\\/g, '/')]]) {
        const ex = JSON.stringify(x).slice(1, -1), ey = JSON.stringify(y).slice(1, -1);
        text = text.split(ex).join(ey);
      }
    }
    const foreign = m.machine !== machine();
    if (foreign) text = JSON.stringify(tame(JSON.parse(text), this.workspace), null, 1);
    this.#clear();
    fs.mkdirSync(path.dirname(this.stateFile), { recursive: true });
    if (text.trim() !== '{}') fs.writeFileSync(this.stateFile, text);
    if (!foreign && fs.existsSync(path.join(from, 'remotes.json'))) fs.copyFileSync(path.join(from, 'remotes.json'), path.join(this.home, 'remotes.json'));
    if (fs.existsSync(path.join(from, 'workspace'))) fs.cpSync(path.join(from, 'workspace'), this.workspace, { recursive: true, force: false });      // 带文件的档：缺的补上，已有的不盖（员工后来改过的留着）
    return json(path.join(from, 'settings.json')) ?? {};
  }
  /** 读档前先看一眼：没有这个档、或者是新版游戏存的（读了会改坏），就报错，现在的公司一点不动。返回存档的文件夹 */
  check(name) {
    const from = this.#at(name);
    if (!fs.existsSync(path.join(from, 'state.json'))) throw new Error(tt('没有这个存档'));
    const v = Math.max(formatOf(json(path.join(from, 'meta.json'))), formatOf(json(path.join(from, 'state.json'))), formatOf(json(path.join(from, 'settings.json'))));
    if (v > FORMAT) throw new TooNew(v);
    return from;
  }
  /** 开新档：一键回到开局（名册、房间、远程电脑），员工做的东西一个不删；之前已经自动备份过，随时能读回来（用户 2026-12-28） */
  fresh() { this.#clear(); }
  #clear() {                                 // 换档只换名册和远程电脑，员工的文件夹从来不删
    fs.rmSync(this.stateFile, { force: true });
    fs.rmSync(path.join(this.home, 'remotes.json'), { force: true });
  }

  remove(name) { fs.rmSync(this.#at(name), { recursive: true, force: true }); return this.list(); }

  /** 导入别人给的（或者别处拷来的）存档文件夹：里面要有 state.json。已经有同名的就加个编号 */
  bring(src) {
    let from = path.resolve(String(src ?? ''));
    for (let up = from, i = 0; i < 3 && !fs.existsSync(path.join(from, 'state.json')); i++) {      // 点进了存档里面（比如 workspace、某位员工的文件夹）：往上找到存档那一层（用户 2026-12-29）
      up = path.dirname(up); if (fs.existsSync(path.join(up, 'state.json')) && fs.existsSync(path.join(up, 'meta.json'))) from = up;
    }
    if (!fs.existsSync(path.join(from, 'state.json'))) throw new Error(tt('这个文件夹里没有存档（要有 state.json）'));
    if (path.resolve(from).startsWith(path.resolve(this.dir) + path.sep)) throw new Error(tt('这个存档已经在存档列表里了'));
    if ((path.resolve(this.dir) + path.sep).startsWith(from + path.sep)) throw new Error(tt('这是公司自己的文件夹，不是存档'));
    const base = cleanName((json(path.join(from, 'meta.json'))?.name) || path.basename(from));
    let name = base; for (let i = 2; fs.existsSync(path.join(this.dir, name)); i++) name = `${base} ${i}`;
    fs.mkdirSync(this.dir, { recursive: true });
    fs.cpSync(from, path.join(this.dir, name), { recursive: true });
    return { name, list: this.list() };
  }
}
