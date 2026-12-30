/* Serwer trybu „Zadyma”: przekazuje ruch między graczami jednego lombardu.
   Nic nie zapisuje. Wpuszcza tylko zalogowanego członka lombardu (sprawdza to w Supabase jego własnym tokenem). */
import { DurableObject } from 'cloudflare:workers';

const OK_ORIGIN = /^https:\/\/(lombix\.pl|www\.lombix\.pl|lombix\.pages\.dev|kasynko3lo\.github\.io)$/, UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function member(env, token, shop) {
  const r = await fetch(env.SB_URL + '/rest/v1/rpc/my_shops', { method: 'POST', headers: { apikey: env.SB_KEY, Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' }, body: '{}' });
  if (!r.ok) return null;
  const l = await r.json(); if (!Array.isArray(l) || !l.some(x => x && x.id === shop)) return null;
  /* podpis tokena sprawdził już Supabase, więc można z niego wziąć numer gracza */
  try { const p = JSON.parse(atob(token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))); return UUID.test(p.sub) ? p.sub : null; } catch (e) { return null; }
}

export default {
  async fetch(req, env) {
    const u = new URL(req.url);
    if (u.pathname === '/ok') return new Response('Zadyma działa', { headers: { 'content-type': 'text/plain; charset=utf-8' } });
    if (u.pathname !== '/gra' || req.headers.get('Upgrade') !== 'websocket') return new Response('', { status: 404 });
    if (!OK_ORIGIN.test(req.headers.get('Origin') || '')) return new Response('', { status: 403 });
    const shop = u.searchParams.get('l') || '', [name, token] = (req.headers.get('Sec-WebSocket-Protocol') || '').split(',').map(x => x.trim());
    if (!UUID.test(shop) || name !== 'lombix' || !token || token.length > 6000) return new Response('', { status: 400 });
    const uid = await member(env, token, shop); if (!uid) return new Response('', { status: 401 });
    const h = new Headers(req.headers); h.set('x-gracz', uid); h.delete('Sec-WebSocket-Protocol');
    /* wyprawa busem, osiedle i stary dom mają własne pokoje, żeby nie mieszały się z Zadymą */
    return env.POKOJ.get(env.POKOJ.idFromName(['w', 'm', 'd', 'k'].includes(u.searchParams.get('g')) ? shop + ':' + u.searchParams.get('g') : shop)).fetch(new Request('https://pokoj/gra', { headers: h }));
  }
};

export class Pokoj extends DurableObject {
  constructor(ctx, env) { super(ctx, env); this.rate = new Map(); this.last = new Map(); }
  list() { return this.ctx.getWebSockets().filter(w => w.readyState === 1).map(w => ({ w, a: w.deserializeAttachment() || {} })).filter(x => x.a.uid).sort((p, q) => p.a.o - q.a.o); }
  room(skip) { const l = this.list().filter(x => x.w !== skip), m = '#' + JSON.stringify({ ids: l.map(x => x.a.uid) }); l.forEach(x => { try { x.w.send(m); } catch (e) { } }); }
  async fetch(req) {
    const uid = req.headers.get('x-gracz'); let l = this.list();
    /* to samo konto na drugim urządzeniu: stare połączenie się zamyka */
    l.filter(x => x.a.uid === uid).forEach(x => { x.w.serializeAttachment({}); try { x.w.close(4001, 'inne urzadzenie'); } catch (e) { } });
    l = l.filter(x => x.a.uid !== uid); if (l.length >= 4) return new Response('', { status: 409 });
    const p = new WebSocketPair(); this.ctx.acceptWebSocket(p[1]); p[1].serializeAttachment({ uid, o: l.length ? l[l.length - 1].a.o + 1 : 1000 }); this.last.set(uid, Date.now()); this.room();
    return new Response(null, { status: 101, webSocket: p[0], headers: { 'Sec-WebSocket-Protocol': 'lombix' } });
  }
  webSocketMessage(w, m) {
    const a = w.deserializeAttachment(); if (!a || !a.uid || typeof m !== 'string' || m.length > 40000) return;
    const t = Date.now(), r = this.rate.get(a.uid) || { t, n: 0 }; if (t - r.t > 1000) { r.t = t; r.n = 0; } this.rate.set(a.uid, r); if (++r.n > 70) { if (r.n > 500) w.close(4002, 'za szybko'); return; }
    const l = this.list();
    if (m === '#przejmij') { /* prowadzący zamilkł: grę przejmuje następny */
      const h = l[0]; if (h && h.a.uid !== a.uid && t - (this.last.get(h.a.uid) || 0) > 2200) { w.serializeAttachment({ uid: a.uid, o: h.a.o - 1 }); this.room(); }
      return;
    }
    if (m[0] === '#') return;
    this.last.set(a.uid, t); const o = a.uid + '|' + m; for (const x of l) if (x.w !== w) { try { x.w.send(o); } catch (e) { } }
  }
  webSocketClose(w) { try { w.close(); } catch (e) { } this.room(w); }
  webSocketError(w) { this.room(w); }
}
