// 英文版（叫 tt 不叫 t：后台代码里到处是叫 t 的局部变量）。后台发给游戏、手机、员工的字都写成 tt('中文原文', { 占位 })，英文时按 game/data/i18n/en/backend.json 换。
// 键是中文原文，一个字都不能改；{name} 这样的占位在英文里原样留着（位置可以挪）。表里没有的照旧用中文。
// 语言整个后台只有一个：游戏连上、改设置时发 {type:'prefs', prefs:{lang}} 过来，server.js 调 setLang。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
export const LANGS = ['zh', 'en'];
let lang = 'zh', table = {};
/** 表放在哪：game/data/i18n/<语言>/<名字>.json（打包后也在 app/game/data 下面） */
export const tableFile = (l, name = 'backend') => path.join(here, '..', 'game', 'data', 'i18n', l, `${name}.json`);
export function readTable(l, name = 'backend') {
  if (l === 'zh') return {};
  try { const d = JSON.parse(fs.readFileSync(tableFile(l, name), 'utf8')); return Object.fromEntries(Object.entries(d).filter(([k, v]) => !k.startsWith('_') && typeof v === 'string' && v)); } catch { return {}; }
}
export const getLang = () => lang;
/** 换语言；不认识的当中文。返回换没换 */
export function setLang(l) {
  l = LANGS.includes(l) ? l : 'zh';
  if (l === lang) return false;
  lang = l; table = readTable(l);
  return true;
}
/** 翻一句：vars 里的值填进 {名字}；值本身不翻（要翻的先自己 tt 好再放进来） */
export function tt(zh, vars) {
  const s = (lang !== 'zh' && table[zh]) || zh;
  return vars ? s.replace(/\{(\w+)\}/g, (m, k) => (k in vars ? String(vars[k] ?? '') : m)) : s;
}
// 单独跑的小进程（员工手里的公司工具 mcp_office.js）：语言从环境变量带过来
if (process.env.OFFICE_LANG) setLang(process.env.OFFICE_LANG);
/** 模块里的常量：只是记下“这句要翻”（给查缺用），用的时候再 tt(常量) */
export const N = s => s;
/** 列表的顿号：中文“、”，英文“, ” */
export const sep = () => (lang === 'zh' ? '、' : ', ');
