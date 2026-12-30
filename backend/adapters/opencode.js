// OpenCode 的员工。启动的是原版 OpenCode（装在本项目里，或者你自己装的那个），账号和密钥都由它自己管，这里不读。
// 不登录也能用它的免费模型；你在 OpenCode 里配好的其他厂家，招人时在"更多"里选。
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { randomUUID } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import readline from 'node:readline';
import * as acp from './acp.js';
import { tt, N } from '../lang.js';
import { dirs, first, customOf } from '../tools_find.js';
import { isFar, open as farOpen, launchOpenCode, MARK, WHY, explain as farExplain } from '../far.js';

const LOCAL = fileURLToPath(new URL('../node_modules/opencode-ai/bin/opencode.exe', import.meta.url));      // 各个系统上都叫这个名字
export const MISSING = N('没有找到 OpenCode。在 agent_office/backend 里运行一次 npm install 就会装上。');
export const words = { hint: N('用户提到同事，或者要你把活交给别人时：用 office_staff 看名单，用 office_assign 派给 ta，做完会把结果交回来；只是带一句话，用 office_note。'),
  staff: N('office_staff 工具'), assign: N('office_assign 工具'), helper: N('task 工具'), note: N('新建或修改文本文件（包括 svg）时用 write 或 edit 工具，不要用命令去写。') };

/** 这几个文件夹里的 OpenCode：Scoop、Chocolatey、官方安装脚本（~/.opencode/bin）是 opencode(.exe)；npm 全局装的真身在 node_modules/opencode-ai/bin 下面 */
export function openCodeIn(ds) {
  const exe = process.platform === 'win32' ? 'opencode.exe' : 'opencode';
  return first(ds.flatMap(d => [path.join(d, exe), path.join(d, 'node_modules', 'opencode-ai', 'bin', exe), path.join(d, '..', 'lib', 'node_modules', 'opencode-ai', 'bin', exe)]));
}
/** 你自己装了就用你的（对话存在同一个地方，版本要一致），没装就用项目里的。OPENCODE_BIN、玩家指定的、常见装法（见 tools_find.js） */
export function findOpenCode() {
  if (process.env.OPENCODE_BIN) return process.env.OPENCODE_BIN;
  return customOf('opencode') || openCodeIn(dirs()) || (process.env.OFFICE_NOLOCAL === '1' ? null : first([LOCAL]));      // OFFICE_NOLOCAL=1：测试时当作项目里没带 OpenCode
}
/** 不读你写给 Claude 的说明和技能（不然会发给别家的模型），不带插件，不自动更新 */
export const env = (config = {}) => ({ ...Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith('OFFICE_'))),
  OPENCODE_DISABLE_CLAUDE_CODE: '1', OPENCODE_PURE: '1', OPENCODE_DISABLE_AUTOUPDATE: '1', OPENCODE_CONFIG_CONTENT: JSON.stringify({ share: 'disabled', autoupdate: false, ...config }) });

/** 自己文件夹里随便写；别人的项目里（careful）改文件也要先问。没提到的工具（你自己装的外接工具）一律先问 */
export function config({ model, careful, persona }) {
  const ask = 'ask', allow = 'allow';
  return { ...(model ? { model, small_model: model } : {}), ...(persona ? { instructions: [persona] } : {}), experimental: { mcp_timeout: 86400e3 },
    permission: { '*': ask, read: { '*': allow, '*.env': ask, '*.env.*': ask, '*.env.example': allow }, glob: allow, grep: allow, list: allow, lsp: allow, skill: allow, task: allow, todowrite: allow, todoread: allow, question: 'deny',
      edit: careful ? ask : allow, bash: ask, webfetch: ask, websearch: ask, codesearch: ask, external_directory: ask, doom_loop: ask, 'office_*': allow } };
}
const launch = (more = {}) => { const bin = findOpenCode(); if (!bin) throw new Error(tt(MISSING)); return { bin, args: ['acp'], name: 'OpenCode', ...more }; };

/** 在远程电脑 / WSL 上（2026-12-29）：ssh 过去起那边自己装好的 OpenCode（`opencode acp`），之后输入输出就是 ACP，和远程 Gemini 一样（见 gemini.js 的 farLaunch）。
 *  那边先报到（pwd：真实文件夹，ACP 要完整路径；ok：那边的时间、家），没装、文件夹没了就说清楚。
 *  start：怎么连过去（测试时换成本机的假程序）；arrived(那边的时间, 家)：到了，之后动过的文件才算 ta 做的（拿回文件用） */
function farLaunch(to, { cwd, make = false, config: c = {}, start = farOpen, arrived = () => {} }, more = {}) {
  let there = false, why = '', pwd = '', got;
  const where = new Promise(ok => (got = ok));
  const proc = start(to, launchOpenCode(to, { cwd, make, config: c }));
  readline.createInterface({ input: proc.stdout }).on('line', line => {
    if (there) return;
    const [mark, how, ...rest] = line.split(' '); if (mark !== MARK) return;
    if (how === 'pwd') pwd = rest.join(' ');
    else if (how === 'ok') { there = true; arrived(Number(rest[0]) || 0, rest.slice(1).join(' ')); got(pwd || cwd); }
    else why = tt('{1}（{name}）', { 1: WHY[how] ?? how, name: to.name });
  });
  proc.on('close', () => got(cwd));
  return { ...more, bin: 'ssh', args: [], name: `OpenCode（${to.name}）`, env: {}, proc, where: () => where, mcpServers: [],
    explain: text => why || (!there ? tt('没能连上 {name}：{1}', { name: to.name, 1: farExplain(String(text)) }) : text) };
}

export const run = (job, emit) => acp.run(job, emit, j => {
  if (isFar(j.place)) {                                        // 远程：人设没地方放文件，新对话的第一句前面带上；那边没有公司的工具，先说一声（和远程 Gemini 一样）
    const alone = j.agent && !j.sessionId ? tt('（这次在远程电脑上干活，没有看名单、派活、带话的工具，活自己做完。）') + '\n\n' : '';
    return farLaunch(j.place, { cwd: j.cwd, make: !!j.make, config: config({ ...j, persona: '' }), start: j.open ?? farOpen, arrived: (at, home) => emit({ type: 'arrived', at, home }) },
      { options: { model: j.model, effort: j.effort }, prompt: x => alone + (x.persona && !x.sessionId ? `${x.persona}\n\n---\n\n${x.prompt}` : x.prompt) });
  }
  const persona = j.persona ? path.join(os.tmpdir(), `agent_office_${randomUUID()}.md`) : ''; if (persona) fs.writeFileSync(persona, j.persona);
  return launch({ env: env(config({ ...j, persona })), options: { model: j.model, effort: j.effort }, done: () => persona && fs.rm(persona, { force: true }, () => {}) });
});
export const open = o => acp.open({ ...launch({ env: env() }), ...o });
/** 连到远程电脑上的 OpenCode，只为了问以前的对话（session/list、session/load，见 opencode_history.js）。返回 { link, where }；start 同上 */
export function openFar(to, { start = farOpen, ...o } = {}) {
  const s = farLaunch(to, { cwd: '~', start });
  return { link: acp.open({ ...s, cwd: '~', ...o, closed: why => o.closed?.(s.explain(why)) }), where: s.where };
}

let cached = null;
/** 现在能用的模型：[{ id, name, free }]，免费的在前 */
export function models() {
  if (cached && Date.now() - cached.at < 600e3) return cached.list;
  const list = new Promise((yes, no) => execFile(launch().bin, ['models', '--verbose'], { env: env(), cwd: os.tmpdir(), windowsHide: true, timeout: 30000, maxBuffer: 32e6 }, (e, out) => (e ? no(new Error(tt('问不到模型名单：{1}', { 1: e.message.split('\n')[0] }))) : yes(readModels(out)))));
  cached = { at: Date.now(), list }; list.catch(() => { cached = null; }); return list;
}
export function readModels(text) {
  const got = [];
  for (const part of text.split(/^(?=[\w.-]+\/\S+\s*$)/m)) {
    const [, id, rest] = part.match(/^(\S+\/\S+)\s*([\s\S]*)$/) ?? []; if (!id) continue;
    let d = {}; try { d = JSON.parse(rest); } catch { /* 只有名字也行 */ }
    if (d.status && d.status !== 'active' && d.status !== 'beta' && d.status !== 'alpha') continue;
    got.push({ id, name: d.name || id.split('/').pop(), free: d.cost ? !d.cost.input && !d.cost.output : /free$/.test(id) });
  }
  return got.sort((a, b) => b.free - a.free || a.id.localeCompare(b.id));
}
