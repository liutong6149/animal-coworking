// 模拟模式：不花额度，按剧本走一遍各种活动，写文件时也像真的一样一点点出来。
// 任务里提到"文件夹/权限/网/新闻"会先举手请示；提到"派/分头/让大家"会派给两位有空的同事，再找一个临时帮手。
import fs from 'node:fs';
import path from 'node:path';
import { classify } from '../activity.js';
import { tt, N } from '../lang.js';
const PY = 'import numpy as np\n\ndef scan(kmax):\n    out = []\n    for k in range(kmax):\n        out.append((k, k ** 2))\n    return out\n\nfor row in scan(8):\n    print(*row)\n';
const SVG = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">
<rect width="400" height="300" fill="#cfe9ff"/><circle cx="330" cy="60" r="32" fill="#ffd76a"/>
<ellipse cx="200" cy="300" rx="260" ry="70" fill="#9ed67f"/><ellipse cx="200" cy="215" rx="78" ry="62" fill="#f4b26b"/>
<circle cx="200" cy="140" r="62" fill="#f4b26b"/><path d="M148 110 L150 58 L188 84 Z" fill="#f4b26b"/><path d="M252 110 L250 58 L212 84 Z" fill="#f4b26b"/>
<ellipse cx="200" cy="162" rx="30" ry="20" fill="#fff6e6"/><circle cx="176" cy="136" r="8" fill="#2b1c14"/><circle cx="224" cy="136" r="8" fill="#2b1c14"/>
<ellipse cx="200" cy="154" rx="7" ry="5" fill="#6b3f33"/><path d="M188 166 Q194 172 200 165 Q206 172 212 166" stroke="#6b3f33" stroke-width="3" fill="none"/>
</svg>\n`;
const REPORT = N('# 结果\n输出随 k 平方增长。\n下一步：换更大的范围再试一次。\n'), POEM = N('# 岁末灯火\n窗外的雪，把十二月写得很慢，\n键盘声却一直在赶路。\n我们在同一盏灯下，\n把各自的星光拼成地图。\n');
const STAFF = () => [                                       // 用的时候再生成：按那时的语言
  ['TodoWrite', {}, ''], ['Grep', { pattern: tt('火候') }, tt('notes.md:12: 小火慢炖\nnotes.md:40: 大火收汁')],
  ['Read', { file_path: 'notes.md' }, tt('# 笔记\n番茄先炒出汁，鸡蛋最后回锅。\n先做两人份，再加量。')],
  ['Write', { file_path: 'scan.py', content: PY }, 'ok'], ['Bash', { command: 'python scan.py', description: tt('跑参数扫描') }, '0 0\n1 1\n2 4\n3 9\n4 16\n5 25\n6 36\n7 49'],
  ['Write', { file_path: 'report.md', content: tt(REPORT) }, 'ok'],
  ['Write', { file_path: tt('小猫.svg'), content: SVG }, 'ok']];
const HELPER = () => [['Read', { file_path: 'notes.md' }, tt('# 笔记\n临时帮手也能看。')], ['Write', { file_path: 'poem.md', content: tt(POEM) }, 'ok']];

export const hears = true;
export function run({ prompt, cwd, call, agent }, emit, speed = Number(process.env.MOCK_MS ?? 3500)) {
  let stopped = false, n = 0; const timers = new Set();
  const wait = ms => new Promise(r => { const t = setTimeout(() => { timers.delete(t); if (!stopped) r(); }, ms); timers.add(t); });      // 停下后不再往下走
  const step = async ([tool, given, result], parent = null) => {
    const input = { ...given }, body = input.content ?? input.command ?? '', toolId = `m${++n}`;
    for (let k = 1; k <= 12; k++) { await wait(speed * .7 / 12); emit({ type: 'live', ...classify(tool, input), tool, parent, body: body.slice(0, body.length * k / 12) }); }
    if (input.content && cwd) { input.file_path = path.join(cwd, input.file_path); fs.writeFileSync(input.file_path, input.content); }
    emit({ type: 'activity', ...classify(tool, input), tool, toolId, parent, detail: body });
    emit({ type: 'tool_result', toolId, ok: true, text: result, parent });
    await wait(speed * .3);
  };
  const asking = async () => {
    const input = /网|新闻|web|news|online/i.test(prompt) ? { query: tt('今天的新闻') } : { file_path: path.resolve(cwd, tt('../../../../我的笔记/菜谱.md')) }, tool = input.query ? 'WebSearch' : 'Read', toolId = `m${++n}`;
    emit({ type: 'activity', ...classify(tool, input), tool, toolId, parent: null, detail: '' });
    const r = JSON.parse(await call('permission', { tool_name: tool, input, tool_use_id: toolId })); if (stopped) return;
    emit({ type: 'tool_result', toolId, ok: r.behavior === 'allow', text: r.behavior === 'allow' ? tt('（模拟）看到了内容') : r.message, parent: null });
  };
  const leading = async () => {
    await step(['TodoWrite', {}, '']);
    const free = (await call('staff', {})).split('\n').map(l => l.split('｜')).filter(l => l.at(-1) === tt('有空')).slice(0, 2);
    if (free.length) {
      const input = { jobs: free.map(l => ({ name: l[0], task: tt('{prompt}（{1}的部分）', { prompt, 1: l[1] }) })) };
      emit({ type: 'activity', ...classify('mcp__office__assign', input), tool: 'mcp__office__assign', toolId: `m${++n}`, parent: null, detail: '' });
      await call('assign', input); if (stopped) return;
    }
    emit({ type: 'activity', ...classify('Agent', { description: tt('写一首诗') }), tool: 'Agent', toolId: 'h1', parent: null, detail: '' });
    emit({ type: 'subagent_start', subId: 'h1', title: tt('写一首诗'), agentType: 'general-purpose', model: '', task: tt('写一首关于年末的诗') });
    for (const s of HELPER()) await step(s, 'h1');
    emit({ type: 'text', text: tt('诗写好了。'), parent: 'h1' }); emit({ type: 'tool_result', toolId: 'h1', ok: true, text: tt('诗写好了。'), parent: null });
    await wait(speed);
  };
  emit({ type: 'session', sessionId: 'mock', model: 'mock' });
  (async () => {
    if (agent?.delegate && call && /派|分头|让大家|delegate|split|everyone|team/i.test(prompt)) await leading();      // 英文版也认几个英文词
    else { if (call && /文件夹|权限|网|新闻|folder|permission|web|news|online/i.test(prompt)) await asking(); for (const s of STAFF()) await step(s); }
    if (!stopped) emit({ type: 'finished', ok: true, text: tt('（模拟）完成：{prompt}', { prompt }), ms: 0, denied: [] });
  })();
  return { stop: () => { if (stopped) return; stopped = true; for (const t of timers) clearTimeout(t); emit({ type: 'finished', ok: false, text: tt('已停止'), ms: 0, denied: [] }); } };
}
