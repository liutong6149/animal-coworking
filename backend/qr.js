// 二维码：把手机遥控的地址画成二维码，手机扫一下就打开。纠错 M 级、字节模式、版本 1–6（最多 106 个字节，地址加钥匙够用）。
// 不用外部的库；做法照二维码标准（ISO/IEC 18004）。返回一行一个字符串，'1' 是黑格；太长画不了返回 null
const TABLE = [null, // 每个版本（M 级）：[总码字数, 每块纠错码字数, 块数]
  [26, 10, 1], [44, 16, 1], [70, 26, 1], [100, 18, 2], [134, 24, 2], [172, 16, 4]];
const ALIGN = [null, [], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34]];

const mul = (x, y) => { let z = 0; for (let i = 7; i >= 0; i--) { z = (z << 1) ^ ((z >>> 7) * 0x11d); z ^= ((y >>> i) & 1) * x; } return z; };
function divisor(n) {
  const r = new Array(n).fill(0); r[n - 1] = 1; let root = 1;
  for (let i = 0; i < n; i++) { for (let j = 0; j < n; j++) { r[j] = mul(r[j], root); if (j + 1 < n) r[j] ^= r[j + 1]; } root = mul(root, 2); }
  return r;
}
function remainder(data, div) {
  const r = new Array(div.length).fill(0);
  for (const b of data) { const f = b ^ r.shift(); r.push(0); div.forEach((c, i) => { r[i] ^= mul(c, f); }); }
  return r;
}

export function qr(text) {
  const bytes = [...Buffer.from(String(text), 'utf8')];
  let ver = 1;
  for (; ver <= 6; ver++) { const [total, ec, blocks] = TABLE[ver]; if (4 + 8 + bytes.length * 8 <= (total - ec * blocks) * 8) break; }
  if (ver > 6) return null;
  const [total, ecLen, nb] = TABLE[ver], dataLen = total - ecLen * nb, size = ver * 4 + 17;
  // 数据：模式 0100、长度 8 位、内容、结束符，补到整字节，再用 EC 11 填满
  const bits = []; const put = (v, n) => { for (let i = n - 1; i >= 0; i--) bits.push((v >>> i) & 1); };
  put(4, 4); put(bytes.length, 8); for (const b of bytes) put(b, 8);
  put(0, Math.min(4, dataLen * 8 - bits.length)); while (bits.length % 8) bits.push(0);
  const data = []; for (let i = 0; i < bits.length; i += 8) data.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  for (let p = 0xec; data.length < dataLen; p ^= 0xec ^ 0x11) data.push(p);
  // 分块、算纠错码，再交错排
  const per = dataLen / nb, div = divisor(ecLen), blocks = [];
  for (let b = 0; b < nb; b++) { const d = data.slice(b * per, (b + 1) * per); blocks.push([d, remainder(d, div)]); }
  const words = [];
  for (let i = 0; i < per; i++) for (const [d] of blocks) words.push(d[i]);
  for (let i = 0; i < ecLen; i++) for (const [, e] of blocks) words.push(e[i]);
  // 固定的图案：三个定位角、时序线、对齐块、格式信息的位置
  const m = Array.from({ length: size }, () => new Array(size).fill(0)), fn = Array.from({ length: size }, () => new Array(size).fill(false));
  const set = (x, y, v) => { m[y][x] = v ? 1 : 0; fn[y][x] = true; };
  for (let i = 0; i < size; i++) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0); }
  const finder = (cx, cy) => { for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) { const x = cx + dx, y = cy + dy, d = Math.max(Math.abs(dx), Math.abs(dy)); if (x >= 0 && x < size && y >= 0 && y < size) set(x, y, d !== 2 && d !== 4); } };
  finder(3, 3); finder(size - 4, 3); finder(3, size - 4);
  const al = ALIGN[ver];
  for (const ay of al) for (const ax of al) {
    if ((ax === 6 && ay === 6) || (ax === 6 && ay === al.at(-1)) || (ax === al.at(-1) && ay === 6)) continue;
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) set(ax + dx, ay + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
  }
  const format = mask => {
    const d = (0 << 3) | mask; let r = d; for (let i = 0; i < 10; i++) r = (r << 1) ^ ((r >>> 9) * 0x537);
    const f = ((d << 10) | r) ^ 0x5412, bit = i => (f >>> i) & 1;
    for (let i = 0; i <= 5; i++) set(8, i, bit(i));
    set(8, 7, bit(6)); set(8, 8, bit(7)); set(7, 8, bit(8));
    for (let i = 9; i < 15; i++) set(14 - i, 8, bit(i));
    for (let i = 0; i < 8; i++) set(size - 1 - i, 8, bit(i));
    for (let i = 8; i < 15; i++) set(8, size - 15 + i, bit(i));
    set(8, size - 8, 1);                                    // 固定的一个黑格
  };
  format(0);                                                // 先占住位置
  // 数据从右下角开始，两列一组上下来回填
  let k = 0;
  for (let right = size - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let v = 0; v < size; v++) for (let j = 0; j < 2; j++) {
      const x = right - j, y = ((right + 1) & 2) === 0 ? size - 1 - v : v;
      if (!fn[y][x] && k < words.length * 8) { m[y][x] = (words[k >>> 3] >>> (7 - (k & 7))) & 1; k++; }
    }
  }
  // 八种掩码挑扣分最少的
  const MASKS = [(x, y) => (x + y) % 2 === 0, (x, y) => y % 2 === 0, x => x % 3 === 0, (x, y) => (x + y) % 3 === 0, (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0,
    (x, y) => (x * y) % 2 + (x * y) % 3 === 0, (x, y) => ((x * y) % 2 + (x * y) % 3) % 2 === 0, (x, y) => (((x + y) % 2) + (x * y) % 3) % 2 === 0];
  const flip = i => { for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) if (!fn[y][x] && MASKS[i](x, y)) m[y][x] ^= 1; };
  let best = 0, low = Infinity;
  for (let i = 0; i < 8; i++) { flip(i); format(i); const s = penalty(m); if (s < low) { low = s; best = i; } flip(i); }
  flip(best); format(best);
  return m.map(r => r.join(''));
}

// 扣分：一行或一列连着 5 个以上同色、2×2 同色块、像定位角的图样、黑白比例偏
function penalty(m) {
  const n = m.length; let s = 0, dark = 0;
  const lines = [...m, ...m[0].map((_, x) => m.map(r => r[x]))];
  for (const l of lines) {
    let run = 1;
    for (let i = 1; i <= n; i++) { if (i < n && l[i] === l[i - 1]) run++; else { if (run >= 5) s += run - 2; run = 1; } }
    const t = l.join('');
    for (const p of ['00001011101', '10111010000']) for (let i = t.indexOf(p); i >= 0; i = t.indexOf(p, i + 1)) s += 40;
  }
  for (let y = 0; y < n - 1; y++) for (let x = 0; x < n - 1; x++) { const c = m[y][x]; if (c === m[y][x + 1] && c === m[y + 1][x] && c === m[y + 1][x + 1]) s += 3; }
  for (const r of m) for (const c of r) dark += c;
  return s + Math.floor(Math.abs(dark * 20 - n * n * 10) / (n * n)) * 10;
}
