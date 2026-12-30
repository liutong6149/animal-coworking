// 动物工友会 手机遥控：连上电脑上的后台，看员工、说话、批请示、看做好的东西。
// 和游戏用同一套消息（见 backend/server.js）；手机只能发 phone.js 里 ALLOWED 的那几种。
'use strict';
const $ = id => document.getElementById(id);
const S = {
  key: '', ws: null, up: false, tries: 0, everUp: false,
  staff: new Map(), deps: new Map(), asks: new Map(), works: {}, logs: {},
  open: '', steps: false, files: [], want: '', timer: 0, lang: 'zh',
};

// ---------- 英文版：跟着电脑上游戏的语言（snapshot 里的 lang）。表是 game/data/i18n/en/web.json，phone.js 在 /lang.json 给 ----------
// 键是中文原文；{name} 这样的占位填进去。还没连上时用上次的语言（第一次打开看手机系统的语言）
let T = {};
const tt = (zh, v) => { const s = T[zh] || zh; return v ? s.replace(/\{(\w+)\}/g, (m, k) => (k in v ? String(v[k] ?? '') : m)) : s; };
async function setLang(l) {
  l = l === 'en' ? 'en' : 'zh';
  if (l === S.lang) return;
  T = l === 'zh' ? {} : await fetch(`lang.json?l=${l}`).then(r => r.json()).catch(() => ({}));
  S.lang = l; localStorage.setItem('office_lang', l); document.documentElement.lang = l === 'zh' ? 'zh-CN' : l;
  for (const x of document.querySelectorAll('[data-t]')) x.innerHTML = tt(x.dataset.t);              // 原文写在 data-t 里（网页里的字都是自己写的，可以带 <b>）
  for (const x of document.querySelectorAll('[data-t-placeholder]')) x.placeholder = tt(x.dataset.tPlaceholder);
  for (const x of document.querySelectorAll('[data-t-label]')) x.setAttribute('aria-label', tt(x.dataset.tLabel));
  document.title = tt('动物工友会');
  online(); drawList(); if (S.open) { head(); drawLog(); }
  if ($('m-steps')) $('m-steps').textContent = S.steps ? tt('隐藏过程') : tt('显示过程');
}

// ---------- 钥匙 ----------
function startKey() {
  const u = new URL(location.href), k = u.searchParams.get('k');
  if (k) { localStorage.setItem('office_key', k); history.replaceState(null, '', location.pathname + location.hash); }
  S.key = localStorage.getItem('office_key') || '';
  if (S.key) { restore(); return connect(); }
  // 没有钥匙：先试试这台手机是不是不用钥匙（开发用的版本可以设）
  fetch('/file?key=&f=', { method: 'HEAD' }).then(r => { if (r.status !== 401) { S.free = true; connect(); } else show('login'); }, () => show('login'));
}
$('key-ok').onclick = async () => {
  const k = $('key').value.trim(); if (!k) return;
  $('login-say').textContent = tt('在试…');
  const r = await fetch(`/file?key=${encodeURIComponent(k)}&f=`, { method: 'HEAD' }).catch(() => null);
  if (!r) { $('login-say').textContent = tt('连不上电脑：游戏开着吗？手机连着 Tailscale 吗？'); return; }
  if (r.status === 401) { $('login-say').textContent = tt('钥匙不对（错太多次会关 10 分钟）'); return; }
  localStorage.setItem('office_key', k); S.key = k; $('login-say').textContent = ''; connect();
};
$('forget').onclick = e => { e.preventDefault(); localStorage.removeItem('office_key'); S.key = ''; S.ws?.close(); show('login'); };

// ---------- 连接 ----------
// iPhone 会冻结切到后台的网页，连接常常死了也不报（2026-12-30，老板：每次回来都在重连）。所以：
// - 回到前台时离开过几秒就直接换一条新的连接，刚切走一下就问一声（ping），1 秒没回也换；看着的时候每 20 秒问一声
// - 换连接、重连的时候照常显示刚才的名单和对话，状态只是一个不显眼的小点；连着好几次都没连上才明说断线了
// - 切走时把看到的记在 sessionStorage：网页被系统整个关掉重开，也先照样显示、接着看刚才那位
function connect() {
  clearTimeout(S.timer);
  const old = S.ws, ws = new WebSocket(`${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/ws?key=${encodeURIComponent(S.key)}`);
  S.ws = ws;
  if (old) { old.onclose = old.onmessage = old.onopen = null; try { old.close(); } catch { /* 早就死了 */ } if (S.up) { S.up = false; online(); } }      // 旧的那条不要了（可能早就死了）
  ws.onopen = () => { if (S.ws !== ws) return; S.up = true; S.everUp = true; S.tries = 0; S.fails = 0; S.heard = Date.now(); online(); if (!S.open) show('list'); };
  ws.onmessage = ev => { if (S.ws !== ws) return; S.heard = Date.now(); try { got(JSON.parse(ev.data)); } catch (x) { console.error(x); } };
  ws.onclose = () => {
    if (S.ws !== ws) return;
    S.up = false; S.fails = (S.fails ?? 0) + 1; online();
    if (!S.everUp && S.tries === 0) { checkKey(); return; }
    S.tries++; S.timer = setTimeout(connect, S.tries <= 2 ? 300 * S.tries : Math.min(10000, 1500 * S.tries));      // 头两次马上再试
  };
}
/** 问一声这条连接还活着没有：wait 毫秒里一条消息都没收到就当它死了，换一条 */
function ping(wait = 1000) {
  if (S.ws?.readyState !== 1) { S.tries = 0; connect(); return; }
  const t = Date.now(); try { S.ws.send(JSON.stringify({ type: 'ping' })); } catch { /* 下面会换 */ }
  setTimeout(() => { if ((S.heard ?? 0) < t && document.visibilityState !== 'hidden') { S.tries = 0; connect(); } }, wait);
}
/** 回到前台（变可见、从后退缓存回来、重新拿到焦点、网络回来了） */
function back() {
  if (document.visibilityState === 'hidden' || !(S.key || S.free)) return;
  const gone = S.away ? Date.now() - S.away : 0; S.away = 0;
  if (gone > 3000 || !S.ws || S.ws.readyState > 1) { S.tries = 0; connect(); return; }      // 离开好几秒：不信它，直接换一条新的
  if (S.ws.readyState === 0) return;      // 正在连：等它
  ping(); if (S.open) ask(S.open);
}
/** 切走时记下看到的：名单、各家、请示、正在看的那位和 ta 最近的记录 */
function keep() {
  try {
    const id = S.open, log = id && S.logs[id] ? { ...S.logs[id], log: (S.logs[id].log ?? []).slice(-200) } : null;
    sessionStorage.setItem('office_view', JSON.stringify({ at: Date.now(), open: id, staff: [...S.staff.values()], deps: [...S.deps.values()], asks: [...S.asks.values()], works: id ? { [id]: S.works[id] ?? [] } : {}, log }));
  } catch { /* 存不下就算了 */ }
}
/** 网页重开（被系统关掉过）：先照刚才的样子显示，连上以后再换成新的 */
function restore() {
  let v = null; try { v = JSON.parse(sessionStorage.getItem('office_view') || 'null'); } catch { /* 坏了就不用 */ }
  if (!v || !Array.isArray(v.staff) || Date.now() - v.at > 864e5) return;
  S.staff = new Map(v.staff.map(e => [e.id, e])); S.deps = new Map((v.deps ?? []).map(d => [d.id, d])); S.asks = new Map((v.asks ?? []).map(a => [a.id, a])); S.works = v.works ?? {};
  if (v.open && v.log) S.logs[v.open] = v.log;
  show('list'); drawList(); online();
  if (v.open && S.staff.has(v.open)) openChat(v.open);
}
// 一次都没连上：看看是钥匙不对还是电脑没开
async function checkKey() {
  const r = await fetch(`/file?key=${encodeURIComponent(S.key)}&f=`, { method: 'HEAD' }).catch(() => null);
  if (r && r.status === 401) { localStorage.removeItem('office_key'); S.key = ''; show('login'); $('login-say').textContent = tt('钥匙不对或者换过了，请重新输入'); return; }
  S.tries = 1; S.timer = setTimeout(connect, 2000); show('list'); online();
}
/** 真断了：连着好几次都没连上（换连接、刚回来重连的那一下不算） */
const lost = () => !S.up && (S.fails ?? 0) >= 3;
function online() {
  const o = $('online'), bad = lost();
  o.textContent = S.up ? tt('已连上') : bad ? tt('电脑上的游戏没开，或者断线了…') : '•';
  o.classList.toggle('bad', bad); o.classList.toggle('soft', !S.up && !bad);
  if (S.open) $('who-state').textContent = bad ? tt('断线了，在重连…') : doing(S.staff.get(S.open) ?? {});
}
const send = m => { if (S.ws?.readyState === 1) { S.ws.send(JSON.stringify(m)); return true; } toast(tt('还没连上电脑')); return false; };

// ---------- 收消息 ----------
function got(m) {
  switch (m.type) {
    case 'snapshot':
      if (m.lang && m.lang !== S.lang) setLang(m.lang);
      S.staff = new Map(m.employees.map(e => [e.id, e]));
      S.deps = new Map((m.departments ?? []).map(d => [d.id, d]));
      S.asks = new Map((m.asks ?? []).map(a => [a.id, a]));
      S.works = m.works ?? {};
      S.mode = m.mode; S.budgets = m.budgets ?? {}; quota();
      { const h = decodeURIComponent(location.hash).match(/^#chat=(.+)$/); if (h && S.staff.has(h[1]) && !S.open) { history.replaceState(null, '', location.pathname); openChat(h[1]); } }      // 地址带 #chat=编号：直接打开那位
      drawList(); if (S.open) { if (!S.staff.has(S.open)) close(); else { head(); drawWorks(); drawAsks(); ask(S.open); } }
      break;
    case 'employee': {
      S.staff.set(m.employee.id, m.employee); drawList();
      if (m.employee.id === S.open) { head(); later(S.open); }
      break;
    }
    case 'fired': S.staff.delete(m.id); drawList(); if (m.id === S.open) close(); break;
    case 'departments': S.deps = new Map(m.departments.map(d => [d.id, d])); quota(); break;
    case 'budgets': S.budgets = m.budgets ?? {}; quota(); break;
    case 'ask': S.asks.set(m.ask.id, m.ask); drawList(); drawAsks(); if (m.ask.who === S.open) later(S.open); buzz(); break;
    case 'ask_done': S.asks.delete(m.id); drawList(); drawAsks(); break;
    case 'works': S.works[m.id] = m.works; if (m.id === S.open) drawWorks(); break;
    case 'detail': S.logs[m.id] = m; if (m.id === S.open) drawLog(); break;
    case 'works_fresh':
      if (m.id !== S.open) break;
      if (S.want && (m.add ?? []).includes(S.want)) {
        const w = find(S.works[S.open] ?? [], S.want), n = S.want.split(/[\\/]/).pop(); S.want = '';
        if (w) toast(tt('找到了 {n}', { n }), () => openWork(w), tt('打开')); else toast(tt('{n} 不在 ta 做过的东西里，ta 的文件夹里也没找到', { n }));
      } else if (!(m.add ?? []).length) toast(m.n ? tt('有 {n} 样换成了新的', { n: m.n }) : tt('都是最新的'));
      break;
    case 'unsent': if (m.id === S.open && !$('text').value) $('text').value = m.text ?? ''; break;
    case 'problem': if (m.text) toast(m.text); break;
    case 'push': if (m.on) $('alerts').hidden = true; else pushReady(m.key); break;      // 后台有新消息提醒（开发版的 https）
  }
}
let laterT = 0;
function later(id) { clearTimeout(laterT); laterT = setTimeout(() => ask(id), 600); }      // 一轮里更新很多：合起来要一次
const ask = id => { if (S.ws?.readyState === 1) send({ type: 'detail', id }); };      // 没连上不问：连上以后收到名单会再问

// ---------- 名单 ----------
// 状态：先定是哪一种（排序、颜色用），再按语言给字。
// 下班、远程办公、在公司，对手机都一样：都能说话，说了就干（下班的会被远程唤醒）；区别只在游戏画面里（用户 2026-12-29），这里不分
function state(e) {
  if (!e.id) return '';
  if (e.status === 'waiting' || e.kind === 'waiting') return 'ask';
  if (e.kind === 'bg') return 'bg';
  return { working: 'working', done: 'done', error: 'error' }[e.status] ?? 'idle';
}
const doing = e => { const s = state(e); return s && { ask: tt('✋ 举手等你'), bg: tt('⏳ 等结果'), working: tt('在忙'), done: tt('交付了'), error: tt('出错了'), idle: tt('空闲') }[s]; };
const tagClass = s => ({ ask: 'ask', working: 'busy', bg: 'busy', done: 'done', error: 'error' })[s] ?? '';
const order = e => ({ ask: 0, done: 1, error: 1, working: 2, bg: 2, idle: 3 })[state(e)] ?? 4;
// ---------- 额度：和电脑上左上角一样（5 小时、本周用了多少，用完了几点恢复），名单页顶上一小行 ----------
// 毫秒时间 → “15:30”“明天 3:00”“1月2日 9:00”
function when(ms) {
  const d = new Date(ms), now = new Date(), hm = d.toTimeString().slice(0, 5), next = new Date(now); next.setDate(now.getDate() + 1);
  return d.toDateString() === now.toDateString() ? hm : d.toDateString() === next.toDateString() ? tt('明天 {hm}', { hm }) : tt('{1}月{2}日 {hm}', { 1: d.getMonth() + 1, 2: d.getDate(), hm });
}
// 额度是谁的：“claude”是这台电脑登录的，“claude@my-server”是那边登录的
const payer = k => { const [id, at] = k.split('@'); return String(S.deps.get(id)?.name ?? id).split(' ')[0] + (at ? tt('（{1}）', { 1: at }) : ''); };
function quota() {
  const box = $('quota'); box.textContent = '';
  if (S.mode === 'mock') { box.hidden = true; return; }
  for (const [k, b] of Object.entries(S.budgets ?? {})) {
    const out = b.out && (!b.until || b.until > Date.now());
    if (!out && b.fiveHour == null) continue;
    if (box.childNodes.length) box.append('　');
    const t = out ? (b.until ? tt('{name} 额度用完，{time} 恢复', { name: payer(k), time: when(b.until) }) : tt('{name} 额度用完', { name: payer(k) }))
      : tt('{name} 5 小时 {1}%', { name: payer(k), 1: Math.round(b.fiveHour * 100) }) + (b.sevenDay != null ? tt(' · 本周 {1}%', { 1: Math.round(b.sevenDay * 100) }) : '');
    box.append(el('span', out ? 'out' : '', t));
  }
  box.hidden = !box.childNodes.length;
}
function drawList() {
  const box = $('people'); box.textContent = '';
  const people = [...S.staff.values()].sort((a, b) => order(a) - order(b) || String(a.name).localeCompare(String(b.name), 'zh'));
  if (!people.length) box.append(el('p', 'dim', tt('还没有员工。在电脑上按 N 招一位。')));
  for (const e of people) {
    const s = state(e), b = el('button', 'person');
    const dot = el('span', 'dot'); dot.style.background = S.deps.get(e.department)?.color ?? '#7a8399';
    const main = el('div', 'main'), top = el('div', 'top');
    top.append(el('span', 'name', e.name), el('span', 'dim', S.deps.get(e.department)?.name ?? ''), el('span', 'tag ' + tagClass(s), doing(e)));
    main.append(top, el('div', 'task', String(e.task || e.title || e.from || '').replace(/\s+/g, ' ')));
    b.append(dot, main); b.onclick = () => openChat(e.id);
    box.append(b);
  }
  drawAsks();
}
function drawAsks() {
  const all = [...S.asks.values()];
  fill($('asks-all'), all);
  if (S.open) fill($('asks-one'), all.filter(a => a.who === S.open), true);
}
function fill(box, list, mine = false) {
  box.textContent = '';
  for (const a of list) {
    const c = el('div', 'ask');
    c.append(el('div', 't', (mine ? '' : tt('{name}：', { name: a.name })) + a.title));
    if (a.detail) c.append(el('pre', '', a.detail));
    const btns = el('div', 'btns');
    const b = (t, how, cls = '') => { const x = el('button', cls, t); x.onclick = () => { send({ type: 'answer', id: a.id, how }); c.style.opacity = .5; }; btns.append(x); };
    b(tt('允许'), 'once', 'yes');
    if (a.always) b(tt('以后都允许'), 'always');
    if (a.auto) b(tt('设成自动'), 'auto');
    b(tt('不允许'), 'no');
    c.append(btns);
    if (a.always) c.append(el('div', 'always', a.always));
    if (!mine) c.onclick = ev => { if (ev.target.tagName !== 'BUTTON') openChat(a.who); };
    box.append(c);
  }
}

// ---------- 和一位说话 ----------
function openChat(id) {
  S.open = id; S.files = []; chips(); $('menu-box').hidden = true;
  $('log').textContent = ''; head(); drawWorks(); drawAsks();
  if (S.logs[id]) drawLog(); else $('log').append(el('p', 'empty', tt('在读记录…')));
  ask(id); show('chat');
  history.pushState({ chat: id }, '');
  setTimeout(() => { if (S.open === id) seen(id); }, 2500);      // 打开看了一会儿：交付算看过了（和游戏里一样，2026-12-28 用户要的）
}
// 交付了（或出错了）的，看过就回到空闲，“交付了”的提醒消掉
function seen(id) { const e = S.staff.get(id); if (e && (e.status === 'done' || e.status === 'error') && S.up) send({ type: 'seen', id }); }
function close() { if (S.open) seen(S.open); S.open = ''; show('list'); drawList(); }
$('back').onclick = () => history.back();
window.onpopstate = () => { if (S.open) close(); };
function head() {
  const e = S.staff.get(S.open) ?? {};
  $('who-name').textContent = tt('{1}　{2}', { 1: e.name ?? '', 2: S.deps.get(e.department)?.name ?? '' });
  $('who-state').textContent = lost() ? tt('断线了，在重连…') : doing(e) + (e.far ? tt('　在 {1} 上班', { 1: e.place ?? tt('别处') }) : '');
  const busy = e.status === 'working' || e.status === 'waiting';
  $('stop').hidden = !busy;
  $('m-auto').textContent = tt('自动：{1}', { 1: e.auto ? tt('开') : tt('关') });
}
$('menu').onclick = () => { $('menu-box').hidden = !$('menu-box').hidden; };
$('m-steps').onclick = () => { S.steps = !S.steps; $('m-steps').textContent = S.steps ? tt('隐藏过程') : tt('显示过程'); $('menu-box').hidden = true; drawLog(); };
$('m-auto').onclick = () => { const e = S.staff.get(S.open); send({ type: 'auto', id: S.open, on: !e?.auto }); $('menu-box').hidden = true; };
$('m-refresh').onclick = () => { send({ type: 'works_refresh', id: S.open, far: true }); toast(tt('在刷新…')); $('menu-box').hidden = true; };
$('stop').onclick = () => { if (confirm(tt('叫 ta 停下手上的活？'))) send({ type: 'stop', id: S.open }); };

// 发话：没在忙就是派活，在忙就是插一句（后台会分）
$('send').onclick = () => {
  const t = $('text').value.trim();
  if (!t && !S.files.length) return;
  if (send({ type: 'assign', id: S.open, text: t || tt('看一下这些照片。'), files: S.files })) { $('text').value = ''; S.files = []; chips(); grow(); }
};
const grow = () => { const t = $('text'); t.style.height = 'auto'; t.style.height = Math.min(t.scrollHeight, (window.visualViewport?.height ?? innerHeight) * 0.4) + 'px'; };
$('text').addEventListener('input', grow);
// 照片：缩到长边 2000 像素以内，转成 JPEG，省流量
$('photo').onchange = async ev => {
  for (const f of [...ev.target.files].slice(0, 6)) {
    try { S.files.push(await shrink(f)); } catch { toast(tt('{name} 读不了', { name: f.name })); }
  }
  ev.target.value = ''; chips();
};
function shrink(file) {
  return new Promise((ok, bad) => {
    const img = new Image(), url = URL.createObjectURL(file);
    img.onload = () => {
      const k = Math.min(1, 2000 / Math.max(img.width, img.height)), c = document.createElement('canvas');
      c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); URL.revokeObjectURL(url);
      const name = (file.name || tt('照片')).replace(/\.[^.]+$/, '') + '.jpg';
      ok({ name, data: c.toDataURL('image/jpeg', 0.85).split(',')[1] });
    };
    img.onerror = bad; img.src = url;
  });
}
function chips() {
  const box = $('chips'); box.textContent = '';
  S.files.forEach((f, i) => { const c = el('button', 'chip', `📷 ${f.name} ✕`); c.onclick = () => { S.files.splice(i, 1); chips(); }; box.append(c); });
}

// ---------- 做过的东西 ----------
const fileUrl = w => `/file?key=${encodeURIComponent(S.key)}&f=${encodeURIComponent(w.file)}`;
const ICON = { pdf: '📄', web: '🌐', video: '🎬', office: '📊', doc: '📝', code: '💻' };
function drawWorks() {
  const box = $('works'); box.textContent = '';
  for (const w of S.works[S.open] ?? []) {
    const t = el('button', 'work'); t.title = w.name;
    if (w.kind === 'image') { const i = new Image(); i.loading = 'lazy'; i.src = fileUrl(w) + `&at=${w.at ?? 0}`; i.alt = w.name; t.append(i); }
    else t.append(el('div', 'k', ICON[w.kind] ?? '📎'));
    t.append(el('div', 'n', w.name));
    t.onclick = () => openWork(w);
    box.append(t);
  }
}
const openWork = w => window.open(fileUrl(w), '_blank');
// 对话里写的文件名对上清单上的哪一样（和游戏 Hud.find_work 一样的规则）
function find(list, link) {
  let q = String(link).replace(/^file:\/\/\/?/, '').replace(/\\/g, '/').toLowerCase();
  const g = q.match(/^\/([a-z])\/(.*)$/); if (g) q = `${g[1]}:/${g[2]}`;
  q = q.replace(/^\.\//, ''); if (!q || q.endsWith('/')) return null;
  const bare = !q.includes('/'); let named = null;
  for (const w of list) for (const f of [w.file, w.far ?? '']) {
    const p = String(f).replace(/\\/g, '/').toLowerCase(); if (!p) continue;
    if (p === q || p.endsWith('/' + q.replace(/^\//, ''))) return w;
    if (bare && !named && p.split('/').pop() === q) named = w;
  }
  return named;
}
function clickFile(link) {
  const w = find(S.works[S.open] ?? [], link);
  if (w) return openWork(w);
  S.want = link; send({ type: 'works_refresh', id: S.open, add: [link] }); toast(tt('在找 {1}…', { 1: link.split(/[\\/]/).pop() }));
}

// ---------- 对话记录 ----------
const TALK = ['task', 'text', 'done', 'error', 'waiting', 'answer'];
function clock(t) {
  const d = new Date(t), now = new Date(), hm = d.toTimeString().slice(0, 5);
  return d.toDateString() === now.toDateString() ? hm : tt('{1}月{2}日 {hm}', { 1: d.getMonth() + 1, 2: d.getDate(), hm });
}
function drawLog() {
  const box = $('log'), d = S.logs[S.open], bottom = box.scrollTop + box.clientHeight >= box.scrollHeight - 30;
  box.textContent = '';
  const log = d?.log ?? [];
  if (!log.length) { box.append(el('p', 'empty', tt('还没有对话。在下面和 ta 说点什么。'))); return; }
  let steps = {}, said = '';
  const flush = () => {
    const n = ks => ks.reduce((a, k) => a + (steps[k] ?? 0), 0), parts = [];
    for (const [ks, t] of [[['read', 'search'], tt('看了 %d 处')], [['code', 'write', 'draw'], tt('写了 %d 次文件')], [['run'], tt('运行了 %d 条命令')], [['delegate'], tt('派了 %d 次活')], [['fail'], tt('%d 次没成功')]]) if (n(ks)) parts.push(t.replace('%d', n(ks)));
    const rest = Object.values(steps).reduce((a, b) => a + b, 0);
    if (rest) box.append(el('div', 'steps', tt('（{1}）', { 1: parts.length ? parts.join(tt('，')) : tt('{rest} 步', { rest }) })));
    steps = {};
  };
  for (const l of log) {
    const k = l.kind, label = String(l.label ?? '').slice(0, 20000);
    if (!S.steps && !TALK.includes(k)) { steps[k] = (steps[k] ?? 0) + 1; continue; }
    flush();
    if (k === 'task') { const b = el('div', 'me'); b.append(el('div', 'when', tt('你　{1}', { 1: clock(l.t) }))); const m = el('div'); m.innerHTML = md(label); b.append(m); box.append(b); }
    else if (k === 'text') { const m = el('div', 'ta'); m.innerHTML = md(label); box.append(m); said = label.trim(); }
    else if (k === 'done') { box.append(el('div', 'done', tt('✓ 交付了　{1}', { 1: clock(l.t) }))); if (label.trim() && label.trim() !== said) { const m = el('div', 'ta'); m.innerHTML = md(label); box.append(m); } }
    else if (k === 'error') { box.append(el('div', 'error', tt('出错了　{1}', { 1: clock(l.t) }))); const m = el('div', 'ta'); m.innerHTML = md(label); box.append(m); }
    else if (k === 'waiting') box.append(el('div', 'waiting', tt('✋ 举手：{label}', { label })));
    else if (k === 'answer') box.append(el('div', 'answer', label));
    else { const s = el('div', 'step', `${clock(l.t)}  ${label.slice(0, 1500)}`); if (l.detail) s.append(el('div', 'd', String(l.detail).slice(0, 1500))); box.append(s); }
  }
  flush();
  if (bottom || !box.dataset.seen) box.scrollTop = box.scrollHeight;
  box.dataset.seen = '1';
}
$('log').addEventListener('click', ev => {
  const a = ev.target.closest('[data-file]'); if (!a) return;
  ev.preventDefault(); clickFile(a.dataset.file);
});

// ---------- 一个小 Markdown：先整段转义，再认格式，所以模型写的 HTML 不会被当成网页 ----------
const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const EXT = 'png|jpe?g|webp|svg|gif|bmp|pdf|html?|mp4|webm|mov|mkv|docx|pptx|xlsx|md|txt|tex|csv|tsv|bib|py|js|mjs|ts|tsx|jsx|css|c|h|cpp|cs|rs|go|java|jl|m|r|sh|ps1|gd|gdshader|lua|sql|json|ya?ml|toml|ipynb';
const W = '\\p{L}\\p{N}\\p{M}_';                    // 名字里的字：各种语言的字母、数字（不只英文）
const IS_FILE = new RegExp(`^(?:[A-Za-z]:)?[^\\s\`'"<>|*?]*[^\\s\`'"<>|*?/\\\\.]\\.(?:${EXT})$`, 'i');
const fileLink = (text, to) => `<a href="#" data-file="${esc(to)}">${text}</a>`;
function inline(s) {
  const keep = [];                                           // 行内代码先收起来，里面不再认格式
  s = s.replace(/`([^`\n]+)`/g, (_, c) => { keep.push(IS_FILE.test(c.trim()) ? fileLink(`<code>${esc(c)}</code>`, c.trim()) : `<code>${esc(c)}</code>`); return `\u0000${keep.length - 1}\u0000`; });
  s = esc(s);
  const park = h => { keep.push(h); return `\u0000${keep.length - 1}\u0000`; };      // 做好的链接也先收起来：后面认文件名时不会认到链接里面去（网址以 .png 结尾的不会被拆坏）
  s = s.replace(/\[([^\]\n]+)\]\(([^)\s]+)\)/g, (_, t, u) => park(/^https?:\/\//.test(u.replace(/&amp;/g, '&')) ? `<a href="${u}" target="_blank" rel="noopener">${t}</a>` : fileLink(t, u.replace(/&amp;/g, '&'))));
  s = s.replace(/(^|[\s(（:：])(https?:\/\/[^\s<>()（）"'，。；、]+)/g, (_, a, u) => a + park(`<a href="${u}" target="_blank" rel="noopener">${u}</a>`));
  // 带文件夹的文件名：中文、日文这些 Unicode 字母也算名字里的字（2026-12-30）
  s = s.replace(new RegExp(`(^|[\\s(（:：，、])((?:[A-Za-z]:)?(?:[${W}.~-]*[\\\\/])+[${W}.-]*\\.(?:${EXT}))(?![${W}])`, 'giu'), (m, a, f) => a + fileLink(f, f.replace(/&amp;/g, '&')));
  // 不带文件夹的光名字：要有认得的扩展名、名字里有中文这类字（英文的 Node.js 这种照旧不算）、前后是空格行首行尾或标点；名字太长的多半是一整句话，不认
  s = s.replace(new RegExp(`(?<![${W}/\\\\.&;"'>=])([${W}][${W}.-]*\\.(?:${EXT}))(?=$|[\\s)）,，。、；;:：!！?？」』”])`, 'giu'), (m, f) => (/[^\x00-\x7f]/.test(f) && f.length <= 40 && f.replace(/\.[^.]+$/, '').length <= 24 ? fileLink(f, f) : m));
  s = s.replace(/\*\*(.+?)\*\*/g, '<b>$1</b>').replace(/__(.+?)__/g, '<b>$1</b>').replace(/(^|[^\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)/g, '$1<i>$2</i>');
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => keep[+i]);
}
function md(text) {
  const lines = String(text).replace(/\r/g, '').split('\n'), out = [];
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    if (/^\s*```/.test(l)) { const code = []; for (i++; i < lines.length && !/^\s*```/.test(lines[i]); i++) code.push(lines[i]); out.push(`<pre><code>${esc(code.join('\n'))}</code></pre>`); continue; }
    if (/^\s*\|.*\|\s*$/.test(l) && /^\s*\|[\s:|-]+\|\s*$/.test(lines[i + 1] ?? '')) {
      const row = r => r.trim().replace(/^\||\|$/g, '').split('|').map(c => inline(c.trim()));
      let h = `<table><tr>${row(l).map(c => `<th>${c}</th>`).join('')}</tr>`;
      for (i += 2; i < lines.length && /^\s*\|.*\|\s*$/.test(lines[i]); i++) h += `<tr>${row(lines[i]).map(c => `<td>${c}</td>`).join('')}</tr>`;
      out.push(h + '</table>'); i--; continue;
    }
    let m;
    if ((m = l.match(/^(#{1,6})\s+(.*)$/))) { out.push(`<h${Math.min(4, m[1].length)}>${inline(m[2])}</h${Math.min(4, m[1].length)}>`); continue; }
    if (/^\s*([-*_])\s*\1\s*\1[\s\-*_]*$/.test(l)) { out.push('<hr>'); continue; }
    if ((m = l.match(/^\s*>\s?(.*)$/))) { out.push(`<blockquote>${inline(m[1])}</blockquote>`); continue; }
    if (/^\s*([-*+]|\d+[.)])\s+/.test(l)) {
      const num = /^\s*\d/.test(l), items = [];
      for (; i < lines.length && /^\s*([-*+]|\d+[.)])\s+/.test(lines[i]); i++) items.push(`<li>${inline(lines[i].replace(/^\s*([-*+]|\d+[.)])\s+/, ''))}</li>`);
      out.push(num ? `<ol>${items.join('')}</ol>` : `<ul>${items.join('')}</ul>`); i--; continue;
    }
    if (!l.trim()) continue;
    const para = [l]; for (i++; i < lines.length && lines[i].trim() && !/^\s*(```|#|>|\||([-*+]|\d+[.)])\s)/.test(lines[i]); i++) para.push(lines[i]); i--;
    out.push(`<p>${para.map(inline).join('<br>')}</p>`);
  }
  return out.join('');
}

// ---------- 新消息提醒（2026-12-29，只有开发版的 https 有）：后台给了公钥才显示“开提醒”；已经开了就不显示 ----------
// iPhone 要先“添加到主屏幕”、从主屏幕打开，而且要点一下按钮才能问通知权限
const unb64 = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - s.length % 4) % 4)), c => c.charCodeAt(0));
const sameKey = (sub, key) => { const a = sub?.options?.applicationServerKey; if (!a) return true; const x = new Uint8Array(a), y = unb64(key); return x.length === y.length && x.every((v, i) => v === y[i]); };
async function pushReady(key) {
  S.pushKey = key; $('alerts').hidden = true;
  if (!key || !window.isSecureContext || !('serviceWorker' in navigator) || !('PushManager' in window) || !('Notification' in window)) return;
  const reg = await navigator.serviceWorker.register('sw.js').catch(() => null); if (!reg) return;
  const sub = await reg.pushManager.getSubscription().catch(() => null);
  if (sub && Notification.permission === 'granted' && sameKey(sub, key)) { send({ type: 'push_sub', sub: sub.toJSON() }); return; }      // 已经开了：再交一次（换过电脑上的名单也不怕）
  $('alerts').hidden = Notification.permission === 'denied';
}
$('alerts').onclick = async () => {
  try {
    if (await Notification.requestPermission() !== 'granted') { $('alerts').hidden = true; return toast(tt('没开成提醒')); }
    const reg = await navigator.serviceWorker.ready, old = await reg.pushManager.getSubscription(); if (old) await old.unsubscribe().catch(() => {});
    const sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: unb64(S.pushKey) });
    if (send({ type: 'push_sub', sub: sub.toJSON() })) $('alerts').hidden = true;
  } catch { toast(tt('没开成提醒')); }
};
// 点了提醒：网页开着就直接打开那位（没开着的，提醒自己会带 #chat=编号 打开网页）
if (typeof navigator !== 'undefined') navigator.serviceWorker?.addEventListener('message', e => { const id = e.data?.open; if (id && S.staff.has(id) && S.open !== id) openChat(id); });

// ---------- 小工具 ----------
function el(tag, cls = '', text) { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; }
function show(page) { for (const p of ['login', 'list', 'chat']) $(p).hidden = p !== page; if (page === 'chat') setTimeout(() => { const b = $('log'); b.scrollTop = b.scrollHeight; }, 0); }
let toastT = 0;
function toast(text, act, actText) {
  const t = $('toast'); t.textContent = text;
  if (act) { const b = el('button', '', actText); b.onclick = () => { t.hidden = true; act(); }; t.append(b); }
  t.hidden = false; clearTimeout(toastT); toastT = setTimeout(() => { t.hidden = true; }, act ? 8000 : 3500);
}
const buzz = () => { try { navigator.vibrate?.(80); } catch { /* iPhone 不支持震动 */ } };
// 整页固定（用户 2026-12-29）：页面高度跟着看得见的那块走（iPhone 弹出键盘时网页本身不变矮，输入框会被顶出去），整页被系统挪开了就挪回来；放大着看时不管
function fit() {
  const v = window.visualViewport; if (v && v.scale > 1.01) return;
  document.documentElement.style.setProperty('--app-h', `${Math.round(v?.height ?? innerHeight)}px`);
  if (scrollX || scrollY) scrollTo(0, 0);
}
// 滑动中松手不算点（用户 2026-12-29：上下滑时误点进了别的页面）：手指动过 10 像素，或者手指刚停住一个还在惯性滚动的框，这一下的点击不要
const tap = { x: 0, y: 0, moved: false, down: false, up: 0, rolled: 0 };
function guard() {
  const o = { passive: true, capture: true };
  addEventListener('touchstart', e => { const t = e.touches[0]; Object.assign(tap, { x: t.clientX, y: t.clientY, lx: t.clientX, ly: t.clientY, down: true, moved: Date.now() - tap.rolled < 150 }); }, o);
  addEventListener('touchmove', e => { const t = e.touches[0]; if (Math.hypot(t.clientX - tap.x, t.clientY - tap.y) > 10) tap.moved = true; }, o);
  // 一根手指滑：手指下面没有哪个框还能往这个方向滚，就不让滑（整页不会被拖动、回弹，也不会左右滑出空白或滑回上一页）；代码块、表格、做过的东西那一排照样自己滚
  addEventListener('touchmove', e => {
    if (e.touches.length !== 1 || !e.cancelable) return;                       // 两指缩放不管
    const t = e.touches[0], dx = t.clientX - (tap.lx ?? tap.x), dy = t.clientY - (tap.ly ?? tap.y); tap.lx = t.clientX; tap.ly = t.clientY;
    if ((!dx && !dy) || Math.hypot(t.clientX - tap.x, t.clientY - tap.y) < 8) return;      // 点的时候手指总会抖一点：那不是滑，不拦（拦了这一下点击就没了）
    const side = Math.abs(dx) > Math.abs(dy);
    for (let n = e.target instanceof Element ? e.target : null; n && n !== document.body; n = n.parentElement) {
      const ov = getComputedStyle(n)[side ? 'overflowX' : 'overflowY']; if (ov !== 'auto' && ov !== 'scroll') continue;
      if (side ? (dx < 0 ? n.scrollLeft + n.clientWidth < n.scrollWidth - 1 : n.scrollLeft > 0) : (dy < 0 ? n.scrollTop + n.clientHeight < n.scrollHeight - 1 : n.scrollTop > 0)) return;
    }
    e.preventDefault();
  }, { passive: false, capture: true });
  addEventListener('touchend', () => { tap.down = false; tap.up = Date.now(); }, o);
  addEventListener('scroll', () => { if (tap.down || Date.now() - tap.up < 1500) tap.rolled = Date.now(); }, o);      // 只算手指滑出来的滚动（新消息自动滚到底不算）
  addEventListener('click', e => { if (tap.moved) { e.preventDefault(); e.stopPropagation(); tap.moved = false; } }, true);
  window.visualViewport?.addEventListener('resize', fit); window.visualViewport?.addEventListener('scroll', fit); addEventListener('resize', fit); fit();
}
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') { S.away = Date.now(); keep(); } else back(); });
if (typeof addEventListener === 'function') {
  addEventListener('pagehide', () => { S.away = Date.now(); keep(); });
  addEventListener('pageshow', e => { if (e.persisted) { S.away = S.away || 1; back(); } });      // 从后退缓存回来
  addEventListener('focus', back);
  addEventListener('online', () => { S.away = S.away || 1; back(); });      // 网络回来了：旧的那条肯定不行了
  setInterval(() => { if (document.visibilityState !== 'hidden' && S.up) ping(3000); }, 20000);      // 看着的时候：一直没动静也问一声
}
if (typeof module !== 'undefined') module.exports = { md, find, doing };       // 测试用
else { guard(); setLang(localStorage.getItem('office_lang') || (/^zh/i.test(navigator.language) ? 'zh' : 'en')).finally(startKey); }
