// Runs only inside the iPhone app. Gives the screens their storage, copying and sharing,
// and turns what HealthKit sends into Contour activities. Loaded before every other script.
(() => {
  // One workout from HealthKit, turned into the same shape Contour makes from a Health export.
  const perMin = L => L.map(([a, b, n]) => [a, b, Math.round(n / (b - a) * 6e4)]).filter(([a, b, q]) => b - a >= 2000 && b - a <= 9e5 && q > 70 && q < 260);
  const toAct = w => {
    const C = Core, info = { ...w.info }, d = info.dist || (w.legs || []).reduce((s, l) => s + (l.d || 0), 0); info.dist = d;
    if (info.hum != null) info.hum = info.hum > 100 ? info.hum / 100 : info.hum <= 1 ? info.hum * 100 : info.hum;
    const ev = w.ev || [], cut = ev.filter(e => e.lap && e.b - e.a < 1000).map(e => e.a).sort((a, b) => a - b), at = [info.t0, ...cut, info.t1];
    info.laps = (w.legs || []).length > 1 ? w.legs.map(l => ({ a: l.a, b: l.b })) : cut.length ? at.slice(1).map((b, i) => ({ a: at[i], b })) : ev.filter(e => e.b - e.a >= 1000).map(e => ({ a: e.a, b: e.b }));
    const h = w.hr.slice().sort((a, b) => a[0] - b[0]), who = [], legs = { who, n: 0, a: [], l: [], m: [], s: [] };
    for (const [a, b, m, src] of w.dist) {
      const l = (b - a) / 1000; if (!(l > 0 && l <= 900 && m / l > .4 && m / l < 12)) continue;
      let i = who.indexOf(src); if (i < 0) i = who.push(src) - 1; legs.a.push(a); legs.l.push(l); legs.m.push(m); legs.s.push(i); legs.n++;
    }
    const pts = w.route.map(([t, la, lo, e]) => ({ t, la, lo, e }));
    return C.build(info, pts, Float64Array.from(h, x => x[0]), Uint8Array.from(h, x => Math.min(255, x[1])), { legs, pow: w.pow.slice().sort((a, b) => a[0] - b[0]), steps: perMin(w.steps).sort((a, b) => a[0] - b[0]) });
  };
  // Phone, watch and other apps can all log the same night, so overlaps are merged before adding up.
  const toDays = q => {
    const days = {}, day = d => days[d] ||= {};
    for (const k of ['rhr', 'vo2']) for (const [d, v] of q[k] || []) day(d)[k] = k === 'vo2' ? Math.round(v * 10) / 10 : Math.round(v);
    const hv = {}; for (const [d, v] of q.hrv || []) (hv[d] ||= []).push(v); for (const d in hv) day(d).hrv = Math.round(hv[d].reduce((a, b) => a + b, 0) / hv[d].length);
    let end = 0, sum = 0, wake = ''; const S = {}, night = () => { if (sum) S[wake] = (S[wake] || 0) + sum; sum = 0; };
    for (const [a, b, d] of (q.sleep || []).slice().sort((a, b) => a[0] - b[0])) { if (end && a - end > 108e5) night(); const add = b - Math.max(a, end); if (add > 0) { sum += add; end = b; wake = d; } }
    night(); for (const d in S) if (!q.from || d >= q.from) day(d).sleep = Math.round(S[d] / 3600) / 1000;
    return days;
  };

  // in the background the app runs this file and core.js without any page
  if (typeof window === 'undefined') { globalThis.ContourHealth = { act: t => JSON.stringify(toAct(JSON.parse(t))) }; return; }

  const bridge = window.webkit && webkit.messageHandlers && webkit.messageHandlers.contour;
  if (!bridge) return;
  const call = async (op, o = {}) => bridge.postMessage({ op, ...o });
  const fail = e => { const x = Error(String(e && e.message || e)); x.code = 'internal'; return x; };

  // ---------- storage: small documents are kept in memory, tracks and photos are read when needed ----------
  const HEAVY = /^(tracks|photos)\//, mem = new Map(), docs = new Map(), cols = new Map();
  // right after the iPhone was started the files cannot be read yet: then it is tried again
  const all = () => call('all').catch(() => new Promise(r => setTimeout(r, 5000)).then(all));
  const first = all().then(s => { for (const [p, t] of Object.entries(JSON.parse(s))) mem.set(p, JSON.parse(t)); });
  const copy = v => v === undefined ? undefined : JSON.parse(JSON.stringify(v));
  const snap = p => ({ id: p.split('/')[1], exists: mem.has(p), data: () => copy(mem.get(p)), metadata: { fromCache: false } });
  const list = c => ({ docs: [...mem.keys()].filter(p => p.startsWith(c + '/')).map(snap), metadata: { fromCache: false } });
  const late = new Map();
  const tell = p => {
    for (const f of docs.get(p) || []) setTimeout(() => f(snap(p)));
    const c = p.split('/')[0]; if (!cols.has(c)) return;
    clearTimeout(late.get(c)); late.set(c, setTimeout(() => { for (const f of cols.get(c)) f(list(c)); }, 60));
  };
  const listen = (map, key, f, now, err) => {
    if (!map.has(key)) map.set(key, new Set()); map.get(key).add(f);
    first.then(() => f(now()), e => err && err(fail(e))); return () => map.get(key).delete(f);
  };
  const doc = p => ({
    id: p.split('/')[1],
    async get() {
      await first; if (!HEAVY.test(p)) return snap(p);
      let t; try { t = await call('get', { path: p }); } catch (e) { throw fail(e); }
      return { id: p.split('/')[1], exists: !!t, data: () => t ? JSON.parse(t) : undefined, metadata: { fromCache: false } };
    },
    async set(v) {
      await first; const t = JSON.stringify(v); try { await call('set', { path: p, text: t }); } catch (e) { throw fail(e); }
      if (!HEAVY.test(p)) { mem.set(p, JSON.parse(t)); tell(p); }
    },
    async delete() { await first; try { await call('del', { path: p }); } catch (e) { throw fail(e); } if (mem.delete(p)) tell(p); },
    onSnapshot: (f, err) => listen(docs, p, f, () => snap(p), err)
  });
  const db = { doc, collection: c => ({ onSnapshot: (f, err) => listen(cols, c, f, () => list(c), err) }) };
  window.claude = { use: async n => n === 'db' ? db : null };

  // ---------- copying and sharing ----------
  const put = (k, v) => Object.defineProperty(navigator, k, { value: v, configurable: true });
  put('clipboard', { writeText: t => call('copy', { text: String(t) }), readText: () => call('paste') });
  put('canShare', () => true);
  const b64 = f => new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(String(r.result).split(',')[1] || ''); r.onerror = () => no(r.error); r.readAsDataURL(f); });
  let sharing = 0;
  put('share', async o => { sharing++; try {
    const files = await Promise.all([...(o.files || [])].map(async f => ({ name: f.name, data: await b64(f) })));
    const done = await call('share', { text: o.text || '', url: o.url || '', files });
    if (!done) throw new DOMException('Share cancelled', 'AbortError');
  } finally { sharing--; } });

  // ---------- Apple Health ----------
  let app = null, ready = false, state = 'Contour has not looked yet.', running = false, more = false, tally = null;
  const show = t => { state = t; call('status', { text: t }).catch(() => {}); const e = document.getElementById('hk-m'); if (e) e.textContent = t; };
  const sync = async loud => {
    if (!app && loud) show('Looking in Apple Health…');
    if (running && loud) { more = true; show('Looking in Apple Health…'); } if (!app || running) return; running = true; tally = { neu: [], up: 0, bad: 0, open: false }; const b = document.getElementById('hk-go'); if (b) b.disabled = true;
    if (loud) show('Looking in Apple Health…');
    try {
      const r = JSON.parse(await call('sync')), n = tally.neu.length; tally.bad += r.missed || 0;
      show(r.locked ? 'Unlock your iPhone and open Contour again. Apple Health is locked while the phone is.'
        : r.error ? 'Apple Health could not be read. ' + r.error
        : !r.found ? 'No workouts found. If you have some, open Settings, Health, Data Access & Devices, Contour, and turn everything on.'
        : (n ? `${n} new ${n === 1 ? 'activity' : 'activities'} added.` : tally.up ? 'Your latest workout was updated.' : 'Up to date.') + (tally.bad ? ` ${tally.bad} could not be read. Contour tries again next time.` : ''));
      if (n) app.say(app.added(tally.neu));
    } catch (e) { show('Apple Health could not be read. Close Contour and open it again.'); }
    finally { app.redraw(); running = false; if (b) b.disabled = false; if (more) { more = false; setTimeout(sync, 1000); } }
  };
  // what reads a document, changes it and writes it back goes one after the other, so no change is written over another
  const turns = new Map();
  const turn = (p, f) => { const t = (turns.get(p) || Promise.resolve()).catch(() => {}).then(f); turns.set(p, t); const end = () => { if (turns.get(p) === t) turns.delete(p); }; t.then(end, end); return t; };
  window.contourHost = {
    turn,
    ready(a) { app = a; first.then(async () => { await app.mend().catch(() => {}); ready = true; sync(); }); },
    // called by the app for each workout, newest first. Answers true once it is saved.
    async add(text, i, n) {
      try {
        const [w, id] = await app.add(toAct(JSON.parse(text)));
        if (w === 'new') tally.neu.push(app.run(id)); else if (w === 'up') tally.up++;
        if (n > 5) { show(`Bringing in your workouts, ${i} of ${n}. You can use Contour meanwhile.`); if (i % 10 === 0) app.redraw(); }
        return true;
      } catch (e) { console.error(e); tally.bad++; return false; }
    },
    async days(text) { try { await app.days(toDays(JSON.parse(text))); return true; } catch (e) { return false; } },
    // the native screens change a document through here, so both sides stay the same
    save: (p, t) => turn(p, async () => { await db.doc(p).set(JSON.parse(t)); return true; }),
    // only when it is still what the app has read, else the app reads it again
    async hold(on) { await app.hold(on); return true; },
    swap: (p, was, t) => turn(p, async () => { if (app) app.still(); if (await call('get', { path: p }) !== was) return false; await db.doc(p).set(JSON.parse(t)); return true; }),
    edit: (p, t) => turn(p, async () => {
      const s = await db.doc(p).get(); if (!s.exists) return false; const o = { ...s.data() }, c = JSON.parse(t); for (const k in c) if (c[k] === null) delete o[k]; else o[k] = c[k];
      await db.doc(p).set(o); return true;
    }),
    async remove(p) { await db.doc(p).delete(); return true; },
    // the owner's comments go along when an activity continues under another name
    async talk(from, to) {
      const read = async p => (await db.doc(p).get()).data()?.list || [], a = await read('talk/' + from); if (!a.length) return;
      await db.doc('talk/' + to).set({ list: [...await read('talk/' + to), ...a].sort((x, y) => x.at - y.at) }); await db.doc('talk/' + from).delete();
    },
    async drop(id) { try { await app.drop(id); return true; } catch (e) { return false; } },
    // opens the sheet with the tools of an activity, and tells the app when it is closed again
    async tools(id, temp) {
      if (temp) window.contourTemp = temp;
      // the list waits while workouts come in, so what the app changed since then is fetched first
      if (app) await app.fresh(id).catch(() => {});
      const ed = document.getElementById('d-ed'); let last = null;
      for (let i = 0; i < 60 && !(app && app.open() === id && location.hash === '#run-' + id); i++) await new Promise(r => setTimeout(r, 50));
      if (!app || app.open() !== id) return false;
      if (ed.hidden) document.getElementById('d-more').click();
      const tap = e => { last = e.target; }; document.addEventListener('click', tap, true);
      const o = new MutationObserver(() => {
        if (!ed.hidden) return; o.disconnect(); document.removeEventListener('click', tap, true);
        const back = () => call('at', { text: 'tools-done' }).catch(() => {});
        if (!last || !last.closest('#d-x2') || last.closest('#d-full,#d-cut,#d-tr')) return void setTimeout(back, 500);
        // a picture, a file or the name of a route goes on after the sheet has closed: back once nothing of it is on screen
        const note = document.getElementById('note'); let calm = 0;
        const t = setInterval(() => {
          calm = sharing || !note.hidden || !ed.hidden || document.querySelector('.phv,.as') ? 0 : calm + 1;
          if (calm > 3) { clearInterval(t); back(); }
        }, 250);
      });
      o.observe(ed, { attributes: true, attributeFilter: ['hidden'] }); return true;
    },
    // reads every workout again, for those that were deleted before
    async again() { await call('again'); sync(true); },
    async revive() { await db.doc('config/gone').set({ ids: {} }); await this.again(); return true; },
    async look() { await sync(true); return true; },
    // the app came back to the front
    wake() { if (running) more = true; else if (ready) sync(); }
  };
  document.documentElement.classList.add('native');
  addEventListener('hashchange', () => call('at', { text: location.hash.slice(1) || 'runs' }).catch(() => {}));
  document.addEventListener('DOMContentLoaded', () => { show(state); const b = document.getElementById('hk-go'); if (b) b.onclick = () => sync(true); });
})();
