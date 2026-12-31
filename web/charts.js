(function () {
  'use strict';
  var FONT = '-apple-system,BlinkMacSystemFont,system-ui,sans-serif', INK = '#e8e8ea', uid = 0;

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function fin(n) { return typeof n === 'number' && isFinite(n); }
  function n2(n) { return Math.round(n * 100) / 100; }
  function extent(a) {
    var lo = Infinity, hi = -Infinity;
    for (var i = 0; i < a.length; i++) if (fin(a[i])) { if (a[i] < lo) lo = a[i]; if (a[i] > hi) hi = a[i]; }
    return lo > hi ? null : [lo, hi];
  }
  function txt(x, y, s, anchor, size) {
    return '<text x="' + n2(x) + '" y="' + n2(y) + '" text-anchor="' + anchor + '" font-size="' + (size || 11 * Math.min(innerWidth, 430) / 375).toFixed(2) + '">' + esc(s) + '</text>';
  }
  function line(x1, y1, x2, y2, stroke, w) {
    return '<path d="M' + n2(x1) + ' ' + n2(y1) + 'L' + n2(x2) + ' ' + n2(y2) + '" stroke="' + stroke + '" stroke-width="' + (w || 1) + '" fill="none"/>';
  }
  function svg(w, h, label, body) {
    return '<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '" viewBox="0 0 ' + w + ' ' + h +
      '" role="img" aria-label="' + esc(label) + '" style="display:block;overflow:visible;font-family:' + FONT +
      ';font-variant-numeric:tabular-nums;-webkit-user-select:none;user-select:none" fill="' + INK + '">' + body + '</svg>';
  }
  function grad(id, color, top, bottom, y1, y2) {
    return '<linearGradient id="' + id + '" gradientUnits="userSpaceOnUse" x1="0" y1="' + y1 + '" x2="0" y2="' + y2 + '">' +
      '<stop offset="0" stop-color="' + esc(color) + '" stop-opacity="' + top + '"/>' +
      '<stop offset="1" stop-color="' + esc(color) + '" stop-opacity="' + bottom + '"/></linearGradient>';
  }

  // Average into at most n buckets spread evenly over x; empty or all-null buckets
  // between data are skipped, explicit nulls break the shape.
  function bucket(x, v, n) {
    var len = Math.min(x.length, v.length), out = [], i;
    if (len <= n) {
      for (i = 0; i < len; i++) out.push([x[i], fin(v[i]) ? v[i] : null]);
      return out;
    }
    var x0 = x[0], span = (x[len - 1] - x0) || 1, b = -1, sx = 0, c = 0, sv = 0, cv = 0;
    function flush() { if (c) out.push([sx / c, cv ? sv / cv : null]); sx = c = sv = cv = 0; }
    for (i = 0; i < len; i++) {
      var k = Math.min(n - 1, Math.floor((x[i] - x0) / span * n));
      if (k !== b) { flush(); b = k; }
      sx += x[i]; c++;
      if (fin(v[i])) { sv += v[i]; cv++; }
    }
    flush();
    // keep the shape flush with both frame edges
    if (out.length) { out[0][0] = x0; out[out.length - 1][0] = x[len - 1]; }
    return out;
  }

  function shape(pts, X, Y, base) {
    var d = '', run = [];
    function flush() {
      if (!run.length) return;
      if (run.length === 1) run = [[run[0][0] - 1, run[0][1]], [run[0][0] + 1, run[0][1]]];
      d += 'M' + n2(run[0][0]) + ' ' + base;
      for (var i = 0; i < run.length; i++) d += 'L' + n2(run[i][0]) + ' ' + n2(run[i][1]);
      d += 'L' + n2(run[run.length - 1][0]) + ' ' + base + 'Z';
      run = [];
    }
    for (var i = 0; i < pts.length; i++) {
      if (pts[i][1] === null) flush(); else run.push([X(pts[i][0]), Y(pts[i][1])]);
    }
    flush();
    return d;
  }

  function area(el, o) {
    var W = el.clientWidth;
    if (!W) return;
    var x = o.x || [], v = o.v || [], H = o.h || 300;
    var Z = Math.min(innerWidth, 430) / 375, L = (function (m) { return m > 4 ? 42 : m > 3 ? 38 : 34; })((o.ticks || []).reduce(function (m, t) { return Math.max(m, String(t[1]).length); }, 0)) * Z, R = W - 8 * Z, T = 8 * Z, B = H - 26 * Z, pw = Math.max(1, R - L), ph = B - T;
    var x0 = x.length ? x[0] : 0, x1 = x.length ? x[x.length - 1] : 1;
    var ext = extent(v) || [0, 1];
    var lo = fin(o.lo) ? o.lo : ext[0], hi = fin(o.hi) ? o.hi : ext[1];
    if (!(hi > lo)) { var pad = Math.abs(lo) * 0.1 || 1; if (!fin(o.lo)) lo -= pad; if (!(hi > lo)) hi = lo + 2 * pad; }
    function X(a) { return x1 > x0 ? L + (a - x0) / (x1 - x0) * pw : L + pw / 2; }
    function Y(a) { return B - Math.max(0, Math.min(1, (a - lo) / (hi - lo))) * ph; }

    var id = 'ch' + (++uid), pts = bucket(x, v, 110), main = shape(pts, X, Y, B);
    var ghost = '';
    var ge = o.ghost && extent(o.ghost);
    if (ge) {
      var gspan = ge[1] - ge[0];
      ghost = shape(bucket(x, o.ghost, 110), X, function (a) {
        return B - (gspan ? 0.04 + 0.91 * (a - ge[0]) / gspan : 0.5) * ph;
      }, B);
    }

    var grid = '', labels = '';
    // bottom-up, so labels that would collide (uneven tick spacing) are dropped
    var last = o.unit ? B + 4 : Infinity;
    (o.ticks || []).slice().sort(function (a, b) { return a[0] - b[0]; }).forEach(function (t) {
      if (!(t[0] >= lo && t[0] <= hi)) return;
      var y = Math.round(Y(t[0])) + 0.335;
      grid += line(L, y, R, y, 'rgba(255,255,255,.15)', .67);
      if (last - y >= 16) { labels += txt(L - 4.6 * Z, y + 4.5, t[1], 'end'); last = y; }
    });
    (o.xticks || []).forEach(function (t) {
      if (!(t[0] >= x0 && t[0] <= x1)) return;
      var px = Math.min(Math.round(X(t[0])) + 0.335, R - 0.335);
      grid += line(px, T, px, B + 2, 'rgba(255,255,255,.15)', .67);
      if (t[1]) labels += txt(Math.max(L + 12, Math.min(W - 16, px)), B + 20, t[1], 'middle');
    });
    if (o.unit) labels += txt(L - 4.6 * Z, B + 4, o.unit, 'end');

    // Ghost: solid silhouette behind, then a faint veil of it on top so it shows through the fill.
    var body = '<defs>' + grad(id, o.color || '#4a90e2', 1, 1, T, B) + '</defs>' +
      (ghost ? '<path d="' + ghost + '" fill="#343431"/>' : '') +
      grid +
      '<path d="' + main + '" fill="url(#' + id + ')"/>' +
      (ghost ? '<clipPath id="k' + id + '"><path d="' + main + '"/></clipPath><path clip-path="url(#k' + id + ')" d="' + ghost + '" fill="#646460" fill-opacity=".44"/>' : '') +
      '<rect x="' + (L + 0.5) + '" y="' + (T + 0.5) + '" width="' + Math.max(0, pw - 1) + '" height="' + Math.max(0, ph - 0.5) + '" fill="none" stroke="rgba(255,255,255,.15)" stroke-width=".67"/>' +
      labels +
      '<g class="cur" style="display:none;pointer-events:none"><path d="M0 ' + T + 'V' + B + '" stroke="#fff" stroke-width="1"/>' +
      '<circle r="4" fill="#fff" stroke="#141414" stroke-width="1.5"/></g>';
    el.innerHTML = svg(W, H, o.label, body);

    var cur = el.querySelector('.cur'), dot = cur.querySelector('circle');
    el.at = function (i) {
      if (!(i >= 0 && i < x.length)) { cur.style.display = 'none'; return; }
      var a = x[i], px = X(a), y = null;
      // interpolate along the drawn (bucketed) outline
      for (var k = 0; k < pts.length; k++) {
        if (pts[k][0] < a) continue;
        var p = pts[k - 1], q = pts[k];
        if (p && p[1] !== null && q[1] !== null) y = Y(p[1] + (q[1] - p[1]) * (a - p[0]) / ((q[0] - p[0]) || 1));
        else if (q[1] !== null) y = Y(q[1]);
        else if (p && p[1] !== null) y = Y(p[1]);
        break;
      }
      cur.setAttribute('transform', 'translate(' + n2(px) + ',0)');
      dot.style.display = y === null || !fin(v[i]) ? 'none' : '';
      if (y !== null) dot.setAttribute('cy', n2(y));
      cur.style.display = '';
    };
    el.from = function (px) {
      return x0 + Math.max(0, Math.min(1, (px - L) / pw)) * (x1 - x0);
    };
  }

  function weeks(el, o) {
    el._weeks = o;
    var W = el.clientWidth;
    if (!W) return;
    var v = o.v || [], n = v.length, H = o.h || 200, color = o.color || '#e8602c';
    var ticks = o.ticks || [];
    var longest = ticks.reduce(function (m, t) { return Math.max(m, String(t[1]).length); }, 0);
    var Z = Math.min(innerWidth, 430) / 375, L = 0, R = W - 42 * Z, T = 8 * Z, B = H - 31 * Z, pw = Math.max(1, R - L);
    var ext = extent(v.concat(ticks.map(function (t) { return t[0]; }))) || [0, 1];
    var lo = Math.min(0, ext[0]), hi = ext[1];
    if (!(hi > lo)) hi = lo + 1;
    function X(i) { return n > 1 ? L + i / (n - 1) * pw : L + pw / 2; }
    function Y(a) { return B - (a - lo) / (hi - lo) * (B - T); }

    var id = 'ch' + (++uid), grid = '', labels = '', dots = '', d = '', i;
    ticks.forEach(function (t) {
      var y = Math.round(Y(t[0])) + 0.5;
      grid += line(0, y, R, y, 'rgba(255,255,255,.15)', .67);
      labels += txt(R + 16 * Z, y + 3.5, t[1], 'start');
    });
    (o.labels || []).forEach(function (l) {
      if (l[0] >= 0 && l[0] < n + 1) labels += txt(Math.max(12 * Z, Math.min(R - 1 * Z, (3.6 + 22.3 * l[0]) * Z)), B + 19 * Z, l[1], 'middle');
    });
    var pts = [];
    for (i = 0; i < n; i++) if (fin(v[i])) pts.push([X(i), Y(v[i])]);
    for (i = 0; i < pts.length; i++) {
      d += (i ? 'L' : 'M') + n2(pts[i][0]) + ' ' + n2(pts[i][1]);
      dots += '<circle cx="' + n2(pts[i][0]) + '" cy="' + n2(pts[i][1]) + '" r="3.6" fill="#141414" stroke="' + esc(color) + '" stroke-width="1.8"/>';
    }
    var fill = pts.length > 1 ? '<path d="' + d + 'L' + n2(pts[pts.length - 1][0]) + ' ' + B + 'L' + n2(pts[0][0]) + ' ' + B + 'Z" fill="url(#' + id + ')"/>' : '';

    el.innerHTML = svg(W, H, o.label,
      '<defs>' + grad(id, o.color === '#e8622c' ? '#f05f10' : color, 0.5, 0, T, B) + '</defs>' + grid + fill +
      '<path class="rule" stroke="#fff" stroke-width="2" fill="none"/>' +
      '<path d="' + d + '" fill="none" stroke="' + esc(color) + '" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/>' +
      dots +
      '<g class="mark" style="pointer-events:none"><circle r="9.4" fill="' + esc(color) + '" fill-opacity=".22"/><circle r="4.2" fill="' + esc(color) + '"/></g>' +
      labels);

    var rule = el.querySelector('.rule'), mark = el.querySelector('.mark');
    // keep the selection across redraws; a changed series length resets it
    if (el._n !== n || !(el._sel < n)) { el._sel = n - 1; el._n = n; }
    function place(i) {
      el._sel = i;
      var ok = i >= 0;
      rule.setAttribute('d', ok ? 'M' + n2(X(i)) + ' ' + T + 'V' + B : '');
      mark.style.display = ok && fin(v[i]) ? '' : 'none';
      if (ok && fin(v[i])) mark.setAttribute('transform', 'translate(' + n2(X(i)) + ',' + n2(Y(v[i])) + ')');
    }
    place(el._sel);
    el._pick = function (clientX) {
      if (!n) return;
      var px = clientX - el.getBoundingClientRect().left;
      var i = n > 1 ? Math.max(0, Math.min(n - 1, Math.round((px - L) / pw * (n - 1)))) : 0;
      if (i === el._sel) return;
      place(i);
      if (el._weeks.onpick) el._weeks.onpick(i);
    };

    if (!el._bound) {
      el._bound = true;
      el.style.touchAction = 'pan-y';
      el.style.cursor = 'pointer';
      var down = null;
      el.addEventListener('pointerdown', function (e) {
        down = { id: e.pointerId, x: e.clientX, y: e.clientY, touch: e.pointerType === 'touch' };
        // touch waits for a tap or a sideways drag so vertical scrolling does not change the selection
        if (!down.touch) { if (el.setPointerCapture) el.setPointerCapture(e.pointerId); el._pick(e.clientX); }
      });
      el.addEventListener('pointermove', function (e) {
        if (!down || e.pointerId !== down.id) return;
        if (down.touch && Math.abs(e.clientX - down.x) < 6) return;
        down.touch = false;
        el._pick(e.clientX);
      });
      el.addEventListener('pointerup', function (e) {
        if (down && e.pointerId === down.id) el._pick(e.clientX);
        down = null;
      });
      el.addEventListener('pointercancel', function () { down = null; });
    }
  }

  window.Charts = { area: area, weeks: weeks };
})();
