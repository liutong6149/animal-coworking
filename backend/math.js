// 对话里的公式排成图：TeX → SVG（MathJax，打包在 vendor/tex2svg.mjs）。游戏读 SVG 显示，写错的退回原文。
let mod = null;                                    // 用到时才载入，不拖慢开门
const cache = new Map();
const px = ex => Math.round(Number(ex) * 8 * 100) / 100;   // em = 16px、ex = 8px，和对话记录的字一样大

export async function math(src, display = false) {
  src = String(src ?? '').slice(0, 2000); display = !!display;
  const key = (display ? 'D:' : 'I:') + src;
  if (cache.has(key)) return cache.get(key);
  let r;
  try {
    mod ??= await import('./vendor/tex2svg.mjs');
    let s = mod.tex2svg(src, display);
    const w = /width="([\d.]+)ex"/.exec(s), h = /height="([\d.]+)ex"/.exec(s), va = /vertical-align:\s*(-?[\d.]+)ex/.exec(s);
    s = s.replace(/currentColor/g, '#ffffff').replace(/(width|height)="([\d.]+)ex"/g, (_, k, v) => `${k}="${px(v)}"`).replace(/ style="[^"]*"/, '');
    r = { ok: true, svg: s, w: px(w?.[1] ?? 1), h: px(h?.[1] ?? 2), down: va ? -px(va[1]) : 0 };
  } catch (e) { r = { ok: false, error: String(e?.message ?? e).slice(0, 200) }; }
  cache.set(key, r); if (cache.size > 600) cache.delete(cache.keys().next().value);
  return r;
}
