// What Claude can ask. Everything here only reads.
const MI = 1609.344, day = { type: 'string', pattern: '^\\d{4}-\\d{2}-\\d{2}$', description: 'YYYY-MM-DD' };
const tool = (name, title, description, properties = {}, required = []) => ({ name, title, description, inputSchema: { type: 'object', properties, required, additionalProperties: false }, annotations: { title, readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false } });
export const tools = [
  tool('training_overview', 'Training overview', 'Start here. When the phone last sent data, goals and heart rate settings, totals for the last 12 weeks, the newest 10 activities, the coming plan and the last 7 days of sleep and recovery.'),
  tool('list_activities', 'List activities', 'Activities, newest first: runs, walks, hikes, rides, swims, weight training and others.', { from: day, to: day, kind: { type: 'string', enum: ['run', 'walk', 'hike', 'ride', 'swim', 'soccer', 'strength', 'other'] }, limit: { type: 'integer', minimum: 1, maximum: 200, default: 50 }, offset: { type: 'integer', minimum: 0, default: 0 } }),
  tool('get_activity', 'One activity', 'Everything about one activity: splits, laps, best efforts, zones data, notes, shoes, weather.', { id: { type: 'string', description: 'id from another tool' } }, ['id']),
  tool('get_activity_samples', 'Second by second', 'What was recorded during one activity: seconds, distance, heart rate, elevation, power, cadence and, if asked, the route.', { id: { type: 'string' }, every: { type: 'integer', minimum: 1, maximum: 600, default: 15, description: 'Seconds between rows' }, route: { type: 'boolean', default: false, description: 'Add latitude and longitude' } }, ['id']),
  tool('get_health_days', 'Daily health', 'Sleep, resting heart rate, heart rate variability and VO2 max by day.', { from: day, to: day }),
  tool('get_plan', 'Training plan', 'Planned workouts by day.', { from: day, to: day }),
  tool('list_documents', 'All saved documents', 'Names of everything Contour saved, such as routes, segments and settings.', { collection: { type: 'string', pattern: '^[a-z]{1,30}$' } }),
  tool('read_document', 'One saved document', 'One document exactly as Contour saved it.', { path: { type: 'string', pattern: '^[A-Za-z0-9_-]+/[A-Za-z0-9_-]+$' } }, ['path'])
];
const round = (v, n = 2) => Math.round(v * 10 ** n) / 10 ** n, clock = s => { s = Math.round(s); const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), p = n => String(n).padStart(2, '0'); return h ? `${h}:${p(m)}:${p(s % 60)}` : `${m}:${p(s % 60)}`; };
const clean = o => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined && v !== null && v !== ''));
const isDay = d => { if (d !== undefined && !/^\d{4}-\d\d-\d\d$/.test(d)) throw Error('Dates look like 2026-12-31'); return d; };
const within = (d, a) => (!isDay(a.from) || d >= a.from) && (!isDay(a.to) || d <= a.to);
const unit = S => S.get('config/main')?.unit === 'km' ? ['km', 1000] : ['mi', MI];
const brief = (r, [u, m]) => clean({
  id: r.id, date: r.day, start: r.time, type: r.kind, title: r.title, ['distance_' + u]: r.dist ? round(r.dist / m) : undefined, time: r.sec ? clock(r.sec) : undefined,
  ['pace_per_' + u]: r.dist > 50 && r.sec && /run|walk|hike/.test(r.kind) ? clock(r.sec / (r.dist / m)) : undefined, avg_hr: r.hr, max_hr: r.max, climb_m: r.elev, calories: r.cal, avg_power_w: r.pow, cadence_spm: r.cad,
  detail_pending: r.fresh ? 'Sent in the background. Splits and samples follow when Contour is next opened.' : undefined
});
// a workout sent in the background is replaced once the app has read it fully
const activities = S => {
  const L = S.all('runs').filter(r => r.day && r.kind), gone = S.get('config/gone')?.ids || {}, T = L.filter(r => r.ts);
  const over = f => T.some(r => Math.min(r.ts + r.sec, f.ts + f.sec) - Math.max(r.ts, f.ts) > f.sec * .5);
  return L.concat(S.all('fresh').filter(f => f.day && f.kind && !over(f) && !gone[f.id]).map(f => ({ ...f, fresh: 1 }))).sort((a, b) => (b.day + (b.time || '')).localeCompare(a.day + (a.time || '')));
};
const one = (S, id) => { const r = activities(S).find(r => r.id === id); if (!r) throw Error('There is no activity with that id. Ids come from list_activities.'); return r; };
const monday = d => { const t = new Date(d + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() - (t.getUTCDay() + 6) % 7); return t.toISOString().slice(0, 10); };
const add = (d, n) => { const t = new Date(d + 'T12:00:00Z'); t.setUTCDate(t.getUTCDate() + n); return t.toISOString().slice(0, 10); };
const health = (S, a) => S.all('health').flatMap(y => Object.entries(y.days || {})).filter(([d]) => within(d, a)).sort().map(([date, v]) => clean({ date, sleep_h: v.sleep, resting_hr: v.rhr, hrv_ms: v.hrv, vo2max: v.vo2 }));
const plan = (S, a) => S.all('plan').filter(p => p.day && within(p.day, a)).sort((x, y) => x.day.localeCompare(y.day)).map(p => clean({ date: p.day, title: p.title, type: p.type, note: p.note, ['distance_' + unit(S)[0]]: p.dist ? round(p.dist / unit(S)[1]) : undefined }));
export function splits(k, len) {
  if (!k?.d) return []; const T = k.m?.at(-1) ? k.m : k.t, n = k.d.length, tot = k.d[n - 1], out = [];
  const at = x => { let i = 1; while (i < n - 1 && k.d[i] < x) i++; const s = k.d[i] - k.d[i - 1], f = s ? Math.min(1, Math.max(0, (x - k.d[i - 1]) / s)) : 1; return { t: T[i - 1] + f * (T[i] - T[i - 1]), i }; };
  for (let x = 0, a = { t: T[0], i: 0 }; x < tot - len * .05; x += len) { const end = Math.min(tot, x + len), b = at(end), h = k.h.slice(a.i, b.i + 1).filter(Boolean); out.push({ m: end - x, sec: b.t - a.t, hr: h.length ? Math.round(h.reduce((s, v) => s + v, 0) / h.length) : null, net: k.e ? Math.round(k.e[b.i] - k.e[a.i]) : null }); a = b; }
  return out;
}
const jobs = {
  training_overview(a, S) {
    const U = unit(S), L = activities(S), c = S.get('config/main') || {}, now = new Date().toISOString().slice(0, 10), weeks = {};
    for (let i = 11, w = monday(now); i >= 0; i--) weeks[add(w, -7 * i)] = { run: 0, runs: 0, sec: 0, all: 0 };
    for (const r of L) { const w = weeks[monday(r.day)]; if (!w) continue; w.all++; w.sec += r.sec || 0; if (r.kind === 'run') { w.runs++; w.run += r.dist || 0; } }
    return clean({ phone_last_sent: S.synced, units: U[0], activities_saved: L.length, name: c.name, race_day: c.race, race_goal: c.goal ? clock(c.goal) : undefined, max_hr: c.max, resting_hr: c.rest, heart_rate_zone_limits: c.z,
      weeks: Object.entries(weeks).map(([week_of, w]) => ({ week_of, ['run_' + U[0]]: round(w.run / U[1]), runs: w.runs, all_activities: w.all, time: clock(w.sec) })), newest: L.slice(0, 10).map(r => brief(r, U)), coming_plan: plan(S, { from: now, to: add(now, 14) }), last_days: health(S, { from: add(now, -7) }) });
  },
  list_activities(a, S) {
    const L = activities(S).filter(r => within(r.day, a) && (!a.kind || r.kind === a.kind)), o = Math.max(0, a.offset | 0), n = Math.min(200, Math.max(1, a.limit ?? 50 | 0));
    return clean({ phone_last_sent: S.synced, found: L.length, activities: L.slice(o, o + n).map(r => brief(r, unit(S))), next_offset: o + n < L.length ? o + n : undefined });
  },
  get_activity(a, S) {
    const r = one(S, a.id), U = unit(S), k = r.fresh ? null : S.get('tracks/' + r.id), shoe = (S.get('config/main')?.shoes || []).find(s => s.id === r.shoe);
    return clean({ ...brief(r, U), notes: r.notes, effort_1_to_10: r.rpe, shoes: shoe?.name, muscles: r.mus, temperature_c: r.temp, humidity_pct: r.hum, source: r.from, best_efforts: r.best && Object.fromEntries(Object.entries(r.best).map(([n, s]) => [n, clock(s)])), best_power_w_by_seconds: r.pp, heart_rate_seconds: r.hz && { from_bpm: r.hz.a, seconds_at_each_bpm: r.hz.s },
      splits: k ? splits(k, U[1]).map((s, i) => clean({ n: i + 1, ['length_' + U[0]]: round(s.m / U[1]), time: clock(s.sec), ['pace_per_' + U[0]]: clock(s.sec / (s.m / U[1])), avg_hr: s.hr, net_climb_m: s.net })) : undefined,
      laps: k?.laps?.map((l, i) => clean({ n: i + 1, ['distance_' + U[0]]: round(l.dist / U[1]), time: clock(l.sec), avg_hr: l.hr })) });
  },
  get_activity_samples(a, S) {
    const r = one(S, a.id), k = r.fresh ? null : S.get('tracks/' + r.id); if (!k?.t) throw Error(r.fresh ? 'The detail arrives when Contour is next opened on the iPhone.' : 'Nothing was recorded second by second for this activity.');
    const cols = [['second', 't'], ['distance_m', 'd'], ['hr', 'h'], ['elevation_m', 'e'], ['power_w', 'w'], ['cadence_spm', 'c'], ...(a.route ? [['lat', 'la'], ['lon', 'lo']] : [])].filter(([, c]) => k[c]), every = Math.max(1, a.every ?? 15), rows = []; let next = 0;
    k.t.forEach((t, i) => { if (t >= next || i === k.t.length - 1) { rows.push(cols.map(([, c]) => k[c][i])); next = t + every; } });
    return { id: r.id, columns: cols.map(c => c[0]), rows };
  },
  get_health_days: (a, S) => ({ phone_last_sent: S.synced, days: health(S, a) }),
  get_plan: (a, S) => ({ plan: plan(S, a) }),
  list_documents: (a, S) => ({ documents: S.paths(a.collection) }),
  read_document(a, S) { const d = S.get(String(a.path)); if (!d) throw Error('There is no document with that name.'); return d; }
};
export const call = (name, a, S) => jobs[name](a, S);
