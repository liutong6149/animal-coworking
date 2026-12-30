// 员工想做没有权限的事时：说清楚 ta 想干什么、"以后都允许"具体放开什么，以及以前的许可是否已经够用。
import fs from 'node:fs';
import os from 'node:os';
import local from 'node:path';
import { heads, wipes, harsh } from './shell_words.js';
import { grave } from './danger.js';
import { tt, sep, getLang } from './lang.js';

const real = p => { try { return fs.realpathSync.native(p); } catch { const d = local.dirname(p); return d === p ? p : local.join(real(d), local.basename(p)); } };
// 在哪台电脑上：路径怎么写、家在哪、能不能直接看磁盘。许可只在给的那台电脑上算数（name），在家里允许过的不会套到别处
const HERE = { name: '', path: local, home: os.homedir(), real, isDir: p => { try { return fs.statSync(p).isDirectory(); } catch { return false; } }, exists: fs.existsSync };
/** 别处的一台（磁盘看不到）。P：那边的路径怎么算，Linux / Mac 是 posix，Windows 是 win32（2026-12-29） */
export const there = (name, home = '', P = local.posix) => ({ name, path: P, home, real: p => p, isDir: () => false, exists: null });
/** 记上 ta 的 shell 现在停在哪（上一条命令 cd 到的地方），删相对路径时从那里算 */
export const withShell = (w, at) => (at ? { ...(w ?? HERE), at } : w);
export function inside(dir, p, w = HERE) {
  const r = w.path.relative(w.real(w.path.resolve(dir)), w.real(w.path.resolve(p)));
  return r === '' || (!w.path.isAbsolute(r) && r.split(/[\\/]/)[0] !== '..');
}
// 这些位置的改动能影响以后的权限或密钥，每次都要问。.claude\projects 里只是对话记录和记忆笔记，不算
const TOUCHY = p => { const s = p.split(/[\\/]/); return s.some((x, i) => /^\.(git|claude|vscode|idea|ssh|mcp\.json|env.*)$/i.test(x) && !(/^\.claude$/i.test(x) && /^projects$/i.test(s[i + 1] ?? ''))); };
// 光是看也要问的：钥匙、密码、登录信息
const SECRET = p => /(^|[\\/])(\.ssh|\.gnupg|\.aws|\.azure|\.kube|\.docker)([\\/]|$)|(^|[\\/])(\.env[^\\/]*|\.netrc|\.npmrc|\.pypirc|\.git-credentials|\.credentials[^\\/]*|auth\.json|phone\.json|push\.json|machine\.key|id_[a-z0-9]+)$/i.test(p);      // phone.json：手机遥控钥匙的指纹；push.json：新消息提醒的私钥和手机的订阅；machine.key：认存档是不是这台电脑存的那把盐
// 开机就会跑的：shell 的启动脚本、开机启动文件夹
/** 点对话里的文件名加进作品时不给看的（2026-12-30）：钥匙密码、.git .claude .ssh 这些设置，还有游戏自己的名册、设置、手机钥匙 */
export const sensitive = p => SECRET(p) || TOUCHY(p) || /(^|[\\/])(state[^\\/]*\.json|remotes\.json|tools\.json|settings\.json|push\.json|machine\.key)$/i.test(p);
const PERSIST = p => /(^|[\\/])(\.bashrc|\.bash_profile|\.bash_login|\.zshrc|\.zprofile|\.zshenv|\.profile|Microsoft\.PowerShell_profile\.ps1|profile\.ps1)$|[\\/]\.config[\\/]fish[\\/]config\.fish$|[\\/]Start Menu[\\/]Programs[\\/]Startup([\\/]|$)|[\\/]\.config[\\/]autostart([\\/]|$)|[\\/]cron\.d([\\/]|$)/i.test(p);
const sly = s => String(s).split(/[\s'"=;|&()]+/).some(TOUCHY);                 // 命令里提到了上面那些位置
const tooWide = (d, w) => w.path.resolve(d) === w.path.parse(w.path.resolve(d)).root || (!!w.home && inside(d, w.home, w)) || (!!w.name && /^\/[^/]+$|^\/(home|Users)\/[^/]+$|^[A-Za-z]:\\[^\\]+$|^[A-Za-z]:\\Users\\[^\\]+$/i.test(d));

function target(tool, input, cwd, { path }) {
  const at = p => path.resolve(cwd, p || '.');
  switch (tool) {
    case 'Read': case 'NotebookRead': return { op: 'read', path: at(input.file_path ?? input.notebook_path) };
    case 'Glob': case 'Grep': {
      let p = at(input.path), sure = true;
      if (tool === 'Glob' && input.pattern) {                    // 模式里也可能带路径
        const parts = String(input.pattern).split(/[\\/]/), n = parts.findIndex(s => /[*?[{]/.test(s));
        const head = parts.slice(0, n < 0 ? parts.length - 1 : n);
        if (head.length) p = path.resolve(p, head.join('/') + '/');
        sure = !parts.slice(n < 0 ? parts.length : n).some(s => s.includes('..'));
      }
      return { op: 'read', path: p, sure, search: input.pattern };
    }
    case 'Write': case 'Edit': case 'MultiEdit': case 'NotebookEdit': return { op: 'edit', path: at(input.file_path ?? input.notebook_path) };
    case 'WebSearch': case 'WebFetch': return { op: 'web' };
    case 'SendUserFile': return { op: 'show' };                 // 只是把做好的文件给老板看
    case 'Bash': case 'PowerShell': return { op: 'run', command: String(input.command ?? '') };
    default: return { op: 'other' };
  }
}

export function describe(tool, input = {}, cwd, w = HERE) {
  const d = look(tool, input, cwd, w), g = d.grant;
  return w.name ? { ...d, title: getLang() === 'zh' ? d.title.replace(/^想/, tt('想在 {name} 上', { name: w.name })) : tt('{title}（在 {name} 上）', { title: d.title, name: w.name }), grant: g && { ...g, place: w.name } } : d;
}
function look(tool, input, cwd, w) {
  const t = target(tool, input, cwd, w), { path, isDir } = w;
  if (t.op === 'read' || t.op === 'edit') {
    const dir = t.op === 'read' && isDir(t.path) ? t.path : path.dirname(t.path), name = path.basename(t.path) || t.path;
    const grant = tooWide(dir, w) || TOUCHY(t.path) || SECRET(t.path) ? null : { type: t.op, dir };
    if (t.op === 'read') return { title: isDir(t.path) ? tt('想看文件夹 {name}', { name }) : tt('想看文件 {name}', { name }), detail: t.path + (t.search ? tt('\n要找的是：{search}', { search: t.search }) : ''), grant };
    const change = tool === 'Write' ? input.content : input.old_string !== undefined ? `- ${input.old_string}\n+ ${input.new_string}` : JSON.stringify(input.edits ?? input, null, 1);
    return { title: tt('想{1}文件 {name}', { 1: !w.exists ? (tool === 'Write' ? tt('写') : tt('改')) : w.exists(t.path) ? tt('改') : tt('新建'), name }), detail: `${t.path}\n\n${change ?? ''}`, grant };
  }
  if (t.op === 'web') return { title: input.query ? tt('想上网搜索') : tt('想打开网页'), detail: input.query ?? input.url ?? '', grant: { type: 'web' } };
  if (t.op === 'run') return { title: tt('想运行一条命令'), detail: tt('{1}{command}\n\n所在文件夹：{cwd}', { 1: input.description ? input.description + '\n\n' : '', command: t.command, cwd }), grant: runGrant(t.command, cwd, w) };
  return { title: tt('想使用 {tool}', { tool }), detail: JSON.stringify(input, null, 1), grant: null };
}
/** 命令按"哪个程序开头"放开；看不懂的、会删东西的，只放开一模一样的这一条 */
function runGrant(command, cwd, w) {
  const h = sly(command) ? null : heads(command, cwd, w.path);
  return h?.length && !h.some(wipes) ? { type: 'heads', heads: h } : { type: 'run', command, cwd };
}
/** 卡片上"以后都允许"后面写什么 */
export const alwaysText = (g, grave = false) => (g.type !== 'run' ? grantText(g) : (g.place ? tt('在 {place} 上，', { place: g.place }) : '') + ( grave ? tt('只限一模一样的这条命令。这类不好收回的事，换一条还会问。') : tt('只限一模一样的这条命令，稍有不同还会再问。不想总被问，选 4。')));
/** 设成"自动"的员工也还是要问一声的（和 Claude Code、Codex 的自动模式一样，只拦大事）：删掉干活文件夹以外的东西、强推和丢掉改动、
 *  往外发布、改系统、碰钥匙和登录信息、改权限设置和开机就会跑的文件、别家的外接工具。返回为什么要问，不用问返回空的 */
export function why(tool, input = {}, cwd, w = HERE) {
  const t = target(tool, input, cwd, w);
  if (t.op === 'read') return SECRET(t.path) ? tt('要看钥匙、密码或登录信息') : '';
  if (t.op === 'edit') return SECRET(t.path) ? tt('要改钥匙、密码或登录信息') : TOUCHY(t.path) || PERSIST(t.path) ? tt('要改权限设置或开机就会跑的文件') : '';
  const user = w.home ? w.path.basename(w.home) : '', roots = w.name && w.home ? [w.home, ...['/workspace', '/data', '/scratch', '/mnt/data'].map(d => `${d}/${user}`)] : [];      // 远程电脑上自己的地方
  if (t.op === 'run') return grave(calm(t.command), cwd, { path: w.path, home: w.home, temp: w.name ? '/tmp' : os.tmpdir(), secret: SECRET, touchy: p => TOUCHY(p) || PERSIST(p), roots, at: w.at });
  return t.op === 'other' && /^mcp__/.test(tool) ? tt('要用别家的外接工具') : '';
}
export const risky = (...a) => !!why(...a);
// 临时文件夹里的东西（$TEMP、/tmp、AppData\Local\Temp 下面的）：删了也不要紧
const TEMPISH = /^(\$\{?(TEMP|TMP|TMPDIR)(:\?)?\}?|\$env:(TEMP|TMP)|%(TEMP|TMP)%|\/tmp|[A-Za-z]:[\\/]Users[\\/][^\\/]+[\\/]AppData[\\/]Local[\\/]Temp|\/[a-z]\/Users\/[^/]+\/AppData\/Local\/Temp)["']?[\\/]["']?[^\s\\/]/i;
const DEL = /^(rm|rmdir|rd|del|erase|unlink|remove-item|ri)$/i;
/** 判断"要不要问"之前先去掉两样：heredoc 里的正文（是交给程序的数据，不是路径），只删临时文件的那几段 */
export function calm(cmd) {
  const s = String(cmd).replace(/<<-?\s*(['"]?)([A-Za-z_]\w*)\1([^\n]*)\n[\s\S]*?\n[ \t]*\2[ \t]*(?=\n|$)/g, '<<$1$2$1$3');
  return s.split(/(\n|;|&&|\|\|)/).filter(seg => {
    const w = seg.trim().split(/\s+/);
    if (!DEL.test(w[0] ?? '')) return true;
    const args = w.slice(1).filter(a => !/^-/.test(a)).map(a => a.replace(/^["']/, ''));
    return !(args.length && args.every(a => TEMPISH.test(a) && !a.includes('..')));
  }).join('');
}
export const grantText = g => (g.place ? tt('在 {place} 上', { place: g.place }) : '') + ({ read: tt('看 {dir}', { dir: g.dir }), edit: tt('改 {dir} 里的文件', { dir: g.dir }), web: tt('上网查资料'), heads: tt('运行 {1} 开头的命令', { 1: (g.heads ?? []).join(sep()) }), run: tt('运行 {command}', { command: g.command }) })[g.type];

export function allowed(grants, workspace, tool, input = {}, cwd, w = HERE) {
  const t = target(tool, input, cwd, w), { path } = w; grants = grants.filter(g => (g.place ?? '') === w.name);
  switch (t.op) {
    case 'read': return t.sure !== false && !TOUCHY(t.path) && !SECRET(t.path) &&      // 钥匙密码类的：哪怕给过整个文件夹的许可，也每次问
       ((!!workspace && inside(workspace, t.path, w)) || grants.some(g => (g.type === 'read' || g.type === 'edit') && inside(g.dir, t.path, w)));
    case 'edit': return !TOUCHY(t.path) && !SECRET(t.path) && grants.some(g => g.type === 'edit' && inside(g.dir, t.path, w));
    case 'web': return grants.some(g => g.type === 'web');
    case 'show': return true;
    case 'run': {
      if (grants.some(g => g.type === 'run' && g.command === t.command && g.cwd === cwd)) return true;
      const h = sly(t.command) ? null : heads(t.command, cwd, path), ok = new Set(grants.flatMap(g => (g.type === 'heads' ? g.heads : [])));
      return !!h && h.every(x => ok.has(x) && !wipes(x));
    }
    default: return false;
  }
}
