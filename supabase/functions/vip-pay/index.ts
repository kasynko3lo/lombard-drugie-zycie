// Lombix: płatność kodem BLIK przez Stripe Checkout.
// Kod BLIK gracz wpisuje na stronie Stripe, nigdy w grze. VIP włącza się po potwierdzeniu wpłaty przez Stripe.
// Sekrety funkcji: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, SITE_URL (adres gry). „Verify JWT” musi być wyłączone,
// bo Stripe nie loguje się do Supabase; funkcja sama sprawdza gracza i podpis Stripe.
const env = (k: string) => Deno.env.get(k) ?? "";
const dict = (k: string) => { try { return JSON.parse(env(k)).default ?? ""; } catch { return ""; } };
const URL_ = env("SUPABASE_URL");
const PUB = dict("SUPABASE_PUBLISHABLE_KEYS") || env("SUPABASE_ANON_KEY");
const SECRET = dict("SUPABASE_SECRET_KEYS") || env("SUPABASE_SERVICE_ROLE_KEY");
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const out = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...CORS, "Content-Type": "application/json" } });

async function rpc(name: string, args: unknown, key: string, bearer?: string) {
  const headers: Record<string, string> = { apikey: key, "Content-Type": "application/json" };
  if (bearer) headers.Authorization = bearer;
  else if (key.startsWith("eyJ")) headers.Authorization = "Bearer " + key; // stary klucz service_role
  const r = await fetch(`${URL_}/rest/v1/rpc/${name}`, { method: "POST", headers, body: JSON.stringify(args) });
  const t = await r.text();
  if (!r.ok) { let m = t; try { m = JSON.parse(t).message ?? t; } catch { /* zwykły tekst */ } throw new Error(m); }
  return t ? JSON.parse(t) : null;
}

export async function signed(body: string, header: string, secret: string, now = Date.now()) {
  const parts = header.split(",").map((p) => p.trim().split("="));
  const t = parts.find((p) => p[0] === "t")?.[1] ?? "";
  if (!secret || !/^\d+$/.test(t) || Math.abs(now / 1000 - +t) > 300) return false;
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = [...new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(`${t}.${body}`)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  return parts.filter((p) => p[0] === "v1").some(([, s]) => {
    if (!s || s.length !== mac.length) return false;
    let d = 0; for (let i = 0; i < mac.length; i++) d |= s.charCodeAt(i) ^ mac.charCodeAt(i);
    return d === 0;
  });
}

async function webhook(req: Request) {
  const body = await req.text();
  if (!(await signed(body, req.headers.get("stripe-signature") ?? "", env("STRIPE_WEBHOOK_SECRET")))) return out({ error: "signature" }, 400);
  const ev = JSON.parse(body), s = ev.data?.object;
  if (!["checkout.session.completed", "checkout.session.async_payment_succeeded"].includes(ev.type)) return out({ ok: true });
  const id = Number(s?.metadata?.vip_order);
  if (s.payment_status !== "paid" || s.currency !== "pln" || !Number.isSafeInteger(id) || id < 1) return out({ ok: true });
  // błąd zwraca 500, dzięki czemu Stripe ponowi powiadomienie
  try { return out({ ok: await rpc("vip_order_autopay", { p_id: id, p_ref: s.id, p_grosze: s.amount_total }, SECRET) }); }
  catch (e) { console.error("autopay", id, e); return out({ error: "autopay" }, 500); }
}

async function checkout(req: Request) {
  const bearer = req.headers.get("authorization") ?? "", site = env("SITE_URL").replace(/\?.*$/, "");
  if (!env("STRIPE_SECRET_KEY") || !site) return out({ error: "not_configured" }, 503);
  let o;
  try { o = await rpc("vip_order_start", { p_method: "blik" }, PUB, bearer); } // baza sprawdza gracza i cenę
  catch (e) { return out({ error: String((e as Error).message).slice(0, 80) }, 400); }
  if (!o || o.status !== "new") return out({ error: "order_state" }, 409);
  const f = new URLSearchParams({
    mode: "payment", locale: "pl", success_url: site + "?vip=ok", cancel_url: site + "?vip=stop", client_reference_id: String(o.id),
    "metadata[vip_order]": String(o.id), "payment_method_types[0]": "blik", "line_items[0][quantity]": "1",
    "line_items[0][price_data][currency]": "pln", "line_items[0][price_data][unit_amount]": String(o.amount * 100),
    "line_items[0][price_data][product_data][name]": "Lombix VIP (" + o.code + ")", expires_at: String(Math.floor(Date.now() / 1000) + 31 * 60),
  });
  const r = await fetch("https://api.stripe.com/v1/checkout/sessions", { method: "POST", headers: { Authorization: "Bearer " + env("STRIPE_SECRET_KEY"), "Content-Type": "application/x-www-form-urlencoded" }, body: f });
  const s = await r.json();
  if (!r.ok || !s.url) { console.error("stripe", s.error?.message); return out({ error: "provider" }, 502); }
  return out({ url: s.url });
}

Deno.serve((req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return out({ error: "method" }, 405);
  return req.headers.has("stripe-signature") ? webhook(req) : checkout(req);
});
