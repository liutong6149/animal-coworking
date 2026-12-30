// 从还没写完的 JSON 里取出某个字符串字段（逐字输出时用）。取不到返回 null。
export function partialField(json, key) {
  const m = new RegExp(`"${key}"\\s*:\\s*"`).exec(json);
  if (!m) return null;
  let i = m.index + m[0].length, end = i;
  while (end < json.length && json[end] !== '"') end += json[end] === '\\' ? 2 : 1;
  let raw = json.slice(i, Math.min(end, json.length));
  for (let cut = 0; cut < 7; cut++) {             // 末尾可能断在转义符中间
    try { return JSON.parse(`"${raw.slice(0, raw.length - cut)}"`); } catch { /* 再短一点 */ }
  }
  return null;
}
