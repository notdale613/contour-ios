/* Dark vector street map drawn behind the route. Needs city.js (window.CITY). */
(function () {
  'use strict';
  var U = 1e-5, FONT = '-apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif';
  var data = null;

  function decode() {
    var C = window.CITY, bin = atob(C.d), len = bin.length, p = 0;
    function num() {
      var r = 0, m = 1, b;
      do { b = bin.charCodeAt(p++); r += (b & 127) * m; m *= 128; } while (b > 127);
      return r;
    }
    function delta() { var v = num(); return v % 2 ? -(v + 1) / 2 : v / 2; }
    var feats = [], pts = [];
    while (p < len) {
      var x = 0, y = 0, c = num(), n = num(), start = pts.length, a = 1e9, b = 1e9, d = -1e9, e = -1e9;
      for (var i = 0; i < n; i++) {
        x += delta(); y += delta();
        pts.push(x, y);
        if (x < a) a = x; if (x > d) d = x;
        if (y < b) b = y; if (y > e) e = y;
      }
      feats.push({ c: c, s: start, e: pts.length, a: a, b: b, d: d, f: e });
    }
    var by = [];
    for (var k = 0; k < 10; k++) by[k] = [];
    feats.forEach(function (f) { by[f.c].push(f); });
    data = { pts: Int32Array.from(pts), by: by };
  }

  function covers(lat, lon) {
    var o = (window.CITY || { o: [35.13, 31.72, 35.27, 31.85] }).o;
    return lon >= o[0] && lon <= o[2] && lat >= o[1] && lat <= o[3];
  }

  // Streets as a net of points about 25 m apart, for drawing routes that follow them. Built the first time it is needed.
  var net = null, prepping = null;
  // the work comes in small steps so a phone can keep drawing in between
  function* building() {
    if (!data) decode(); yield;
    var pts = data.pts, id = new Map(), X = [], Y = [], A = [], par = [], cnt = 0;
    function node(x, y) { var k = x * 65536 + y, n = id.get(k); if (n === undefined) { n = X.length; id.set(k, n); X.push(x); Y.push(y); A.push([]); par.push(n); } return n; }
    function top(i) { while (par[i] !== i) i = par[i] = par[par[i]]; return i; }
    for (var c of [3, 4, 5, 9]) for (var f of data.by[c]) {
      for (var i = f.s + 2, a = node(pts[f.s], pts[f.s + 1]); i < f.e; i += 2) {
        var x0 = pts[i - 2], y0 = pts[i - 1], x1 = pts[i], y1 = pts[i + 1], n = Math.ceil(Math.hypot((x1 - x0) * .85, y1 - y0) / 24) || 1;
        for (var q = 1; q <= n; q++) { var b = node(Math.round(x0 + (x1 - x0) * q / n), Math.round(y0 + (y1 - y0) * q / n)); if (b !== a) { A[a].push(b); A[b].push(a); par[top(a)] = top(b); } a = b; }
      }
      if (++cnt % 100 === 0) yield;
    }
    var size = {}, big = -1, g = new Map(); for (i = 0; i < X.length; i++) { var t = top(i); size[t] = (size[t] || 0) + 1; if (big < 0 || size[t] > size[big]) big = t; if (i % 4000 === 0) yield; }
    for (i = 0; i < X.length; i++) { if (top(i) === big) { var k = (X[i] >> 7) * 4096 + (Y[i] >> 7), l = g.get(k); if (l) l.push(i); else g.set(k, [i]); } if (i % 4000 === 0) yield; }
    net = { X: X, Y: Y, A: A, g: g };
  }
  function build() { for (var x of building()); }
  function rest() { return new Promise(function (r) { setTimeout(r); }); }
  function prep() {
    if (net) return Promise.resolve();
    return prepping || (prepping = (async function () { var it = building(), t = performance.now(); while (!it.next().done) if (performance.now() - t > 10) { await rest(); if (net) return; t = performance.now(); } })());
  }
  function near(x, y, far) {
    var b = -1, d = far || 110, w = Math.ceil(d / 128); for (var i = -w; i <= w; i++) for (var j = -w; j <= w; j++) (net.g.get(((x >> 7) + i) * 4096 + (y >> 7) + j) || []).forEach(function (n) { var q = Math.hypot((net.X[n] - x) * .85, net.Y[n] - y); if (q < d) { d = q; b = n; } }); return b;
  }
  // The way along the streets between two places as [lat, lon] points, or null when no street is close or the way round is far too long
  function street(p, q, opt) {
    opt = opt || {}; var used = opt.used;
    var C = window.CITY; if (!C) return null; if (!net) build();
    function u(z) { return [Math.round((z[1] - C.o[0]) / U), Math.round((z[0] - C.o[1]) / U)]; }
    var a = u(p), b = u(q), s = near(a[0], a[1], opt.far), e = near(b[0], b[1], opt.far); if (s < 0 || e < 0) return null;
    var X = net.X, Y = net.Y, G = new Map([[s, 0]]), from = new Map(), done = new Set(), ex = X[e], ey = Y[e], H = [], air = Math.hypot((X[s] - ex) * .85, Y[s] - ey), max = air * (used ? 6 : 3) + 500;
    function push(f, n) { var i = H.length; H.push([f, n]); while (i) { var r = i - 1 >> 1; if (H[r][0] <= f) break; H[i] = H[r]; i = r; } H[i] = [f, n]; }
    function pop() { var t = H[0], l = H.pop(), n = H.length, i = 0; if (n) { for (;;) { var c = i * 2 + 1; if (c >= n) break; if (c + 1 < n && H[c + 1][0] < H[c][0]) c++; if (H[c][0] >= l[0]) break; H[i] = H[c]; i = c; } H[i] = l; } return t; }
    push(air, s);
    while (H.length) {
      var t = pop(), n = t[1]; if (t[0] > max) return null; if (done.has(n)) continue; done.add(n);
      if (n === e) { var out = []; for (; n !== undefined; n = from.get(n)) { out.push([C.o[1] + Y[n] * U, C.o[0] + X[n] * U]); if (used) { if (used.has(n)) opt.again = (opt.again || 0) + 1; used.add(n); } } return out.reverse(); }
      var N = net.A[n], gn = G.get(n); for (var i = 0; i < N.length; i++) { var m = N[i], w = gn + Math.hypot((X[m] - X[n]) * .85, Y[m] - Y[n]) * (used && used.has(m) ? 3 : 1), o = G.get(m); if (o === undefined || w < o) { G.set(m, w); from.set(m, n); push(w + Math.hypot((X[m] - ex) * .85, Y[m] - ey), m); } }
    }
    return null;
  }

  // A round trip of about `want` metres from p. Another number n gives another direction. Works in short steps; null when none fits.
  async function loop(p, want, n) {
    await prep(); var kx = Math.cos(p[0] * Math.PI / 180) * 111195, ky = 111195, best = null;
    for (var b = 0; b < 10; b++) {
      var dir = ((n + b) * 2.4) % 6.2832, r = want / 7.6, turn = (n + b) % 2 ? 1 : -1;
      for (var k = 0; k < 4; k++) {
        var cx = p[1] + Math.cos(dir) * r / kx, cy = p[0] + Math.sin(dir) * r / ky, W = [p]; for (var i = 1; i < 4; i++) { var a = dir + Math.PI + turn * i * Math.PI / 2; W.push([cy + Math.sin(a) * r / ky, cx + Math.cos(a) * r / kx]); } W.push(p);
        if (W.some(function (w) { return !covers(w[0], w[1]); })) break;
        var used = new Set(), out = [], bad = false, again = 0, len = 0;
        for (i = 1; i < 5 && !bad; i++) { var o = { used: used, far: 500 }, s = street(out.length ? out[out.length - 1] : W[i - 1], W[i], o); if (!s) bad = true; else { again += Math.max(0, (o.again || 0) - 1); out = out.concat(out.length ? s.slice(1) : s); } await rest(); }
        if (bad) { r *= .85; continue; }
        // cut short dead ends, where the line goes in and straight back out
        var cl = []; for (var c of out) { var m = cl.length; if (m > 1 && cl[m - 2][0] === c[0] && cl[m - 2][1] === c[1]) cl.pop(); else cl.push(c); } if (cl.length < 10) break; out = cl;
        for (i = 1; i < out.length; i++) len += Math.hypot((out[i][1] - out[i - 1][1]) * kx, (out[i][0] - out[i - 1][0]) * ky);
        var off = Math.abs(len / want - 1), rep = again / out.length, sc = off * 2 + rep; if (!best || sc < best.sc) best = { n: n + b, sc: sc, off: off, pts: out, len: len };
        if (off < .06) break; r *= Math.max(.5, Math.min(1.8, want / len));
      }
      if (best && best.sc < .3) break;
    }
    return best && best.off < .25 ? { pts: best.pts, n: best.n } : null;
  }

  // Height of the ground in metres from hills.js, a grid of heights about 95 m apart
  var hgt = null;
  function height(lat, lon) {
    var G = window.HILLS; if (!G) return 0; if (!hgt) { var b = atob(G.d); hgt = new Uint16Array(b.length / 2); for (var i = 0; i < hgt.length; i++) hgt[i] = b.charCodeAt(i * 2) | b.charCodeAt(i * 2 + 1) << 8; }
    var x = Math.max(0, Math.min(G.nx - 1.001, (lon - G.o[0]) / (G.o[2] - G.o[0]) * (G.nx - 1))), y = Math.max(0, Math.min(G.ny - 1.001, (lat - G.o[1]) / (G.o[3] - G.o[1]) * (G.ny - 1))), c = Math.floor(x), r = Math.floor(y), n = r * G.nx + c, u = x - c, w = y - r;
    return G.lo + ((hgt[n] * (1 - u) + hgt[n + 1] * u) * (1 - w) + (hgt[n + G.nx] * (1 - u) + hgt[n + G.nx + 1] * u) * w) / G.k;
  }
  // The same line with a height on every point, long straight parts filled in. Evened out over about 150 m so the grid adds no false climbs.
  function heights(P) {
    var Q = [], D = [0], i, j, kx = Math.cos(P[0][0] * Math.PI / 180) * 111195; function gap(a, b) { return Math.hypot((b[1] - a[1]) * kx, (b[0] - a[0]) * 111195); }
    for (i = 0; i < P.length; i++) { if (i) { var a = P[i - 1], n = Math.min(400, Math.ceil(gap(a, P[i]) / 40)); for (j = 1; j < n; j++) Q.push([a[0] + (P[i][0] - a[0]) * j / n, a[1] + (P[i][1] - a[1]) * j / n]); } Q.push(P[i]); }
    var E = Q.map(function (p, i) { if (i) D.push(D[i - 1] + gap(Q[i - 1], p)); return height(p[0], p[1]); }), at = 0;
    return Q.map(function (p, i) { var s = 0, w = 0; while (D[i] - D[at] > 150) at++; for (var j = at; j < Q.length && D[j] - D[i] < 150; j++) { var u = Math.exp(-Math.pow((D[j] - D[i]) / 75, 2)) * ((D[j + 1] || D[j]) - (D[j - 1] || 0) + 1); s += u * E[j]; w += u; } return [p[0], p[1], Math.round(s / w * 10) / 10]; });
  }

  function paint(canvas, v) {
    var C = window.CITY;
    if (!C) return;
    if (!data) decode();
    var W = v.W, H = v.H, s = v.s;
    var cw = v.px ? W : canvas.clientWidth || W, dpr = v.px || Math.min(window.devicePixelRatio || 1, v.dpr || 3);
    canvas.width = Math.round(cw * dpr);
    canvas.height = Math.round(cw * H / W * dpr);
    var g = canvas.getContext('2d');
    g.setTransform(canvas.width / W, 0, 0, canvas.height / H, 0, 0);
    g.fillStyle = '#3b4453';
    g.fillRect(0, 0, W, H);

    // data units -> logical: px = ax + X*kx, py = ay - Y*ky
    var kx = U * v.k * s, ky = U * s;
    var ax = v.ox + (C.o[0] * v.k - v.x0) * s, ay = H - v.oy - (C.o[1] - v.y0) * s;
    var pad = 20;
    var vx0 = (-pad - ax) / kx, vx1 = (W + pad - ax) / kx;
    var vy0 = (ay - H - pad) / ky, vy1 = (ay + pad) / ky;
    var pts = data.pts;
    var mpu = 111320 / s; // metres per logical unit

    function path(cls, close) {
      var list = data.by[cls];
      g.beginPath();
      for (var j = 0; j < list.length; j++) {
        var f = list[j];
        if (f.d < vx0 || f.a > vx1 || f.f < vy0 || f.b > vy1) continue;
        var lx = ax + pts[f.s] * kx, ly = ay - pts[f.s + 1] * ky;
        g.moveTo(lx, ly);
        for (var i = f.s + 2; i < f.e; i += 2) {
          var X = ax + pts[i] * kx, Y = ay - pts[i + 1] * ky;
          if (i < f.e - 2 && Math.abs(X - lx) + Math.abs(Y - ly) < 0.8) continue;
          g.lineTo(X, Y); lx = X; ly = Y;
        }
        if (close) g.closePath();
      }
    }
    function fill(cls, color) { path(cls, true); g.fillStyle = color; g.fill(); }
    function line(cls, width, color, dash, cap) {
      path(cls);
      g.lineWidth = width; g.strokeStyle = color;
      g.lineCap = cap || 'round'; g.lineJoin = 'round';
      g.setLineDash(dash || []);
      g.stroke();
      g.setLineDash([]);
    }
    // real width in metres, clamped to logical units
    function wd(m, lo, hi) { return Math.max(lo, Math.min(hi, m / mpu)); }

    fill(0, '#3a5a55');
    fill(1, '#3a6a5c');
    fill(2, '#2f4a66');
    if (mpu < 9) {
      g.globalAlpha = Math.min(0.9, (9 - mpu) / 5);
      line(9, wd(3, 1.6, 3) + 1.6, '#2f3843', null, 'butt'); line(9, wd(3, 1.6, 3), '#b3bfae', [7, 3.4], 'butt');
      g.globalAlpha = 1;
    }
    var c3 = wd(8, 1.7, 13), c4 = wd(12, 2.4, 17), c5 = wd(16, 3, 21), dk = '#2d3540';
    line(3, c3 + 1.8, dk); line(4, c4 + 1.8, dk); line(5, c5 + 1.8, dk);
    line(3, c3, '#515a6a');
    line(4, c4, '#5c677b');
    line(5, c5, '#636e84');
    var mw = wd(20, 4, 25);
    line(6, mw + 2.4, '#4c5566');
    line(6, mw, '#888e9d');
    var rw = wd(5, 1.4, 6);
    line(7, rw, '#737c92', null, 'butt');
    line(7, rw * 0.5, '#3b4453', [8, 8], 'butt');

    labels(g, C, W, H, kx, ky, ax, ay);
    if (v.bare) return;

    g.font = '12px ' + FONT;
    g.textAlign = 'left'; g.textBaseline = 'alphabetic'; g.direction = 'ltr';
    g.lineJoin = 'round'; g.lineWidth = 3;
    g.strokeStyle = 'rgba(26,31,42,.75)';
    g.strokeText('© OpenStreetMap, Overture', 32 * Math.min(1, W / 375), H - 5);
    g.fillStyle = 'rgba(232,234,238,.94)';
    g.fillText('© OpenStreetMap, Overture', 32 * Math.min(1, W / 375), H - 5);
  }

  function labels(g, C, W, H, kx, ky, ax, ay) {
    var cand = [], i, j;
    for (i = 0; i < C.n.length; i++) {
      var n = C.n[i];
      var x = ax + n[0] * kx, y = ay - n[1] * ky;
      if (x < 0 || x > W || y < 0 || y > H) continue;
      // screen angle and on-screen length of the street
      var t = n[2] * Math.PI / 180;
      var ex = Math.cos(t) * kx, ey = Math.sin(t) * ky;
      var sl = n[3] * Math.hypot(ex, ey);
      var ang = Math.atan2(-ey, ex);
      if (ang > Math.PI / 2) ang -= Math.PI;
      if (ang < -Math.PI / 2) ang += Math.PI;
      cand.push({ x: x, y: y, a: ang, l: sl, c: n[4], t: n[5] });
    }
    cand.sort(function (p, q) { return q.c - p.c || q.l - p.l; });

    var size = 24, placed = [], boxes = [], count = 0;
    var max = Math.max(4, Math.min(8, Math.round(W * H / 85000)));
    g.font = '400 ' + size + 'px ' + FONT;
    g.textAlign = 'center'; g.textBaseline = 'middle'; g.lineJoin = 'round';
    // neighbourhood names first, in spaced capitals; they may run past the edge
    var hoods = (C.h || []).map(function (h) { return { x: ax + h[0] * kx, y: ay - h[1] * ky, t: h[2].toUpperCase().split('').join('\u200a') }; }).filter(function (h) { return h.x > -20 && h.x < W + 20 && h.y > 26 && h.y < H - 16; }), hc = [];
    hoods.sort(function (p, q) { return Math.hypot(p.x - W / 2, p.y - H / 2) - Math.hypot(q.x - W / 2, q.y - H / 2); });
    hoods.forEach(function (h) {
      if (hc.length > 4 || hc.some(function (p) { return Math.abs(p.y - h.y) < 90 && Math.abs(p.x - h.x) < 330; })) return;
      var tw = g.measureText(h.t).width, k; if (h.x - tw / 2 < 230 && h.y > H - 44) return; hc.push(h);
      for (k = -tw / 2; k <= tw / 2; k += size) boxes.push([h.x + k, h.y]);
      g.lineWidth = 5; g.strokeStyle = 'rgba(42,48,58,.85)'; g.strokeText(h.t, h.x, h.y); g.fillStyle = '#abb1bb'; g.fillText(h.t, h.x, h.y);
    });
    // second pass relaxes the length rule if the view is still sparse
    [1, 0.65].forEach(function (need, pass) {
      for (i = 0; i < cand.length && count < (pass ? Math.min(max, 5) : max); i++) {
        var c = cand[i];
        if (c.used || placed.some(function (p) {
          return p.t === c.t || Math.hypot(p.x - c.x, p.y - c.y) < 60;
        })) continue;
        var tw = g.measureText(c.t).width;
        if (c.l < tw * need) continue;
        // cover the rotated text with small circles-as-boxes
        var mine = [], ca = Math.cos(c.a), sa = Math.sin(c.a), r = size * 0.65, ok = true;
        var steps = Math.max(1, Math.ceil(tw / size));
        for (j = 0; j <= steps && ok; j++) {
          var d = (j / steps - 0.5) * (tw - size);
          var px = c.x + ca * d, py = c.y + sa * d;
          if (px < r + 4 || px > W - r - 4 || py < r + 4 || py > H - r - 4 ||
              (px < 205 && py > H - 30)) ok = false;
          for (var q = 0; q < boxes.length && ok; q++) {
            if (Math.hypot(boxes[q][0] - px, boxes[q][1] - py) < r * 2 + 8) ok = false;
          }
          mine.push([px, py]);
        }
        if (!ok) continue;
        boxes.push.apply(boxes, mine);
        placed.push(c); c.used = true; count++;
        g.save();
        g.translate(c.x, c.y);
        g.rotate(c.a);
        g.direction = /[\u0590-\u08ff]/.test(c.t) ? 'rtl' : 'ltr';
        g.lineWidth = 5; g.strokeStyle = 'rgba(42,48,58,.95)';
        g.strokeText(c.t, 0, 0);
        g.fillStyle = '#c9ced6';
        g.fillText(c.t, 0, 0);
        g.restore();
      }
    });
  }

  // Away from the built-in streets: plain ground with squares of a known size, so distances can still be judged
  function ground(canvas, v) {
    var W = v.W, H = v.H, cw = canvas.clientWidth || W, dpr = Math.min(window.devicePixelRatio || 1, v.dpr || 3);
    canvas.width = Math.round(cw * dpr); canvas.height = Math.round(cw * H / W * dpr);
    var g = canvas.getContext('2d'); g.setTransform(canvas.width / W, 0, 0, canvas.height / H, 0, 0);
    var b = g.createRadialGradient(W / 2, H * .45, 0, W / 2, H * .45, Math.max(W, H) * .7); b.addColorStop(0, '#343c49'); b.addColorStop(1, '#20252d'); g.fillStyle = b; g.fillRect(0, 0, W, H);
    var per = v.s / 111320, q = [.05, .1, .25, .5, 1, 2, 5, 10, 25, 50].find(function (m) { return m * v.U * per > 78; }) || 100, st = q * v.U * per, i;
    function rules(d, c) { g.beginPath(); for (i = (v.ox % d + d) % d; i < W; i += d) { g.moveTo(i, 0); g.lineTo(i, H); } for (i = ((H - v.oy) % d + d) % d; i < H; i += d) { g.moveTo(0, i); g.lineTo(W, i); } g.strokeStyle = c; g.lineWidth = 1.4; g.stroke(); }
    rules(st / 4, 'rgba(255,255,255,.035)'); rules(st, 'rgba(255,255,255,.1)');
    g.font = '20px ' + FONT; g.textAlign = 'left'; g.fillStyle = 'rgba(220,224,232,.7)'; g.fillText('Squares are ' + q + ' ' + v.un, 16, H - 16);
  }

  // Tilted view: a grid of ground shaped by the run's own heights, and the route as a ribbon above it
  function fly(canvas, k, o) {
    var n = k.t.length, step = Math.max(1, Math.ceil(n / 300)), I = [], i, j, R = Math.PI / 180;
    for (i = 0; i < n; i += step) I.push(i); if (I[I.length - 1] !== n - 1) I.push(n - 1);
    var N = I.length, c = Math.cos(k.la[0] * R), X = I.map(function (i) { return (k.lo[i] - k.lo[0]) * 111320 * c; }), Y = I.map(function (i) { return (k.la[i] - k.la[0]) * 111320; });
    function mm(a) { return [Math.min.apply(null, a), Math.max.apply(null, a)]; }
    var bx = mm(X), by = mm(Y), cx = (bx[0] + bx[1]) / 2, cy = (by[0] + by[1]) / 2, ext = Math.max(bx[1] - bx[0], by[1] - by[0], 200);
    X = X.map(function (v) { return v - cx; }); Y = Y.map(function (v) { return v - cy; });
    // in the city the ground has its own heights; the run's are laid on it, moved by the small difference between the two
    var dem = o.map && window.HILLS ? function (x, y) { return height(k.la[0] + (y + cy) / 111320, k.lo[0] + (x + cx) / 111320 / c); } : null;
    var E = I.map(function (i, m) { if (!k.e && dem) return dem(X[m], Y[m]); if (!k.e) return 0; var s = 0, m = 0; for (var q = Math.max(0, i - 4); q <= Math.min(n - 1, i + 4); q++) { s += k.e[q]; m++; } return s / m; }), be = mm(E), hz = be[1] - be[0], up = hz > 3 ? Math.max(1, Math.min(9, ext * .17 / hz)) : 1; if (dem) { var all = E.slice(); for (i = 0; i < 169; i++) all.push(dem((i % 13 / 12 - .5) * ext * 1.3, (Math.floor(i / 13) / 12 - .5) * ext * 1.3)); all = mm(all); up = Math.max(1, Math.min(3.5, ext * .22 / Math.max(1, all[1] - all[0]))); } var off = dem && E.map(function (e, i) { return e - dem(X[i], Y[i]); }), Z = E.map(function (e) { return (e - be[0]) * up; });
    var V = I.map(function (i) { var a = i, b = i; while (a > 0 && k.t[i] - k.t[a] < 20) a--; while (b < n - 1 && k.t[b] - k.t[i] < 20) b++; return (k.d[b] - k.d[a]) / Math.max(1, k.t[b] - k.t[a]); });
    var sv = V.slice().sort(function (a, b) { return a - b; }), lo = sv[Math.floor(N * .08)], hi = sv[Math.floor(N * .95)], md = sv[N >> 1], lo = Math.min(lo, md * .95), hi = Math.max(hi, md * 1.05), F = V.map(function (v) { return Math.max(0, Math.min(1, (v - lo) / (hi - lo))); });
    var S = [[38, 124, 255], [255, 206, 140], [252, 82, 0]];
    function rgb(f, d) { var q = f < .5 ? 0 : 1, t = f * 2 - q, a = S[q], b = S[q + 1]; return 'rgba(' + [0, 1, 2].map(function (i) { return Math.round((a[i] + (b[i] - a[i]) * t) * (d || 1)); }).join(',') + ','; }
    // ground: near the route it follows its heights and pace, further out it settles to a flat grey
    var G = 27, P = [], gs = ext * 1.55, mean = Z.reduce(function (a, b) { return a + b; }, 0) / N, sk = Math.max(1, Math.floor(N / 70));
    for (j = 0; j < G; j++) for (i = 0; i < G; i++) {
      var x = (i / (G - 1) - .5) * gs, y = (j / (G - 1) - .5) * gs, w = 0, z = 0, f = 0, near = 1e18;
      for (var q = 0; q < N; q += sk) { var d = (X[q] - x) * (X[q] - x) + (Y[q] - y) * (Y[q] - y), u = 1 / Math.pow(d + ext * ext * .0009, 1.6); w += u; z += u * Z[q]; f += u * F[q]; if (d < near) near = d; }
      var far = Math.exp(-near / (ext * ext * .09)), tint = Math.exp(-near / (ext * ext * .006)); P.push([x, y, mean + (z / w - mean) * far, f / w, tint, Math.max(.1, 1 - Math.hypot(x, y) / (gs * .62))]);
    }
    var lift = ext * .035, yaw = -.55, tilt = .82, turn = 0, at = o.still ? 1 : 0, t0 = 0, raf = 0, W, H, g = canvas.getContext('2d'), said = 0;
    // the streets, painted once and laid over the hills by the graphics chip
    var gl = o.map && window.CITY && land();
    function land() {
      var cv = document.createElement('canvas'), q = { antialias: true, alpha: true, premultipliedAlpha: false }, g2 = cv.getContext('webgl2', q); if (!g2) return null;
      var M = 72, size = ext * 3.3, deg = size / 111320, T = document.createElement('canvas'), LW = 1700; cv.setAttribute('aria-hidden', 'true');
      paint(T, { W: LW, H: LW, k: c, x0: k.lo[0] * c + (cx - size / 2) / 111320, y0: k.la[0] + (cy - size / 2) / 111320, s: LW / deg, ox: 0, oy: 0, px: 1.35, bare: 1 });
      function hz(x, y) { var w = 0, z = 0, near = 1e18; for (var q = 0; q < N; q += sk) { var d = (X[q] - x) * (X[q] - x) + (Y[q] - y) * (Y[q] - y), u = 1 / Math.pow(d + ext * ext * .0006, 1.6); w += u; z += u * (dem ? off[q] : Z[q]); if (d < near) near = d; } if (dem) return (dem(x, y) + z / w - be[0]) * up; return mean + (z / w - mean) * Math.exp(-near / (ext * ext * .09)); }
      var V = new Float32Array((M + 1) * (M + 1) * 4), I = new Uint16Array(M * M * 6), Hh = [], n = 0, st = size / M, i, j;
      for (j = 0; j <= M; j++) for (i = 0; i <= M; i++) Hh.push(hz(-size / 2 + i * st, -size / 2 + j * st));
      for (j = 0; j <= M; j++) for (i = 0; i <= M; i++) { var a = j * (M + 1) + i, dx = Hh[i < M ? a + 1 : a] - Hh[i ? a - 1 : a], dy = Hh[j < M ? a + M + 1 : a] - Hh[j ? a - M - 1 : a]; V.set([-size / 2 + i * st, -size / 2 + j * st, Hh[a], 1 - Math.max(-.14, Math.min(.13, (dx * .7 - dy * .7) / (2 * st) * .5))], a * 4); }
      for (j = 0; j < M; j++) for (i = 0; i < M; i++) { var b = j * (M + 1) + i; I.set([b, b + 1, b + M + 1, b + 1, b + M + 2, b + M + 1], n); n += 6; }
      function sh(t, s) { var x = g2.createShader(t); g2.shaderSource(x, s); g2.compileShader(x); return x; }
      var P = g2.createProgram(); g2.attachShader(P, sh(g2.VERTEX_SHADER, '#version 300 es\nin vec4 p;uniform vec4 a,b,e;out vec2 t;out float l,r;void main(){float x=p.x*a.x-p.y*a.y,d=p.x*a.y+p.y*a.x,z=p.z-e.y,w=1.+(d*b.y-z*b.x)/b.z;t=p.xy/e.x+.5;l=p.w;r=length(p.xy)/e.x*2.;gl_Position=vec4(e.z*w+a.z*x,e.w*w+a.w*(d*b.x+z*b.y),1.105*w-.42,w);}'));
      g2.attachShader(P, sh(g2.FRAGMENT_SHADER, '#version 300 es\nprecision mediump float;in vec2 t;in float l,r;uniform sampler2D m;out vec4 o;void main(){vec3 c=texture(m,t).rgb*l*.86;o=vec4(c,1.-smoothstep(.7,.98,r));}')); g2.linkProgram(P); if (!g2.getProgramParameter(P, g2.LINK_STATUS)) return null; g2.useProgram(P);
      g2.bindBuffer(g2.ARRAY_BUFFER, g2.createBuffer()); g2.bufferData(g2.ARRAY_BUFFER, V, g2.STATIC_DRAW); g2.bindBuffer(g2.ELEMENT_ARRAY_BUFFER, g2.createBuffer()); g2.bufferData(g2.ELEMENT_ARRAY_BUFFER, I, g2.STATIC_DRAW); var L = g2.getAttribLocation(P, 'p'); g2.enableVertexAttribArray(L); g2.vertexAttribPointer(L, 4, g2.FLOAT, false, 0, 0);
      g2.bindTexture(g2.TEXTURE_2D, g2.createTexture()); g2.pixelStorei(g2.UNPACK_FLIP_Y_WEBGL, true); g2.texImage2D(g2.TEXTURE_2D, 0, g2.RGBA, g2.RGBA, g2.UNSIGNED_BYTE, T); g2.generateMipmap(g2.TEXTURE_2D); g2.texParameteri(g2.TEXTURE_2D, g2.TEXTURE_MIN_FILTER, g2.LINEAR_MIPMAP_LINEAR); g2.texParameteri(g2.TEXTURE_2D, g2.TEXTURE_WRAP_S, g2.CLAMP_TO_EDGE); g2.texParameteri(g2.TEXTURE_2D, g2.TEXTURE_WRAP_T, g2.CLAMP_TO_EDGE); var an = g2.getExtension('EXT_texture_filter_anisotropic'); if (an) g2.texParameterf(g2.TEXTURE_2D, an.TEXTURE_MAX_ANISOTROPY_EXT, 8);
      T.width = T.height = 0; g2.enable(g2.DEPTH_TEST); canvas.parentNode.insertBefore(cv, canvas); var ua = g2.getUniformLocation(P, 'a'), ub = g2.getUniformLocation(P, 'b'), ue = g2.getUniformLocation(P, 'e');
      return {
        size: function (w, h, r) { cv.width = w * r; cv.height = h * r; g2.viewport(0, 0, cv.width, cv.height); },
        draw: function (ca, sa, s, t, D, sc, ox, oy) { g2.clearColor(0, 0, 0, 0); g2.clear(g2.COLOR_BUFFER_BIT | g2.DEPTH_BUFFER_BIT); g2.uniform4f(ua, ca, sa, 2 * sc / W, 2 * sc / H); g2.uniform4f(ub, s, t, D, 0); g2.uniform4f(ue, size, mean, 2 * ox / W - 1, 1 - 2 * oy / H); g2.drawElements(g2.TRIANGLES, I.length, g2.UNSIGNED_SHORT, 0); },
        end: function () { var x = g2.getExtension('WEBGL_lose_context'); if (x) x.loseContext(); cv.width = cv.height = 0; }
      };
    }
    function draw() {
      var cw = canvas.clientWidth, ch = canvas.clientHeight, dpr = Math.min(window.devicePixelRatio || 1, 2); if (W !== cw || H !== ch) { W = cw; H = ch; canvas.width = W * dpr; canvas.height = H * dpr; if (gl) gl.size(W, H, dpr); }
      g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, W, H);
      var a = yaw + turn, ca = Math.cos(a), sa = Math.sin(a), st = Math.sin(tilt), ct = Math.cos(tilt), D = ext * 2.4, sc = Math.min(W / (ext * 1.2), H / (ext * 1.35)), ox = W / 2, oy = H * .46;
      function pr(x, y, z) { var r = x * ca - y * sa, d = x * sa + y * ca; z -= mean; var p = D / (D + d * ct - z * st); return [ox + r * sc * p, oy - (d * st + z * ct) * sc * p, d]; }
      if (gl) gl.draw(ca, sa, st, ct, D, sc, ox, oy);
      var Q = gl ? [] : P.map(function (p) { return pr(p[0], p[1], p[2]); }), B = {}, i, j;
      function seg(m, n) { var t = (P[m][4] + P[n][4]) / 2, e = (P[m][5] + P[n][5]) / 2, key = t > .12 ? 'p' + Math.round((P[m][3] + P[n][3]) * 3) + '_' + Math.round(Math.min(1, t * e * 1.6) * 3) : 'g' + Math.round(e * 5); (B[key] = B[key] || []).push(Q[m], Q[n]); }
      if (!gl) for (j = 0; j < G; j++) for (i = 0; i < G; i++) { if (i < G - 1) seg(j * G + i, j * G + i + 1); if (j < G - 1) seg(j * G + i, j * G + G + i); }
      g.lineWidth = 1; for (var key in B) { var L = B[key]; g.beginPath(); for (i = 0; i < L.length; i += 2) { g.moveTo(L[i][0], L[i][1]); g.lineTo(L[i + 1][0], L[i + 1][1]); } var q = key.slice(1).split('_'); g.strokeStyle = key[0] === 'p' ? rgb(q[0] / 6) + (.2 + q[1] * .16) + ')' : 'rgba(255,255,255,' + (.03 + q[0] * .03) + ')'; g.stroke(); }
      var T = [], O = []; for (i = 0; i < N; i++) { T.push(pr(X[i], Y[i], Z[i] + lift)); O.push(pr(X[i], Y[i], Z[i])); }
      var e = at * (N - 1), last = Math.floor(e), qs = []; g.lineCap = g.lineJoin = 'round';
      if (last < N - 1) { g.beginPath(); for (i = last; i < N; i++) g[i === last ? 'moveTo' : 'lineTo'](T[i][0], T[i][1]); g.strokeStyle = 'rgba(255,255,255,.26)'; g.lineWidth = 2; g.stroke(); }
      for (i = 0; i < last; i++) qs.push(i); qs.sort(function (a, b) { return T[b][2] - T[a][2]; });
      qs.forEach(function (i) {
        var f = (F[i] + F[i + 1]) / 2; g.beginPath(); g.moveTo(O[i][0], O[i][1]); g.lineTo(T[i][0], T[i][1]); g.lineTo(T[i + 1][0], T[i + 1][1]); g.lineTo(O[i + 1][0], O[i + 1][1]); g.closePath(); g.fillStyle = rgb(f, .8) + '.4)'; g.fill();
        g.beginPath(); g.moveTo(T[i][0], T[i][1]); g.lineTo(T[i + 1][0], T[i + 1][1]); g.strokeStyle = 'rgba(8,10,14,.9)'; g.lineWidth = 9.4; g.stroke();
      });
      qs.forEach(function (i) { g.beginPath(); g.moveTo(T[i][0], T[i][1]); g.lineTo(T[i + 1][0], T[i + 1][1]); g.strokeStyle = rgb((F[i] + F[i + 1]) / 2) + '1)'; g.lineWidth = 5.4; g.stroke(); });
      var m = Math.min(N - 2, last), t = e - m, hx = T[m][0] + (T[m + 1][0] - T[m][0]) * t, hy = T[m][1] + (T[m + 1][1] - T[m][1]) * t;
      g.fillStyle = 'rgba(255,255,255,.2)'; g.beginPath(); g.arc(hx, hy, 13, 0, 7); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.arc(hx, hy, 6.5, 0, 7); g.fill(); g.fillStyle = '#fc5200'; g.beginPath(); g.arc(hx, hy, 3.6, 0, 7); g.fill();
      return Math.round(e);
    }
    function tick(t) { raf = 0; if (!canvas.isConnected) return; if (!t0) t0 = t; var p = Math.min(1, (t - t0) / 16000), s = Math.min(1, (t - t0) / 1600); at = p < .5 ? 2 * p * p : 1 - 2 * (1 - p) * (1 - p); at = .45 * p + .55 * at; tilt = o.still ? .82 : 1.4 - .58 * (1 - Math.pow(1 - s, 3)); yaw = -.55 + 1.1 * p; var q = draw(); if (t - said > 90 || p === 1) { said = t; o.read(I[q], V[q]); } if (p < 1) raf = requestAnimationFrame(tick); }
    function again() { if (!raf) requestAnimationFrame(function () { if (canvas.isConnected && !raf) draw(); }); }
    function play() { t0 = 0; turn = 0; if (o.still) { at = 1; draw(); o.read(n - 1, V[N - 1]); } else if (!raf) raf = requestAnimationFrame(tick); }
    var px = null; canvas.onpointerdown = function (e) { px = e.clientX; canvas.setPointerCapture(e.pointerId); }; canvas.onpointermove = function (e) { if (px == null) return; turn += (e.clientX - px) * .007; px = e.clientX; again(); }; canvas.onpointerup = canvas.onpointercancel = function () { px = null; };
    window.addEventListener('resize', function r() { if (!canvas.isConnected) return window.removeEventListener('resize', r); again(); });
    play(); return { play: play, map: !!gl, stop: function () { cancelAnimationFrame(raf); if (gl) gl.end(); } };
  }

  window.CityMap = { covers: covers, street: street, prep: prep, loop: loop, height: height, heights: heights, paint: paint, ground: ground, fly: fly };
})();
