/* review.js
   The review itself: the queue of events, the event in focus, the reviewer's
   decisions and notes, the progress bar, and the known events list. The
   server sends the analysis once per run, and everything after that, moving
   through events and deciding about them, happens here without a round trip,
   so the review keeps up with the keyboard. Decisions travel back to the
   server as they are made, because the report and the saved review are
   written there.

   Every piece of text from the analysis, the file, the reviewer, or a model
   reaches the page through textContent, never as markup.

   Copyright Abhik Roy. Released under the PolyForm Noncommercial License
   1.0.0. See LICENSE.md. */
(function () {
  'use strict';

  var SVGNS = 'http://www.w3.org/2000/svg';
  // Each decision has a word and a small line icon, so a status reads by
  // shape and by word before any tint is noticed.
  var STATUS = {
    'new': { word: 'To review', icon: 'M8 3a5 5 0 1 0 0 10A5 5 0 0 0 8 3z' },
    confirmed: { word: 'Confirmed', icon: 'M3 8.5l3.2 3.2L13 5' },
    expected: { word: 'Expected', icon: 'M3 4h10v9H3zM3 7h10M6 2v3M10 2v3' },
    dismissed: { word: 'Dismissed', icon: 'M4 4l8 8M12 4l-8 8' }
  };
  var KEYS = { c: 'confirmed', e: 'expected', d: 'dismissed' };
  // The review state. data is the last analysis the server sent; decisions
  // and notes are kept here as well as on the server, so moving through the
  // queue never waits on a round trip.
  var data = null;
  var decisions = {};
  var notes = {};
  var current = null;
  var filter = 'all';
  var sortBy = 'weight';
  var noteTimer = null;

  // Every message to the server is an event, so pressing the same decision
  // twice still arrives twice rather than being dropped as unchanged.
  function send(name, value) {
    if (window.Shiny && window.Shiny.setInputValue) {
      window.Shiny.setInputValue(name, value, { priority: 'event' });
    }
  }

  // Elements are built with textContent, never markup, because titles,
  // notes, labels, and model answers can all hold text from outside.
  function make(tag, className, words) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (words !== undefined && words !== null) node.textContent = words;
    return node;
  }

  // The event's marker shape, from the same path table the chart uses.
  function glyph(type, size) {
    var svg = document.createElementNS(SVGNS, 'svg');
    svg.setAttribute('viewBox', '0 0 16 16');
    svg.setAttribute('width', size || 18);
    svg.setAttribute('height', size || 18);
    svg.setAttribute('aria-hidden', 'true');
    var p = document.createElementNS(SVGNS, 'path');
    p.setAttribute('d', window.NcChart ? window.NcChart.shapes[type] : '');
    p.setAttribute('fill', 'var(--' + type + ')');
    svg.appendChild(p);
    return svg;
  }

  function lineIcon(d) {
    var svg = document.createElementNS(SVGNS, 'svg');
    svg.setAttribute('viewBox', '0 0 16 16');
    svg.setAttribute('aria-hidden', 'true');
    var p = document.createElementNS(SVGNS, 'path');
    p.setAttribute('d', d);
    p.setAttribute('fill', 'none');
    p.setAttribute('stroke', 'currentColor');
    p.setAttribute('stroke-width', '1.8');
    p.setAttribute('stroke-linecap', 'round');
    p.setAttribute('stroke-linejoin', 'round');
    svg.appendChild(p);
    return svg;
  }

  function statusOf(id) { return (decisions[id] && decisions[id].status) || 'new'; }
  function noteOf(id) { return (decisions[id] && decisions[id].note) || ''; }

  // Three bars filled by strength, with the word beside them, so the rating
  // never rests on the bar color alone.
  function ratingTag(rating) {
    var span = make('span', 'rating');
    span.setAttribute('data-rating', rating);
    var bars = make('span', 'rating-bars');
    bars.setAttribute('aria-hidden', 'true');
    for (var i = 0; i < 3; i++) bars.appendChild(document.createElement('i'));
    span.appendChild(bars);
    span.appendChild(document.createTextNode(rating.charAt(0).toUpperCase() + rating.slice(1)));
    return span;
  }

  function statusTag(status) {
    var span = make('span', 'status');
    span.setAttribute('data-status', status);
    span.appendChild(lineIcon(STATUS[status].icon));
    span.appendChild(document.createTextNode(STATUS[status].word));
    return span;
  }

  // Largest first is the default order, since the heaviest event is the
  // one most worth a reviewer's first minute.
  function ordered() {
    var list = data.events.slice();
    if (sortBy === 'time') list.sort(function (a, b) { return a.peak_t - b.peak_t; });
    else list.sort(function (a, b) { return b.weight - a.weight; });
    return list;
  }

  function visible() {
    return ordered().filter(function (ev) {
      var s = statusOf(ev.id);
      if (filter === 'all') return true;
      if (filter === 'todo') return s === 'new';
      return s === filter;
    });
  }

  // The tab counts are recounted from the decisions each time, rather than
  // kept as running totals that could drift from them.
  function renderFilters() {
    var counts = { all: 0, todo: 0, confirmed: 0, expected: 0, dismissed: 0 };
    data.events.forEach(function (ev) {
      counts.all++;
      var s = statusOf(ev.id);
      counts[s === 'new' ? 'todo' : s]++;
    });
    var words = { all: 'All', todo: 'To review', confirmed: 'Confirmed', expected: 'Expected', dismissed: 'Dismissed' };
    var sel = document.getElementById('q-filter');
    if (sel) {
      for (var i = 0; i < sel.options.length; i++) {
        var key = sel.options[i].value;
        sel.options[i].textContent = words[key] + ' (' + counts[key] + ')';
      }
      sel.value = filter;
    }
    return counts;
  }

  // Small SVG pictures of the series: a sparkline for the queue and a close
  // up for the event in focus. Both are built from the stretch of readings
  // the server sends with each event, with the expected range as a soft
  // band and the event itself picked out in its own color.
  function svgEl(name, attrs) {
    var node = document.createElementNS(SVGNS, name);
    Object.keys(attrs || {}).forEach(function (k) { node.setAttribute(k, attrs[k]); });
    return node;
  }

  function picture(ev, w, h, opts) {
    var sn = ev.snippet || {};
    var t = [].concat(sn.t || []), v = [].concat(sn.v || []);
    var lo = [].concat(sn.lo || []), hi = [].concat(sn.hi || []), gap = [].concat(sn.gap || []);
    var svg = svgEl('svg', { viewBox: '0 0 ' + w + ' ' + h, preserveAspectRatio: 'none', 'aria-hidden': 'true' });
    if (t.length < 2) return svg;
    var pad = opts.pad || 4;
    var min = Infinity, max = -Infinity;
    for (var i = 0; i < v.length; i++) {
      [v[i], opts.band ? lo[i] : v[i], opts.band ? hi[i] : v[i]].forEach(function (x) {
        if (isFinite(x)) { min = Math.min(min, x); max = Math.max(max, x); }
      });
    }
    if (!(max > min)) { max = min + 1; }
    var t0 = t[0], t1 = t[t.length - 1];
    function X(x) { return pad + (x - t0) / ((t1 - t0) || 1) * (w - 2 * pad); }
    function Y(y) { return pad + (max - y) / (max - min) * (h - 2 * pad); }
    function f(n) { return Math.round(n * 10) / 10; }
    var color = 'var(--' + ev.type + ')';
    if (opts.band) {
      var up = [], dn = [];
      for (var j = 0; j < t.length; j++) {
        if (isFinite(lo[j]) && isFinite(hi[j])) { up.push(f(X(t[j])) + ' ' + f(Y(hi[j]))); dn.push(f(X(t[j])) + ' ' + f(Y(lo[j]))); }
      }
      if (up.length > 1) svg.appendChild(svgEl('path', { d: 'M ' + up.join(' L ') + ' L ' + dn.reverse().join(' L ') + ' Z', class: 'pic-band' }));
    }
    // The event's own stretch is tinted behind the line, so the eye lands on
    // it before reading anything.
    var a = X(Math.max(ev.start_t, t0)), b = X(Math.min(ev.end_t, t1));
    if (b - a < 3) { a -= 2; b += 2; }
    svg.appendChild(svgEl('rect', { x: f(a), y: 0, width: f(b - a), height: h, fill: color, 'fill-opacity': 0.16 }));
    var d = '';
    for (var k = 0; k < t.length; k++) d += (k === 0 || gap[k] ? 'M ' : 'L ') + f(X(t[k])) + ' ' + f(Y(v[k])) + ' ';
    svg.appendChild(svgEl('path', { d: d, class: 'pic-line', 'vector-effect': 'non-scaling-stroke' }));
    if (opts.marker) {
      var px = X(ev.peak_t), py = ev.type === 'shift' ? pad + 8 : Y(ev.value);
      if (ev.type === 'shift') svg.appendChild(svgEl('line', { x1: f(px), x2: f(px), y1: 0, y2: h, stroke: color, 'stroke-width': 1.5, 'stroke-dasharray': '4 4', 'vector-effect': 'non-scaling-stroke' }));
      svg.appendChild(svgEl('circle', { cx: f(px), cy: f(py), r: 5.5, fill: color, stroke: 'var(--sf)', 'stroke-width': 2, 'vector-effect': 'non-scaling-stroke' }));
    }
    return svg;
  }

  // The queue is rebuilt whole on every change. A few hundred rows rebuild
  // in well under a frame, and a full rebuild cannot leave a stale row.
  function renderQueue() {
    var list = document.getElementById('queue-list');
    if (!list) return;
    list.textContent = '';
    var items = visible();
    if (!items.length) {
      list.appendChild(make('li', 'q-empty', data.events.length ?
        'Nothing here. Another tab holds the rest.' :
        'No events at these settings. Lowering the sensitivity looks closer.'));
      return;
    }
    items.forEach(function (ev) {
      var li = document.createElement('li');
      var b = make('button', 'q-item');
      b.type = 'button';
      b.setAttribute('data-event', ev.id);
      b.setAttribute('data-type', ev.type);
      var s = statusOf(ev.id);
      if (s !== 'new') b.classList.add('is-decided');
      if (s === 'dismissed') b.classList.add('is-dismissed');
      if (ev.id === current) b.setAttribute('aria-current', 'true');
      var top = make('span', 'q-top');
      var g = make('span', 'q-glyph'); g.appendChild(glyph(ev.type, 16));
      top.appendChild(g);
      var words = make('span', 'q-words');
      words.appendChild(make('span', 'q-title', ev.title));
      words.appendChild(make('span', 'q-when', ev.when));
      top.appendChild(words);
      top.appendChild(make('span', 'q-size', ev.size_text));
      b.appendChild(top);
      var spark = make('span', 'q-spark');
      spark.appendChild(picture(ev, 260, 34, { pad: 3 }));
      b.appendChild(spark);
      var foot = make('span', 'q-foot');
      foot.appendChild(s === 'new' ? ratingTag(ev.rating) : statusTag(s));
      if (ev.known) foot.appendChild(make('span', 'q-known', ev.known));
      b.appendChild(foot);
      b.setAttribute('aria-label', ev.title + ', ' + ev.when + ', ' + ev.size_text + ', agreement ' +
        ev.rating + ', ' + STATUS[s].word);
      li.appendChild(b);
      list.appendChild(li);
    });
  }

  // A ring that fills as events are decided. The count beside it is the
  // same tally the done banner reads.
  function ring(done, total) {
    var svg = svgEl('svg', { viewBox: '0 0 44 44', width: 52, height: 52, 'aria-hidden': 'true', class: 'ring' });
    svg.appendChild(svgEl('circle', { cx: 22, cy: 22, r: 18, class: 'ring-track' }));
    var share = total ? done / total : 0;
    var c = 2 * Math.PI * 18;
    svg.appendChild(svgEl('circle', { cx: 22, cy: 22, r: 18, class: 'ring-fill',
      'stroke-dasharray': (c * share).toFixed(1) + ' ' + c.toFixed(1), transform: 'rotate(-90 22 22)' }));
    return svg;
  }

  var chanceText = '';
  var chanceCount = null;

  // The overview: one plain headline, the summary sentence, the kinds of
  // event as shaped chips, and three tiles a reviewer reads at a glance:
  // progress, the strongest event, and the chance check.
  function renderOverview() {
    var host = document.getElementById('overview');
    if (!host || !data) return;
    host.textContent = '';
    var n = data.events.length;
    var done = 0;
    data.events.forEach(function (ev) { if (statusOf(ev.id) !== 'new') done++; });

    var lead = make('div', 'ov-lead');
    lead.appendChild(make('p', 'ov-eyebrow', 'Review of ' + (data.meta.name || 'this series')));
    lead.appendChild(make('h2', 'ov-title', n === 0 ? 'Nothing stood out' :
      (n === 1 ? 'One moment stood out' : n + ' moments stood out')));
    lead.appendChild(make('p', 'ov-summary', data.meta.summary || ''));
    if (n) {
      var kinds = make('div', 'ov-kinds');
      var order = ['spike', 'dip', 'run', 'shift'];
      var names = { spike: ['spike', 'spikes'], dip: ['dip', 'dips'], run: ['sustained stretch', 'sustained stretches'], shift: ['level shift', 'level shifts'] };
      order.forEach(function (k) {
        var c = data.events.filter(function (ev) { return ev.type === k; }).length;
        if (!c) return;
        var chipEl = make('span', 'kind-chip');
        chipEl.setAttribute('data-type', k);
        chipEl.appendChild(glyph(k, 13));
        chipEl.appendChild(document.createTextNode(c + ' ' + names[k][c === 1 ? 0 : 1]));
        kinds.appendChild(chipEl);
      });
      lead.appendChild(kinds);
    }
    host.appendChild(lead);

    var tiles = make('div', 'ov-tiles');
    var prog = make('div', 'ov-tile');
    prog.appendChild(ring(done, n));
    var pw = make('div');
    pw.appendChild(make('span', 'ov-label', 'Reviewed'));
    var pt = make('span', 'ov-value', n ? (done + ' of ' + n + ' reviewed') : 'Nothing to review');
    pt.id = 'progress-text';
    pw.appendChild(pt);
    pw.appendChild(make('span', 'ov-note', n && done < n ? 'C, E, or D decides the event in focus' : (n ? 'Every event has a decision' : 'Lower the sensitivity to look closer')));
    prog.appendChild(pw);
    tiles.appendChild(prog);

    if (n) {
      var top = data.events.slice().sort(function (a, b) { return b.weight - a.weight; })[0];
      var strong = make('button', 'ov-tile ov-strongest');
      strong.type = 'button';
      strong.setAttribute('data-event', top.id);
      var sg = make('span', 'ov-glyph'); sg.appendChild(glyph(top.type, 22));
      strong.appendChild(sg);
      var sw = make('div');
      sw.appendChild(make('span', 'ov-label', 'Start here'));
      sw.appendChild(make('span', 'ov-value', top.title));
      sw.appendChild(make('span', 'ov-note', top.when + ', ' + top.size_text + ' the usual variation'));
      strong.appendChild(sw);
      tiles.appendChild(strong);
    }

    var chance = make('div', 'ov-tile');
    var cg = make('span', 'ov-glyph ov-dice');
    cg.appendChild(lineIcon('M3 3h10v10H3z M6 6h.01 M10 10h.01 M10 6h.01 M6 10h.01'));
    chance.appendChild(cg);
    var cw = make('div');
    cw.appendChild(make('span', 'ov-label', 'Could be chance'));
    cw.appendChild(make('span', 'ov-value', chanceCount === null ? 'Checking' :
      (chanceCount < 0.05 ? 'No readings flagged' : (chanceCount < 1 ? 'Less than one reading' :
        'About ' + Math.round(chanceCount) + (Math.round(chanceCount) === 1 ? ' reading' : ' readings')))));
    cw.appendChild(make('span', 'ov-note', 'on quiet data like this, at this setting'));
    chance.appendChild(cw);
    if (chanceText) chance.title = chanceText;
    tiles.appendChild(chance);
    host.appendChild(tiles);
  }

  // The tally drives the overview and the done banner together.
  function renderProgress() {
    var total = data.events.length, done = 0;
    data.events.forEach(function (ev) { if (statusOf(ev.id) !== 'new') done++; });
    renderOverview();
    var banner = document.getElementById('review-done');
    if (banner) banner.classList.toggle('is-on', total > 0 && done === total);
  }

  // The event in focus, told as a short story: a picture of the moment,
  // what happened, how sure the app is, and what the reviewer decides.
  function fact(label, value, note, isText) {
    var box = make('div', 'fact');
    box.appendChild(make('span', 'fact-label', label));
    box.appendChild(make('span', 'fact-value' + (isText ? ' text' : ''), value));
    if (note) box.appendChild(make('span', 'fact-note', note));
    return box;
  }

  function section(title, extra) {
    var sec = make('section', 'focus-section');
    var head = make('div', 'section-head');
    head.appendChild(make('h3', null, title));
    if (extra) head.appendChild(extra);
    sec.appendChild(head);
    return sec;
  }

  // The rating in a plain sentence, so the bars are never the only answer.
  function verdict(ev) {
    if (ev.type === 'shift') {
      return { strong: 'Solid. The step is large and it holds when more proof is asked.',
               moderate: 'Likely. The step either is large or holds under a stricter test, not both.',
               weak: 'Uncertain. The step is small and fades under a stricter test.' }[ev.rating];
    }
    return { strong: 'Solid. Several checks point to this same moment, well past the line.',
             moderate: 'Likely. Some checks agree, or it sits close to the line.',
             weak: 'Uncertain. Only one check sees it, and it barely crosses the line.' }[ev.rating];
  }

  // How far past the line, as a bar from zero to three times the line, with
  // the line itself marked. Anything past three fills the bar.
  function meter(ev) {
    var wrap = make('div', 'meter');
    var m = parseFloat(String(ev.margin_text).replace(/[^0-9.]/g, '')) || 0;
    var track = make('div', 'meter-track');
    var fill = make('div', 'meter-fill');
    fill.style.width = Math.min(100, m / 3 * 100) + '%';
    fill.style.background = 'var(--' + ev.type + ')';
    track.appendChild(fill);
    var tick = make('span', 'meter-line');
    tick.style.left = (100 / 3) + '%';
    track.appendChild(tick);
    wrap.appendChild(track);
    var scale = make('div', 'meter-scale');
    scale.appendChild(make('span', null, '0'));
    var lineWord = make('span', 'meter-mark', ev.type === 'shift' ? 'smallest step' : 'the line');
    lineWord.style.left = (100 / 3) + '%';
    scale.appendChild(lineWord);
    scale.appendChild(make('span', null, '3×'));
    wrap.appendChild(scale);
    return wrap;
  }

  function renderFocus() {
    var host = document.getElementById('focus-body');
    if (!host) return;
    host.textContent = '';
    var ev = null;
    for (var i = 0; i < data.events.length; i++) if (data.events[i].id === current) ev = data.events[i];
    if (!ev) {
      var empty = make('div', 'focus-empty');
      empty.appendChild(make('h2', 'focus-title', data.events.length ? 'Pick an event' : 'A quiet series'));
      empty.appendChild(make('p', 'hint', data.events.length ?
        'Choose one from the list or the chart to see what happened.' :
        'Nothing crossed the line at these settings. Open Detection to look closer, or take the report as it stands.'));
      host.appendChild(empty);
      return;
    }
    var card = document.getElementById('focus-card');
    if (card) card.setAttribute('data-type', ev.type);

    // The hero: the shape, the title, the time, and a close up of the
    // readings around the moment.
    var hero = make('div', 'focus-hero');
    var head = make('div', 'focus-head');
    var g = make('span', 'focus-glyph'); g.appendChild(glyph(ev.type, 26));
    head.appendChild(g);
    var titles = make('div');
    titles.appendChild(make('h2', 'focus-title', ev.title));
    titles.appendChild(make('div', 'focus-when', ev.when_full));
    head.appendChild(titles);
    var tags = make('div', 'focus-tags');
    tags.appendChild(statusTag(statusOf(ev.id)));
    head.appendChild(tags);
    hero.appendChild(head);
    var close = make('div', 'focus-picture');
    close.appendChild(picture(ev, 900, 150, { pad: 10, band: true, marker: true }));
    var cap = make('div', 'picture-caption');
    cap.appendChild(make('span', 'pc-band', 'Expected range'));
    cap.appendChild(make('span', 'pc-event', 'This event'));
    close.appendChild(cap);
    hero.appendChild(close);
    host.appendChild(hero);

    var body = make('div', 'focus-body-inner');
    body.appendChild(make('p', 'focus-prose', ev.prose));

    var facts = make('div', 'facts');
    facts.appendChild(fact('Size', ev.size_text, 'times the usual variation'));
    if (ev.type === 'shift') {
      facts.appendChild(fact('Level', ev.before_text + ' → ' + ev.after_text, 'before and after'));
    } else {
      facts.appendChild(fact('Reading', ev.observed_text, 'expected about ' + ev.expected_text));
    }
    if (ev.type === 'run') facts.appendChild(fact('Length', String(ev.len), 'readings in a row'));
    if (ev.known) facts.appendChild(fact('Known event', ev.known, 'lines up with this', true));
    body.appendChild(facts);

    // How sure: a sentence first, then the three checks as pictures.
    var sure = section('How sure', ratingTag(ev.rating));
    sure.classList.add('agree');
    sure.appendChild(make('p', 'verdict', verdict(ev)));
    var checks = make('div', 'checks');
    var methodsBox = make('div', 'check');
    methodsBox.appendChild(make('span', 'check-label', 'Methods that see it, ' + ev.seen_n + ' of ' + ev.seen_of));
    var pills = make('div', 'method-pills');
    (ev.methods || []).forEach(function (m) {
      var p = make('span', 'method-pill' + (m.seen ? ' seen' : ''));
      p.appendChild(lineIcon(m.seen ? 'M3 8.5l3.2 3.2L13 5' : 'M4 8h8'));
      p.appendChild(document.createTextNode(m.label));
      p.setAttribute('aria-label', m.label + (m.seen ? ' sees it' : ' does not see it'));
      pills.appendChild(p);
    });
    methodsBox.appendChild(pills);
    checks.appendChild(methodsBox);
    var far = make('div', 'check');
    far.appendChild(make('span', 'check-label', (ev.type === 'shift' ? 'Against the smallest step reported, ' : 'How far past the line, ') + ev.margin_text));
    far.appendChild(meter(ev));
    checks.appendChild(far);
    if (ev.holds !== undefined && ev.holds !== null) {
      var hold = make('div', 'check');
      hold.appendChild(make('span', 'check-label', 'Holds at twice the proof'));
      var hp = make('span', 'method-pill' + (ev.holds ? ' seen' : ''));
      hp.appendChild(lineIcon(ev.holds ? 'M3 8.5l3.2 3.2L13 5' : 'M4 4l8 8M12 4l-8 8'));
      hp.appendChild(document.createTextNode(ev.holds ? 'Yes, it holds' : 'No, it fades'));
      hold.appendChild(hp);
      checks.appendChild(hold);
    }
    sure.appendChild(checks);
    body.appendChild(sure);

    // Your decision: three choices that say what each one means, the note,
    // and the ways on.
    var decide = section('Your decision');
    var row = make('div', 'decide-row');
    row.setAttribute('role', 'group');
    row.setAttribute('aria-label', 'Decision');
    [['confirmed', 'Confirm', 'A real problem', 'C'], ['expected', 'Expected', 'Known or planned', 'E'],
     ['dismissed', 'Dismiss', 'A false alarm', 'D']].forEach(function (d) {
      var b = make('button', 'decide');
      b.type = 'button';
      b.setAttribute('data-status', d[0]);
      b.setAttribute('aria-pressed', String(statusOf(ev.id) === d[0]));
      b.setAttribute('aria-keyshortcuts', d[3]);
      var icon = make('span', 'decide-icon'); icon.appendChild(lineIcon(STATUS[d[0]].icon));
      b.appendChild(icon);
      var w = make('span', 'decide-words');
      w.appendChild(make('span', 'decide-name', d[1]));
      w.appendChild(make('span', 'decide-sub', d[2]));
      b.appendChild(w);
      var k = make('kbd', null, d[3]); k.setAttribute('aria-hidden', 'true');
      b.appendChild(k);
      row.appendChild(b);
    });
    decide.appendChild(row);
    var label = make('label', 'sr-only', 'Note about this event');
    label.setAttribute('for', 'focus-note');
    decide.appendChild(label);
    var box = make('textarea', 'note-box');
    box.id = 'focus-note';
    box.placeholder = 'What did you find? Notes go into the report and the saved review.';
    box.maxLength = 4000;
    box.value = noteOf(ev.id);
    decide.appendChild(box);

    var foot = make('div', 'focus-foot');
    var prev = make('button', 'btn', '← Previous'); prev.type = 'button'; prev.id = 'focus-prev';
    var next = make('button', 'btn', 'Next →'); next.type = 'button'; next.id = 'focus-next';
    foot.appendChild(prev); foot.appendChild(next);
    foot.appendChild(make('span', 'spacer'));
    var add = make('button', 'btn btn-quiet', 'Add as a known event'); add.type = 'button'; add.id = 'focus-known';
    foot.appendChild(add);
    if (data.model && data.model.ready) {
      var ask = make('button', 'btn', 'Suggest causes'); ask.type = 'button'; ask.id = 'focus-ask';
      foot.appendChild(ask);
    }
    decide.appendChild(foot);
    body.appendChild(decide);

    var mn = notes[ev.id];
    if (mn) {
      var box2 = make('div', 'model-note');
      box2.appendChild(make('span', 'model-tag', 'Model note from ' + mn.model));
      box2.appendChild(document.createTextNode(mn.text));
      body.appendChild(box2);
    }
    host.appendChild(body);
  }

  // Known events come from the server with their times already written in
  // the series' own format. Removing one asks the server by position.
  function renderKnown() {
    var list = document.getElementById('known-list');
    if (!list || !data) return;
    list.textContent = '';
    if (!data.known.length) {
      list.appendChild(make('li', 'hint', 'None yet. Add deploys, holidays, or anything else you already know about.'));
      return;
    }
    data.known.forEach(function (k, i) {
      var li = document.createElement('li');
      li.appendChild(make('span', 'k-when', k.when));
      li.appendChild(make('span', 'k-label', k.label));
      var rm = make('button', null, '×');
      rm.type = 'button';
      rm.setAttribute('data-known-remove', String(i + 1));
      rm.setAttribute('aria-label', 'Remove ' + k.label);
      li.appendChild(rm);
      list.appendChild(li);
    });
  }

  function renderAll() {
    if (!data) return;
    renderFilters();
    renderQueue();
    renderProgress();
    renderFocus();
    renderKnown();
  }

  // Bringing an event into focus updates the queue, the focus card, and the
  // chart together, and tells the server so a known event can be added at
  // the right time from the focus card.
  function select(id, opts) {
    if (!data) return;
    current = id;
    send('focus_event', id);
    renderQueue();
    renderFocus();
    if (window.NcChart) window.NcChart.select(id);
    var item = document.querySelector('.q-item[data-event="' + CSS.escape(id) + '"]');
    if (item && item.scrollIntoView && !(opts && opts.quiet)) item.scrollIntoView({ block: 'nearest' });
    if (opts && opts.from === 'chart') {
      var card = document.getElementById('focus-card');
      if (card) card.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    }
  }

  // Moving follows the queue as filtered and ordered on screen, so the next
  // event is always the one the reviewer sees below.
  function step(dir) {
    var list = visible();
    if (!list.length) return;
    var at = -1;
    for (var i = 0; i < list.length; i++) if (list[i].id === current) at = i;
    var next = Math.max(0, Math.min(list.length - 1, at + dir));
    if (at === -1) next = 0;
    select(list[next].id);
  }

  // A decision moves the review on to the next event still waiting, which
  // is what a reviewer working down the queue wants next.
  function decide(status) {
    if (!current) return;
    var same = statusOf(current) === status;
    decisions[current] = { status: same ? 'new' : status, note: noteOf(current) };
    send('decision', { id: current, status: decisions[current].status, note: decisions[current].note });
    var waiting = ordered().filter(function (ev) { return statusOf(ev.id) === 'new'; });
    renderFilters();
    renderProgress();
    if (!same && waiting.length) select(waiting[0].id);
    else { renderQueue(); renderFocus(); }
  }

  // Notes are sent a moment after typing stops rather than on every key,
  // which keeps the socket quiet while the note is being written.
  function saveNote(value) {
    if (!current) return;
    var d = decisions[current] || { status: 'new', note: '' };
    d.note = value.slice(0, 4000);
    decisions[current] = d;
    clearTimeout(noteTimer);
    var id = current;
    noteTimer = setTimeout(function () { send('decision', { id: id, status: d.status, note: d.note }); }, 400);
  }

  // Shortcuts must never fire while someone is writing a note or a field.
  function typing(target) {
    if (!target) return false;
    var tag = (target.tagName || '').toLowerCase();
    return tag === 'input' || tag === 'textarea' || tag === 'select' || target.isContentEditable;
  }

  // Shortcuts only act when the review is on screen and nothing covers it,
  // such as a dialog, the tour, or a Show me walk.
  function reviewShown() {
    var v = document.querySelector('[data-view="review"]');
    return v && v.classList.contains('is-on') && !document.querySelector('.modal.show, .tour-veil, .beacon');
  }

  document.addEventListener('keydown', function (e) {
    if (!data || !reviewShown() || e.metaKey || e.ctrlKey || e.altKey) return;
    if (typing(e.target)) {
      if (e.key === 'Escape' && e.target.id === 'focus-note') e.target.blur();
      return;
    }
    var k = e.key.toLowerCase();
    if (k === 'j' || e.key === 'ArrowDown') { e.preventDefault(); step(1); }
    else if (k === 'k' || e.key === 'ArrowUp') { e.preventDefault(); step(-1); }
    else if (KEYS[k]) { e.preventDefault(); decide(KEYS[k]); }
    else if (k === 'n') { var box = document.getElementById('focus-note'); if (box) { e.preventDefault(); box.focus(); } }
  });

  // One delegated listener serves every control in the review, so controls
  // keep working however often the queue and focus card are rebuilt.
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (!t || !t.closest) return;
    var item = t.closest('.q-item');
    if (item) { select(item.getAttribute('data-event'), { quiet: true }); return; }
    var top = t.closest('.ov-strongest');
    if (top) { select(top.getAttribute('data-event'), { from: 'chart' }); return; }
    var d = t.closest('.decide');
    if (d) { decide(d.getAttribute('data-status')); return; }
    if (t.closest('#focus-next')) { step(1); return; }
    if (t.closest('#focus-prev')) { step(-1); return; }
    if (t.closest('#focus-ask') && current) {
      var b = t.closest('#focus-ask');
      b.disabled = true; b.textContent = 'Asking the model';
      send('ask_event', { id: current, nonce: Date.now() });
      return;
    }
    if (t.closest('#focus-known') && current) { send('known_from_event', { id: current, nonce: Date.now() }); return; }
    var rm = t.closest('[data-known-remove]');
    if (rm) { send('known_remove', { index: Number(rm.getAttribute('data-known-remove')), nonce: Date.now() }); return; }
  });

  document.addEventListener('input', function (e) {
    if (e.target && e.target.id === 'focus-note') saveNote(e.target.value);
  });
  document.addEventListener('change', function (e) {
    if (e.target && e.target.id === 'q-sort') { sortBy = e.target.value; renderQueue(); }
    if (e.target && e.target.id === 'q-filter') { filter = e.target.value; renderFilters(); renderQueue(); }
  });

  // A new analysis keeps the event in focus when it is found again, since a
  // change of sensitivity should not throw the reviewer back to the top.
  function receive(payload) {
    var keep = current;
    data = payload;
    data.events = window.NcChart.toRows(payload.events || []);
    data.known = window.NcChart.toRows(payload.known || []);
    decisions = payload.decisions || {};
    notes = payload.model_notes || {};
    document.body.classList.add('has-data');
    if (window.jQuery) window.jQuery(document).trigger('shown');
    window.NcChart.setData(payload.series, data.events, data.known);
    var ids = data.events.map(function (ev) { return ev.id; });
    current = ids.indexOf(keep) >= 0 ? keep : null;
    if (!current && data.events.length) current = ordered()[0].id;
    if (window.NcChart) window.NcChart.select(current);
    renderAll();
    if (current) send('focus_event', current);
  }

  // Handlers are registered once Shiny exists. Registering at load races the
  // socket and loses quietly, so registration retries until it can succeed.
  function register() {
    if (window.Shiny && window.Shiny.addCustomMessageHandler) {
      window.Shiny.addCustomMessageHandler('review', receive);
      window.Shiny.addCustomMessageHandler('review-clear', function (unused) {
        data = null; current = null;
        document.body.classList.remove('has-data');
      });
      window.Shiny.addCustomMessageHandler('event-note', function (msg) {
        if (!msg || !msg.id) return;
        if (msg.ok) notes[msg.id] = { model: msg.model, text: msg.text };
        if (msg.id === current) {
          renderFocus();
          if (!msg.ok) {
            var host = document.getElementById('focus-body');
            if (host) host.appendChild(make('p', 'hint', msg.text));
          }
        }
      });
      // The chance check runs after the main result, so its tile fills in
      // a moment later than the rest of the overview.
      window.Shiny.addCustomMessageHandler('chance', function (msg) {
        chanceText = (msg && msg.text) || '';
        chanceCount = msg && typeof msg.count === 'number' ? msg.count : null;
        if (data) renderOverview();
      });
      window.Shiny.addCustomMessageHandler('known-list', function (known) {
        if (!data) return;
        data.known = window.NcChart.toRows(known || []);
        renderKnown();
      });
    } else {
      setTimeout(register, 60);
    }
  }
  register();

  window.NcReview = {
    receive: receive,
    select: select,
    decide: decide,
    step: step,
    current: function () { return current; },
    decisions: function () { return decisions; },
    fileBase: function () { return (data && data.meta && data.meta.file_base) || 'nonconformity'; }
  };
})();
