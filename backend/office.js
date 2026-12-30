// 公司状态：有哪些员工、坐在哪、在做什么、谁在举手。不关心画面，也不关心 agent 来自哪家。
import fs from 'node:fs';
import path from 'node:path';
import { randomUUID } from 'node:crypto';
import { EventEmitter } from 'node:events';
import { allowed, describe, grantText, alwaysText, risky, sensitive, there, withShell } from './permits.js';
import { where } from './danger.js';
import * as works from './works.js';
import { needsShot } from './preview.js';
import { checkRooms } from './rooms.js';
import { nick } from './nick.js';
import { absOn, isFar, pathOf } from './far.js';
import { pick as turns } from './history.js';
import { tt, sep, getLang } from './lang.js';
import { FORMAT, upgrade, TooNew } from './format.js';

// 对话记录：说的话（老板说的、ta 说的、交付、举手）一直留着；过程（读文件、跑命令）只有最近 FULL 条带全文
const TALK = new Set(['task', 'text', 'done', 'error', 'waiting', 'answer']), FULL = 200;
/** 发给面板的记录：最近 30 轮（不再只是最后 200 条，一轮几百步时只剩一两轮，老板翻不到以前的对话）；早的过程只留个空壳，面板折成“看了几处”那一行 */
export function brief(log) {
  const l = turns(log), cut = l.length - FULL;
  return l.map((x, i) => (i >= cut ? x : TALK.has(x.kind) ? { ...x, label: x.label.slice(0, 4000), detail: '' } : { t: x.t, kind: x.kind, label: '', detail: '' }));
}

const FRESH = () => ({ status: 'idle', kind: 'idle', label: '', file: '', task: '', body: '', output: '', say: '', result: '', works: [], by: '', subs: [], log: [], chat: false });      // chat：这一轮只是回同事带来的话
// 存盘的只有"人事档案"，不存正在进行的动作
const KEEP = ['id', 'name', 'title', 'role', 'look', 'style', 'department', 'model', 'desk', 'presence', 'sessionId', 'tasksDone', 'works', 'hiredAt', 'cwd', 'fork', 'from', 'origin', 'auto', 'plain', 'nick', 'titled', 'aka', 'branch', 'effort', 'place', 'base', 'gathered', 'vetted', 'renamed', 'retitle', 'named', 'remote', 'sample', 'talkedAt', 'lastDesk'];
const VET = 1;                        // 从旧对话找回的“做过的东西”按“有证据才算”重新核对过一遍的版本（2026-12-30）：改了规则就加一
const GATHER = 2;                     // 远程旧对话“找回以前做的东西”的找法第几版：改了找法就加一，开门时重新找
const MODELS = [{ id: 'haiku', tier: 1 }, { id: 'sonnet', tier: 2 }, { id: 'opus', tier: 3 }, { id: 'fable', tier: 4 }];      // 没写 models 时用
const NAMES = ['麻薯', '豆包', '奶糖', '可可', '枫糖', '布丁', '芝麻', '汤圆', '栗子', '糯米', '花卷', '年糕'];      // 没给名单时用；正式的在 game/data/names.json
const pick = a => a[Math.floor(Math.random() * a.length)];

// 名册顶层认识的字段；别的 _ 开头的（以后新版加的）原样留着（format.js、PLAN.md“存档兼容规则”）
const TOP = new Set(['_format', '_fired', '_grants', '_desks', '_plan', '_layout', '_rooms', '_scenes', '_sync', '_owed', '_merged', '_news', '_budgets', '_stats']);
const GONE_FIELDS = new Set(['station']);      // 员工身上已经换掉的老字段（读的时候搬走了），不再写回
export class Office extends EventEmitter {
  #more = new Map();                  // 员工 id -> 名册里这位身上不认识的字段（以后新版加的），存的时候原样写回
  constructor({ employees, departments, adapters, workspace, mode = 'real', stateFile = null, looks = ['cat'], styles = {}, agentUrl = null, histories = {}, syncs = {}, places = null, stations = [], plan = 0, layout = 'studio', kinds = {}, names = NAMES, layouts = null, sceneDefs = null }) {
    super();
    // layouts(编号) 给户型文件的内容，sceneDefs(场景) 给 game/data/scenes 里那一份；由 server.js 读，这里不碰 game/data
    Object.assign(this, { adapters, workspace, stateFile, mode, looks, styles, agentUrl, histories, syncs, places, kinds, names, layout, layouts, sceneDefs, budgets: {}, jobs: new Map(), tokens: new Map(), asks: new Map(), waiters: new Map() });
    this.departments = new Map(departments.map(d => [d.id, d]));
    let saved = {};
    if (stateFile && fs.existsSync(stateFile)) saved = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
    // 存档格式（format.js，规则见 PLAN.md“存档兼容规则”）：按版本号升到现在的样子；新版游戏存的先照着读，但不往回写（免得改坏），开门时提示先升级游戏
    try { saved = upgrade(saved); } catch (e) { if (!(e instanceof TooNew)) throw e; this.tooNew = e.message; this.stateFile = null; }
    delete saved._format;
    // 不认识的顶层字段（以后新版加的）原样留着，存的时候写回去
    this.extra = Object.fromEntries(Object.entries(saved).filter(([k]) => k.startsWith('_') && !TOP.has(k))); for (const k of Object.keys(this.extra)) delete saved[k];
    const gone = new Set(saved._fired ?? []); this.grants = saved._grants ?? []; 
    // 工位是家具，和人分开：desks 是桌子，员工的 desk 是坐哪张（下班后只是记着原来的位子）
    this.desks = new Map((saved._desks ?? stations.map(s => ({ id: s.id, x: s.x, z: s.z, rot: s.rot, big: !!s.big }))).map(d => [d.id, d]));
    // 房间：没改过就是 null，用平面图文件里的；plan 是工位按第几版默认格局排的
    this.rooms = saved._rooms ?? null; this.plan = saved._desks ? saved._plan ?? 1 : plan; delete saved._rooms; delete saved._plan;
    // 接回原对话：syncOn 开关；owed 离职的人还没带回去的；merged 已经并回去的副本（历史列表里不再列）；news 下次开门要说的
    this.syncOn = saved._sync !== false; this.owed = saved._owed ?? []; this.merged = saved._merged ?? []; this.news = saved._news ?? [];
    this.budgets = saved._budgets ?? {};                                     // 上次看到的额度：Claude 的要等有人干活才知道，开门先显示上次的
    // 工作统计：{本地日期: {messages, sessions: [员工 id], seconds}}，只有数字和员工 id；statsOn 跟着游戏设置（prefs 的 stats），clock 测试里换
    this.stats = saved._stats && typeof saved._stats === 'object' ? saved._stats : {}; this.statsOn = true; this.clock = () => new Date();
    // 别的场景（现在没在用的那几栋楼）：{户型编号: {_rooms, _desks, _plan, _seats: {员工: 桌子}}}；顶层的 _layout/_rooms/_desks/_plan 是正在用的这栋
    this.scenes = saved._scenes ?? {};
    for (const k of ['_sync', '_owed', '_merged', '_news', '_layout', '_budgets', '_scenes', '_stats']) delete saved[k];
    const old = !saved._desks; delete saved._fired; delete saved._grants; delete saved._desks;
    const base = Object.fromEntries(employees.filter(e => !gone.has(e.id)).map(e => [e.id, e]));
    this.fired = gone; this.staff = new Map();
    for (const id of new Set([...Object.keys(base), ...Object.keys(saved)])) {
      const rec = { ...base[id], ...saved[id] };
      this.#more.set(id, Object.fromEntries(Object.entries(saved[id] ?? {}).filter(([k]) => !KEEP.includes(k) && !GONE_FIELDS.has(k))));      // 员工身上不认识的字段（以后新版加的），存的时候原样写回
      if (!this.looks.includes(rec.look)) rec.look = pick(this.looks);       // look 写 random：第一次出现时随机定下来
      if (old && rec.desk && typeof rec.desk === 'object') {                   // 旧存档：位置直接记在员工身上
        const d = { id: this.desks.has(rec.station) ? rec.station : this.#deskId(), ...rec.desk, big: rec.role === 'lead' }; this.desks.set(d.id, d); rec.desk = d.id;
      } else rec.desk ??= rec.station ?? null;
      delete rec.station;
      if (rec.cwd && rec.title && rec.title === path.win32.basename(rec.cwd) && rec.title === rec.title.toLowerCase()) rec.title = '';      // 以前请回旧对话时，自动拿文件夹名当了职位（文件夹叫 claude 的 Codex 员工看着像 Claude）
      if (rec.name) this.staff.set(id, { sessionId: null, tasksDone: 0, presence: 'here', desk: null, ...FRESH(), ...rec, id, works: this.#oldWorks(id, rec) });
    }
    // 以前招人时没查重名。同事之间靠名字派活，重了的改一个：先改不知道自己名字的那位
    const known = new Set(); for (const e of [...this.staff.values()].sort((a, b) => !!(a.cwd || a.plain) - !!(b.cwd || b.plain))) { if (known.has(e.name)) e.name = this.#unique((e.from && nick(e.from)) || e.name); known.add(e.name); }
    const taken = new Set();
    // 在岗的找回自己的桌子；坐不下的、自己选了远程办公的就远程办公（presence 还是 here，desk 空着），不再变成下班（用户 2026-12-29）
    for (const e of this.staff.values()) if (e.presence === 'here') {
      if (e.remote) { e.desk = null; continue; }
      if (!this.desks.has(e.desk) || taken.has(e.desk)) e.desk = this.#freeDesk(e, taken);
      if (e.desk) taken.add(e.desk);
    }
    this.#save();
    for (const e of this.staff.values()) if (e.from && e.sessionId && !e.named) this.#checkTitle(e);      // 以前把小动物的名字写成了原对话的标题：看一下，是的话下次说话时改回去
    for (const e of this.staff.values()) if (e.cwd && e.sessionId && (!saved[e.id]?.works || (e.place && (e.gathered ?? 0) < GATHER))) { e.gathered = GATHER; this.#recall(e); }
    for (const e of this.staff.values()) if (e.cwd && e.sessionId && !this.#far(e) && saved[e.id]?.works && (e.vetted ?? 0) < VET) this.#vet(e);      // 以前按“共用文件夹里新出现的都算”找回的，别人做的东西也挂了上来：按新规则过一遍      // 远程的：找法改过了，开门时重新找一遍      // 旧存档：从对话记录里找回
  }
  // 自己文件夹里的都是 ta 做的（后台关着时才写完的也算）；文件已经不在的不留
  #oldWorks(id, rec) {
    const p = rec.product, own = rec.cwd ? [] : works.scan(path.join(this.workspace, id), { deep: 3, keep: f => !!works.kindOf(f) }).map(w => works.make(w.file, '', { at: w.at })); delete rec.product;
    const list = works.merge(own, rec.works ?? (p?.file ? [works.make(p.file, p.task, { at: p.at })] : []));
    return list.filter(w => fs.existsSync(w.file));
  }
  /** 名册里从旧对话找回的那些（没有任务名、不是这里亲眼看着做的）：按“有证据才算”重新找一遍，找不到证据的从清单上去掉（文件不删）。
   *  游戏里派活时做的（记着任务）、手机或游戏里点出来加的、远程拿回来的都不动 */
  async #vet(e) {
    try {
      if (!(await this.#history(e)?.get?.(e.sessionId, e.place))) return;      // 对话找不到（挪走了、删了）：没法核对，就不动
      const fresh = await this.#history(e)?.works?.(e.sessionId, e.cwd, e.place, this.#store(e)); if (!fresh || this.staff.get(e.id) !== e) return;
      const key = f => (process.platform === 'win32' ? String(f).toLowerCase() : String(f)), ok = new Set(fresh.map(w => key(w.file)));
      const keep = e.works.filter(w => w.task || w.by || w.far || ok.has(key(w.file)));
      e.vetted = VET;
      if (keep.length !== e.works.length) { e.works = keep; this.#worksChanged(e); } else this.#save();
    } catch { /* 下次开门再看 */ }
  }
  async #recall(e) {
    try { const old = await this.#history(e)?.works?.(e.sessionId, e.cwd, e.place, this.#store(e)); if (old?.length) this.#made(e, old); } catch (x) { this.emit('message', { type: 'problem', text: tt('没能找回{name}以前做的东西：{message}', { name: e.name, message: x.message }) }); }
  }
  // 请回来的 Claude 对话以前会带上 --name（小动物的名字），直接在原对话里说以后，原对话的标题就变成了小动物的名字。
  // 现在请回来的不带名字；标题已经被改掉的，下次说话时用当初的标题（from）再设一次，改回去
  async #checkTitle(e) {
    try {
      const h = await this.#history(e)?.get?.(e.sessionId, e.place);
      if (h && this.staff.get(e.id) === e && [e.name, ...(e.aka ?? [])].includes(h.title) && e.from && e.from !== h.title) e.retitle = true;
      e.named = 1; this.#save();
    } catch { /* 下次开门再看 */ }
  }
  /** 改名：只是游戏里叫什么。新招的员工下一件活会听到新名字；同事用旧名字带话也找得到 */
  rename(id, name) {
    const e = this.#get(id), n = String(name ?? '').replace(/[\r\n]+/g, ' ').trim().slice(0, 14);
    if (!n) throw new Error(tt('名字是空的'));
    if (n === e.name) return;
    if (this.#used().has(n)) throw new Error(tt('已经有人叫“{n}”了', { n }));
    delete e.sample; const old = e.name; Object.assign(e, { name: n, nick: n, titled: true, aka: [...(e.aka ?? []).filter(x => x !== old && x !== n), old].slice(-3) });
    if (!e.from && !e.plain) e.renamed = true;
    this.#save(); this.#changed(e);
  }
  // ---- 各家的模型档位、历史对话不一样
  #models(dep) { return this.departments.get(dep)?.models ?? MODELS; }
  // 有的家模型很多、天天在变（more）：名单里只列几个常用的，别的直接写"厂家/模型"
  #listed(dep, id) { const d = this.departments.get(dep); return this.#models(dep).find(m => m.id === id) ?? (d?.more && /^[\w.-]+\/[\w.:/@-]+$/.test(id ?? '') ? { id, tier: 2, model: id } : null); }
  #model(e) { const list = this.#models(e.department); return this.#listed(e.department, e.model) ?? list.find(m => m.tier === 2) ?? list[0]; }
  #history(e) { return this.histories[this.departments.get(e.department)?.runtime] ?? null; }
  // ---- 成果：做出来的图片和文件，屏幕上翻页看
  #made(e, list, by = null) {
    if (!list.length) return;
    e.works = works.merge(e.works, list, e.task); this.#worksChanged(e);
    if (by) return;
    const s = [...this.staff.values()].find(x => x.subs.includes(e)); if (s) this.#made(s, list.map(w => ({ ...w, task: s.task, by: e.name })), e);      // 临时帮手做的也算派活的人的
  }
  #worksChanged(e) { this.emit('message', { type: 'works', id: e.id, works: this.#worksOf(e) }); if (this.staff.has(e.id)) this.#save(); }
  /** 点了对话里的一个文件名，去哪找：最近提到这个名字的那条消息里写全了的路径（full），那条和它前面 6 条里提到的别的路径（dirs，文件夹或文件） */
  #near(e, name) {
    const base = String(name).replace(/\\/g, '/').split('/').pop().toLowerCase(), log = e.log ?? [], text = l => `${l.label ?? ''}\n${l.detail ?? ''}`, full = [], dirs = [];
    let i = log.length - 1; while (i >= 0 && !text(log[i]).toLowerCase().includes(base)) i--;
    for (let k = i; k >= 0 && k >= i - 6; k--) for (const p of works.pathsIn(text(log[k]))) (p.replace(/\\/g, '/').toLowerCase().endsWith(`/${base}`) ? full : dirs).push(p);
    return { full, dirs };
  }
  #worksOf(e) { return e.works.map(w => ({ ...w, shot: needsShot(w.file) })); }
  #had = new Map();                  // 员工编号 -> 远程拿过的文件（大小 时间），没变的不再拿
  /** 重新看一遍做过的东西：改过的文件换成新的（本地看修改时间；far 时远程的去那边拿改过的）。
   *  add：对话里点到的文件，不在清单上就加进来（得真有这个文件、是能看的那几种、不在钥匙密码和设置那些地方）。
   *  只写了名字的，按这条消息里写全了的路径、这条和前几条消息里提到的文件夹、ta 的文件夹依次找（2026-12-30）。返回换新和加进来的有几样 */
  async refreshWorks(id, { far = false, add = [] } = {}) {
    const e = this.#get(id), remote = this.#far(e), cwd = this.#cwd(e), before = new Map(e.works.map(w => [w.file, w.at]));
    const ok = f => !!works.kindOf(f) && !works.skip(f) && !sensitive(f) && !/(auth|credentials?|secrets?)\.json$/i.test(f);
    const wanted = [add].flat().filter(f => typeof f === 'string' && f.trim()).map(f => f.trim()).slice(0, 5);
    let fresh = [];
    if (remote && this.places) {
      const home = this.places.home?.(e.place) || '', P = pathOf(this.#place(e)), there = f => (P === path.posix ? P.resolve(cwd, f.replace(/\\/g, '/').replace(/^~(?=\/)/, home)) : P.resolve(cwd, f.replace(/^~(?=[\\/])/, home)));      // 那边是 Windows 的，路径按 Windows 算
      const near = f => { const n = this.#near(e, f); return [...n.full.map(there), ...n.dirs.map(d => P.join(there(d), f)), there(f)]; };
      const known = new Set(e.works.map(w => w.far).filter(Boolean)), more = [...new Set(wanted.flatMap(near))].filter(f => ok(f) && !known.has(f));
      const list = [...(far ? known : []), ...more];
      if (list.length) {
        const have = this.#had.get(e.id) ?? new Map(), old = new Map(e.works.filter(w => w.far).map(w => [w.far, w])); this.#had.set(e.id, have);
        const r = await this.places.fetch(e.place, list, this.#store(e), { since: 0, have });
        fresh = r.got.filter(x => ok(x.far)).map(x => ({ ...works.make(x.file, old.get(x.far)?.task ?? e.task, { at: x.at, far: x.far }), ...(old.get(x.far)?.by ? { by: old.get(x.far).by } : {}) }));
      }
    } else {
      const known = new Set(e.works.map(w => w.file));
      const isFile = p => { try { return fs.statSync(p).isFile(); } catch { return false; } }, isDir = p => { try { return fs.statSync(p).isDirectory(); } catch { return false; } };
      for (const f of wanted) {
        const n = this.#near(e, f), bases = [...n.dirs.map(d => (isDir(d) ? d : path.dirname(d))), cwd];
        const hit = [...n.full.flatMap(p => works.resolve(p, [cwd])), ...works.resolve(f, bases)].find(p => isFile(p) && ok(p));
        if (hit && ok(hit) && !known.has(hit)) fresh.push(works.make(hit, e.task, { at: fs.statSync(hit).mtimeMs }));
      }
    }
    e.works = works.merge(e.works, fresh, e.task);          // 合并时顺便按修改时间把改过的换新
    const n = e.works.filter(w => before.get(w.file) !== w.at).length;
    this.#worksChanged(e);
    return n;
  }
  /** 界面只能要求看清单上的文件 */
  owns(file) { return [...this.staff.values()].some(e => e.works.some(w => w.file === file) || e.subs.some(s => s.works?.some(w => w.file === file))); }
  publicState(e) {
    const { sessionId, log, cwd, pending, lastTool, subs, works: w, began, origin, fetching, base, ...rest } = e;
    const ask = [...this.asks.values()].find(a => a.who === e.id && !subs.some(s => s.lastTool === a.toolUseId));
    if (ask) Object.assign(rest, { status: 'waiting', kind: 'waiting', label: ask.title });
    const p = this.#place(e), far = isFar(p);
    return { ...rest, tier: this.#model(e).tier, folder: cwd ? path.win32.basename(cwd) : '', dir: this.#cwd(e), purse: this.#purse(e), ...(!far && sessionId && this.departments.get(e.department)?.runtime === 'claude_code' ? { resume: sessionId, ...(this.#place(e)?.folder ? { config: this.#place(e).folder } : {}) } : {}), ...(far ? { far, code: p.wsl ? `wsl+${p.wsl}` : `ssh-remote+${p.host}` } : {}), next: (e.next ?? []).join('\n'), link: this.#linkText(e), subs: subs.map(s => ({ id: s.id, title: s.title, status: s.status, colleague: !!s.colleague })) };
  }
  #subState(e, s) {
    const { log, pending, lastTool, works: w, ...rest } = s, ask = [...this.asks.values()].find(a => a.toolUseId && a.toolUseId === lastTool);
    return { ...rest, ...(ask ? { status: 'waiting', kind: 'waiting', label: ask.title } : {}), lead: e.id, department: e.department };
  }
  // how、login 是开门时记下的中文，档位名（轻快、均衡……）、说明、about 是 departments.json 里的中文：发出去时都按现在的语言翻（表里没有的原样）
  #deps() { const t = s => (typeof s === 'string' ? tt(s) : s); return [...this.departments.values()].map(d => ({ ...d, name: t(d.name), models: this.#models(d.id).map(m => ({ ...m, name: t(m.name), note: t(m.note) })), ...(d.how ? { how: t(d.how) } : {}), ...(d.login ? { login: t(d.login) } : {}), ...(d.about ? { about: t(d.about) } : {}) })); }
  /** 某家还没登录：how 写该怎么登录，空着就是没事了 */
  setLogin(id, how) { const d = this.departments.get(id); if (!d || (d.login ?? '') === how) return; d.login = how; this.emit('message', { type: 'departments', departments: this.#deps() }); }
  /** 重新找过程序（玩家刚装好、或者自己指定了位置）：list 是 vendors.present 的结果，哪家装没装跟着换，不用重开游戏。返回变了的家 */
  setReady(list) {
    const changed = [];
    for (const n of list) {
      const d = this.departments.get(n.id); if (!d || (!!d.available === !!n.available && !!d.missing === !!n.missing)) continue;
      d.available = n.available; if (n.missing) Object.assign(d, { missing: true, how: n.how }); else { delete d.missing; delete d.how; }
      changed.push(d.id);
    }
    if (changed.length) this.emit('message', { type: 'departments', departments: this.#deps() });
    return changed;
  }
  snapshot() {
    return { type: 'snapshot', lang: getLang(), mode: this.mode, departments: this.#deps(), desks: [...this.desks.values()], rooms: this.rooms, layout: this.layout, plan: this.plan, sync: this.syncOn, budgets: this.budgets, employees: [...this.staff.values()].map(e => this.publicState(e)),
      helpers: [...this.staff.values()].flatMap(e => e.subs.filter(s => !s.colleague && s.status === 'working').map(s => this.#subState(e, s))), asks: [...this.asks.values()].map(a => this.#askState(a)), grants: this.#grantList(),
      works: Object.fromEntries([...this.staff.values()].flatMap(e => [e, ...e.subs.filter(s => !s.colleague)]).map(e => [e.id, this.#worksOf(e)])) };
  }
  detail(id) {
    const e = this.staff.get(id) ?? [...this.staff.values()].flatMap(e => e.subs).find(s => s.id === id && !s.colleague);
    if (e && !e.log.length && e.sessionId && this.#history(e)) {      // 重启后找回以前的过程
      const old = this.#history(e).recent(e.sessionId, e.place);
      if (old?.then) old.then(l => { if (!e.log.length && l.length) { e.log = l; this.emit('message', this.detail(id)); } }, () => {}); else e.log = old;
    }
    return e && { type: 'detail', id, task: e.task, result: e.result, log: brief(e.log) };
  }

  // ---- 人事
  #get(id) { const e = this.staff.get(id); if (!e) throw new Error(tt('没有这个员工')); return e; }
  #deskId() { return `d${randomUUID().slice(0, 8)}`; }
  #at(d) { if (!d || ![d.x, d.z, d.rot].every(Number.isFinite)) throw new Error(tt('工位位置不对')); return { x: d.x, z: d.z, rot: d.rot }; }
  sitter(desk) { return [...this.staff.values()].find(e => e.presence === 'here' && e.desk === desk); }
  #freeDesk(e, taken = null) {
    if (e.remote) return null;                   // 自己选了远程办公的：有空位也不回来
    const ok = d => taken ? !taken.has(d.id) : !this.sitter(d.id), own = this.desks.get(e.desk);
    if (own && ok(own)) return own.id;
    const free = [...this.desks.values()].filter(ok), big = e.role === 'lead';
    return (free.find(d => !!d.big === big) ?? free.find(d => !d.big) ?? null)?.id ?? null;
  }
  // spec 是 {id}（坐现有的空工位）或 {x,z,rot,big}（新摆一张）
  #seat(spec, e = null) {
    if (spec?.id) {
      if (!this.desks.has(spec.id)) throw new Error(tt('这个工位已经撤掉了'));
      const s = this.sitter(spec.id); if (s && s !== e) throw new Error(tt('{name}坐在那里', { name: s.name }));
      return spec.id;
    }
    const d = { id: this.#deskId(), ...this.#at(spec), big: !!spec.big };
    if (this.desks.size >= 40) throw new Error(tt('工位太多了，先撤掉几个空的'));
    this.desks.set(d.id, d); return d.id;
  }
  #desksChanged() { this.#save(); this.emit('message', { type: 'desks', desks: [...this.desks.values()] }); }
  #desk(id) { const d = this.desks.get(id); if (!d) throw new Error(tt('没有这个工位')); return d; }
  moveDesk(id, to) { Object.assign(this.#desk(id), this.#at(to), typeof to?.big === 'boolean' ? { big: to.big } : {}); this.#desksChanged(); }      // big：挪到领导的位置变大桌、挪走变普通桌（游戏按位置定）
  /** 一次重排好几张桌子，全都对才动手 */
  arrange(list, plan) { if (Number.isInteger(plan)) this.plan = plan; const todo = (Array.isArray(list) ? list : []).map(d => [this.#desk(d?.id), { ...this.#at(d), ...(typeof d?.big === 'boolean' ? { big: d.big } : {}) }]); for (const [d, to] of todo) Object.assign(d, to); if (todo.length) this.#desksChanged(); }
  /** 加减房间；drop 是跟着一起拆掉的空工位 */
  setRooms(list, drop = []) {
    const L = this.layouts?.(this.layout) ?? {}, gate = L.gate?.kind ? { side: L.gate.side, x: L.gate.x, w: this.kinds[L.gate.kind]?.w ?? 0 } : null;      // 环形户型的气闸占着一格
    const rooms = checkRooms(list, this.#kinds(), { boss: L.boss, span: L.span, sides: L.sides, least: L.least, gate }), gone = (Array.isArray(drop) ? drop : []).map(id => { this.#desk(id); const s = this.sitter(id); if (s) throw new Error(tt('{name}还坐在那里', { name: s.name })); return id; });
    this.rooms = rooms; for (const id of gone) this.desks.delete(id);
    if (gone.length) this.#desksChanged(); else this.#save();
    this.emit('message', { type: 'rooms', rooms });
  }
  removeDesk(id) {
    this.#desk(id); const s = this.sitter(id); if (s) throw new Error(tt('{name}还坐在那里', { name: s.name }));
    this.desks.delete(id); this.#desksChanged();
  }
  // ---- 场景：办公楼、星际战舰……一种场景一个户型文件，户型里写 "scene"（不写是 office）；房间文件也写 "scene"，只能盖本场景的
  #sceneOf(id) { return this.layouts?.(id)?.scene ?? 'office'; }
  #kinds() { const s = this.#sceneOf(this.layout); return Object.fromEntries(Object.entries(this.kinds).filter(([, k]) => (k.scene ?? 'office') === s)); }
  /** 换场景：这栋楼的房间、工位、谁坐哪收进 _scenes，换上那边的（第一次去就用户型文件里的）。
   *  员工共用：正在做的活、请示、对话都不动，presence 也不动（不是下班）；在那边没座位的 desk 空着，由界面自动安排 */
  scene(name) {
    name = String(name ?? '');
    if (this.#sceneOf(this.layout) === name) return false;
    const id = Object.keys(this.scenes).find(l => this.#sceneOf(l) === name) ?? this.sceneDefs?.(name)?.layout, L = id ? this.layouts?.(id) : null;
    if (!L || this.#sceneOf(id) !== name) throw new Error(tt('没有这个场景'));
    if (this.stateFile && !Object.keys(this.scenes).length && fs.existsSync(this.stateFile))      // 头一回换：名册格式多了一块，先留一份原样的
      fs.copyFileSync(this.stateFile, `${this.stateFile}.bak-${new Date().toISOString().replace(/[:.]/g, '-')}`);
    this.scenes[this.layout] = { _rooms: this.rooms, _desks: [...this.desks.values()], _plan: this.plan, _seats: Object.fromEntries([...this.staff.values()].filter(e => e.desk).map(e => [e.id, e.desk])) };
    const got = this.scenes[id]; delete this.scenes[id];
    this.layout = id; this.rooms = got?._rooms ?? null; this.plan = got ? got._plan ?? 1 : L.version ?? 0;
    this.desks = new Map((got?._desks ?? (L.stations ?? []).map(s => ({ id: s.id, x: s.x, z: s.z, rot: s.rot, big: !!s.big }))).map(d => [d.id, d]));
    const seats = got?._seats ?? {}, taken = new Set();
    for (const e of [...this.staff.values()].sort((a, b) => (b.presence === 'here') - (a.presence === 'here'))) {      // 在岗的先挑回原来的座位
      const d = seats[e.id]; e.desk = !e.remote && d && this.desks.has(d) && !taken.has(d) ? d : null; if (e.desk) taken.add(e.desk);      // 远程办公的不分座位
    }
    this.#save(); this.emit('message', this.snapshot());
    return true;
  }
  /** 让员工坐到某张桌子；下班的人会先回来 */
  sit(id, spec) { const e = this.#get(id); e.desk = this.#seat(spec, e); e.presence = 'here'; delete e.remote; this.#desksChanged(); this.#changed(e); }      // 坐下了就不是远程办公了
  /** 新公司自带的示例员工，还没派过活、没改过名的：换了语言，名字和职位换成那种语言的（names、titles 是新语言的名单） */
  renameSamples(names, titles) {
    for (const e of this.staff.values()) {
      if (!e.sample || e.sessionId || e.tasksDone) continue;
      const used = this.#used(); used.delete(e.name);
      const n = names.find(x => !used.has(x) && x !== e.name && Math.random() < 0.3) ?? names.find(x => !used.has(x) && x !== e.name);
      if (n) e.name = n;
      if (titles?.length) e.title = titles[Math.floor(Math.random() * titles.length)];
      this.#changed(e);
    }
    this.#save();
  }
  /** 远程唤醒：给下班的人派活、说话、带话时，ta 不用回楼里，直接远程办公接着干（用户点“回公司”才回来）。离职的人不在名册里，到不了这里 */
  #wake(e) {
    if (e.presence !== 'away') return false;
    if (e.desk) e.lastDesk = e.desk;                                             // 原来的座位记着：回楼里时先坐回去（用户 2026-12-29）
    Object.assign(e, { presence: 'here', desk: null, remote: true }); this.#save(); this.#changed(e);
    this.emit('message', { type: 'problem', text: tt('{name} 远程工作', { name: e.name }) });      // 别过度解释（用户 2026-12-29）
    return true;
  }
  /** 远程办公（用户 2026-12-29）：on=true 收拾东西回家干活，桌子留着变成空工位，正在干的活不停；presence 还是 here（能派活），和下班不一样。
   *  下班的人设成远程办公，就是以远程的身份叫回来。on=false：不再远程，desk 还空着，由界面找空位发 sit 安排 */
  setRemote(id, on) {
    const e = this.#get(id);
    if (on) { const had = e.desk; if (had) e.lastDesk = had; Object.assign(e, { remote: true, desk: null, presence: 'here' }); if (had) this.#desksChanged(); else this.#save(); }
    else { if (!e.remote) return; delete e.remote; this.#save(); }
    this.#changed(e);
  }
  #used() { return new Set([...this.staff.values()].flatMap(e => [e.name, ...e.subs.map(s => s.name)])); }
  #unique(name) { const used = this.#used(); if (!used.has(name)) return name; for (let i = 2; ; i++) if (!used.has(`${name}${i}`)) return `${name}${i}`; }
  freeName() { const used = this.#used(); return pick(this.names.filter(n => !used.has(n))) ?? this.#unique(tt('员工')); }
  // 没取名的：显示的名字跟着第一件活走，做完后对话有了正式标题就再换成标题里的。只是给人看的，不告诉 ta 自己
  #call(e, name) {
    if (!name || name === e.nick) return false;
    const old = e.name; e.nick = name; e.name = ''; e.name = this.#unique(name);
    if (old !== e.name) (e.aka = [...(e.aka ?? []).filter(n => n !== old), old].slice(-3));      // 派活的同事手里可能还是旧名单
    return true;
  }
  async #follow(e) {
    if (!e.plain || e.titled || !e.sessionId || e.tasksDone > 3) return;
    try { const h = await this.#history(e)?.get(e.sessionId, e.place); if (h && this.staff.get(e.id) === e && this.#call(e, nick(h.title))) { e.titled = true; this.#save(); this.#changed(e); } } catch { /* 没有标题就还叫原来的 */ }
  }
  /** 请回以前的对话时可能要等一下才知道结果，所以有时返回 Promise */
  hire(who = {}) {
    if (this.staff.size >= 24) throw new Error(tt('办公室坐满了（最多 24 人）'));
    const dep = this.departments.get(who.department ?? 'claude');
    if (!dep) throw new Error(tt('没有这一家'));
    const at = who.place ? this.places?.get(who.place) : null, far = isFar(at);      // 在哪里上班：远程电脑、WSL，或者这台电脑上另一个存对话的文件夹
    if (who.place && !at) throw new Error(tt('“{place}”不在名单里了', { place: who.place }));
    if (far && !['claude_code', 'codex', 'gemini_cli', 'opencode'].includes(dep.runtime)) throw new Error(tt('别处的电脑上现在只能用 Claude Code、Codex、Gemini 或 OpenCode'));      // Codex、Gemini、OpenCode 也能在远程电脑上干活（2026-12-29）
    if (!dep.available && !far && this.mode !== 'mock') throw new Error(dep.missing ? tt('没有安装 {name}', { name: dep.name }) : tt('{name}还在筹备', { name: dep.name }));
    if (who.model && !this.#listed(dep.id, who.model)) throw new Error(tt('没有这个模型档次'));
    if (!who.resume) return far ? this.places.ready(at.name, who.folder).then(r => this.#join(who, dep, null, r)) : this.#join({ ...who, place: undefined, home: who.folder }, dep);
    const h = this.#history({ department: dep.id })?.get(who.resume, at?.name);      // 请回以前的对话：位置以磁盘上的记录为准，不信界面传来的
    return h?.then ? h.then(x => this.#join(who, dep, x)) : this.#join(who, dep, h);
  }
  /** 花色和配饰：界面给的就核对一遍，没给就随机。styles 由 server.js 从 game/data 读来 */
  #style(look, s) {
    const coats = this.styles.coats?.[look] ?? [], items = this.styles.items ?? {};
    if (!coats.length) return {};
    if (s && typeof s === 'object') return { coat: coats.includes(s.coat) ? s.coat : coats[0], wear: (Array.isArray(s.wear) ? s.wear : []).filter(w => Object.hasOwn(items, w)).slice(0, 2), seed: Math.abs(Math.trunc(Number(s.seed) || 0)) % 10000 };
    const on = h => Object.keys(items).filter(k => ['top', 'side'].includes(items[k].at) === h);
    return { coat: pick(coats), wear: [on(true), on(false)].filter(l => l.length && Math.random() < 0.5).map(pick), seed: Math.floor(Math.random() * 10000) };
  }
  #join({ name, title, look, style, model, desk, resume, auto, plain, effort, place, home, sample }, dep, h = null, spot = null) {
    // 新人也可以在玩家指定的文件夹里干活（这台电脑上的）：ta 的对话就记在那个文件夹名下，在那里打开 Claude Code 能看到
    let own = '';
    if (!resume && !place && String(home ?? '').trim()) {
      own = path.resolve(String(home).trim());
      let ok = false; try { ok = fs.statSync(own).isDirectory(); } catch { /* 没有这个文件夹 */ }
      if (!ok) throw new Error(tt('没有这个文件夹：{own}', { own }));
    }
    const far = isFar(place && this.places?.get(place)); let past = {};
    if (resume) {
      if (!h) throw new Error(tt('找不到这段对话'));
      if (far ? !absOn(this.places.get(place), h.cwd) : !fs.existsSync(h.cwd)) throw new Error(tt('原来的文件夹不在了：{cwd}', { cwd: h.cwd }));
      const twin = this.takenBy(resume).length > 0;                              // 这段对话已经有员工了：再请一位就是另一条分支，各说各的，不接回原对话
      const left = !twin && this.newerCopy(resume);                              // 以前的员工走了，副本里还有没接回去的话：从副本接着，不从旧的原对话
      if (left) { this.owed = this.owed.filter(x => x !== left); past = { sessionId: left.sessionId, cwd: h.cwd, fork: false, origin: { ...left.origin, state: undefined }, from: h.title }; }
      else if (far) { const own = twin || !this.syncOn; past = { sessionId: resume, cwd: h.cwd, fork: own, from: h.title, ...(own ? { branch: true } : {}) }; }      // 别处的：直接在原对话里说，不在那边分副本、也不去改那边的记录
      else { const direct = ['codex', 'claude_code'].includes(dep.runtime) && !!this.syncs[dep.runtime] && this.mode !== 'mock', split = twin || (direct && !this.syncOn); past = { sessionId: resume, cwd: h.cwd, fork: !direct || split, from: h.title, ...(split ? { branch: true } : {}) }; }      // 直接在原对话里说，不分副本（见 #direct）；另一位已经在接着、或者关了“接回原对话”，就另开分支
    }
    plain = plain === true && !resume;                                           // 不取名：没有人设，就是一段普通的对话；先叫这一家的名字，有活了再跟着活改（#follow）
    const clean = (s, n) => String(s ?? '').replace(/[\r\n]+/g, ' ').trim().slice(0, n);
    if (!this.looks.includes(look)) { look = pick(this.looks); style = null; }
    const e = { id: `e${Date.now().toString(36)}${randomUUID().slice(0, 6)}`, name: plain ? this.#unique(dep.name) : clean(name, 14) ? this.#unique(clean(name, 14)) : h && nick(h.title) ? this.#unique(nick(h.title)) : this.freeName(), title: plain ? '' : clean(title, 12) || (resume ? '' : tt('员工')),
      role: 'staff', look, style: this.#style(look, style), department: dep.id, model: model ?? this.#model({ department: dep.id }).id, desk: this.#seat(desk),
      hiredAt: Date.now(), sessionId: null, tasksDone: 0, presence: 'here', auto: auto === true, ...(dep.efforts?.includes(effort) ? { effort } : {}), ...(plain ? { plain } : {}), ...FRESH(), ...past };
    if (place) e.place = place;
    if (own) e.cwd = own;
    if (sample === true) e.sample = true;                  // 新公司自带的示例员工：还没用过的话，换语言时名字职位跟着换
    if (spot) { if (spot.dir) e.cwd = spot.dir; else e.base = pathOf(this.places?.get(place)).join(spot.home, 'animal_office', e.id); }      // 在那边新招的：玩家指定的文件夹，或者家目录下 ta 自己的
    this.staff.set(e.id, e); this.#desksChanged();
    this.emit('message', { type: 'employee', employee: this.publicState(e), hired: true });
    if (resume) this.#recall(e);
    return e;
  }
  fire(id) {
    const e = this.#get(id);
    if (this.jobs.has(id)) throw new Error(tt('{name}还在忙，先让 ta 停下', { name: e.name }));
    if (this.#carries(e) && this.#sync(e)) this.owed.push({ name: e.name, department: e.department, sessionId: e.sessionId, from: e.from, origin: e.origin, place: e.place });      // 人走了，话还是要带回去
    this.staff.delete(id); this.fired.add(id); this.#save();      // 工作目录保留，不删员工写的东西
    this.emit('message', { type: 'fired', id });
  }
  setLook(id, look, style) { const e = this.#get(id); if (!this.looks.includes(look)) throw new Error(tt('没有这个形象')); e.look = look; e.style = this.#style(look, style); this.#save(); this.#changed(e); }
  /** 换个模型接着干，记忆还在；正在忙的话下一个任务起生效 */
  setModel(id, model) { const e = this.#get(id); if (!this.#listed(e.department, model)) throw new Error(tt('没有这个模型档次')); e.model = model; this.#save(); this.#changed(e); }
  /** 想多深（effort）：空的是默认；正在忙的话下一个任务起生效 */
  setEffort(id, effort) { const e = this.#get(id); if (effort && !this.departments.get(e.department)?.efforts?.includes(effort)) throw new Error(tt('没有这个深浅')); if (effort) e.effort = effort; else delete e.effort; this.#save(); this.#changed(e); }
  /** 老板看过交付的东西了：回到空闲。做出来的东西和过程都还在 */
  seen(id) { const e = this.staff.get(id); if (!e || this.jobs.has(id) || !['done', 'error'].includes(e.status)) return; Object.assign(e, { status: 'idle', kind: 'idle', label: '', file: '', body: '', output: '' }); this.#changed(e); }
  /** 自动：不再一件件请示，只有不好收回的事还问。干活途中也能切，正在等的一并放行 */
  setAuto(id, on) {
    const e = this.#get(id); e.auto = !!on; this.#save(); this.#changed(e);
    if (e.auto) for (const a of [...this.asks.values()]) if (a.who === id && !risky(a.tool, a.input, a.cwd, a.w)) a.resolve(true);
  }
  setPresence(id, value) {
    const e = this.#get(id);
    if (!['here', 'away'].includes(value)) throw new Error(tt('状态不对'));
    if (value === 'away' && this.jobs.has(id)) {                                 // 正在干活也能下班：离开楼里，在家接着干（远程工作；用户 2026-12-29）
      if (e.presence === 'here' && !e.desk && e.remote) return;
      if (e.desk) e.lastDesk = e.desk;
      Object.assign(e, { presence: 'here', desk: null, remote: true }); this.#save(); this.#desksChanged(); this.#changed(e); return;
    }
    if (e.presence === value) return;
    if (value === 'here') e.desk = this.#freeDesk(e);      // 没有空桌（或者自己选了远程办公）：以远程办公的身份回来，desk 空着
    e.presence = value;
    if (value === 'away') Object.assign(e, { status: 'idle', kind: 'idle', label: '', task: '', subs: [] });
    this.#save(); this.#changed(e);
  }

  // 没有天生的领导：谁在任务里真的带了人，谁就升为领导（以后一直是）
  #promote(e) {
    if (e.role === 'lead') return;
    e.role = 'lead'; this.#log(e, 'done', tt('升为领导'));
    this.#save(); this.#changed(e);
    // 不在这里搬桌子：哪张大桌在领导办公室里只有画面知道。画面看有没有空着的领导办公室，有才搬（用户 2026-12-28 定）
    this.emit('message', { type: 'promoted', id: e.id, name: e.name, moved: false });
  }

  // ---- 在别处上班的（远程电脑、WSL）：文件夹在那边，做好的东西拿回来一份放在屏幕上
  #place(e) { return e.place ? this.places?.get(e.place) ?? null : null; }
  #far(e) { return !!e.base || (!!e.place && (isFar(this.#place(e)) || !!e.cwd?.startsWith('/'))); }
  #cwd(e) { return e.cwd ?? e.base ?? path.join(this.workspace, e.id); }
  /** 从别处拿回来的东西放哪 */
  #store(e) { return path.join(this.workspace, e.id, '远程'); }
  /** 额度记在谁头上：那边登录的可能是另一个账号，分开记 */
  #purse(e) { return this.#far(e) ? `${e.department}@${e.place}` : e.department; }
  #world(e) { return this.#far(e) ? there(e.place, this.places?.home(e.place) || e.base?.split(/[\\/]animal_office[\\/]/)[0] || '', pathOf(this.#place(e))) : undefined; }
  /** 有新东西要拿：攒几秒一起去，每去一次都要重新登录 */
  /** sent：ta 明说要给老板看的（发文件给你），以前做的也拿 */
  #want(e, who, files, sent = false) {
    const f = e.fetching; if (!f) return; for (const x of files) { f.files.set(x, who); if (sent) (f.sent ??= new Set()).add(x); }
    if (f.files.size && !f.timer) f.timer = setTimeout(() => { f.timer = null; this.#bring(e, f); }, Math.max(3000, 15000 - (Date.now() - f.last)));
  }
  #bring(e, f, last = false) {
    clearTimeout(f.timer); f.timer = null; f.last = Date.now(); const files = [...f.files.keys()], who = new Map(f.files), dir = last && e.base ? e.base : ''; f.files.clear();
    if (!files.length && !dir) return f.busy;
    return f.busy = f.busy.then(async () => {
      try {
        const old = files.filter(x => f.sent?.has(x)), r = await this.places.fetch(e.place, files.filter(x => !f.sent?.has(x)), this.#store(e), { since: f.since, dir, have: f.have }), by = new Map();
        if (old.length) { const o = await this.places.fetch(e.place, old, this.#store(e), { since: 0, have: f.have }); r.got.push(...o.got); r.big.push(...o.big); for (const x of old) f.sent.delete(x); }
        for (const x of r.got) { if (works.skip(x.far) || !works.kindOf(x.far)) continue; const t = who.get(x.far) ?? e; by.set(t, [...(by.get(t) ?? []), works.make(x.file, f.task, { at: x.at, far: x.far })]); }
        for (const [t, l] of by) if (this.staff.get(e.id) === e) this.#made(t, l);
        for (const b of r.big) this.emit('message', { type: 'problem', text: tt('{1} 有 {2} MB，太大没有拿回来，在 {place} 的 {3}', { 1: pathOf(this.#place(e)).basename(b.far), 2: Math.round(b.size / 1e6), place: e.place, 3: pathOf(this.#place(e)).dirname(b.far) }) });
      } catch (x) { if (last) this.emit('message', { type: 'problem', text: tt('没能把{name}做的东西拿回来：{message}', { name: e.name, message: x.message }) }); }
    });
  }
  /** 谁在这一处上班：有人的时候不能从名单里去掉 */
  at(place) { return [...this.staff.values()].filter(e => e.place === place).map(e => e.name); }
  /** 这一处换了名字 */
  moved(old, now) { for (const e of this.staff.values()) if (e.place === old) { e.place = now; this.#changed(e); } for (const o of this.owed) if (o.place === old) o.place = now; for (const g of this.grants) if (g.place === old) g.place = now; this.#save(); this.#grantsChanged(); }

  // ---- 派活
  assign(id, prompt, by = '', queued = false, chat = false) {
    const e = this.#get(id);
    if (typeof prompt !== 'string' || !prompt.trim()) throw new Error(tt('任务是空的'));
    if (this.jobs.has(id)) throw new Error(tt('{name}还在忙', { name: e.name }));
    this.#wake(e);                                         // 下班的：远程唤醒，照常干活（用户 2026-12-29：下班只是画面上的事，对话一直开着）
    delete e.sample;                                       // 示例员工派过活就是正式员工了
    const dep = this.departments.get(e.department);
    const place = this.#place(e), far = this.#far(e);
    if (e.place && !place) throw new Error(tt('“{place}”不在名单里了，{name}没法上班：在人事页的“在哪里找对话”里加回来', { place: e.place, name: e.name }));
    const adapter = this.mode === 'mock' ? this.adapters.mock : (dep?.available || far) && this.adapters[dep.runtime];
    if (!adapter) throw new Error(dep?.missing ? tt('没有安装 {name}', { name: dep.name }) : tt('{1}还没接入', { 1: dep?.name ?? tt('这一家') }));
    const cwd = this.#cwd(e);
    if (far) e.fetching = { files: new Map(), have: e.fetching?.have ?? new Map(), since: Infinity, last: 0, timer: null, busy: Promise.resolve(), task: prompt.trim() };
    else if (!e.cwd) fs.mkdirSync(cwd, { recursive: true });
    else if (!fs.existsSync(cwd)) throw new Error(tt('原来的文件夹不在了：{cwd}', { cwd }));
    Object.assign(e, FRESH(), { log: e.log, works: e.works, began: Date.now(), shell: undefined, status: 'working', kind: 'think', label: by ? tt('{by}派来的活', { by }) : tt('接到任务'), task: prompt.trim(), by, chat: !!chat });
    if (e.plain && !e.nick) this.#call(e, nick(e.task));
    if (!queued) this.#log(e, 'task', (by ? tt('【{by}派来】', { by }) : '') + e.task);       // 排着的话说的时候已经记过了
    this.#changed(e);
    const token = randomUUID(), m = this.#model(e);
    if (this.#direct(e) && !e.branch) e.fork = false;                          // Codex 不分副本，直接接着原对话
    if (e.fork && e.sessionId && !e.branch) e.origin = { id: e.sessionId, tail: this.#sync(e)?.tail?.(e.sessionId, this.#root(e)) ?? null };      // 马上要分出副本：记下原对话说到哪里
    this.tokens.set(token, id);
    const told = e.renamed ? tt('（老板给你改了名字，现在叫{name}。）\n', { name: e.name }) : ''; delete e.renamed;
    const asName = e.from ? (e.retitle ? e.from : '') : e.name; if (e.retitle) { delete e.retitle; this.#save(); }      // 请回来的对话不改它的标题（只在要改回去时用当初的标题）
    const job = adapter.run({ prompt: told + (by ? tt('（同事{by}派来的活，请自己完成，做完直接汇报结果。）\n{task}', { by, task: e.task }) : e.task), name: asName, model: m.model ?? m.id, effort: e.effort ?? m.effort, web: !!e.auto || this.grants.some(g => g.type === 'web'), cwd, sessionId: e.sessionId, fork: !!e.fork, careful: !!e.cwd, auto: !!e.auto, ...(place ? { place, make: !!e.base } : {}), ...(!far && e.sessionId && !e.fork && this.#sync(e)?.running ? { busy: () => this.#sync(e).running(this.#root(e)) } : {}), persona: this.#persona(e, adapter.words),
      agent: this.agentUrl && { url: `${this.agentUrl}?t=${token}`, delegate: !by }, call: (method, params) => this.agent(token, method, params) }, ev => this.#onEvent(e, ev, cwd, token));
    if (e.status === 'working') this.jobs.set(id, job); else this.tokens.delete(token);
  }
  // 名字、职位这些只告诉在游戏里取了名字的员工。请回来的历史对话、没取名的，都不加人设；
  // 只有不说就不会用同事工具的那几家（hint），留一句怎么用。请示由系统转达，不靠这段话。
  // Claude Code 会把第一次的这段话一直沿用下去，所以只能写长期不变的，和某一次任务有关的写在任务里。
  #persona(e, w = { staff: 'mcp__office__staff', assign: 'mcp__office__assign', note: 'mcp__office__note', helper: tt('Agent 工具'), place: tt('做出来的文件放在当前目录。') }) {
    w = Object.fromEntries(Object.entries(w).map(([k, v]) => [k, typeof v === 'string' ? tt(v) : v]));      // 各家的 words 是模块里的常量（中文），这里按现在的语言翻
    if (e.plain && w.place) return w.place;                                     // 不说这句，Claude Code 有时会写进它自己的临时文件夹，被系统清理掉
    if (e.from || e.plain) return (!e.by && w.hint) || '';             // 请回来的对话不加人设；新人哪怕在指定的文件夹里干活也有
    const s = [tt('你是一家小公司的员工，名字叫{name}，职位是{title}。用简体中文简短汇报。', { name: e.name, title: e.title }), tt('文件都放在当前目录。'),
      tt('要看别的文件夹、上网或运行命令时，直接去做，系统会替你请示老板并等老板答复；如果没被同意，就停下来说明为什么需要，不要绕开。'),
      tt('一般的任务自己做完。老板要你把活分给别人，或者任务明显能拆成几块同时做时，才找人帮忙：先用 {staff} 看谁有空，用 {assign} 派给具体的同事，他们会在自己工位上做，做完把结果交给你，由你汇总；没有合适的同事或都在忙时，再用{helper}找临时帮手。任务开头写着是同事派来的，就自己完成，不再转派。老板让你给同事带话，用 {1}。', { staff: w.staff, assign: w.assign, helper: w.helper, 1: w.note ?? tt('note 工具') })];
    if (w.note) s.push(w.note);
    return s.join('');
  }
  /** 和员工说话时带的文件：复制进 ta 的“附件”文件夹（在公司的工作区里，看它不用请示），返回写进话里的一段。
   *  files：[{path}] 电脑上的文件，或者 [{name, data}] 粘贴的图片（base64）。一个文件最大 50 MB */
  attach(id, files) {
    const e = this.#get(id); if (!Array.isArray(files) || !files.length) return '';
    const far = this.#far(e), dir = path.join(this.workspace, e.id, '附件'); fs.mkdirSync(dir, { recursive: true });
    const free = n => { const { name, ext } = path.parse(n); let f = path.join(dir, n); for (let i = 2; fs.existsSync(f); i++) f = path.join(dir, `${name} (${i})${ext}`); return f; };
    const safe = n => String(n ?? '').replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_').replace(/^\.+/, '').slice(0, 120) || '文件';
    const got = [], bad = [];
    for (const f of files.slice(0, 20)) {
      try {
        if (f?.data) { const b = Buffer.from(String(f.data), 'base64'); if (b.length > 50e6) throw new Error('太大'); const to = free(safe(f.name)); fs.writeFileSync(to, b); got.push(to); continue; }
        const from = path.resolve(String(f?.path ?? '')), st = fs.statSync(from);
        if (!st.isFile()) throw new Error('不是文件'); if (st.size > 50e6) throw new Error('太大');
        const to = free(safe(path.basename(from))); fs.copyFileSync(from, to); got.push(to);
      } catch (x) { bad.push(tt('{1}（{2}）', { 1: path.basename(String(f?.path ?? f?.name ?? '?')), 2: x.message === '太大' ? tt('超过 50 MB') : tt('读不到') })); }
    }
    if (bad.length) this.emit('message', { type: 'problem', text: tt('没带上：{1}', { 1: bad.join(sep()) }) });
    const say = l => (l.length ? tt('\n\n附件（已经放在你能直接看的地方）：\n{1}', { 1: l.map(f => `- ${f}`).join('\n') }) : '');
    if (!far || !got.length) return say(got);
    return this.places.ready(e.place).then(async ({ home }) => {                  // ta 在别处：送过去
      const P = pathOf(this.#place(e)), to = P.join(home, 'animal_office', e.id, '附件'); await this.places.give(e.place, to, got.map(f => ({ name: path.basename(f), data: fs.readFileSync(f) })));
      return say(got.map(f => P.join(to, path.basename(f))));
    }, x => { throw new Error(tt('附件没能送到 {place}：{message}', { place: e.place, message: x.message })); });
  }
  /** 对正在忙的员工说话。在等答复：等于"不行，照这个做"；在忙：能插话就插话，不能就记下，做完手上的接着做 */
  async tell(id, text) {
    const e = this.#get(id), job = this.jobs.get(id); text = String(text ?? '').trim();
    if (!job) return this.assign(id, text); if (!text) throw new Error(tt('任务是空的'));
    const mine = [...this.asks.values()].filter(a => a.who === id), hears = (this.mode === 'mock' ? this.adapters.mock : this.adapters[this.departments.get(e.department)?.runtime])?.hears;
    this.#log(e, 'task', text); for (const a of mine) a.resolve(false, text);
    const now = (mine.length && hears) || await job.say?.(text);
    if (now) e.chat = false;                                                    // 老板也说了话：这一轮要老板看
    if (!now && this.jobs.get(id) === job) (e.next ??= []).push(text); else if (!now) return this.assign(id, text);
    this.#changed(e); this.emit('message', { type: 'problem', text: now ? tt('{name}听到了，会照你说的改', { name: e.name }) : tt('记下了，{name}做完手上的就接着做', { name: e.name }) });
  }
  /** 会议室群发给正在忙的人：不插话、不当成对请示的答复，记进“接下来”，做完手上的接着做（用户 2026-12-29） */
  later(id, text) {
    const e = this.#get(id); text = String(text ?? '').trim();
    if (!this.jobs.has(id)) return this.assign(id, text); if (!text) throw new Error(tt('任务是空的'));
    this.#log(e, 'task', text); (e.next ??= []).push(text); this.#changed(e);
  }
  #goOn(e) {
    if (!e.next?.length || this.closing) return;
    setTimeout(() => {                                                          // 等上一个进程收拾好
      if (!e.next?.length || this.closing || this.jobs.has(e.id) || this.staff.get(e.id) !== e) return;
      const t = e.next.join('\n'), chat = e.next.every(x => e.notes?.has(x)); e.next = []; e.notes?.clear();
      try { this.assign(e.id, t, '', true, chat); } catch (x) { this.#changed(e); this.emit('message', { type: 'problem', text: x.message }); }
    }, this.pause ?? 1500);
  }
  stop(id) { const j = this.jobs.get(id); if (!j) return; const e = this.staff.get(id); if (e) e.halted = true; j.stop(); }
  stopAll() { this.closing = true; for (const j of this.jobs.values()) j.stop(); }

  // ---- 把副本里新说的话接回原来的对话（各家的做法在 claude_sync.js、codex_sync.js）
  #root(e) { const p = this.#place(e); return p?.folder ? path.join(p.folder, 'projects') : undefined; }
  #sync(e) { return this.mode === 'mock' || this.#far(e) || (e.place && this.departments.get(e.department)?.runtime === 'codex') ? null : this.syncs[this.departments.get(e.department)?.runtime] ?? null; }
  #carries(e) { return !!(e.origin?.tail && e.sessionId && !e.fork && e.sessionId !== e.origin.id && e.origin.state !== 'split'); }
  #linkText(e) {
    // 面板上只说出了问题的情况；平常怎么接回原对话不解释（用户 2026-12-29：解释太多）
    const o = e.origin; if (e.branch || this.#far(e) || !o?.tail || e.fork) return '';
    if (o.state === 'split') return tt('原对话在别处也往下说了，两边各留一份');
    return { open: tt('原对话正开着，关掉它以后再接回去'), stuck: tt('没能接回原对话：{why}', { why: o.why }) }[o.state] ?? '';
  }
  setSync(on) { this.syncOn = !!on; this.#save(); this.emit('message', { type: 'sync', on: this.syncOn }); for (const e of this.staff.values()) if (e.origin) this.#changed(e); }
  /** 员工手里的副本和已经并回去的副本：历史列表里不用再列 */
  copies() { return new Set([...this.merged, ...this.owed.map(e => e.sessionId), ...[...this.staff.values()].filter(e => this.#carries(e) || (e.branch && !e.fork)).map(e => e.sessionId)]); }
  /** 走了的员工留下、还没接回这段对话的副本（里面的话比原对话新） */
  newerCopy(id) { return this.owed.find(x => x.origin?.id === id && x.sessionId && x.origin?.state !== 'split') ?? null; }
  /** 哪几位员工在接着这段以前的对话（还没开口的、在副本里说的、直接在原对话里说的都算；另开分支的不算） */
  takenBy(id) { return [...this.staff.values()].filter(e => e.cwd && !e.branch && (e.origin?.id === id || e.sessionId === id)).map(e => e.name); }
  /** 逐个接回去，返回要告诉老板的话。until：到点就不再开始新的 */
  async syncBack(until = Infinity) {
    while (this.syncing) await this.syncing;
    return this.syncing = this.#syncAll(until).finally(() => { this.syncing = null; });
  }
  async #syncAll(until) {
    const said = [], todo = this.syncOn ? [...[...this.staff.values()].filter(e => this.#carries(e) && !this.jobs.has(e.id)), ...this.owed] : [];
    for (const e of todo) { if (Date.now() > until) break; const line = await this.#syncOne(e); if (line) said.push(line); }
    return said;
  }
  async #syncOne(e) {
    const s = this.#sync(e), o = e.origin, from = e.sessionId; if (!s || !o) return '';
    let r; try { r = await s.merge({ from, into: o.id, tail: o.tail, ...(this.#root(e) ? { root: this.#root(e) } : {}), mine: o.mine ?? o.tail, name: e.name, backups: path.join(path.dirname(this.stateFile ?? this.workspace), 'sync_backup') }); } catch (x) { r = { state: 'failed', why: x.message }; }
    if (e.origin !== o || e.sessionId !== from) return '';
    (this.lastSync ??= new Map()).set(e.id, r);
    const line = this.#synced(e, r); if (['synced', 'same', 'behind'].includes(r.state) && this.staff.get(e.id) === e) await this.#adopt(e); this.#save(); this.#changed(e); return line;
  }
  // Claude 的对话只在原文件末尾添几行，又快又不留痕迹：每说完一轮就接回去，闲着时也隔一会儿看看原对话是不是在别处往下说了。
  // 两边不能真的同时写：VS Code 里开着的对话记在它自己的内存里，外面写进文件它也看不到，再说话就会分叉。所以原对话开着时照样等。
  // Codex 每接一次都要在原对话里留一行记录，所以还是退出时接。
  #visible(e) {
    if (this.#far(e)) { if (e.sessionId && !this.closing && !this.jobs.has(e.id)) this.places.visible(e.place, e.sessionId, !!e.cwd).catch(() => {}); return; }
    if (e.cwd && e.sessionId && this.#direct(e) && !this.jobs.has(e.id) && !this.closing) { const id = e.sessionId; (this.shown ??= new Set()).add(id); this.#sync(e)?.tidy?.(id, this.#root(e)).then(ok => { if (!ok) setTimeout(() => this.shown?.delete(id), 120000); }, () => {}); return; }      // 直接在原对话里说的：来源改回原来的；开着就过两分钟再看
    if ( e.cwd || !e.sessionId || this.jobs.has(e.id) || this.closing) return; try { this.#sync(e)?.visible?.(e.sessionId, this.#root(e)); (this.shown ??= new Set()).add(e.sessionId); } catch { /* 下一轮再试 */ } }
  // Codex 同一段对话只许一个程序写，别处开着会直接拒绝，不会悄悄分叉；所以请回来的 Codex 对话直接在原对话里接着说，
  // 在 Codex 里打开原对话就能看到全部。以前分出来的副本：等它的新内容接回去以后换回原对话，副本归档（Codex 里“已归档”能找到）
  #direct(e) { const rt = this.departments.get(e.department)?.runtime; return (['codex', 'claude_code'].includes(rt) && !!this.syncs[rt] && this.mode !== 'mock') || this.#far(e); }      // 拿名册副本测试时（OFFICE_NOSYNC）还是分副本，不去写真的对话      // Claude 本地也直接说（2026-12-28 用户定的，和远程一样）
  async #adopt(e) {
    const o = e.origin; if (!o || !this.#direct(e) || this.jobs.has(e.id)) return;
    const copy = e.sessionId; Object.assign(e, { sessionId: o.id, fork: false }); delete e.origin;
    if (copy && copy !== o.id) { try { await this.#sync(e)?.archive?.(copy); } catch { /* 归档不了也不要紧，以后不用它了 */ } this.merged = [...this.merged, copy].slice(-300); }
    this.#save(); this.#changed(e);
  }
  #often(e) { return this.departments.get(e.department)?.runtime === 'claude_code'; }
  async syncSoon(e, now = Date.now()) {
    if (!this.syncOn || !this.#often(e) || !this.#carries(e) || this.jobs.has(e.id) || this.closing) return;
    while (this.syncing) await this.syncing;
    if (!this.#carries(e) || this.jobs.has(e.id) || this.closing) return;
    (this.tried ??= new Map()).set(e.id, now);
    const line = await (this.syncing = this.#syncOne(e).finally(() => { this.syncing = null; }));
    if (line && this.quiet?.get(e.id) !== line) this.emit('message', { type: 'news', lines: [line] });     // 接上了不用每次都说，面板上写着
  }
  /** 老板在面板上点“同步原对话”：请回来的员工闲着时，两边对齐一次。
   *  还没开口的：原对话那边有新的，重新读一遍记录和做过的东西，下次开口就从最新的地方接着。
   *  说过话的：副本里新的接回原对话；只有原对话往下说了，就换成从最新的地方接着；两边都说了，各留一份（和平时一样） */
  async resync(id) {
    const e = this.#get(id);
    if (!e.from || !e.sessionId) throw new Error(tt('{name}不是请回来的对话，没有可以同步的', { name: e.name }));
    if (e.branch) throw new Error(tt('{name}是另开的一条分支，不和原对话同步', { name: e.name }));
    if (this.jobs.has(id)) throw new Error(tt('{name}在忙，做完再同步', { name: e.name }));
    const title = `“${String(e.from ?? '').slice(0, 24)}”`;
    let line = '';
    if (this.#carries(e) && this.#sync(e)) {
      while (this.syncing) await this.syncing;
      line = await (this.syncing = this.#syncOne(e).finally(() => { this.syncing = null; }));
      if (this.jobs.has(id)) return '';
    } else if (e.origin?.state === 'split') return tt('{title}两边都往下说过，已经各留一份，没法再对齐', { title });
    const fresh = !this.#carries(e);                                          // 现在用的就是原对话（还没开口，或者刚换成从最新的地方接着）
    if (fresh) { e.log = []; await this.#recall(e); this.emit('message', this.detail(e.id)); }
    this.#save(); this.#changed(e);
    const r = this.lastSync?.get(e.id); this.lastSync?.delete(e.id);
    if (r?.state === 'open') return tt('{title}正被占着，这次没有接{1}', { title, 1: this.departments.get(e.department)?.runtime === 'codex' ? tt('：Codex 桌面版看过的对话会一直挂着，关掉窗口不够，要从右下角托盘里退出 ChatGPT') : tt('：先在那边关掉它') });
    if (r && !['synced', 'same', 'behind', 'gone'].includes(r.state)) return line || tt('{title}没能同步：{1}', { title, 1: r.why ?? r.state });
    return line || (fresh ? tt('{name}重新读了一遍{title}，下次从最新的地方接着做', { name: e.name, title }) : tt('{title}两边一样，不用同步', { title }));
  }
  /** 闲着的员工：看看原对话有没有在别处往下说（有就下次接着最新的做），副本里有没接回去的就接回去 */
  async syncIdle(now = Date.now()) {
    this.tried ??= new Map();
    for (const e of [...this.staff.values()]) {
      if (!this.#far(e) && !this.shown?.has(e.sessionId)) this.#visible(e);                      // 开门后先把以前的也改一遍
      if (e.presence !== 'here') continue;
      if (e.origin?.state === 'open' && now - (this.tried.get(e.id) ?? 0) < 120000) continue;      // 原对话开着：问一次要起一个 Claude Code，隔久一点
      await this.syncSoon(e, now);
    }
  }
  #synced(e, r) {
    const o = e.origin, was = `${o.state}${o.why ?? ''}`, title = `“${String(e.from ?? '').slice(0, 24)}”`, over = () => { this.merged = [...this.merged, e.sessionId].slice(-300); this.owed = this.owed.filter(x => x !== e); };
    delete o.why;
    switch (r.state) {
      case 'synced': Object.assign(o, { state: 'synced', tail: r.tail, count: r.count, ...(r.mine ? { mine: r.mine } : {}) }); if (this.owed.includes(e)) over(); { const s = tt('{name}的 {count} 轮新对话接回了{title}', { name: e.name, count: r.count, title }); (this.quiet ??= new Map()).set(e.id, s); return s; }      // quiet：平时接上了不用说（面板上写着），老板点同步时才说
      case 'same': if (this.owed.includes(e)) over(); return '';
      case 'gone': if (this.owed.includes(e)) over(); else delete e.origin; return '';
      case 'behind':                                                           // 只有原对话往下说了：下次从最新的地方重新分一份
        if (this.jobs.has(e.id)) return '';
        over(); Object.assign(e, { sessionId: o.id, fork: !this.#direct(e) }); if (!this.#direct(e)) delete e.origin; return this.staff.get(e.id) === e ? tt('{title}在别处有了新内容，{name}下次会接着最新的做', { title, name: e.name }) : '';
      case 'changed': o.state = 'split'; this.owed = this.owed.filter(x => x !== e); return tt('{title}在别处也往下说了，没有动它；{name}做的留在副本里', { title, name: e.name });
      case 'open': o.state = 'open'; return was.startsWith('open') ? '' : tt('{title}正开着，先没有动它；{1}', { title, 1: this.#often(e) ? tt('关掉以后会自己接上') : tt('关掉以后，下次退出或启动时再接') });
      default: Object.assign(o, { state: 'stuck', why: r.why ?? tt('没能确认原对话是不是正开着') }); return was === `stuck${o.why}` ? '' : tt('{title}没能接回去：{why}', { title, why: o.why });
    }
  }
  /** 下班关门：先让大家停下，再把话带回去 */
  async goodbye(ms = 40000) {
    const until = Date.now() + ms; this.stopAll();
    for (let i = 0; i < 50 && this.jobs.size; i++) await new Promise(r => setTimeout(r, 100));
    this.news = await this.syncBack(until); this.#save(); return this.news;
  }
  /** 上次关门时的结果，只说一次 */
  takeNews() { const n = this.news; if (n.length) { this.news = []; this.#save(); } return n; }
  // ---- 工作统计（游戏设置里的“统计”页）：老板今天说了几句、跟几位员工说过话、员工面板开着多久。按本地日期记，不记说了什么
  #day() { const t = this.clock(); return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`; }
  #today() { return (this.stats[this.#day()] ??= { messages: 0, sessions: [], seconds: 0 }); }
  /** 老板对 id 说了一句（游戏里单独说、会议室群发每位一句、手机上说的都从 server.js 的 assign 进来；员工之间派活、临时帮手、自动“接下来”不走这里） */
  countTalk(id) {
    const e = this.staff.get(id); if (e) e.talkedAt = Date.now();                // 老板最后一次跟 ta 说话：位置不够时先让最久没说话的下班（用户 2026-12-29）
    if (!this.statsOn || !this.staff.has(id) || this.departments.get(e.department)?.runtime === 'mock') return;      // “模拟”员工的对话不算进工作统计
    const d = this.#today(); d.messages = (d.messages ?? 0) + 1; d.sessions ??= []; if (!d.sessions.includes(id)) d.sessions.push(id); this.#save();
  }
  /** 游戏每分钟报一次员工面板开着的秒数（一次最多算 15 分钟，免得报错的数一下加很多） */
  addWork(sec) {
    const s = Math.round(Number(sec)); if (!this.statsOn || !(s > 0)) return;
    const d = this.#today(); d.seconds = (d.seconds ?? 0) + Math.min(s, 900); this.#save();
  }
  statsData() { return { on: this.statsOn, today: this.#day(), days: this.stats }; }

  // ---- 员工发来的请求（token 只代表这一次任务；这里没有任何能批准自己的办法）
  async agent(token, method, params = {}) {
    const id = this.tokens.get(token); if (!id) throw new Error(tt('这次任务已经结束'));
    const e = this.#get(id);
    if (method === 'permission') return JSON.stringify(await this.#ask(e, token, params));
    if (!['staff', 'assign', 'note'].includes(method)) throw new Error(tt('不支持的请求'));
    if (method === 'note') return this.#note(e, params);
    if (method === 'assign' && e.by) throw new Error(tt('这是同事派给你的活，请自己完成'));       // 不层层转派
    if (method === 'staff') return [...this.staff.values()].filter(s => s !== e).map(s => tt('{name}｜{title}｜{1}｜{model}｜{2}', { name: s.name, title: s.title, 1: this.departments.get(s.department)?.name ?? '', model: s.model, 2: s.presence !== 'here' ? tt('下班了（找 ta 会叫醒，在家干活）') : this.jobs.has(s.id) ? tt('在忙：{1}', { 1: s.task.slice(0, 40) }) : tt('有空') })).join('\n') || tt('公司里没有别的同事。');
    return this.#delegate(e, token, params.jobs);
  }
  /** 同事做好的东西在哪：不在同一台电脑上的，说清楚看不到 */
  #whereabouts(a, b, cwd) { return (a.place ?? '') === (b.place ?? '') || (!this.#far(a) && !this.#far(b)) ? tt('文件在 {cwd}（你可以直接看，老板也看得到，不用复制）', { cwd }) : tt('文件在{1}的 {cwd}（你在另一台电脑上，直接打不开；老板看得到）', { 1: this.#far(b) ? tt(' {place} 那台电脑', { place: b.place }) : tt('老板的电脑'), cwd }); }
  /** 给同事带一句话：在忙就记下，做完手上的接着看；有空就马上开始。不等回复 */
  #note(from, { name, text }) {
    const called = String(name ?? '').trim(), others = [...this.staff.values()].filter(s => s !== from), s = others.find(s => s.name === called) ?? others.find(s => s.aka?.includes(called));
    text = String(text ?? '').trim(); if (!text) throw new Error(tt('话是空的'));
    if (!s) return tt('没有叫“{called}”的同事。在公司的有：{1}', { called, 1: others.map(x => x.name).join(sep()) || tt('没有别人') });
    this.#wake(s);                                         // 下班的同事：远程唤醒，照样带得到
    const said = tt('（同事{name}替老板带话）\n{text}', { name: from.name, text });
    this.emit('message', { type: 'problem', text: tt('{name}给{name2}带了话', { name: from.name, name2: s.name }) });
    if (this.jobs.has(s.id)) { (s.next ??= []).push(said); (s.notes ??= new Set()).add(said); this.#changed(s); return tt('{name}正在忙，话记下了，ta 做完手上的就会看到。', { name: s.name }); }
    this.assign(s.id, said, '', false, true); return tt('{name}收到了，正在看。', { name: s.name });
  }
  async #delegate(lead, token, jobs) {
    if (!Array.isArray(jobs) || !jobs.length) throw new Error(tt('没有写派给谁'));
    const one = async j => {
      const called = String(j?.name ?? '').trim(), others = [...this.staff.values()].filter(s => s !== lead), s = others.find(s => s.name === called) ?? others.find(s => s.aka?.includes(called));
      if (!s) return tt('【{called}】没有这个同事。', { called });
      const sub = { id: `c:${randomUUID()}`, colleague: s.id, title: tt('{name}：{1}', { name: s.name, 1: String(j.task ?? '').slice(0, 40) }), status: 'working', log: [] };
      try {
        const done = new Promise(r => this.waiters.set(s.id, r));
        this.assign(s.id, j.task, lead.name);
        lead.subs.push(sub); this.#promote(lead); this.#changed(lead);
        const r = await done;
        if (this.tokens.has(token)) this.#made(lead, r.works.map(w => ({ ...w, task: lead.task, by: s.name })), s);
        return tt('【{called}】{1}。{2}\n{text}', { called, 1: r.ok ? tt('做完了') : tt('没做成'), 2: this.#whereabouts(lead, s, r.cwd), text: r.text });
      } catch (x) { this.waiters.delete(s.id); return tt('【{called}】没接活：{message}', { called, message: x.message }); }
      finally { sub.status = 'done'; this.#changed(lead); }
    };
    return (await Promise.all(jobs.slice(0, 12).map(one))).join('\n\n');
  }

  // ---- 举手与批准
  #askState(a) { const { resolve, tool, input, cwd, token, grant, w, ...rest } = a; const grave = risky(tool, input, cwd, w); return { ...rest, always: grant ? tt('以后都允许：{1}', { 1: alwaysText(grant, grave) }) : '', auto: !grave }; }
  #grantList() { return this.grants.map(grantText); }
  /** 不用问就能看的地方：公司的工作区；在别处就是那边 ta 自己的那一片 */
  #yard(e) { if (!this.#far(e)) return this.workspace; const h = this.#world(e).home; return h && pathOf(this.#place(e)).join(h, 'animal_office'); }
  #ask(e, token, { tool_name: tool, input = {}, tool_use_id: toolUseId }) {
    const cwd = this.#cwd(e), w = withShell(this.#world(e), e.shell), yes = { behavior: 'allow', updatedInput: input };      // at：ta 的 shell 上一条命令 cd 到了哪，rm 相对路径从那里算
    if (allowed(this.grants, this.#yard(e), tool, input, cwd, w) || (e.auto && !risky(tool, input, cwd, w))) return yes;
    const boss = e.from || e.plain ? tt('用户') : tt('老板');
    return new Promise(done => {
      const a = { id: randomUUID(), who: e.id, name: e.name, at: Date.now(), tool, input, cwd, w, token, toolUseId, ...describe(tool, input, cwd, w) };
      a.detail = a.detail.slice(0, 4000);
      a.resolve = (ok, say = '') => { this.asks.delete(a.id); this.#log(e, 'answer', tt('{title}：{1}', { title: a.title, 1: ok ? tt('老板同意了') : say ? tt('老板说换个做法') : tt('老板没有同意') })); this.emit('message', { type: 'ask_done', id: a.id }); this.#refresh(e);
        done(ok ? yes : { behavior: 'deny', message: say ? tt('{boss}没有同意这一步，并且说：“{say}”。照这个意思继续。', { boss, say }) : tt('{boss}没有同意。不要换别的办法绕过；说明为什么需要，或者先做不需要它的部分。', { boss }) }); };
      this.asks.set(a.id, a); this.#log(e, 'waiting', a.title, a.detail);
      this.emit('message', { type: 'ask', ask: this.#askState(a) }); this.#refresh(e);
    });
  }
  answer(id, how) {
    const a = this.asks.get(id); if (!a) return;           // 已经处理过
    if (!['once', 'always', 'auto', 'no'].includes(how)) throw new Error(tt('答复不对'));
    if (how === 'always') { if (!a.grant) throw new Error(tt('这件事只能一次一次批准')); this.grants.push(a.grant); this.#save(); this.#grantsChanged(); }
    if (how === 'auto') return this.setAuto(a.who, true);
    a.resolve(how !== 'no');
    if (how === 'always') for (const b of [...this.asks.values()]) { const x = this.staff.get(b.who); if (x && allowed(this.grants, this.#yard(x), b.tool, b.input, b.cwd, b.w)) b.resolve(true); }
  }
  revoke(text) { this.grants = this.grants.filter(g => grantText(g) !== text); this.#save(); this.#grantsChanged(); }
  #grantsChanged() { this.emit('message', { type: 'grants', grants: this.#grantList() }); }
  #refresh(e) { this.#changed(e); for (const s of e.subs) if (!s.colleague) this.#subChanged(e, s); }

  #onEvent(e, ev, cwd, token) {
    const s = ev.parent ? e.subs.find(s => s.id === ev.parent) : null, t = s ?? e;      // t：这件事是谁做的
    if (ev.parent && !s) return;
    switch (ev.type) {
      case 'session':
        e.sessionId = ev.sessionId === 'mock' ? null : ev.sessionId; e.modelId = ev.model;
        if (e.fork && e.origin && ev.tail) Object.assign(e.origin, { tail: ev.tail, mine: ev.mine });
        if (e.origin && (!e.origin.tail || !e.sessionId)) delete e.origin;
        if (e.origin && e.origin.state !== 'split') delete e.origin.state;       // 又有新话要带回去了
        e.fork = false; this.#save(); break;
      case 'arrived': if (e.fetching) Object.assign(e.fetching, { since: ev.at, home: ev.home }); return;                                  // 到了那边：记下那边的时间，之后动过的文件才算 ta 做的
      case 'forked': Object.assign(e, { fork: true, branch: true }); this.emit('message', { type: 'problem', text: tt('原对话正在{1}开着，{name}先另开一条分支做，不打乱它', { 1: this.#far(e) ? tt(' {place} 上', { place: e.place }) : tt('别处（VS Code、终端或桌面版）'), name: e.name }) }); break;
      case 'budget': this.setBudget(this.#purse(e), ev); return;
      case 'live': Object.assign(t, { kind: ev.kind, label: ev.label, file: ev.file, body: String(ev.body ?? '').slice(0, 60000), output: '' }); break;
      case 'activity':
        this.#log(t, ev.kind, ev.label, ev.detail);
        // "在想"不清掉刚写完的内容，屏幕继续留着
        Object.assign(t, { kind: ev.kind, label: ev.label, file: ev.file });
        if (ev.kind === 'bg') t.body = ev.detail ?? '';                      // 在等哪几件后台的事，屏幕上列出来
        if (ev.tool) { t.output = ''; if (!['draw', 'code', 'write'].includes(ev.kind)) t.body = ''; t.lastTool = ev.toolId; }
        if (['draw', 'code', 'write'].includes(ev.kind) && ev.file) t.pending = { id: ev.toolId, file: (this.#far(e) ? pathOf(this.#place(e)) : path).resolve(cwd, ev.file) };
        else if (ev.kind === 'run') t.pending = { id: ev.toolId, command: String(ev.detail ?? ''), at: Date.now() };
        if (ev.tool === 'SendUserFile' && this.#far(e)) { let l = []; try { l = [JSON.parse(ev.detail).files ?? []].flat(); } catch { /* 看不懂就算了 */ } this.#want(e, t, l.filter(f => typeof f === 'string').map(f => pathOf(this.#place(e)).resolve(cwd, f)), true); }      // 在那边“发文件给你”：拿回来
        break;
      case 'output': if (ev.toolId !== t.lastTool) return; t.output = ev.text; break;                  // 命令还在跑，输出先显示
      case 'text': this.#log(t, 'text', ev.text); t.say = String(ev.text).slice(0, 400); if (s) s.result = ev.text; break;      // 边干边说的话，想事情时放在屏幕上
      case 'tool_result': {
        this.#log(t, ev.ok ? 'result' : 'fail', ev.text);                // 工具的结果和出错都算过程，平时折起来
        if (ev.toolId === t.lastTool) t.output = ev.text;
        if (t.pending?.id === ev.toolId) {
          const p = t.pending; delete t.pending;
          if (t === e && p.command !== undefined) { const w = this.#world(e), reset = /Shell cwd was reset to (.+)$/m.exec(ev.text ?? ''); e.shell = reset ? reset[1].trim() : where(p.command, e.shell || cwd, w) ?? undefined; }      // 记下 shell 停在哪（Claude Code 的 Bash 会记住 cd）
          // 真正写成功了才算成果；命令弄出来的图和文件也算
          if (this.#far(e)) this.#want(e, t, p.file ? (ev.ok ? [p.file] : []) : works.named(p.command, ev.text, cwd, e.fetching?.home || this.places?.home(e.place) || '', pathOf(this.#place(e))));
          else if (p.file) { if (ev.ok) this.#made(t, [works.make(p.file, t.task)]); }
          else this.#made(t, [...works.made(`${p.command}\n${ev.text}`, works.basesOf(p.command, cwd), p.at), ...this.#fresh(e, cwd, p.at)].map(f => works.make(f, t.task)));
        }
        const sub = !ev.later && e.subs.find(x => x.id === ev.toolId); if (sub) this.#subDone(e, sub, ev.ok);
        break;
      }
      case 'subagent_start':
        const look = pick(this.looks);
        e.subs.push({ id: ev.subId, name: this.freeName(), look, style: this.#style(look), title: ev.title, agentType: ev.agentType, model: ev.model || e.model, ...FRESH(), subs: undefined, by: e.name, status: 'working', kind: 'think', label: tt('接到任务'), task: ev.title });
        this.#promote(e); this.#log(e.subs.at(-1), 'task', ev.task || ev.title); this.#subChanged(e, e.subs.at(-1)); break;
      case 'subagent_end': { const x = e.subs.find(x => x.id === ev.subId); if (x) this.#subDone(e, x, true); break; }
      case 'finished': {
        const job = this.jobs.get(e.id), halted = e.halted; delete e.halted;
        if (halted) { const left = job?.left?.() ?? []; if (left.length) e.next = [...left, ...(e.next ?? []).filter(t => !left.includes(t))]; }      // 停下时模型还没看到的话：放回“接下来”，下次说话时一起带上
        this.jobs.delete(e.id); this.tokens.delete(token);
        for (const a of [...this.asks.values()]) if (a.token === token) a.resolve(false);
        for (const x of e.subs) { if (x.colleague && x.status === 'working' && !ev.ok) this.stop(x.colleague); if (!x.colleague) this.#subDone(e, x, ev.ok); x.status = 'done'; }
        if (!ev.ok && this.#far(e) && /not logged in|\/login|invalid api key|authenticat/i.test(ev.text ?? '')) ev.text = tt('{place} 上的 Claude Code 还没登录：在那台电脑上运行一次 claude，登录好以后再派活。\n\n{text}', { place: e.place, text: ev.text });
        if (!ev.ok && !this.#far(e) && this.departments.get(e.department)?.login) ev.text = `${this.departments.get(e.department).login}\n\n${ev.text}`;
        if (!ev.ok && /usage limit|rate.?limit|limit reached|hit your|额度/i.test(ev.text ?? '') && !this.budgets[this.#purse(e)]?.out) {      // 额度用完：没等到额度消息也记下来
          const t = /\b(1[6-9]\d{8})\b/.exec(ev.text ?? ''); this.setBudget(this.#purse(e), { out: true, until: t ? Number(t[1]) * 1000 : null });
        }
        Object.assign(e, { status: ev.ok ? 'done' : 'error', kind: ev.ok ? 'done' : 'error', label: ev.ok ? tt('交付了') : tt('出错了'), result: ev.text });
        if (ev.ok) e.tasksDone++;
        if (ev.ok && e.chat) { const at = e.began; setTimeout(() => { if (this.staff.get(e.id) === e && e.began === at) this.seen(e.id); }, this.chatIdle ?? 15000).unref?.(); }      // 只是回同事的话：交付挂一会儿就回到空闲（用户 2026-12-28）
        { const known = new Set(e.works.map(w => w.file)); this.#made(e, this.#fresh(e, cwd, e.began).filter(f => !known.has(f)).map(f => works.make(f, e.task)), e); }
        this.#log(e, e.kind, ev.text); if (ev.denied?.length) this.#log(e, 'error', tt('没有得到许可：{1}', { 1: ev.denied.join(sep()) }));
        this.#save();
        setTimeout(() => { this.syncSoon(e); this.#visible(e); }, 500);          // 说完一轮：接回原对话；自己的对话让 VS Code 看得见
        { const w = this.waiters.get(e.id), task = e.task, tell = () => w?.({ ok: ev.ok, text: ev.text, cwd, works: e.works.filter(w => w.task === task) }); this.waiters.delete(e.id);
          if (this.#far(e) && e.fetching?.since < Infinity) Promise.resolve(this.#bring(e, e.fetching, true)).then(tell); else tell(); }
        this.#follow(e);
        if (!halted) this.#goOn(e);                                              // 老板叫停的：排着的话先不做，等老板再开口
        break;
      }
    }
    if (s) this.#subChanged(e, s); else this.#changed(e);
  }
  /** 额度：新消息里没有的数字，留着以前的（不然一报错左上角就没了）；用完了记下几点恢复 */
  setBudget(department, b) {
    const o = this.budgets[department] ?? {};
    this.budgets[department] = { fiveHour: b.fiveHour ?? o.fiveHour ?? null, sevenDay: b.sevenDay ?? o.sevenDay ?? null, out: !!b.out, until: b.out ? b.until ?? o.until ?? null : null, at: Date.now() };
    this.emit('message', { type: 'budgets', budgets: this.budgets }); this.#save();
  }
  /** 自己的文件夹里新出现的文件（在别人的项目里干活时不整个扫） */
  #fresh(e, cwd, since) { return e.cwd || this.#far(e) ? [] : works.scan(cwd, { from: since - 100, deep: 3, keep: f => !!works.kindOf(f) }).map(w => w.file); }
  #subDone(e, s, ok) { if (s.status === 'done') return; Object.assign(s, { status: 'done', kind: ok ? 'done' : 'error', label: ok ? tt('交付了') : tt('出错了') }); this.#subChanged(e, s); }
  #subChanged(e, s) { if (this.staff.get(e.id) === e) this.emit('message', { type: 'helper', helper: this.#subState(e, s) }); }
  #log(e, kind, label, detail = '') {
    e.log.push({ t: Date.now(), kind, label: String(label ?? ''), detail: String(detail ?? '').slice(0, 6000) });
    const old = e.log[e.log.length - 1 - FULL]; if (old && !TALK.has(old.kind)) { old.detail = ''; old.label = old.label.slice(0, 200); }      // 早的过程只留个名字，省内存
    if (e.log.length > 3000) e.log.shift();
  }
  #changed(e) { if (this.staff.get(e.id) === e) this.emit('message', { type: 'employee', employee: this.publicState(e) }); }
  #save() {
    if (!this.stateFile) return;
    const o = { _format: FORMAT, ...this.extra, _fired: [...this.fired], _grants: this.grants, _desks: [...this.desks.values()], _plan: this.plan, _layout: this.layout, ...(this.rooms ? { _rooms: this.rooms } : {}), ...(Object.keys(this.scenes).length ? { _scenes: this.scenes } : {}),
      ...(this.syncOn ? {} : { _sync: false }), ...Object.fromEntries([['_owed', this.owed], ['_merged', this.merged], ['_news', this.news]].filter(([, l]) => l.length)), ...(Object.keys(this.budgets).length ? { _budgets: this.budgets } : {}), ...(Object.keys(this.stats).length ? { _stats: this.stats } : {}) };
    for (const e of this.staff.values()) o[e.id] = { ...this.#more.get(e.id), ...Object.fromEntries(KEEP.filter(k => e[k] !== undefined).map(k => [k, e[k]])) };
    fs.writeFileSync(`${this.stateFile}.tmp`, JSON.stringify(o, null, 1)); fs.renameSync(`${this.stateFile}.tmp`, this.stateFile);
  }
}
