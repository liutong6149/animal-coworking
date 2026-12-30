// 测试用的假 Gemini API：让真的 Gemini CLI 在没有账号的情况下也能跑完一轮（GOOGLE_GEMINI_BASE_URL 指到这里）。
// 按剧本回话：用户第一句来了先调工具，工具结果回来再调下一个，最后说一句话收尾。每次请求都记下来
import http from 'node:http';

export function fakeGemini({ script = [], log = () => {} } = {}) {
  const seen = [];
  const server = http.createServer((req, res) => {
    let body = '';
    req.on('data', d => (body += d));
    req.on('end', () => {
      let j = {}; try { j = JSON.parse(body || '{}'); } catch { /* 不是 JSON */ }
      seen.push({ method: req.method, url: req.url, body: j }); log(req.method, req.url);
      if (/:countTokens/.test(req.url)) { res.writeHead(200, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ totalTokens: 10 })); }
      if (!/:(stream)?[gG]enerateContent/.test(req.url)) { res.writeHead(404, { 'Content-Type': 'application/json' }); return res.end(JSON.stringify({ error: { code: 404, message: 'not here', status: 'NOT_FOUND' } })); }
      // 这是主对话还是别的小请求（起标题、判断下一个说话的是谁之类）：主对话带着工具清单
      const main = (j.tools ?? []).some(t => (t.functionDeclarations ?? []).length);
      const turns = (j.contents ?? []).filter(c => c.role === 'user' && c.parts?.some(p => p.functionResponse)).length;
      const step = main ? script[turns] ?? { text: '做完了。' } : { text: '{"reasoning":"ok","next_speaker":"user"}' };
      const parts = step.call ? [{ functionCall: { name: step.call, args: step.args ?? {} } }] : [{ text: step.text }];
      const chunk = { candidates: [{ content: { role: 'model', parts }, finishReason: 'STOP', index: 0 }], usageMetadata: { promptTokenCount: 10, candidatesTokenCount: 5, totalTokenCount: 15 }, modelVersion: 'gemini-fake' };
      if (/stream/.test(req.url)) { res.writeHead(200, { 'Content-Type': 'text/event-stream' }); res.end(`data: ${JSON.stringify(chunk)}\r\n\r\n`); }
      else { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(chunk)); }
    });
  });
  return new Promise(ok => server.listen(0, '127.0.0.1', () => ok({ url: `http://127.0.0.1:${server.address().port}`, seen, close: () => server.close() })));
}
