// “自动”模式下还要问一声的命令：和 Claude Code、Codex 的自动模式一样，平常的事都直接做，
// 只拦真正收不回的、碰钥匙和权限设置的、改系统的。返回为什么要问（一句话），不用问就返回空的。
// 看不全的写法（$(…)、管道、heredoc）也照样一段一段看，不会因为看不懂就全都问。
import os from 'node:os';
import local from 'node:path';
import { tt } from './lang.js';

/** 命令 -> 一段一段，每段是几个词。引号去掉，$(…) 和 `…` 当成一个词，不展开 */
export function segments(cmd) {
  const out = []; let words = [], tok = '', has = false, piped = false;
  const word = () => { if (has) words.push(tok); tok = ''; has = false; }, seg = next => { word(); if (words.length) out.push({ words, piped }); words = []; piped = next; };
  for (let i = 0; i < cmd.length; i++) {
    const c = cmd[i];
    if (c === "'") { const j = cmd.indexOf("'", i + 1); tok += cmd.slice(i + 1, j < 0 ? cmd.length : j); has = true; i = j < 0 ? cmd.length : j; }
    else if (c === '"') {
      let j = i + 1;
      for (; j < cmd.length && cmd[j] !== '"'; j++) {
        if (cmd[j] === '\\' && cmd[j + 1] === '"') { tok += '"'; j++; continue; }
        if (cmd[j] === '$' && cmd[j + 1] === '(') { let k = j + 2, d = 1; for (; k < cmd.length && d; k++) { if (cmd[k] === ')') d--; else if (cmd[k] === '(') d++; } out.push(...segments(cmd.slice(j + 2, k - 1))); tok += cmd.slice(j, k); j = k - 1; continue; }
        tok += cmd[j];
      }
      has = true; i = j;
    }
    else if (c === '$' && cmd[i + 1] === '(' || c === '`') {           // 子命令：整个当一个词，里面的也单独看一遍
      let j = i + (c === '`' ? 1 : 2), d = 1; for (; j < cmd.length && d; j++) { if (c === '`' ? cmd[j] === '`' : cmd[j] === ')') d--; else if (c !== '`' && cmd[j] === '(') d++; }
      const inner = cmd.slice(i + (c === '`' ? 1 : 2), j - 1); out.push(...segments(inner)); tok += cmd.slice(i, j); has = true; i = j - 1;
    } else if (c === '>') { word(); words.push(cmd[i + 1] === '>' ? '>>' : '>'); if (cmd[i + 1] === '>') i++; if (cmd[i + 1] === '&') { i++; while (/\d/.test(cmd[i + 1] ?? '')) i++; words.pop(); } }
    else if (c === '|') { if (cmd[i + 1] === '|') { seg(false); i++; } else seg(true); }
    else if (c === '&') { if (cmd[i + 1] === '&') i++; seg(false); }
    else if (c === ';' || c === '\n') seg(false);
    else if (c === '\\' && cmd[i + 1] === '\n') i++;
    else if (/\s/.test(c)) word();
    else { tok += c; has = true; }
  }
  seg(false); return out;
}

const set = s => new Set(s.split(/\s+/));
const DEL = set('rm rmdir rd del erase unlink shred truncate remove-item ri clear-content');
const KILL = set('kill taskkill stop-process spps pkill killall');
const SYSTEM = set('shutdown reboot restart-computer stop-computer format format-volume diskpart bcdedit sudo su runas doas set-executionpolicy regedit setx takeown clear-recyclebin new-netfirewallrule set-netfirewallprofile set-netfirewallrule disable-netfirewallrule add-mppreference set-mppreference');
const FETCH = set('curl wget iwr irm invoke-webrequest invoke-restmethod');
const RUNNER = set('sh bash zsh dash iex invoke-expression python python3 py node pwsh powershell perl ruby');
const PUBLISH = { npm: /^(publish|unpublish|deprecate|owner|token|adduser|login)$/, pnpm: /^(publish)$/, yarn: /^(publish|npm)$/, cargo: /^(publish|yank|owner|login)$/, twine: /^upload$/, gem: /^(push|yank)$/, poetry: /^publish$/ };
const KUBE = /^(get|describe|logs|top|explain|version|config|api-resources|cluster-info)$/;
const prog = w => local.win32.basename(local.posix.basename(String(w))).toLowerCase().replace(/\.(exe|cmd|bat)$/, '');
const flag = w => /^-/.test(w) || /^\/[a-z?]+$/i.test(w);

/** 干活的文件夹是不是“大地方”：根目录、盘符根、盘符下一层（D:\work 这种）、家目录、Linux 的一层目录、/home/x 这种。
 *  在这种地方，删东西要在下面至少两层才算 ta 自己的；Codex 也不放开沙盒（见 adapters/codex.js） */
export function big(cwd, { path = local, home = os.homedir() } = {}) {
  if (!cwd) return false;
  return path.resolve(cwd) === path.parse(path.resolve(cwd)).root || (!!home && path.relative(path.resolve(home), path.resolve(cwd)) === '') || /^\/[^/]+\/?$|^\/(home|Users|workspace|data|mnt|srv)\/[^/]+\/?$/.test(cwd) || /^[A-Za-z]:[\\/]([^\\/]+[\\/]?)?$|^[A-Za-z]:[\\/]Users[\\/][^\\/]+[\\/]?$/.test(cwd);
}

/** 这条命令跑完以后 shell 停在哪（Claude Code 的 Bash 会记住上一条 cd 到的地方）。看不出来（cd 到变量、cd -）返回 null */
export function where(cmd, from, { path = local, home = os.homedir() } = {}) {
  const win = path === local.win32 || (path === local && process.platform === 'win32');
  let here = from;
  for (const { words } of segments(cmd)) {
    const p = prog(words[0] ?? ''), bare = words.slice(1).filter(a => !/^-/.test(a) && !/^\/d$/i.test(a));      // cmd 的 cd /d D:\x
    if (p !== 'cd' && p !== 'pushd' && p !== 'set-location') continue;
    let s = bare[0] ?? '~';
    if (/[$`%]/.test(s) || s === '-') return null;
    if (s === '~' || /^~[\\/]/.test(s)) s = home + s.slice(1);
    const g = win && /^\/([a-z])(\/.*)?$/i.exec(s); if (g) s = `${g[1]}:${g[2] ?? '/'}`;
    if (!path.isAbsolute(s)) { if (!here) return null; s = path.resolve(here, s); }
    here = path.resolve(s);
  }
  return here;
}

/** 在哪台电脑上看：path 是那边的路径写法；cwd 是 ta 干活的文件夹；at 是 ta 的 shell 现在停在哪（上一条命令 cd 过去的），相对路径从这里算；
 *  secret / touchy 认钥匙和权限设置文件 */
export function grave(cmd, cwd, { path = local, home = os.homedir(), temp = os.tmpdir(), secret = () => false, touchy = () => false, roots = [], at = null } = {}) {
  const win = path === local.win32 || (path === local && process.platform === 'win32');
  const temps = new Set(['TEMP', 'TMP', 'TMPDIR']), known = { HOME: home, USERPROFILE: home };
  let here = at || cwd;                                                     // cd 过以后的位置；null 是看不出来
  const real = p => {                                                        // 一个参数 -> 完整路径；看不出来返回 null，在临时文件夹里返回 'temp'
    let s = String(p).trim(); if (!s || s.includes('..')) return null;
    const v = /^(?:\$\{?([A-Za-z_]\w*)(?::\?[^}]*)?\}?|%([A-Za-z_]\w*)%|\$env:([A-Za-z_]\w*))(.*)$/.exec(s);
    if (v) {
      const raw = v[1] ?? v[2] ?? v[3], n = raw.toUpperCase(), rest = v[4];
      if (temps.has(raw) && !['TEMP', 'TMP', 'TMPDIR'].includes(raw)) return 'temp';                    // mktemp 刚建的
      if (['TEMP', 'TMP', 'TMPDIR'].includes(n)) return /^[\\/]+[^\\/]/.test(rest) ? 'temp' : null;      // 整个临时文件夹不行，里面的可以
      if (!known[n]) return null; s = known[n] + rest;
    }
    if (/^\$/.test(s)) return null;
    if (s === '~' || /^~[\\/]/.test(s)) s = home + s.slice(1);
    const g = win && /^\/([a-z])(\/.*)?$/i.exec(s); if (g) s = `${g[1]}:${g[2] ?? '/'}`;
    if (!path.isAbsolute(s)) { if (here === 'temp') return 'temp'; if (!here) return null; s = path.resolve(here, s); }
    const r = path.resolve(s), under = (d, f) => { const x = path.relative(d, f); return x !== '' && (!path.isAbsolute(x) && !x.startsWith('..')); };
    if (temp && under(temp, r) || under(path.resolve(win ? 'C:/Windows/Temp' : '/tmp'), r)) return 'temp';
    return r;
  };
  // 干活的文件夹是家目录、根目录这种大地方（请回来的对话常常这样）：要在它下面至少两层才算“里面”，免得整个项目文件夹一句话就删了
  const wide = big(cwd, { path, home });
  const inside = r => { if (r === 'temp') return true; if (!r || !cwd) return false; const x = path.relative(cwd, r); return x !== '' && !path.isAbsolute(x) && !x.startsWith('..') && (!wide || x.split(/[\\/]/).filter(Boolean).length >= 2); };
  // 远程电脑上“自己的地方”（家目录、/workspace/<用户名> 这种）：下面至少两层的，删了也不问
  const mine = r => !!r && r !== 'temp' && roots.some(d => { const x = path.relative(d, r); return x !== '' && !path.isAbsolute(x) && !x.startsWith('..') && x.split(/[\\/]/).filter(Boolean).length >= 2; });
  const safeDel = a => { if (/^[*.]$|^\.[\\/]\*$|^\*\.\*$/.test(a)) return false; const r = real(a); return r === 'temp' || ((inside(r) || mine(r)) && !touchy(r) && !secret(r)); };
  let prev = '';
  for (const { words: all, piped } of segments(cmd)) {
    let w = all;
    while (w.length && /^[A-Za-z_]\w*=/.test(w[0])) {
      const [n, ...v] = w[0].split('='), val = v.join('=');
      if (/mktemp|New-TemporaryFile|GetTempPath/i.test(val)) temps.add(n);
      else {                                                                     // D=/某个路径：记下来，后面 rm $D 认得删的是哪里
        const x = val.replace(/\$\{?([A-Za-z_]\w*)\}?/g, (m, k) => known[k.toUpperCase()] ?? (temps.has(k) ? m : m));
        if (x && !/[$`]/.test(x)) known[n.toUpperCase()] = x; else delete known[n.toUpperCase()];
      }
      w = w.slice(1);
    }      // X=$(mktemp -d) 这种：X 就是临时文件夹
    if (!w.length) continue;
    if (/^\$[A-Za-z_]\w*$/.test(w[0]) && w[1] === '=' && /mktemp|New-TemporaryFile|GetTempPath/i.test(w.slice(2).join(' '))) { temps.add(w[0].slice(1)); continue; }      // PowerShell：$t = New-TemporaryFile
    const p = prog(w[0]), args = w.slice(1), bare = args.filter(a => !flag(a) && a !== '>' && a !== '>>'), has = re => args.some(a => re.test(a)), sub = bare[0] ?? '';
    for (const a of all) { const s = a.replace(/^[^\w~./\\$%-]+|[;,)]+$/g, ''); if (secret(s) || secret(real(s) ?? '')) return tt('要看或动钥匙、密码、登录信息'); }
    for (const a of all) for (const piece of a.split(/[\s'"`();,=[\]{}]+/)) if (piece && secret(piece)) return tt('要看或动钥匙、密码、登录信息');      // 写在一段代码里的路径（node -e "readFileSync('…/phone.json')"）
    for (let i = 0; i < all.length; i++) if ((all[i] === '>' || all[i] === '>>') && all[i + 1]) { const r = real(all[i + 1]); if (touchy(all[i + 1]) || (r && r !== 'temp' && touchy(r))) return tt('要改权限设置或启动脚本'); }
    if ((p === 'cd' || p === 'pushd' || p === 'set-location') && bare.length) { const r = real(bare[0]); here = r === 'temp' ? 'temp' : r; continue; }
    if (DEL.has(p)) { const t = bare.filter(a => !/^-(path|literalpath|recurse|force)$/i.test(a)); if (!t.length || !t.every(safeDel)) return tt('要删掉 ta 干活的文件夹以外的东西'); }
    else if (p === 'find' && has(/^-(delete|exec|execdir|ok)$/) && (args.some(a => /^-(exec|execdir|ok)$/.test(a)) ? args.some(a => DEL.has(prog(a))) : true)) { if (!safeDel(bare[0] ?? '.') && (bare[0] ?? '.') !== '.') return tt('要成批删掉 ta 干活的文件夹以外的东西'); if ((bare[0] ?? '.') === '.' && !inside(real('./x'))) return tt('要成批删东西'); }
    else if (p === 'git') {
      let k = 0; while (/^(-C|-c|--git-dir|--work-tree)$/.test(args[k]) || /^--no-pager$/.test(args[k])) k += /^--no-pager$/.test(args[k]) ? 1 : 2;
      const s = args[k], rest = args.slice(k + 1), hasr = re => rest.some(a => re.test(a));
      if (s === 'push' && (hasr(/^(-f|--force.*|--delete|-d|--mirror|--prune)$/) || hasr(/^[+:]/))) return tt('要强推或删掉远端的分支');
      // 只在本地的（reset --hard、checkout --、clean、branch -D、stash drop、worktree remove……）不问（用户 2026-12-28 定的）：只影响这一份副本
    } else if (p === 'gh') {
      const s2 = `${bare[0] ?? ''} ${bare[1] ?? ''}`;
      if (/^repo (delete|archive|rename)$|^release (create|delete|upload)$|^pr merge$|^(secret|variable) (set|delete|remove)$|^ruleset /.test(s2) || (bare[0] === 'repo' && bare[1] === 'edit' && has(/visibility/))) return tt('要在 GitHub 上发布、合并或删掉东西');
      if (bare[0] === 'api' && args.some((a, i) => /^(-X|--method)$/.test(a) && /^delete$/i.test(args[i + 1] ?? '') || /^(-X|--method)=delete$/i.test(a) || /^-XDELETE$/i.test(a))) return tt('要在 GitHub 上删东西');
    } else if (PUBLISH[p]?.test(sub)) return tt('要往外发布');
    else if (p === 'docker' && (/^(push|login)$/.test(sub) || /^(system|volume|image|container|builder|network) (prune|rm)$/.test(`${bare[0]} ${bare[1]}`) || (sub === 'volume' && bare[1] === 'rm'))) return tt('要发布镜像或清掉 docker 的数据');
    else if (p === 'kubectl' && sub && !KUBE.test(sub)) return tt('要改集群');
    else if (/^(winget|choco|scoop|brew|apt|apt-get|dnf|yum|pacman)$/.test(p) && /^(uninstall|remove|purge|autoremove)$/.test(sub)) return tt('要卸载软件');
    else if (KILL.has(p)) { if (/^(pkill|killall)$/.test(p) || has(/^\/im$/i) || has(/^-(name|processname)$/i) || (p === 'kill' && bare.some(a => /^-?(0|-1|1)$/.test(a)))) return tt('要按名字成批停掉程序'); }
    else if (SYSTEM.has(p) || /^mkfs/.test(p)) return tt('要改系统设置');
    else if (p === 'dd' && has(/^of=/)) return tt('要直接写磁盘');
    else if (p === 'reg' && !/^(query|export)$/i.test(sub)) return tt('要改注册表');
    else if (p === 'sc' && !/^(query|queryex|qc|qdescription|getdisplayname)$/i.test(sub)) return tt('要改系统服务');
    else if (p === 'schtasks' && !has(/^\/query$/i)) return tt('要改计划任务');
    else if (p === 'netsh' && !has(/^show$/i)) return tt('要改网络或防火墙设置');
    else if (p === 'icacls' && has(/^\/(grant|deny|remove|reset|setowner|inheritance|setintegritylevel)/i)) return tt('要改文件权限');
    else if ((p === 'chmod' || p === 'chown') && has(/^-\w*R|^--recursive$/) && !bare.slice(1).every(safeDel)) return tt('要成批改文件权限');
    if (piped && RUNNER.has(p) && FETCH.has(prev)) return tt('要把网上下载的脚本直接运行');
    if ((p === 'iex' || p === 'invoke-expression') && all.some(a => /downloadstring|iwr|irm|invoke-web|invoke-rest/i.test(a))) return tt('要把网上下载的脚本直接运行');
    for (const a of all) if (/(^|[\s;|&])(curl|wget)\s[^|]*\|\s*(sudo\s+)?(ba|z|da)?sh\b/.test(a)) return tt('要把网上下载的脚本直接运行');
    prev = p;
  }
  return '';
}
