// 找各家的程序装在哪：Claude Code、Codex、Gemini CLI、OpenCode 都从这里找。
// 先看玩家自己指定的（游戏里“指定位置…”，记在这台电脑的 tools.json），再看环境变量，最后按常见装法一个个找：
// npm 全局装的、官方安装脚本、WinGet、Scoop、Chocolatey……
// 打包版游戏双击启动，PATH 是启动那一刻的：玩家开着游戏装完，PATH 里还没有新的。所以 Windows 上再从注册表读一遍最新的 PATH。
// Mac（2026-12-29 加，没有真机验证过）：从“访达”双击打开的程序只拿到很短的 PATH（/usr/bin:/bin…），Homebrew、npm 装的都不在里面，
// 所以问一下用户的登录 shell（zsh -ilc）它的 PATH 是什么，再加上 Homebrew、npm、nvm、Volta 这些常见位置。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const win = process.platform === 'win32';
let custom = {}, fresh = null, shell = null;

/** 玩家指定的：{runtime: 路径} */
export const setCustom = map => { custom = { ...(map ?? {}) }; };
export const customOf = runtime => custom[runtime] ?? '';
/** 重新找一遍时：注册表里的 PATH 再读一次 */
export const forget = () => { fresh = null; shell = null; };

/** 注册表里现在的 PATH（用户的 + 系统的），%变量% 展开 */
function regPath() {
  if (!win || process.env.OFFICE_NOREG === '1') return [];          // OFFICE_NOREG=1：测试时不看这台电脑的注册表
  if (fresh) return fresh;
  const read = key => { try { return execFileSync('reg', ['query', key, '/v', 'Path'], { encoding: 'utf8', windowsHide: true, timeout: 5000 }).match(/Path\s+REG_(?:EXPAND_)?SZ\s+(.*)/i)?.[1]?.trim() ?? ''; } catch { return ''; } };
  const raw = [read('HKCU\\Environment'), read('HKLM\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment')].join(';');
  fresh = raw.split(';').map(d => d.trim().replace(/%([^%]+)%/g, (m, k) => process.env[k] ?? process.env[k.toUpperCase()] ?? m)).filter(d => d && !d.includes('%'));
  return fresh;
}

/** Mac / Linux：用户的登录 shell 里的 PATH（.zshrc、.zprofile 里加的都算）。问不出来就空着。没有真机验证过 */
function shellPath() {
  if (win || process.env.OFFICE_NOREG === '1') return [];
  if (shell) return shell;
  try {
    const out = execFileSync(process.env.SHELL || '/bin/zsh', ['-ilc', 'printf "__OFFICE_PATH__%s" "$PATH"'], { encoding: 'utf8', timeout: 5000, stdio: ['ignore', 'pipe', 'ignore'] });
    shell = (out.split('__OFFICE_PATH__').pop() ?? '').trim().split(':').filter(Boolean);
  } catch { shell = []; }
  return shell;
}
/** nvm 装的各个 Node 版本的 bin（新的在前） */
function nvmBins(home) {
  const root = path.join(process.env.NVM_DIR || path.join(home, '.nvm'), 'versions', 'node');
  return subdirs(root).sort((a, b) => b.localeCompare(a, 'en', { numeric: true })).map(v => path.join(root, v, 'bin'));
}
/** Mac：后台自己的 PATH 补全（员工跑命令也用得到 git、python 这些 Homebrew 装的）。Windows 不动 */
export function fixPath() {
  if (process.platform !== 'darwin') return;
  const have = (process.env.PATH ?? '').split(':').filter(Boolean), more = [...shellPath(), '/opt/homebrew/bin', '/opt/homebrew/sbin', '/usr/local/bin'];
  process.env.PATH = [...new Set([...have, ...more.filter(d => { try { return fs.statSync(d).isDirectory(); } catch { return false; } })])].join(':');
}

/** 要找的文件夹：PATH（现在的 + 注册表里最新的 / 登录 shell 里的）+ 常见装法的固定位置，去重 */
export function dirs(env = process.env) {
  const home = os.homedir(), app = env.APPDATA ?? path.join(home, 'AppData', 'Roaming'), local = env.LOCALAPPDATA ?? path.join(home, 'AppData', 'Local');
  const list = [...(env.PATH ?? env.Path ?? '').split(path.delimiter), ...regPath(), ...shellPath(),
    ...(win ? [path.join(app, 'npm'),                                            // npm 全局（默认）
      path.join(local, 'Microsoft', 'WinGet', 'Links'),                          // WinGet 装的命令行程序
      path.join(env.SCOOP ?? path.join(home, 'scoop'), 'shims'),                 // Scoop
      path.join(env.ChocolateyInstall ?? 'C:\\ProgramData\\chocolatey', 'bin'),  // Chocolatey
      path.join(env.ProgramFiles ?? 'C:\\Program Files', 'nodejs'),              // nvm-windows、装在 Node 自己文件夹里的 npm 全局
      path.join(local, 'Volta', 'bin')]
      : ['/opt/homebrew/bin', '/usr/local/bin', '/opt/local/bin',               // Homebrew（Apple 芯片 / Intel）、MacPorts
        path.join(home, '.npm-global', 'bin'), path.join(home, '.volta', 'bin'), ...nvmBins(home),      // npm 全局（改过 prefix 的）、Volta、nvm
        path.join(home, '.claude', 'local')]),                                   // Claude Code 以前的本地安装
    path.join(home, '.local', 'bin'),                                            // Claude Code 官方安装脚本
    path.join(home, '.opencode', 'bin'),                                         // OpenCode 官方安装脚本
    path.join(home, '.bun', 'bin')];
  const seen = new Set(), out = [];
  for (const d of list) { const k = win ? d.toLowerCase() : d; if (d && !seen.has(k)) { seen.add(k); out.push(d); } }
  return out;
}
export const isFile = f => { try { return fs.statSync(f).isFile(); } catch { return false; } };
export const first = list => list.find(isFile) ?? null;

/** WinGet 的包文件夹（Packages\<编号>_…）里叫 name 的程序：免安装的包不一定放链接 */
export function wingetFind(idPrefix, test) {
  if (!win) return null;
  const root = path.join(process.env.LOCALAPPDATA ?? path.join(os.homedir(), 'AppData', 'Local'), 'Microsoft', 'WinGet', 'Packages');
  let names = []; try { names = fs.readdirSync(root).filter(n => n.toLowerCase().startsWith(idPrefix.toLowerCase())); } catch { return null; }
  for (const n of names) {
    const walk = (d, depth) => { let es = []; try { es = fs.readdirSync(d, { withFileTypes: true }); } catch { return null; }
      for (const e of es) if (e.isFile() && test(e.name)) return path.join(d, e.name);
      if (depth > 0) for (const e of es) if (e.isDirectory()) { const r = walk(path.join(d, e.name), depth - 1); if (r) return r; }
      return null; };
    const r = walk(path.join(root, n), 2); if (r) return r;
  }
  return null;
}
/** 子文件夹（找不到就空） */
export const subdirs = d => { try { return fs.readdirSync(d, { withFileTypes: true }).filter(e => e.isDirectory()).map(e => e.name); } catch { return []; } };
