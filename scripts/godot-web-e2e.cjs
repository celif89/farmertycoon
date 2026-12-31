// Test gry Godota w prawdziwej przeglądarce (Chromium, Playwright): uruchomienie bez błędów, zapis przy zamykaniu karty i jego
// powrót po odświeżeniu, dotyk na tablecie. Najpierw eksport:  npm run godot:web
//   node scripts/godot-web-e2e.cjs [folder=dist/godot] [--shots folder] [--save zapis.json]
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');

const args = process.argv.slice(2);
const opt = (name) => (args.includes(name) ? args.splice(args.indexOf(name), 2)[1] : null);
const shots = opt('--shots');
const saveFile = opt('--save');
const out = path.resolve(args[0] ?? path.join(__dirname, '..', 'dist', 'godot'));
const STASH = 'kokoszkowo.godot.stash.main';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };

const server = http.createServer((req, res) => {
  const file = path.join(out, req.url.split('?')[0].replace(/\/$/, '/index.html'));
  fs.readFile(file, (err, data) => {
    if (err) return res.writeHead(404).end();
    res.writeHead(200, { 'content-type': TYPES[path.extname(file)] ?? 'application/octet-stream' }).end(data);
  });
});

const problems = [];
const check = (ok, what) => {
  console.log(`${ok ? '✓' : '✗'} ${what}`);
  if (!ok) problems.push(what);
};

const minuteInFiles = (page) => page.evaluate(async () => {
  const done = (q) => new Promise((ok) => { q.onsuccess = () => ok(q.result); q.onerror = () => ok(null); });
  const db = await done(indexedDB.open('/userfs'));
  const file = await done(db.transaction('FILE_DATA').objectStore('FILE_DATA').get('/userfs/godot/app_userdata/Kokoszkowo/zapis.json'));
  db.close();
  return file ? JSON.parse(new TextDecoder().decode(file.contents)).state.time.minute : -1;
});

async function run(browser, url, { name, context, touch }) {
  const ctx = await browser.newContext(context);
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => {
    if (m.type() === 'error' || /SCRIPT ERROR|SHADER ERROR/.test(m.text())) errors.push(m.text());
  });
  const shot = (n) => shots && page.screenshot({ path: path.join(shots, `${name}-${n}.png`) });
  // gotowe = ekran wczytywania znika
  const ready = async () => {
    await page.waitForFunction(() => { const l = document.getElementById('status'); return !l || getComputedStyle(l).display === 'none'; }, null, { timeout: 90000 });
    await page.waitForTimeout(6000);
  };
  // chowanie karty wymusza zapis – z kopii czytamy, co gra ma w pamięci
  const peek = () => page.evaluate((key) => {
    window.kokoszkowoHide?.();
    const v = localStorage.getItem(key);
    return v ? { savedAt: JSON.parse(v).savedAt, minute: JSON.parse(v).state.time.minute, seed: JSON.parse(v).state.seed } : null;
  }, STASH);

  if (saveFile) {
    const text = fs.readFileSync(saveFile, 'utf8');
    await page.route('**/pusta', (r) => r.fulfill({ contentType: 'text/html', body: '' }));
    await page.goto(`${url}pusta`);
    await page.evaluate(([k, v]) => localStorage.setItem(k, v), [STASH, text]);
  }
  await page.goto(url);
  await ready();
  await shot('start');
  if (saveFile) {
    const a = await peek();
    check(a !== null, `${name}: gra zapisuje się przy zamykaniu karty`);
    await page.reload();
    await ready();
    const b = await peek();
    check(a && b && b.seed === a.seed && b.minute >= a.minute, `${name}: po odświeżeniu gra wraca (minuta ${a?.minute} → ${b?.minute})`);
    // zwykły autozapis w pamięci przeglądarki (IndexedDB) – bez kopii z zamykania karty
    // (Godot przepisuje pliki po kilku–kilkunastu klatkach, a bez karty graficznej klatki są bardzo wolne)
    for (let i = 0; i < 30 && (await minuteInFiles(page)) < b.minute; i++) await page.waitForTimeout(1000);
    await page.evaluate((k) => localStorage.removeItem(k), STASH);
    await page.evaluate(() => { window.kokoszkowoHide = () => {}; });
    await page.reload();
    await ready();
    const c = await peek();
    check(b && c && c.seed === b.seed && c.minute >= b.minute, `${name}: zapis jest też w pamięci plików (minuta ${c?.minute})`);
  }
  if (touch) {
    const { width, height } = context.viewport;
    await page.touchscreen.tap(width / 2, height * 0.6);
    await page.waitForTimeout(2500);
    await shot('dotyk');
  }
  check(errors.length === 0, `${name}: bez błędów w konsoli${errors.length ? `:\n${[...new Set(errors)].slice(0, 8).join('\n')}` : ''}`);
  await ctx.close();
}

server.listen(0, async () => {
  const url = `http://localhost:${server.address().port}/`;
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  try {
    await Promise.all([
      run(browser, url, { name: 'komputer', context: { viewport: { width: 1280, height: 800 } } }),
      run(browser, url, { name: 'tablet', touch: true, context: { viewport: { width: 1080, height: 810 }, hasTouch: true, isMobile: true, deviceScaleFactor: 1 } }),
    ]);
  } catch (e) {
    check(false, String(e));
  }
  await browser.close();
  server.close();
  process.exit(problems.length ? 1 : 0);
});
