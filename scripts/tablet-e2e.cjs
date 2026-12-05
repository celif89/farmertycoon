// Test dotyku na tablecie (etap 4.2): Playwright z emulacją iPada i tabletu z Androidem, w pionie i poziomie.
// Uruchom: npm run e2e   (sam startuje serwer Vite; potrzebny Playwright z przeglądarką Chromium)
// Opcje: --device "iPad (gen 7)" – tylko jedno urządzenie, --url http://localhost:5173/ – gotowy serwer.
//
// Co sprawdza:
// 1. Nowa gra → awanse 2..10 (PD z trybu testowego). Po KAŻDYM awansie:
//    - okno awansu mieści się w całości na ekranie, przycisk × jest widoczny,
//    - żadna warstwa efektów (piórka, toasty, podpowiedź) nie leży pod palcem w siatce punktów ekranu,
//    - stuknięcie „Super!” zamyka okno, stuknięcie w kurnik otwiera jego okno, × je zamyka.
// 2. Błąd z tabletu: „zgubiony” palec (przeglądarka nie wysłała pointerup) – następne stuknięcie i tak działa.
// 3. Wyjątek w oknie nie blokuje gry (komunikat „Coś poszło nie tak – zapisano grę”).
const path = require('node:path');

let playwright;
try {
  playwright = require('playwright');
} catch {
  console.error('Brak Playwright. Zainstaluj: npm i -D playwright && npx playwright install chromium');
  process.exit(2);
}
const { chromium, devices } = playwright;

const args = process.argv.slice(2);
const opt = (name) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : null;
};
const DEVICES = opt('device') ? [opt('device')] : ['iPad (gen 7)', 'iPad (gen 7) landscape', 'Galaxy Tab S4', 'Galaxy Tab S4 landscape'];

const failures = [];
const check = (ok, what) => {
  if (!ok) failures.push(what);
  console.log(`${ok ? '  ✔' : '  ✘'} ${what}`);
};

async function startServer() {
  if (opt('url')) return { url: opt('url'), close: async () => {} };
  const { createServer } = await import('vite');
  const server = await createServer({ root: path.join(__dirname, '..'), logLevel: 'error', server: { port: 5190, strictPort: false, hmr: false, watch: null } });
  await server.listen();
  const url = server.resolvedUrls.local[0];
  return { url, close: () => server.close() };
}

async function runDevice(browser, url, name) {
  console.log(`\n📱 ${name}`);
  const ctx = await browser.newContext({ ...devices[name], deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto(`${url}?debug=1`, { waitUntil: 'load' });
  await page.waitForFunction(() => window.game?.windows.current?.panel.kind === 'newgame', null, { timeout: 60000 });
  await page.getByText('Zaczynamy!').tap();
  await page.waitForTimeout(600);

  const kind = () => page.evaluate(() => window.game.windows.current?.panel.kind ?? null);
  const tap = async (p) => {
    await page.touchscreen.tap(p.x, p.y);
    await page.waitForTimeout(400);
  };
  const rectOf = (sel) => page.evaluate((sel) => {
    const e = [...document.querySelectorAll(sel)].pop();
    if (!e) return null;
    const r = e.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2, inside: r.top >= 0 && r.left >= 0 && r.bottom <= innerHeight + 0.5 && r.right <= innerWidth + 0.5 };
  }, sel);
  // co leży pod palcem w siatce 6×6 punktów – nigdy element warstwy efektów
  const effectHits = () => page.evaluate(() => {
    const bad = [];
    for (let i = 1; i <= 6; i++) {
      for (let j = 1; j <= 6; j++) {
        const x = (innerWidth * i) / 7;
        const y = (innerHeight * j) / 7;
        const e = document.elementFromPoint(x, y);
        if (e?.closest('#fx, #toasts, #tooltip, .feather, .fly, .speech, .float-text')) bad.push(`${Math.round(x)},${Math.round(y)}: ${e.className || e.id}`);
      }
    }
    return bad;
  });
  // okno otwiera się z animacją (skala 0,9 → 1) – mierzymy × dopiero, gdy stoi w miejscu
  const settled = () => page.waitForFunction(() => {
    const w = document.querySelector('.window-wrap:not(.closing) .window');
    return !w || getComputedStyle(w).transform === 'none';
  }, null, { timeout: 3000 }).catch(() => {});
  const tapCoop = async () => {
    await page.evaluate(() => window.game.view.focusOn(window.game.player.coops[0].id, 40));
    await page.waitForTimeout(1100);
    const p = await page.evaluate(() => window.game.view.screenPos(window.game.player.coops[0].id));
    await tap(p);
    return kind();
  };

  for (let lv = 2; lv <= 10; lv++) {
    await page.evaluate((lv) => {
      const g = window.game;
      while (g.player.level < lv) g.debugXp(5);
    }, lv);
    await page.waitForTimeout(250); // piórka jeszcze lecą
    const fx = await effectHits();
    await page.waitForTimeout(450);
    await settled();
    const win = await rectOf('.window-wrap:not(.closing) .window');
    const close = await rectOf('.window-wrap:not(.closing) .window-close');
    const sup = await page.evaluate(() => {
      const b = [...document.querySelectorAll('.window-wrap:not(.closing) .window button')].find((x) => x.textContent === 'Super!');
      if (!b) return null;
      const r = b.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    });
    const opened = await kind();
    if (sup) await tap(sup);
    const afterSuper = await kind();
    const coop = await tapCoop();
    await settled();
    const x = await rectOf('.window-wrap:not(.closing) .window-close');
    if (x) await tap(x);
    // po × okno kurnika znika (może od razu wskoczyć następne okno z kolejki, np. nowy cel – to w porządku)
    const afterClose = await kind();
    const closed = !afterClose?.startsWith('coop');
    check(opened === 'levelup' && win?.inside && close?.inside && !fx.length && afterSuper === null && coop?.startsWith('coop') && closed,
      `poziom ${lv}: okno awansu w ekranie (${win?.inside}), × widoczny (${close?.inside}), efekty pod palcem: ${fx.length ? fx.join('; ') : 'brak'}, „Super!” zamyka (${afterSuper === null}), kurnik → ${coop}, × zamyka (${closed}${afterClose ? `, potem z kolejki: ${afterClose}` : ''})`);
    // gdyby coś zostało otwarte (np. drugi awans w kolejce) – zamknij
    while (await kind()) {
      await page.evaluate(() => window.game.windows.close());
      await page.waitForTimeout(300);
    }
  }

  // sklep i pole też reagują na dotyk
  for (const what of ['shop']) {
    await page.evaluate((w) => window.game.view.focusOn(w, 40), what);
    await page.waitForTimeout(1100);
    const p = await page.evaluate((w) => window.game.view.screenPos(w), what);
    await tap(p);
    check((await kind()) === 'shop', `stuknięcie w sklep otwiera sklep`);
    await page.evaluate(() => window.game.windows.close());
    await page.waitForTimeout(300);
  }
  // etap 5: pole odblokowuje szczebel „garden3” drzewka rozwoju, nie sam poziom
  await page.evaluate(() => {
    const own = window.game.player.development.owned;
    for (const r of ['garden1', 'garden2', 'garden3']) if (!own.includes(r)) own.push(r);
  });
  await page.waitForTimeout(400);
  const fieldBtn = await rectOf('.hud-btn[title^="Pole"]');
  if (fieldBtn) await tap(fieldBtn);
  check((await kind()) === 'field', 'ikona 🌾 (P) otwiera pole');
  // stuknięcie w puste miejsce mapy zamyka okno
  await page.evaluate(() => window.game.view.cameraCtl.flyTo({ x: -70, y: 0, z: -70 }, 30));
  await page.waitForTimeout(1100);
  const vp = page.viewportSize();
  const empty = await page.evaluate(([w, h]) => {
    for (const [fx, fy] of [[0.5, 0.85], [0.3, 0.85], [0.7, 0.85], [0.5, 0.7]]) {
      const x = w * fx;
      const y = h * fy;
      if (document.elementFromPoint(x, y)?.tagName !== 'CANVAS') continue;
      window.game.view.setPointer({ clientX: x, clientY: y });
      if (!window.game.view.pick()) return { x, y };
    }
    return null;
  }, [vp.width, vp.height]);
  if (empty) await tap(empty);
  check(!empty || (await kind()) === null, 'stuknięcie w puste miejsce mapy zamyka okno');
  await page.evaluate(() => window.game.windows.close());

  // błąd z tabletu: palec, dla którego przeglądarka nie wysłała pointerup/pointercancel
  await page.evaluate(() => window.game.view.cameraCtl.touches.set(4242, { x: 10, y: 10 }));
  check((await tapCoop())?.startsWith('coop'), 'po „zgubionym” palcu stuknięcie w kurnik dalej działa');
  await page.evaluate(() => window.game.windows.close());

  // karta w tle w trakcie dotyku → gesty wyczyszczone
  await page.evaluate(() => {
    const c = window.game.view.cameraCtl;
    c.touches.set(77, { x: 1, y: 1 });
    Object.defineProperty(document, 'hidden', { configurable: true, get: () => true });
    document.dispatchEvent(new Event('visibilitychange'));
    delete document.hidden;
  });
  check(await page.evaluate(() => window.game.view.cameraCtl.touches.size === 0), 'zejście karty w tło czyści palce (i zapisuje grę)');

  // wyjątek w oknie: gra pokazuje komunikat i dalej reaguje
  await page.evaluate(() => window.game.openPanel({ kind: 'broken', title: 'Zepsute', body: document.createElement('div'), refresh: () => { throw new Error('test: zepsute okno'); } }));
  await page.waitForTimeout(400);
  const toast = await page.evaluate(() => [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('Coś poszło nie tak')));
  check(toast && (await kind()) === null, 'wyjątek w oknie → komunikat „Coś poszło nie tak – zapisano grę”, okno zamknięte');
  check((await tapCoop())?.startsWith('coop'), 'po błędzie kurnik dalej się otwiera');

  // błąd po etapie 5: tablet „gubi” samo kliknięcie (palec dotknął i puścił, a click nie przyszedł).
  // preventDefault na touchend = przeglądarka nie wyśle kliknięcia – strażnik stuknięć musi nacisnąć sam.
  const loseNextClick = () => page.evaluate(() => document.addEventListener('touchend', (e) => e.preventDefault(), { once: true, passive: false, capture: true }));
  // okno awansu na wierzchu: zamykamy wszystko, awans, a inne okna z kolejki (np. cel) – precz, aż zostanie awans
  while (await kind()) {
    await page.evaluate(() => window.game.windows.close());
    await page.waitForTimeout(300);
  }
  await page.evaluate(() => {
    const g = window.game;
    const lv = g.player.level + 1;
    while (g.player.level < lv) g.debugXp(5);
  });
  await page.waitForTimeout(700);
  for (let i = 0; i < 5 && (await kind()) && (await kind()) !== 'levelup'; i++) {
    await page.evaluate(() => window.game.windows.close());
    await page.waitForTimeout(300);
  }
  await settled();
  const sup2 = await page.evaluate(() => {
    const b = [...document.querySelectorAll('.window-wrap:not(.closing) .window button')].find((x) => x.textContent === 'Super!');
    if (!b) return null;
    window.__lvWin = window.game.windows.current;
    const r = b.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  });
  if (sup2) {
    await loseNextClick();
    await tap(sup2);
    await page.waitForTimeout(300);
  }
  // (z kolejki może od razu wskoczyć następne okno – liczy się, że TO okno zniknęło)
  const gone = await page.evaluate(() => window.game.windows.current !== window.__lvWin);
  check(sup2 && gone, `zgubione kliknięcie w „Super!” – strażnik sam naciska przycisk, okno się zamyka (przycisk: ${!!sup2})`);
  while (await kind()) {
    await page.evaluate(() => window.game.windows.close());
    await page.waitForTimeout(300);
  }
  await loseNextClick();
  const coopLost = await tapCoop();
  await page.waitForTimeout(300);
  check((coopLost ?? (await kind()))?.startsWith('coop') || (await kind())?.startsWith('coop'), 'zgubione kliknięcie w kurnik na mapie – strażnik klika mapę, kurnik się otwiera');
  await page.evaluate(() => window.game.windows.close());
  await page.waitForTimeout(300);
  // niewidzialna zasłona nad całym ekranem (np. osierocona warstwa): po dwóch stuknięciach „w nic” – odblokowanie
  await page.evaluate(() => {
    const d = document.createElement('div');
    d.id = 'test-cover';
    d.style.cssText = 'position:fixed;inset:0;z-index:1000;pointer-events:auto;background:transparent';
    document.body.append(d);
  });
  await tap({ x: vp.width * 0.5, y: vp.height * 0.6 });
  await page.waitForTimeout(300);
  await tap({ x: vp.width * 0.4, y: vp.height * 0.6 });
  await page.waitForTimeout(300);
  check((await tapCoop())?.startsWith('coop'), 'zasłona nad ekranem: po dwóch stuknięciach „w nic” dotyk odblokowany, kurnik się otwiera');
  await page.evaluate(() => { window.game.windows.close(); document.getElementById('test-cover')?.remove(); });
  const log = await page.evaluate(() => JSON.parse(localStorage.getItem('kokoszkowo.touchlog') ?? '[]').map((e) => e.kind));
  check(log.some((k) => k.startsWith('zgubione kliknięcie')) && log.includes('odblokowanie dotyku'), `dziennik dotyku zapisuje zdarzenia (${[...new Set(log)].join(', ')})`);

  const real = errors.filter((m) => !m.includes('test: zepsute okno'));
  check(real.length === 0, `brak błędów JavaScript${real.length ? `: ${real.join(' | ')}` : ''}`);
  await ctx.close();
}

(async () => {
  const server = await startServer();
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  try {
    for (const d of DEVICES) await runDevice(browser, server.url, d);
  } finally {
    await browser.close();
    await server.close();
  }
  console.log(failures.length ? `\n✘ Nie przeszło: ${failures.length}` : '\n✔ Wszystko działa na tablecie.');
  process.exit(failures.length ? 1 : 0);
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
