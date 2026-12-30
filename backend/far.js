// 怎么到“别处”去：远程电脑（玩家自己的 ssh）和这台电脑里的 WSL。这里只管连过去、在那边跑一段 sh、在那边起 Claude Code。
// 规矩：
// - 只连玩家自己填的那台；用系统里的 ssh 和玩家现有的密钥，不问密码、不存密码、不关掉“核对对方身份”。
// - 那边用的是那边自己装好、自己登录好的 Claude Code；登录信息不看、不搬。
import { execFile, spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { tt } from './lang.js';
import * as win from './far_win.js';

export const MARK = '@@office@@';
/** 主机名：ssh 后面写的那个（可以带"用户名@"）。会当成命令的参数，所以不许以 - 开头，也不许有别的符号 */
export const okHost = h => typeof h === 'string' && h.length < 200 && /^([A-Za-z0-9_][\w.-]*@)?[A-Za-z0-9_][\w.-]*$/.test(h);
const okDistro = d => typeof d === 'string' && /^[A-Za-z0-9][\w.-]{0,60}$/.test(d);
/** 是不是在别处（远程电脑或 WSL）；不是的话就是这台电脑上另一个存对话的文件夹 */
export const isFar = p => !!(p?.host || p?.wsl);
/** 那边是不是 Windows（2026-12-29）：试连时认出来，记在 remotes.json 里（os: 'windows' / 'posix'）。是的话一律用 PowerShell 版（far_win.js） */
export const isWin = p => p?.os === 'windows';
/** 那边的路径怎么算：Windows 是 C:\Users\<用户名>\…，别的是 /home/<用户名>/… */
export const pathOf = p => (isWin(p) ? path.win32 : path.posix);
/** 是不是那边的完整路径 */
export const absOn = (p, f) => (isWin(p) ? /^([A-Za-z]:[\\/]|\\\\[^\\])/.test(String(f ?? '')) : String(f ?? '').startsWith('/'));
/** 给 sh 用的引号：里面什么都不会被解释 */
export const q = s => `'${String(s).replace(/'/g, `'\\''`)}'`;
/** 那边的一个文件夹：/ 开头，或者 ~ 开头；Windows 的是 C:\ 这样的盘符开头（2026-12-29） */
export function folder(s) {
  const d = String(s ?? '').trim().replace(/^([A-Za-z]:)$/, '$1\\').replace(/([^:\\/])[\\/]+$/, '$1');
  if (!d) return '';
  if (d.length > 400 || /[\u0000-\u001f]/.test(d) || !/^(\/|~$|~[\\/]|[A-Za-z]:[\\/]|\\\\[^\\])/.test(d)) throw new Error(tt('那边的文件夹要写完整：以 / 开头、~/ 开头，或者 C:\\ 这样的盘符开头'));
  return d;
}
const qdir = d => (d === '~' ? '"$HOME"' : d.startsWith('~/') ? `"$HOME"/${q(d.slice(2))}` : q(d));

/** 玩家填的一处 -> 远程 { name, host, port?, key?, dir? }、WSL { name, wsl, dir? }；填得不对就说清楚。
 *  name 是列表里显示的名字，也用来认是哪一处；dir 是那边存对话的文件夹，不填就自己找 */
export function parse(m) {
  const text = v => String(v ?? '').trim(), dir = folder(text(m?.dir).replace(/[\\/]projects[\\/]*$/, '')), name = d => text(m.name).replace(/\s+/g, ' ').slice(0, 24) || d;
  if (m?.wsl) { if (!okDistro(m.wsl)) throw new Error(tt('WSL 的名字不对')); return { name: name(`WSL ${m.wsl}`), wsl: m.wsl, ...(dir ? { dir } : {}) }; }
  const host = text(m?.host).replace(/^ssh\s+/, ''), port = text(m?.port), key = text(m?.key).replace(/^"|"$/g, '');
  if (!okHost(host)) throw new Error(tt('地址不对：填 ssh 后面写的那个名字，比如 my-server，或者 me@192.168.1.5'));
  if (port && !(/^\d{1,5}$/.test(port) && port > 0 && port < 65536)) throw new Error(tt('端口不对：是 1 到 65535 的数字，一般不用填'));
  if (key && !(path.isAbsolute(key) && fs.existsSync(key))) throw new Error(tt('没找到这个密钥文件'));
  if (/\.pub$/i.test(key)) throw new Error(tt('要选私钥，不是 .pub 结尾的那个'));
  return { name: name(host), host, ...(port ? { port: Number(port) } : {}), ...(key ? { key } : {}), ...(dir ? { dir } : {}), ...(['windows', 'posix'].includes(m.os) ? { os: m.os } : {}) };
}

/** 连过去要运行的程序和参数；what 是到了那边先跑什么（写死的几种，不含玩家填的东西）。是一整行字的就原样给那边的登录 shell（Windows 用） */
export function way(to, what) {
  if (to.wsl) { if (!okDistro(to.wsl)) throw new Error(tt('WSL 的名字不对')); return ['wsl.exe', ['-d', to.wsl, '--exec', ...what]]; }
  if (!okHost(to.host)) throw new Error(tt('地址不对'));
  return ['ssh', ['-T', '-C', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'ClearAllForwardings=yes', '-o', 'ForwardAgent=no', '-o', 'ForwardX11=no', '-o', 'ServerAliveInterval=10',
    ...(to.port ? ['-p', String(to.port)] : []), ...(to.key ? ['-i', to.key, '-o', 'IdentitiesOnly=yes'] : []), to.host, typeof what === 'string' ? what : what.map(w => (/^[\w-]+$/.test(w) ? w : q(w))).join(' ')]];
}
// OFFICE_SSH：测试时换成假的 ssh（一个 .mjs，用 node 跑，收一样的参数）
const go = (to, what) => { const [bin, args] = way(to, what), fake = !to.wsl && process.env.OFFICE_SSH; return spawn(fake ? process.execPath : bin, fake ? [fake, ...args] : args, { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'], env: { ...process.env, WSL_UTF8: '1' } }); };
/** 过去跑一段 sh（那边是 Windows 的就是一段 PowerShell，见 far_win.js），返回记号后面的输出（登录时打印的欢迎词不要） */
export function run(to, script, { timeout = 60000, max = 80e6 } = {}) { return isWin(to) ? collect(() => go(to, win.BOOT_LINE), win.frame(script), { timeout, max }) : collect(() => go(to, ['sh', '-s']), script, { timeout, max }); }
// 第一行是要跑的命令，后面的输入留给那条命令。用 read 是因为它一个字一个字地读，不会把后面的也吃掉；没有双引号，经过几层程序也不会走样
export const BOOT = 'IFS= read -r x; IFS=; set -f; eval $x';
export const boot = line => { if (/[\r\n]/.test(line)) throw new Error(tt('命令里不能换行')); return `unset IFS; set +f; ${line}\n`; };
/** 过去跑一条命令，输入输出一直连着 */
export const open = (to, line) => { const text = isWin(to) ? win.frame(line) : boot(line), p = go(to, isWin(to) ? win.BOOT_LINE : ['sh', '-c', BOOT]); p.stdin.on('error', () => {}); p.stdin.write(text); return p; };
/** 送一个文件过去 */
export function put(to, file, data, { timeout = 180000 } = {}) {
  if (isWin(to)) return collect(() => go(to, win.BOOT_LINE), Buffer.concat([win.frame(win.PUT(file)), data]), { timeout, max: 1e6 }).then(b => { if (Number(b.toString().trim()) !== data.length) throw new Error(tt('没有传完整')); });
  const at = q(file), dir = q(path.posix.dirname(file));
  return collect(() => go(to, ['sh', '-c', BOOT]), Buffer.concat([Buffer.from(boot(`mkdir -p ${dir} && cat > ${at}; s=$(wc -c < ${at}); echo; echo '${MARK}'; echo $((s))`)), data]), { timeout, max: 1e6 })
    .then(b => { if (Number(b.toString()) !== data.length) throw new Error(tt('没有传完整')); });
}
function collect(start, input, { timeout, max }) {
  return new Promise((ok, no) => {
    const p = start(), out = []; let size = 0, err = '', why = '';
    const clock = setTimeout(() => { why = tt('太久没有回应'); p.kill(); }, timeout);
    p.on('error', e => { clearTimeout(clock); no(new Error(e.code === 'ENOENT' ? tt('这台电脑上没有 ssh') : e.message)); });
    p.stdout.on('data', d => { size += d.length; if (size > max) { why = tt('内容太多'); p.kill(); } else out.push(d); });
    p.stderr.on('data', d => { err = (err + d).slice(-4000); });
    p.stdin.on('error', () => {});
    p.on('close', () => {
      clearTimeout(clock); const b = Buffer.concat(out), i = b.indexOf(`${MARK}\n`);
      if (i < 0 || why) return no(new Error(why || explain(err)));
      ok(b.subarray(i + MARK.length + 1));
    });
    p.stdin.end(input);
  });
}
/** ssh 的报错换成人话，说清楚该做什么 */
export function explain(err) {
  err = plain(err);
  if (/no distribution with the supplied name|WSL_E_DISTRO_NOT_FOUND/i.test(err)) return tt('这台电脑上没有这个 WSL 了');
  if (/could not resolve|name or service not known|no such host/i.test(err)) return tt('找不到这台电脑：看看名字对不对；要连公司 VPN 的先连上');
  if (/host key verification failed|remote host identification has changed/i.test(err)) return tt('第一次连这台，或者它的身份变了：点“在终端里连一次”，核对后输入 yes，再刷新');
  if (/permission denied|too many authentication failures/i.test(err)) return tt('没能免密登录：要用密钥登录（游戏不收密码）。先配好 ssh 密钥，或者重新领一次临时密钥，再刷新');
  if (/timed? ?out|connection refused|no route|unreachable|connection (closed|reset)/i.test(err)) return tt('连不上：那边没开机、没联网，或者要先连公司 VPN');
  const last = err.trim().split(/\r?\n/).filter(l => l && !/^\*\*|warning/i.test(l)).at(-1);
  return tt('没能登录{1}', { 1: last ? tt('：{1}', { 1: last.slice(0, 120) }) : '' });
}

/** Windows 那边的 PowerShell 把出错、进度写成 XML（#< CLIXML）：只留出错的那几句 */
function plain(err) {
  const s = String(err ?? ''), i = s.search(/#< CLIXML|<Objs |<S S="/); if (i < 0) return s;      // 只取了最后一段的时候没有开头那行
  const said = [...s.slice(i).matchAll(/<S S="Error">([\s\S]*?)<\/S>/g)].map(m => m[1].replace(/_x000D_/g, '').replace(/_x000A_/g, '\n').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&')).join('');
  return s.slice(0, i) + said;
}
/** 那边是什么系统：一条在 sh、PowerShell、cmd 里都能跑的命令，只有 Windows 会把 $env:OS 或 %OS% 换成 Windows_NT。
 *  登录 shell 是 Git Bash 这种 sh 的 Windows 也算 posix（sh 脚本照样能跑）。连不上就抛错（和 run 一样的人话） */
export function detect(to, { timeout = 30000 } = {}) {
  if (to.wsl) return Promise.resolve('posix');
  return new Promise((ok, no) => {
    const p = go(to, 'echo office-os $env:OS %OS%'), out = []; let err = '';
    const clock = setTimeout(() => p.kill(), timeout);
    p.on('error', e => { clearTimeout(clock); no(new Error(e.code === 'ENOENT' ? tt('这台电脑上没有 ssh') : e.message)); });
    p.stdout.on('data', d => out.push(d)); p.stderr.on('data', d => { err = (err + d).slice(-4000); }); p.stdin.on('error', () => {}); p.stdin.end();
    p.on('close', code => {
      clearTimeout(clock); const s = Buffer.concat(out).toString('utf8');
      if (/office-os/.test(s)) return ok(/Windows_NT/i.test(s) ? 'windows' : 'posix');
      if (code === 255 || code === null || /permission denied|could not resolve|timed? ?out|refused|unreachable|host key/i.test(err)) return no(new Error(explain(err)));
      ok('posix');                                                             // 登录 shell 不认得 echo（很少见）：照旧当 sh
    });
  });
}

/** 那边存对话的文件夹在哪：填了就只看填的，没填就按常见的几处找。找到的放进 $d，没有就是空的 */
export const DIR = to => `d=; for x in ${to.dir ? `${qdir(to.dir)} ${qdir(to.dir)}/.claude` : '"${CLAUDE_CONFIG_DIR:-}" "$HOME/.claude" "$HOME/.config/claude"'}; do [ -n "$x" ] && [ -d "$x/projects" ] && { d=$x; break; }; done`;
// 默认的位置不能写明：写明了，Claude Code 会去那个文件夹里找登录信息，变成“没登录”
const CONFIG = '[ -n "$d" ] && [ "$d" != "$HOME/.claude" ] && export CLAUDE_CONFIG_DIR="$d"';
/** 那边的 Claude Code 在哪：登录后才加进 PATH 的（nvm 之类）也找得到。放进 $c */
export const CLAUDE = `w=; command -v timeout >/dev/null 2>&1 && w='timeout 15'; c=$(command -v claude 2>/dev/null); for x in "$HOME/.local/bin/claude" "$HOME/.claude/local/claude"; do [ -z "$c" ] && [ -x "$x" ] && c=$x; done; [ -z "$c" ] && c=$($w "\${SHELL:-sh}" -lic 'command -v claude' </dev/null 2>/dev/null | tail -n 1); [ -x "$c" ] || c=; ${CONFIG}; [ -n "$c" ] && export PATH="$(dirname "$c"):$PATH"`;
export const AGENTS = '$w "$c" agents --json 2>/dev/null </dev/null';
/** 在那边起 Claude Code 的那一行。开头先报到：“ok 那边的时间 家在哪”，或者为什么没起来。
 *  make：文件夹没有就建一个（只用于 ta 自己的文件夹）；mine：直接接着说的那段对话，正在别处开着就不接，免得两边一起写 */
export function launch(to, { cwd, make = false, args, mine = '' }) {
  if (mine && !/^[0-9a-f-]{36}$/.test(mine)) throw new Error(tt('对话编号不对'));
  if (isWin(to)) return win.launch(to, { cwd, make, args, mine });            // 那边是 Windows：PowerShell 版（2026-12-29）
  const say = w => `{ echo '${MARK} ${w}'; exit 0; }`;
  return [DIR(to), ...(to.dir ? [`[ -z "$d" ] && ${say('nodir')}`] : []), ...(make ? [`mkdir -p ${qdir(cwd)}`] : []), `cd ${qdir(cwd)} 2>/dev/null || ${say('nocd')}`,
    CLAUDE, `[ -z "$c" ] && ${say('noclaude')}`,
    ...(mine ? [`on() { case "$(${AGENTS})" in *${mine}*) return 0;; esac; return 1; }; on && sleep 2 && on && ${say('open')}`] : []),
    'export MCP_TOOL_TIMEOUT=86400000', `echo '${MARK}' ok $(date +%s) "$HOME"`, `exec "$c" ${args.map(q).join(' ')}`].join('; ');
}
export const WHY = { nodir: tt('填的“对话文件夹”在那边找不到'), nocd: tt('原来的文件夹在那边已经不在了'), noclaude: tt('那边没有找到 Claude Code：先在那台电脑上装好，并登录一次'),
  nocodex: tt('那边没有找到 Codex：在那台电脑上装好（npm install -g @openai/codex），再运行一次 codex login'), nologin: tt('那边的 Codex 还没登录：在那台电脑上运行一次 codex login'),
  nogemini: tt('那边没有找到 Gemini CLI：在那台电脑上装好（npm install -g @google/gemini-cli）'), nonode: tt('那边的 Gemini CLI 要 Node.js 才能跑：在那台电脑上装好 Node.js'),
  nogemlogin: tt('那边的 Gemini CLI 还没登录：要 Gemini API key（GEMINI_API_KEY）或公司账号，个人 Google 账号已经不能用') };

/** 那边的 Codex 在哪（2026-12-29）：PATH、npm 全局（~/.npm-global）、~/.local/bin、/usr/local/bin、nvm……登录 shell 里才有的也找得到。
 *  npm 装的 codex 是个 node 脚本（要 node 在 PATH 里），顺着它找到包里的真身（node_modules/@openai/codex-<平台>/vendor/…/bin/codex）直接跑。放进 $c */
export const CODEX = `w=; command -v timeout >/dev/null 2>&1 && w='timeout 15'; c=$(command -v codex 2>/dev/null); for x in "$HOME/.npm-global/bin/codex" "$HOME/.local/bin/codex" /usr/local/bin/codex /opt/homebrew/bin/codex "$HOME"/.nvm/versions/node/*/bin/codex; do [ -z "$c" ] && [ -x "$x" ] && c=$x; done; [ -z "$c" ] && c=$($w "\${SHELL:-sh}" -lic 'command -v codex' </dev/null 2>/dev/null | tail -n 1); [ -x "$c" ] || c=; if [ -n "$c" ]; then r=$(readlink -f "$c" 2>/dev/null || echo "$c"); p=$(dirname "$(dirname "$r")"); for y in "$p"/node_modules/@openai/codex-*/vendor/*/bin/codex "$p"/../codex-*/vendor/*/bin/codex "$p"/vendor/*/codex/codex; do [ -x "$y" ] && { c=$y; break; }; done; fi`;
/** 在那边起 Codex 的 app-server（和本机一样的开关）。开头先报到：“ok 那边的时间 家在哪”，或者为什么没起来（没装、没登录、文件夹没了）。
 *  home：那边另一个 Codex 文件夹（CODEX_HOME），不填就用 Codex 自己默认的；make：文件夹没有就建一个（ta 自己的文件夹） */
export function launchCodex(to, { cwd, make = false, args, home = '' }) {
  if (isWin(to)) return win.launchCodex(to, { cwd, make, args, home: home && folder(home) });
  const say = w => `{ echo '${MARK} ${w}'; exit 0; }`;
  return [...(home ? [`export CODEX_HOME=${qdir(folder(home))}`] : []), ...(make ? [`mkdir -p ${qdir(cwd)}`] : []), `cd ${qdir(cwd)} 2>/dev/null || ${say('nocd')}`,
    CODEX, `[ -z "$c" ] && ${say('nocodex')}`, `$w "$c" login status >/dev/null 2>&1 </dev/null || ${say('nologin')}`,
    `echo '${MARK}' ok $(date +%s) "$HOME"`, `exec "$c" ${args.map(q).join(' ')}`].join('; ');
}

/** 那边的 Gemini CLI 在哪（2026-12-29）：PATH、npm 全局（~/.npm-global）、~/.local/bin、/usr/local/bin、Homebrew、nvm……登录 shell 里才有的也找得到。
 *  npm 装的 gemini 是指向包里 bundle/gemini.js 的链接，要用 node 跑：顺着链接找到 .js，再找 node（PATH、同一个 bin 文件夹、登录 shell）。
 *  放进 $c（程序或 .js），$n 是 node（不是 .js 时为空）；有 .js 却没有 node 时 $c 为空、$n 为 nonode */
export const GEMINI = `w=; command -v timeout >/dev/null 2>&1 && w='timeout 15'; c=$(command -v gemini 2>/dev/null); for x in "$HOME/.npm-global/bin/gemini" "$HOME/.local/bin/gemini" /usr/local/bin/gemini /opt/homebrew/bin/gemini "$HOME"/.nvm/versions/node/*/bin/gemini; do [ -z "$c" ] && [ -x "$x" ] && c=$x; done; [ -z "$c" ] && c=$($w "\${SHELL:-sh}" -lic 'command -v gemini' </dev/null 2>/dev/null | tail -n 1); [ -x "$c" ] || c=; n=; if [ -n "$c" ]; then r=$(readlink -f "$c" 2>/dev/null || echo "$c"); case "$r" in *.js|*.mjs|*.cjs) n=$(command -v node 2>/dev/null); [ -z "$n" ] && [ -x "$(dirname "$c")/node" ] && n="$(dirname "$c")/node"; [ -z "$n" ] && n=$($w "\${SHELL:-sh}" -lic 'command -v node' </dev/null 2>/dev/null | tail -n 1); if [ -x "$n" ]; then c=$r; else c=; n=nonode; fi;; esac; fi`;
/** 那边的 Gemini CLI 登录过没有：和本机一样，只看有没有设密钥的环境变量、有没有登录留下的文件，不打开、不读内容 */
const GEMLOGIN = `{ [ -n "\${GEMINI_API_KEY:-}\${GOOGLE_API_KEY:-}\${GOOGLE_GENAI_USE_VERTEXAI:-}\${GOOGLE_GENAI_USE_GCA:-}\${GOOGLE_GEMINI_BASE_URL:-}" ] || [ -f "\${GEMINI_CLI_HOME:-$HOME}/.gemini/oauth_creds.json" ] || [ -f "\${GEMINI_CLI_HOME:-$HOME}/.gemini/.env" ] || [ -f "\${GEMINI_CLI_HOME:-$HOME}/.gemini/gemini-credentials.json" ]; }`;
/** 在那边起 Gemini CLI 的 ACP（和本机一样的开关）。policy：请示规则的几行（gemini_policy.toml 去掉注释），写到那边的 ~/.animal_office/ 里再用 --policy 指过去。
 *  开头先报到：“pwd 那边的当前文件夹”“ok 那边的时间 家在哪”，或者为什么没起来（没装、没有 node、没登录、文件夹没了） */
export function launchGemini(to, { cwd, make = false, args, policy = [] }) {
  if (isWin(to)) return win.launchGemini(to, { cwd, make, args, policy });      // 那边是 Windows：PowerShell 版（2026-12-29）
  const say = w => `{ echo '${MARK} ${w}'; exit 0; }`, P = '"$HOME/.animal_office/gemini_policy.toml"';
  const all = `${args.map(q).join(' ')}${policy.length ? ` '--policy' ${P}` : ''}`;
  return [...(make ? [`mkdir -p ${qdir(cwd)}`] : []), `cd ${qdir(cwd)} 2>/dev/null || ${say('nocd')}`,
    GEMINI, `[ "$n" = nonode ] && ${say('nonode')}`, `[ -z "$c" ] && ${say('nogemini')}`, `${GEMLOGIN} || ${say('nogemlogin')}`,
    ...(policy.length ? [`mkdir -p "$HOME/.animal_office" && printf '%s\\n' ${policy.map(q).join(' ')} > ${P}`] : []),
    `echo '${MARK}' pwd "$PWD"`, `echo '${MARK}' ok $(date +%s) "$HOME"`, `if [ -n "$n" ]; then exec "$n" "$c" ${all}; else exec "$c" ${all}; fi`].join('; ');
}

/** 那边的 OpenCode 在哪（2026-12-29）：PATH、官方安装脚本（~/.opencode/bin）、npm 全局（~/.npm-global）、~/.local/bin、/usr/local/bin、Homebrew、nvm、bun……登录 shell 里才有的也找得到。
 *  npm 装的 opencode 命令直接就是程序本身（安装时把那个系统的程序放进 opencode-ai/bin），不用 node；安装时跳过了那一步、命令还是脚本的，到包里的 opencode-<系统>-<芯片>/bin/opencode 找。放进 $c */
export const OPENCODE = `w=; command -v timeout >/dev/null 2>&1 && w='timeout 15'; c=$(command -v opencode 2>/dev/null); for x in "$HOME/.opencode/bin/opencode" "$HOME/.npm-global/bin/opencode" "$HOME/.local/bin/opencode" /usr/local/bin/opencode /opt/homebrew/bin/opencode "$HOME"/.nvm/versions/node/*/bin/opencode "$HOME/.bun/bin/opencode"; do [ -z "$c" ] && [ -x "$x" ] && c=$x; done; [ -z "$c" ] && c=$($w "\${SHELL:-sh}" -lic 'command -v opencode' </dev/null 2>/dev/null | tail -n 1); [ -x "$c" ] || c=; if [ -n "$c" ]; then r=$(readlink -f "$c" 2>/dev/null || echo "$c"); case "$(head -c 2 "$r" 2>/dev/null)" in '#!') p=$(dirname "$(dirname "$r")"); for y in "$p"/node_modules/opencode-[ldw]*/bin/opencode "$p"/../opencode-[ldw]*/bin/opencode; do [ "$y" != "$r" ] && [ -x "$y" ] && { c=$y; break; }; done;; esac; fi`;      // 包名是 opencode-linux-…、opencode-darwin-…、opencode-windows-…（不要配上 opencode-ai 自己）
/** 在那边起 OpenCode 的 ACP（`opencode acp`，和本机一样的开关：不读写给 Claude 的说明、不带插件、不自动更新；设置用 OPENCODE_CONFIG_CONTENT 带过去）。
 *  开头先报到：“pwd 那边的当前文件夹”“ok 那边的时间 家在哪”，或者为什么没起来（没装、文件夹没了）。OpenCode 的免费模型不用登录，所以不查登录 */
export function launchOpenCode(to, { cwd, make = false, args = ['acp'], config = {} }) {
  if (isWin(to)) return win.launchOpenCode(to, { cwd, make, args, config });      // 那边是 Windows：PowerShell 版（2026-12-29）
  const say = w => `{ echo '${MARK} ${w}'; exit 0; }`;
  return [...(make ? [`mkdir -p ${qdir(cwd)}`] : []), `cd ${qdir(cwd)} 2>/dev/null || ${say('nocd')}`,
    OPENCODE, `[ -z "$c" ] && ${say('noopencode')}`,
    `export OPENCODE_DISABLE_CLAUDE_CODE=1 OPENCODE_PURE=1 OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_CONFIG_CONTENT=${q(JSON.stringify({ share: 'disabled', autoupdate: false, ...config }))}`,
    `echo '${MARK}' pwd "$PWD"`, `echo '${MARK}' ok $(date +%s) "$HOME"`, `exec "$c" ${args.map(q).join(' ')}`].join('; ');
}
WHY.noopencode = tt('那边没有找到 OpenCode：在那台电脑上装好（curl -fsSL https://opencode.ai/install | bash，或者 npm install -g opencode-ai）');

/** 玩家的 ssh 设置里已经写好的名字，给输入框做提示。只看 Host 那一行 */
export function known(file = path.join(os.homedir(), '.ssh', 'config')) {
  let s = ''; try { s = fs.readFileSync(file, 'utf8'); } catch { return []; }
  return [...new Set(s.split(/\r?\n/).flatMap(l => { const m = /^\s*Host[\s=]+(.+)$/i.exec(l); return m ? m[1].trim().split(/\s+/) : []; }).filter(okHost))].slice(0, 30);
}
/** 这台电脑上装了哪些 WSL。只问名字，不会把它们启动起来 */
export const distros = () => new Promise(ok => {
  if (process.platform !== 'win32') return ok([]);
  execFile('wsl.exe', ['-l', '-q'], { windowsHide: true, timeout: 8000, env: { ...process.env, WSL_UTF8: '1' } }, (e, out) => ok(e ? [] : String(out).split(/\r?\n/).map(s => s.trim()).filter(s => okDistro(s) && !/^docker-desktop/.test(s)).slice(0, 8)));
});
