// 这台电脑上装了哪几家、登录了没有。只看程序在不在，再问它自己一句"登录了吗"（只看退出码），不读账号，也不替人登录。
// 找不到的，玩家可以在招人面板里自己指定程序在哪（pick），核对能运行（verify）后记在这台电脑的 tools.json；也能“重新找一遍”（rescan）。
import fs from 'node:fs';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { findClaude, claudeIn } from './adapters/claude_code.js';
import { findCodex, codexIn, forgetCodex } from './adapters/codex_link.js';
import { findOpenCode, openCodeIn } from './adapters/opencode.js';
import { findGemini, geminiIn, loggedIn as geminiLogged, MISSING as GEMINI_MISSING, LOGIN as GEMINI_LOGIN } from './adapters/gemini.js';
import { setCustom, forget, isFile } from './tools_find.js';
import { N, tt } from './lang.js';

const TOOLS = {
  claude_code: { find: findClaude, in: claudeIn, name: 'Claude Code', file: 'claude.exe', ask: ['auth', 'status'], get: N('这台电脑上没有找到 Claude Code。装好、在里面登录一次以后点“重新找一遍”；装在别处的点“指定位置…”。'), login: N('Claude Code 还没有登录。打开终端，输入 claude，按提示登录一次就能派活，游戏不用重开。') },
  codex: { find: findCodex, in: codexIn, name: 'Codex', file: 'codex.exe', ask: ['login', 'status'], get: N('这台电脑上没有找到 Codex 命令行版。装好（npm install -g @openai/codex）、运行一次 codex login 以后点“重新找一遍”；装在别处的点“指定位置…”。'), login: N('Codex 还没有登录。打开 Codex 登录一次就能派活，游戏不用重开。') },
  opencode: { find: findOpenCode, in: openCodeIn, name: 'OpenCode', file: 'opencode.exe', get: N('这台电脑上没有找到 OpenCode。装好以后点“重新找一遍”（免费模型不用登录）；装在别处的点“指定位置…”。') },      // 不登录也有免费模型
  gemini_cli: { find: findGemini, in: geminiIn, name: 'Gemini CLI', file: 'gemini.cmd', js: true, get: GEMINI_MISSING, check: geminiLogged, login: GEMINI_LOGIN },      // 没有“登录了吗”的命令：看登录留下的文件在不在
};
export const toolName = runtime => TOOLS[runtime]?.name ?? runtime;
/** 没装的标成 missing，招人时选不了。OFFICE_NOTOOLS=1：测试时假装一家都没装 */
export const present = (deps, tools = TOOLS) => deps.map(d => (!d.available || !tools[d.runtime] || (process.env.OFFICE_NOTOOLS !== '1' && tools[d.runtime].find()) ? d : { ...d, available: false, missing: true, how: tools[d.runtime].get }));
/** 没登录返回该怎么登录，登录了或者问不出来返回 '' */
export const logged = (d, tools = TOOLS) => new Promise(ok => {
  const t = tools[d.runtime];
  if (d.available && t?.check) return ok(!t.find() || t.check() ? '' : t.login);
  const bin = d.available && t?.ask && t.find(); if (!bin) return ok('');
  execFile(bin, t.ask, { windowsHide: true, timeout: 15000 }, e => ok(e?.code === 1 ? t.login : ''));      // 1 是明确说没登录；别的（太旧、不认识这个命令）不乱说
});

/** 重新找一遍：PATH 从注册表再读一次、记住的忘掉 */
export const rescan = () => { forget(); forgetCodex(); };

/** 玩家指定的程序记在这台电脑的 tools.json（不进存档：是这台电脑的路径）。读进来交给 tools_find；文件没了的当没指定 */
export function loadPicked(file) {
  let map = {}; try { map = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { /* 还没指定过 */ }
  map = Object.fromEntries(Object.entries(map ?? {}).filter(([k, v]) => TOOLS[k] && typeof v === 'string' && isFile(v)));
  setCustom(map); return map;
}
function savePicked(file, map) { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, JSON.stringify(map, null, 1)); setCustom(map); }

/** 玩家选的文件换成真正要跑的：选了 npm 放的 codex.cmd / gemini.cmd、或者程序所在的文件夹也认，顺着找到真身 */
export function resolvePick(runtime, file, tools = TOOLS) {
  const t = tools[runtime]; if (!t) return { error: tt('不认识这一家') };
  if (typeof file !== 'string' || !path.isAbsolute(file)) return { error: tt('要选一个程序文件') };
  let st = null; try { st = fs.statSync(file); } catch { return { error: tt('这个文件不存在') }; }
  const win = process.platform === 'win32', ext = path.extname(file).toLowerCase();
  if (st.isDirectory()) {
    const ds = /\.app$/i.test(file) ? ['Contents/Resources', 'Contents/Resources/bin', 'Contents/MacOS'].map(d => path.join(file, d)) : [file];      // Mac 上选了 Codex.app 这种程序包：在包里面找（没有真机验证过）
    const f = t.in(ds); return f ? { file: f } : { error: tt('这个文件夹里没有找到 {name}', { name: t.name }) };
  }
  if (t.js && ext === '.js') return { file };
  if (win ? ext === '.exe' : !['.cmd', '.ps1', '.bat'].includes(ext)) return { file };
  const f = t.in([path.dirname(file)]);                       // .cmd、.ps1 这些是 npm 放的转接：真身在旁边的 node_modules 里
  return f ? { file: f } : { error: win ? tt('要选 {file}（或者 npm 装的那个 .cmd）', { file: t.js ? 'gemini.js' : t.file }) : tt('要选能直接运行的程序') };
}

/** 核对选的程序真能跑：问一句 --version，返回 { ok, version } 或 { ok: false, error } */
export const verify = (runtime, file, tools = TOOLS) => new Promise(ok => {
  const t = tools[runtime], js = /\.[cm]?js$/i.test(file);
  const no = message => ok({ ok: false, error: tt('{name} 运行不起来：{message}', { name: t?.name ?? runtime, message: String(message).trim().split('\n')[0].slice(0, 160) }) });
  try {
    execFile(js ? process.execPath : file, [...(js ? [file] : []), '--version'], { windowsHide: true, timeout: 20000 }, (e, out, err) => {
      if (e) return no(e.killed ? tt('太久没有回应') : err || e.message);
      ok({ ok: true, version: String(out || err || '').trim().split('\n')[0].slice(0, 80) });
    });
  } catch (e) { no(e.message); }                             // 根本不是程序（比如空文件）：Windows 上当场就报错
});

/** 记下玩家指定的位置（file 空着就是不要了，回到自动找）。返回 { ok, file, version } 或 { ok: false, error } */
export async function pick(store, runtime, file, tools = TOOLS) {
  const map = loadPicked(store);
  if (!file) { delete map[runtime]; savePicked(store, map); return { ok: true, file: '' }; }
  const r = resolvePick(runtime, file, tools); if (r.error) return { ok: false, error: r.error };
  const v = await verify(runtime, r.file, tools); if (!v.ok) return v;
  map[runtime] = r.file; savePicked(store, map);
  return { ok: true, file: r.file, version: v.version };
}
