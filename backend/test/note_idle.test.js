import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { Office } from '../office.js';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'office-note-idle-')), wait = ms => new Promise(r => setTimeout(r, ms));

test('只是回同事带来的话：交付挂一会儿自己回到空闲；老板说过话的那一轮照样等老板看', async () => {
  const jobs = {}, said = {}; let hear = true;
  const run = (j, emit) => { jobs[j.name] = { ...j, emit }; return { stop() { emit({ type: 'finished', ok: false, text: '停' }); }, say: t => { if (!hear) return false; (said[j.name] ??= []).push(t); return true; } }; };
  const o = new Office({ employees: [], departments: [{ id: 'd', name: '丁', runtime: 'x', available: true }], adapters: { x: { run } }, workspace: tmp(), stateFile: path.join(tmp(), 's.json'), agentUrl: 'ws://x' });
  o.pause = 0; o.chatIdle = 40;
  const D = i => ({ x: i, z: 0, rot: 0 }), a = o.hire({ department: 'd', name: '甲', desk: D(1) }), b = o.hire({ department: 'd', name: '乙', desk: D(2) });
  const done = n => jobs[n].emit({ type: 'finished', ok: true, text: '好了' }), st = e => o.publicState(e).status;

  o.assign(a.id, '老板派的活'); done('甲'); await wait(80);
  assert.equal(st(a), 'done', '老板派的活：老板没看就一直挂着交付');

  o.assign(a.id, '再来一件');
  await jobs['甲'].call('note', { name: '乙', text: '你好' });
  assert.equal(st(b), 'working'); done('乙'); assert.equal(st(b), 'done', '刚回完同事：先挂着交付');
  await wait(80); assert.equal(st(b), 'idle', '过一会儿自己回到空闲');

  o.assign(b.id, '老板给乙的活');
  await jobs['甲'].call('note', { name: '乙', text: '排着的话' });
  done('乙'); await wait(20); assert.equal(st(b), 'working', '做完手上的接着看排着的话');
  assert.match(jobs['乙'].prompt, /排着的话/); done('乙'); await wait(80);
  assert.equal(st(b), 'idle', '排着的全是同事的话：也自己回到空闲');

  await jobs['甲'].call('note', { name: '乙', text: '又一句' });
  await o.tell(b.id, '老板插了一句'); assert.deepEqual(said['乙'], ['老板插了一句']);
  done('乙'); await wait(80); assert.equal(st(b), 'done', '老板也说了话：等老板看');

  o.assign(b.id, '老板的第三件'); hear = false;                                    // 这次插不进去，只能排着
  await jobs['甲'].call('note', { name: '乙', text: '同事的话' }); await o.tell(b.id, '老板排着的话');
  done('乙'); await wait(20); assert.equal(st(b), 'working'); assert.match(jobs['乙'].prompt, /同事的话[\s\S]*老板排着的话/);
  done('乙'); await wait(80); assert.equal(st(b), 'done', '排着的里面有老板的话：等老板看');

  done('甲'); await wait(80); assert.equal(st(a), 'done', '甲自己的活没被同事的话影响');
});
