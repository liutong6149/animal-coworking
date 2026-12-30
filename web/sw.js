// 新消息提醒（2026-12-29，只有开发版的 https 有）：收到推送就弹一条（员工名 + 一句）；点开进那位员工的对话。
// 不管网络请求、不缓存东西，网页照旧每次从电脑上拿。
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  let m = {}; try { m = e.data ? e.data.json() : {}; } catch { m = { body: e.data ? e.data.text() : '' }; }
  e.waitUntil(self.registration.showNotification(m.title || 'Animal Coworking', { body: m.body || '', tag: m.id || 'office', renotify: true, data: { id: m.id || '' }, icon: 'icon.png', badge: 'icon.png' }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const id = (e.notification.data && e.notification.data.id) || '';
  e.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    if (all.length) { await all[0].focus(); all[0].postMessage({ open: id }); return; }      // 网页开着：叫它打开那位
    await self.clients.openWindow(id ? `/#chat=${encodeURIComponent(id)}` : '/');
  })());
});
