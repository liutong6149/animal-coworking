// 看懂一条命令由哪几个程序组成（bash 和 PowerShell 通用），用来决定"以后都允许"放开什么。
// 只认简单的写法；有子命令、代码块、写文件这些就返回 null，当作看不懂，只能整条照原样放开。
import local from 'node:path';

const set = s => new Set(s.split(/\s+/));
const WORDS = set('for while until if then do done else elif fi case esac function select foreach switch try catch finally param return ! [ [[ $ .');
const SUB = { git: 1, gh: 2, npm: 1, pnpm: 1, yarn: 1, pip: 1, pip3: 1, uv: 1, conda: 1, cargo: 1, go: 1, dotnet: 1, docker: 1, kubectl: 1, winget: 1, brew: 1 };      // 要连子命令一起看
const CODE = set('python python3 py node deno bun ruby perl php rscript julia bash sh zsh pwsh powershell');      // 看跑的是哪个脚本
// 能带出任意别的程序、能覆盖文件、能把东西传出去：不按程序名放开
const ANY = set('cmd env xargs eval exec source iex invoke-expression start start-process ssh scp wsl npx bunx uvx awk gawk tee cp mv move move-item copy copy-item set-content add-content out-file curl wget iwr irm invoke-webrequest invoke-restmethod nohup time timeout watch parallel setx');
// 删东西、停程序、改系统、往外发布：不好收回，每次都要问
const WIPE = set('rm rmdir rd del erase unlink shred truncate remove-item ri clear-content clear-item clear-recyclebin format format-volume mkfs dd diskpart shutdown reboot restart-computer stop-computer taskkill kill pkill killall stop-process spps reg regedit sc schtasks sudo su runas icacls takeown chmod chown set-executionpolicy');
const WIPE_SUB = /^(git (?!(status|log|diff|show|add|commit|fetch|pull|blame|grep|ls-files|ls-tree|rev-parse|describe|shortlog|init|clone|merge-base|cat-file)$)|gh (?!search |\S+ (view|list|status|diff|checks)$)|(npm|pnpm|yarn|cargo) (publish|unpublish|login|logout|owner|access)$|docker (rm|rmi|system|volume|push|kill|stop)$|kubectl (?!(get|describe|logs)$)|winget (?!(list|search|show)$))/;
// 只处理前一个程序送来的内容，不看文件：跟在 | 后面时不用单独放开。数字是最多能带几个参数
const FILTER = { head: 0, tail: 0, wc: 0, sort: 0, uniq: 0, cut: 0, tr: 2, grep: 1, jq: 1, 'select-string': 1, 'select-object': 99, 'sort-object': 99, 'measure-object': 99, 'format-table': 99, 'format-list': 99, 'out-string': 99, 'out-null': 99, 'convertto-json': 99, 'convertfrom-json': 99 };
const touches = (p, a) => (p.includes('-') ? /^-(path|literalpath)$/i : p === 'cut' ? /^--output$/ : /^-[of]|^--(file|output)/).test(a);      // 这个参数会让它去读写文件
const QUIET = set('cd pushd popd set-location pwd get-location echo printf write-output write-host true');

/** 命令 -> [{ words, piped }]，看不懂返回 null */
export function split(cmd) {
  const out = []; let words = [], tok = '', has = false, piped = false;
  const word = () => { if (has) words.push(tok); tok = ''; has = false; }, seg = next => { word(); if (words.length) out.push({ words, piped }); words = []; piped = next; };
  for (let i = 0; i < cmd.length; i++) {
    const c = cmd[i], rest = cmd.slice(i);
    if (c === "'") { const j = cmd.indexOf("'", i + 1); if (j < 0) return null; tok += cmd.slice(i + 1, j); has = true; i = j; }
    else if (c === '"') {
      let j = i + 1; for (; j < cmd.length && cmd[j] !== '"'; j++) { if (cmd[j] === '`' || (cmd[j] === '$' && '({'.includes(cmd[j + 1]))) return null; if (cmd[j] === '\\' && cmd[j + 1] === '"') j++; tok += cmd[j]; }
      if (j >= cmd.length) return null; has = true; i = j;
    } else if ('`(){}<#'.includes(c) && !(c === '#' && has) || (c === '$' && '({'.includes(cmd[i + 1] ?? ' '))) return null;
    else if (c === '>') { const m = rest.match(/^>>?\s*(&\d|\/dev\/null|\$null|nul)(?=$|[\s;|&])/i); if (!m) return null; if (/^[\d*]$/.test(tok)) { tok = ''; has = false; } word(); i += m[0].length - 1; }
    else if (c === '&') { if (cmd[i + 1] !== '&') return null; seg(false); i++; }
    else if (c === '|') { if (cmd[i + 1] === '|') { seg(false); i++; } else seg(true); }
    else if (c === ';' || c === '\n') seg(false);
    else if (c === '\\' && /^\\\r?\n/.test(rest)) i += rest.indexOf('\n');
    else if (/\s/.test(c)) word();
    else { tok += c; has = true; }
  }
  seg(false); return out.length ? out : null;
}
const program = w => (/[\\/]/.test(w) ? w : w.toLowerCase().replace(/\.(exe|cmd|bat)$/, ''));
const flag = w => /^-/.test(w) || /^\/[a-z?]$/i.test(w);

/** path：那台电脑的路径写法（别处的是 Linux 的）。
 *  命令 -> 每一段"以什么开头"；无关紧要的段不列。看不懂返回 null */
export function heads(cmd, cwd, path = local) {
  const list = split(cmd); if (!list) return null;
  const out = new Set(), moved = list.some(s => /^(cd|pushd|set-location)$/i.test(s.words[0])), at = f => (path.isAbsolute(f) ? path.normalize(f) : moved ? null : path.resolve(cwd, f));
  for (const { words, piped } of list) {
    const p = program(words[0]), args = words.slice(1), bare = args.filter(a => !flag(a));
    if (WORDS.has(p) || /^\$|=/.test(words[0]) || ANY.has(p)) return null;
    if (QUIET.has(p) && !args.some(a => a.includes('$'))) continue;
    if (piped && p in FILTER && !args.some(a => touches(p, a)) && bare.filter(a => !/^\d+$|^.$/.test(a)).length <= FILTER[p]) continue;
    if ((p === 'find' && args.some(a => /^-(exec|ok|delete|fprint|fls)/.test(a))) || (p === 'sed' && args.some(a => /^-\w*i|^--in-place/.test(a)))) return null;
    if (p in SUB) {
      let k = 0; if (p === 'git') while (args[k] === '-C' || args[k] === '--no-pager') k += args[k] === '-C' ? 2 : 1;
      const sub = args.slice(k, k + SUB[p]); if (sub.length < SUB[p] || sub.some(flag)) return null;
      out.add([p, ...sub, ...(sub[0] === 'run' && args[k + 1] ? [args[k + 1]] : [])].join(' '));
    } else if (CODE.has(p)) {
      if (args[0] === '-m' && args[1]) { out.add(`${p} -m ${args[1]}`); continue; }
      const f = args[0] && !flag(args[0]) && at(args[0]); if (!f) return null; out.add(`${p} ${f}`);
    } else if (/[\\/]/.test(p)) { const f = at(p); if (!f) return null; out.add(f); }
    else out.add(p);
  }
  return [...out];
}
export const wipes = head => WIPE.has(head.split(' ')[0]) || /^mkfs/.test(head) || WIPE_SUB.test(head);
/** 整条命令里有没有不好收回的动作；看不懂的命令就找字眼 */
export function harsh(cmd, cwd, path = local) {
  const h = heads(cmd, cwd, path); if (h) return h.some(wipes);
  const t = cmd.toLowerCase().split(/[\s;|&(){}'"`<>,=]+/).map(w => program(w).split(/[\\/]/).at(-1).replace(/\.exe$/, ''));
  return t.some((w, i) => WIPE.has(w) || (w in SUB && WIPE_SUB.test([w, ...t.slice(i + 1, i + 1 + SUB[w])].join(' '))) || /^(rmtree|unlinksync|rmsync|rmdirsync)$/.test(w.split('.').at(-1)));
}
