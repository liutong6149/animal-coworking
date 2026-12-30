// 和本机的 Codex 说话。用的是它自带的 app-server（官方给自定义界面准备的接口，走标准输入输出）。
// 启动的是用户自己装好、自己登录好的原版 Codex；登录信息由 Codex 自己管，这里不读、不存、不转交。
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { connect } from './stdio_rpc.js';
import readline from 'node:readline';
import { open as farOpen, launchCodex, MARK, WHY, explain } from '../far.js';
import { tt, N } from '../lang.js';
import { dirs, first, customOf, wingetFind, subdirs } from '../tools_find.js';

let found = null;
/** 这几个文件夹里的 Codex 命令行版。独立下载、WinGet 链接、Scoop 的是 codex.exe；
 *  npm 全局装的（npm i -g @openai/codex）命令是 codex.cmd（跑的是 node 脚本），真身在
 *  node_modules/@openai/codex/node_modules/@openai/codex-win32-x64/vendor/x86_64-pc-windows-msvc/bin/codex.exe（0.180 是这样，2026-12-29 装过看的；
 *  有的 npm 会把平台包摆到上一层 node_modules/@openai/ 下面，老版本在 @openai/codex/vendor/<平台>/codex/ 下面，都找） */
export function codexIn(ds) {
  const win = process.platform === 'win32', exe = win ? 'codex.exe' : 'codex', arm = process.arch === 'arm64';
  const mine = v => (arm ? /aarch64|arm64/ : /x86_64|x64/).test(v);
  const list = [];
  for (const d of ds) {
    list.push(path.join(d, exe));
    for (const base of [path.join(d, 'node_modules', '@openai', 'codex', 'node_modules', '@openai'), path.join(d, 'node_modules', '@openai'), path.join(d, '..', 'lib', 'node_modules', '@openai', 'codex', 'node_modules', '@openai')])
      for (const pkg of subdirs(base).filter(n => n.startsWith('codex')).sort((a, b) => mine(b) - mine(a)))
        for (const v of subdirs(path.join(base, pkg, 'vendor')).sort((a, b) => mine(b) - mine(a)))
          list.push(path.join(base, pkg, 'vendor', v, 'bin', exe), path.join(base, pkg, 'vendor', v, 'codex', exe));
  }
  return first(list);
}
/** 找 Codex：环境变量 CODEX_BIN、玩家指定的、命令行版（常见装法见 tools_find.js、WinGet 的包文件夹），最后才是桌面版自带的那个。
 *  先用命令行版（用户自己 `codex login`）：OpenAI 的文档写着“本机的、开源的程序用 Codex app-server 加用户自己的登录可以继续用，
 *  建议以后换成 Sign in with ChatGPT；商业的、托管的从来不允许”（learn.chatgpt.com/docs/app-server，2026-12-29 查），
 *  没有区分桌面版自带的和命令行版；但桌面版里那个是它的内部零件，位置跟着更新变、也没有文档说能给别的程序用，所以只当后备。
 *  （桌面版更新后文件夹名会变，所以每次都确认还在不在） */
export function findCodex() {
  if (process.env.CODEX_BIN) return process.env.CODEX_BIN;
  if (customOf('codex')) return customOf('codex');
  if (found && fs.existsSync(found)) return found;
  const cli = codexIn(dirs()) || wingetFind('OpenAI.Codex', n => /^codex(-(x86_64|aarch64)-pc-windows-msvc)?\.exe$/i.test(n));
  if (cli) return (found = cli);
  const list = [];
  if (process.platform === 'win32' && process.env.OFFICE_NOREG !== '1') try {
    const reg = execFileSync('reg', ['query', 'HKCU\\Software\\Classes\\Local Settings\\Software\\Microsoft\\Windows\\CurrentVersion\\AppModel\\Repository\\Packages'], { encoding: 'utf8', windowsHide: true, maxBuffer: 8e6 });
    const ver = s => s.match(/_([\d.]+)_/)[1].split('.').map(n => n.padStart(8, '0')).join('.');
    const names = [...reg.matchAll(/\\(OpenAI\.Codex_[\d.]+_(?:x64|arm64)__\w+)\s*$/gm)].map(m => m[1]).sort((a, b) => ver(b).localeCompare(ver(a)));
    list.push(...names.map(n => path.join(process.env.ProgramFiles ?? 'C:\\Program Files', 'WindowsApps', n, 'app', 'resources', 'codex.exe')));
  } catch { /* 没装桌面版 */ }
  if (process.platform === 'darwin') for (const app of ['/Applications/Codex.app', path.join(os.homedir(), 'Applications', 'Codex.app')])      // Mac 桌面版（包里的位置没有真机验证过）
    list.push(...['Contents/Resources/codex', 'Contents/Resources/bin/codex', 'Contents/MacOS/codex'].map(f => path.join(app, f)));
  return (found = list.find(f => fs.existsSync(f)) ?? null);
}
/** 重新找一遍时把记住的忘掉 */
export const forgetCodex = () => { found = null; };
export const MISSING = N('没有找到 Codex 命令行版。在终端里运行 npm install -g @openai/codex（或者用官方安装包）装上，再运行一次 codex login 登录。');
// 员工用不着的能力：控制电脑、控制浏览器、你自己装的插件
const OFF = ['plugins', 'apps', 'computer_use', 'browser_use', 'browser_use_external', 'in_app_browser'];

/** 开一条连接。note(方法, 参数) 收通知；ask(方法, 参数) 回答 Codex 的提问，返回结果或抛错。
 *  far：在远程电脑 / WSL 上（2026-12-29）：ssh 过去起那边自己装好、登录好的 Codex，输入输出走 ssh 的管道，别的都一样；
 *  那边先报到（arrived(那边的时间, 家在哪)），没装、没登录、文件夹没了就说清楚。make：ta 自己的文件夹，没有就建；home：那边的 CODEX_HOME；
 *  start：怎么连过去（测试时换成本机的假程序）。experimental：要用 Codex 还在试验的接口（远程员工的公司工具用 dynamicTools） */
export function open({ cwd, env = process.env, note, ask, closed, far = null, make = false, home = '', arrived = () => {}, start = farOpen, experimental = false }) {
  const args = ['app-server', ...OFF.flatMap(f => ['--disable', f])];
  let proc = null, why = '', there = !far;
  if (far) {
    proc = start(far, launchCodex(far, { cwd, make, args, home }));
    readline.createInterface({ input: proc.stdout }).on('line', line => {
      if (there) return;
      const [mark, how, at, ...rest] = line.split(' '), h = rest.join(' '); if (mark !== MARK) return;      // 家目录可能带空格
      if (how === 'ok') { there = true; arrived(Number(at) || 0, h ?? ''); } else why = tt('{1}（{name}）', { 1: WHY[how] ?? how, name: far.name });
    });
  }
  const bin = far ? 'ssh' : findCodex(); if (!bin) throw new Error(tt(MISSING));
  const link = connect(bin, args, { cwd, env, name: far ? `Codex（${far.name}）` : 'Codex', note, ask, proc,
    closed: w => closed(why || (far && !there ? tt('没能连上 {name}：{1}', { name: far.name, 1: explain(String(w)) }) : w)) });
  const ready = link.call('initialize', { clientInfo: { name: 'agent_office', title: '动物工友会', version: '1' }, capabilities: experimental ? { experimentalApi: true } : null }).then(() => link.tell('initialized'));
  ready.catch(() => {});
  return { ...link, call: async (method, params) => { await ready; return link.call(method, params); } };
}

export const budget = r => {
  const w = [r?.primary, r?.secondary].filter(Boolean), pick = f => { const x = w.find(f); return x ? x.usedPercent / 100 : null; };
  const full = w.filter(x => x.usedPercent >= 100).sort((a, b) => (b.resetsAt ?? 0) - (a.resetsAt ?? 0))[0], out = !!full || !!r?.rateLimitReachedType;      // 用完了：等最晚的那个窗口重置
  return { type: 'budget', fiveHour: pick(x => x.windowDurationMins <= 600), sevenDay: pick(x => x.windowDurationMins > 600), out, until: out ? ((full ?? r?.primary)?.resetsAt ?? 0) * 1000 || null : null };
};
