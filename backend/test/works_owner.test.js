// 做过的东西归谁（2026-12-30，老板发现别人做的 PDF 挂到了另一位名下）：两位员工的对话文件夹是同一个上级文件夹（像 D:\work 这种很多项目的上一级），
// 只算有证据是 ta 做的——自己写的、发给老板的、自己跑的命令里或输出里提到而且是那时候才有的。共用的文件夹不扫；后来被别人改过的不算；只是看过的图不算。
// 名册里以前按老规则挂上去的，开门时按新规则过一遍，从清单上去掉（文件不删）。
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { Office } from '../office.js';
import * as history from '../history.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-owner-'));
const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 10)); } assert.fail(why); };
const D = { x: 1, z: 2, rot: 90 };

function world() {
  const shared = tmp(), root = tmp(), now = Date.now(), T = k => now + k * 1000, at = k => new Date(T(k)).toISOString();
  const put = (rel, k) => { const f = path.join(shared, rel); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, rel); fs.utimesSync(f, T(k) / 1000, T(k) / 1000); return f; };
  const line = (k, type, content) => JSON.stringify({ cwd: shared, timestamp: at(k), type, message: type === 'user' && typeof content === 'string' ? { content } : { content } });
  const use = (k, id, name, input) => line(k, 'assistant', [{ type: 'tool_use', id, name, input }]), res = (k, id, text) => line(k, 'user', [{ type: 'tool_result', tool_use_id: id, content: text }]);
  // 别人的项目 physics：B 写了 tex、编出 PDF、把 outline.pdf 发给了老板、画了 plot.png；old.png 是很早以前的
  const f = { tex: put('physics/next.tex', -100), pdf: put('physics/next.pdf', -98), outline: put('physics/outline.pdf', -50), plot: put('physics/plot.png', -80), old: put('physics/old.png', -86400 * 30), md: put('video/video.md', -30), clip: put('video/clip.mp4', -20) };
  const A = '11111111-aaaa-0444-8888-000000000001', B = '22222222-bbbb-0444-8888-000000000002';
  fs.mkdirSync(path.join(root, 'p'));
  // A：做视频的，对话跨了好几天；很早在 physics 里 ls 过（那时 outline.pdf 还没有，后来 B 才写的），看过 B 的图；自己在 video 里写了 md、做了 mp4
  fs.writeFileSync(path.join(root, 'p', `${A}.jsonl`), [line(-200, 'user', '做个视频'), use(-190, 'a1', 'Bash', { command: 'cd physics && ls' }), res(-189, 'a1', 'old.png next.tex outline.pdf'),
    use(-70, 'a2', 'Read', { file_path: f.plot }), use(-30, 'a3', 'Write', { file_path: f.md, content: '#' }), use(-21, 'a4', 'Bash', { command: 'cd video && ffmpeg -i x clip.mp4' }), res(-20, 'a4', 'wrote clip.mp4'), line(0, 'assistant', [{ type: 'text', text: '好了' }])].join('\n') + '\n');
  // B：做物理的
  fs.writeFileSync(path.join(root, 'p', `${B}.jsonl`), [line(-120, 'user', '写论文提纲'), use(-100, 'b1', 'Write', { file_path: f.tex, content: 'x' }), use(-99, 'b2', 'Bash', { command: 'cd physics && pdflatex next.tex' }), res(-98, 'b2', 'Output written on next.pdf'),
    use(-80, 'b3', 'Bash', { command: 'cd physics && python plot.py' }), res(-79, 'b3', 'saved plot.png'), use(-50, 'b4', 'SendUserFile', { files: [f.outline] })].join('\n') + '\n');
  const histories = { x: { get: id => { const h = history.find(id, root); return h && history.info(h); }, recent: () => [], works: (id, cwd) => history.works(id, cwd, root) } };
  return { shared, root, f, A, B, histories };
}
const office = (w, more = {}) => new Office({ employees: [], departments: [{ id: 'd', name: '丁部', runtime: 'x', available: true }], adapters: { x: { run: () => ({ stop() {} }) } }, workspace: tmp(), looks: ['cat'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }], histories: w.histories, ...more });
const names = l => l.map(x => path.basename(x.file)).sort();

test('共用一个上级文件夹：一位做的文件不会出现在另一位名下；只算有证据是自己做的', async () => {
  const w = world();
  assert.deepEqual(names(await history.works(w.A, w.shared, w.root)), ['clip.mp4', 'video.md'], 'A 只有自己写的和自己命令做出来的：没有 B 的 PDF（文件夹不扫）、没有后来才有的 outline.pdf、没有只是看过的 plot.png');
  assert.deepEqual(names(await history.works(w.B, w.shared, w.root)), ['next.pdf', 'next.tex', 'outline.pdf', 'plot.png'], 'B 自己做的都在');
  const o = office(w), a = o.hire({ department: 'd', desk: D, resume: w.A }), b = o.hire({ department: 'd', desk: { x: 5, z: 2, rot: 0 }, resume: w.B });
  await until(() => a.works.length === 2 && b.works.length === 4, `${names(a.works)} / ${names(b.works)}`);
  assert.ok(!a.works.some(x => x.file.includes(`${path.sep}physics${path.sep}`)), 'B 做的一样都不在 A 名下');
  assert.ok(!o.owns(w.f.old), '谁都没做的老文件不算');
});

test('名册里以前按老规则挂错的：开门时按新规则过一遍，只从清单上去掉，文件不删；游戏里派活时做的不动', async () => {
  const w = world(), stateFile = path.join(tmp(), 's.json'), workspace = tmp(), o = office(w, { stateFile, workspace });
  const a = o.hire({ department: 'd', desk: D, resume: w.A }); await until(() => a.works.length === 2, names(a.works));
  o.rename(a.id, '视频');                                                    // 存一次盘
  await until(() => fs.existsSync(stateFile) && JSON.parse(fs.readFileSync(stateFile, 'utf8'))[a.id]?.works?.length === 2, '存盘');
  const s = JSON.parse(fs.readFileSync(stateFile, 'utf8')), mtime = fs.statSync(w.f.pdf).mtimeMs;
  s[a.id].works.push({ file: w.f.pdf, name: 'next.pdf', kind: 'pdf', task: '', at: mtime }, { file: w.f.plot, name: 'plot.png', kind: 'image', task: '', at: fs.statSync(w.f.plot).mtimeMs },      // 老规则挂上的：别人的
    { file: w.f.outline, name: 'outline.pdf', kind: 'pdf', task: '画一张提纲图', at: Date.now() });      // 派活时亲眼看着做的（记着任务）：不动
  delete s[a.id].vetted; fs.writeFileSync(stateFile, JSON.stringify(s));
  const again = office(w, { stateFile, workspace }), e = again.staff.get(a.id);
  await until(() => !e.works.some(x => x.file === w.f.pdf || x.file === w.f.plot), '挂错的去掉了：' + names(e.works));
  assert.deepEqual(names(e.works), ['clip.mp4', 'outline.pdf', 'video.md'], '自己的和派活时做的都留着');
  assert.ok(fs.existsSync(w.f.pdf) && fs.existsSync(w.f.plot), '文件一个都不删');
  await until(() => JSON.parse(fs.readFileSync(stateFile, 'utf8'))[a.id]?.vetted >= 1, '记下过过一遍了，下次不再找');
});
test('对话找不到了（挪走、删了）：没法核对，清单不动', async () => {
  const w = world(), stateFile = path.join(tmp(), 's.json'), workspace = tmp(), o = office(w, { stateFile, workspace });
  const a = o.hire({ department: 'd', desk: D, resume: w.A }); await until(() => a.works.length === 2, names(a.works)); o.rename(a.id, '视频');
  await until(() => fs.existsSync(stateFile) && JSON.parse(fs.readFileSync(stateFile, 'utf8'))[a.id]?.works?.length === 2, '存盘');
  const s = JSON.parse(fs.readFileSync(stateFile, 'utf8')); s[a.id].works.push({ file: w.f.pdf, name: 'next.pdf', kind: 'pdf', task: '', at: 1 }); fs.writeFileSync(stateFile, JSON.stringify(s));
  const gone = { x: { ...w.histories.x, get: () => null, works: async () => [] } }, again = office({ ...w, histories: gone }, { stateFile, workspace });
  await new Promise(r => setTimeout(r, 200)); assert.equal(again.staff.get(a.id).works.length, 3, '找不到对话就不去掉任何一样');
});
