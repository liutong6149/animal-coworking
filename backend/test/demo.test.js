// 真实模式里的“模拟”员工（2026-12-29）：人事里多一家“模拟”，招来的小动物用 mock 假装干活，不接模型、不花额度、不进工作统计；
// 和真员工在同一份名册里，随时能离职；请回以前的对话、去远程电脑都没有
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { Office } from '../office.js';
import * as mock from '../adapters/mock.js';

process.env.MOCK_MS = '20';
const deps = JSON.parse(fs.readFileSync(new URL('../departments.json', import.meta.url), 'utf8')).departments.map(d => (d.id === 'demo' ? d : { ...d, available: false, missing: true }));
const until = async (ok, why) => { for (let i = 0; i < 400; i++) { if (ok()) return; await new Promise(r => setTimeout(r, 25)); } assert.fail(why ?? String(ok)); };

test('“模拟”是真实模式里的一家：招来假装干活、交付假的东西；不进工作统计；能离职；不能请回旧对话、不能去远程', async () => {
  const ws = fs.mkdtempSync(path.join(os.tmpdir(), 'office-demo-')), stateFile = path.join(ws, 's.json');
  const o = new Office({ employees: [], departments: deps, mode: 'real', adapters: { mock }, workspace: ws, stateFile, looks: ['cat'], agentUrl: 'ws://x' });
  o.pause = 0;
  const demo = o.departments.get('demo');
  assert.deepEqual([demo.runtime, demo.available, !!demo.missing], ['mock', true, false], '“模拟”这一家一直能用');
  assert.throws(() => o.hire({ department: 'claude', desk: { id: 'A1' } }), /没有安装/, '没装的那几家还是选不了');
  const e = o.hire({ department: 'demo', name: '小灰', desk: { x: 1, z: 1, rot: 0 } });
  assert.equal(e.model, 'demo');
  o.countTalk(e.id);
  o.assign(e.id, '画一只小猫');
  await until(() => !o.jobs.has(e.id), `没做完：${e.label}`);
  assert.equal(e.status, 'done', e.result); assert.match(e.result, /（模拟）完成：画一只小猫/);
  assert.ok(e.works.length >= 1, '交付了假的东西：' + JSON.stringify(e.works.map(w => w.name)));
  assert.equal(o.statsData().days[o.statsData().today]?.messages ?? 0, 0, '“模拟”员工的对话不算进工作统计');
  assert.ok(e.talkedAt > 0, '最后一次说话的时间照样记');
  assert.throws(() => o.hire({ department: 'demo', desk: { x: 3, z: 1, rot: 0 }, resume: '11111111-2222-3333-4444-555555555555' }), /找不到这段对话/, '没有以前的对话可请');
  o.fire(e.id); assert.ok(!o.staff.has(e.id), '随时能离职');
  const saved = JSON.parse(fs.readFileSync(stateFile, 'utf8')); assert.ok(!saved[e.id]);
});
