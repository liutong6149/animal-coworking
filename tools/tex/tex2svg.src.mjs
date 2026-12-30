// 公式 → SVG。打包成 backend/vendor/tex2svg.mjs（一个文件，不用装 mathjax-full 全套）：
//   在一个空的临时文件夹里：npm i mathjax-full@3.2.2 esbuild
//   npx esbuild <本文件> --bundle --platform=node --format=esm --minify --legal-comments=eof --outfile=<游戏>/backend/vendor/tex2svg.mjs
import { mathjax } from 'mathjax-full/js/mathjax.js';
import { TeX } from 'mathjax-full/js/input/tex.js';
import { SVG } from 'mathjax-full/js/output/svg.js';
import { liteAdaptor } from 'mathjax-full/js/adaptors/liteAdaptor.js';
import { RegisterHTMLHandler } from 'mathjax-full/js/handlers/html.js';
import { AllPackages } from 'mathjax-full/js/input/tex/AllPackages.js';
const adaptor = liteAdaptor(); RegisterHTMLHandler(adaptor);
const tex = new TeX({ packages: AllPackages.filter(p => !['bussproofs', 'require', 'autoload', 'html'].includes(p)), formatError: (jax, err) => { throw err; } });
const doc = mathjax.document('', { InputJax: tex, OutputJax: new SVG({ fontCache: 'none' }) });
/** 写错了会抛出异常，调用的一方退回显示原文 */
export function tex2svg(src, display = false) {
  return adaptor.innerHTML(doc.convert(src, { display, em: 16, ex: 8, containerWidth: 1600 }));
}
