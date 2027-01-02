// Pure logic: reading Apple Health / GPX / TCX files and the running maths. No page code here.
globalThis.Core = (() => {
  const MI = 1609.344;
  const BEST = [['400 m', 400], ['Half mile', MI / 2], ['1 km', 1000], ['1 mile', MI], ['2 mile', MI * 2], ['5K', 5000], ['10K', 10000], ['15K', 15000], ['10 mile', MI * 10], ['20K', 20000], ['Half marathon', 21097.5], ['Marathon', 42195]];

  // Apple writes "2026-12-25 06:25:10 +0200"
  const ms = s => Date.parse(s.length > 20 && s[10] === ' ' ? s.slice(0, 10) + 'T' + s.slice(11, 19) + s.slice(20, 23) + ':' + s.slice(23, 25) : s);
  const pad = n => String(n).padStart(2, '0');
  const localDay = d => d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate());
  const localTime = d => pad(d.getHours()) + ':' + pad(d.getMinutes());
  const when = (t, tz) => { if (tz) try { const x = new Date(t).toLocaleString('sv-SE', { timeZone: tz, hour12: false }); if (/^\d{4}-\d\d-\d\d \d\d:\d\d/.test(x)) return [x.slice(0, 10), x.slice(11, 16)]; } catch (e) { } const d = new Date(t); return [localDay(d), localTime(d)]; };
  const unesc = s => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&');
  const attr = (tag, name) => {
    const k = ' ' + name + '="', i = tag.indexOf(k);
    if (i < 0) return '';
    const a = i + k.length;
    return tag.slice(a, tag.indexOf('"', a));
  };

  // ---------- Zip, read from disk in slices so a huge export never sits in memory ----------
  async function zipEntries(file) {
    const tailAt = Math.max(0, file.size - 66000);
    const tail = new DataView(await file.slice(tailAt).arrayBuffer());
    let e = -1;
    for (let i = tail.byteLength - 22; i >= 0; i--) if (tail.getUint32(i, true) === 0x06054b50) { e = i; break; }
    if (e < 0) throw Error('That file is cut off. Save it again and choose the new copy.');
    let count = tail.getUint16(e + 10, true), size = tail.getUint32(e + 12, true), at = tail.getUint32(e + 16, true);
    if (at === 0xffffffff || count === 0xffff || size === 0xffffffff) {
      const loc = e - 20;
      if (loc < 0 || tail.getUint32(loc, true) !== 0x07064b50) throw Error('That file could not be read. Save it again and choose the new copy.');
      const z = Number(tail.getBigUint64(loc + 8, true));
      const v = new DataView(await file.slice(z, z + 56).arrayBuffer());
      count = Number(v.getBigUint64(32, true)); size = Number(v.getBigUint64(40, true)); at = Number(v.getBigUint64(48, true));
    }
    const cd = new DataView(await file.slice(at, at + size).arrayBuffer()), out = new Map(), td = new TextDecoder();
    for (let p = 0, n = 0; n < count && p + 46 <= cd.byteLength; n++) {
      const method = cd.getUint16(p + 10, true), nl = cd.getUint16(p + 28, true), xl = cd.getUint16(p + 30, true), cl = cd.getUint16(p + 32, true);
      let csize = cd.getUint32(p + 20, true), usize = cd.getUint32(p + 24, true), off = cd.getUint32(p + 42, true);
      const name = td.decode(new Uint8Array(cd.buffer, p + 46, nl));
      for (let x = p + 46 + nl, end = x + xl; x + 4 <= end;) {
        const id = cd.getUint16(x, true), len = cd.getUint16(x + 2, true);
        if (id === 1) {
          let q = x + 4;
          if (usize === 0xffffffff) { usize = Number(cd.getBigUint64(q, true)); q += 8; }
          if (csize === 0xffffffff) { csize = Number(cd.getBigUint64(q, true)); q += 8; }
          if (off === 0xffffffff) off = Number(cd.getBigUint64(q, true));
        }
        x += 4 + len;
      }
      out.set(name, { name, method, csize, off });
      p += 46 + nl + xl + cl;
    }
    return out;
  }
  function slices(file, from, to, tick) {
    let p = from;
    return new ReadableStream({
      async pull(c) {
        if (p >= to) return c.close();
        const n = Math.min(to, p + 524288);
        c.enqueue(new Uint8Array(await file.slice(p, n).arrayBuffer()));
        p = n; tick && tick((p - from) / (to - from));
      }
    }, { highWaterMark: 1 });
  }
  async function openEntry(file, en, tick) {
    const h = new DataView(await file.slice(en.off, en.off + 30).arrayBuffer());
    const at = en.off + 30 + h.getUint16(26, true) + h.getUint16(28, true);
    const s = slices(file, at, at + en.csize, tick);
    if (en.method === 0) return s;
    if (typeof DecompressionStream === 'undefined') throw Error('This needs iOS 16.4 or newer. Update iOS, then try again.');
    return s.pipeThrough(new DecompressionStream('deflate-raw'));
  }
  async function peek(st) { const r = st.getReader(), d = new TextDecoder(); let t = ''; while (t.length < 20000) { const { done, value } = await r.read(); if (done) break; t += d.decode(value, { stream: true }); } r.cancel().catch(() => { }); return t; }
  async function entryText(file, en) { return new Response(await openEntry(file, en)).text(); }

  // ---------- Apple Health export.xml ----------
  const Q = 'HKQuantityTypeIdentifier';
  const KIND = { Running: 'run', Walking: 'walk', Hiking: 'hike', Cycling: 'ride', Swimming: 'swim', Soccer: 'soccer', TraditionalStrengthTraining: 'strength', FunctionalStrengthTraining: 'strength', CoreTraining: 'strength' };
  async function readHealth(stream, since) {
    // Start at a local midnight. Daily numbers look back further, so the first day kept is a whole one.
    let first = '', back = 0;
    if (since) { const d = new Date(since); d.setHours(0, 0, 0, 0); since = +d; first = localDay(d); back = since - 36 * 36e5; }
    const dec = new TextDecoder(), rd = stream.getReader();
    let root = false, whole = false, buf = '', cap = 1 << 16, n = 0, T = new Float64Array(cap), H = new Uint8Array(cap), w = null, dc = 1 << 14, dn = 0, DA = new Float64Array(dc), DL = new Float32Array(dc), DM = new Float32Array(dc), DS = new Uint8Array(dc);
    const who = [], workouts = [], days = {}, sleep = [], pow = [], steps = [];
    const day = s => days[s.slice(0, 10)] || (days[s.slice(0, 10)] = {});
    const token = g => {
      if (g.startsWith('<Record ')) {
        const type = attr(g, 'type'), s = attr(g, 'startDate');
        if (!s) return;
        if (type === Q + 'HeartRate') {
          const t = ms(s); if (t < since) return;
          if (n === cap) { cap *= 2; const a = new Float64Array(cap), b = new Uint8Array(cap); a.set(T); b.set(H); T = a; H = b; }
          T[n] = t; H[n++] = Math.round(+attr(g, 'value'));
        } else if (type === Q + 'DistanceWalkingRunning') {   // only stretches quick enough to be part of a workout
          const a = ms(s); if (a < since) return; const l = (ms(attr(g, 'endDate')) - a) / 1000, m = +attr(g, 'value') * unit(attr(g, 'unit')); if (!(l > 0 && l <= 900 && m / l > .4 && m / l < 12)) return;
          if (dn === dc) { dc *= 2; const c = [new Float64Array(dc), new Float32Array(dc), new Float32Array(dc), new Uint8Array(dc)]; [DA, DL, DM, DS].forEach((x, i) => c[i].set(x)); [DA, DL, DM, DS] = c; }
          const nm = unesc(attr(g, 'sourceName')).slice(0, 60) || attr(g, 'device'); let i = who.indexOf(nm); if (i < 0) i = who.length < 250 ? who.push(nm) - 1 : 250;
          DA[dn] = a; DL[dn] = l; DM[dn] = m; DS[dn++] = i;
        } else if (type === Q + 'RunningPower') {
          const t = ms(s), v = +attr(g, 'value'); if (t >= since && v > 0) pow.push([t, v]);
        } else if (type === Q + 'StepCount') {          // only stretches dense enough to be part of a run or brisk walk
          const a = ms(s); if (a < since) return; const b = ms(attr(g, 'endDate')), v = +attr(g, 'value'), q = v / (b - a) * 6e4; if (b - a >= 2000 && b - a <= 9e5 && q > 70 && q < 260) steps.push([a, b, Math.round(q)]);
        } else if (type === Q + 'RestingHeartRate' || type === Q + 'VO2Max' || type === Q + 'HeartRateVariabilitySDNN') {
          if (ms(s) < back) return;
          const v = +attr(g, 'value'), d = day(s);
          if (type === Q + 'RestingHeartRate') d.rhr = Math.round(v);
          else if (type === Q + 'VO2Max') d.vo2 = Math.round(v * 10) / 10;
          else { d._h = (d._h || 0) + v; d._n = (d._n || 0) + 1; d.hrv = Math.round(d._h / d._n); }
        } else if (type === 'HKCategoryTypeIdentifierSleepAnalysis') {
          const e = attr(g, 'endDate');
          if (attr(g, 'value').includes('Asleep') && ms(s) >= back) sleep.push([ms(s), ms(e), e.slice(0, 10)]);
        }
      } else if (g.startsWith('<Workout ')) {
        const s = attr(g, 'startDate'), u = attr(g, 'durationUnit');
        w = { t0: ms(s), t1: ms(attr(g, 'endDate')), day: s.slice(0, 10), tz: '', kind: KIND[attr(g, 'workoutActivityType').replace('HKWorkoutActivityType', '')] || 'other', from: unesc(attr(g, 'sourceName')).slice(0, 60), sec: +attr(g, 'duration') * (u === 'min' ? 60 : u === 'hr' ? 3600 : 1), dist: 0, routes: [], ev: [], legs: [], leg: null };
        const td = +attr(g, 'totalDistance'); if (td) w.dist = td * unit(attr(g, 'totalDistanceUnit'));
        const en = +attr(g, 'totalEnergyBurned'); if (en > 0) w.cal = en * (attr(g, 'totalEnergyBurnedUnit') === 'kJ' ? .239 : 1); if (/\/>\s*$/.test(g)) endW();
      } else if (w) {
        if (g.startsWith('</Workout>')) endW();
        else if (g.startsWith('<WorkoutActivity ')) {       // the parts of a workout built from warm up, repeats and cool down
          const l = { a: ms(attr(g, 'startDate')), b: ms(attr(g, 'endDate')) }; if (l.b > l.a) w.legs.push(l); w.leg = /\/>\s*$/.test(g) ? null : l;
        } else if (g.startsWith('</WorkoutActivity')) w.leg = null;
        else if (g.startsWith('<WorkoutEvent ')) {
          const ty = attr(g, 'type'), a = ms(attr(g, 'date')), u = attr(g, 'durationUnit'), s = +attr(g, 'duration') * (u === 'min' ? 60 : u === 'hr' ? 3600 : 1) || 0;
          if (a > 0 && /EventType(Lap|Segment)$/.test(ty)) w.ev.push({ a, b: a + s * 1000, lap: ty.endsWith('Lap') });
        } else if (g.startsWith('<WorkoutStatistics ') && w.leg) {
          const ty = attr(g, 'type'); if (ty.startsWith(Q + 'Distance')) w.leg.d = +attr(g, 'sum') * unit(attr(g, 'unit')) || 0; else if (ty === Q + 'ActiveEnergyBurned') w.leg.c = +attr(g, 'sum') * (attr(g, 'unit') === 'kJ' ? .239 : 1) || 0; else if (ty === Q + 'HeartRate') w.leg.h = Math.round(+attr(g, 'average')) || 0;
        } else if (g.startsWith('<WorkoutStatistics ')) {
          const ty = attr(g, 'type');
          if (ty.startsWith(Q + 'Distance')) w.dist = +attr(g, 'sum') * unit(attr(g, 'unit')) || w.dist;
          else if (ty === Q + 'ActiveEnergyBurned') w.cal = +attr(g, 'sum') * (attr(g, 'unit') === 'kJ' ? .239 : 1) || w.cal;
          else if (ty === Q + 'HeartRate') { w.hr = Math.round(+attr(g, 'average')) || undefined; w.max = Math.round(+attr(g, 'maximum')) || undefined; }
        } else if (g.startsWith('<MetadataEntry ') && attr(g, 'key') === 'HKTimeZone') w.tz = attr(g, 'value');
        else if (g.startsWith('<MetadataEntry ') && attr(g, 'key') === 'HKElevationAscended') {
          const [v, un] = attr(g, 'value').split(' '); w.elev = +v * (un === 'cm' ? .01 : un === 'ft' ? .3048 : 1);
        } else if (g.startsWith('<MetadataEntry ') && attr(g, 'key') === 'HKWeatherTemperature') {
          const [v, un] = attr(g, 'value').split(' '); if (v !== '' && isFinite(+v)) w.temp = /F/i.test(un || '') ? (+v - 32) / 1.8 : /^K/.test(un || '') ? +v - 273.15 : +v;
        } else if (g.startsWith('<MetadataEntry ') && attr(g, 'key') === 'HKWeatherHumidity') {
          const v = parseFloat(attr(g, 'value')); if (v > 0) w.hum = v > 100 ? v / 100 : v <= 1 ? v * 100 : v;      // Health writes 71% as 7100
        } else if (g.startsWith('<FileReference ')) w.routes.push(unesc(attr(g, 'path')));
      }
    };
    const endW = () => { [w.day, w.time] = when(w.t0, w.tz);
      if (!w.dist) w.dist = w.legs.reduce((s, l) => s + (l.d || 0), 0); if (!w.cal) w.cal = w.legs.reduce((s, l) => s + (l.c || 0), 0) || undefined; if (!w.hr && w.legs.length === 1) w.hr = w.legs[0].h || undefined;
      const cut = w.ev.filter(e => e.lap && e.b - e.a < 1000).map(e => e.a).sort((a, b) => a - b), at = [w.t0, ...cut, w.t1];
      w.laps = w.legs.length > 1 ? w.legs.map(l => ({ a: l.a, b: l.b })) : cut.length ? at.slice(1).map((b, i) => ({ a: at[i], b })) : w.ev.filter(e => e.b - e.a >= 1000).map(e => ({ a: e.a, b: e.b }));
      delete w.ev; delete w.legs; delete w.leg;
      if (w.t0 >= since) workouts.push(w); w = null; };
    for (;;) {
      const { done, value } = await rd.read();
      buf += done ? dec.decode() : dec.decode(value, { stream: true });
      let i = buf.indexOf('<');
      while (i >= 0) {
        const j = buf.indexOf('<', i + 1);
        if (j < 0) break;
        const c = buf.charCodeAt(i + 1);              // only R, W, M, F and "/" tags matter
        if (c === 72 && !root && buf.startsWith('<HealthData', i)) root = true;
        if (c === 82 || w || c === 87) token(buf.slice(i, j));
        i = j;
      }
      buf = i < 0 ? '' : buf.slice(i);
      if (done) { whole = buf.startsWith('</HealthData>'); if (buf && !whole) token(buf); break; }
    }
    // Phone, watch and other apps can all log the same night: merge overlaps before adding up.
    sleep.sort((a, b) => a[0] - b[0]);
    let end = 0, sum = 0, wake = '';
    const night = () => { if (sum) { const o = days[wake] || (days[wake] = {}); o._s = (o._s || 0) + sum; } sum = 0; };
    for (const [a, b, d] of sleep) { if (end && a - end > 108e5) night(); const add = b - Math.max(a, end); if (add > 0) { sum += add; end = b; wake = d; } }
    night();
    for (const d of Object.values(days)) { if (d._s) d.sleep = Math.round(d._s / 3600) / 1000; delete d._s; delete d._h; delete d._n; }
    for (const d in days) if (d < first) delete days[d];
    // Heart rate has to be in time order for the lookups below.
    let ok = true; for (let i = 1; i < n; i++) if (T[i] < T[i - 1]) { ok = false; break; }
    T = T.subarray(0, n); H = H.subarray(0, n);
    if (!ok) { const ix = Uint32Array.from({ length: n }, (_, i) => i).sort((a, b) => T[a] - T[b]); T = Float64Array.from(ix, i => T[i]); H = Uint8Array.from(ix, i => H[i]); }
    pow.sort((a, b) => a[0] - b[0]); steps.sort((a, b) => a[0] - b[0]);
    return { workouts, days, T, H, root, whole, pow, steps, legs: { who, n: dn, a: DA, l: DL, m: DM, s: DS } };
  }
  const unit = u => u === 'mi' ? MI : u === 'm' ? 1 : u === 'ft' ? .3048 : u === 'yd' ? .9144 : 1000;
  const lower = (A, x) => { let a = 0, b = A.length; while (a < b) { const m = (a + b) >> 1; A[m] < x ? a = m + 1 : b = m; } return a; };

  // ---------- GPX and TCX ----------
  // Regex, not DOMParser: a long run is a 1 MB+ file and there can be hundreds.
  function gpxPoints(x) {
    const out = [], re = /<trkpt\b([^>]*)>([\s\S]*?)<\/trkpt>/g; let m;
    while (m = re.exec(x)) {
      const g = k => { const q = new RegExp('<(?:\\w+:)?' + k + '>\\s*([^<\\s]+)').exec(m[2]); return q && q[1]; };
      const t = g('time'); if (!t) continue;
      const a = ' ' + m[1].replace(/'/g, '"').trim();
      out.push({ t: Date.parse(t), la: +attr(a, 'lat'), lo: +attr(a, 'lon'), e: g('ele') == null ? null : +g('ele'), h: +g('hr') || null, c: +(g('cad') || g('RunCadence')) || null, w: +(g('power') || g('PowerInWatts') || g('Watts')) || null });
    }
    return out;
  }
  function tcxPoints(x) {
    const out = [], re = /<Trackpoint>([\s\S]*?)<\/Trackpoint>/g; let m;
    while (m = re.exec(x)) {
      const g = k => { const q = new RegExp('<(?:\\w+:)?' + k + '>\\s*([^<\\s]+)').exec(m[1]); return q && q[1]; };
      const h = /<HeartRateBpm[^>]*>\s*<Value>\s*(\d+)/.exec(m[1]), t = g('Time'); if (!t) continue;
      out.push({ t: Date.parse(t), la: g('LatitudeDegrees') == null ? null : +g('LatitudeDegrees'), lo: g('LongitudeDegrees') == null ? null : +g('LongitudeDegrees'), e: g('AltitudeMeters') == null ? null : +g('AltitudeMeters'), h: h ? +h[1] : null, c: +(g('RunCadence') || g('Cadence')) || null, w: +g('Watts') || null, d: g('DistanceMeters') == null ? null : +g('DistanceMeters') });
    }
    return out;
  }

  // Laps the watch wrote down: where each began and ended, with its own distance and time when given
  function tcxLaps(x) {
    const out = [], re = /<Lap\b([^>]*)>([\s\S]*?)<\/Lap>/g; let m;
    while (m = re.exec(x)) {
      const head = m[2].split('<Track>')[0], n = k => +(new RegExp('<' + k + '>\\s*([\\d.]+)').exec(head) || [])[1] || 0, ts = [...m[2].matchAll(/<Time>\s*([^<\s]+)/g)], a = Date.parse(attr(' ' + m[1].trim(), 'StartTime')) || (ts[0] && Date.parse(ts[0][1])), end = ts.length ? Date.parse(ts.at(-1)[1]) : 0, s = n('TotalTimeSeconds');
      const h = /<AverageHeartRateBpm[^>]*>\s*<Value>\s*(\d+)/.exec(head); if (a) out.push({ a, b: end || a + s * 1000, s, d: n('DistanceMeters'), h: h ? +h[1] : 0 });
    }
    out.forEach((l, i) => { if (out[i + 1] && out[i + 1].a > l.a) l.b = out[i + 1].a; });
    return out;
  }
  // A file split into tracks counts as laps only when they follow on without a break. Breaks are pauses.
  function gpxLaps(x) {
    const q = (x.match(/<trkseg>[\s\S]*?<\/trkseg>/g) || []).map(s => { const t = [...s.matchAll(/<time>\s*([^<\s]+)/g)]; return t.length > 1 ? { a: Date.parse(t[0][1]), b: Date.parse(t.at(-1)[1]) } : null; }).filter(Boolean);
    return q.length > 2 && q.every((l, i) => !i || l.a - q[i - 1].b >= 0 && l.a - q[i - 1].b < 6000) ? q.map((l, i) => ({ a: l.a, b: q[i + 1] ? q[i + 1].a : l.b })) : [];
  }
  // Watches also mark every mile and every kilometre by themselves. Those say nothing the splits don't, so only real laps stay.
  function realLaps(L, pts) {
    L = L.filter(l => l.b - l.a >= 5000).sort((a, b) => a.a - b.a || a.b - b.b); if (L.length < 2 || !pts.length) return [];
    const T = pts.map(p => p.t), at = (t, f) => { const i = lower(T, t); if (i <= 0) return pts[0][f]; if (i >= T.length) return pts.at(-1)[f]; return pts[i - 1][f] + (pts[i][f] - pts[i - 1][f]) * (t - T[i - 1]) / (T[i] - T[i - 1] || 1); }, end = T.at(-1);
    for (const l of L) l.D = l.d || (at(l.b, 'D') - at(l.a, 'D') || 0);
    for (const u of [1000, MI]) {
      const ch = []; let pos = L[0].a;
      for (;;) { const l = L.find(x => !ch.includes(x) && Math.abs(x.a - pos) < 4000 && Math.abs(x.D - u) / u < .035); if (!l) break; ch.push(l); pos = l.b; }
      if (!ch.length) continue;
      const rest = L.filter(x => !ch.includes(x) && Math.abs(x.a - pos) < 4000), tail = rest.find(x => x.D < u && Math.abs(x.b - end) < 20000);
      if (ch.length > 1 || !rest.length || tail) L = L.filter(x => !ch.includes(x) && x !== tail); if (L.length < 2) return [];
    }
    const out = []; for (const l of L) if (!out.length || l.a >= out.at(-1).b - 2000) out.push(l);
    if (out.length < 2 || out.length > 99) return [];
    return out.map(l => {
      const i = lower(T, l.a), j = Math.max(i, lower(T, l.b)), hs = pts.slice(i, j + 1).map(p => p.h).filter(Boolean), up = pts.slice(i, j + 1).filter(p => p.e != null), mv = at(l.b, 'M') - at(l.a, 'M');
      return { at: Math.max(0, Math.round((l.a - T[0]) / 1000)), end: Math.max(0, Math.round((l.b - T[0]) / 1000)), sec: Math.round(l.s || (mv > 0 ? mv : (l.b - l.a) / 1000)), dist: Math.round(l.D), hr: l.h || (hs.length ? Math.round(hs.reduce((a, b) => a + b, 0) / hs.length) : 0), net: up.length > 1 ? Math.round(up.at(-1).e - up[0].e) : null };
    }).filter(l => l.sec > 0);
  }

  // ---------- One activity from raw points ----------
  // A treadmill run has no map, but Health keeps the distance bit by bit. One device's record is used, the watch first.
  function legPoints(info, L, T, H, pts) {
    const by = new Map(), rank = i => (L.who[i] === info.from ? 3 : 0) + (/watch|שעון/i.test(L.who[i]) ? 2 : /phone|אייפון/i.test(L.who[i]) ? 0 : 1);
    if (!L.sorted) { L.sorted = Uint32Array.from({ length: L.n }, (_, i) => i).sort((a, b) => L.a[a] - L.a[b]); L.at = Float64Array.from(L.sorted, i => L.a[i]); }
    for (let k = lower(L.at, info.t0 - 9e5); k < L.n && L.at[k] < info.t1; k++) {
      const i = L.sorted[k], a = Math.max(info.t0, L.a[i]), b = Math.min(info.t1, L.a[i] + L.l[i] * 1000); if (b <= a) continue;
      let g = by.get(L.s[i]); if (!g) by.set(L.s[i], g = { s: L.s[i], d: 0, x: [], end: 0 });
      const c = Math.max(a, g.end); if (b - c < 500) continue; const m = L.m[i] * (b - c) / (L.l[i] * 1000); g.x.push([c, b, g.d, g.d += m]); g.end = b;
    }
    const all = [...by.values()], most = Math.max(0, ...all.map(g => g.d)), g = all.filter(g => g.d >= .7 * (info.dist || most)).sort((a, b) => rank(b.s) - rank(a.s) || b.d - a.d)[0];
    if (!g || g.d < 100 || g.x.length < 3) return pts;
    const near = t => { let i = lower(T, t); if (i > 0 && (i === T.length || t - T[i - 1] < T[i] - t)) i--; return i < T.length && Math.abs(T[i] - t) < 20000 ? H[i] : null; };
    let k = 0; const at = t => { while (k < g.x.length - 1 && g.x[k][1] < t) k++; const [a, b, d, e] = g.x[k]; return t <= a ? d : t >= b ? e : d + (e - d) * (t - a) / (b - a); };
    const own = []; for (const [a, b] of g.x) own.push({ t: a, h: near(a) }, { t: b, h: near(b) });
    const out = []; for (const p of pts.concat(own).sort((a, b) => a.t - b.t)) if (!out.length || p.t - out.at(-1).t >= 500) out.push({ ...p, d: at(p.t) });
    return out;
  }
  const hav = (a, b) => { const r = Math.PI / 180, x = (b.lo - a.lo) * r * Math.cos((a.la + b.la) / 2 * r), y = (b.la - a.la) * r; return Math.hypot(x, y) * 6371008.8; };
  function build(info, pts, T, H, more) {
    const r = { day: info.day, time: info.time || '', ts: Math.round((info.t0 || 0) / 1000) || undefined, kind: info.kind, title: info.title || '', from: info.from || '', sec: Math.round(info.sec || 0), dist: Math.round(info.dist || 0) };
    pts = (pts || []).filter(p => p.t > 0).sort((a, b) => a.t - b.t);
    if (T && pts.length) for (const p of pts) if (!p.h) { let i = lower(T, p.t); if (i > 0 && (i === T.length || p.t - T[i - 1] < T[i] - p.t)) i--; if (i < T.length && Math.abs(T[i] - p.t) < 20000) p.h = H[i]; }
    if (!pts.length && T) for (let i = lower(T, info.t0); i < T.length && T[i] <= info.t1; i++) pts.push({ t: T[i], h: H[i] });
    if (more && more.legs && info.t1 && /run|walk|hike/.test(info.kind) && !pts.some(p => p.la != null || p.d != null)) pts = legPoints(info, more.legs, T, H, pts);
    if (more && pts.length) {
      const P = more.pow || [], S = more.steps || []; let i = 0, a = 0; while (a < S.length && S[a][0] < pts[0].t - 9e5) a++; { let x = 0, y = P.length; while (x < y) { const m = (x + y) >> 1; P[m][0] < pts[0].t - 15000 ? x = m + 1 : y = m; } i = x; }
      for (const p of pts) {
        if (P.length && !p.w) { while (i + 1 < P.length && Math.abs(P[i + 1][0] - p.t) <= Math.abs(P[i][0] - p.t)) i++; if (i < P.length && Math.abs(P[i][0] - p.t) < 15000) p.w = P[i][1]; }
        if (S.length && !p.c) { let b = null; while (a < S.length && S[a][0] < p.t - 9e5) a++; for (let k = a; k < S.length && S[k][0] <= p.t; k++) if (S[k][1] >= p.t && (!b || S[k][1] - S[k][0] < b[1] - b[0])) b = S[k]; if (b) p.c = b[2]; }
      }
    }
    const gps = pts.filter(p => p.la != null && p.lo != null).length > 5;
    if (gps) {                                        // drop points no runner could have reached in the time
      pts = pts.filter(p => p.la != null && p.lo != null);
      const lim = info.kind === 'ride' ? 30 : info.kind === 'run' ? 9.5 : info.kind === 'other' || info.kind === 'ski' ? 40 : 7, v2 = (a, b) => hav(a, b) / Math.max(.5, (b.t - a.t) / 1000);
      for (let c = 0; c < 20 && pts.length > 12 && v2(pts[0], pts[1]) > lim && hav(pts[0], pts[1]) > 15; c++) pts.shift();
      const ok = [pts[0]]; let miss = 0;
      for (let i = 1; i < pts.length; i++) { const a = ok.at(-1), dt = (pts[i].t - a.t) / 1000; if (dt <= 0) continue; const m = hav(a, pts[i]); if (m > 15 && m / dt > lim && miss < 60) { miss++; continue; } if (miss) pts[i].jump = 1; miss = 0; ok.push(pts[i]); }
      pts = ok;
    }
    let track = null, d = 0, moving = 0, up = 0;
    if (pts.length > 1) {
      if (gps) pts = pts.filter(p => p.la != null && p.lo != null);
      const t0 = pts[0].t; pts[0].D = 0;
      const own = pts.filter(p => p.d != null).length > pts.length / 2; if (own) { let v = 0; for (const p of pts) v = p.d = p.d == null ? v : Math.max(v, p.d); }
      pts[0].M = 0; const vs = gps && !own ? pts.slice(1).map((p, i) => hav(pts[i], p) / Math.max(.5, (p.t - pts[i].t) / 1000)).filter(v => v > .5).sort((a, b) => a - b) : [], mid = vs[vs.length >> 1] || 3;
      for (let i = 1; i < pts.length; i++) {
        const dt = (pts[i].t - pts[i - 1].t) / 1000, far = own ? Math.max(0, pts[i].d - pts[i - 1].d) : gps ? hav(pts[i - 1], pts[i]) : 0, step = pts[i].jump && !own ? Math.min(far, mid * dt) : far;
        d += step; pts[i].D = d; if (dt > 0 && dt < 900 && step / dt > .5) moving += dt; pts[i].M = moving;
      }
      if (gps || own) {
        if (!r.dist) r.dist = Math.round(d);
        if (!r.sec) r.sec = Math.round(moving);
        const k = d ? r.dist / d : 1;                 // watch distance is better than raw GPS
        if (k > .8 && k < 1.25) for (const p of pts) p.D *= k;
        r.best = efforts(pts);
      }
      // climbing: count only rises over 2 m, so GPS jitter doesn't add up
      let ref = null; for (const p of pts) if (p.e != null) { if (ref == null || p.e < ref) ref = p.e; else if (p.e - ref > 2) { up += p.e - ref; ref = p.e; } }
      let hs = 0, ht = 0, hm = 0;
      for (let i = 1; i < pts.length; i++) if (pts[i].h) { const dt = Math.min(30, (pts[i].t - pts[i - 1].t) / 1000); hs += pts[i].h * dt; ht += dt; hm = Math.max(hm, pts[i].h); }
      if (ht) { r.hr = info.hr || Math.round(hs / ht); r.max = info.max || hm; }
      const N = Math.min(1500, pts.length), S = Array.from({ length: N }, (_, i) => pts[Math.round(i * (pts.length - 1) / (N - 1))]);
      track = { t: S.map(p => Math.round((p.t - t0) / 1000)), h: S.map(p => p.h || 0) };
      // steps a minute: some files count one foot only, so double those
      const cs = info.kind === 'ride' || info.kind === 'swim' ? [] : pts.map(p => p.c).filter(c => c > 20 && c < 260).sort((a, b) => a - b);
      if (cs.length > 9 && cs.length > pts.length * .1) {
        const f = cs[cs.length >> 1] < (info.kind === 'run' ? 118 : 75) ? 2 : 1, ok = c => c > 20 && c * f < 260;
        let a = 0, b = 0; for (let i = 1; i < pts.length; i++) if (ok(pts[i].c)) { const dt = Math.min(30, (pts[i].t - pts[i - 1].t) / 1000); a += pts[i].c * f * dt; b += dt; }
        if (b) { r.cad = Math.round(a / b); track.c = S.map(p => ok(p.c) ? Math.round(p.c * f) : 0); }
      }
      const ws = pts.filter(p => p.w > 0 && p.w < 2500);
      if (ws.length > 9 && ws.length > pts.length * .1) {
        let a = 0, b = 0, m = 0; for (let i = 1; i < pts.length; i++) if (pts[i].w > 0 && pts[i].w < 2500) { const dt = Math.min(30, (pts[i].t - pts[i - 1].t) / 1000); a += pts[i].w * dt; b += dt; m = Math.max(m, pts[i].w); }
        if (b) { r.pow = Math.round(a / b); r.powm = Math.round(m); track.w = S.map(p => p.w > 0 && p.w < 2500 ? Math.round(p.w) : 0); const q = powBest(pts.map(p => (p.t - t0) / 1000), pts.map(p => p.w || 0)); if (q) r.pp = q; }
      }
      { const q = hist({ t: pts.map(p => (p.t - t0) / 1000), h: pts.map(p => p.h || 0) }); if (q) r.hz = q; }
      if (gps || own) { track.d = S.map(p => Math.round(p.D)); track.m = S.map(p => Math.round(p.M)); }
      if (S.some(p => p.e != null)) track.e = S.map(p => p.e == null ? 0 : Math.round(p.e * 10) / 10);
      if (info.laps && info.laps.length > 1) { const q = realLaps(info.laps.map(l => ({ ...l })), pts); if (q.length > 1) { track.laps = q; r.laps = q.length; } }
      if (gps) {
        track.la = S.map(p => +p.la.toFixed(5)); track.lo = S.map(p => +p.lo.toFixed(5));
        const M = Math.min(70, N); r.line = Array.from({ length: M }, (_, i) => Math.round(i * (N - 1) / (M - 1))).map(i => track.la[i] + ',' + track.lo[i]).join(' ');
      }
    }
    if (!r.hr && info.hr) r.hr = info.hr; if (!r.max && info.max) r.max = info.max;
    if (info.cal >= 1 && info.cal < 3e4) r.cal = Math.round(info.cal); if (info.temp > -60 && info.temp < 60) r.temp = Math.round(info.temp * 10) / 10; if (info.hum > 0 && info.hum <= 100) r.hum = Math.round(info.hum);
    const el = info.elev != null ? info.elev : up; if (el) r.elev = Math.round(el);
    for (const k in r) if (r[k] === undefined || r[k] === '' && k !== 'title') delete r[k];
    return { id: 'a' + Math.round((info.t0 || (pts[0] && pts[0].t)) / 1000), run: r, track };
  }
  // Seconds spent at each heart rate, so time in zones can be added up later even if the zones change
  function hist(k) {
    const o = []; let lo = 999, hi = 0; for (let i = 1; i < k.t.length; i++) { const h = Math.round(k.h[i]); if (h > 20 && h < 250) { o[h] = (o[h] || 0) + Math.min(60, k.t[i] - k.t[i - 1]); lo = Math.min(lo, h); hi = Math.max(hi, h); } }
    return hi ? { a: lo, s: Array.from({ length: hi - lo + 1 }, (_, i) => Math.round(o[lo + i] || 0)) } : null;
  }
  const histZones = (q, z) => { const o = [0, 0, 0, 0, 0]; q.s.forEach((s, i) => { o[zoneOf(q.a + i, z)] += s; }); return o; };
  // Best average power held for 5 seconds, 1, 5 and 20 minutes. Short gaps keep the last reading, long ones count as nothing.
  const PB = [5, 60, 300, 1200];
  function powBest(t, w) {
    const n = t.length, E = [0], out = {}; let last = 0, at = -99, gaps = [];
    for (let i = 1; i < n; i++) { if (w[i] > 0 && w[i] < 2500) { if (at >= 0) gaps.push(t[i] - at); last = w[i]; at = t[i]; } const dt = t[i] - t[i - 1]; E.push(E[i - 1] + (t[i] - at < 15 ? last * Math.min(15, dt) : 0)); }
    gaps.sort((a, b) => a - b); const mid = gaps[gaps.length >> 1] || 99;
    for (const s of PB) { if (t[n - 1] - t[0] < s || mid > Math.max(5, s / 6)) continue; let b = 0; for (let i = 0, j = 0; j < n; j++) { const from = t[j] - s; if (from < t[0]) continue; while (t[i + 1] <= from) i++; const f = (from - t[i]) / (t[i + 1] - t[i] || 1); b = Math.max(b, (E[j] - E[i] - f * (E[i + 1] - E[i])) / s); } if (b > 20) out[s] = Math.round(b); }
    return Object.keys(out).length ? out : null;
  }
  // Time at each level of power, against what could be held for about an hour
  const WZ = [.8, .9, 1, 1.15];
  function powZones(k, top) { const o = [0, 0, 0, 0, 0]; for (let i = 1; i < k.t.length; i++) if (k.w[i] > 0) { const r = k.w[i] / top; o[r >= WZ[3] ? 4 : r >= WZ[2] ? 3 : r >= WZ[1] ? 2 : r >= WZ[0] ? 1 : 0] += Math.min(60, k.t[i] - k.t[i - 1]); } return o; }
  // fastest time over each distance, sliding window on the full-resolution points
  function efforts(p) {
    const out = {}, L = p[p.length - 1].D;
    for (const [name, m] of BEST) {
      if (L < m) continue;
      let b = Infinity;
      for (let i = 0, j = 0; j < p.length; j++) {
        while (i + 1 < j && p[j].D - p[i + 1].D >= m) i++;
        const D = p[j].D - p[i].D; if (D >= m) b = Math.min(b, (p[j].t - p[i].t) / 1000 * m / D);
      }
      if (b < Infinity && m / b < 9) out[name] = Math.round(b);
    }
    return out;
  }
  function splits(k, unitM) {
    if (!k.d) return [];
    const T = k.m && k.m[k.m.length - 1] ? k.m : k.t, out = [], n = k.d.length, tot = k.d[n - 1];
    const at = x => { let i = 1; while (i < n - 1 && k.d[i] < x) i++; const s = k.d[i] - k.d[i - 1], f = s ? Math.min(1, Math.max(0, (x - k.d[i - 1]) / s)) : 1; return { t: T[i - 1] + f * (T[i] - T[i - 1]), i }; };
    let a = { t: T[0], i: 0 };
    for (let x = 0; x < tot - unitM * .05; x += unitM) {
      const end = Math.min(tot, x + unitM), b = at(end), hs = k.h.slice(a.i, b.i + 1).filter(Boolean);
      let up = 0; if (k.e) for (let i = a.i + 1; i <= b.i; i++) up += k.e[i] - k.e[i - 1];
      out.push({ len: end - x, sec: b.t - a.t, hr: hs.length ? Math.round(hs.reduce((s, v) => s + v, 0) / hs.length) : 0, net: k.e ? Math.round(up) : null, adj: adjusted(k, a.i, b.i, end - x) });
      a = b;
    }
    return out;
  }
  // The owner corrected the distance or the time: the track, the laps and the best times follow. Gives the new numbers and the new track.
  function fit(r, k, dist, sec) {
    // a track that clearly tells another distance than the activity is measured by its own
    const L = k.d ? k.d.at(-1) : 0, has = L > 0 && Math.abs(L - r.dist) > r.dist * .05 ? L : r.dist, fd = has > 0 && dist > 0 ? dist / has : 1, fs = r.sec > 0 && sec > 0 ? sec / r.sec : 1, f = { ...k }, o = { ...r, dist, sec };
    if (fs !== 1) { f.t = k.t.map(t => Math.round(t * fs * 10) / 10); if (k.m) f.m = k.m.map(t => Math.round(t * fs * 10) / 10); }
    if (fd !== 1 && k.d) f.d = k.d.map(d => Math.round(d * fd));
    if (k.laps) f.laps = k.laps.map(l => ({ ...l, ...(l.at != null ? { at: l.at * fs, end: l.end * fs } : {}), ...(l.sec != null ? { sec: l.sec * fs } : {}), ...(l.dist != null ? { dist: Math.round(l.dist * fd) } : {}) }));
    delete o.best; if (f.d && f.d.at(-1) > 0) { const b = efforts(f.t.map((t, i) => ({ t: t * 1000, D: f.d[i] }))); if (Object.keys(b).length) o.best = b; }
    if (fs !== 1) { const q = hist(f), p = f.w && powBest(f.t, f.w); delete o.hz; delete o.pp; if (q) o.hz = q; if (p) o.pp = p; }
    return { run: o, track: f };
  }
  // Cuts a stored run to the samples from a to b. Gives the new numbers and the shorter track; the caller keeps the original.
  function trim(r, k, a, b) {
    const f = {}, n = k.t.length, J = Array.from({ length: b - a + 1 }, (_, i) => a + i), t0 = k.t[a];
    for (const x of ['t', 'h', 'd', 'm', 'e', 'c', 'w', 'la', 'lo']) if (k[x]) f[x] = J.map(i => 'tdm'.includes(x) ? k[x][i] - k[x][a] : k[x][i]);
    const o = { ...r }, full = k.t[n - 1] - k.t[0] || 1, wall = f.t.at(-1), part = k.m && k.m[n - 1] ? f.m.at(-1) / k.m[n - 1] : wall / full;
    o.sec = Math.max(1, Math.round(r.sec * part)); if (f.d) o.dist = Math.round(k.d[n - 1] ? r.dist * f.d.at(-1) / k.d[n - 1] : 0);
    if (r.cal) o.cal = Math.round(r.cal * part);
    const mean = v => { let s = 0, w = 0; for (let i = 1; i < v.length; i++) if (v[i]) { const q = Math.min(30, f.t[i] - f.t[i - 1]); s += v[i] * q; w += q; } return w ? Math.round(s / w) : 0; };
    const h = f.h.filter(Boolean); if (h.length) { o.hr = mean(f.h); o.max = Math.max(...h); } if (f.c && r.cad) o.cad = mean(f.c) || r.cad; if (f.w && r.pow) { o.pow = mean(f.w) || r.pow; o.powm = Math.max(...f.w) || r.powm; }
    if (f.e) { const up = E => { let ref = E[0], u = 0; for (const e of E) { if (e < ref) ref = e; else if (e - ref > 2) { u += e - ref; ref = e; } } return u; }, was = up(k.e); o.elev = Math.round(r.elev && was ? r.elev * Math.min(1, up(f.e) / was) : up(f.e)); }
    if (f.d) { const p = f.t.map((t, i) => ({ t: t * 1000, D: f.d[i] })), B = efforts(p); o.best = {}; for (const x in B) o.best[x] = r.best && r.best[x] ? Math.max(B[x], r.best[x]) : B[x]; if (!Object.keys(o.best).length) delete o.best; }
    if (f.la) { const N = f.la.length, M = Math.min(70, N); o.line = Array.from({ length: M }, (_, i) => Math.round(i * (N - 1) / (M - 1 || 1))).map(i => f.la[i] + ',' + f.lo[i]).join(' '); }
    delete o.hz; delete o.pp; { const q = hist(f), p = f.w && powBest(f.t, f.w); if (q) o.hz = q; if (p) { o.pp = p; if (r.pp) for (const s in p) if (r.pp[s]) o.pp[s] = Math.min(p[s], r.pp[s]); } }
    delete o.laps; if (k.laps) { const L = k.laps.filter(l => l.at >= t0 - 2 && l.end <= t0 + wall + 2).map(l => ({ ...l, at: Math.max(0, l.at - t0), end: l.end - t0 })); if (L.length > 1) { f.laps = L; o.laps = L.length; } }
    return { run: o, track: f };
  }
  // A saved route as a file: the line and its heights, no times
  const gpxRoute = (nm, P) => `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="Contour" xmlns="http://www.topografix.com/GPX/1/1">\n<trk><name>${nm.replace(/[<>&"]/g, c => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;' })[c])}</name><trkseg>\n${P.map(p => `<trkpt lat="${p[0]}" lon="${p[1]}">${p.length > 2 ? `<ele>${p[2]}</ele>` : ''}</trkpt>`).join('\n')}\n</trkseg></trk>\n</gpx>\n`;
  // The points of a route file that has no times, with heights when it has them
  function routePts(x) {
    const out = [], re = /<(trkpt|rtept)\b([^>]*?)(?:\/>|>([\s\S]*?)<\/\1>)/g; let m;
    while (m = re.exec(x)) { const a = ' ' + m[2].replace(/'/g, '"').trim(), la = +attr(a, 'lat'), lo = +attr(a, 'lon'), e = /<ele>\s*([^<\s]+)/.exec(m[3] || ''); if (Math.abs(la) <= 90 && Math.abs(lo) <= 180 && (la || lo)) out.push(e && isFinite(+e[1]) ? [la, lo, +e[1]] : [la, lo]); }
    return out;
  }
  const lineLen = P => { let s = 0; for (let i = 1; i < P.length; i++) { const q = flatXY(P[i][0], P[i][1], P[i][0]), p = flatXY(P[i - 1][0], P[i - 1][1], P[i][0]); s += Math.hypot(q[0] - p[0], q[1] - p[1]); } return s; };
  // Total climb, leaving out wobbles under 2 metres
  const gain = E => { let ref = E[0], u = 0; for (const e of E) { if (e < ref) ref = e; else if (e - ref > 2) { u += e - ref; ref = e; } } return Math.round(u); };
  // n points along a line, the same distance apart
  function evenly(P, n) {
    const D = [0]; for (let i = 1; i < P.length; i++) D.push(D[i - 1] + lineLen([P[i - 1], P[i]])); const L = D.at(-1); if (!(L > 0)) return P.slice(0, 2); let i = 0;
    return Array.from({ length: n }, (_, k) => { const at = L * k / (n - 1); while (i < P.length - 2 && D[i + 1] < at) i++; const f = (at - D[i]) / (D[i + 1] - D[i] || 1), a = P[i], b = P[i + 1], t = Math.max(0, Math.min(1, f)); return a.map((v, j) => b[j] == null ? v : v + (b[j] - v) * t); });
  }
  // One run as a file other running apps open
  function gpx(r, k) {
    const x = s => String(s ?? '').replace(/[<>&"]/g, c => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;' })[c]), t0 = (r.ts ? r.ts * 1000 : +new Date(r.day + 'T' + (r.time || '12:00'))) + (r.cut ? r.cut.a * 1000 : 0) + (r.ts && r.mv ? r.mv * 1000 : 0);
    const P = k.t.map((t, i) => `<trkpt lat="${k.la[i]}" lon="${k.lo[i]}">${k.e ? `<ele>${k.e[i]}</ele>` : ''}<time>${new Date(t0 + t * 1000).toISOString()}</time>${k.h[i] || k.c && k.c[i] || k.w && k.w[i] ? `<extensions>${k.w && k.w[i] ? `<power>${k.w[i]}</power>` : ''}${k.h[i] || k.c && k.c[i] ? `<gpxtpx:TrackPointExtension>${k.h[i] ? `<gpxtpx:hr>${k.h[i]}</gpxtpx:hr>` : ''}${k.c && k.c[i] ? `<gpxtpx:cad>${Math.round(k.c[i] / 2)}</gpxtpx:cad>` : ''}</gpxtpx:TrackPointExtension>` : ''}</extensions>` : ''}</trkpt>`);
    return `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="Contour" xmlns="http://www.topografix.com/GPX/1/1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">\n<metadata><time>${new Date(t0).toISOString()}</time></metadata>\n<trk><name>${x(r.title || 'Run')}</name><type>${r.kind === 'run' ? 'running' : r.kind === 'ride' ? 'cycling' : r.kind === 'walk' ? 'walking' : r.kind === 'hike' ? 'hiking' : 'other'}</type><trkseg>\n${P.join('\n')}\n</trkseg></trk>\n</gpx>\n`;
  }
  // Hill-adjusted distance: energy cost of running on a slope (Minetti 2002) relative to flat.
  function adjusted(k, a, b, len) {
    if (!k.e || !k.d) return len || 0;
    const cost = g => ((((155.4 * g - 30.4) * g - 43.3) * g + 46.3) * g + 19.5) * g + 3.6;
    let flat = 0, eq = 0;
    for (let i = a + 1; i <= b; i++) {
      let p = i, q = i; while (p > 0 && k.d[i] - k.d[p] < 40) p--; while (q < k.d.length - 1 && k.d[q] - k.d[i] < 40) q++;
      const run = k.d[q] - k.d[p], g = run > 20 ? Math.max(-.3, Math.min(.3, (k.e[q] - k.e[p]) / run)) : 0, s = k.d[i] - k.d[i - 1];
      flat += s; eq += s * cost(g) / 3.6;
    }
    return flat ? (len || flat) * eq / flat : len || 0;
  }
  const zoneOf = (h, z) => h >= z[3] ? 4 : h >= z[2] ? 3 : h >= z[1] ? 2 : h >= z[0] ? 1 : 0;
  function zones(k, z) { const o = [0, 0, 0, 0, 0]; for (let i = 1; i < k.t.length; i++) if (k.h[i]) o[zoneOf(k.h[i], z)] += Math.min(60, k.t[i] - k.t[i - 1]); return o; }
  // Banister training impulse from average heart rate
  // Without heart rate: minutes times how hard it felt, scaled so an easy or hard hour lands where heart rate would put it.
  const load = (r, c) => { if (!r.sec) return 0; if (!r.hr) return r.rpe > 0 ? r.sec / 60 * r.rpe * .4 : 0; const x = Math.max(0, Math.min(1, (r.hr - c.rest) / (c.max - c.rest))); return r.sec / 60 * x * .64 * Math.exp(1.92 * x); };
  // Active calories worked out from weight, distance, time and climb, to the nearest 10; 0 when it cannot be said
  const calEst = (r, kg) => {
    if (!(kg > 0) || r.cal || !(r.sec > 0)) return 0; const h = r.sec / 3600, km = (r.dist || 0) / 1000, up = (r.elev || 0) * .0094, v = km / h, net = { swim: 5, soccer: 6, strength: 2.5 }[r.kind];
    const c = net ? net * h : !km ? 0 : r.kind === 'run' ? km + up : r.kind === 'walk' || r.kind === 'hike' ? km * .55 + up : r.kind === 'ride' ? (v < 16 ? 3 : v < 19 ? 5.8 : v < 22.5 ? 7 : v < 26 ? 9 : 11) * h : 0;
    return Math.round(c * kg / 10) * 10;
  };
  const riegel = (sec, from, to) => sec * Math.pow(to / from, 1.06);

  // ---------- Training analysis ----------
  const flatXY = (la, lo, la0) => [lo * 111195 * Math.cos(la0 * Math.PI / 180), la * 111195];
  // distance from p to the piece a-b, and how far along it
  function toPiece(p, a, b) { const x = b[0] - a[0], y = b[1] - a[1], l = x * x + y * y, f = l ? Math.max(0, Math.min(1, ((p[0] - a[0]) * x + (p[1] - a[1]) * y) / l)) : 0; return [Math.hypot(p[0] - a[0] - f * x, p[1] - a[1] - f * y), f]; }
  const linePts = s => s.split(' ').map(q => q.split(',').map(Number));
  // each line is read once and each answer kept, since the same pairs are asked for on every screen
  const lineMem = new Map(), sameMem = new Map();
  const lineOf = l => { let q = lineMem.get(l); if (!q) { if (lineMem.size > 6000) lineMem.clear(); lineMem.set(l, q = linePts(l)); } return q; };
  function sameRoute(a, b) {
    if (!a.line || !b.line || Math.abs(a.dist - b.dist) / Math.max(a.dist, b.dist) > .12) return false;
    const A = lineOf(a.line), B = lineOf(b.line), z = A[0][0]; if (Math.abs(A[0][0] - B[0][0]) > .02 || Math.abs(A[0][1] - B[0][1]) > .02) return false;
    let m = sameMem.get(b.line); if (!m) { if (sameMem.size > 400) sameMem.clear(); sameMem.set(b.line, m = new Map()); }
    const was = m.get(a.line); if (was !== undefined) return was;
    const P = A.map(q => flatXY(q[0], q[1], z)), Q = B.map(q => flatXY(q[0], q[1], z));
    // true when at least a tenth of P is 70 m or more from Q; stops as soon as that is certain
    const off = (P, Q) => {
      let n = 0; const most = P.length * .1;
      for (const p of P) {
        let near = false;
        for (let i = 1; i < Q.length && !near; i++) {
          const u = Q[i - 1], v = Q[i], x = v[0] - u[0], y = v[1] - u[1], l = x * x + y * y, f = l ? Math.max(0, Math.min(1, ((p[0] - u[0]) * x + (p[1] - u[1]) * y) / l)) : 0, dx = p[0] - u[0] - f * x, dy = p[1] - u[1] - f * y;
          near = dx * dx + dy * dy < 4900;
        }
        if (!near && ++n >= most) return true;
      }
      return false;
    };
    const r = !off(P, Q) && !off(Q, P); m.set(a.line, r); return r;
  }
  // every pass over a saved stretch, in seconds
  function segTimes(k, seg) {
    if (!k.la || !k.d) return [];
    const z = seg.pts[0][0], S = seg.pts.map(p => flatXY(p[0], p[1], z)), n = k.t.length, P = []; for (let i = 0; i < n; i++) P.push(flatXY(k.la[i], k.lo[i], z));
    // closest approach to point p while the track stays within r of it, searching from i
    const pass = (p, i, r, stop) => { let b = null; for (; i < n; i++) { if (stop && k.d[i - 1] > stop) break; const [m, f] = toPiece(p, P[i - 1], P[i]); if (m < r) { if (!b || m < b.m) b = { m, i, t: k.t[i - 1] + f * (k.t[i] - k.t[i - 1]), d: k.d[i - 1] + f * (k.d[i] - k.d[i - 1]) }; } else if (b) break; } return b && { ...b, next: i }; };
    const out = [];
    for (let i = 1; i < n;) {
      let a = pass(S[0], i, 25); if (!a) break;
      let e = null, j = a.i; while (j < n) { const q = pass(S.at(-1), j, 25, a.d + seg.len * 1.2); if (!q) break; if (q.d - a.d > seg.len * .85 && q.d - a.d < seg.len * 1.15) { e = q; break; } j = Math.max(q.next, j + 1); }
      if (e) for (let q = a; q = pass(S[0], q.next + 1, 25, e.d);) { if (q.d >= e.d) break; if (Math.abs(e.d - q.d - seg.len) < Math.abs(e.d - a.d - seg.len)) a = q; }
      const ok = e && S.slice(1, -1).every(p => { for (let q = a.i; q <= e.i; q++) if (toPiece(p, P[q - 1], P[q])[0] < 35) return true; return false; });
      if (ok) { out.push(Math.round(e.t - a.t)); i = Math.max(e.i, a.i + 1); } else i = Math.max(a.next, i + 1);
    }
    return out;
  }
  const speeds = (k, w) => k.t.map((t, i) => { let a = i, b = i; while (a > 0 && t - k.t[a] < w) a--; while (b < k.t.length - 1 && k.t[b] - t < w) b++; const s = k.t[b] - k.t[a]; return s ? (k.d[b] - k.d[a]) / s : 0; });
  // Finds hard repeats by splitting the run's speeds into two groups
  function intervals(k) {
    if (!k.d) return [];
    const v = speeds(k, 10), mv = v.filter(x => x > .8); if (mv.length < 30) return [];
    const s = [...mv].sort((a, b) => a - b); let lo = s[Math.floor(s.length * .2)], hi = s[Math.floor(s.length * .95)];
    for (let r = 0; r < 12; r++) { const c = (lo + hi) / 2, A = mv.filter(x => x < c), B = mv.filter(x => x >= c); if (!A.length || !B.length) return []; lo = A.reduce((a, b) => a + b, 0) / A.length; hi = B.reduce((a, b) => a + b, 0) / B.length; }
    if (hi / lo < 1.18) return [];
    const c = (lo + hi) / 2, n = v.length, low = mv.filter(x => x < c && x > lo * .6), med = [...low].sort((a, b) => a - b)[low.length >> 1] || lo, dev = low.map(x => Math.abs(x - med)).sort((a, b) => a - b), noise = 1.48 * (dev[dev.length >> 1] || 0);
    // Repeats switch between two speeds. A run that only drifts spends a lot of its time in between.
    const mid = mv.filter(x => Math.abs(x - c) < .2 * (hi - lo)).length / mv.length; if (mid > .15) return [];
    const bl = []; let on = null;
    v.forEach((x, i) => { if (x >= c) { if (on) on[1] = i; else on = [i, i]; } else if (on && k.t[i] - k.t[on[1]] > 12) { bl.push(on); on = null; } }); if (on) bl.push(on);
    const sp = (a, b, q) => k.t[b] > k.t[a] ? (q ? q(a, b) : k.d[b] - k.d[a]) / (k.t[b] - k.t[a]) : 0, eq = (a, b) => adjusted(k, a, b, k.d[b] - k.d[a]);
    // A real repeat is held, clearly faster than what is around it, faster than the run's own noise, and not just a downhill.
    const g = bl.filter(([a, b], i) => {
      const t = k.t[b] - k.t[a]; if (t < 20) return false;
      let p = i ? bl[i - 1][1] : 0, q = i < bl.length - 1 ? bl[i + 1][0] : n - 1; while (k.t[a] - k.t[p] > 240) p++; while (k.t[q] - k.t[b] > 240) q--;
      const T = k.t[a] - k.t[p] + k.t[q] - k.t[b]; if (T < 15) return false;
      const near = (k.d[a] - k.d[p] + k.d[q] - k.d[b]) / T, me = sp(a, b), up = me / Math.max(near, .5);
      if (up < (t < 45 ? 1.3 : 1.2) || me - near < 3.2 * noise) return false;
      return !k.e || sp(a, b, eq) / Math.max(.5, (eq(p, a) + eq(b, q)) / T) >= (t < 45 ? 1.18 : 1.1);
    }).map(([a, b]) => { const h = k.h.slice(a, b + 1).filter(Boolean); return { sec: k.t[b] - k.t[a], dist: k.d[b] - k.d[a], hr: h.length ? Math.round(h.reduce((x, y) => x + y, 0) / h.length) : 0, max: h.length ? Math.max(...h) : 0, at: k.t[a] }; });
    if (g.length < bl.filter(([a, b]) => k.t[b] - k.t[a] >= 20).length / 2) return [];   // mostly noise
    if (g.reduce((x, q) => x + q.sec, 0) > .7 * k.t[n - 1]) return [];
    return g.length > 1 && g.length < 41 ? g : [];
  }
  // Threshold speed: what the best recent effort suggests could be held for one hour
  const threshold = (m, sec) => { const d = m * Math.pow(3600 / sec, 1 / 1.06); return d / 3600; };
  const PZ = [.78, .88, .95, 1.03];
  function paceZones(k, th) { const v = speeds(k, 10), o = [0, 0, 0, 0, 0]; for (let i = 1; i < v.length; i++) if (v[i] > .5) { const r = v[i] / th; o[r >= PZ[3] ? 4 : r >= PZ[2] ? 3 : r >= PZ[1] ? 2 : r >= PZ[0] ? 1 : 0] += Math.min(60, k.t[i] - k.t[i - 1]); } return o; }

  // How much of the shorter activity happened during the other one, 0 to 1
  const overlap = (a, b) => { if (!a.ts || !b.ts || !(a.sec > 0) || !(b.sec > 0)) return 0; return Math.max(0, Math.min(a.ts + a.sec, b.ts + b.sec) - Math.max(a.ts, b.ts)) / Math.min(a.sec, b.sec); };
  const alike = (a, b) => a === b || a === 'other' || b === 'other' || a !== 'run' && b !== 'run' && /walk|hike/.test(a) && /walk|hike/.test(b);
  // Same activity? With two real start times, it has to be the same moment, so back-to-back runs stay apart
  // and travelling between time zones changes nothing. A hand-typed entry has no exact start: match it loosely
  // on day, distance and kind.
  function same(a, b) {
    const off = a.dist && b.dist ? Math.abs(a.dist - b.dist) / Math.max(a.dist, b.dist) : 1, near = off < .08;
    if (a.ts && b.ts) {
      const g = Math.abs(a.ts - b.ts), o = overlap(a, b), long = o * Math.min(a.sec, b.sec) / Math.max(a.sec, b.sec) || 0;
      if (!alike(a.kind, b.kind)) return near && long > .85;
      if (near) return g <= 120 || o >= .5;
      if (g <= 120 && o > .9 && a.dist && b.dist) { const q = (a.dist / a.sec) / (b.dist / b.sec); if (q > .85 && q < 1.18) return true; }     // one is a cut-short copy of the other
      return g <= 120 && !(a.dist && b.dist) || off < .2 && long > .85;
    }
    if (a.time && b.time) { const m = t => t.slice(0, 2) * 60 + +t.slice(3, 5), g = Math.abs(m(a.time) - m(b.time)); if (Math.min(g, 1440 - g) > 180) return false; }
    return a.day === b.day && near && (a.kind === b.kind || (a.kind !== 'ride' && b.kind !== 'ride'));
  }

  // ---------- Race plan ----------
  // n name, lo/hi sensible goal times, tiers [goal faster than, usual biggest week, usual longest run] in miles, cap longest run ever planned,
  // ez easy pace against goal pace when fitness is unknown, fit how far goal pace may be above the pace held for an hour
  const RACE = {
    5000: { m: 5000, n: '5K', lo: 780, hi: 3599, eg: '25:00', tiers: [[1260, 25, 8], [1800, 18, 6], [1e9, 12, 5]], cap: 10, ez: [1.3, 1.5], fit: 1.1 },
    10000: { m: 10000, n: '10K', lo: 1620, hi: 7199, eg: '52:30', tiers: [[2700, 30, 10], [3600, 22, 8], [1e9, 15, 6]], cap: 12, ez: [1.24, 1.44], fit: 1.06 },
    21097.5: { m: 21097.5, n: 'Half marathon', lo: 3480, hi: 17999, eg: '1:55', tiers: [[6300, 35, 12], [7500, 28, 11], [1e9, 22, 10]], cap: 14, ez: [1.17, 1.36], fit: 1.01 },
    42195: { m: 42195, n: 'Marathon', lo: 7200, hi: 35999, eg: '3:59', tiers: [[12600, 50, 18], [14700, 40, 18], [1e9, 32, 16]], cap: 20, ez: [1.12, 1.3], fit: 0 }
  };
  const raceOf = d => RACE[d] || RACE[42195];
  // what to train for while no goal time is set: what recent runs point to, or else a usual time for the distance
  const aim = (goal, pred, d) => goal > 0 ? goal : pred > 0 ? Math.round(pred / 30) * 30 : { 5000: 1500, 10000: 3150, 21097.5: 6900, 42195: 14340 }[raceOf(d).m];
  // a goal typed like 25:00, 1:55 or 1:05:30, read the way that makes sense for the distance; 0 when it does not
  const goalSec = (s, d) => { const R = raceOf(d), m = /^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?$/.exec(s.trim()); if (!m) return 0; const c = m[3] ? [m[1] * 3600 + m[2] * 60 + +m[3]] : [m[1] * 3600 + m[2] * 60, m[1] * 60 + +m[2]]; if (R.m < 2e4) c.reverse(); return c.find(v => v >= R.lo && v <= R.hi) || 0; };
  // Works in metres and in half miles (or kilometres), so the numbers on screen are round.
  // o: { today, race, goal, runs, z, U, u, th (threshold speed, m/s), pred (predicted finish, s), longDay 0-6, days, keep }
  function plan(o) {
    const open = !(o.goal > 0); o = { ...o, goal: aim(o.goal, o.pred, o.dist) };
    const dt = s => new Date(s + 'T12:00'), plus = (s, n) => { const d = dt(s); d.setDate(d.getDate() + n); return localDay(d); }, gapd = (a, b) => Math.round((dt(b) - dt(a)) / 864e5), mon = s => plus(s, -((dt(s).getDay() + 6) % 7));
    if (!o.race || gapd(o.today, o.race) < 1) return { ok: false, why: 'race' };
    const U = o.U || MI, half = m => Math.floor(m / U * 2 + 1e-6) / 2 * U, runs = o.runs.filter(r => r.kind === 'run' && r.dist && r.day <= o.today), since = n => runs.filter(r => r.day > plus(o.today, -n)), tot = q => q.reduce((s, r) => s + r.dist, 0);
    const avg = tot(since(28)) / 4, lately = tot(since(7)), base = Math.max(6 * MI, Math.min(Math.max(avg, lately), avg * 1.2)), long0 = Math.max(3 * MI, ...since(35).map(r => r.dist));
    const w0 = mon(o.today), wr = mon(o.race), W = gapd(w0, wr) / 7 + 1, R = raceOf(o.dist), full = R.m > 4e4, brief = R.m < 2e4, taper = full ? W >= 8 ? 3 : W >= 4 ? 2 : 1 : W >= 3 ? 2 : 1, peakAt = W - 1 - taper;
    // goal decides how much is worth building to
    const [, need, want] = R.tiers.find(t => o.goal < t[0]), top = Math.max(need, Math.min(45, want / .4)) * MI;   // 18 miles is 40% of a 45 mile week
    const ld = o.longDay ?? (() => { const c = {}; for (let i = 0; i < 8; i++) { const a = plus(w0, -7 * i), q = runs.filter(r => r.day >= a && r.day <= plus(a, 6)).sort((x, y) => y.dist - x.dist)[0]; if (q) c[dt(q.day).getDay()] = (c[dt(q.day).getDay()] || 0) + 1; } const b = Object.entries(c).sort((x, y) => y[1] - x[1])[0]; return b && b[1] >= 3 ? +b[0] : dt(o.race).getDay(); })();
    const PAT = { 3: [[0, 'long'], [3, 'quality'], [5, 'easy']], 4: [[0, 'long'], [2, 'easy'], [4, 'quality'], [6, 'easy']], 5: [[0, 'long'], [2, 'easy'], [3, 'quality'], [5, 'easy'], [6, 'easy']], 6: [[0, 'long'], [2, 'easy'], [3, 'quality'], [4, 'easy'], [5, 'easy'], [6, 'easy']] };
    const keep = (o.keep || []).filter(k => k.day >= o.today), items = [], weeks = []; let level = base, lo = Math.min(long0, R.cap * MI), qn = 0, peak = 0, longest = 0;
    const mp = o.goal / R.m, th = o.th || 0, dist = m => (m / U).toFixed(1).replace(/\.0$/, ''), un = o.u || 'mi', nm = n => dist(n) + ' ' + (un === 'km' ? 'km' : dist(n) === '1' ? 'mile' : 'miles'), pc = s => { const v = Math.round(s * U / 5) * 5; return Math.floor(v / 60) + ':' + String(v % 60).padStart(2, '0'); }, per = un === 'km' ? 'a km' : 'a mile';
    // easy pace comes from recent fitness, not from the goal
    const ez = th ? [1 / (th * .82), 1 / (th * .72)] : [mp * R.ez[0], mp * R.ez[1]], easyTxt = `${pc(ez[0])} to ${pc(ez[1])} ${per}` + (o.z ? `, heart rate under ${o.z[1]}` : '');
    // for the shorter races goal pace is held back to what recent runs show is possible
    const gp = !full && th ? Math.max(mp, 1 / (th * R.fit)) : mp, atGoal = gp === mp;
    for (let i = 0; i < W; i++) {
      const a = plus(w0, 7 * i), left = peakAt - i; let kind, vol, long;
      if (i === W - 1) { kind = 'race'; vol = level * .35; long = 0; }
      else if (i > peakAt) { const k = W - 1 - i; kind = 'taper'; vol = level * (k >= 2 ? .75 : brief ? .65 : full ? .55 : .6); long = (full ? lo : Math.min(lo, level * .5)) * (k >= 2 ? .65 : brief ? .6 : full ? .45 : .5); }
      else if (i >= 2 && left > 0 && left % 4 === 3) { kind = 'cutback'; vol = level * .75; long = lo * .7; }
      else {
        kind = i === 0 ? 'start' : left === 0 ? 'peak' : 'build'; if (i) level = Math.min(Math.max(top, base), level * 1.1);
        const cap = Math.min(R.cap, left <= 7 ? 20 : 16) * MI, slow = o.th ? 12600 * o.th * .77 : Infinity;   // no training run past about three and a half hours
        // the long run stays within 40% of the week, but does not fall below what was already being run, as long as that is no more than half the week
        const had = Math.min(long0, level * .5, cap, slow);
        if (i) lo = Math.max(had, Math.min(lo + (level > 25 * MI ? 2 : 1.5) * MI, level * .4, cap, slow));
        vol = level; long = lo >= 16 * MI && left % 2 ? Math.max(lo * .75, Math.min(had, lo) * .9) : lo;   // the very long ones every other week
      }
      const n = o.days || (vol > 40 * MI ? 6 : vol > 26 * MI ? 5 : vol > 12 * MI ? 4 : 3), days = {}; let q = [];
      for (const [k, t] of PAT[n]) { const d = plus(a, (((ld + k - 1) % 7) + 7) % 7); q.push({ day: d, type: t }); }
      if (kind === 'race') q = [{ day: plus(o.race, -4), type: 'easy' }, { day: plus(o.race, -2), type: 'shake' }].filter(x => x.day >= a);
      if (i === W - 2 || i === W - 3 && taper === 1) q = q.filter(x => gapd(x.day, o.race) > 2);
      const done = i === 0 ? tot(runs.filter(r => r.day >= a)) : 0, ranToday = runs.some(r => r.day === o.today), mine = keep.filter(k => k.day >= a && k.day <= plus(a, 6));
      const typ = k => k.type || (k.dist >= long * .9 && long ? 'long' : 'easy');
      q = q.filter(x => x.day > o.today || x.day === o.today && !ranToday).filter(x => !mine.some(k => k.day === x.day || typ(k) === x.type && x.type !== 'easy'));
      if (i === 0 && runs.some(r => r.day >= a && r.dist >= lo * .8)) q = q.filter(x => x.type !== 'long');
      let bud = Math.max(0, vol - done - mine.reduce((s, k) => s + (k.dist || 0), 0)); const L = q.find(x => x.type === 'long'), Q = q.find(x => x.type === 'quality');
      if (L) { L.dist = Math.min(half(long), half(bud)); bud -= L.dist; if (L.dist < 2 * U * .99) { q = q.filter(x => x !== L); bud += L.dist; } }
      if (Q) { Q.dist = half(Math.min((brief ? 8 : 10) * MI, Math.max(3 * MI, vol * .22), bud)); if (Q.dist < 2.5 * U || i === 0 && done > vol * .6) Q.type = 'easy'; else bud -= Q.dist; }
      let E = q.filter(x => x.type === 'easy' || x.type === 'shake'); while (E.length && bud / E.length < 2 * U * .999) { const x = E.find(y => y.type === 'easy') || E[0]; E = E.filter(y => y !== x); q = q.filter(y => y !== x); }
      E.forEach((x, j) => { x.dist = Math.min(half(bud / (E.length - j)), half(Math.max(3 * MI, Math.min(long || vol, 10 * MI) * .9))); if (kind === 'race') x.dist = Math.min(x.dist, (x.type === 'shake' ? 2 : 4) * U); bud -= x.dist; });
      if (Q && Q.type === 'quality' && bud >= U / 2) Q.dist = Math.min(half(Q.dist + bud), half(Math.max(Q.dist, vol * .45)), full ? 1e9 : half((brief ? 8 : 10) * MI));
      q = q.filter(x => x.dist > 0);
      for (const x of q) {
        if (x.type === 'easy') { x.title = 'Easy run'; x.note = 'Relaxed enough to talk: ' + easyTxt + '.'; }
        else if (x.type === 'shake') { x.title = 'Short and easy'; x.note = 'Loosen the legs, then rest.'; }
        else if (x.type === 'long') { x.title = 'Long run'; x.note = `Stay easy: ${easyTxt}.` + (x.dist > 9 * MI && !brief ? ' Practice race-day drinks and gels.' : ''); }
        else {
          const ends = x.dist >= 4 * U ? U : U / 2, main = x.dist - 2 * ends, wu = `${nm(ends)} easy before and after`, sort = kind === 'taper' ? 0 : i < 2 ? 3 : qn++ % 3;
          if (sort === 0 && brief) { const q = R.m < 6000, k = Math.max(3, Math.min(q ? 10 : 8, Math.floor(Math.min(main, (q ? 2.5 : 4) * MI) / ((q ? .25 : .5) * 1.25 * MI)))); x.title = `${k} x ${un === 'km' ? q ? '400 m' : '800 m' : q ? 'quarter mile' : 'half mile'}`; x.note = `Each one at ${atGoal ? 'your ' + R.n + ' goal pace' : 'a pace your recent runs support'}, ${pc(gp)} ${per}. Jog ${q ? '1 to 2 minutes' : '90 seconds'} between. Easy running before and after.`; }
          else if (sort === 0 && !full) { const g = Math.min(main, 6 * MI), h = half(g); x.title = atGoal ? 'Goal pace run' : 'Faster run'; x.note = `${nm(h)} at ${pc(gp)} ${per}, with ${h < main ? 'easy running before and after' : wu}.`; }
          else if (sort === 0) { x.title = 'Goal pace run'; x.note = `${nm(main)} at ${pc(mp)} ${per}, with ${wu}.`; }
          else if (sort === 1) { x.title = 'Tempo run'; x.note = `${nm(main)} comfortably hard${th ? ', about ' + pc(1 / (th * .97)) + ' ' + per : ''}, with ${wu}.`; }
          else if (sort === 2) { const k = Math.max(3, Math.min(8, Math.floor(main / (.75 * MI)))); x.title = `${k} x half mile`; if (un === 'km') x.title = `${k} x 800 m`; x.note = `Each one hard but even${th ? ', about ' + pc(1 / (th * 1.05)) + ' ' + per : ''}. Jog 2 to 3 minutes between. Easy running before and after.`; }
          else { x.title = 'Easy run with 6 strides'; x.note = 'Easy pace, then 6 quick 20 second bursts with a full minute of walking or jogging between them.'; }
        }
        items.push({ day: x.day, title: x.title, note: x.note, type: x.type, dist: Math.round(x.dist), auto: 1 });
      }
      const miles = q.reduce((s, x) => s + x.dist, 0) + mine.reduce((s, k) => s + (k.dist || 0), 0) + done; if (kind !== 'race') { peak = Math.max(peak, miles); longest = Math.max(longest, ...q.map(x => x.dist), ...mine.map(x => x.dist || 0)); }
      weeks.push({ a, kind, dist: Math.round(miles), most: Math.round(Math.max(vol, done + mine.reduce((s, k) => s + (k.dist || 0), 0))) });
    }
    items.push({ day: o.race, title: R.n, note: `${open ? 'No goal time yet. Aim for about' : 'Goal'} ${brief && o.goal < 3600 ? Math.floor(o.goal / 60) + ':' + String(Math.round(o.goal % 60)).padStart(2, '0') : Math.floor(o.goal / 3600) + ':' + String(Math.floor(o.goal % 3600 / 60)).padStart(2, '0') + (brief ? ':' + String(Math.round(o.goal % 60)).padStart(2, '0') : '')}, which is ${pc(mp)} ${per}.`, type: 'race', dist: R.m, auto: 1 });
    return { ok: true, items: items.sort((a, b) => a.day.localeCompare(b.day)), weeks, longDay: ld, ...outlook(o, avg, peak, longest, need, want) };
  }
  // How the goal compares with the runner's own numbers
  function outlook(o, avg, peak, longest, need, want) {
    const slow = o.pred ? o.pred / o.goal - 1 : 0, few = peak < need * MI * .85, short = longest < want * MI * .97;
    return { avg, peak, longest, need: need * MI, want: want * MI, level: slow > .06 || few && short || peak < need * MI * .6 ? 'ambitious' : slow > .015 || few || short || !o.pred ? 'stretch' : 'ontrack' };
  }

  // ---------- Text sent from an iPhone shortcut, or pasted in ----------
  const MON = { jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6, jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12, 'ינו': 1, 'פבר': 2, 'מרץ': 3, 'מרס': 3, 'אפר': 4, 'מאי': 5, 'יונ': 6, 'יולי': 7, 'אוג': 8, 'ספט': 9, 'אוק': 10, 'נוב': 11, 'דצמ': 12, ene: 1, gen: 1, fev: 2, avr: 4, abr: 4, mai: 5, mag: 5, maj: 5, mei: 5, juin: 6, giu: 6, juil: 7, lug: 7, aou: 8, ago: 8, set: 9, okt: 10, ott: 10, out: 10, dez: 12, dic: 12, des: 12, 'янв': 1, 'фев': 2, 'мар': 3, 'апр': 4, 'маи': 5, 'мая': 5, 'июн': 6, 'июл': 7, 'авг': 8, 'сен': 9, 'окт': 10, 'ноя': 11, 'дек': 12, 'يناير': 1, 'فبراير': 2, 'مارس': 3, 'ابريل': 4, 'مايو': 5, 'يونيو': 6, 'يوليو': 7, 'اغسطس': 8, 'سبتمبر': 9, 'اكتوبر': 10, 'نوفمبر': 11, 'ديسمبر': 12 };
  const month = w => { w = w.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f\u0653-\u0655]/g, ''); if (MON[w.slice(0, 3)]) return MON[w.slice(0, 3)]; for (const x of [w, w.replace(/^ב/, '')]) for (const k in MON) if (x.startsWith(k)) return MON[k]; return 0; };
  const tidy = s => s.replace(/[\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]/g, '').replace(/[\u00a0\u2000-\u200a\u202f\u205f\u3000]/g, ' ').replace(/[״”“]/g, '"').replace(/[׳’‘]/g, "'").replace(/[\u0660-\u0669]/g, c => c.charCodeAt(0) - 1632).replace(/\u066b/g, '.').replace(/\u066c/g, '').replace(/\u060c/g, ',');
  const PM = /^(p\.?\s?m\.?|م|مساء|אחה"?צ|אחר הצהריים|בערב|בלילה)/i, AMPM = '(?:\\s*([ap]m(?![a-z])|صباحا|مساء|[صم](?![\\u0600-\\u06ff])|[ap]\\. ?m\\.?|לפנה"?צ|אחה"?צ|לפני הצהריים|אחרי הצהריים|אחר הצהריים|בבוקר|בצהריים|בערב|בלילה))?';
  const HM = '(\\d{1,2})[:.](\\d{2})(?::(\\d{2})(?:\\.\\d+)?)?' + AMPM, ZONE = '(?:\\s*(Z|(?:GMT|UTC)\\s?[+-]\\d{1,2}:?(?:\\d{2})?|[+-]\\d{2}:?\\d{2}|GMT|UTC)(?!\\d|[.,]\\d))?', SEP = '(?:(?:\\s*г\\.?)?\\s*,?\\s*(?:at|в|في|الساعة|um|om|à|às|a las|alle(?: ore)?|kl\\.?|בשעה|ב-?)?\\s*|T)';
  const DAY = [['iso', '(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})'], ['mdy', '([A-Za-z\\u00c0-\\u024f]{3,10})\\.? (\\d{1,2})(?:st|nd|rd|th)?,? (\\d{4})'], ['dmy', "(\\d{1,2})\\.? (?:ב-?|de )?([A-Za-z\\u00c0-\\u024f\\u05d0-\\u05ea\\u0400-\\u04ff\\u0600-\\u06ff]{3,10})[.']?,? (?:de )?(\\d{4})"], ['num', '(\\d{1,2})[/.-](\\d{1,2})[/.-](\\d{4}|\\d{2})']];
  const DATE = DAY.map(([k, d]) => [k, new RegExp('(?:^|[^\\d])(?:(?:[A-Za-z\\u00c0-\\u024f\\u0400-\\u04ff\\u0600-\\u06ff]{2,11}|יום [\\u05d0-\\u05ea]+)\\.?,? )?' + d + SEP + HM + ZONE, 'i')]);
  const EACH = new RegExp(DAY.map(([, d]) => '(?:^|[^\\d])' + d + SEP + HM + ZONE).join('|'), 'gi');
  const TIMEONLY = new RegExp('^\\s*(?:[-–—]|to|עד)\\s*' + HM + ZONE, 'i');
  function clock24(h, m, s, ap) { h = +h; if (ap) { const p = PM.test(ap) || /צהריים/.test(ap) && !/לפני/.test(ap) && h !== 12 || /בצהריים/.test(ap) && h === 12; if (/בלילה/.test(ap)) h = h === 12 ? 0 : h < 6 ? h : h < 12 ? h + 12 : h; else if (p && h < 12) h += 12; else if (!p && h === 12 && !/צהריים/.test(ap)) h = 0; } return h > 23 || +m > 59 ? null : [h, +m, +(s || 0)]; }
  // Pulls every date out of a line. Returns the moments found and what is left over.
  function dates(line, dayFirst) {
    const out = []; let rest = line;
    for (let n = 0; n < 3; n++) {
      let best = null; for (const [k, re] of DATE) { const m = re.exec(rest); if (m && (!best || m.index < best.m.index)) best = { k, m }; }
      if (!best) break;
      const { k, m } = best; let y, mo, d;
      if (k === 'iso') [y, mo, d] = [+m[1], +m[2], +m[3]]; else if (k === 'mdy') [mo, d, y] = [month(m[1]), +m[2], +m[3]]; else if (k === 'dmy') [d, mo, y] = [+m[1], month(m[2]), +m[3]];
      else { [d, mo] = dayFirst ? [+m[1], +m[2]] : [+m[2], +m[1]]; y = +m[3]; if (y < 100) y += 2000; }
      const c = clock24(m[4], m[5], m[6], m[7]), z = m[8]; let t = NaN;
      if (c && mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
        if (z) { const q = /([+-])(\d{1,2}):?(\d{2})?/.exec(z); t = Date.UTC(y, mo - 1, d, ...c) - (q ? (q[1] === '-' ? -1 : 1) * (q[2] * 60 + +(q[3] || 0)) * 6e4 : 0); }
        else t = +new Date(y, mo - 1, d, ...c);
      }
      const lead = /^[^\dA-Za-z\u05d0-\u05ea]/.test(m[0]) ? m[0][0] : ''; let tail = rest.slice(m.index + m[0].length); if (Number.isFinite(t)) out.push(t);
      const to = TIMEONLY.exec(tail); if (to && Number.isFinite(t)) { const e = clock24(to[1], to[2], to[3], to[4]); if (e) { if (to[4] && !m[7]) { const b = clock24(m[4], m[5], m[6], to[4]); if (b) { const y = new Date(t); y.setHours(...b); t = out[out.length - 1] = +y; } } const x = new Date(t); x.setHours(...e); if (+x < t) x.setDate(x.getDate() + 1); out.push(+x); } tail = tail.slice(to[0].length); }
      rest = rest.slice(0, m.index) + lead + ' ; ' + tail;
    }
    return { at: out, rest };
  }
  const number = (s, metres) => { s = s.trim(); const c = s.includes(','), d = s.includes('.'); if (c && d) s = s.lastIndexOf(',') > s.lastIndexOf('.') ? s.replace(/\./g, '').replace(',', '.') : s.replace(/,/g, ''); else if (c) s = metres && /^[1-9]\d{0,2}(,\d{3})+$/.test(s) ? s.replace(/,/g, '') : s.replace(',', '.'); return +s; };
  const UNIT = "(km|kilomet(?:er|re)s?|ק\"?מ|קילומטר(?:ים)?|км|كم|mi|miles?|מייל(?:ים)?|מיל|m|met(?:er|re)s?|מ'|מטר(?:ים)?|ft|feet|yd)(?![A-Za-z\\u05d0-\\u05ea\\u0400-\\u04ff\\u0600-\\u06ff])", NUM = '(\\d+(?:[.,]\\d+)*)';
  const toM = u => { u = (u || '').toLowerCase(); return /^(km|kilo|ק"?מ|קילו|км|كم)/.test(u) ? 1000 : /^(mi|מייל|מיל)/.test(u) ? MI : /^(ft|feet)/.test(u) ? .3048 : u === 'yd' ? .9144 : /^(m|מ)/.test(u) ? 1 : 0; };
  const WORD = [['run', /\brun|\bjog|treadmill|ריצה|ריצת/i], ['hike', /\bhik|טיול|הליכת שטח/i], ['walk', /\bwalk|הליכה/i], ['ride', /\bcycl|\bbik|\bride|רכיבה|אופניים/i]];
  const HEAD = /^\W*(distance|walking\s*(?:\+|and|&)?\s*running distance|heart(?:\s*rate)?|מרחק|דופק)\s*(times?|dates?|starts?|start times?|start dates?|ends?|end times?|end dates?|values?|units?|sources?|source names?|זמנים|זמן|תאריכים|ערכים|יחידות|מקור(?:ות)?)?\s*[(\[]?\s*(km|mi|miles?|m|meters?|metres?|bpm)?\s*[)\]]?\s*[:=]?\s*$/i;

  // Under a heading, a plain word says what the next list is
  const BARE = /^\W*(times?|dates?|starts?|start times?|start dates?|ends?|end times?|end dates?|values?|units?|sources?|source names?|זמנים|זמן|תאריכים|ערכים|יחידות|מקור(?:ות)?)\s*[:=]?\s*$/i;
  const LEAD = /^(\W*(?:distance|walking\s*(?:\+|and|&)?\s*running distance|heart(?:\s*rate)?|מרחק|דופק)?\s*(?:start times?|start dates?|end times?|end dates?|times?|dates?|starts?|ends?|values?|units?|זמנים|זמן|תאריכים|ערכים|יחידות)?)\s*[:=]?\s+(.+)$/i;
  const ALONE = new RegExp('^\\W*' + NUM + '\\s*(?:' + UNIT + '|bpm|count/min)?\\W*$', 'i'), UNITS = new RegExp('^' + UNIT + '$', 'i');
  // One line per thing: a list can arrive on one line, or its first item right after its heading
  function lay(raw) {
    const out = []; for (let l of raw) {
      const h = LEAD.exec(l); if (h && h[1].trim() && !BARE.test(l) && !HEAD.test(l)) { EACH.lastIndex = 0; const e = EACH.exec(h[2]), many = h[2].split(/[,;|]?\s+/); if (ALONE.test(h[2]) || UNITS.test(h[2]) || e && e.index < 2 && !h[2].slice(e[0].length).replace(EACH, '').replace(/[\s,;|]/g, '') || many.length > 3 && many.every(x => ALONE.test(x) || UNITS.test(x))) { out.push(h[1].trim()); l = h[2]; } }
      const ds = l.length > 60 ? [...l.matchAll(EACH)] : [];
      if (ds.length > 3) { if (ds[0].index > 1) out.push(l.slice(0, ds[0].index).trim()); ds.forEach((m, i) => out.push(l.slice(m.index, i + 1 < ds.length ? ds[i + 1].index : l.length).replace(/^[\s,;|]+|[\s,;|]+$/g, ''))); continue; }
      { const q = l.split(/[\s,;|]+/); if (q.length > 2 && q.every(x => UNITS.test(x))) { out.push(...q); continue; } }
      if (!ds.length && l.length > 9 && !EACH.test(l)) { let q = l.split(/[;|]\s*|,\s+|\s+(?=\d)/).map(x => x.trim()).filter(Boolean); if (q.length === 1 && /\.\d+,\d+\./.test(l)) q = l.split(','); if (q.length > 3 && q.every(x => ALONE.test(x) || UNITS.test(x))) { out.push(...q); continue; } }
      EACH.lastIndex = 0; out.push(l);
    }
    return out.filter(Boolean);
  }
  const DAYS = /(^|[^\p{L}])(today|yesterday|היום|אתמול|сегодня|вчера|اليوم|أمس|heute|gestern|aujourd'hui|hier|hoy|ayer|oggi|ieri|hoje|ontem|vandaag|gisteren)(?=[^\n\d]{0,12}\d{1,2}[:.]\d\d)/gimu, BEFORE = /^(yest|אתמ|вчер|أمس|gest|hier|ayer|ieri|onte|gist)/i;
  function paste(text, o = {}) {
    const named = s => s.replace(DAYS, (m, a, w) => { const d = new Date(o.now || Date.now()); if (BEFORE.test(w)) d.setDate(d.getDate() - 1); return a + localDay(d); });
    const lines = lay(named(tidy(String(text || ''))).split(/\r\n|[\n\r\u2028\u2029]/).map(l => l.trim()).filter(Boolean));
    const all = lines.join('\n'), nums = [...all.matchAll(/(?:^|[^\d])(\d{1,2})[/.-](\d{1,2})[/.-](?:\d{4}|\d{2})(?=\D{1,8}\d{1,2}[:.]\d\d)/g)];
    // 5/6 or 6/5? Let any date that can only be read one way decide, then the 12-hour clock, then not being in the future.
    let dayFirst = nums.some(m => +m[1] > 12) ? true : nums.some(m => +m[2] > 12) ? false : nums.length ? !/\d\s*[ap]\.?m\b/i.test(all) : true;
    const now = o.now || Date.now();
    if (nums.length && !nums.some(m => +m[1] > 12 || +m[2] > 12)) { const late = f => lines.flatMap(l => dates(l, f).at).filter(t => t > now + 864e5).length; if (late(dayFirst) > late(!dayFirst)) dayFirst = !dayFirst; }
    const D = [], H = [], acts = [], col = { d: [], dt: [], de: [], h: [], ht: [], he: [], du: [], hu: [], ds: [], hs: [] }, loose = []; let odd1 = '', sec = null, unitHead = 0, read = 0, odd = false;
    const SUB = w => /^end/.test(w) ? 'e' : /^(unit|יחיד)/.test(w) ? 'u' : /^(source|מקור)/.test(w) ? 's' : /^(time|date|start|זמ|תאר)/.test(w) ? 't' : '', put = (k, x) => { const b = loose.at(-1); if (b && b.k === k) b.x.push(x); else loose.push({ k, x: [x] }); };
    for (const l of lines) {
      const hd = HEAD.exec(l);
      if (hd) { const k = /^(heart|דופק)/i.test(hd[1]) ? 'h' : 'd', w = (hd[2] || '').toLowerCase(); sec = k + SUB(w); if (k === 'd' && toM(hd[3])) unitHead = toM(hd[3]); continue; }
      const bare = BARE.exec(l); if (bare) { if (sec) sec = sec[0] + SUB(bare[1].toLowerCase()); continue; }
      if (sec && sec[1] === 's') { col[sec].push(l); continue; }
      if (UNITS.test(l)) { if (!sec || sec[0] === 'd') { col.du.push(toM(l)); if (!unitHead) unitHead = toM(l); } continue; }
      const { at, rest } = dates(l, dayFirst), word = WORD.find(w => w[1].test(l) && !/distance/i.test(l));
      if (word && at.length) {                       // a ready-made workout line
        const q = new RegExp(NUM + '\\s*' + UNIT, 'i').exec(rest), hr = /(\d{2,3})(?:[.,]\d+)?\s*(?:bpm|count\/min|פעימות)/i.exec(rest), du = /(?:^|[^\d:.])(?:(\d{1,2}):)?(\d{1,3}):(\d{2})(?!\d)/.exec(rest), mi = /(\d+(?:[.,]\d+)?)\s*(?:min|דק)/i.exec(rest), hh = /(\d+)\s*(?:h|hr|hours?|שע\S*)\b/i.exec(rest), ss = /(\d+(?:[.,]\d+)?)\s*s(?:ec)?\b/i.exec(rest);
        const dist = q ? number(q[1], toM(q[2]) === 1) * toM(q[2]) : 0; let sec1 = du ? (+du[1] || 0) * 3600 + +du[2] * 60 + +du[3] : (hh ? +hh[1] * 3600 : 0) + (mi ? number(mi[1]) * 60 : 0) + (ss ? number(ss[1]) : 0);
        if (!sec1 && at[1] > at[0]) sec1 = (at[1] - at[0]) / 1000;
        if (!(sec1 >= 30) || sec1 > 2 * 86400 || at[0] > now + 864e5 || dist && dist / sec1 > (word[0] === 'ride' ? 28 : 10.5)) continue;
        read++; const d0 = new Date(at[0]), b = build({ t0: at[0], day: localDay(d0), time: localTime(d0), kind: word[0], from: 'Apple Watch', sec: sec1, dist, hr: hr && +hr[1] > 30 && +hr[1] < 240 ? +hr[1] : undefined }, []); acts.push({ ...b, line: 1 }); continue;
      }
      if (at.length) {
        const kind = /heart|bpm|count\/min|דופק|פעימ/i.test(rest) ? 'h' : /distance|מרחק/i.test(rest) || new RegExp('\\d\\s*' + UNIT, 'i').test(rest) ? 'd' : sec ? sec[0] : '';
        const body = rest.replace(/^[\s;,]+/, '').replace(/(iphone|watch|series|ultra|se|os)\s*\d+/gi, '$1'), m = new RegExp(NUM + '\\s*' + UNIT, 'i').exec(body) || new RegExp(NUM + '\\s*(?:' + UNIT + ')?', 'i').exec(body);
        if (!m) { if (sec && /[te]$/.test(sec)) col[sec].push(at[0]); else if (!sec) put('t', at[0]); else (sec === 'd' ? col.dt : col.ht).push(at[0]); continue; }
        const u = toM(m[2]), v = number(m[1], u === 1), k = kind || (v >= 35 && Number.isInteger(v) ? 'h' : 'd');
        let s = body.replace(m[0], ' ').replace(/walking|running|distance|heart|rate|bpm|count\/min|מרחק|דופק|[^A-Za-z0-9\u00c0-\u024f\u05d0-\u05ea]+/gi, ' ').trim(); if (!/[A-Za-z\u00c0-\u024f\u05d0-\u05ea]{2}/.test(s)) s = '';
        (k === 'h' ? H : D).push({ t: at[0], e: at[1] || 0, v, u, s }); continue;
      }
      if (sec && sec[1] === 't' && /\d/.test(l) && !odd1) odd1 = l.slice(0, 40);
      if (sec === 'd' || sec === 'h') { const m = new RegExp('^\\W*' + NUM + '\\s*(?:' + UNIT + ')?', 'i').exec(l); if (m) { const u = toM(m[2]); col[sec].push({ v: number(m[1], u === 1), u }); } }
      else if (!sec) { const m = ALONE.exec(l); if (m) { const u = toM(m[2]); put('v', { v: number(m[1], u === 1), u, h: /bpm|count/i.test(l) }); } }
    }
    // lists with no headings at all: a list of numbers next to a list of times just as long
    { const P = []; for (let i = 0; i + 1 < loose.length; i++) { const [a, b] = [loose[i], loose[i + 1]]; if (a.k !== b.k && a.x.length === b.x.length && a.x.length > 2) { P.push(a.k === 'v' ? [a.x, b.x] : [b.x, a.x]); i++; } }
      const mid = v => v.map(q => q.v).sort((a, b) => a - b)[v.length >> 1]; P.forEach(([v, t], i) => { const k = v[0].h || !v[0].u && mid(v) >= 35 && (P.length === 1 || i) ? 'h' : 'd'; if (!col[k].length) { col[k] = v; col[k + 't'] = t; } }); }
    for (const k of ['d', 'h']) { const a = col[k].length, b = col[k + 't'].length; if (a && b && Math.abs(a - b) > Math.max(2, a * .02)) { col[k] = []; if (k === 'd') odd = true; } }
    for (const [k, L] of [['d', D], ['h', H]]) for (let i = 0; i < Math.min(col[k].length, col[k + 't'].length); i++) L.push({ t: col[k + 't'][i], e: col[k + 'e'][i] || 0, s: col[k + 's'].length === col[k].length ? col[k + 's'][i] : '', ...col[k][i], ...(k === 'd' && !col.d[i].u && col.du.length === col.d.length ? { u: col.du[i] } : {}) });
    const ok = q => q.t > 9e11 && q.t < now + 864e5 && q.v >= 0; const dd = D.filter(ok), hh = H.filter(q => ok(q) && q.v > 30 && q.v < 240).sort((a, b) => a.t - b.t);
    read += dd.length + hh.length;
    if (odd1 && !dd.length && !col.dt.length && !col.ht.length) return { ok: false, acts: [], why: `The times are written in a way Contour can’t read yet, like “${odd1}”. In the shortcut, tap each Start Date and choose ISO 8601 as its date format.` };
    if (odd && !dd.length) return { ok: false, acts: [], why: 'The distances and their times do not match up. Copy it again from your iPhone.' };
    if (!read) return { ok: false, acts: [], why: sec ? 'There were no distances in that text. Unlock your iPhone, check that Shortcuts is allowed to read Health, then run the shortcut again.' : lines.length ? 'No workout could be found in that text.' : 'There is no text here yet.' };
    acts.push(...stretches(dd, hh, unitHead, o));
    // a ready-made line and its own samples: keep one, with the detail
    const out = []; for (const a of acts.sort((a, b) => a.run.ts - b.run.ts)) { const i = out.findIndex(b => same(a.run, b.run) || alike(a.run.kind, b.run.kind) && overlap(a.run, b.run) > .5); if (i < 0) out.push(a); else { const [w, l] = a.line ? [a, out[i]] : [out[i], a]; if (w.line && l.track) { const r = { ...l.run, dist: w.run.dist || l.run.dist, sec: w.run.sec, hr: w.run.hr || l.run.hr, kind: w.run.kind, ts: w.run.ts, time: w.run.time, day: w.run.day }; if (w.run.dist && Math.abs(w.run.dist - l.run.dist) / w.run.dist > .2) out[i] = w; else { const f = r.dist / l.run.dist; out[i] = { id: w.id, run: r, track: { ...l.track, d: l.track.d.map(x => Math.round(x * f)) }, line: 1 }; } } else if (a.run.dist > out[i].run.dist) out[i] = a; } }
    for (const a of out) delete a.line;
    return { ok: true, acts: out };
  }

  // The full message an iPhone shortcut mails: distance and heart rate as in paste, plus power, steps, energy and floors when they are there
  function health(text, o = {}) {
    const X = { power: [], steps: [], energy: [], floors: [] }, keep = []; let sec = '', part = '', V = [], T = [], unit = 1;
    const now = o.now || Date.now(), end = () => { if (sec) for (let i = 0; i < Math.min(V.length, T.length); i++) if (T[i] > 9e11 && T[i] < now + 864e5) X[sec].push([T[i], V[i] * unit]); V = []; T = []; unit = 1; };
    for (const l of String(text || '').split(/\r\n|[\n\r\u2028\u2029]/)) {
      const w = l.trim(), h = /^(power|steps|energy|floors)$/i.exec(w);
      if (h) { end(); sec = h[1].toLowerCase(); part = 'v'; continue; }
      if (/^(distance|heart)$/i.test(w)) { end(); sec = ''; }
      if (!sec) { keep.push(l); continue; }
      if (/^times$/i.test(w)) { part = 't'; continue; } if (/^unit$/i.test(w)) { part = 'u'; continue; } if (!w) continue;
      if (part === 'u') { if (/^kj$/i.test(w)) unit = 1 / 4.184; continue; }
      if (part === 't') { const d = dates(w, true).at[0]; if (d) T.push(d); } else { const v = parseFloat(w.replace(/[^\d.,-]/g, '').replace(/,(?=\d{3}\b)/g, '').replace(',', '.')); V.push(v >= 0 ? v : 0); }
    }
    end(); for (const k in X) X[k].sort((a, b) => a[0] - b[0]);
    const S = X.steps.map(([t, v], i, L) => { const b = L[i + 1] ? Math.min(L[i + 1][0], t + 9e4) : t + 6e4; return [t, b, Math.round(v / Math.max(1, b - t) * 6e4)]; }).filter(q => q[1] - q[0] >= 2000 && q[2] > 70 && q[2] < 260);
    const p = paste(keep.join('\n'), { ...o, more: { pow: X.power, steps: S } }); if (!p.ok) return p;
    for (const a of p.acts) {
      const t0 = a.run.ts * 1000, t1 = t0 + (a.track ? a.track.t.at(-1) : a.run.sec) * 1000, sum = L => L.reduce((n, q) => n + (q[0] >= t0 - 3000 && q[0] <= t1 ? q[1] : 0), 0), st = Math.round(sum(X.steps)), c = Math.round(sum(X.energy)), f = sum(X.floors);
      if (st > 20) a.run.steps = st; if (c > 5) a.run.cal = c; if (f && !a.run.elev) { a.run.elev = Math.round(f * 3.048); a.run.floors = 1; }
    }
    return p;
  }

  // Watch and iPhone both record the same steps. Keep one of them wherever they overlap.
  function untangle(D) {
    const w = q => q.v * (q.u || 1), M = 6e4, minute = q => Math.floor(q.t / M);
    // the same list pasted twice
    { let up = 0; for (let i = 1; i < D.length; i++) up += Math.sign(D[i].t - D[i - 1].t); const dir = up < 0 ? -1 : 1, runs = [[]]; D.forEach((q, i) => { if (i && (q.t - D[i - 1].t) * dir < -12e4) runs.push([]); runs.at(-1).push(q); });
      if (runs.length > 1 && runs.length < 50) { const had = new Set(); D = runs.filter(x => { const k = x.map(q => q.t + ':' + w(q) + (q.s || '')).join(); if (x.length > 2 && had.has(k)) return false; had.add(k); return true; }).flat(); } }
    D = [...D].sort((a, b) => a.t - b.t);
    const names = [...new Set(D.map(q => q.s || ''))], count = new Map(); for (const q of D) count.set(minute(q), (count.get(minute(q)) || 0) + 1);
    const coarse = D.every(q => q.t % M === 0) && [...count.values()].some(n => n > 1);          // times without seconds
    const sum = (L, both) => {                         // one entry a minute
      const by = new Map(); for (const q of L) { const k = q.t; by.has(k) ? by.get(k).push(q) : by.set(k, [q]); }
      const G = [...by.values()], tot = g => g.reduce((s, q) => s + w(q), 0), top = G.map(tot).sort((a, b) => a - b)[Math.floor(G.length * .95)] || 0, act = G.filter(g => tot(g) >= top * .25);
      // every line there twice
      const twice = g => { const c = {}; for (const q of g) c[w(q)] = (c[w(q)] || 0) + 1; return Object.values(c).every(n => n % 2 === 0); };
      if (act.filter(twice).length >= act.length * .95 && new Set(act.map(g => w(g[0]))).size > Math.max(3, act.length * .2)) for (const g of G) if (twice(g)) { const s = [...g].sort((a, b) => w(a) - w(b)); g.length = 0; s.forEach((q, i) => i % 2 || g.push(q)); }
      const big = g => Math.max(...g.map(w)), lone = g => { const v = g.map(w).sort((a, b) => b - a); return v.length > 2 && v[0] >= 2.5 * v[1]; }, dbl = g => g.length > 1 && (Math.abs(2 * big(g) - tot(g)) < .35 * big(g) || lone(g)), two = both && act.length > 3 && act.filter(dbl).length >= act.length * .55, even = g => g.length === 3 && Math.min(...g.map(w)) > .6 * big(g);
      return G.map(g => ({ ...g[0], e: 0, v: (two && (dbl(g) || even(g)) ? lone(g) ? tot(g) - big(g) : big(g) : tot(g)) / (g[0].u || 1) }));
    };
    if (names.length > 1) {
      const rank = s => /watch|שעון/i.test(s) ? 3 : /phone|אייפון/i.test(s) ? 1 : s ? 2 : 0, S = names.map(s => { const L = D.filter(q => (q.s || '') === s), l = coarse ? sum(L) : L; return { s, L: l, d: l.reduce((a, q) => a + w(q), 0) }; }).sort((a, b) => rank(b.s) - rank(a.s) || b.d - a.d);
      const ends = L => L.map((q, i) => { const n = L[i + 1] ? L[i + 1].t - q.t : Infinity, b = q.e > q.t ? q.e : n <= 6e5 ? q.t + n : q.t + M; return { q, a: q.t, b: Math.max(b, q.t + 1000), r: w(q) / Math.max(1, (b - q.t) / 1000) }; });
      let keep = ends(S[0].L);
      for (const { L } of S.slice(1)) { const A = keep.map(x => x.a), more = ends(L).filter(x => { const mid = (x.a + Math.min(x.b, x.a + M)) / 2; let i = lower(A, mid); if (i === A.length || A[i] > mid) i--; const k = keep[i]; return !(k && mid < k.b + 5000 && (k.b - k.a <= 9e4 || k.r >= .3 * x.r)); }); keep = keep.concat(more).sort((a, b) => a.a - b.a); }
      return keep.map(x => x.q);
    }
    if (coarse) return sum(D, true);
    const at = []; for (const q of D) { const p = at.at(-1); if (p && p.t === q.t && Math.abs(w(p) - w(q)) < .35 * Math.max(w(p), w(q))) { if (w(q) > w(p)) at[at.length - 1] = q; } else at.push(q); } D = at;
    // Two devices, no names: numbers that only add up when dealt out to two separate lists
    const per = new Map(); for (const q of D) per.set(minute(q), (per.get(minute(q)) || 0) + w(q));
    const top = [...per.values()].sort((a, b) => a - b)[Math.floor(per.size * .95)] || 0, busy = k => (per.get(k) || 0) >= top * .25, out = []; let c = [];
    const deal = L => {
      if (L.length < 10) return L; const P = [0]; for (const q of L) P.push(P.at(-1) + w(q)); const T = L.map(q => q.t), end = T.at(-1);
      const pace = L.map(q => { const a = Math.max(T[0], q.t - 9e4), b = Math.min(end, q.t + 9e4), i = lower(T, a), j = lower(T, b); return (P[j] - P[i]) / Math.max(1, (b - a) / 1000); }), off = (v, ms, s) => Math.min(2, Math.abs(Math.log(Math.max(1e-9, v) / (Math.max(.5, ms / 1000) * Math.max(1e-9, s)))));
      // a fine list and a coarse one: long pieces, each followed too soon by the next short one
      { const v = L.map(w).filter(x => x > 0).sort((a, b) => a - b); let j = 0, best = 2; for (let i = 1; i < v.length; i++) if (v[i] / v[i - 1] > best) { best = v[i] / v[i - 1]; j = i; }
        if (j) { const cut = v[j], big = [], small = []; let soon = 0; L.forEach((q, i) => { if (w(q) < cut) { small.push(q); return; } big.push(q); if (i + 1 < L.length && (T[i + 1] - T[i]) / 1000 < .5 * w(q) / (pace[i] / 2)) soon++; });
          const a = big.reduce((s, q) => s + w(q), 0), b = small.reduce((s, q) => s + w(q), 0); if (big.length > 3 && small.length > big.length * 1.8 && soon > big.length * .7 && Math.min(a, b) / Math.max(a, b) > .6 && big.at(-1).t - big[0].t > .6 * (end - T[0]) && small.at(-1).t - small[0].t > .6 * (end - T[0])) return small; } }
      let r1 = 0, n1 = 0; for (let i = 0; i + 1 < L.length; i++) if (T[i + 1] - T[i] < 24e4) { r1 += w(L[i]) * off(w(L[i]), T[i + 1] - T[i], pace[i]); n1 += w(L[i]); }
      const X = [[], []]; let r2 = 0, n2 = 0;
      L.forEach((q, i) => { const cost = X.map(x => x.length ? off(w(x.at(-1)), q.t - x.at(-1).t, pace[i] / 2) : i ? .6 : 0), k = cost[1] < cost[0] ? 1 : 0; if (X[k].length) { const z = w(X[k].at(-1)); r2 += z * cost[k]; n2 += z; } X[k].push(q); });
      const [a, b] = X.map(x => x.reduce((s, q) => s + w(q), 0)), span = x => x.length < 4 ? 0 : (x.at(-1).t - x[0].t) / Math.max(1, end - T[0]);
      const beat = L.filter((q, i) => i > 1 && Math.abs(q.t - T[i - 2] - 6e4) < 5000 && Math.abs(q.t - T[i - 1] - 3e4) < 9000).length > L.length * .8;      // two once-a-minute lists half a minute apart
      return (beat || r1 / n1 > .15 && r2 / n2 < .5 * r1 / n1) && Math.min(a, b) / Math.max(a, b) > .6 && Math.min(span(X[0]), span(X[1])) > .6 ? X[X[1].length > X[0].length ? 1 : 0] : L;
    };
    for (const q of D) { const k = minute(q); if (!busy(k)) { out.push(q); continue; } if (c.length && k - minute(c.at(-1)) > 3) { out.push(...deal(c)); c = []; } c.push(q); }
    out.push(...deal(c)); return out.sort((a, b) => a.t - b.t);
  }

  // Finds the runs and walks in minute-by-minute distance
  function stretches(D, H, unitHead, o) {
    if (D.length < 3) return [];
    D = untangle(D);
    const gaps = D.slice(1).map((q, i) => (q.t - D[i].t) / 1000).filter(g => g <= 900).sort((a, b) => a - b), step = Math.max(1, gaps[gaps.length >> 1] || 60);
    // No unit given: big numbers are metres, otherwise the runner's own unit unless that would be faster than anyone runs
    let u = unitHead; if (!u) { const vs = D.filter(q => !q.u).map(q => q.v / step).sort((a, b) => a - b), top = vs[Math.floor(vs.length * .95)] || 0; u = top > .1 ? 1 : (o.unit === 'km' ? 1000 : MI); if (u === MI && top * MI > 6.2) u = 1000; }
    const M = 6e4, bins = new Map(), whole = gaps[0] === 60 && D.every(q => q.t % M === 0 && !(q.e > q.t));
    D.forEach((q, i) => { const m = q.v * (q.u || u), nx = i < D.length - 1 ? (D[i + 1].t - q.t) / 1000 : step, len = q.e > q.t ? (q.e - q.t) / 1000 : (whole && m / 60 < 10.5 ? 60 : nx > step * 1.6 ? step : nx), a = q.t, b = q.t + Math.max(1, Math.min(len, 1800)) * 1000; for (let k = Math.floor(a / M); k * M < b; k++) { const s = Math.min(b, (k + 1) * M) - Math.max(a, k * M); if (s > 0) { const c = bins.get(k) || { d: 0, a: Infinity, b: 0 }; c.d += m * s / (b - a); c.a = Math.min(c.a, Math.max(a, k * M)); c.b = Math.max(c.b, Math.min(b, (k + 1) * M)); bins.set(k, c); } } });
    const ks = [...bins.keys()].sort((a, b) => a - b), HT = H.map(q => q.t), hrAt = k => { let s = 0, n = 0; for (let i = lower(HT, k * M); i < H.length && HT[i] < (k + 1) * M; i++) { s += H[i].v; n++; } return n ? s / n : 0; };
    const V = k => { const b = bins.get(k); return b ? b.d / Math.max(20, (b.b - b.a) / 1000) : 0; }, S = k => { const q = [V(k - 1), V(k), V(k + 1)].filter(x => x > .4); return V(k) > .4 && q.length ? q.reduce((a, b) => a + b, 0) / q.length : V(k); };
    const RUN = MI / (o.slowest || 810), easy = o.hr || 125, calm = k => { const q = [-2, -1, 0, 1, 2].map(i => hrAt(k + i)).filter(Boolean); return q.length > 1 && q.reduce((a, b) => a + b, 0) / q.length < easy - 18; };
    // 15:30 a mile without stopping is a jog, unless the heart says it was a stroll
    const fast = k => { const v = S(k); return v < 10.5 && (v >= RUN || v >= 1.73 && !calm(k) || v >= 1.5 && hrAt(k) >= easy); };
    const group = (on, hole, min) => { const g = []; let c = null; for (const k of ks) if (on(k)) { if (c && k - c[1] - 1 <= hole) c[1] = k; else g.push(c = [k, k]); } return g.filter(([a, b]) => b - a + 1 >= min); };
    const sum = ([a, b]) => { let s = 0; for (let k = a; k <= b; k++) s += bins.get(k) ? bins.get(k).d : 0; return s; };
    const firm = k => V(k) >= 1.68 || V(k) >= 1.4 && hrAt(k) >= easy, run = group(fast, 5, 4).map(([a, b]) => { while (a < b && !firm(a)) a++; while (b > a && !firm(b)) b--; return [a, b]; }).filter(g => sum(g) >= 600);
    // During a workout the watch reads the heart every minute, otherwise only now and then. Walking that touches
    // the run belongs to it only when those steady readings carry on through it and stop outside it.
    const beatIn = (a, b) => { let n = 0; for (let k = a; k <= b; k++) if (hrAt(k)) n++; return n; };
    run.forEach((g, i) => {
      const lo = i ? run[i - 1][1] + 1 : -Infinity, hi = run[i + 1] ? run[i + 1][0] - 1 : Infinity; let [a, b] = g;
      while (a - 1 >= lo && g[0] - a < 20 && V(a - 1) >= .9 && hrAt(a - 1)) a--; while (b + 1 <= hi && b - g[1] < 20 && V(b + 1) >= .9 && hrAt(b + 1)) b++;
      const quiet = beatIn(a - 30, a - 1) <= 15 && beatIn(b + 1, b + 30) <= 15; if (quiet && beatIn(g[0], g[1]) >= (g[1] - g[0] + 1) * .8) { g[0] = a; g[1] = b; }
    });
    const inRun = k => run.some(g => k >= g[0] - 1 && k <= g[1] + 1);
    const walk = group(k => !inRun(k) && S(k) >= .85, 3, 10).filter(g => sum(g) >= 700 && !run.some(r => r[0] < g[1] && r[1] > g[0]) && (!H.length || beatIn(...g) >= (g[1] - g[0] + 1) * .7));      // an errand has only a few readings, a workout has them all along
    // Whole minutes hide a start, stop or pause partway through one: a low minute at such an edge lasted only part of it
    const span = (k, a, b) => {
      const c = bins.get(k); if (!whole) return c; const still = j => j < a || j > b || V(j) <= .4, L = still(k - 1), R = still(k + 1); if (L === R) return c;
      const s = L ? 1 : -1, v = [V(k + s), still(k + 2 * s) ? 0 : V(k + 2 * s)]; if (!v[1]) return c;
      const ref = Math.abs(v[0] - v[1]) < .2 * Math.max(...v) ? (v[0] + v[1]) / 2 : Math.min(...v); if (V(k) <= .4 || V(k) >= ref * .85) return c;
      for (let j = a + 1; j < b; j++) if (V(j) > .8 && V(j) < ref * .85 && Math.abs(V(j) - V(k)) < .25 * V(k) && !still(j - 1) && !still(j + 1)) return c;      // this runner takes walk breaks at that speed
      const len = (c.b - c.a) * V(k) / ref; return L ? { ...c, a: c.b - len } : { ...c, b: c.a + len };
    };
    const make = (kind, [a, b]) => {
      const T = [], X = []; let d = 0;
      for (let k = a; k <= b; k++) { const c = bins.has(k) && span(k, a, b); if (!c) continue; if (!T.length || c.a - T.at(-1) > 1000) { T.push(c.a); X.push(d); } d += c.d; T.push(c.b); X.push(d); }
      const t0 = T[0], t1 = T.at(-1), P = T.map((t, i) => ({ t, d: X[i] }));
      for (const q of H) if (q.t > t0 && q.t < t1 && !T.includes(q.t)) { const i = lower(T, q.t); P.push({ t: q.t, d: X[i - 1] + (X[i] - X[i - 1]) * (q.t - T[i - 1]) / (T[i] - T[i - 1]) }); }
      for (const p of P) { let i = lower(HT, p.t); if (i > 0 && (i === HT.length || p.t - HT[i - 1] < HT[i] - p.t)) i--; if (i < HT.length && Math.abs(HT[i] - p.t) <= 90000) p.h = Math.round(H[i].v); }
      const w = new Date(t0); return build({ t0, day: localDay(w), time: localTime(w), kind, from: 'Apple Watch' }, P, null, null, o.more);
    };
    return [...run.map(g => make('run', g)), ...walk.map(g => make('walk', g))];
  }

  // ---------- Backup text, checked before anything is saved ----------
  async function unpack(b64) { const s = atob(b64), u = Uint8Array.from(s, c => c.charCodeAt(0)); return new Response(new Blob([u]).stream().pipeThrough(new DecompressionStream('gzip'))).text(); }
  async function pack(text) { const u = new Uint8Array(await new Response(new Blob([text]).stream().pipeThrough(new CompressionStream('gzip'))).arrayBuffer()); let s = ''; for (let i = 0; i < u.length; i += 8192) s += String.fromCharCode(...u.subarray(i, i + 8192)); return btoa(s); }
  async function backup(o, tracks) { const b = { contour: 2, ...o }; if (tracks && Object.keys(tracks).length) { if (typeof CompressionStream === 'undefined') b.tracks = tracks; else b.packed = await pack(JSON.stringify(tracks)); } return JSON.stringify(b); }
  async function restore(text) {
    const bad = Error('That is not a complete backup. Copy all of the saved text and paste it again.'); let j;
    const s = String(text || '').trim(), a = s.indexOf('{'), b = s.lastIndexOf('}'); try { j = JSON.parse(s.slice(a, b + 1)); } catch (e) { throw bad; }
    if (!j || !Array.isArray(j.runs)) throw bad;
    const id = x => typeof x === 'string' && /^[A-Za-z][\w-]{0,60}$/.test(x), day = x => typeof x === 'string' && /^\d{4}-\d\d-\d\d$/.test(x) && !isNaN(Date.parse(x)), num = (x, a, b) => typeof x === 'number' && x >= a && x <= b, obj = x => x && typeof x === 'object' && !Array.isArray(x);
    const pickd = (r, T) => { const o = {}; for (const k in T) if (r[k] != null) { const t = T[k]; if (typeof t === 'number' ? typeof r[k] === 'string' : t(r[k])) o[k] = typeof t === 'number' ? r[k].slice(0, t) : r[k]; } return o; };
    const RUNF = { mv: x => num(x, -1e10, 1e10), cal: x => num(x, 1, 3e4), temp: x => num(x, -60, 60), tt: x => x === 1, hum: x => num(x, 1, 100), ph: x => Array.isArray(x) && x.length > 0 && x.length < 7 && x.every(id), day, time: 5, ts: x => num(x, 0, 1e11), kind: 20, title: 80, from: 60, notes: 2000, ai: 6000, shoe: 60, src: 20, sec: x => num(x, 0, 1e6), dist: x => num(x, 0, 1e6), hr: x => num(x, 20, 250), max: x => num(x, 20, 260), cad: x => num(x, 20, 300), pow: x => num(x, 1, 2500), powm: x => num(x, 1, 2500), elev: x => num(x, 0, 2e4), rpe: x => num(x, 0, 10), steps: x => num(x, 1, 5e5), mus: x => Array.isArray(x) && x.length > 0 && x.length < 8 && x.every(k => ['chest', 'shoulders', 'back', 'arms', 'core', 'glutes', 'legs'].includes(k)), fav: x => x === 1, tag: x => ['race', 'long', 'workout'].includes(x), laps: x => num(x, 2, 99), cut: x => obj(x) && num(x.a, 0, 1e6) && num(x.b, 0, 1e6) && obj(x.o), tr: x => x === 1, beats: x => x === 0 || x === 1, line: x => typeof x === 'string' && x.length < 4000 && /^[\d., -]+$/.test(x), best: x => obj(x) && Object.values(x).every(v => num(v, 0, 1e6)), pp: x => obj(x) && Object.values(x).every(v => num(v, 1, 2500)), hz: x => obj(x) && num(x.a, 20, 250) && Array.isArray(x.s) && x.s.length < 240 && x.s.every(v => num(v, 0, 1e6)) };
    const runs = j.runs.filter(r => obj(r) && id(r.id) && day(r.day) && typeof r.kind === 'string').map(r => ({ sec: 0, dist: 0, ...pickd(r, RUNF), id: r.id }));
    if (j.runs.length && !runs.length) throw bad;
    let tracks = j.tracks; if (typeof j.packed === 'string') try { tracks = JSON.parse(await unpack(j.packed)); } catch (e) { throw bad; }
    const tr = {}; if (obj(tracks)) for (const k in tracks) { const t = tracks[k]; if (id(k) && obj(t) && Array.isArray(t.t) && t.t.length > 1 && t.t.length < 5000) { const o = {}; for (const f of ['t', 'h', 'd', 'm', 'e', 'c', 'w', 'la', 'lo']) if (Array.isArray(t[f]) && t[f].length === t.t.length && t[f].every(Number.isFinite)) o[f] = t[f]; if (Array.isArray(t.laps) && t.laps.length < 100 && t.laps.every(l => obj(l) && ['at', 'end', 'sec', 'dist', 'hr'].every(q => num(l[q], 0, 1e6)))) o.laps = t.laps.map(l => ({ at: l.at, end: l.end, sec: l.sec, dist: l.dist, hr: l.hr, net: Number.isFinite(l.net) ? l.net : null })); if (o.t && o.h) tr[k] = o; } }
    const health = {}; if (obj(j.health)) for (const d in j.health) if (day(d) && obj(j.health[d])) { const v = pickd(j.health[d], { rhr: x => num(x, 20, 200), hrv: x => num(x, 0, 500), sleep: x => num(x, 0, 24), vo2: x => num(x, 5, 100) }); if (Object.keys(v).length) health[d] = v; }
    const list = (q, F, need) => (Array.isArray(q) ? q : []).filter(x => obj(x) && id(x.id)).map(x => ({ ...pickd(x, F), id: x.id })).filter(need);
    const plan = list(j.plan, { day, title: 120, note: 300, type: 20, dist: x => num(x, 0, 2e5), auto: x => x === 1 }, x => x.day && x.title);
    const segs = list(j.segs, { name: 60, kind: 20, len: x => num(x, 50, 2e5), pts: x => Array.isArray(x) && x.length > 1 && x.length < 50 && x.every(p => Array.isArray(p) && p.length === 2 && p.every(Number.isFinite)), efforts: x => obj(x) && Object.values(x).every(v => Array.isArray(v) && v.every(Number.isFinite)) }, x => x.name && x.len && x.pts).map(x => ({ efforts: {}, ...x }));
    const c = obj(j.settings) ? j.settings : {}, settings = pickd(c, { name: 40, unit: x => x === 'mi' || x === 'km', goal: x => num(x, 780, 36000), rd: x => RACE[x] ? x : null, race: day, max: x => num(x, 100, 230), rest: x => num(x, 25, 120), z: x => Array.isArray(x) && x.length === 4 && x.every(Number.isFinite), shoe: 60, past: x => x === 1 ? 1 : null, lday: x => Number.isInteger(x) && num(x, 0, 6), rdays: x => Number.isInteger(x) && num(x, 2, 7), week: x => num(x, 0, 1e6), month: x => num(x, 0, 1e7), year: x => num(x, 0, 1e8), thp: x => num(x, 1, 8), thw: x => num(x, 50, 700), kg: x => num(x, 20, 300), weekT: x => num(x, 0, 1e6), monthT: x => num(x, 0, 1e7), yearT: x => num(x, 0, 1e8), weekN: x => num(x, 0, 1e4), monthN: x => num(x, 0, 1e4), yearN: x => num(x, 0, 1e4), weekE: x => num(x, 0, 1e6), monthE: x => num(x, 0, 1e6), yearE: x => num(x, 0, 1e6), shoes: x => Array.isArray(x) && x.every(q => obj(q) && id(q.id) && typeof q.name === 'string' && num(q.start, 0, 1e7)) });
    const w = j.review, review = obj(w) && typeof w.text === 'string' && w.text && day(w.day) ? { text: w.text.slice(0, 6000), day: w.day } : null;
    const trace = n => x => typeof x === 'string' && x.length < n && /^-?[\d.]+,-?[\d.]+(,-?[\d.]+)?( -?[\d.]+,-?[\d.]+(,-?[\d.]+)?)+$/.test(x);
    const routes = list(j.routes, { name: 60, kind: 20, day, dist: x => num(x, 50, 1e6), elev: x => num(x, 0, 2e4), est: x => x === 1, line: trace(4000), path: trace(20000) }, x => x.name && x.dist && x.line);
    const photos = {}; if (obj(j.photos)) for (const k in j.photos) if (id(k) && typeof j.photos[k] === 'string' && j.photos[k].length < 4e5 && /^data:image\/jpeg;base64,[A-Za-z0-9+/=]+$/.test(j.photos[k])) photos[k] = j.photos[k];
    return { runs, tracks: tr, health, plan, segs, settings, review, routes, photos };
  }

  // ---------- Any file the person picks ----------
  async function read(file, since, tick) {
    const out = [], routes = [], head = new Uint8Array(await file.slice(0, 4).arrayBuffer());
    const one = (text, name) => {
      const tcx = /<TrainingCenterDatabase/.test(text.slice(0, 2000)), p = tcx ? tcxPoints(text) : gpxPoints(text);
      if (!(tcx ? /<\/TrainingCenterDatabase>\s*$/ : /<\/gpx>\s*$/).test(text.slice(-400))) throw Error('That file is cut off. Save it again and choose the new copy.');
      if (!p.length) { const q = tcx ? [] : routePts(text); if (q.length > 1) { const nm = /<(?:trk|rte|metadata)>[\s\S]*?<name>(?:<!\[CDATA\[)?([^<\]]*)/.exec(text); routes.push({ name: (nm ? unesc(nm[1]).trim() : '').slice(0, 60) || name.replace(/\.\w+$/, '').slice(0, 60) || 'Route', pts: q }); } return; }
      if (p.length < 2 || !(p[p.length - 1].t > p[0].t)) return;
      const d = new Date(p[0].t), nm = tcx ? null : /<trk>[\s\S]*?<name>(?:<!\[CDATA\[)?([^<\]]*)/.exec(text);
      const ty = (tcx ? (/Sport="(\w+)"/.exec(text) || [])[1] : (/<type>([^<]*)/.exec(text) || [])[1]) || '';
      const pick = x => /\brun|jog/i.test(x) ? 'run' : /\bhik/i.test(x) ? 'hike' : /\bwalk/i.test(x) ? 'walk' : /\b(bik|cycl|ride\b|riding)/i.test(x) ? 'ride' : '';
      const kind = pick(ty) || pick(name.replace(/[_-]/g, ' ')) || 'run';
      out.push(build({ t0: p[0].t, day: localDay(d), time: localTime(d), kind, title: nm ? unesc(nm[1]).trim().slice(0, 80) : '', from: tcx ? 'TCX file' : 'GPX file', laps: tcx ? tcxLaps(text) : gpxLaps(text), cal: tcx ? [...text.matchAll(/<Calories>\s*(\d+)/g)].reduce((s, m) => s + +m[1], 0) : 0 }, p));
    };
    let xml = null, zip = null;
    if (head[0] === 0x50 && head[1] === 0x4b) {
      zip = await zipEntries(file);
      // The Health export is localised, so find the main file by its folder and by not being the CDA copy.
      const xs = [...zip.values()].filter(e => /\.xml$/i.test(e.name) && !/_cda\.xml$/i.test(e.name) && !e.name.startsWith('__MACOSX')).sort((a, b) => b.csize - a.csize);
      xml = xs[0] && (() => openEntry(file, xs[0], f => tick('Reading Health data', f * .85)));
      const bundle = async () => {
        const g = [...zip.values()].filter(e => /\.(gpx|tcx)$/i.test(e.name) && !e.name.startsWith('__MACOSX'));
        if (!g.length) throw Error('No runs were found in that file. Choose the one you saved from the Health app.');
        let err = null; for (let i = 0; i < g.length; i++) { tick('Reading workouts', i / g.length); try { one(await entryText(file, g[i]), g[i].name); } catch (e) { err = e; } } if (err && !out.length && !routes.length) throw err;
        return { acts: out, days: {}, routes };
      };
      if (!xml || [...zip.keys()].some(n => /\.(gpx|tcx)$/i.test(n)) && !(await peek(await openEntry(file, xs[0]))).includes('<HealthData')) return bundle();
    } else {
      const start = await file.slice(0, 3000).text();
      if (/<HealthData|<!DOCTYPE HealthData/.test(start)) xml = async () => slices(file, 0, file.size, f => tick('Reading Health data', f * .85));
      else if (/<gpx|<TrainingCenterDatabase/.test(start)) { tick('Reading workout', .5); one(await file.text(), file.name || ''); if (!out.length && !routes.length) throw Error('That file has no route or times in it. A treadmill run has no map, so bring it in with Health history further down this page.'); return { acts: out, days: {}, routes }; }
      else throw Error('That file isn’t a run or a Health history. Choose the file you just saved.');
    }
    const h = await readHealth(await xml(), since), list = h.workouts;
    if (!h.root) throw Error('That isn’t a Health history. Choose the file the Health app saved.');
    if (!h.whole) throw Error('That export is cut off partway, so nothing was imported. Export it again from the Health app.');
    for (let i = 0; i < list.length; i++) {
      const w = list[i]; let pts = [];
      tick('Matching routes and heart rate', .85 + .15 * i / list.length);
      if (zip) for (const p of w.routes) { const tailName = p.replace(/^\//, ''), en = [...zip.values()].find(e => e.name.endsWith('/' + tailName) || e.name === tailName); if (en) try { pts = pts.concat(gpxPoints(await entryText(file, en))); } catch (e) { } }
      const b = build(w, pts, h.T, h.H, h);
      // Another app and the Workout app can both log one session: keep the richer copy.
      const k = out.findIndex(o => same(o.run, b.run));
      if (k >= 0) { const a = out[k].run; for (const f of ['cal', 'temp', 'hum']) if (a[f] == null && b.run[f] != null) a[f] = b.run[f]; else if (b.run[f] == null && a[f] != null) b.run[f] = a[f]; }
      if (k < 0) out.push(b); else if ((b.run.line ? 1e9 : 0) + b.run.dist > (out[k].run.line ? 1e9 : 0) + out[k].run.dist) out[k] = b;
    }
    return { acts: out, days: h.days };
  }
  // ---------- month challenges and trophies ----------
  // Pictures are img/<img>.webp. have and want are in `unit`; left is whole days after today.
  const CH = {
    min: { want: 400, unit: 'min', img: 'e-c400', name: '400 minutes', get: r => (r.sec || 0) / 60 },
    dist: { want: 50, unit: 'mi', img: 'e-c50', name: '50-mile run', get: r => r.kind === 'run' ? (r.dist || 0) / MI : 0 },
    climb: { want: 10000, unit: 'ft', img: 'e-c10k', name: '10,000 ft climb', get: r => (r.elev || 0) * 3.28084 },
    days: { want: 12, unit: 'days', img: 'e-c12', name: '12 active days', get: null }
  }, CHK = { ...CH, dist: { want: 80, unit: 'km', img: 'e-c80', name: '80 km run', get: r => r.kind === 'run' ? (r.dist || 0) / 1000 : 0 }, climb: { want: 3000, unit: 'm', img: 'e-c3k', name: '3,000 m climb', get: r => r.elev || 0 } };
  const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const inOrder = L => L.filter(r => r.day).sort((a, b) => (a.day + (a.time || '')) < (b.day + (b.time || '')) ? -1 : 1);
  const chHave = (c, L) => c.get ? L.reduce((t, r) => t + c.get(r), 0) : new Set(L.map(r => r.day)).size;
  function challenges(runs, today, unit = 'mi') {
    const m = today.slice(0, 7), L = runs.filter(r => r.day && r.day.startsWith(m) && r.day <= today), [y, mo] = m.split('-').map(Number), last = new Date(Date.UTC(y, mo, 0)).getUTCDate();
    return Object.entries(unit === 'km' ? CHK : CH).map(([id, c]) => { const have = chHave(c, L); return { id: m + '-' + id, title: MONTHS[mo - 1] + ' ' + c.name, have, want: c.want, unit: c.unit, left: last - +today.slice(8, 10), done: have >= c.want, img: c.img }; });
  }
  const NTH = [1, 10, 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000], ord = n => n + (n % 100 > 10 && n % 100 < 14 ? 'th' : ['th', 'st', 'nd', 'rd'][n % 10] || 'th');
  const FAR = [['5K', 5000, 'e-t5k'], ['10K', 10000, 'e-t10k'], ['15K', 15000, 'e-t15k'], ['Half marathon', 21097.5, 'e-thalf'], ['Marathon', 42195, 'e-tfull']], SUM = [100, 250, 500, 1000];
  // Newest first. Every one is reached by the saved activities themselves.
  function trophies(runs, unit = 'mi') {
    const L = inOrder(runs), out = [], put = (id, title, day, label, img) => out.push({ id, title, day, label, img, n: out.length });
    for (const n of NTH) if (L[n - 1]) put('n' + n, (n === 1 ? 'First' : ord(n)) + ' activity', L[n - 1].day, n === 1 ? 'First Activity' : ord(n) + ' Activity', 'e-t' + n);
    const R = L.filter(r => r.kind === 'run' && r.dist > 0);
    for (const [t, d, img] of FAR) { const r = R.find(r => r.dist >= d); if (r) put('d' + d, 'First ' + t + ' run', r.day, 'First ' + t, img); }
    let sum = 0, i = 0; const per = unit === 'km' ? 1000 : MI, u = unit === 'km' ? 'km' : 'miles';
    for (const r of R) { sum += r.dist / per; while (i < SUM.length && sum >= SUM[i]) { put('s' + SUM[i], SUM[i].toLocaleString('en-US') + ' ' + u + ' of running in all', r.day, SUM[i].toLocaleString('en-US') + ' ' + u, 'e-s' + SUM[i]); i++; } }
    const by = new Map(); for (const r of L) { const m = r.day.slice(0, 7); by.has(m) ? by.get(m).push(r) : by.set(m, [r]); }
    for (const [m, A] of by) for (const [id, c] of Object.entries(unit === 'km' ? CHK : CH)) {
      let t = 0; const seen = new Set(), hit = A.find(r => c.get ? (t += c.get(r)) >= c.want : seen.add(r.day).size >= c.want);
      if (hit) put(m + '-' + id, MONTHS[+m.slice(5) - 1] + ' ' + c.name, hit.day, MONTHS[+m.slice(5) - 1].slice(0, 3) + ' ' + m.slice(0, 4), c.img);
    }
    return out.sort((a, b) => a.day < b.day ? 1 : a.day > b.day ? -1 : b.n - a.n).map(({ n, ...x }) => x);
  }
  return { health, challenges, trophies, calEst, RACE, raceOf, aim, goalSec, routePts, lineLen, gain, evenly, hist, histZones, powBest, powZones, PB, WZ, gpxRoute, trim, fit, gpx, sameRoute, segTimes, intervals, threshold, PZ, paceZones, linePts, MI, BEST, read, build, efforts, splits, adjusted, zones, zoneOf, load, riegel, same, overlap, plan, outlook, paste, backup, restore, localDay, localTime, gpxPoints, tcxPoints };
})();
