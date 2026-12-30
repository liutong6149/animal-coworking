// 玩家改过的平面图：每间房只记是哪种、在走廊哪一侧、从哪里开始。里面长什么样在 game/data/rooms。
// kinds 只给当前场景能盖的那些（办公楼和星际战舰各有各的房间）；rule 来自户型文件：
// boss 是哪种房间不能拆（默认老板办公室；写空字符串就是没有，比如星际战舰的舰桥不在清单里），span 是走廊最多伸到哪（默认 -60..90），
// sides 是能挂房间的几边（默认走廊南北两侧；环形户型是东南西北），least 是至少几间（默认 1）。fixed 的房间种类（舰桥、气闸）不能盖
import { tt } from './lang.js';
export function checkRooms(list, kinds, rule = {}) {
  const boss = rule.boss ?? 'boss', [lo, hi] = Array.isArray(rule.span) ? rule.span : [-60, 90], sides = Array.isArray(rule.sides) ? rule.sides : ['north', 'south'];
  if (!Array.isArray(list) || list.length < (rule.least ?? 1) || list.length > 24) throw new Error(tt('房间数量不对'));
  const ids = new Set(), count = {};
  const rooms = list.map(r => {
    const k = kinds[r?.kind], id = String(r?.id ?? '');
    if (!k) throw new Error(tt('没有这种房间'));
    if (k.fixed) throw new Error(tt('{name}不能另盖', { name: k.name }));
    if (!/^[\w-]{1,20}$/.test(id) || ids.has(id)) throw new Error(tt('房间编号不对'));
    if (!sides.includes(r.side) || !Number.isFinite(r.x) || r.x < lo || r.x + k.w > hi) throw new Error(tt('房间位置不对'));
    ids.add(id); count[r.kind] = (count[r.kind] ?? 0) + 1;
    if (k.most && count[r.kind] > k.most) throw new Error(tt('{name}只能有 {most} 间', { name: k.name, most: k.most }));
    return { id, kind: r.kind, name: String(r.name ?? '').replace(/[\r\n]+/g, ' ').trim().slice(0, 12) || k.name, side: r.side, x: r.x, ...(typeof r.board === 'boolean' ? { board: r.board } : {}) };      // board：这间要不要公司看板，没写就按房间种类
  });
  for (const a of rooms) for (const b of rooms) if (a !== b && a.side === b.side && a.x < b.x + kinds[b.kind].w - 0.01 && b.x < a.x + kinds[a.kind].w - 0.01) throw new Error(tt('{name}和{name2}重叠了', { name: a.name, name2: b.name }));
  if (boss && !count[boss]) throw new Error(tt('{1}不能拆', { 1: kinds[boss]?.name ?? tt('老板办公室') }));
  if (rule.gate) for (const r of rooms) if (r.side === rule.gate.side && r.x < rule.gate.x + rule.gate.w - 0.01 && rule.gate.x < r.x + kinds[r.kind].w - 0.01) throw new Error(tt('{name}压到大门了', { name: r.name }));
  return rooms;
}
