/* Lombix: powiadomienia na telefon. Ten plik niczego nie zapamiętuje, więc gra zawsze ładuje się świeża. */
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  let d = {}; try { d = e.data.json(); } catch (x) { }
  e.waitUntil((async () => {
    const L = await self.clients.matchAll({ type: 'window', includeUncontrolled: true }), on = L.find(c => c.focused);
    /* gra jest właśnie otwarta: wystarczy to, co widać w środku (Apple wymaga jednak pokazania każdej wiadomości) */
    if (on && d.g !== 'test' && !/iphone|ipad|macintosh/i.test(self.navigator.userAgent)) return;
    await self.registration.showNotification(String(d.t || 'Lombix'), { body: String(d.b || ''), icon: 'icon-192.png?v=4', badge: 'badge.png', tag: String(d.g || 'lombix'), data: { u: String(d.u || '') }, vibrate: [60, 40, 90], lang: 'pl' });
  })());
});
self.addEventListener('notificationclick', e => {
  e.notification.close(); const u = /^[a-z]{0,12}$/.test(e.notification.data && e.notification.data.u || '') ? e.notification.data.u : '';
  e.waitUntil((async () => {
    const L = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    if (L.length) { try { await L[0].focus(); } catch (x) { } L[0].postMessage({ lombix: 'otworz', u }); return; }
    await self.clients.openWindow('./' + (u ? '?otworz=' + u : ''));
  })());
});
