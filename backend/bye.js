// 游戏关掉以后由 start.ps1 运行：请后台收尾（停下手里的活、把新说的话接回原对话），说说结果。
import { WebSocket } from 'ws';
const ws = new WebSocket(`ws://127.0.0.1:${process.env.OFFICE_PORT ?? 8761}/?key=${process.env.OFFICE_KEY ?? ''}`);
const end = code => { clearTimeout(late); process.exitCode = code; ws.terminate(); };
const late = setTimeout(() => { console.log('收尾没有做完，下次启动时会接着做。'); end(1); }, 110000);
ws.on('open', () => ws.send(JSON.stringify({ type: 'bye' })));
ws.on('message', raw => { const m = JSON.parse(raw); if (m.type === 'bye') { for (const l of m.lines) console.log(l); end(0); } });
ws.on('error', () => end(1));
