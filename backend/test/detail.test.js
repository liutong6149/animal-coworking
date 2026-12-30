import test from 'node:test';
import assert from 'node:assert/strict';
import { pick } from '../history.js';
import { brief } from '../office.js';

// 一轮：老板说一句、几百步过程、ta 说一句
const turn = (i, steps) => [{ t: i, kind: 'task', label: `第${i}句`, detail: '' }, ...Array.from({ length: steps }, (_, k) => ({ t: i, kind: 'read', label: `读 ${k}`, detail: 'x'.repeat(500) })), { t: i, kind: 'text', label: `回答${i}`, detail: '' }];

test('面板的对话记录按轮取：一轮几百步也能往上翻到以前的话；早的过程只留空壳', () => {
  const log = Array.from({ length: 40 }, (_, i) => turn(i, 80)).flat();
  const l = pick(log);
  assert.equal(l.filter(x => x.kind === 'task').length, 30, '最近 30 轮');
  assert.equal(l[0].kind, 'task', '从一轮的开头取');
  const b = brief(log);
  assert.ok(b.filter(x => x.kind === 'text').length >= 25, '以前 ta 说的话都在（原来只发最后 200 条，只剩一两轮）');
  assert.equal(b.at(-1).label, '回答39');
  assert.ok(b.slice(-200).every(x => x.kind !== 'read' || x.detail), '最近 200 条带全文');
  assert.ok(b.slice(0, -200).every(x => x.kind !== 'read' || (!x.detail && !x.label)), '早的过程只留空壳，面板照样能数“看了几处”');
  assert.ok(JSON.stringify(b).length < 400000, `发一次不太大：${JSON.stringify(b).length} 字节`);
  assert.deepEqual(pick([{ kind: 'text', label: 'a' }]), [{ kind: 'text', label: 'a' }], '没有老板的话也照取');
  assert.equal(pick(Array.from({ length: 5000 }, () => ({ kind: 'read' }))).length, 3000, '最多 3000 条');
});
