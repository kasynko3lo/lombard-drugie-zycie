/* Lista rzeczy do sprawdzenia w panelu administratora (sekcja Testy).
   Gra wczytuje ten plik tylko w trybie testowym, na osobnej kopii: bez prawdziwego zapisu, konta i serwera.
   Nowa rzecz w grze = jeden wiersz tutaj: [klucz, nazwa, co ma się wydarzyć, funkcja]. */
(function () {
  const wait = ms => new Promise(q => setTimeout(q, ms)), act = (k, ...a) => ACT[k](...a), up = t => { ui.tab = 'up'; ui.upTab = t || 'sklep'; render(); };
  const see = async (q, ms = 250) => { await wait(ms); const e = document.querySelector(q); if (e) e.scrollIntoView({ block: 'center', behavior: 'smooth' }); return e; };
  const online = async () => { netInit(); for (let i = 0; i < 80 && !(NET.ready && NET.user); i++) await wait(50); };
  // klient, który normalnie przychodzi losowo: losowanie powtarza się po cichu, aż przyjdzie właściwy
  function guest(ok, prep, make) {
    const b = [render, save, sfx, toast], R0 = Math.random; let c = null; render = () => { }; save = () => { }; sfx = () => { }; toast = () => { };
    try { for (let i = 0; i < 4000 && !c; i++) { S.cust = null; S.visit = 2; S.nb = 0; S.boxDay = S.cctvDay = S.napDay = S.day; S.insp = null; S.pawns = S.pawns || []; if (prep) prep(); if (make) S.cust = make(); else nextVisitor(); if (S.cust && ok(S.cust)) c = S.cust; } } finally { [render, save, sfx, toast] = b; }
    if (!c) throw new Error('Klient nie przyszedł'); if (c.kind === 'buy') c.offer = c.item.tag; ui.tab = 'lada'; ui.phase = 'talk'; ui.anim = 'enter'; ui.custom = false; ui.my = false; sfx('door'); save(); render();
  }
  const targ = async () => { S.tut = 9; S.level = Math.max(S.level, 6); S.money = 60000; ui.tab = 'polki'; await online(); for (let i = 0; i < 60 && !(__hnd.on && CLOUD.checkedFor); i++) await wait(150); await __hnd.me(); };
  const nowy = () => { window.__KRO = 1; const k = fresh(); S.kro = { o: {}, s: 0 }; Object.assign(S, { day: 1, tut: 0, level: 1, xp: 0, money: 1500, shelf: [], stats: k.stats, up: k.up, visit: 0, cust: null }); ui.tab = 'lada'; ui.phase = 'open'; __kro.tick(); render(); };
  const sell = f => guest(c => c.kind === 'sell' && f(c), null, () => makeSeller());
  // badanie od razu otwarte; złodziej i oszust tylko tam, gdzie o to chodzi
  const probe = (k, f) => { S.tut = 9; sell(c => !c.pawn && (k === 'ask' || !c.item.stolen) && (!f || f(c))); if (k === 'ask') act('orOpen'); else check(k); };
  const papers = f => { S.tut = 9; window.__docs = 1; sell(c => !c.pawn && !c.item.stolen && c.cur < S.money && f(idOf(c))); ui.ctr = { step: 'id', price: S.cust.cur, pawn: false, sig: [] }; render(); };
  const till = k => { S.tut = 9; window.__docs = 1; guest(c => c.kind === 'buy', null, () => makeBuyer()); S.cust.payWith = k; window.sell(S.cust.cur); };
  // zepsuta rzecz z wybranej kategorii od razu na warsztacie
  const napraw = cat => { S.tut = 9; S.money = 60000; S.wsDay = S.day; S.wsCount = 0; const M = CAT_ITEMS[cat], it = genItem({ model: M[Math.floor(M.length * .3)], real: true }); it.uid = 'naprawa' + cat; it.cond = 42; it.fake = it.stolen = false; it.flaw = { n: 'Ukryta wada', mult: .7 }; it.paid = Math.max(1, Math.round(marketVal(it) * .6)); it.tag = marketVal(it); it.days = 0; S.shelf.unshift(it); save(); act('tab', 'polki'); act('wsStart', it.uid); };
  // półki z różnym towarem: za drogie, zakurzone, podróbka, coś na wystawie
  const regal = () => { S.tut = 9; S.money = 60000; if (S.shelf.length < 7) throw new Error('Za mało towaru'); S.shelf.forEach((it, i) => { it.fake = it.stolen = false; it.days = [0, 1, 3, 8, 2, 12, 4][i % 7]; it.tag = Math.max(1, Math.round(marketVal(it) * [1.05, 1.2, 1.6, 1, 1.1, 1.3, .9][i % 7])); it.paid = Math.max(1, Math.round(marketVal(it) * [.6, .5, .7, 1.2, .4, .8, .6][i % 7])); }); S.shelf[6].fake = true; S.wys = S.shelf[1].uid; save(); };
  // kolekcja w połowie drogi: różne gabloty, kilka świeżych rzeczy pod płótnem
  const zbior = () => { S.tut = 9; S.level = Math.max(S.level, 8); S.seen = Object.assign({}, S.seen); S.catDone = {}; S.kol = { rec: {}, nw: {}, hunt: null, hn: 0 }; const P = { phones: .55, consoles: .3, watches: .56, cameras: .2, toys: .8, coins: .4, jewelry: .12, tools: .27 }; Object.keys(P).forEach(c => CAT_ITEMS[c].slice().sort((a, b) => a.rar - b.rar || a.base - b.base).forEach((m, i, a) => { if (i / a.length > P[c]) return; const k = c + ':' + m.model; S.seen[k] = 1; S.kol.rec[k] = { d: 1 + i % 11, n: 1 + i % 3, p: Math.round(m.base * .5), s: Math.round(m.base * 1.1) }; if (c === 'watches' && i > a.length * P[c] - 4) S.kol.nw[k] = 1; })); S.kol.hunt = 'cameras:' + CAT_ITEMS.cameras.filter(m => !S.seen['cameras:' + m.model])[0].model; save(); };
  // laptop pełen danych: tydzień operacji, faktury, opinie, stali klienci i sprzedaż w internecie
  const laptop = () => {
    S.tut = 9; bInit(); const D = S.day, T = [['Sprzedaż: Rower górski', 1450], ['Skup: Zegarek kieszonkowy', -620], ['Sprzedaż: Konsola', 980], ['Czynsz za lokal', -750], ['Hurtownia Biuro-Max', -149], ['Sprzedaż: Gitara', 2300], ['Skup: Aparat', -430]]; S.blog = []; S.fin = { v: 1, from: D - 9, d: {} };
    for (let d = D - 9; d <= D; d++) { const a = 1200 + (d * 7919) % 2600, o = 500 + (d * 104729) % 1700; S.fin.d[d] = { i: { sale: a, other: d % 3 ? 0 : 200 }, o: { buy: o, rent: 150, bills: d % 4 ? 0 : 220 }, l: 0 }; T.slice(d % 3, d % 3 + 3).forEach(([t, x], i) => S.blog.push({ d, h: (9 + i * 3) + ':2' + i, t, a: x })); } S.blog = S.blog.slice(-24);
    invAdd('power', 138, D + 2); invAdd('net', 79, D + 1); invAdd('guard', 190, D + 3); S.bank.inv[0].paid = true; S.bank.inv[0].pd = D - 1; invAdd('tax', 640, D - 1); S.bank.inv[3].late = true; S.bank.rc = 46; S.bank.nr = 3; S.bank.tax.last = (S.stats.profit || 0) - 5300;
    S.loans = [{ id: 'K1', n: 'Kredyt obrotowy', amt: 20000, total: 22400, inst: 2240, left: 6, paid: 8960, late: 0, start: D - 4 }];
    const b = [render, toast]; render = () => { }; toast = () => { }; try { for (let i = 0; i < 40; i++) { const c = makeSeller(); if (!c || !c.item) continue; const mv = marketVal(c.item); c.done = true; c.deal = { k: 'bought', price: mv * (i % 4 ? .6 : .25), mv }; __featA.recordPerson(c); __featA.recordReview(c); } S.shelf.slice(0, 3).forEach((it, i) => { act('wbList', it.uid + ':1'); S.web.list[i].views = 20 + i * 17; }); S.web.msgs.unshift({ id: 1, uid: S.shelf[0].uid, b: 'retro_maniak', k: 'offer', v: 500, t: 'Biorę za {v} z wysyłką, pasuje?' }); S.web.orders.unshift({ id: 2, it: JSON.parse(JSON.stringify(S.shelf[3])), price: 640, buyer: 'ania.k', st: 'pack', day: D }); } finally { [render, toast] = b; } S.cust = null; ui.phase = 'open'; S.dayLog.profit = 1240; save(); render();
  };
  const loop = (f, ok) => { const b = [render, save, sfx, toast]; render = () => { }; save = () => { }; sfx = () => { }; toast = () => { }; let r = false; try { for (let i = 0; i < 4000 && !r; i++) { f(); r = ok(); } } finally { [render, save, sfx, toast] = b; } if (!r) throw new Error('Nie udało się wywołać tej sceny'); render(); };
  const staff = id => () => { const n = __work.CASE[id].length, k = Math.floor(Math.random() * n); if (!__work.call(id, k) && !__work.call(id, (k + 1) % n)) throw new Error('Brak sprawy dla tej osoby'); render(); };
  const heist = k => async () => { if (!__nap.begin()) throw new Error('Brak towaru na półkach'); await wait(1000); act('nqGo'); await wait(1800); if (k === 'esc') { __nap.g.b = 60; __nap.g.n = 60; await wait(1200); __nap.g.b = 99; await wait(900); if (__nap.g && !__nap.g.over) __nap.finish('esc'); } else __nap.finish(k); };
  // wspólny lombard na niby: trzy osoby, klienci przed drzwiami
  const crew = async () => { await online(); S.tut = 9; S.pday = S.day; S.cust = null; S.shiftDone = false; S.dvis = 3; S.door = []; NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy drzwiach', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'targuje się', visit: 4, max: 7, color: 1 }] }; ui.tab = 'lada'; ui.phase = 'open'; ui.anim = 'enter'; render(); };
  const queue = async () => { await crew(); for (let i = 0; i < 3; i++) { doorAdd(true); await wait(700); } };
  const news = (k, n) => async () => { await crew(); await wait(500); __dvz.recv({ u: 't-1', k, n }); };
  const street = async (nick) => { await online(); up(); if (nick) act('sasNick', nick); else act('sasOpen'); };

  const G = [
    ['Warsztat (minigry)', [
      ['naprawa-phones', 'Naprawa: smartfon', 'Wymiana szybki.', () => { napraw('phones'); }],
      ['naprawa-consoles', 'Naprawa: konsola', 'Test pada.', () => { napraw('consoles'); }],
      ['naprawa-laptops', 'Naprawa: laptop', 'Podłączanie taśm.', () => { napraw('laptops'); }],
      ['naprawa-cameras', 'Naprawa: aparat', 'Ostrość.', () => { napraw('cameras'); }],
      ['naprawa-hifi', 'Naprawa: sprzęt grający', 'Korektor.', () => { napraw('hifi'); }],
      ['naprawa-home', 'Naprawa: AGD', 'Przeciek.', () => { napraw('home'); }],
      ['naprawa-acc', 'Naprawa: akcesoria', 'Splątane kable.', () => { napraw('acc'); }],
      ['naprawa-bikes', 'Naprawa: rower', 'Łatanie i pompowanie.', () => { napraw('bikes'); }],
      ['naprawa-tools', 'Naprawa: narzędzia', 'Szlifierka.', () => { napraw('tools'); }],
      ['naprawa-sport', 'Naprawa: sport', 'Zszywanie piłki.', () => { napraw('sport'); }],
      ['naprawa-watches', 'Naprawa: zegarek', 'Koła zębate.', () => { napraw('watches'); }],
      ['naprawa-jewelry', 'Naprawa: biżuteria', 'Kamienie.', () => { napraw('jewelry'); }],
      ['naprawa-goldsilver', 'Naprawa: złoto', 'Odlewanie.', () => { napraw('goldsilver'); }],
      ['naprawa-coins', 'Naprawa: moneta', 'Prasa.', () => { napraw('coins'); }],
      ['naprawa-instruments', 'Naprawa: instrument', 'Melodia.', () => { napraw('instruments'); }],
      ['naprawa-luxury', 'Naprawa: luksus', 'Barwienie skóry.', () => { napraw('luxury'); }],
      ['naprawa-moto', 'Naprawa: motoryzacja', 'Hamownia.', () => { napraw('moto'); }],
      ['naprawa-porcelain', 'Naprawa: porcelana', 'Sklejanie złotem.', () => { napraw('porcelain'); }],
      ['naprawa-figurines', 'Naprawa: figurka', 'Malowanie.', () => { napraw('figurines'); }],
      ['naprawa-cards', 'Naprawa: karta', 'Prasa na gorąco.', () => { napraw('cards'); }],
      ['naprawa-antiques', 'Naprawa: antyk', 'Renowacja.', () => { napraw('antiques'); }],
      ['naprawa-paintings', 'Naprawa: obraz', 'Składanie płótna.', () => { napraw('paintings'); }],
      ['naprawa-oddities', 'Naprawa: osobliwość', 'Klątwa.', () => { napraw('oddities'); }],
      ['naprawa-toys', 'Naprawa: zabawka', 'Łapanie części.', () => { napraw('toys'); }],
      ['naprawa-vintage', 'Naprawa: vintage', 'Maszyna do pisania.', () => { napraw('vintage'); }],
      ['naprawa-zlom', 'Naprawa: złom', 'Wyklepywanie.', () => { napraw('zlom'); }],
    ]],
    ['Nowości', [
      ['polki', 'Półki', 'Regał z towarem, wystawa, filtry i ceny naraz.', () => { regal(); act('tab', 'polki'); }],
      ['polki-karta', 'Półki: karta rzeczy', 'Strzałki między rzeczami i stawianie na wystawie.', () => { regal(); act('tab', 'polki'); act('sheet', S.shelf[1].uid); }],
      ['polki-pusto', 'Półki: pusto', 'Tak widzi to ktoś, kto dopiero zaczyna.', () => { S.tut = 9; S.shelf = []; S.wys = null; save(); act('tab', 'polki'); }],
      ['kolekcja', 'Katalog kolekcji', 'Sala z gablotami, nagrody do odebrania i polowanie.', () => { zbior(); act('kolOpen'); }],
      ['kolekcja-gablota', 'Kolekcja: gablota', 'Zdejmij czerwone płótna i odbierz medal.', () => { zbior(); act('kolOpen', 'watches'); }],
      ['kolekcja-karta', 'Kolekcja: karta modelu', 'Rzadka karta, która się mieni. Przeciągaj palcem.', () => { zbior(); act('kolOpen', 'watches'); const m = CAT_ITEMS.watches.find(x => x.rar >= 4); S.seen['watches:' + m.model] = 1; act('kolOne', 'watches:' + m.model); }],
      ['kolekcja-nowy', 'Kolekcja: nowy model', 'Dymek po zakupie czegoś, czego jeszcze nie było.', () => { zbior(); const m = CAT_ITEMS.cameras[7]; delete S.seen['cameras:' + m.model]; logSeen({ cat: 'cameras', model: m.model, brand: m.brand, paid: 120, uid: 'kx' }); render(); }],
      ['kolekcja-komplet', 'Kolekcja: komplet', 'Ostatni brakujący model i puchar.', () => { zbior(); CAT_ITEMS.toys.forEach(m => { S.seen['toys:' + m.model] = 1; }); const m = CAT_ITEMS.toys[2]; delete S.seen['toys:' + m.model]; S.catDone = {}; logSeen({ cat: 'toys', model: m.model, brand: m.brand, paid: 40, uid: 'ky' }); render(); }],
      ['kolekcja-polowanie', 'Kolekcja: polowanie', 'Klient przynosi model, na który polujesz.', () => { zbior(); const m = CAT_ITEMS.phones.find(x => x.rar <= 2 && !S.seen['phones:' + x.model] && !S.shelf.some(y => y.model === x.model)); S.kol.hunt = 'phones:' + m.model; guest(c => c.klh, null, () => { S.kol.hn = 1e4; return makeSeller(); }); }],
      ['laptop-dane', 'Laptop z danymi', 'Nowy pulpit i wszystkie programy: faktury, przelewy, opinie, klienci. Dane są zmyślone.', () => { laptop(); act('lapOpen'); }],
      ['laptop-bank', 'Laptop: bank', 'Karta, wykres tygodnia, operacje i kredyty.', () => { laptop(); ui.lapBooted = 1; act('lapOpen'); setTimeout(() => act('lapApp', 'bank'), 900); }],
      ['laptop-faktury', 'Laptop: faktury', 'Zapłać jedną albo wszystkie naraz.', () => { laptop(); ui.lapBooted = 1; act('lapOpen'); setTimeout(() => act('lapApp', 'inv'), 900); }],
      ['laptop-hurt', 'Laptop: hurtownia', 'Kup coś i zobacz dostawę.', () => { laptop(); ui.lapBooted = 1; act('lapOpen'); setTimeout(() => act('lapApp', 'shop'), 900); }],
      ['dowod-ok', 'Dowód i umowa', 'Sprawdź dowód, podpisz, przybij pieczątkę i wypłać.', () => papers(d => !d.prob)],
      ['dowod-zly', 'Dowód z haczykiem', 'Nieletni, nieważny albo cudzy dowód. Znajdź, co jest nie tak.', () => papers(d => d.prob)],
      ['dowod-twarz', 'Cudzy dowód', 'Zdjęcie i nazwisko nie pasują do klienta.', () => papers(d => d.prob === 'name')],
      ['pieczatka', 'Sama pieczątka', 'Sześć wzorów, dwa nowe: lakowa i gwiazda.', () => { papers(d => !d.prob); Object.assign(ui.ctr, { step: 'sign', wst: 1, sig: SIGN.get() }); render(); }],
      ['terminal', 'Terminal: karta', 'Kwota, karta, PIN i paragon.', () => till('card')],
      ['blik', 'Terminal: BLIK', 'Przepisujesz kod z telefonu klienta.', () => { till('card'); act('term2Pay', 'card'); ui.term.blik = '482913'; ui.term.say = 'A mogę BLIKiem? Zaraz podam kod.'; render(); }],
      ['gotowka', 'Kasa: gotówka', 'Liczenie banknotów, reszta i paragon.', () => till('cash')],
      ['bad-web', 'Badanie: ile to warte', 'Przesuwasz oferty: w prawo liczy się, w lewo odpada.', () => probe('web')],
      ['bad-cond', 'Badanie: usterki', 'Trzy lampy i ukryta wada do znalezienia.', () => probe('cond', c => c.item.flaw)],
      ['bad-perla', 'Badanie: perełka', 'Rentgen pokazuje coś, co podnosi cenę.', () => probe('cond', c => c.item.gem)],
      ['bad-auth', 'Badanie: podróbka', 'Trzy próby, dwie lub trzy z nich nie pasują.', () => probe('auth', c => c.item.fake)],
      ['bad-auth-ok', 'Badanie: oryginał', 'To samo badanie, ale rzecz jest prawdziwa.', () => probe('auth', c => !c.item.fake)],
      ['bad-metal', 'Badanie: złoto z magnesem', 'Podrobiona biżuteria albo moneta.', () => probe('auth', c => c.item.fake && /jewel|gold|coin/.test(c.item.cat))],
      ['bad-dzwiek', 'Badanie: stukanie', 'Podrobiona porcelana, antyk albo instrument.', () => probe('auth', c => c.item.fake && /porcel|instru|antiq|figur|vintage/.test(c.item.cat))],
      ['rozmowa-zl', 'Rozmowa ze złodziejem', 'Złap go na dwóch kłamstwach i zdąż z alarmem.', () => probe('ask', c => c.item.stolen)],
      ['rozmowa-ok', 'Rozmowa z uczciwym', 'Zestresowany, ale mówi prawdę.', () => probe('ask', c => !c.item.stolen)],
      ['napad', 'Napad na lombard', 'Cała minigra od początku: alarm, chowanie towaru i rozmowa.', () => { __nap.begin(); }],
      ['napad-pol', 'Napad: policja zdążyła', 'Od razu zakończenie z zatrzymaniem i nagrodą.', heist('pol')],
      ['napad-put', 'Napad: złodziej odpuścił', 'Od razu zakończenie po udanej rozmowie.', heist('put')],
      ['napad-esc', 'Napad: złodziej uciekł', 'Od razu zakończenie z ucieczką i stratą.', heist('esc')],
      ['prac-seller', 'Sprawa: sprzedawca', 'Losowa sprawa tej osoby. „Od nowa” może pokazać inną.', staff('seller')],
      ['prac-buyer', 'Sprawa: skupowiec', 'Okazja z giełdy albo zepsuty bus.', staff('buyer')],
      ['prac-appr', 'Sprawa: rzeczoznawca', 'Czyszczenie rzeczy albo kurs.', staff('appr')],
      ['prac-acc', 'Sprawa: księgowa', 'Nadpłata w podatkach albo praca z domu.', staff('acc')],
      ['prac-clean', 'Sprawa: sprzątaczka', 'Znalezisko za regałem albo legowisko dla kota.', staff('clean')],
      ['prac-social', 'Sprawa: social media', 'Film z kotem albo wizyta youtubera.', staff('social')],
      ['prac-awans', 'Pięć serc i awans', 'Ktoś ma już 4 serca. Każda miła odpowiedź daje awans.', () => { STAFF.forEach(s => { S.up['m_' + s.id] = 4; S.up['s_' + s.id] = 1; }); staff('clean')(); }]
    ]],
    ['Handel z graczami', [
      ['handel', 'Handel: oferty graczy', 'Lista ofert. Możesz kupić, zaproponować wymianę i wystawić swoje.', async () => { await targ(); act('hndOpen'); }],
      ['handel-waga', 'Handel: wymiana na wadze', 'Wybierz rzecz i przesuń dopłatę, waga się przechyli.', async () => { await targ(); act('hndOpen'); await wait(900); act('hndIt', __hnd.X.list[1].id); act('hndBid'); await wait(500); const it = S.shelf.find(q => !q.fake && !q.stolen); act('hndPick', it.uid); }],
      ['handel-propozycja', 'Handel: ktoś proponuje wymianę', 'Baner na ladzie, dwie propozycje do przyjęcia albo odrzucenia.', async () => { await targ(); const it = S.shelf[0]; __TR().g.push(it.uid); __TR().o = [{ id: 900, item: it, price: Math.round(marketVal(it)), ends: new Date(Date.now() + 2e8).toISOString(), bids: [] }]; __trBid(1, 350); __trBid(0, 900); await __hnd.me(); ui.tab = 'lada'; render(); }],
      ['handel-ceny', 'Handel: historia cen', 'Wykres sprzedaży tej rzeczy. Stuknij punkt, żeby zobaczyć cenę i stan.', async () => { await targ(); act('hndOpen'); await wait(900); act('hndIt', __hnd.X.list[0].id); await see('.hnh2', 500); }],
      ['handel-sprzedane', 'Handel: ktoś kupił', 'Ekran dobitego targu z pieniędzmi.', async () => { await targ(); __hnd.party({ k: 'sold', it: null, was: S.shelf[0], nick: 'Kasia', m: 1425, cash: 0, price: 1500 }); }]
    ]],
    ['Pulpit i powiadomienia', [
      ['pulpit', 'Dodaj do pulpitu', 'Ikona spada na telefon, pod spodem przycisk instalacji.', () => { __pow.P.fake = 1; __pow.open('inst'); }],
      ['pulpit-kroki', 'Dodaj do pulpitu: instrukcja', 'Kroki dla telefonu, który nie ma przycisku instalacji.', () => __pow.open('inst')],
      ['pulpit-pasek', 'Pasek „Dodaj grę do pulpitu”', 'Złoty pasek u góry gry.', () => { INST.show = true; render(); }],
      ['powiadomienia', 'Powiadomienia: włączanie', 'Dzwonek i przykładowe wiadomości. Tu nic nie wysyła, to tylko podgląd.', async () => { await online(); __pow.open('bell'); }],
      ['powiadomienia-tak', 'Powiadomienia: włączone', 'Przełączniki handlu i ekipy.', async () => { await online(); __pow.P.on = true; __pow.open('bell'); }]
    ]],
    ['Pierwsze dni gracza', [
      ['haslo', 'Nowe hasło z maila', 'To widzi gracz po kliknięciu linku ze zmianą hasła.', async () => { await online(); __has.demo('form'); }],
      ['haslo-stary', 'Nieważny link z maila', 'Link użyty drugi raz albo po terminie. Od razu wyśle nowy.', async () => { await online(); __has.demo('bad'); }],
      ['start-gracza', 'Pierwszy dzień', 'Kroki z nagrodami i kłódki na zakładkach.', () => nowy()],
      ['start-klodka', 'Zamknięta zakładka', 'Co widzi nowy gracz, gdy stuknie Rozwój.', () => { nowy(); act('kroNo', 'up'); }],
      ...[['polki', 'półki'], ['up', 'rozwój'], ['lap', 'laptop'], ['dom', 'wystrój i ulica']].map(q => ['start-' + q[0], 'Odblokowanie: ' + q[1], 'Kłódka spada i pokazuje się nowość.', () => { nowy(); setTimeout(() => __kro.show(q[0]), 400); }]),
      ['start-koniec', 'Wszystkie kroki zrobione', 'Puchar i premia 500 zł.', () => { nowy(); setTimeout(() => __kro.show('kon'), 400); }]
    ]],
    ['Ulica i znajomi', [
      ['ulica', 'Ulica lombardów', 'Śnieg, auta, medale. Gracze są tu zmyśleni.', () => street()],
      ['wizyta', 'Wizyta u gracza', 'Drzwi, właściciel, kot, neon, półki i serce.', () => street('Kasia')],
      ['zamkniete', 'Zamknięty lombard', 'Gracz, który nie wpuszcza gości.', () => street('Bolo')],
      ['zdjecie', 'Zdjęcie i film', 'Wizjer, trzy style zdjęcia i nagrywanie filmu.', async () => { await online(); act('fotOpen'); }],
      ['wyjazd-mapa', 'Wyjazd: mapa', 'Wybór miejsca i licznik wyjazdów.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.open(); }],
      ['wyjazd-droga', 'Wyjazd: droga', 'Jazda busem: dziury, auta i monety.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.go('gielda'); }],
      ['wyjazd-gielda', 'Wyjazd: giełda', 'Zakupy na czas i targowanie.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.place('gielda'); }],
      ['wyjazd-bus', 'Wyjazd: rozładunek busa', 'Półki pełne, a w busie czekają dwie rzeczy.', () => { S.tut = 9; while (S.shelf.length < slots()) { const it = genItem({ real: true }); it.paid = 50; it.tag = marketVal(it); it.days = 1; S.shelf.push(it); } S.bus = [0, 1].map(() => { const it = genItem({ real: true }); it.paid = 80; it.tag = marketVal(it); return it; }); S.shelf.pop(); save(); act('wyjOpen'); setTimeout(() => { const b = document.querySelector('[data-jz=roz]'); if (b) b.click(); }, 300); }],
      ['wyjazd-garaz', 'Wyjazd: garaż', 'Latarka, potem licytacja.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.place('garaz'); }],
      ['wyjazd-dziadek', 'Wyjazd: dom po dziadku', 'Ciepło i zimno, 3 skarby.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.place('dziadek'); }],
      ['wyjazd-niemcy', 'Wyjazd: wystawka', 'Układanie rzeczy w busie.', () => { S.tut = 9; S.money = 60000; S.trp = null; save(); __wyj.place('niemcy'); }],
      ['odkryj-wyjazdy', 'Odkryj: wyjazdy', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'wyjazdy'); }],
      ['odkryj-ekipa', 'Odkryj: ekipa', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'ekipa'); }],
      ['odkryj-ulica', 'Odkryj: ulica', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'ulica'); }],
      ['odkryj-kolekcja', 'Odkryj: kolekcja', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'kolekcja'); }],
      ['odkryj-warsztat', 'Odkryj: warsztat', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'warsztat'); }],
      ['odkryj-avatar', 'Odkryj: avatary', 'Ekran w stylu VIP-a.', async () => { await online(); S.level = Math.max(8, S.level); ui.tab = 'up'; ui.upTab = 'sklep'; act('infoOpen', 'avatar'); }],
      ['ramki', 'Ramki i kolorowe nicki', 'Przymierzanie ramek z VIP-em.', async () => { await online(); act('awOpen'); setTimeout(() => act('awTab', 'f'), 700); }, 'vip=1'],
      ['ban', 'Zablokowane konto', 'Blokada na 3 dni z powodem i odliczaniem.', async () => { await online(); banSync({ reason: 'Oszukiwanie w grze: dopisywanie pieniędzy', until: new Date(Date.now() + 2.6e8).toISOString() }); }],
      ['ban-stale', 'Blokada na stałe', 'Bez terminu i bez podanego powodu.', async () => { await online(); banSync({ reason: '', until: null }); }],
      ['ban-koniec', 'Koniec blokady', 'Po 5 sekundach blokada znika i lombard się otwiera.', async () => { await online(); banSync({ reason: 'Wyzwiska na czacie', until: new Date(Date.now() + 5000).toISOString() }); setTimeout(() => banSync(null, true), 5400); }],
      ['awatar', 'Avatar', 'Wybór postaci, zdjęcia albo litery.', async () => { await online(); act('awOpen'); }],
      ['awatar-gif', 'Avatar jako GIF', 'Zakładka zdjęć z VIP-em. Wybierz GIF z telefonu.', async () => { await online(); act('awOpen'); setTimeout(() => act('awTab', 'p'), 700); }, 'vip=1'],
      ['awatar-ranking', 'Avatary w rankingu', 'Twarze graczy przy nickach.', async () => { await online(); ui.upTab = 'postepy'; act('tab', 'up'); act('rkTab', 'week'); setTimeout(() => { const e = document.querySelector('.rankbox'); if (e) e.scrollIntoView({ block: 'center' }); }, 900); }],
      ['ekipa-okno', 'Ekipa: klienci za oknem', 'Klienci podchodzą, wybierasz jednego i wpuszczasz.', queue],
      ['ekipa-kolejka', 'Ekipa: kolejka pełna spóźnionych', 'Ty trzymasz klienta, a kolega bierze następnego. Wynik pokaże się na górze.', () => { queue(); setTimeout(() => { const n = Date.now(), c = (S.door || [])[0]; if (!c) return; const st = sharedOf(S); st.door = [0, 1, 2, 3, 4, 5].map(i => Object.assign(clone(c), { id: 'old' + i, at: n - 90000, exp: n - 15000 })); const nw = Object.assign(clone(c), { id: 'nowy', at: n, exp: n + 60000 }), A = Object.assign({}, st, { door: st.door.concat([nw]) }), a = applyOp(st, diffShared(st, A)), b = a && applyOp(a, diffShared(A, Object.assign({}, A, { door: st.door }))); toast(b ? 'Kolega może obsłużyć nowego klienta' : 'Błąd: nowy klient przepadł', b ? 'good' : 'bad'); }, 700); }],
      ['ekipa-zadyma', 'Ekipa: przejście do Zadymy i powrót', 'Wspólnik gra w Zadymę. Stuknij „Dołącz”, a potem „Wracam do lombardu”.', async () => { await queue(); NET.pres['t-1'][0].status = 'gra w Zadymę'; render(); }],
      ['ekipa-zabrany', 'Ekipa: ktoś bierze klienta', 'Pieczątka z avatarem i klient wchodzi do kogoś z ekipy.', async () => { await queue(); await wait(1600); const d = S.door.shift(); S.doorTook = { [d.id]: { by: 't-1', t: Date.now(), n: d.c.name, k: 'sell', sd: d.c.seed, ty: d.c.type } }; render(); }],
      ['ekipa-dzien', 'Ekipa: nowy dzień', 'Poranek i karta wydarzenia u każdego z ekipy.', async () => { await queue(); await wait(900); S.day++; S.event = { ic: 'sparkle', t: 'Festyn na osiedlu', d: 'Ludzie mają gotówkę i dobry humor. Dziś przyjdzie więcej osób.' }; doorShiftSync(); }],
      ['ekipa-wlamanie', 'Ekipa: włamanie u wspólnika', 'Karta z rysunkiem i avatarem osoby, która zgłasza.', news('burg', 12400)],
      ['ekipa-pasek', 'Ekipa: wydarzenie przy kliencie', 'Gdy obsługujesz klienta, zamiast karty zjeżdża pasek.', async () => { await queue(); await wait(900); act('doorTake', doorList()[0].id); await wait(1200); __dvz.recv({ u: 't-1', k: 'arr', n: 0 }); }],
      ['ekipa-napad', 'Ekipa: napad u wspólnika', 'Dzwonisz po policję, żeby mu pomóc.', async () => { await queue(); await wait(900); __dvz.recv({ u: 't-1', k: 'nap' }); }],
      ['ekipa-napad-ja', 'Ekipa: napad u Ciebie', 'Wspólnik dzwoni po policję, alarm ładuje się szybciej.', async () => { await crew(); if (!__nap.begin()) throw new Error('Brak towaru na półkach'); await wait(1000); act('nqGo'); for (let i = 0; i < 3; i++) { await wait(2400); __dvz.recv({ u: 't-1', k: 'naph', to: 'test' }); } }],
      ['ekipa-cel', 'Ekipa: cel dnia', 'Karta z tarczą i konfetti.', async () => { await crew(); await wait(400); S.tday = { test: 4200, 't-1': 5200 }; teamGoalCheck(); render(); }],
      ['ekipa-koniec', 'Ekipa: koniec zmiany', 'Paragon z podium ekipy.', async () => { await crew(); await wait(400); S.tday = { test: 1900, 't-1': 3100, 't-3': 700 }; S.dvis = visitorsPerDay(); endDay(); }],
      ['ekipa-lombard', 'Ekipa: wspólny lombard', 'Scena z avatarami, witryna, gracze, podium i czat.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'ekipa'; ui.anim = 'enter'; render(); }],
      ['psikus-pom', 'Psikus: pomidor', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'pom' }), 900); }],
      ['psikus-ges', 'Psikus: gęś', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'ges' }), 900); }],
      ['psikus-fik', 'Psikus: fikołek', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'fik' }), 900); }],
      ['psikus-bak', 'Psikus: bąk', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'bak' }), 900); }],
      ['psikus-lod', 'Psikus: lód', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'lod' }), 900); }],
      ['psikus-duch', 'Psikus: duch', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'duch' }), 900); }],
      ['psikus-trz', 'Psikus: trzęsienie', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'trz' }), 900); }],
      ['psikus-braw', 'Psikus: brawa', 'Tak to widzi osoba, której go zrobiono.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __psk.recv({ to: 'test', u: 't-1', k: 'braw' }), 900); }],
      ['zadyma', 'Zadyma: podwórko i wybór zmiany', 'Poczekalnia z piłką. Wszystkie mapy odblokowane.', async () => { await online(); ACT.zadOpen(); }],
      ['zadyma-1', 'Zadyma: Pierwsza zmiana', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(1); }],
      ['zadyma-2', 'Zadyma: Sortownia', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(2); }],
      ['zadyma-3', 'Zadyma: Mroźnia', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(3); }],
      ['zadyma-4', 'Zadyma: Naczepa', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(4); }],
      ['zadyma-5', 'Zadyma: Nocna zmiana', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(5); }],
      ['zadyma-6', 'Zadyma: Totalna zadyma', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(6); }],
      ['zadyma-7', 'Zadyma: Przetrwanie', 'Od razu start z botem.', async () => { await online(); ACT.zadOpen(7); }],
      ['zad-kot', 'Zadyma, zdarzenie: kot', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('kot') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-bomba', 'Zadyma, zdarzenie: bomba', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('bomba') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-kasa', 'Zadyma: Wasza kasa i półki', 'Poczekalnia z kasą 5000 zł i rzeczami z półek. Po starcie wchodzi klient po rzecz z półki.', async () => { await online(); S.money = 5000; S.shelf.forEach(x => { x.paid = Math.min(x.paid || 0, Math.round(marketVal(x) * .6)); }); ACT.zadOpen(); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play' && z.G.wv === 1 && z.G.t > 36) { clearInterval(w); z.G.tut = 0; z.G.t = 36; } }, 300); setTimeout(() => clearInterval(w), 90000); }],
      ['zad-zlodziej', 'Zadyma, zdarzenie: złodziej', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('zlodziej') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-szczury', 'Zadyma, zdarzenie: szczury', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('szczury') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-zalanie', 'Zadyma, zdarzenie: pęknięta rura', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('zalanie') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-kontrola', 'Zadyma, zdarzenie: kontrola', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('kontrola') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-deszcz', 'Zadyma, zdarzenie: deszcz kasy', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('deszcz') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-ges', 'Zadyma, zdarzenie: gęś', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('ges') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-rozmiar', 'Zadyma, zdarzenie: rozmiary', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('rozmiar') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-karuzela', 'Zadyma, zdarzenie: zawrót głowy', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('karuzela') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-pozar', 'Zadyma, zdarzenie: pożar', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('pozar') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-banany', 'Zadyma, zdarzenie: banany', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('banany') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-ciemno', 'Zadyma, zdarzenie: korki', 'Wydarzy się zaraz po starcie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.event('ciemno') }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-szal', 'Zadyma: Szał', 'Pasek od razu pełny, stuknij złoty przycisk.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.zl = 100; z.G.zr = 9; }, 1200); } }, 200); }],
      ['zadyma-klienci', 'Zadyma: rodzaje klientów', 'VIP, skup i podwójne zamówienie naraz.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { const C = (s, x, q, k, k2, sk) => ({ i: 9000 + s, s, q, k, k2, sk, ss: 0, p: 60, P: 60, l: s * 3, st: 1, x, y: 11.4, m: 1 }); z.G.cu = [C(0, 2.5, 1, 1, 99, 99), C(1, 4.5, 2, 99, 99, 2), C(2, 9.5, 3, 0, 4, 99)]; }, 600); } }, 200); }],
      ['zadyma-zasady', 'Zadyma: jak grać', 'Karta z zasadami przy pierwszym wejściu.', async () => { await online(); ACT.zadOpen(); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.V.ready) { clearInterval(w); z.modal('how'); } }, 300); }],
      ['zadyma-koniec', 'Zadyma: paragon', 'Podsumowanie z gwiazdkami i nagrodami.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.win = 1; z.G.hp = 5; z.G.sc = 7420; z.G.sold = 14; z.G.mx = 9; z.G.pas = 5; z.finish(); }, 900); } }, 200); }],
      ['skrzynka-z', 'Skrzynka z Zadymy', 'Trzy uderzenia i rzadka rzecz trafia na półkę.', () => { S.tut = 9; S.shelf = S.shelf.slice(0, 5); S.skr = [{ id: 'a1', r: 3, m: 9 }, { id: 'a2', r: 2, m: 8 }]; ui.tab = 'lada'; render(); act('skrOpen'); }],
      ['skrzynka-baner', 'Skrzynka: baner na ladzie', 'Skrzynki czekają nad przyciskiem klienta.', () => { S.tut = 9; S.skr = [{ id: 'a1', r: 3, m: 9 }]; ui.tab = 'lada'; render(); }],
      ['zadyma-szafa', 'Zadyma: szafa', 'Czapki, stroje i ślady za żetony. VIP odblokowany.', async () => { await online(); ACT.zadOpen(); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.V.ready && z.me) { clearInterval(w); z.wr().z = 900; z.closet(); } }, 300); }],
      ['zadyma-8', 'Zadyma: Targ staroci', 'Nowa mapa z okazją dnia.', async () => { await online(); ACT.zadOpen(8); }],
      ['zadyma-9', 'Zadyma: Pociąg z towarem', 'Nowa mapa: hamowanie i tunele.', async () => { await online(); ACT.zadOpen(9); }],
      ['zadyma-boss1', 'Zadyma, boss: Król Gęsi', 'Od razu walka z bossem.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.wv = 3; z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-boss2', 'Zadyma, boss: Odkurzacz 3000', 'Od razu walka z bossem.', async () => { await online(); ACT.zadOpen(2); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.wv = 3; z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-boss4', 'Zadyma, boss: Krasnal Gigant', 'Od razu walka z bossem.', async () => { await online(); ACT.zadOpen(8); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.wv = 3; z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-boss5', 'Zadyma, boss: Żelazny Ekspres', 'Od razu walka z bossem.', async () => { await online(); ACT.zadOpen(9); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.wv = 3; z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-boss3', 'Zadyma, boss: Wielki Zenek', 'Od razu walka z bossem.', async () => { await online(); ACT.zadOpen(4); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.wv = 3; z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-ulepszenia', 'Zadyma: wybór ulepszeń', 'Trzy karty do głosowania po fali.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.G.t = 0; z.endPh() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zadyma-moc', 'Zadyma: supermoce', 'Wszystkie cztery paczki z mocami obok Ciebie.', async () => { await online(); ACT.zadOpen(1); const w = setInterval(() => { const z = window.__zad; if (z && z.on && z.G && z.G.ph === 'play') { clearInterval(w); setTimeout(() => { z.moce() }, 1200); } }, 200); setTimeout(() => clearInterval(w), 30000); }],
      ['zad-zaproszenie', 'Zadyma: zaproszenie od kolegi', 'To widzi reszta ekipy, gdy ktoś otworzy Zadymę.', async () => { await online(); NET.base = clone(S); NET.snap = clone(S); NET.on = true; NET.shop = { id: 's1', name: 'Pod Złotym Zegarem', code: 'KRZ7X2', owner: 'test' }; NET.members = await rpc('shop_members_list', {}); NET.log = await rpc('get_log', {}); NET.pres = { test: [{ nick: 'Testowy', status: 'przy ladzie', visit: 2, max: 7, color: 0 }], 't-1': [{ nick: 'MarekPL', status: 'naprawia zegarek', visit: 4, max: 7, color: 1 }] }; S.contrib = { test: { profit: 4200, earned: 9100, sell: 12, buy: 9 }, 't-1': { profit: 6100, earned: 12000, sell: 17, buy: 11 }, 't-3': { profit: 900, earned: 1500, sell: 3, buy: 4 } }; ui.tab = 'lada'; render(); setTimeout(() => __zadIn({ u: 't-1' }), 900); }],
      ['ekipa-konto', 'Ekipa: zalogowany bez lombardu', 'Karta gracza, Twoje lombardy, kod i szyld, który zmienia się przy pisaniu.', async () => { await online(); NET.shops = [{ id: 's1', name: 'Pod Złotym Zegarem', members: 3, day: 12, money: 60000 }, { id: 's7', name: 'U Zenka', members: 2, day: 4, money: 2300 }]; ui.tab = 'ekipa'; ui.anim = 'enter'; render(); }],
      ['zapros', 'Zaproś znajomego', 'Drukarka biletów, samolot i ścieżka znajomych.', async () => { await online(); up(); act('invOpen'); }],
      ['bilet', 'Wejście z zaproszenia', 'To widzi nowa osoba, która kliknie Twój link.', () => { }, 'ref=K7PQ4M']
    ]],
    ['Wygląd i VIP', [
      ['studio', 'Studio wystroju', 'Własny napis na neonie, ściany, światła i kot.', () => { up(); act('decoOpen'); }],
      ['vip', 'Zakup VIP-a', 'Okno VIP-a i zakup przez ticket. Nic się nie wysyła.', async () => { await online(); act('vipOpen'); }],
      ['vip-on', 'VIP włączony', 'Złoty wystrój, prezent dnia i przywileje.', async () => { await online(); up(); act('vipOpen'); }, 'vip=1'],
      ['otwarcie', 'Pierwsze wejście do gry', 'Neon, metki z radami i podnoszona roleta.', () => { }, 'nowy=1']
    ]],
    ['Klienci', [
      ['sprzedaje', 'Klient sprzedaje', 'Badanie, targowanie, umowa i płatność.', () => sell(c => !c.pawn && !c.item.fake && !c.item.stolen)],
      ['podrobka', 'Klient z podróbką', 'Sprawdź, czy badanie ją wykryje.', () => sell(c => c.item.fake)],
      ['kradzione', 'Klient z kradzionym', 'Towar jest kradziony.', () => sell(c => c.item.stolen)],
      ['skarb', 'Skarb przy ladzie', 'Rzadki przedmiot za ułamek ceny.', () => guest(c => c.treasure || c.item.rar >= 3, null, () => makeSeller({ treasure: true }))],
      ['kupuje', 'Klient kupuje', 'Sprzedaż z półki, terminal albo gotówka.', () => guest(c => c.kind === 'buy', null, () => makeBuyer())],
      ['zastaw', 'Klient zastawia', 'Pożyczka pod zastaw i umowa.', () => guest(c => c.pawn, () => { S.pawns = []; }, () => makePawnSeller())],
      ['wykup', 'Wykup zastawu', 'Klient oddaje pieniądze i odbiera rzecz.', () => guest(c => c.kind === 'redeem', () => { const it = S.shelf[0]; S.pawns = [{ item: JSON.parse(JSON.stringify(it)), loan: 400, repay: 500, since: S.day - 5, due: S.day, days: 5, type: 'regular', seed: 4242, name: newName(4242) }]; })],
      ['pudlo', 'Pudło w ciemno', 'Kupujesz karton i odkrywasz karty.', () => guest(c => c.kind === 'box', () => { S.boxDay = null; })],
      ['zlecenie', 'Zlecenie specjalne', 'Ktoś przychodzi z zadaniem i nagrodą.', () => guest(c => c.kind === 'quest')]
    ]],
    ['Policja i kłopoty', [
      ['kontrola', 'Kontrola policji', 'Policjant sprawdza towar na półkach.', () => guest(c => c.kind === 'insp', () => { S.insp = { t: 'police', at: 1 }; })],
      ['skarbowka', 'Kontrola skarbówki', 'Inspektor prosi o paragony.', () => guest(c => c.kind === 'insp', () => { S.insp = { t: 'tax', at: 1 }; })],
      ['nagranie', 'Policja prosi o nagranie', 'Szukasz sprawcy na kamerach w laptopie.', () => guest(c => c.kind === 'cctv', () => { S.cctvDay = -9; })],
      ['haracz', 'Haracz i pojedynek nerwów', 'Pan od „ochrony”. Odmów i patrz mu w oczy.', () => guest(c => c.kind === 'thug', () => { S.thug = null; })],
      ['wlamanie', 'Włamanie w nocy', 'Lista strat i okazanie podejrzanych.', () => { S.up.guard = 1; loop(() => { S.biDay = -9; __featC.burglary(); }, () => !!S.burg); }],
      ['konkurencja', 'Konkurencja naprzeciwko', 'Otwiera się lombard „Złoty Róg”.', () => { S.day = 20; loop(() => { S.rival = null; ui.eventCard = null; __featD.rivalDaily(); }, () => !!ui.eventCard); }]
    ]],
    ['Dzień i nagrody', [
      ['poranek', 'Nowy dzień', 'Słońce, kartka z kalendarza i tabliczka.', () => { startDay(); }],
      ['koniec', 'Koniec dnia', 'Roleta, raport i podsumowanie.', () => { Object.assign(S.dayLog, { buy: 3, sell: 4, spent: 1800, earned: 4200, profit: 1500 }); S.visit = visitorsPerDay(); endDay(); }],
      ['awans', 'Awans na poziom', 'Medal, konfetti i fontanny monet.', () => { up(); ui.levelUp = { l: 9, nu: ['Monety'] }; render(); }],
      ['ulepszenie', 'Kupione ulepszenie', 'Karta z promieniami wlatuje na miejsce.', async () => { S.up.loupe = 0; up(); await see('[data-a=up][data-v=loupe]', 700); await wait(900); act('up', 'loupe'); }],
      ['gotowe', 'Zlecenie wykonane', 'Pieczątka, nagroda i monety.', () => { ui.questDone = { id: QUESTS[0].id }; render(); }],
      ['odznaka', 'Nowa odznaka', 'Medal spada z góry ekranu.', () => { toast('🏆 Odznaka: Test medalu', 'gold'); }],
      ['zdarzenie', 'Zdarzenie dnia', 'Losowe, np. moda albo zalanie. „Od nowa” losuje inne.', () => { const L = EV2.filter(e => e.ok()), e = L[Math.floor(Math.random() * L.length)]; S.event = Object.assign({ id: e.id }, e.run()); ui.eventCard = S.event; render(); }]
    ]],
    ['Licytacje i laptop', [
      ['licytacja', 'Licytacja rzadkiej rzeczy', 'Ty i dwóch rywali, kto da więcej.', () => { S.auction = { day: S.day }; act('auOpen'); }],
      ['moja-licytacja', 'Własna licytacja', 'Wystawiasz towar z półek pod młotek.', () => { S.laDay = -99; ui.tab = 'polki'; render(); act('laOpen'); }],
      ['wyzwanie', 'Wyzwanie dnia', 'Sześciu klientów i jedno podejście.', () => { act('dailyStart'); }],
      ['laptop', 'Laptop firmowy', 'Bank, giełda, kamery, sklep i drukarka.', () => { act('lapOpen'); }]
    ]],
    ['Wiadomości od Ciebie', [
      ['ogloszenie', 'Ogłoszenie', 'Kręcąca się gazeta z wydarzeniem.', async () => { window.__MOCK_ANN__ = { active: true, text: 'Weekend podwójnego XP! Awansuj dwa razy szybciej. [[x2,t' + Math.round(Date.now() / 6e4 + 2880).toString(36) + ']]' }; await loadAnnouncement(); await wait(200); act('nwAnn'); }],
      ['ankieta', 'Ankieta', 'Karty do głosowania i urna.', async () => { await online(); __px.ok = true; __px.poll = { id: 1, question: 'Co dodać w następnej kolejności?', options: ['Handel między graczami', 'Seria dni', 'Fajerwerki'], votes: [12, 7, 21], mine: null }; render(); act('xOpen', 'poll'); }],
      ['prezent', 'List z prezentem', 'Koperta z wiadomością, pieniędzmi i doświadczeniem.', async () => { await online(); __px.ok = true; __px.inbox = [{ id: 1, title: 'Dzięki, że grasz!', body: 'Tak wygląda list, który wysyłasz graczom z panelu.', money: 2000, xp: 150 }]; render(); act('xOpen', 'inbox'); }]
    ]]
  ];
  /* działy w panelu: pierwszy pasujący początek klucza wygrywa */
  const DZ = [
    ['Zadyma', /^(zadyma|zad-|skrzynka-|ekipa-zadyma)/], ['Lada i klienci', /^(sprzedaje|podrobka|kradzione|skarb$|kupuje|zastaw|wykup|pudlo|zlecenie|gotowe|dowod-|pieczatka|terminal|blik|gotowka)/], ['Badanie rzeczy', /^bad-/], ['Napady i policja', /^(napad|rozmowa-|kontrola|skarbowka|nagranie|haracz|wlamanie|konkurencja)/],
    ['Ekipa', /^ekipa-/], ['Ulica i wyjazdy', /^(ulica|wizyta|zamkniete|zdjecie|wyjazd-)/], ['Psikusy', /^psikus-/], ['Handel i licytacje', /^(handel|licytacja|moja-licytacja|wyzwanie)/], ['Półki i kolekcja', /^(polki|kolekcja)/], ['Laptop', /^laptop/], ['Dzień i nagrody', /^(poranek|koniec|awans|ulepszenie|odznaka|zdarzenie)/], ['Pracownicy', /^prac-/],
    ['Wygląd i VIP', /^(studio|vip|ramki|awatar)/], ['Pierwsze dni i konto', /^(start-|haslo|otwarcie|zapros|bilet|ban)/], ['Odkryj', /^odkryj-/], ['Telefon i wiadomości', /^(pulpit|powiadomienia|ogloszenie|ankieta|prezent)/], ['Warsztat', /^naprawa-/], ['Inne', /./]
  ], cap = s => s.charAt(0).toUpperCase() + s.slice(1);
  const ALL = G.flatMap(g => g[1]).map(t => ({ k: t[0], n: t[1], s: cap(t[1].replace(/^(Zadyma, zdarzenie|Zadyma, boss|Zadyma|Naprawa|Napad|Badanie|Ekipa|Wyjazd|Psikus|Handel|Kolekcja|Laptop|Odkryj|Sprawa|Skrzynka|Odblokowanie): /, '')), d: t[2], f: t[3], url: t[4] || '' })), ma = {};
  window.TESTY = DZ.map(([n, r]) => ({ n, items: ALL.filter(t => !ma[t.k] && r.test(t.k) && (ma[t.k] = 1)) })).filter(g => g.items.length); window.TESTY_NEW = ['wyjazd-bus', 'ekipa-kolejka', 'zad-kasa', 'haslo', 'haslo-stary'];
  if (!window.__TEST) return;

  /* ---------- w grze: zapis na niby i start wybranej sceny ---------- */
  const q = new URLSearchParams(location.search), me = window.TESTY.flatMap(g => g.items).find(t => t.k === window.__TEST), say = (s, m) => { try { if (parent !== window) parent.postMessage({ lombixTest: s, k: window.__TEST, m: m || '' }, location.origin); } catch (e) { } };
  addEventListener('error', e => say('err', e.message)); addEventListener('unhandledrejection', e => say('err', String(e.reason && e.reason.message || e.reason)));
  /* przyciski „Ustaw” w podglądzie */
  addEventListener('message', e => { const d = e.data; if (e.origin !== location.origin || e.source !== parent || !d || !d.lombixSet) return; const v = Math.max(0, +d.v || 0); if (d.lombixSet === 'money') S.money = v; else if (d.lombixSet === 'level') { S.level = Math.max(1, Math.min(v, LVL_XP.length)); S.xp = LVL_XP[S.level - 1]; } else return; if (NET.on) { NET.snap = clone(S); } save(); render(); });
  function base() {
    S = fresh(); S.tut = 3; S.level = 8; S.xp = LVL_XP[7] + 100; S.money = 60000; S.day = 12; S.visit = 2; S.rep = 60; S.seen = { howto: 1, passa: 1 }; S.catDone = {}; S.market = {}; rollMarket(); newGoal(); S.napDay = S.workDay = S.biDay = S.cctvDay = S.boxDay = S.day;
    Object.assign(S.up, { loupe: 1, laptop: 1, shelf: 2, guard: 1, terminal: 1, s_seller: 1, s_buyer: 1, s_appr: 1, s_acc: 2, s_clean: 1, s_social: 1, m_seller: 2, m_clean: 1 }); S.deco = { on: { neon: 'n1', wall: 'w3', light: 'l1', prop: 'p1', sign: 't1', shape: 's1' }, own: { n1: 1, w3: 1, l1: 1, p1: 1, t1: 1, s1: 1 }, txt: 'TESTOWY' };
    const L = []; for (let i = 0; i < 400 && L.length < 7; i++) { const it = genItem({ real: true }); if (it.fake || it.stolen || (L.length < 3 && it.rar < 2 && i < 200)) continue; it.fake = it.stolen = false; const v = marketVal(it); it.paid = Math.max(20, Math.round(v * .6)); it.tag = Math.round(v * 1.1); it.days = 2; if (L.length === 4) it.cond = 60; L.push(it); } S.shelf = L; S.stats = Object.assign(S.stats, { bought: 60, sold: 52, profit: 18000 });
    S.ach = {}; ACH.forEach(a => { S.ach[a[0]] = 1; }); ui.intro = false; ui.summary = null; ui.tab = 'lada'; ui.phase = 'open'; ui.levelUp = ui.eventCard = null; save(); render();
  }
  (async () => {
    if (!me) return say('err', 'Nie ma takiego testu'); try {
      if (parent === window) { const b = document.createElement('div'), A = 'padding:11px 13px;border-radius:9px;color:#fff;text-decoration:none;'; b.style.cssText = 'position:fixed;z-index:2147483000;left:0;top:42%;display:flex;align-items:center;gap:6px;border-radius:0 13px 13px 0;background:rgba(16,18,24,.94);box-shadow:0 0 0 1px rgba(255,255,255,.22);font:650 13.5px system-ui,sans-serif'; b.innerHTML = `<button style="${A}min-height:44px;border:0;background:none;font:inherit">Test</button><span hidden style="padding:6px 6px 6px 0"><a href="" style="${A}background:#2f6fe0">Od nowa</a> <a href="admin.html#testy" style="${A}background:#343944">Panel</a></span>`; b.firstChild.onclick = () => { b.lastChild.hidden = !b.lastChild.hidden; }; document.body.append(b); }
      if (!q.get('nowy') && !q.get('ref')) { base(); await wait(500); } await me.f(); say('ok');
    } catch (e) { console.error(e); say('err', e && e.message || String(e)); }
  })();
})();
