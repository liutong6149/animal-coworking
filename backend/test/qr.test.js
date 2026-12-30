// 二维码：大小随内容长短、三个定位角、时序线、太长画不了。能不能被手机读出来另外用 zxing 对过（见 PLAN：手机遥控）
import test from 'node:test';
import assert from 'node:assert/strict';
import { qr } from '../qr.js';

test('二维码的固定图案和大小', () => {
  const sizes = [['hi', 21], ['http://100.100.10.20:8762/?k=ab3d-7fgh-k2mn', 33], ['y'.repeat(100), 41]];
  for (const [t, n] of sizes) {
    const m = qr(t); assert.equal(m.length, n, t); assert.ok(m.every(r => r.length === n && /^[01]+$/.test(r)));
    for (const [x, y] of [[0, 0], [n - 7, 0], [0, n - 7]]) {           // 定位角：外圈黑、里面一圈白、中间 3×3 黑
      assert.equal(m[y].slice(x, x + 7), '1111111'); assert.equal(m[y + 1].slice(x, x + 7), '1000001'); assert.equal(m[y + 3].slice(x, x + 7), '1011101');
    }
    for (let i = 8; i < n - 8; i++) { assert.equal(m[6][i], i % 2 ? '0' : '1'); assert.equal(m[i][6], i % 2 ? '0' : '1'); }      // 时序线
    assert.equal(m[n - 8][8], '1', '固定的那个黑格');
  }
  assert.equal(qr('z'.repeat(107)), null, '太长就不画');
  assert.notDeepEqual(qr('a'), qr('b'));
});
