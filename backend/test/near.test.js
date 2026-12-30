// 点对话里的文件名（2026-12-30，老板：手机上点了说“不在 ta 做过的东西里”）：只写了名字的，按这条消息里写全了的路径、这条和前几条消息里提到的文件夹、
// ta 的文件夹依次找；找到、能看、不在钥匙设置那些地方，就加进 ta 的作品。手机放视频按段给（iPhone 的 Safari 要 Range）。
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import http from 'node:http';
import { Office } from '../office.js';
import { Phone } from '../phone.js';
import { pathsIn } from '../works.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-near-'));
const put = (f, body = 'x') => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, body); return f; };
const NAME = '宣传片_横屏_占位预览.mp4';
const office = () => new Office({ employees: [{ id: 'a', name: '甲', title: 't', department: 'd', model: 'haiku' }, { id: 'b', name: '乙', title: 't', department: 'd', model: 'haiku' }],
  departments: [{ id: 'd', name: '丁部', runtime: 'x', available: true }], adapters: { x: { run: () => ({ stop() {} }) } }, workspace: tmp(), looks: ['cat'], stations: [{ id: 'A1', x: 0, z: 0, rot: 0 }] });
const say = (o, id, ...texts) => { for (const t of texts) o.staff.get(id).log.push({ kind: 'text', label: t, t: Date.now() }); };

test('认出一段话里的完整路径：Windows、斜杠、~、反引号里带空格的；末尾的标点不算', () => {
  assert.deepEqual(pathsIn('在 `D:\\work\\proj files\\out\\` 下面，还有 D:/x/y.png。另外 /home/me/a b 和 ~/z/'), ['D:\\work\\proj files\\out\\', 'D:/x/y.png', '/home/me/a', '~/z/']);
  assert.deepEqual(pathsIn('网址 https://example.com/a 不算路径；20/30 也不算'), []);
});

test('点只写了名字的文件：按同一条消息里的文件夹找到，加进作品；两位的对话里点都一样；电脑和手机走的是同一个后台', async () => {
  const o = office(), proj = tmp(), out = path.join(proj, 'release', 'promo_video', 'out'), mp4 = put(path.join(out, NAME), 'mp4');
  say(o, 'a', '先看别的', `宣传片做好了，放在 \`${out}\\\`\n\n${NAME}`);
  assert.equal(await o.refreshWorks('a', { add: [NAME] }), 1); assert.deepEqual(o.staff.get('a').works.map(w => w.file), [mp4], '加进甲的作品'); assert.ok(o.owns(mp4), '手机能打开');
  say(o, 'b', `我也看到了 ${out}`, '回头再说', `你说的是 ${NAME} 吧`);      // 文件夹在前几条消息里
  assert.equal(await o.refreshWorks('b', { add: [NAME] }), 1); assert.equal(o.staff.get('b').works[0].file, mp4, '乙那边点也一样找得到');
  const png = put(path.join(tmp(), 'deep', 'fig.png')); say(o, 'a', `图在 ${png}，叫 fig.png`); await o.refreshWorks('a', { add: ['fig.png'] }); assert.ok(o.owns(png), '消息里写全了路径的直接用');
  const own = put(path.join(o.workspace, 'a', 'note.md')); await o.refreshWorks('a', { add: ['note.md'] }); assert.ok(o.owns(own), '没提到文件夹的照旧在 ta 自己的文件夹里找');
  const far = put(path.join(tmp(), 'old', 'old.pdf')); say(o, 'a', `旧的在 ${path.dirname(far)}`, '1', '2', '3', '4', '5', '6', '7', 'old.pdf 呢'); await o.refreshWorks('a', { add: ['old.pdf'] });
  assert.ok(!o.owns(far), '太早（7 条以前）提到的文件夹不算');
});

test('找到了也不给的：钥匙密码、.git .ssh .claude 里的、游戏的名册和设置、不能看的类型', async () => {
  const o = office(), d = tmp(), bad = [put(path.join(d, '.git', 'notes.md')), put(path.join(d, '.ssh', 'config.txt')), put(path.join(d, '.claude', 'settings.json')), put(path.join(d, 'play', 'state.json')), put(path.join(d, 'play', 'push.json')), put(path.join(d, 'play', 'phone.json')), put(path.join(d, 'tool.exe')), put(path.join(d, '.env.local'))];
  for (const f of bad) { say(o, 'a', `看这里 ${path.dirname(f)}${path.sep}`, path.basename(f)); await o.refreshWorks('a', { add: [path.basename(f)] }); assert.ok(!o.owns(f), `不给：${f}`); }
  assert.equal(o.staff.get('a').works.length, 0);
});

test('手机打开视频：按段给（Range），iPhone 的 Safari 才放得了；类型对；超出范围说清楚；不要段的照旧整个给', async t => {
  const dir = tmp(), mp4 = put(path.join(dir, NAME), Buffer.from('0123456789')), port = 24000 + process.pid % 9000;
  const p = new Phone({ settings: path.join(dir, 'phone.json'), web: path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, '$1')), '..', '..', 'web'), owns: f => f === mp4, onSocket() {}, host: '127.0.0.1', port });
  t.after(() => p.stop()); const st = await p.set(true), url = `http://127.0.0.1:${port}/file?key=${st.key}&f=${encodeURIComponent(mp4)}`;
  const get = (range, method = 'GET') => new Promise((ok, no) => http.request(url, { method, headers: range ? { Range: range } : {}, agent: false }, r => { const b = []; r.on('data', d => b.push(d)); r.on('end', () => ok({ code: r.statusCode, h: r.headers, body: Buffer.concat(b).toString() })); }).on('error', no).end());
  let r = await get('bytes=0-1'); assert.deepEqual([r.code, r.h['content-range'], r.h['content-length'], r.body, r.h['content-type'], r.h['accept-ranges']], [206, 'bytes 0-1/10', '2', '01', 'video/mp4', 'bytes'], 'Safari 先要前两个字节');
  r = await get('bytes=4-'); assert.deepEqual([r.code, r.body, r.h['content-range']], [206, '456789', 'bytes 4-9/10']);
  r = await get('bytes=-3'); assert.deepEqual([r.code, r.body], [206, '789'], '最后几个字节');
  r = await get('bytes=20-30'); assert.equal(r.code, 416); assert.equal(r.h['content-range'], 'bytes */10');
  r = await get(''); assert.deepEqual([r.code, r.body, r.h['accept-ranges']], [200, '0123456789', 'bytes'], '不要段的照旧整个给');
  r = await get('bytes=0-1', 'HEAD'); assert.deepEqual([r.code, r.body], [206, '']);
});
