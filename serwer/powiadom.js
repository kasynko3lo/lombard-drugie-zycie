/* Serwer powiadomień Lombixa: dostaje z bazy jednorazowy numer wiadomości, odbiera ją, szyfruje i wysyła na telefon.
   Klucz prywatny (VAPID) jest tylko w ustawieniach Workera w Cloudflare, nigdy w repozytorium. */
const PUSH = /^https:\/\/(fcm\.googleapis\.com|web\.push\.apple\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+(\.[a-z0-9-]+)*\.notify\.windows\.com)\//, UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const T = new TextEncoder(), b64 = b => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''), un = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0)), cat = (...a) => { const o = new Uint8Array(a.reduce((n, x) => n + x.length, 0)); let i = 0; for (const x of a) { o.set(x, i); i += x.length; } return o; };
const hkdf = async (salt, ikm, info, n) => new Uint8Array(await crypto.subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info }, await crypto.subtle.importKey('raw', ikm, 'HKDF', false, ['deriveBits']), n * 8));

/* RFC 8291 + 8188 (aes128gcm) */
export async function seal(sub, text) {
  const ua = un(sub.p256dh), kp = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']), pub = new Uint8Array(await crypto.subtle.exportKey('raw', kp.publicKey)), salt = crypto.getRandomValues(new Uint8Array(16));
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: await crypto.subtle.importKey('raw', ua, { name: 'ECDH', namedCurve: 'P-256' }, false, []) }, kp.privateKey, 256));
  const ikm = await hkdf(un(sub.auth), ecdh, cat(T.encode('WebPush: info\0'), ua, pub), 32), key = await hkdf(salt, ikm, T.encode('Content-Encoding: aes128gcm\0'), 16), iv = await hkdf(salt, ikm, T.encode('Content-Encoding: nonce\0'), 12);
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await crypto.subtle.importKey('raw', key, 'AES-GCM', false, ['encrypt']), cat(T.encode(text), new Uint8Array([2]))));
  return cat(salt, new Uint8Array([0, 0, 16, 0, 65]), pub, ct);
}
/* podpis, po którym Google i Apple wiedzą, że to Lombix */
export async function vapid(url, env) {
  const p = un(env.VAPID_PUBLIC), key = await crypto.subtle.importKey('jwk', { kty: 'EC', crv: 'P-256', x: b64(p.slice(1, 33)), y: b64(p.slice(33)), d: env.VAPID_PRIVATE, ext: true }, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const h = b64(T.encode('{"typ":"JWT","alg":"ES256"}')) + '.' + b64(T.encode(JSON.stringify({ aud: new URL(url).origin, exp: Math.floor(Date.now() / 1000) + 43200, sub: 'https://lombix.pl' })));
  return 'vapid t=' + h + '.' + b64(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, T.encode(h))) + ', k=' + env.VAPID_PUBLIC;
}
const rpc = (env, f, a) => fetch(env.SB_URL + '/rest/v1/rpc/' + f, { method: 'POST', headers: { apikey: env.SB_KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(a) });

export default {
  async fetch(req, env, ctx) {
    const u = new URL(req.url);
    if (u.pathname === '/ok') return new Response('Powiadomienia działają', { headers: { 'content-type': 'text/plain; charset=utf-8' } });
    if (u.pathname !== '/wyslij' || req.method !== 'POST' || +req.headers.get('content-length') > 200) return new Response('', { status: 404 });
    let k; try { k = (await req.json()).k; } catch (e) { } if (typeof k !== 'string' || !UUID.test(k)) return new Response('', { status: 400 });
    const r = await rpc(env, 'push_take', { p_key: k }), m = r.ok ? await r.json() : null; if (!m || !Array.isArray(m.subs)) return new Response('', { status: 404 });
    const text = JSON.stringify({ t: m.title, b: m.body, u: m.url, g: m.tag });
    ctx.waitUntil(Promise.allSettled(m.subs.slice(0, 5).filter(s => PUSH.test(s.endpoint)).map(async s => {
      const a = await fetch(s.endpoint, { method: 'POST', redirect: 'manual', headers: { Authorization: await vapid(s.endpoint, env), 'Content-Encoding': 'aes128gcm', 'Content-Type': 'application/octet-stream', TTL: m.tag === 'ekipa' ? '900' : '86400', Urgency: m.tag === 'ekipa' ? 'high' : 'normal' }, body: await seal(s, text) });
      if (a.status === 404 || a.status === 410) await rpc(env, 'push_dead', { p_key: k, p_endpoint: s.endpoint }); else if (!a.ok) console.log('push', a.status, new URL(s.endpoint).host, (await a.text()).slice(0, 160));
    })));
    return new Response('ok');
  }
};
