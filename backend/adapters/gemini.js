// Gemini 的员工。启动的是你自己装好、自己登录好的原版 Gemini CLI（npm i -g @google/gemini-cli），走它的 ACP 接口（gemini --acp）。
// 登录（Google 账号、API key、Vertex AI 都行）由它自己管，这里不读、不存、不转交。
// 请示：用一份自己的规则（gemini_policy.toml）让跑命令、上网、在别人项目里改文件都先来问，再按公司的规则决定问不问老板；
// Gemini 自己认定安全的只读命令（工作文件夹里的 ls、cat 这些）它会直接跑。
// 远程电脑 / WSL 上（2026-12-29）：ssh 过去起那边自己装好、登录好的 Gemini CLI（gemini --acp），ACP 走 ssh 的管道，请示、写的文件照旧；
// 请示规则写到那边的 ~/.animal_office/ 里。那边起不了这台电脑上的对讲机，ACP 也没有像 Codex dynamicTools 那样从管道问回来的工具，所以远程的 Gemini 员工暂时不能看名单、派活。
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import * as acp from './acp.js';
import { tt, N } from '../lang.js';
import { dirs, first, isFile, customOf } from '../tools_find.js';
import { isFar, open as farOpen, launchGemini, MARK, WHY, explain as farExplain } from '../far.js';

export const MISSING = N('没有找到 Gemini CLI。在终端里运行 npm install -g @google/gemini-cli 装上，然后点“重新找一遍”；装在别处的点“指定位置…”。个人 Google 账号从 2026 年 6 月起不能再用 Gemini CLI，要用 Gemini API key、Vertex AI 或公司的 Code Assist。');
export const LOGIN = N('Gemini CLI 还没有登录。个人 Google 账号从 2026 年 6 月起不能再用 Gemini CLI：设好 GEMINI_API_KEY（Google AI Studio 的 API key），或者用 Vertex AI、公司的 Code Assist 账号登录，就能派活，游戏不用重开。');
export const words = { hint: N('用户提到同事，或者要你把活交给别人时：用 office 的 staff 工具 看名单，用 office 的 assign 工具 派给 ta，做完会把结果交回来；只是带一句话，用 office 的 note 工具。'),
  staff: N('office 的 staff 工具'), assign: N('office 的 assign 工具'), helper: N('你自己的子 agent（invoke_agent）') };
const POLICY = fileURLToPath(new URL('./gemini_policy.toml', import.meta.url));

/** 这几个文件夹里的 Gemini CLI 入口。npm 全局装的：Windows 上 gemini.cmd 旁边的 node_modules/@google/gemini-cli/bundle/gemini.js；
 *  macOS / Linux 上 bin/gemini 是指过去的链接（或者在 ../lib/node_modules 下面） */
export function geminiIn(ds) {
  const win = process.platform === 'win32', rel = path.join('node_modules', '@google', 'gemini-cli', 'bundle', 'gemini.js');
  for (const d of ds) {
    const js = first([path.join(d, rel), path.join(d, '..', 'lib', rel)]);
    if (js) return js;
    if (!win && isFile(path.join(d, 'gemini'))) { try { return fs.realpathSync(path.join(d, 'gemini')); } catch { /* 坏链接 */ } }
  }
  return null;
}
/** 找 Gemini CLI：返回它的入口（.js 用 Node 跑；别的直接跑）。GEMINI_BIN、玩家指定的、常见装法（见 tools_find.js） */
export function findGemini() {
  if (process.env.GEMINI_BIN) return process.env.GEMINI_BIN;
  return customOf('gemini_cli') || geminiIn(dirs());
}
/** 登录过没有：只看有没有登录留下的文件、有没有设密钥的环境变量，不打开、不读里面的内容 */
export function loggedIn(env = process.env) {
  if (['GEMINI_API_KEY', 'GOOGLE_API_KEY', 'GOOGLE_GENAI_USE_VERTEXAI', 'GOOGLE_GENAI_USE_GCA', 'GOOGLE_GEMINI_BASE_URL'].some(k => env[k])) return true;
  const dir = path.join(env.GEMINI_CLI_HOME || os.homedir(), '.gemini');
  return ['oauth_creds.json', '.env', 'gemini-credentials.json'].some(f => fs.existsSync(path.join(dir, f)));
}
/** 工具名藏在编号的前半截（write_file__…），参数不给，从标题、位置、改动里拼出来；换成 acp.toolOf 认得的名字 */
const NAMES = { write_file: 'write', replace: 'edit', read_file: 'read', read_many_files: 'read', list_directory: 'list', glob: 'glob', grep_search: 'grep', search_file_content: 'grep',
  run_shell_command: 'bash', web_fetch: 'webfetch', google_web_search: 'websearch', write_todos: 'todowrite', invoke_agent: 'task' };
export function shape(u) {
  const raw = String(u.toolCallId ?? '').split('__')[0], name = NAMES[raw] ?? raw.replace(/^mcp_office_/, 'office_');
  const file = u.locations?.[0]?.path ?? u.content?.find(c => c.type === 'diff')?.path ?? '', diff = u.content?.find(c => c.type === 'diff'), title = String(u.title ?? '');
  const said = u.content?.find(c => c.type === 'content')?.content?.text ?? '';
  switch (NAMES[raw]) {
    case 'write': case 'edit': return { name, input: { filePath: file, content: diff?.newText } };
    case 'read': case 'list': return { name, input: { filePath: file || title } };
    case 'bash': return { name, input: { command: title, description: said.match(/\]\s*\((.*)\)\s*$/s)?.[1] } };
    case 'websearch': return { name, input: { query: title.match(/:\s*"(.*)"\s*$/s)?.[1] ?? title } };
    case 'webfetch': return { name, input: { url: title.match(/https?:\/\/\S+/)?.[0] ?? title } };
    case 'glob': case 'grep': return { name, input: { pattern: title } };
  }
  return { name, input: {} };
}
/** 招人时选的档位写的是“家族”（flash-lite、flash、pro）：挑现在能用的里面对得上的，没有就交给它自己选（auto） */
export function pickModel(have, want) {
  if (have.includes(want)) return want;
  const fit = have.filter(m => m.includes(want) && (want.includes('lite') || !m.includes('lite'))).sort().reverse();
  return fit[0] ?? (have.includes('auto') ? 'auto' : null);
}
/** 不给员工看这台电脑上别的 GEMINI_ / GOOGLE_ 以外的公司变量（OFFICE_KEY 这些） */
const env = () => Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith('OFFICE_')));
const launch = (more = {}) => {
  const bin = findGemini(); if (!bin) throw new Error(tt(MISSING));
  const js = /\.[cm]?js$/i.test(bin);
  // --skip-trust：只信这一次的工作文件夹（不信就不接公司的工具）；--policy：用我们的请示规则（见 gemini_policy.toml）
  return { bin: js ? process.execPath : bin, args: [...(js ? [bin] : []), '--acp', '--skip-trust', '--policy', POLICY], name: 'Gemini CLI', env: env(), ...more };
};
const explain = text => (/api key is missing|not configured|authenticat|login required|oauth|credentials/i.test(text) ? tt(LOGIN) : text);
/** 请示规则去掉注释和空行，远程时写到那边去 */
export const policyLines = () => fs.readFileSync(POLICY, 'utf8').split(/\r?\n/).filter(l => l.trim() && !l.trim().startsWith('#'));

/** 在远程电脑 / WSL 上：ssh 过去起那边的 Gemini CLI。那边先报到（pwd：真实文件夹；ok：那边的时间、家），之后输入输出就是 ACP。
 *  start：怎么连过去（测试时换成本机的假程序）；arrived(那边的时间, 家)：到了，之后动过的文件才算 ta 做的（拿回文件用） */
function farLaunch(job, more, arrived) {
  const to = job.place, start = job.open ?? farOpen; let there = false, why = '', pwd = '', got;
  const where = new Promise(ok => (got = ok));
  const proc = start(to, launchGemini(to, { cwd: job.cwd, make: !!job.make, args: ['--acp', '--skip-trust'], policy: policyLines() }));
  readline.createInterface({ input: proc.stdout }).on('line', line => {
    if (there) return;
    const [mark, how, ...rest] = line.split(' '); if (mark !== MARK) return;
    if (how === 'pwd') pwd = rest.join(' ');
    else if (how === 'ok') { there = true; arrived(Number(rest[0]) || 0, rest.slice(1).join(' ')); got(pwd || job.cwd); }
    else why = tt('{1}（{name}）', { 1: WHY[how] ?? how, name: to.name });
  });
  proc.on('close', () => got(job.cwd));
  return { ...more, bin: 'ssh', args: [], name: `Gemini CLI（${to.name}）`, env: {}, proc, where: () => where, mcpServers: [],
    explain: text => why || (!there ? tt('没能连上 {name}：{1}', { name: to.name, 1: farExplain(String(text)) }) : explain(text)) };
}

export const run = (job, emit) => acp.run(job, emit, j => {
  const far = isFar(j.place), alone = far && j.agent && !j.sessionId ? tt('（这次在远程电脑上干活，没有看名单、派活、带话的工具，活自己做完。）') + '\n\n' : '';
  const more = {
    options: { model: j.model }, shape, pickModel, explain, load: 'session/load',
    mode: j.careful ? 'default' : 'autoEdit',                    // 自己的文件夹里改文件不用问；别人的项目里每次都问（见 gemini_policy.toml）
    prompt: x => alone + (x.persona && !x.sessionId ? `${x.persona}\n\n---\n\n${x.prompt}` : x.prompt),     // 人设：Gemini 没有单独放说明的地方，新对话的第一句前面带上
  };
  return far ? farLaunch(j, more, (at, home) => emit({ type: 'arrived', at, home })) : launch(more);
});
