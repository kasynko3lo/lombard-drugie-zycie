// lombix.pl/skad: przybliżone miejsce i dostawca internetu tego, kto pyta. Nic nie zapisuje i nie podaje adresu IP.
export const onRequestGet = ({ request }) => {
  const c = request.cf || {}, t = v => String(v || '').slice(0, 60);
  return new Response(JSON.stringify({ city: t(c.city), region: t(c.region), cc: t(c.country).slice(0, 2), isp: t(c.asOrganization) }), { headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'private, no-store' } });
};
