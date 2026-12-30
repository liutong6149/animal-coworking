// 对话都在哪：除了默认的位置，玩家还可以加
// - 远程电脑（ssh）、这台电脑里的 WSL：看记录、请来上班，ta 就在那边干活（怎么连见 far.js）
// - 这台电脑上另一个存对话的文件夹（换过位置的、旧电脑拷来的），Claude Code 或 Codex 的都行
// 看对话是只读的：那边只运行 ls/stat/head/tail 和 claude agents，不写文件。对话只取头尾两段（有的上百 MB），没变过的不再取。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createHash } from 'node:crypto';
import * as history from './history.js';
import * as codex from './codex_history.js';
import * as openCode from './opencode_history.js';
import { running } from './claude_sync.js';
import { ID, describe, lines, replay } from './history.js';
import { AGENTS, CLAUDE, CODEX as FIND_CODEX, GEMINI as FIND_GEMINI, OPENCODE as FIND_OPENCODE, DIR, MARK, absOn, detect as detectOs, distros, folder, isFar, isWin, known, okHost, parse as parseFar, pathOf, put, q, run as there } from './far.js';
import * as win from './far_win.js';
import { tt } from './lang.js';

const HEAD = 128 * 1024, TAIL = 256 * 1024, MAX = 60, FRESH = 60e3, ONE = 20e6, ALL = 60e6;
/** 员工在那边自己的文件夹都放在这里（家目录下） */
export const YARD = 'animal_office';
// 路径都从 ./ 开始：Linux 上文件夹名以 - 开头，直接给命令会被当成选项
const okFile = f => /^\.\/[\w.+ -]+\/[0-9a-f-]{36}\.jsonl$/.test(f) && ID.test(path.posix.basename(f, '.jsonl'));
const dirAt = d => { try { return fs.statSync(d).isDirectory(); } catch { return false; } };
const norm = d => { const r = path.resolve(d); return process.platform === 'win32' ? r.toLowerCase() : r; };
const CODEX = process.env.CODEX_HOME ?? path.join(os.homedir(), '.codex');

/** 玩家选的文件夹是哪一家的：选到上一层、下一层也认得 */
export function detect(dir) {
  const d = path.resolve(String(dir ?? '')), up = path.dirname(d);
  for (const [kind, sub, dot] of [['claude', 'projects', '.claude'], ['codex', 'sessions', '.codex']])
    for (const x of [d, path.join(d, dot), ...(path.basename(d) === sub ? [up] : [])]) if (dirAt(path.join(x, sub))) return { kind, folder: x };
  return null;
}
export function parse(m) {
  if (!m?.folder) return parseFar(m);
  const text = String(m.folder).trim(); if (!path.isAbsolute(text) || !dirAt(text)) throw new Error(tt('没有这个文件夹'));
  const got = detect(text); if (!got) throw new Error(tt('这里面没有找到对话：要选 .claude 或 .codex 那个文件夹（里面有 projects 或 sessions）'));
  if (norm(got.folder) === norm(got.kind === 'claude' ? path.dirname(history.ROOT) : CODEX)) throw new Error(tt('这就是默认的位置，已经在看了'));
  return { name: String(m.name ?? '').trim().replace(/\s+/g, ' ').slice(0, 24) || (/^\.(claude|codex)$/.test(path.basename(got.folder)) ? path.basename(path.dirname(got.folder)) || got.folder : path.basename(got.folder)), ...got };
}

const LIST = to => `export LC_ALL=C; ${DIR(to)}
echo; echo '${MARK}'
echo "$HOME"; echo "$d"
[ -n "$d" ] && cd "$d/projects" 2>/dev/null || exit 0
for f in ./*/*.jsonl; do [ -f "$f" ] || continue; s=$(stat -c '%s %Y' "$f" 2>/dev/null || stat -f '%z %m' "$f" 2>/dev/null) && echo "$s $f"; done
echo '--open--'
${CLAUDE}
[ -n "$c" ] && ${AGENTS}
exit 0
`;
// 每段对话先报两个数（头多少字节、尾多少字节）再原样送过来，边写边读也不会错位
const PIECES = (to, files, head, tail, seen = 0) => `export LC_ALL=C; ${DIR(to)}
echo; echo '${MARK}'
cd "$d/projects" 2>/dev/null || exit 0
IFS=
while read -r p; do for f in $p; do
  s=$(wc -c < "$f" 2>/dev/null) || continue
  s=$((s))${seen > 0 ? `; [ "$s" = ${Math.floor(seen)} ] && { echo "SAME $f"; continue; }` : ''}
  if [ "$s" -le ${head + tail} ]; then h=$s; t=0; else h=${head}; t=${tail}; fi
  echo "F $h $t $s $f"
  head -c "$h" "$f" </dev/null; [ "$t" -gt 0 ] && tail -c "$t" "$f" </dev/null
  echo
  ${files.length === 1 ? 'break' : ':'}
done; done <<'OFFICE_END'
${files.join('\n')}
OFFICE_END
exit 0
`;
// 把做好的文件拿回来：since 以后动过的、不太大的、上次没拿过的（have：大小 时间 路径）。dir：ta 自己的文件夹，没提到名字的也找一找
const FETCH = (files, { since, dir, have }) => `export LC_ALL=C; echo; echo '${MARK}'
n=0
one() {
  [ -f "$1" ] || return; s=$(stat -c '%s %Y' "$1" 2>/dev/null || stat -f '%z %m' "$1" 2>/dev/null) || return
  z=\${s% *}; m=\${s#* }; [ "$m" -ge ${Math.floor(since)} ] && [ "$z" -gt 0 ] || return
  case "$had" in *"|$z $m $1|"*) return;; esac
  [ "$z" -gt ${ONE} ] && { echo "B $z 0 $m $1"; return; }
  n=$((n+z)); [ "$n" -gt ${ALL} ] && return
  had="$had|$z $m $1|"; echo "F $z 0 $m $1"; head -c "$z" "$1" </dev/null; echo
}
had=${q(have.map(h => `|${h}|`).join(''))}
while IFS= read -r f; do [ -n "$f" ] && one "$f"; done <<'OFFICE_END'
${files.filter(f => !/[\r\n]/.test(f)).join('\n')}
OFFICE_END
${dir ? `find ${q(dir)} -maxdepth 4 -type f 2>/dev/null </dev/null | head -n 400 | while IFS= read -r f; do one "$f"; done` : ''}
exit 0
`;
/** 上面那几种输出拆回一段一段；看不懂就停，不硬猜。F 头 尾 数字 路径 */
export function cut(b) {
  const out = []; let i = 0;
  while (i < b.length) {
    const e = b.indexOf(10, i); if (e < 0) break;
    const m = /^([FB]) (\d+) (\d+) (\d+) (.+)$/.exec(b.toString('utf8', i, e)); if (!m) break;
    const h = Number(m[2]), t = Number(m[3]); i = e + 1; if (m[1] === 'B') { out.push({ f: m[5], n: Number(m[4]), big: h }); continue; }
    if (i + h + t > b.length) break;
    out.push({ f: m[5], n: Number(m[4]), a: b.subarray(i, i + h), b: b.subarray(i + h, i + h + t) }); i += h + t + 1;
  }
  return out;
}
export const unpack = b => new Map(cut(b).filter(x => x.a).map(x => [x.f, { size: x.n, head: lines(x.a.toString('utf8')), tail: x.b.length ? lines(x.b.toString('utf8')) : [] }]));

/** 玩家加的几处。file 里只存地址、端口、密钥文件在哪、对话文件夹在哪、那边是什么系统，不存密码；run、send 可以换掉，测试时用本机的 sh */
export class Places {
  constructor(file, { run = there, send = put, skip = null, codexStart = null, openCodeStart = null, os = run === there ? detectOs : null } = {}) {
    Object.assign(this, { file, run, send, skip, codexStart, openCodeStart, os, state: new Map(), here: null, found: [] });      // codexStart、openCodeStart：测试时换成本机的假 Codex、假 OpenCode；os：认那边是什么系统（换了 run 的测试不认，当 sh）
    let l = []; try { l = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { /* 还没填过 */ }
    this.hosts = (Array.isArray(l) ? l : []).flatMap(x => { try { return [parse(x)]; } catch { return okHost(x?.host) || (x?.name && x.folder && x.kind) ? [x] : []; } });      // 密钥文件、文件夹一时不在也留着，用的时候再说
  }
  #save() { fs.mkdirSync(path.dirname(this.file), { recursive: true }); fs.writeFileSync(this.file, JSON.stringify(this.hosts, null, 1)); }
  #of(name) { if (!this.state.has(name)) this.state.set(name, { files: new Map(), items: [], codex: [], opencode: [], error: '', at: 0, busy: null, home: '', dir: '' }); return this.state.get(name); }
  /** 那边是什么系统（2026-12-29）：第一次连的时候认一下，记进 remotes.json；之后按系统选脚本（Windows 用 PowerShell 版，见 far_win.js） */
  async #sys(to) {
    if (!to.host || to.os || !this.os) return;
    const s = this.#of(to.name);
    try { await (s.sys ??= this.os(to).then(os => { to.os = os; if (this.hosts.includes(to)) this.#save(); })); } finally { s.sys = null; }
  }
  /** 认好系统再跑：posix、windows 各给一段脚本 */
  async #go(to, posix, windows, opts) { await this.#sys(to); return this.run(to, isWin(to) ? windows() : posix(), opts); }
  /** 加一处。was：改的是哪一处；名字和别的重了，也算是改那一处 */
  add(m) {
    const to = parse(m), was = this.hosts.findIndex(h => h.name === m.was), i = was >= 0 ? was : this.hosts.findIndex(h => h.name === to.name);
    if (was >= 0 && this.hosts.some((h, j) => j !== was && h.name === to.name)) throw new Error(tt('已经有一个叫“{name}”的了，换个名字', { name: to.name }));
    if (to.folder && this.hosts.some((h, j) => j !== i && h.folder && norm(h.folder) === norm(to.folder))) throw new Error(tt('这个文件夹已经加过了'));
    if (i < 0) this.hosts.push(to); else { this.state.delete(this.hosts[i].name); this.hosts[i] = to; } this.#save(); return to;
  }
  remove(name) { this.hosts = this.hosts.filter(h => h.name !== name); this.state.delete(name); this.#save(); }
  get(name) { return this.hosts.find(h => h.name === name) ?? null; }
  #to(name) { const to = this.get(name); if (!to) throw new Error(tt('“{name}”不在名单里了：在人事页的“在哪里找对话”里加回来', { name })); return to; }
  /** 给界面看的：每处现在怎样 */
  status() { return this.hosts.map(h => { const s = this.#of(h.name); return { ...h, far: isFar(h), count: s.items.length, error: s.error, busy: !!s.busy, at: s.at, where: s.dir }; }); }
  items() {
    return this.hosts.flatMap(h => { const s = this.#of(h.name); return [...s.items.map(i => ({ ...i, department: h.kind === 'codex' ? 'chatgpt' : 'claude', host: h.name, far: isFar(h) })),
      ...s.codex.map(i => ({ ...i, department: 'chatgpt', host: h.name, far: true })),      // 远程电脑上的 Codex 对话（2026-12-29）
      ...(s.opencode ?? []).map(i => ({ ...i, department: 'opencode', host: h.name, far: true }))]; });      // 远程电脑上的 OpenCode 对话（2026-12-29）
  }
  /** 这段对话是那边 Codex 的吗（不是就是 Claude Code 的） */
  #isCodex(name, id) { return this.#of(name).codex.some(i => i.id === id); }
  /** 这段对话是那边 OpenCode 的吗 */
  #isOpenCode(name, id) { return (this.#of(name).opencode ?? []).some(i => i.id === id); }
  /** 看一遍有哪些对话。刚看过、或者上次没连上的，不自己再连（有的连接会弹登录页），除非 again */
  refresh(name, again = false) {
    const to = this.#to(name), s = this.#of(name); if (s.busy) return s.busy;
    if (!again && (s.error || Date.now() - s.at < FRESH)) return Promise.resolve();
    return s.busy = (isFar(to) ? this.#look(to, s) : this.#read(to, s)).then(() => { s.error = ''; }, e => { s.error = e.message; }).then(() => { s.at = Date.now(); s.busy = null; });
  }
  async #read(to, s) {
    if (!dirAt(to.folder)) throw new Error(tt('这个文件夹现在不在了'));
    s.dir = to.folder;
    if (to.kind === 'codex') { s.items = (await codex.list({ skip: this.skip, max: MAX, home: to.folder, keep: true })).items; return; }
    const root = path.join(to.folder, 'projects'), l = history.list({ root, skip: this.skip, max: MAX, keep: true }), on = l.some(i => !i.gone) ? await running(root) : null;
    s.items = l.map(i => ({ ...i, open: !!on?.has(i.id) }));
  }
  async #look(to, s) {
    const text = (await this.#go(to, () => LIST(to), () => win.LIST(to))).toString('utf8'), [home = '', dir = ''] = text.split('\n', 2); Object.assign(s, { home, dir });
    if (!dir) { s.files.clear(); s.items = []; if (to.dir) throw new Error(tt('那边没有这个对话文件夹（里面要有 projects）')); return this.#looking(to, s, home); }      // 没有 Claude 的对话，Codex 的照样看
    const [list, open = ''] = text.slice(home.length + dir.length + 2).split('--open--\n');
    const now = list.split('\n').flatMap(l => { const m = /^(\d+) (\d+) (.+)$/.exec(l); return m && okFile(m[3]) ? [{ f: m[3], size: Number(m[1]), at: Number(m[2]) * 1000 }] : []; }).sort((a, b) => b.at - a.at).slice(0, MAX);
    const want = now.filter(x => { const o = s.files.get(x.f); return !o || o.size !== x.size || o.at !== x.at; });
    const got = want.length ? unpack(await this.#go(to, () => PIECES(to, want.map(x => x.f), HEAD, TAIL), () => win.PIECES(to, want.map(x => x.f), HEAD, TAIL), { timeout: 120000 })) : new Map();
    const next = new Map();
    for (const x of now) { const p = got.get(x.f), id = path.posix.basename(x.f, '.jsonl'); next.set(x.f, p ? { ...x, info: describe(p, id, x.at) } : s.files.get(x.f) ?? { ...x, info: null }); }
    s.files = next;
    let on = new Set(); try { on = new Set(JSON.parse(open).map(x => x.sessionId)); } catch { /* 那边的版本不会报，就不标 */ }
    const yard = `${home}/${YARD}/`, mine = c => (isWin(to) ? (r => !!r && !r.startsWith('..') && !path.win32.isAbsolute(r))(path.win32.relative(path.win32.join(home, YARD), c)) : c.startsWith(yard));      // 员工自己文件夹里的，不当成以前的对话（Windows 那边不分大小写、两种斜杠都算）
    s.items = [...next.values()].filter(x => x.info && !mine(x.info.cwd)).map(x => ({ ...x.info, open: on.has(x.info.id) }));
    await this.#looking(to, s, home);
  }
  /** 那边的 Codex 对话：问那边自己装的 Codex（ssh 过去起它的 app-server，只读）。没装、没登录就当没有 */
  async #looking(to, s, home) {
    const yard = home ? pathOf(to).join(home, YARD) : null;
    try { s.codex = (await codex.list({ far: to, max: MAX, keep: true, skip: yard, start: this.codexStart })).items; } catch { s.codex = []; }
    // 那边的 OpenCode 对话（2026-12-29）：同样问那边自己装的 OpenCode（ssh 过去起 `opencode acp`，只读，session/list）。没装就当没有
    try { s.opencode = (await openCode.list({ far: to, max: MAX, skip: yard, ...(this.openCodeStart ? { start: this.openCodeStart } : {}) })).items; } catch { s.opencode = []; }
  }
  async #rows(name, id, size, seen = 0) {
    const to = this.#to(name); if (!ID.test(id ?? '')) throw new Error(tt('没有这段对话'));
    const b = await this.#go(to, () => PIECES(to, [`./*/${id}.jsonl`], 64 * 1024, size, seen), () => win.PIECES(to, [`./*/${id}.jsonl`], 64 * 1024, size, seen)); if (seen && b.toString('utf8', 0, 5) === 'SAME ') return { same: true };
    const p = [...unpack(b).values()][0]; if (!p) throw new Error(tt('没有这段对话，刷新一下再看')); return p;
  }
  /** 一段对话最近的记录。seen：上次读到多大，没变就只回 { same } */
  async log(name, id, seen = 0, kind = '') {
    const to = this.#to(name);
    if (isFar(to) && (kind === 'codex' || this.#isCodex(name, id))) { const log = await codex.recent(id, 300, to.codexHome ?? '', to, this.codexStart); return { size: log.length, log }; }      // 那边的 Codex 对话
    if (isFar(to) && (kind === 'opencode' || this.#isOpenCode(name, id))) { const log = await openCode.recent(id, 300, to, this.openCodeStart ?? undefined); return { size: log.length, log }; }      // 那边的 OpenCode 对话
    if (isFar(to)) { const p = await this.#rows(name, id, 2 * 1024 * 1024, seen); return p.same ? p : { size: p.size, log: replay(p, 300) }; }
    if (to.kind === 'codex') { const log = await codex.recent(id, 300, to.folder); return { size: log.length, log }; }
    return history.record(id, path.join(to.folder, 'projects'), seen);
  }
  /** 请来上班之前看一眼：标题、文件夹、模型，那边的文件夹还在不在 */
  async info(name, id, kind = '') {
    const to = this.#to(name);
    if (isFar(to) && (kind === 'codex' || this.#isCodex(name, id))) { const h = await codex.get(id, to.codexHome ?? '', to, this.codexStart); if (!h) return null; await this.ready(name, h.cwd); return h; }
    if (isFar(to) && (kind === 'opencode' || this.#isOpenCode(name, id))) { const h = await openCode.get(id, to, this.openCodeStart ?? undefined); if (!h) return null; await this.ready(name, h.cwd); return h; }
    if (!isFar(to)) return to.kind === 'codex' ? codex.get(id, to.folder) : ((f => f && history.info(f))(history.find(id, path.join(to.folder, 'projects'))));
    const h = describe(await this.#rows(name, id, TAIL), id, Date.now()); if (!h) return null;
    await this.ready(name, h.cwd); return h;
  }
  /** 那边的家在哪；dir：这个文件夹在不在。返回 { home, dir }，都是完整的路径 */
  async ready(name, dir = '') {
    const to = this.#to(name), s = this.#of(name), d = folder(dir), at = d === '~' ? '"$HOME"' : d.startsWith('~/') ? `"$HOME"/${q(d.slice(2))}` : q(d);
    const [home, real] = (await this.#go(to, () => `echo; echo '${MARK}'; echo "$HOME"; ${d ? `cd ${at} 2>/dev/null && pwd` : ':'}\nexit 0\n`, () => win.READY(d))).toString('utf8').split('\n');
    if (!absOn(to, home)) throw new Error(tt('那边没有家目录')); s.home = home;
    if (d && !real) throw new Error(tt('{name} 上没有这个文件夹：{d}', { name, d })); return { home, dir: d ? real : '' };
  }
  home(name) { return this.#of(name).home; }
  /** 试连一下，看那边装了哪几家（2026-12-29：本机一家都没装、只用远程电脑的人，加好以后要知道能不能用）。返回 { claude, codex, gemini, opencode }；连不上就抛错，也记在这一处的状态里 */
  async probe(name) {
    const to = this.#to(name), s = this.#of(name);
    try {
      const [home = '', claude = '', codexAt = '', geminiAt = '', openCodeAt = ''] = (await this.#go(to, () => `${DIR(to)}; ${CLAUDE}; a=$c; ${FIND_CODEX}; b=$c; ${FIND_GEMINI}; g=$c; ${FIND_OPENCODE}\necho; echo '${MARK}'; echo "$HOME"; echo "$a"; echo "$b"; echo "$g"; echo "$c"\nexit 0\n`, win.PROBE)).toString('utf8').split('\n');
      if (absOn(to, home)) s.home = home; s.error = '';
      return { claude: !!claude.trim(), codex: !!codexAt.trim(), gemini: !!geminiAt.trim(), opencode: !!openCodeAt.trim() };
    } catch (e) { s.error = e.message; s.at = Date.now(); throw e; }
  }
  /** 把那边做好的文件拿回来，照那边的路径放进 into。have 记着拿过的，没变的不再拿。返回 { got: [{ file, far, at }], big: [{ far, size }] } */
  async fetch(name, files, into, { since = 0, dir = '', have = new Map() } = {}) {
    const to = this.#to(name), o = { since, dir, have: [...have].map(([f, v]) => `${v} ${f}`), one: ONE, all: ALL };
    const b = await this.#go(to, () => FETCH(files.slice(0, 200), o), () => win.FETCH(files.slice(0, 200), o), { timeout: 180000, max: ALL + 5e6 }), got = [], big = [];
    for (const x of cut(b)) {
      if (x.big) { big.push({ far: x.f, size: x.big }); have.set(x.f, `${x.big} ${x.n}`); continue; }
      const parts = x.f.split(isWin(to) ? /[\\/]/ : '/').filter(Boolean).map(s => s.replace(/[\\:*?"<>|\u0000-\u001f]/g, '_').replace(/^\.+$/, '_')); let at = path.join(into, ...parts);      // Windows 那边的 C:\… 也拆开（盘符变成 C_）
      if (at.length > 230) at = path.join(into, createHash('sha1').update(pathOf(to).dirname(x.f)).digest('hex').slice(0, 10), parts.at(-1).slice(-80));
      fs.mkdirSync(path.dirname(at), { recursive: true }); fs.writeFileSync(at, x.a); fs.utimesSync(at, x.n, x.n);
      have.set(x.f, `${x.a.length} ${x.n}`); got.push({ file: at, far: x.f, at: x.n * 1000 });
    }
    return { got, big };
  }
  /** 那边以前的 Codex 对话做过的东西：问那边的 Codex 有哪些，再拿回来（和 Claude 的一样放进 into） */
  async codexWorks(name, id, cwd, into) {
    const to = this.#to(name), list = await codex.works(id, cwd, to.codexHome ?? '', to, this.codexStart);
    if (!list.length) return [];
    const { got } = await this.fetch(name, list.slice(-80).map(w => w.file), into);
    return got;
  }
  /** 那边以前的 OpenCode 对话写过的文件：问那边的 OpenCode（重播一遍那段对话），再拿回来（和 Codex 的一样） */
  async openCodeWorks(name, id, cwd, into) {
    const list = await openCode.works(id, this.#to(name), this.openCodeStart ?? undefined);
    if (!list.length) return [];
    const { got } = await this.fetch(name, list.slice(-80).map(w => w.file), into);
    return got;
  }
  /** 以前的对话里做过的、一眼能看的东西（只看最近一段里提到的） */
  async old(name, id, cwd, into, pick) {
    // 有的对话几十 MB：整段里“发文件、写文件”的那几行在那边挑出来，再加上最后一段（命令和它的输出要配对着看）
    const to = this.#to(name); if (!ID.test(id ?? '')) return [];
    const b = await this.#go(to, () => `${DIR(to)}
echo; echo '${MARK}'
echo "$HOME"
f=$(ls "$d"/projects/*/${id}.jsonl 2>/dev/null | head -n 1); [ -f "$f" ] || exit 0
grep -F '"tool_use"' "$f" | grep -E '"name":"(SendUserFile|Write|Edit|MultiEdit|NotebookEdit)"' | tail -n 400
tail -c 4194304 "$f" | tail -n +2
exit 0
`, () => win.OLD(to, id), { timeout: 120000 });
    // 最多看最近 80 个：有的是猜的路径、那边没有，拿的时候会跳过
    const text = b.toString('utf8'), home = text.split('\n', 1)[0].trim(), ok = absOn(to, home); if (ok) this.#of(name).home = home;
    const rows = lines(text), files = pick(rows, cwd, ok ? home : '', pathOf(to)).slice(-80), from = Math.min(...rows.map(m => Date.parse(m.timestamp) || Infinity));
    return files.length ? (await this.fetch(name, files, into, { since: Number.isFinite(from) ? from / 1000 : 0 })).got : [];
  }
  /** 送文件过去 */
  async give(name, dir, files) { const to = this.#to(name); await this.#sys(to); for (const f of files) await this.send(to, pathOf(to).join(dir, f.name), f.data); }
  /** 员工自己的对话在那边记成“程序调用”，VS Code 的列表会藏起来：改成普通的（和这台电脑上的 claude_sync.visible 一样，只改 ta 自己的） */
  /** old：请回来的旧对话（直接在原对话里说的），改成原来的来源；那边正开着就不动 */
  async visible(name, id, old = false) {
    const to = this.#to(name); if (!ID.test(id ?? '')) return;
    await this.#go(to, () => `umask 077; ${DIR(to)}
echo; echo '${MARK}'
${old ? `${CLAUDE}
[ -n "$c" ] || exit 0
case "$(${AGENTS})" in *${id}*) exit 0;; esac` : ''}
for f in "$d"/projects/*/${id}.jsonl; do
  [ -f "$f" ] && grep -q '"entrypoint":"sdk-cli"' "$f" || continue
  ep=$(grep -o '"entrypoint":"[a-z-]*"' "$f" | grep -v sdk-cli | head -n 1); [ -n "$ep" ] || ep='"entrypoint":"cli"'
  a=$(wc -c < "$f"); sed 's/"entrypoint":"sdk-cli"/'"$ep"'/g' "$f" > "$f.office-tmp" && [ "$(wc -c < "$f")" = "$a" ] && mv "$f.office-tmp" "$f" || rm -f "$f.office-tmp"
done
exit 0
`, () => win.VISIBLE(to, id, old));
  }
  /** 找一找这台电脑上还有哪些地方可能存着对话：换了名字的 .claude / .codex，和 WSL。只看名字，不启动 WSL */
  async search(home = os.homedir(), wsls = distros) {
    const out = []; let l = []; try { l = fs.readdirSync(home); } catch { /* 看不了就算了 */ }
    for (const d of [...l.filter(n => /^\.(claude|codex)/i.test(n)).map(n => path.join(home, n)), path.join(home, '.config', 'claude')]) {
      const got = detect(d); if (!got) continue;
      if ([path.dirname(history.ROOT), CODEX, ...this.hosts.flatMap(h => h.folder ?? [])].some(x => norm(x) === norm(got.folder)) || out.some(o => o.m.folder === got.folder)) continue;
      out.push({ label: got.folder, m: { folder: got.folder } });
    }
    for (const w of await wsls()) if (!this.hosts.some(h => h.wsl === w)) out.push({ label: `WSL ${w}`, m: { wsl: w } });
    return this.found = out;
  }
}
export { isFar, known };
