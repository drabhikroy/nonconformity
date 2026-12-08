/* tour.js
   The short tour. Eight slides, each with a small inline picture on a fixed
   stage. It opens on the first visit and any time from Help. Every drawing
   uses the live color tokens, so the pictures match whatever mode and color
   setting the person picked.

   Copyright Abhik Roy. Released under the PolyForm Noncommercial License
   1.0.0. See LICENSE.md. */

(function () {
  var SEEN_KEY = 'nonconformity-tour-seen';
  var stageW = 300, stageH = 160;

  function stage(inner) {
    return '<svg width="' + stageW + '" height="' + stageH + '" viewBox="0 0 ' +
      stageW + ' ' + stageH + '" role="img" aria-hidden="true">' + inner + '</svg>';
  }

  /* A wobbling line with one tall spike, the app in one picture. */
  function vWelcome() {
    return stage(
      '<path d="M 10 110 L 50 100 L 90 108 L 120 40 L 150 108 L 200 98 L 250 104 L 290 96"' +
      ' fill="none" stroke="var(--line)" stroke-width="3" stroke-linecap="round"/>' +
      '<path d="M 120 22 L 129 40 L 111 40 Z" fill="var(--spike)"/>' +
      '<text x="150" y="145" text-anchor="middle" font-size="13" fill="var(--m)">One reading stands apart</text>'
    );
  }

  /* A tiny CSV sheet with two columns. */
  function vData() {
    var rows = '';
    for (var i = 0; i < 4; i++) {
      var y = 46 + i * 24;
      rows += '<rect x="70" y="' + y + '" width="76" height="16" rx="3" fill="var(--sf2)" stroke="var(--br)"/>' +
              '<rect x="156" y="' + y + '" width="60" height="16" rx="3" fill="var(--sf2)" stroke="var(--br)"/>';
    }
    return stage(
      '<rect x="58" y="16" width="170" height="130" rx="10" fill="var(--sf)" stroke="var(--br)" stroke-width="2"/>' +
      '<text x="108" y="38" text-anchor="middle" font-size="12" fill="var(--t)">stamp</text>' +
      '<text x="186" y="38" text-anchor="middle" font-size="12" fill="var(--t)">value</text>' + rows +
      '<text x="250" y="90" font-size="12" fill="var(--m)">.csv</text>'
    );
  }

  /* Trend plus season: a slow rise with a repeating wave on top. */
  function vPattern() {
    return stage(
      '<path d="M 15 120 L 285 78" fill="none" stroke="var(--m)" stroke-width="2" stroke-dasharray="6 5"/>' +
      '<path d="M 15 118 Q 35 92 55 114 Q 75 134 95 108 Q 115 84 135 106 Q 155 126 175 100 Q 195 76 215 98 Q 235 118 255 92 Q 270 76 285 84"' +
      ' fill="none" stroke="var(--accent)" stroke-width="3"/>' +
      '<text x="150" y="150" text-anchor="middle" font-size="13" fill="var(--m)">A rhythm rides a slow trend</text>'
    );
  }

  /* The expected band with one point outside it. */
  function vBand() {
    return stage(
      '<path d="M 15 60 L 285 52 L 285 108 L 15 116 Z" fill="var(--accent)" fill-opacity="0.16"/>' +
      '<path d="M 15 88 L 80 84 L 140 86 L 180 30 L 220 84 L 285 80" fill="none" stroke="var(--accent)" stroke-width="3"/>' +
      '<path d="M 180 14 L 189 32 L 171 32 Z" fill="var(--spike)"/>' +
      '<text x="150" y="148" text-anchor="middle" font-size="13" fill="var(--m)">Outside the band means a card</text>'
    );
  }

  /* The four marker shapes with their names. */
  function vShapes() {
    return stage(
      '<path d="M 45 44 L 57 68 L 33 68 Z" fill="var(--spike)"/>' +
      '<text x="45" y="88" text-anchor="middle" font-size="12" fill="var(--t)">Spike</text>' +
      '<path d="M 111 44 L 135 44 L 123 68 Z" fill="var(--dip)"/>' +
      '<text x="123" y="88" text-anchor="middle" font-size="12" fill="var(--t)">Dip</text>' +
      '<rect x="181" y="50" width="30" height="13" rx="3" fill="var(--run)"/>' +
      '<text x="196" y="88" text-anchor="middle" font-size="12" fill="var(--t)">Run</text>' +
      '<path d="M 262 42 L 276 56 L 262 70 L 248 56 Z" fill="var(--shift)"/>' +
      '<text x="262" y="88" text-anchor="middle" font-size="12" fill="var(--t)">Shift</text>' +
      '<text x="150" y="128" text-anchor="middle" font-size="13" fill="var(--m)">Shape carries meaning, not color alone</text>'
    );
  }





  /* Three bars of rising height beside two method names, for the
     agreement check. */
  function vAgree() {
    return stage(
      '<rect x="40" y="30" width="220" height="100" rx="12" fill="var(--sf)" stroke="var(--br)" stroke-width="2"/>' +
      '<rect x="62" y="84" width="10" height="16" rx="2" fill="var(--accent)"/>' +
      '<rect x="78" y="72" width="10" height="28" rx="2" fill="var(--accent)"/>' +
      '<rect x="94" y="60" width="10" height="40" rx="2" fill="var(--accent)"/>' +
      '<path d="M128 62 l6 6 l11 -12" fill="none" stroke="var(--t)" stroke-width="2.4" stroke-linecap="round"/>' +
      '<text x="154" y="68" font-size="12" fill="var(--t)">Resistant</text>' +
      '<path d="M128 90 l6 6 l11 -12" fill="none" stroke="var(--t)" stroke-width="2.4" stroke-linecap="round"/>' +
      '<text x="154" y="96" font-size="12" fill="var(--t)">Seasonal</text>' +
      '<text x="150" y="150" text-anchor="middle" font-size="13" fill="var(--m)">Several checks, not one line</text>'
    );
  }

  /* Three decision buttons, the first pressed. */
  function vDecide() {
    return stage(
      '<rect x="22" y="56" width="80" height="38" rx="10" fill="var(--accent)"/>' +
      '<text x="62" y="80" text-anchor="middle" font-size="13" fill="var(--on-accent)">Confirm</text>' +
      '<rect x="110" y="56" width="80" height="38" rx="10" fill="var(--sf2)" stroke="var(--br)"/>' +
      '<text x="150" y="80" text-anchor="middle" font-size="13" fill="var(--t)">Expected</text>' +
      '<rect x="198" y="56" width="80" height="38" rx="10" fill="var(--sf2)" stroke="var(--br)"/>' +
      '<text x="238" y="80" text-anchor="middle" font-size="13" fill="var(--t)">Dismiss</text>' +
      '<text x="150" y="140" text-anchor="middle" font-size="13" fill="var(--m)">One decision per event, then the next</text>'
    );
  }

  /* A page with a chart and lines of text, for the report. */
  function vReport() {
    return stage(
      '<rect x="88" y="10" width="124" height="140" rx="8" fill="var(--sf)" stroke="var(--br)" stroke-width="2"/>' +
      '<path d="M100 60 L120 52 L136 58 L150 30 L164 56 L200 50" fill="none" stroke="var(--line)" stroke-width="2"/>' +
      '<path d="M150 22 l5 9 h-10 z" fill="var(--spike)"/>' +
      '<rect x="100" y="76" width="100" height="6" rx="3" fill="var(--sf2)"/>' +
      '<rect x="100" y="90" width="86" height="6" rx="3" fill="var(--sf2)"/>' +
      '<rect x="100" y="104" width="94" height="6" rx="3" fill="var(--sf2)"/>' +
      '<rect x="100" y="118" width="70" height="6" rx="3" fill="var(--sf2)"/>' +
      '<path d="M54 40 v28 M48 62 l6 6 l6 -6" fill="none" stroke="var(--m)" stroke-width="2"/>' +
      '<path d="M246 40 v28 M240 62 l6 6 l6 -6" fill="none" stroke="var(--m)" stroke-width="2"/>'
    );
  }

  var slides = [
    { title: 'Welcome to Nonconformity',
      body: 'Nonconformity reads a series of timestamped readings, learns its usual rhythm, and points to the moments that break it. Then it walks you through each one until the review is done.',
      art: vWelcome },
    { title: 'Bring your data',
      body: 'One column of times and one of readings is all it takes, in a CSV, Excel, SPSS, or Stata file. The app finds the columns and you confirm. Or open a sample to see a whole review in a minute.',
      art: vData },
    { title: 'The expected pattern',
      body: 'Running medians follow the slow trend, and the shape of each day or week is learned from the readings themselves. Together they give the expected level at every moment, and missing readings are left as gaps.',
      art: vPattern },
    { title: 'How events are found',
      body: 'Around the expected level sits a band whose width is a multiple of the usual variation. Sensitivity sets the multiple. Readings outside the band become events, and lasting changes of level are found on their own.',
      art: vBand },
    { title: 'Four kinds of events',
      body: 'A spike, a dip, a sustained stretch, and a level shift each have their own marker shape. Shapes carry the meaning alongside color, so the chart reads under any color setting and in gray print.',
      art: vShapes },
    { title: 'Agreement, not a single line',
      body: 'Each event is checked again: do the other methods see it, and how far past the line does it sit. A chance check says how many flags this setting would raise on quiet data, so you know what noise looks like.',
      art: vAgree },
    { title: 'Decide, one event at a time',
      body: 'Confirm a real problem, mark something expected, or dismiss a false alarm, and add a note. J and K move through the queue, and C, E, and D decide. Known events like deploys label the events they explain.',
      art: vDecide },
    { title: 'Take the report',
      body: 'A printable report, the events as a spreadsheet, an R script that reruns everything, and a saved review you can open later. An optional model on this computer can suggest causes and draft a summary.',
      art: vReport }
  ];

  var idx = 0;
  var veil = null;

  function seen() {
    try { return localStorage.getItem(SEEN_KEY) === 'yes'; } catch (e) { return true; }
  }
  function markSeen() {
    try { localStorage.setItem(SEEN_KEY, 'yes'); } catch (e) {}
  }

  /* Each paint rebuilds the card from the slide table, so the arrows,
     dots, and vignette can never drift out of step with each other. */
  function paint() {
    if (!veil) return;
    var s = slides[idx];
    veil.textContent = '';
    var card = document.createElement('div');
    card.className = 'tour-card';
    card.setAttribute('role', 'dialog');
    card.setAttribute('aria-modal', 'true');
    card.setAttribute('aria-labelledby', 'tour-title');
    var title = document.createElement('h2');
    title.className = 'tour-title'; title.id = 'tour-title'; title.textContent = s.title;
    var stageBox = document.createElement('div');
    stageBox.className = 'tour-stage';
    // The drawings are fixed strings written in this file, never data.
    stageBox.innerHTML = s.art();
    var body = document.createElement('p');
    body.className = 'tour-body'; body.textContent = s.body;
    var nav = document.createElement('div');
    nav.className = 'tour-nav';
    function button(id, cls, words, disabled) {
      var b = document.createElement('button');
      b.type = 'button'; b.id = id; b.className = cls; b.textContent = words; b.disabled = !!disabled;
      nav.appendChild(b);
      return b;
    }
    button('tour-back', 'btn', 'Back', idx === 0);
    var next = button('tour-next', 'btn btn-primary', idx === slides.length - 1 ? 'Start' : 'Next');
    button('tour-skip', 'btn btn-quiet', 'Skip');
    var dots = document.createElement('div');
    dots.className = 'tour-dots';
    dots.setAttribute('aria-label', 'Slide ' + (idx + 1) + ' of ' + slides.length);
    slides.forEach(function (_, i) {
      var d = document.createElement('span');
      d.className = 'tour-dot' + (i === idx ? ' on' : '');
      dots.appendChild(d);
    });
    nav.appendChild(dots);
    card.appendChild(title); card.appendChild(stageBox); card.appendChild(body); card.appendChild(nav);
    veil.appendChild(card);
    next.focus();
  }

  /* Opening is idempotent: a second call while the veil is up does
     nothing, which makes the header button safe to mash. */
  function open() {
    if (veil) return;
    idx = 0;
    veil = document.createElement('div');
    veil.className = 'tour-veil';
    document.body.appendChild(veil);
    paint();
  }

  /* Closing marks the tour as seen and hands focus to Help, where the
     tour can be found again. */
  function close() {
    if (!veil) return;
    veil.remove();
    veil = null;
    markSeen();
    var opener = document.getElementById('open_help');
    if (opener) opener.focus();
  }

  document.addEventListener('click', function (e) {
    var t = e.target;
    if (!t) return;
    if (!veil) return;
    if (t.id === 'tour-next') {
      if (idx === slides.length - 1) close();
      else { idx += 1; paint(); }
    }
    if (t.id === 'tour-back' && idx > 0) { idx -= 1; paint(); }
    if (t.id === 'tour-skip') close();
  });

  document.addEventListener('keydown', function (e) {
    if (!veil) return;
    if (e.key === 'Escape') close();
    if (e.key === 'ArrowRight' && idx < slides.length - 1) { idx += 1; paint(); }
    if (e.key === 'ArrowLeft' && idx > 0) { idx -= 1; paint(); }
  });

  /* The server can also open the tour through a custom message, and the
     registration retries until Shiny exists rather than racing it. */
  function register() {
    if (window.Shiny && window.Shiny.addCustomMessageHandler) {
      window.Shiny.addCustomMessageHandler('open-walkthrough', function (unused) { open(); });
    } else {
      setTimeout(register, 120);
    }
  }
  register();

  function boot() {
    if (!seen()) open();
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }

  /* Exposed for the DOM test harness. */
  window.NcTour = { open: open, close: close, slides: slides };
})();
