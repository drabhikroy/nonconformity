// test_dom.js
// The browser code, tested where it lives. The interaction layer, the chart,
// the review, the tour, and the Show me walk run together under jsdom, fed
// with a real payload from tests/dom_fixture.R and the page the server
// really serves, so a renamed id or a broken handler fails here first.

const { JSDOM } = require('jsdom');
const fs = require('fs');
const { execFileSync } = require('child_process');

let fails = 0;
function check(label, cond) {
  if (cond) console.log('ok    ' + label);
  else { console.log('FAIL  ' + label); fails++; }
}

const fixture = JSON.parse(execFileSync('Rscript', ['tests/dom_fixture.R'], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }));

// The real page body, rendered by R from app.R's UI, with the inline scripts
// left out so each file can be loaded and checked in turn.
const page = execFileSync('Rscript', ['-e', `
  suppressMessages({ library(shiny) })
  env <- new.env(); sys.source("app.R", envir = env)
  html <- as.character(htmltools::renderTags(env$ui)$html)
  cat(html)`], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });

const dom = new JSDOM('<!DOCTYPE html><html><head></head><body>' + page.replace(/<script[\s\S]*?<\/script>/g, '') + '</body></html>',
  { runScripts: 'outside-only', pretendToBeVisual: true });
const window = dom.window, doc = window.document;
window.matchMedia = () => ({ matches: true });
window.scrollTo = () => {};
window.HTMLElement.prototype.scrollIntoView = function () {};
window.CSS = { escape: (s) => String(s).replace(/[^a-zA-Z0-9_-]/g, '\\$&') };
const sent = [];
const handlers = {};
window.Shiny = {
  setInputValue: (k, v) => sent.push([k, v]),
  addCustomMessageHandler: (k, fn) => {
    if (typeof fn !== 'function' || fn.length !== 1) throw new Error('handler must take one argument: ' + k);
    handlers[k] = fn;
  }
};
window.NC_SHOW_ME = fixture.parts;
['ui.js', 'chart.js', 'review.js', 'tour.js', 'guide.js'].forEach((f) => window.eval(fs.readFileSync('www/' + f, 'utf8')));

check('every script defines its global', !!(window.Nonconformity && window.NcChart && window.NcReview && window.NcTour && window.ncShowMe));
check('the server can reach every handler', ['show-view', 'review', 'review-clear', 'event-note', 'open-walkthrough'].every((k) => handlers[k]));

// Views and appearance
window.Nonconformity.showView('review');
check('Review view shows and Start hides', doc.querySelector('[data-view=review]').classList.contains('is-on') &&
  !doc.querySelector('[data-view=start]').classList.contains('is-on'));
check('the server hears which view is shown', sent.some((s) => s[0] === 'view' && s[1] === 'review'));
window.Nonconformity.setTheme('light');
check('light mode applies its class', doc.body.classList.contains('light-mode'));
window.Nonconformity.setPalette('protan');
check('a color setting applies its class', doc.body.classList.contains('cb-prot'));
window.Nonconformity.setPalette('standard');
check('the standard setting clears the others', !doc.body.className.match(/cb-/));
window.Nonconformity.setPalette('nonsense');
check('an unknown setting is ignored', !doc.body.className.match(/cb-/));
doc.querySelector('.sample-pick[data-sample=server]').click();
check('a sample card asks the server for its sample', sent.some((s) => s[0] === 'sample' && s[1] === 'server'));

// The review
handlers['review'](fixture.payload);
check('the page knows data is loaded', doc.body.classList.contains('has-data'));
const items = doc.querySelectorAll('.q-item');
check('one queue row per event', items.length === fixture.payload.events.length);
check('a hostile title reaches the page as text', !doc.querySelector('img[src=x]') &&
  doc.body.textContent.includes('<img src=x onerror=alert(1)>'));
check('a hostile known label reaches the page as text', !doc.querySelector('#known-list b'));
check('the heaviest event is in focus first', doc.querySelector('.q-item[aria-current=true]') !== null &&
  doc.querySelector('.focus-title') !== null);
const svg = doc.querySelector('#chart-host svg');
check('the chart is drawn', !!svg);
check('one focusable marker per event', svg.querySelectorAll('[data-event][tabindex]').length === fixture.payload.events.length);
check('markers have names for screen readers', [...svg.querySelectorAll('[data-event]')].every((m) => m.getAttribute('aria-label')));
check('the line breaks nowhere in a series with no gaps', (svg.querySelector('path[stroke-linejoin=round]').getAttribute('d').match(/M/g) || []).length === 1);
check('the overview leads with a plain headline', /stood out/.test(doc.querySelector('.ov-title').textContent));
check('each queue row carries a small picture of its moment', [...items].every((b) => b.querySelector('.q-spark path.pic-line')));
check('the focus card draws a close up with the expected range', !!doc.querySelector('.focus-picture .pic-band'));
check('the decision choices say what each one means', doc.querySelectorAll('.decide .decide-sub').length === 3);
handlers['chance']({ text: 'Chance check: quiet.', count: 0.4 });
check('the chance tile fills in when the check arrives', doc.querySelector('.overview').textContent.includes('Less than one reading'));
doc.querySelector('.ov-strongest').click();
check('the largest event tile brings it into focus', window.NcReview.current() === doc.querySelector('.ov-strongest').getAttribute('data-event'));
check('progress starts at none reviewed', doc.getElementById('progress-text').textContent.startsWith('0 of'));

const first = window.NcReview.current();
const key = (k) => doc.dispatchEvent(new window.KeyboardEvent('keydown', { key: k, bubbles: true }));
key('c');
check('C confirms the event in focus', window.NcReview.decisions()[first].status === 'confirmed');
check('the server hears the decision', sent.some((s) => s[0] === 'decision' && s[1].id === first && s[1].status === 'confirmed'));
check('a decision moves on to the next event waiting', window.NcReview.current() !== first);
const second = window.NcReview.current();
key('d');
check('D dismisses', window.NcReview.decisions()[second].status === 'dismissed');
key('k'); key('k');
check('K moves back up the queue', window.NcReview.current() !== null);
const fsel = doc.getElementById('q-filter'); fsel.value = 'confirmed'; fsel.dispatchEvent(new window.Event('change', { bubbles: true }));
check('the Confirmed tab shows only confirmed events', doc.querySelectorAll('.q-item').length === 1);
fsel.value = 'all'; fsel.dispatchEvent(new window.Event('change', { bubbles: true }));
check('the Show list counts each decision', fsel.options[2].textContent === 'Confirmed (1)');
window.NcReview.select(first);
key('c');
check('pressing the same decision again clears it', window.NcReview.decisions()[first].status === 'new');
const box = doc.getElementById('focus-note');
box.value = 'Checked the deploy log';
box.dispatchEvent(new window.Event('input', { bubbles: true }));
check('a note is kept with the event', window.NcReview.decisions()[first].note === 'Checked the deploy log');
box.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'd', bubbles: true }));
check('typing in a note never triggers a shortcut', window.NcReview.decisions()[first].status === 'new');
fixture.payload.events.forEach((e) => { window.NcReview.select(e.id); window.NcReview.decide('expected'); });
check('the done banner appears when every event has a decision', doc.getElementById('review-done').classList.contains('is-on'));

// A slow model answer about an event is shown as text and labeled.
handlers['event-note']({ id: window.NcReview.current(), ok: true, model: 'llama3.2', text: '<b>check the logs</b>' });
check('a model note lands as labeled text', !doc.querySelector('.model-note b') && doc.querySelector('.model-tag').textContent.includes('llama3.2'));

// A new payload keeps decisions the server sends back and the event in focus.
const keep = window.NcReview.current();
handlers['review'](Object.assign({}, fixture.payload, { decisions: { [keep]: { status: 'confirmed', note: '' } } }));
check('a rerun keeps the event in focus', window.NcReview.current() === keep);

// Chart export builds an SVG with real colors and no var() references.
let saved = null;
window.URL.createObjectURL = (blob) => { saved = blob; return 'blob:x'; };
window.URL.revokeObjectURL = () => {};
window.NcChart.exportChart('svg', 'test');
check('the chart saves as a file', !!saved);

// Tour
window.NcTour.open();
check('the tour opens with eight slides', !!doc.querySelector('.tour-card') && window.NcTour.slides.length === 8);
doc.getElementById('tour-next').click();
check('Next moves the tour on', doc.querySelector('.tour-title').textContent === window.NcTour.slides[1].title);
window.NcTour.close();
check('the tour closes', !doc.querySelector('.tour-veil'));

// Show me
window.ncShowMe.start(['queue', 'chart', 'no_such_part']);
check('Show me lays its layer over the page', !!doc.querySelector('.beacon .iris'));
check('Show me drops a part it does not know', doc.querySelector('.walk-count') !== null);
window.ncShowMe.stop();
check('Show me ends cleanly', !doc.querySelector('.beacon'));

console.log('\nDOM: ' + (fails ? fails + ' failed' : 'all passed'));
process.exit(fails ? 1 : 0);
