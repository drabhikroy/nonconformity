/* chart.js
   The series chart. One hand built SVG, no chart library, so every mark is
   inspectable and the keyboard and screen reader layer is part of the
   drawing rather than added afterward. Colors are read from the page's
   custom properties at draw time and written into the marks as plain
   values, so a saved SVG or PNG looks exactly like the screen.

   Copyright Abhik Roy. Released under the PolyForm Noncommercial License
   1.0.0. See LICENSE.md. */
(function () {
  'use strict';

  var NS = 'http://www.w3.org/2000/svg';
  var W = 1000, H = 420;
  var PAD = { top: 26, right: 18, bottom: 40, left: 66 };
  // Marker outlines in a 16 unit box, matching R/appearance.R, so the chart,
  // the queue, the report, and Settings all speak one shape language.
  var SHAPES = {
    spike: 'M8 1 L15 14 L1 14 Z',
    dip: 'M1 2 L15 2 L8 15 Z',
    run: 'M1 4.5 L15 4.5 L15 11.5 L1 11.5 Z',
    shift: 'M8 1 L15 8 L8 15 L1 8 Z'
  };
  // What the chart knows: the readings, the events, the known events, the
  // event in focus, and how much of the series to show.
  var state = { rows: [], events: [], known: [], selected: null, focus: 'all' };

  // A color token resolved to its value, so marks carry plain colors that
  // survive being saved outside the page.
  function tok(name) {
    var v = getComputedStyle(document.body).getPropertyValue(name).trim();
    return v || '#888888';
  }

  function el(name, attrs) {
    var node = document.createElementNS(NS, name);
    Object.keys(attrs || {}).forEach(function (k) { node.setAttribute(k, attrs[k]); });
    return node;
  }

  function text(parent, attrs, words) {
    var t = el('text', attrs);
    t.textContent = words;
    parent.appendChild(t);
    return t;
  }

  function reducedMotion() {
    return !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  }

  // Shiny sends data frames column by column. This turns an object of
  // parallel arrays back into row records and passes real arrays through.
  function toRows(frame) {
    if (!frame) return [];
    if (Array.isArray(frame)) return frame;
    var keys = Object.keys(frame);
    if (!keys.length) return [];
    var first = frame[keys[0]];
    var n = Array.isArray(first) ? first.length : 1;
    var rows = [];
    for (var i = 0; i < n; i++) {
      var row = {};
      keys.forEach(function (k) { row[k] = Array.isArray(frame[k]) ? frame[k][i] : frame[k]; });
      rows.push(row);
    }
    return rows;
  }

  // Axis numbers stay short: grouped thousands, and two decimals at most.
  function fmtVal(v) {
    if (!isFinite(v)) return '';
    if (Math.abs(v) >= 1000) return Math.round(v).toLocaleString('en-US');
    return String(Math.round(v * 100) / 100);
  }

  // Time labels follow the span shown: months across years, days across
  // weeks, and clock times within a few days. Times are shown in UTC, the
  // clock the file was read in.
  function fmtTick(t, span) {
    var d = new Date(t);
    var opt = { timeZone: 'UTC' };
    if (span > 400 * 864e5) { opt.month = 'short'; opt.year = 'numeric'; }
    else if (span > 3 * 864e5) { opt.month = 'short'; opt.day = 'numeric'; }
    else { opt.hour = '2-digit'; opt.minute = '2-digit'; opt.hour12 = false; }
    return d.toLocaleString('en-US', opt);
  }

  // Round tick values, one, two, or five times a power of ten apart, the
  // way a person would mark an axis by hand.
  function niceTicks(lo, hi, want) {
    var span = hi - lo;
    if (!(span > 0)) return [lo];
    var raw = span / want;
    var mag = Math.pow(10, Math.floor(Math.log10(raw)));
    var unit = [1, 2, 5, 10].map(function (m) { return m * mag; }).filter(function (u) { return u >= raw; })[0] || 10 * mag;
    var out = [];
    for (var v = Math.ceil(lo / unit) * unit; v <= hi + unit * 1e-9; v += unit) out.push(Math.round(v / unit) * unit);
    return out;
  }

  // The window the chart shows: the whole series, a stretch around the
  // event in focus, or the most recent quarter.
  function viewRange() {
    var rows = state.rows;
    if (!rows.length) return [0, 0];
    var t0 = rows[0].t, t1 = rows[rows.length - 1].t;
    if (state.focus === 'tail') return [t1 - (t1 - t0) / 4, t1];
    if (state.focus === 'event' && state.selected) {
      var ev = byId(state.selected);
      if (ev) {
        var span = Math.max((t1 - t0) * 0.06, (ev.end_t - ev.start_t) * 3, 1);
        return [Math.max(t0, ev.start_t - span), Math.min(t1, ev.end_t + span)];
      }
    }
    return [t0, t1];
  }

  // A linear search is fine here; a review rarely has more than a few
  // hundred events.
  function byId(id) {
    for (var i = 0; i < state.events.length; i++) if (state.events[i].id === id) return state.events[i];
    return null;
  }

  // Long series are thinned before drawing, keeping the lowest and highest
  // reading in each pixel column, so a spike never vanishes from the line
  // however many readings share its column.
  function thin(rows, target) {
    if (rows.length <= target * 2) return rows;
    var out = [];
    var size = rows.length / target;
    for (var b = 0; b < target; b++) {
      var lo = Math.floor(b * size), hi = Math.min(rows.length, Math.floor((b + 1) * size));
      if (hi <= lo) continue;
      var mn = lo, mx = lo, gap = false;
      for (var i = lo; i < hi; i++) {
        if (rows[i].value < rows[mn].value) mn = i;
        if (rows[i].value > rows[mx].value) mx = i;
        if (rows[i].gap) gap = true;
      }
      var a = Math.min(mn, mx), c = Math.max(mn, mx);
      var ra = Object.assign({}, rows[a]); ra.gap = gap || rows[a].gap;
      out.push(ra);
      if (c !== a) out.push(rows[c]);
    }
    return out;
  }

  // The live region speaks for keyboard and screen reader users, politely,
  // so it never interrupts.
  function announce(words) {
    var live = document.getElementById('chart-live');
    if (live) live.textContent = words;
  }

  // The tip is placed inside the chart so it never spills off the card, and
  // it follows keyboard focus as well as the pointer.
  function showTip(lines, x, y) {
    var tip = document.getElementById('chart-tip');
    var wrap = document.getElementById('chart-wrap');
    if (!tip || !wrap) return;
    tip.textContent = '';
    lines.forEach(function (line, i) {
      var d = document.createElement(i === 0 ? 'strong' : 'div');
      d.textContent = line;
      tip.appendChild(d);
    });
    tip.style.display = 'block';
    var box = wrap.getBoundingClientRect();
    tip.style.left = Math.max(0, Math.min(x + 14, box.width - 280)) + 'px';
    tip.style.top = Math.max(0, y - 12) + 'px';
  }

  function hideTip() {
    var tip = document.getElementById('chart-tip');
    if (tip) tip.style.display = 'none';
  }

  // A missing toggle counts as on, so a page without the toolbar still
  // draws everything.
  function isOn(id) {
    var box = document.getElementById(id);
    return !box || box.checked;
  }

  // The drawing itself, back to front: grid, band, known events, trend,
  // stretches, the line, shift rules, then the markers on top.
  function draw() {
    var host = document.getElementById('chart-host');
    if (!host) return;
    host.textContent = '';
    if (!state.rows.length) return;
    var range = viewRange();
    var t0 = range[0], t1 = range[1];
    var view = state.rows.filter(function (r) { return r.t >= t0 && r.t <= t1; });
    if (!view.length) return;
    var shown = thin(view, 900);
    var c = {
      line: tok('--line'), accent: tok('--accent'), br: tok('--br'), m: tok('--m'),
      sf: tok('--sf'), t: tok('--t'), focus: tok('--focus'),
      spike: tok('--spike'), dip: tok('--dip'), run: tok('--run'), shift: tok('--shift'),
      alpha: parseFloat(tok('--band-alpha')) || 0.14
    };

    // The vertical range takes in the band as well as the readings, so the
    // band is never clipped at the top or bottom.
    var lo = Infinity, hi = -Infinity;
    view.forEach(function (r) {
      [r.value, r.lo, r.hi].forEach(function (v) { if (isFinite(v)) { lo = Math.min(lo, v); hi = Math.max(hi, v); } });
    });
    var pad = (hi - lo) * 0.06 || 1;
    lo -= pad; hi += pad;
    function X(t) { return PAD.left + (t - t0) / ((t1 - t0) || 1) * (W - PAD.left - PAD.right); }
    function Y(v) { return PAD.top + (hi - v) / ((hi - lo) || 1) * (H - PAD.top - PAD.bottom); }
    function f(n) { return Math.round(n * 10) / 10; }

    var svg = el('svg', { viewBox: '0 0 ' + W + ' ' + H, role: 'img',
      'aria-label': 'The series with its expected range and ' + state.events.length + ' events' });

    niceTicks(lo, hi, 5).forEach(function (gv) {
      svg.appendChild(el('line', { x1: PAD.left, x2: W - PAD.right, y1: f(Y(gv)), y2: f(Y(gv)), stroke: c.br, 'stroke-width': 1 }));
      text(svg, { x: PAD.left - 10, y: f(Y(gv) + 4), 'text-anchor': 'end', 'font-size': 12, fill: c.m,
                  'font-family': 'IBM Plex Mono, ui-monospace, monospace' }, fmtVal(gv));
    });
    for (var x = 0; x <= 6; x++) {
      var tv = t0 + (t1 - t0) * x / 6;
      text(svg, { x: f(X(tv)), y: H - 14, 'text-anchor': x === 0 ? 'start' : (x === 6 ? 'end' : 'middle'),
                  'font-size': 12, fill: c.m }, fmtTick(tv, t1 - t0));
    }

    if (isOn('show-band')) {
      var top = [], bottom = [];
      shown.forEach(function (r) { if (isFinite(r.hi) && isFinite(r.lo)) { top.push(f(X(r.t)) + ' ' + f(Y(r.hi))); bottom.push(f(X(r.t)) + ' ' + f(Y(r.lo))); } });
      if (top.length > 1) {
        svg.appendChild(el('path', { d: 'M ' + top.join(' L ') + ' L ' + bottom.reverse().join(' L ') + ' Z',
                                     fill: c.accent, 'fill-opacity': c.alpha, stroke: 'none' }));
      }
    }

    // Known events: a dashed rule and a small flag along the top.
    if (isOn('show-known')) {
      state.known.forEach(function (k) {
        if (k.start_t < t0 || k.start_t > t1) return;
        var kx = X(k.start_t);
        if (k.end_t && k.end_t > k.start_t) {
          svg.appendChild(el('rect', { x: f(kx), y: PAD.top, width: Math.max(2, f(X(Math.min(k.end_t, t1)) - kx)),
                                       height: H - PAD.top - PAD.bottom, fill: c.m, 'fill-opacity': 0.08 }));
        }
        svg.appendChild(el('line', { x1: f(kx), x2: f(kx), y1: PAD.top, y2: H - PAD.bottom, stroke: c.m,
                                     'stroke-width': 1.2, 'stroke-dasharray': '2 4' }));
        var flag = el('path', { d: 'M' + f(kx) + ' ' + (PAD.top - 18) + ' h11 l-3.5 4.5 l3.5 4.5 h-11 z', fill: c.m });
        var title = el('title', {}); title.textContent = 'Known: ' + k.label;
        flag.appendChild(title);
        svg.appendChild(flag);
      });
    }

    if (isOn('show-trend')) {
      var tp = shown.filter(function (r) { return isFinite(r.trend); }).map(function (r, i) {
        return (i === 0 ? 'M ' : 'L ') + f(X(r.t)) + ' ' + f(Y(r.trend));
      }).join(' ');
      svg.appendChild(el('path', { d: tp, fill: 'none', stroke: c.m, 'stroke-width': 1.4, 'stroke-dasharray': '6 5' }));
    }

    // Runs are shaded across their whole length, so a stretch reads as one
    // event rather than a row of separate dots.
    var marks = isOn('show-marks');
    if (marks) {
      state.events.forEach(function (ev) {
        if (ev.type !== 'run' || ev.end_t < t0 || ev.start_t > t1) return;
        var a = X(Math.max(ev.start_t, t0)), b = X(Math.min(ev.end_t, t1));
        svg.appendChild(el('rect', { x: f(a), y: PAD.top, width: Math.max(3, f(b - a)), height: H - PAD.top - PAD.bottom,
                                     fill: c.run, 'fill-opacity': ev.id === state.selected ? 0.22 : 0.12 }));
      });
    }

    // The line breaks where readings are missing rather than drawing a
    // confident straight line through time it never saw.
    var d = shown.map(function (r, i) {
      return (i === 0 || r.gap ? 'M ' : 'L ') + f(X(r.t)) + ' ' + f(Y(r.value));
    }).join(' ');
    var line = el('path', { d: d, fill: 'none', stroke: c.line, 'stroke-width': 1.4, 'stroke-linejoin': 'round' });
    svg.appendChild(line);

    if (marks) {
      state.events.forEach(function (ev) {
        if (ev.type !== 'shift' || ev.peak_t < t0 || ev.peak_t > t1) return;
        svg.appendChild(el('line', { x1: f(X(ev.peak_t)), x2: f(X(ev.peak_t)), y1: PAD.top, y2: H - PAD.bottom,
                                     stroke: c.shift, 'stroke-width': ev.id === state.selected ? 2.4 : 1.6, 'stroke-dasharray': '5 5' }));
      });
    }

    // One focusable marker per event, in time order, so Tab and the arrow
    // keys walk the story from left to right.
    var focusables = [];
    if (marks) {
      state.events.forEach(function (ev) {
        if (ev.peak_t < t0 || ev.peak_t > t1) return;
        var cx = X(ev.peak_t);
        var cy = ev.type === 'shift' ? PAD.top + 10 : Y(ev.value);
        var picked = ev.id === state.selected;
        var size = picked ? 22 : 17;
        if (picked) {
          svg.appendChild(el('circle', { cx: f(cx), cy: f(cy), r: 17, fill: 'none', stroke: c.focus, 'stroke-width': 2.4 }));
        }
        var mark = el('path', {
          d: SHAPES[ev.type], fill: c[ev.type], stroke: c.sf, 'stroke-width': 1.3,
          transform: 'translate(' + f(cx - size / 2) + ' ' + f(cy - size / 2) + ') scale(' + (size / 16) + ')',
          tabindex: 0, role: 'button', 'data-event': ev.id, focusable: 'true',
          'aria-label': ev.title + ', ' + ev.when + '. Press Enter to bring it into focus.'
        });
        mark.style.cursor = 'pointer';
        var tipLines = [ev.title, ev.when, 'Observed ' + fmtVal(ev.value) + ', expected near ' + fmtVal(ev.expected)];
        mark.addEventListener('mouseenter', function (e) {
          var box = document.getElementById('chart-wrap').getBoundingClientRect();
          showTip(tipLines, e.clientX - box.left, e.clientY - box.top);
        });
        mark.addEventListener('mouseleave', hideTip);
        mark.addEventListener('focus', function () {
          var wrap = document.getElementById('chart-wrap');
          showTip(tipLines, cx / W * wrap.clientWidth, cy / H * wrap.clientHeight);
          announce(ev.title + ' at ' + ev.when + '.');
        });
        mark.addEventListener('blur', hideTip);
        mark.addEventListener('click', function () { pick(ev.id); });
        mark.addEventListener('keydown', function (e) {
          if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); pick(ev.id); }
          if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
            e.preventDefault();
            var at = focusables.indexOf(mark) + (e.key === 'ArrowRight' ? 1 : -1);
            if (at >= 0 && at < focusables.length) focusables[at].focus();
          }
        });
        svg.appendChild(mark);
        focusables.push(mark);
      });
    }

    host.appendChild(svg);
    if (!reducedMotion() && state.animate) {
      state.animate = false;
      var length = 4000;
      line.style.strokeDasharray = length;
      line.style.strokeDashoffset = length;
      line.style.transition = 'stroke-dashoffset 900ms ease';
      requestAnimationFrame(function () { requestAnimationFrame(function () { line.style.strokeDashoffset = 0; }); });
    }
  }

  // Drawing is wrapped so a failure is reported where the chart belongs
  // rather than leaving an empty card and no clue why.
  function render() {
    try { draw(); } catch (err) {
      var host = document.getElementById('chart-host');
      if (host) {
        // Built as text, since an error message can quote the value that
        // tripped it.
        var msg = document.createElement('p');
        msg.className = 'hint';
        msg.textContent = 'The chart could not be drawn: ' + String(err && err.message ? err.message : err) +
          '. The events and their readings are unaffected.';
        host.textContent = '';
        host.appendChild(msg);
      }
    }
  }

  // A marker press hands the event to the review, which owns focus.
  function pick(id) {
    if (window.NcReview) window.NcReview.select(id, { from: 'chart' });
  }

  // Saving the chart. The drawn SVG is copied with a solid background and
  // explicit size, then saved as it is or painted onto a canvas at three
  // times its size for a crisp PNG.
  function saveBlob(blob, name) {
    var url = URL.createObjectURL(blob);
    var a = document.createElement('a');
    a.href = url; a.download = name;
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(url); }, 2000);
  }

  function exportChart(format, base) {
    var svg = document.querySelector('#chart-host svg');
    if (!svg) return;
    var copy = svg.cloneNode(true);
    copy.setAttribute('xmlns', NS);
    copy.setAttribute('width', W);
    copy.setAttribute('height', H);
    copy.insertBefore(el('rect', { x: 0, y: 0, width: W, height: H, fill: tok('--sf') }), copy.firstChild);
    var names = copy.querySelectorAll('[tabindex]');
    for (var i = 0; i < names.length; i++) { names[i].removeAttribute('tabindex'); names[i].removeAttribute('role'); }
    var body = new XMLSerializer().serializeToString(copy);
    var file = (base || 'nonconformity') + '-chart';
    if (format === 'svg') { saveBlob(new Blob([body], { type: 'image/svg+xml' }), file + '.svg'); return; }
    var img = new Image();
    img.onload = function () {
      var canvas = document.createElement('canvas');
      canvas.width = W * 3; canvas.height = H * 3;
      var ctx = canvas.getContext('2d');
      ctx.scale(3, 3);
      ctx.drawImage(img, 0, 0);
      canvas.toBlob(function (blob) { if (blob) saveBlob(blob, file + '.png'); }, 'image/png');
    };
    img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(body);
  }

  // Toolbar changes redraw from the data already held, with no server trip.
  document.addEventListener('change', function (e) {
    var t = e.target;
    if (!t) return;
    if (['show-band', 'show-trend', 'show-marks', 'show-known'].indexOf(t.id) >= 0) render();
  });
  document.addEventListener('click', function (e) {
    var b = e.target && e.target.closest ? e.target.closest('[data-chart-export]') : null;
    if (b) exportChart(b.getAttribute('data-chart-export'), window.NcReview ? window.NcReview.fileBase() : null);
    var f = e.target && e.target.closest ? e.target.closest('[data-focus]') : null;
    if (f) {
      state.focus = f.getAttribute('data-focus');
      var all = document.querySelectorAll('[data-focus]');
      for (var i = 0; i < all.length; i++) all[i].setAttribute('aria-pressed', String(all[i] === f));
      render();
    }
  });
  // A resize redraws once the window settles, not on every pixel of a drag.
  var resizeTimer = null;
  window.addEventListener('resize', function () {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(render, 120);
  });

  // The review and the tests reach the chart through this one object.
  window.NcChart = {
    toRows: toRows,
    setData: function (series, events, known) {
      state.rows = toRows(series).map(function (r) { return { t: Date.parse(r.stamp), value: r.value,
        lo: r.lo, hi: r.hi, trend: r.trend, gap: !!r.gap }; });
      state.events = events || [];
      state.known = known || [];
      state.animate = true;
      render();
    },
    select: function (id) { state.selected = id; render(); },
    render: render,
    exportChart: exportChart,
    shapes: SHAPES
  };
})();
