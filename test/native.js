// Checks web/native.js the way the iPhone app uses it, with an invented phone and invented workouts.
// node test/native.js [folder for screenshots]   (needs Playwright with Chromium)
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path');
const web = path.join(__dirname, '../web'), shots = process.argv[2];
const TYPE = { js: 'text/javascript', html: 'text/html', webp: 'image/webp' };
let bad = 0;
const ok = (name, pass, seen) => { if (!pass) bad++; console.log(pass ? 'ok  ' : 'FAIL', name, pass ? '' : JSON.stringify(seen)); };
const srv = http.createServer((q, r) => {
  const u = q.url.split('?')[0], f = path.join(web, u === '/' ? 'index.html' : u);
  if (!fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { 'content-type': TYPE[f.split('.').pop()] || 'text/plain' }); r.end(fs.readFileSync(f));
}).listen(0);

// Stands in for the Swift side: the same questions, the same answers.
const phone = () => {
  const S = JSON.parse(localStorage.disk || '{}'), keep = () => { localStorage.disk = JSON.stringify(S); };
  window.fake = { S, log: [], none: false, work: (...a) => work(...a) };
  const DAY = 864e5, now = Date.now(), pad = n => String(n).padStart(2, '0');
  const work = (kind, ago, min, o = {}) => {
    const t0 = Math.floor((now - ago * DAY) / 1000) * 1000, t1 = t0 + min * 6e4, d = new Date(t0), s = min * 60, v = o.v || 2.7;
    const w = { route: [], hr: [], dist: [], steps: [], pow: [], ev: [], legs: [], info: { t0, t1, sec: s, kind, from: 'Test Watch', hr: 141, max: 162, cal: min * 9, day: d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()), time: pad(d.getHours()) + ':' + pad(d.getMinutes()) } };
    for (let i = 0; i < s; i += 5) {
      const a = t0 + i * 1000; w.hr.push([a, 130 + Math.floor(i / 60) % 30]);
      if (o.move) { w.dist.push([a, a + 5000, v * 5, 'Test Watch']); w.steps.push([a, a + 5000, 14]); w.pow.push([a, 240 + i % 20]); }
    }
    if (o.gps) for (let i = 0; i < s; i++) w.route.push([t0 + i * 1000, 51.5 + i * v / 111195, -0.12, 20 + 15 * Math.sin(i / 200)]);
    if (o.move) Object.assign(w.info, { dist: s * v, elev: 31, temp: 12, hum: 71 });
    return w;
  };
  const W = [work('run', 1, 30, { move: 1, gps: 1 }), work('run', 3, 25, { move: 1 }), work('strength', 4, 40), work('other', 6, 20)];
  for (let i = 0; i < 14; i++) W.push(work('walk', 8 + i, 20, { move: 1, v: 1.4 }));
  const op = {
    all: () => JSON.stringify(Object.fromEntries(Object.entries(S).filter(([k]) => !k.startsWith('tracks/') && !k.startsWith('photos/')))),
    get: m => S[m.path] || '',
    set: m => { if (fake.full && fake.full(m.path)) throw Error('full'); if (!/^[A-Za-z0-9_-]{1,120}\/[A-Za-z0-9_-]{1,120}$/.test(m.path)) throw Error('path ' + m.path); S[m.path] = m.text; keep(); return true; },
    del: m => { delete S[m.path]; keep(); return true; },
    copy: m => { fake.clip = m.text; return true; },
    at: m => { fake.at = m.text; return true; }, status: () => true,
    paste: () => fake.clip || '',
    share: m => { fake.share = m; return true; },
    again: () => { fake.forgot = true; return true; },
    sync: async () => {
      if (fake.none) return JSON.stringify({ found: 0, locked: false });
      let i = 0; for (const w of W) fake.log.push(await contourHost.add(JSON.stringify(w), ++i, W.length));
      const d = W[0].info.day, a = W[0].info.t0, H = 36e5, n = new Date(d + 'T12:00Z'), e = new Date(n - 24 * H).toISOString().slice(0, 10);
      fake.log.push(await contourHost.days(JSON.stringify({ rhr: [[d, 52]], vo2: [[d, 47.33]], hrv: [[d, 60], [d, 70]], sleep: [[a - 9 * H - 16 * 6e4, a - 2 * H, d], [a - 8 * H, a - 3 * H, d], [a - 32 * H, a - 30 * H, e]], from: d })));
      return JSON.stringify({ found: W.length, locked: false });
    }
  };
  window.webkit = { messageHandlers: { contour: { postMessage: async m => { await new Promise(r => setTimeout(r, fake.slow || 0)); return op[m.op](m); } } } };
};

(async () => {
  const b = await chromium.launch(), c = await b.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, timezoneId: 'Europe/London' }), p = await c.newPage(), errs = [];
  p.on('pageerror', e => errs.push(e.message)); p.on('response', r => { if (r.status() > 399) errs.push(r.url()); });
  await p.addInitScript(phone);
  const shot = n => shots && p.screenshot({ path: path.join(shots, n + '.png') }), said = () => p.textContent('#hk-m');
  const disk = () => p.evaluate(() => Object.fromEntries(Object.entries(fake.S).map(([k, v]) => [k, JSON.parse(v)])));
  const url = 'http://localhost:' + srv.address().port + '/';
  await p.goto(url + '#add');
  await p.waitForFunction(() => /added|date\.|could not/i.test(document.querySelector('#hk-m').textContent) && !document.querySelector('#hk-go').disabled, null, { timeout: 60000 });
  let s = await disk(); const R = Object.entries(s).filter(([k]) => k.startsWith('runs/')).map(([k, v]) => ({ k, ...v })), by = k => R.filter(r => r.kind === k);
  ok('every workout saved', R.length === 18, R.length);
  ok('every hand-over answered', (await p.evaluate(() => fake.log)).every(Boolean));
  const g = by('run').find(r => r.line), t = by('run').find(r => !r.line);
  ok('route, power, steps, climb, weather', g && g.pow > 230 && g.cad > 150 && g.elev === 31 && g.hr === 141 && g.temp === 12 && g.hum === 71, g);
  ok('distance is the watch distance', g && Math.abs(g.dist - 4860) < 3, g && g.dist);
  ok('a run without a route still has pace', t && t.tr && s[t.k.replace('runs', 'tracks')].d.length > 100, t);
  ok('weight training', by('strength').length === 1 && by('strength')[0].cal === 360, by('strength'));
  ok('other sports', by('other').length === 1);
  const h = Object.values(s).find(v => v.days), d = h && Object.values(h.days).find(x => x.sleep);
  ok('daily numbers, sleep not counted twice', d && d.rhr === 52 && d.vo2 === 47.3 && d.hrv === 65 && Math.round(d.sleep * 60) === 436, h);
  ok('a night cut off by the window is left as it was', h && Object.values(h.days).filter(x => x.sleep).length === 1, h);
  const open = await p.evaluate(() => { const q = Core.plan({ today: '2027-01-04', race: '2027-04-04', dist: 42195, goal: 0, runs: [], z: [120, 145, 160, 175] }); return { ok: q.ok, n: q.items.length, text: q.items.map(x => x.title + ' ' + x.note).join(' '), level: q.level, last: q.items.at(-1).note }; });
  ok('a race without a goal time gets a plan with real paces', open.ok && open.n > 20 && !/\b0:00|NaN|Infinity/.test(open.text) && /^No goal time yet/.test(open.last), open);
  ok('says how many', /18 new activities/.test(await said()), await said()); await shot('add');
  await p.evaluate(() => contourHost.wake()); await p.waitForTimeout(2500); s = await disk();
  ok('a second look adds nothing', Object.keys(s).filter(k => k.startsWith('runs/')).length === 18);
  ok('and says so', /Up to date/.test(await said()), await said());
  await p.goto(url + '#runs'); await p.reload(); await p.waitForSelector('a.card'); await p.waitForTimeout(1500);
  ok('still there after a restart', (await p.$$('a.card')).length > 2); await shot('home');
  await p.evaluate(() => { location.hash = 'activities'; }); await p.waitForTimeout(600);
  await p.evaluate(() => [...document.querySelectorAll('#acts a.card')].find(c => / Run/.test(c.textContent)).click()); await p.waitForTimeout(1500);
  ok('a run opens with its map', await p.isVisible('#d-map')); await shot('run');
  const rid = await p.evaluate(() => location.hash.slice(5));
  await p.evaluate(id => contourHost.tools(id), rid); await p.waitForTimeout(500);
  ok('the tools open by themselves', await p.isVisible('#d-ed') && await p.isVisible('#d-save'));
  await p.evaluate(() => { fake.at = ''; document.querySelector('#d-x').click(); }); await p.waitForTimeout(1300);
  ok('and closing them goes back to the app', await p.evaluate(() => fake.at) === 'tools-done', await p.evaluate(() => fake.at));
  // corrected before its route has arrived, and the route comes later
  const late = await p.evaluate(async () => { fake.w = JSON.stringify(fake.work('walk', 30, 20, { move: 1, v: 1.4 })); await contourHost.add(fake.w, 1, 1); const was = Object.keys(fake.S).filter(k => k.startsWith('runs/')), t0 = JSON.parse(fake.w).info.t0 / 1000; return was.find(k => JSON.parse(fake.S[k]).ts === t0).slice(5); });
  await p.waitForTimeout(1800); await p.evaluate(id => { location.hash = 'run-' + id; }, late); await p.waitForTimeout(500); await p.evaluate(id => contourHost.tools(id), late); await p.waitForTimeout(300);
  await p.evaluate(() => { document.querySelector('#d-kind').value = 'hike'; document.querySelector('#d-time').value = '07:00'; document.querySelector('#d-save').click(); }); await p.waitForTimeout(1500);
  const hike = (await disk())['runs/' + late];
  // the title is written by the app at the very moment the route comes in
  await p.evaluate(id => contourHost.edit('runs/' + id, '{"title":"Typed just now","nothing":null}'), late);
  await p.evaluate(async () => { const w = JSON.parse(fake.w); for (let i = 0; i < 1200; i++) w.route.push([w.info.t0 + i * 1000, 51.6 + i * 1.4 / 111195, -0.1, 20]); await contourHost.add(JSON.stringify(w), 1, 1); });
  s = await disk(); const now = s['runs/' + late];
  ok('and a title typed at that moment', now && now.title === 'Typed just now', now);
  ok('a corrected kind and time stay when the route comes later', hike && now && hike.kind === 'hike' && now.line && now.kind === 'hike' && now.time === '07:00' && now.mv === hike.mv, { hike, now });
  ok('and it can be deleted', await p.evaluate(id => contourHost.drop(id), late)); await p.evaluate(id => { location.hash = 'run-' + id; }, rid); await p.waitForTimeout(600);
  // the picture of a run goes on after the sheet has closed, and going back waits for it
  await p.evaluate(id => contourHost.tools(id, 'c'), rid); await p.waitForTimeout(500);
  ok('the degrees follow the setting of the app', await p.evaluate(() => document.querySelector('#d-tu').textContent) === '°C');
  ok('every tool is there', await p.isVisible('#d-cut') && await p.isVisible('#d-rt') && await p.isVisible('#d-out'));
  await p.evaluate(() => { fake.at = ''; document.querySelector('#d-pic').click(); }); await p.waitForSelector('.spic', { timeout: 20000 }); await p.waitForTimeout(2000);
  ok('the picture stays until it is closed', await p.evaluate(() => fake.at) !== 'tools-done');
  await p.evaluate(() => document.querySelector('.spic .rb').click()); await p.waitForTimeout(2000);
  ok('then it goes back to the app', await p.evaluate(() => fake.at) === 'tools-done', await p.evaluate(() => fake.at));
  await p.evaluate(id => contourHost.tools(id), rid); await p.waitForTimeout(500);
  await p.evaluate(() => { fake.at = ''; document.querySelector('#d-out').click(); }); await p.waitForTimeout(600); await p.click('.as .cn'); await p.waitForTimeout(2200);
  ok('also after a file', await p.evaluate(() => fake.at) === 'tools-done', await p.evaluate(() => fake.at));
  await p.evaluate(() => contourHost.save('talk/old', '{"list":[{"text":"hi","at":1}]}')); await p.evaluate(() => contourHost.talk('old', 'new')); s = await disk();
  ok('comments move along', s['talk/new'] && s['talk/new'].list[0].text === 'hi' && !s['talk/old'], s['talk/new']);
  // changes made in the app while workouts are coming in stay when the tools save
  await p.evaluate(() => { fake.slow = 400; fake.more = contourHost.add(JSON.stringify(fake.work('walk', 40, 20, { move: 1, v: 1.4 })), 1, 1); });
  await p.waitForTimeout(100); await p.evaluate(id => { fake.S['runs/' + id] && contourHost.edit('runs/' + id, '{"title":"While importing","fav":1,"mus":["legs"]}'); }, rid); await p.waitForTimeout(450);
  await p.evaluate(id => { location.hash = 'run-' + id; }, rid); await p.evaluate(id => contourHost.tools(id), rid); await p.waitForTimeout(100);
  const during = await p.evaluate(() => { let over = false; fake.more.then(() => { over = true; }); return new Promise(r => setTimeout(() => r(!over), 5)); });
  await p.evaluate(() => { const e = document.querySelector('#d-rpe'); e.value = [...e.options].map(o => o.value).find(v => +v > 3); document.querySelector('#d-save').click(); }); await p.evaluate(() => fake.more); await p.waitForTimeout(2600);
  s = await disk(); const both = s['runs/' + rid]; ok('it was still importing', during);
  ok('a change in the app stays when the tools save during an import', both.title === 'While importing' && both.fav === 1 && both.mus && both.rpe > 3, both);
  // and when a run is shortened
  await p.evaluate(() => { fake.slow = 0; }); await p.evaluate(id => contourHost.tools(id), rid); await p.evaluate(() => document.querySelector('#d-cut').click()); await p.waitForTimeout(300);
  await p.evaluate(id => contourHost.edit('runs/' + id, '{"title":"While shortening"}'), rid);
  await p.evaluate(() => { const e = document.querySelector('#tr-a'); e.value = 400; e.oninput({ target: e }); document.querySelector('#tr-s').click(); }); await p.waitForTimeout(900);
  s = await disk(); const cut = s['runs/' + rid]; ok('shortened, with the newest title', cut.cut && cut.sec < both.sec && cut.title === 'While shortening' && !s['config/trim'], cut);
  await p.evaluate(id => contourHost.tools(id), rid); await p.evaluate(() => document.querySelector('#d-full').click()); await p.waitForTimeout(900);
  s = await disk(); ok('and whole again', !s['runs/' + rid].cut && s['runs/' + rid].sec === both.sec && s['runs/' + rid].title === 'While shortening' && !s['tracks/' + rid + '-full'], s['runs/' + rid]);
  await p.evaluate(() => contourHost.drop(Object.keys(fake.S).filter(k => k.startsWith('runs/')).sort((a, b) => JSON.parse(fake.S[a]).ts - JSON.parse(fake.S[b]).ts)[0].slice(5))); await p.waitForTimeout(300);
  // a distance and time the owner corrected stay, also when Apple Health hands the workout over again
  const mill = t.k.slice(5); await p.evaluate(id => { location.hash = 'run-' + id; }, mill); await p.evaluate(id => contourHost.tools(id), mill); await p.waitForTimeout(200);
  await p.evaluate(() => { document.querySelector('#d-dist').value = '2'; document.querySelector('#d-dur').value = '20:00'; document.querySelector('#d-save').click(); }); await p.waitForTimeout(700);
  await p.evaluate(() => contourHost.look()); await p.waitForTimeout(1200); s = await disk(); const fixed = s['runs/' + mill];
  ok('a corrected distance and time stay', fixed.sec === 1200 && Math.abs(fixed.dist - 3219) < 2 && s['tracks/' + mill], fixed);
  ok('and its track, splits and best times follow', Math.abs(s['tracks/' + mill].d.at(-1) - 3219) < 15 && Math.abs(s['tracks/' + mill].t.at(-1) - 1200) < 8 && fixed.best['1 mile'] > 590 && fixed.best['1 mile'] < 610 && fixed.best['2 mile'] < 1215, { best: fixed.best, d: s['tracks/' + mill].d.at(-1), t: s['tracks/' + mill].t.at(-1) });
  await p.evaluate(id => { location.hash = 'run-' + id; }, mill); await p.evaluate(id => contourHost.tools(id), mill); await p.waitForTimeout(200);
  await p.evaluate(() => { document.querySelector('#d-dist').value = '4'; document.querySelector('#d-save').click(); }); await p.waitForTimeout(700); s = await disk();
  ok('a longer distance gets its own best times', s['runs/' + mill].best['5 km'] > 0 || s['runs/' + mill].best['5K'] > 0, s['runs/' + mill].best);
  // what was typed in the tools is saved before the activity is shortened, and when it is made whole
  await p.evaluate(id => { location.hash = 'run-' + id; }, rid); await p.waitForTimeout(300); await p.evaluate(id => contourHost.tools(id), rid); await p.evaluate(() => document.querySelector('#d-cut').click()); await p.waitForTimeout(300);
  await p.evaluate(() => { document.querySelector('#d-notes').value = 'Windy'; const e = document.querySelector('#tr-a'); e.value = 400; e.oninput({ target: e }); document.querySelector('#tr-s').click(); }); await p.waitForTimeout(900); s = await disk();
  ok('notes typed before shortening stay', s['runs/' + rid].cut && s['runs/' + rid].notes === 'Windy', s['runs/' + rid]);
  await p.evaluate(id => contourHost.tools(id), rid); await p.evaluate(() => { document.querySelector('#d-notes').value = 'Very windy'; document.querySelector('#d-full').click(); }); await p.waitForTimeout(900); s = await disk();
  ok('and before it is made whole', !s['runs/' + rid].cut && s['runs/' + rid].notes === 'Very windy' && s['runs/' + rid].sec === both.sec, s['runs/' + rid]);
  // a longer copy comes in while the sheet is open: saving only a note keeps the new numbers
  const sid = await p.evaluate(async () => { const w = fake.work('walk', 50, 20, { move: 1, v: 1.4 }), h = structuredClone(w); h.info.t1 = h.info.t0 + 6e5; h.info.sec = 600; h.info.dist = 840; for (const k of ['hr', 'dist', 'steps', 'pow']) h[k] = h[k].filter(x => x[0] < h.info.t1); fake.long = w; await contourHost.add(JSON.stringify(h), 1, 1); return 'a' + Math.round(w.info.t0 / 1000); });
  await p.waitForTimeout(200); await p.evaluate(id => { location.hash = 'run-' + id; }, sid); await p.evaluate(id => contourHost.tools(id), sid); await p.waitForTimeout(200);
  await p.evaluate(() => contourHost.add(JSON.stringify(fake.long), 1, 1)); await p.evaluate(() => { document.querySelector('#d-notes').value = 'Only a note'; document.querySelector('#d-save').click(); }); await p.waitForTimeout(700); s = await disk();
  ok('an open sheet does not bring old numbers back', s['runs/' + sid].sec === 1200 && !s['runs/' + sid].sk && !s['runs/' + sid].dk && s['runs/' + sid].notes === 'Only a note', s['runs/' + sid]);
  // deleted while a better copy of it is being written
  const came = await p.evaluate(async id => { const w = fake.long; for (let n = 0; n < 1200; n++) w.route.push([w.info.t0 + n * 1000, 51.5 + n * 1.4 / 111195, -0.12, 20]); fake.slow = 60; const m = contourHost.add(JSON.stringify(w), 1, 1); await new Promise(r => setTimeout(r, 30)); const d = await contourHost.drop(id); await m; await new Promise(r => setTimeout(r, 300)); fake.slow = 0; return [d, !!fake.S['runs/' + id], !!fake.S['tracks/' + id]]; }, sid);
  ok('deleted while it is being filed: it stays deleted', came[0] && !came[1] && !came[2], came);
  // an activity typed in during an import can be opened at once
  ok('a new activity opens during an import', await p.evaluate(async () => { fake.slow = 200; const m = contourHost.add(JSON.stringify(fake.work('walk', 45, 20, { move: 1, v: 1.4 })), 1, 1); await new Promise(r => setTimeout(r, 100)); await contourHost.save('runs/m77', '{"day":"2026-12-01","kind":"walk","title":"Typed","sec":600,"dist":800,"from":"Typed in"}'); location.hash = 'run-m77'; const r = await contourHost.tools('m77'); await m; fake.slow = 0; return r; }));
  await p.evaluate(async () => { document.querySelector('#d-x').click(); await contourHost.drop('m77'); const w = fake.work('walk', 45, 20).info.t0 / 1000; for (const k of Object.keys(fake.S)) if (k.startsWith('runs/a') && Math.abs(+k.slice(6) - w) < 600) await contourHost.drop(k.slice(5)); }); await p.waitForTimeout(300);
  // putting a backup back only writes over what it has read
  ok('a backup never writes over something newer', await p.evaluate(async () => { const was = fake.S['config/main'] || ''; const a = await contourHost.swap('config/main', was + ' ', '{}'), b = await contourHost.swap('posts/z', '', '{"day":"2026-12-01"}'); await contourHost.remove('posts/z'); return !a && b; }));
  // a title written at any moment while a better copy comes in: both stay
  const torn2 = await p.evaluate(async () => {
    const out = []; for (let i = 0; i < 14; i++) {
      const w = fake.work('walk', 60 + i, 5, { move: 1, v: 1.4 }); await contourHost.add(JSON.stringify(w), 1, 1); const id = Object.keys(fake.S).filter(k => k.startsWith('runs/')).map(k => k.slice(5)).find(k => Math.abs(+k.slice(1) * 1000 - w.info.t0) < 2000);
      for (let n = 0; n < 300; n++) w.route.push([w.info.t0 + n * 1000, 51.5 + n * 1.4 / 111195, -0.12, 20]); fake.slow = 4; const more = contourHost.add(JSON.stringify(w), 1, 1); await new Promise(r => setTimeout(r, i * 1.5)); const said = await contourHost.edit('runs/' + id, '{"title":"Now"}'); await more; fake.slow = 0;
      const o = JSON.parse(fake.S['runs/' + id]); if (!said || o.title !== 'Now' || !o.line) out.push([i, said, o.title, !!o.line]); await contourHost.drop(id);
    } return out; });
  ok('neither a title nor a route gets lost', !torn2.length, torn2); await p.evaluate(id => { location.hash = 'run-' + id; }, rid); await p.waitForTimeout(300);
  // a phone that is slow to answer must not forget what was deleted, nor leave parts of it behind
  await p.evaluate(async id => { for (const x of ['photos/p1', 'photos/p2', 'tracks/' + id + '-full']) fake.S[x] = '{}'; await contourHost.edit('runs/' + id, '{"ph":["p1","p2"],"cut":1}'); }, rid); await p.waitForTimeout(300);
  await p.evaluate(() => { fake.slow = 35; });
  ok('deleting', await p.evaluate(id => contourHost.drop(id), rid)); s = await disk();
  await p.evaluate(() => { fake.slow = 0; }); const dead = s['config/gone'].ids[rid];
  ok('the time and kind of it are remembered', dead && dead.ts && dead.kind && dead.sec, dead);
  ok('nothing of it is left', !Object.keys(s).some(k => k.includes(rid) || k === 'photos/p1' || k === 'photos/p2'), Object.keys(s).filter(k => k.includes(rid) || k.startsWith('photos/')));
  ok('it is gone, and stays gone', !s['runs/' + rid] && !s['tracks/' + rid] && s['config/gone'].ids[rid]);
  await p.evaluate(() => contourHost.look()); await p.waitForTimeout(800); s = await disk(); ok('also after another look', !s['runs/' + rid] && Object.keys(s).filter(k => k.startsWith('runs/')).length === 17);
  await p.evaluate(() => navigator.clipboard.writeText('hello')); ok('copying', await p.evaluate(() => fake.clip) === 'hello');
  await p.evaluate(() => navigator.share({ files: [new File(['abc'], 'a.gpx')] })); ok('sharing a file', await p.evaluate(() => fake.share.files[0].data) === 'YWJj');
  await p.evaluate(() => { location.hash = 'add'; }); await p.waitForTimeout(300);
  ok('nothing about Gmail or signing in', !/gmail|signed in/i.test(await p.evaluate(() => document.body.innerText)));
  await p.evaluate(() => { fake.none = true; document.querySelector('#hk-go').click(); }); await p.waitForTimeout(800);
  ok('explains what to do when Health is off', /Data Access/.test(await said()), await said());
  // the app was closed while a run was being shortened: the full track goes back
  const torn = await p.evaluate(() => { const S = fake.S, id = Object.keys(S).find(k => k.startsWith('tracks/')).slice(7), k = JSON.parse(S['tracks/' + id]); S['tracks/' + id + '-full'] = JSON.stringify({ ...k, o: {} }); S['tracks/' + id] = JSON.stringify({ ...k, t: k.t.slice(0, 50), h: k.h.slice(0, 50) }); S['config/trim'] = JSON.stringify({ id }); localStorage.disk = JSON.stringify(S); return { id, n: k.t.length }; });
  await p.reload(); await p.waitForTimeout(1500); s = await disk();
  ok('a half shortened run is whole again', s['tracks/' + torn.id].t.length === torn.n && !s['tracks/' + torn.id + '-full'] && !s['config/trim'], torn);
  // and one where the phone was full: neither the run nor its old track could be saved
  const ful = await p.evaluate(() => { const id = Object.keys(fake.S).filter(k => k.startsWith('runs/') && JSON.parse(fake.S[k]).kind === 'run').map(k => k.slice(5)).find(k => fake.S['tracks/' + k]); return { id, n: JSON.parse(fake.S['tracks/' + id]).t.length }; });
  await p.evaluate(id => { location.hash = 'run-' + id; }, ful.id); await p.waitForTimeout(400); await p.evaluate(id => contourHost.tools(id), ful.id); await p.evaluate(() => document.querySelector('#d-cut').click()); await p.waitForTimeout(300);
  await p.evaluate(() => { let n = 0; fake.full = x => x.startsWith('runs/') || /^tracks\/[^-]*$/.test(x) && n++ > 0; const e = document.querySelector('#tr-a'); e.value = 400; e.oninput({ target: e }); document.querySelector('#tr-s').click(); }); await p.waitForTimeout(700);
  s = await disk(); const half = s['tracks/' + ful.id].t.length; await p.reload(); await p.waitForTimeout(1500); s = await disk();
  ok('a full phone leaves nothing half shortened', half < ful.n && s['tracks/' + ful.id].t.length === ful.n && !s['tracks/' + ful.id + '-full'] && !s['config/trim'], { ful, half, now: s['tracks/' + ful.id].t.length });
  // closed while a corrected distance was being saved: the track fits the run again
  const shut = await p.evaluate(id => { const S = fake.S, k = JSON.parse(S['tracks/' + id]), r = JSON.parse(S['runs/' + id]); S['config/trim'] = JSON.stringify({ id, dist: 9000, sec: r.sec, q: [k.t.at(-1), k.d.at(-1)] }); S['tracks/' + id] = JSON.stringify({ ...k, d: k.d.map(x => Math.round(x * 1.5)) }); localStorage.disk = JSON.stringify(S); return k.d.at(-1); }, ful.id);
  await p.reload(); await p.waitForTimeout(1500); s = await disk();
  ok('a half saved correction is undone', Math.abs(s['tracks/' + ful.id].d.at(-1) - shut) < 3 && !s['config/trim'], [shut, s['tracks/' + ful.id].d.at(-1)]);
  // a distance corrected by an older version
  const old = await p.evaluate(() => { const S = fake.S, k = Object.keys(S).find(k => k.startsWith('runs/') && JSON.parse(S[k]).kind === 'walk'), r = JSON.parse(S[k]); r.dist = 3000; S[k] = JSON.stringify(r); delete S['config/agreed']; localStorage.disk = JSON.stringify(S); return k.slice(5); });
  await p.reload(); await p.waitForTimeout(2500); s = await disk();
  ok('the track follows a distance corrected long ago', Math.abs(s['tracks/' + old].d.at(-1) - 3000) < 5 && s['runs/' + old].dist === 3000 && s['config/agreed'], s['tracks/' + old] && s['tracks/' + old].d.at(-1));
  // while a backup is put back nothing else comes in
  ok('workouts wait for a backup', await p.evaluate(async () => { await contourHost.hold(true); let in1 = false; const m = contourHost.add(JSON.stringify(fake.work('walk', 70, 20, { move: 1, v: 1.4 })), 1, 1).then(() => { in1 = true; }); await new Promise(r => setTimeout(r, 400)); const before = in1; await contourHost.hold(false); await m; return !before && in1; }));
  // deleted workouts can come back when the owner asks for it
  ok('what was deleted is remembered', Object.keys(s['config/gone'].ids).length > 0);
  await p.evaluate(() => contourHost.revive()); await p.waitForTimeout(2500); s = await disk();
  ok('and comes back when asked', await p.evaluate(() => fake.forgot) && Object.entries(s).some(([k, v]) => k.startsWith('runs/') && v.kind === 'run' && Math.abs(v.ts - +rid.slice(1)) < 300), s['config/gone']);
  ok('no page errors', !errs.length, errs);
  await b.close(); srv.close(); console.log(bad ? bad + ' failed' : 'all passed'); process.exit(bad ? 1 : 0);
})();
