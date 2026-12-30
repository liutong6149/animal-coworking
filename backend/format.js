// 存档格式的版本号和升级步骤（2026-12-29）。规则见 PLAN.md 的“存档兼容规则”。
// 名册 state.json、存档的 meta.json、游戏的 settings.json 都写 _format；没写的算第 1 版（2026-12-29 以前存的就是第 1 版的样子）。
// 读名册时按版本号一步步升级到现在的 FORMAT；读到比自己新的：不改、不覆盖，提示先升级游戏。
import { tt } from './lang.js';

export const FORMAT = 1;

// 升级步骤：STEPS[n] 把第 n 版的名册改成第 n + 1 版，拿到的是一份拷贝，改完返回。
// 以后加第 2 版：FORMAT 改成 2，在这里加一行  1: st => { ...把旧字段换成新的...; return st; },  再在 test/format.test.js 里加一个第 1 版升上来的例子。
export const STEPS = {
};

/** 读到的是新版游戏存的（版本号比 FORMAT 大） */
export class TooNew extends Error {
  constructor(format) { super(tt('这是新版游戏存的，先升级游戏')); this.format = format; }
}

/** 这份东西是第几版：没写或写得不对的算第 1 版 */
export function formatOf(o) {
  const v = o && typeof o === 'object' ? o._format : undefined;
  return Number.isInteger(v) && v >= 1 ? v : 1;
}

/** 升到现在的版本，返回新的一份（原来那份不动）；比现在新的抛 TooNew。steps、now 测试时换 */
export function upgrade(st, { steps = STEPS, now = FORMAT } = {}) {
  let v = formatOf(st);
  if (v > now) throw new TooNew(v);
  let out = structuredClone(st ?? {});
  for (; v < now; v++) {
    const step = steps[v];
    if (!step) throw new Error(`没有第 ${v} 版升到第 ${v + 1} 版的步骤`);
    out = step(out) ?? out;
  }
  out._format = now;
  return out;
}
