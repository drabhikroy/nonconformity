/* ui.js
   The small interaction layer that needs no server: the two views, light
   and dark modes, the color settings, the sample picker, the menus, the
   Detection panel, and the Help groups. It runs the moment the page
   renders, so appearance never waits on the socket.

   Copyright Abhik Roy. Released under the PolyForm Noncommercial License
   1.0.0. See LICENSE.md. */
window.Nonconformity = (function () {
  'use strict';

  // Each color setting is one class on the body; the stylesheet does the rest.
  var PALETTE_CLASS = { standard: '', deutan: 'cb-deut', protan: 'cb-prot', tritan: 'cb-trit', mono: 'cb-mono' };

  // Browser storage can throw in locked down contexts, so both helpers
  // fall back quietly to the defaults.
  function saved(key) { try { return window.localStorage.getItem(key); } catch (e) { return null; } }
  function store(key, value) { try { window.localStorage.setItem(key, value); } catch (e) {} }

  // Messages to the server are events, so a repeated choice still arrives.
  function send(name, value) {
    if (window.Shiny && window.Shiny.setInputValue) window.Shiny.setInputValue(name, value, { priority: 'event' });
  }

  // The chart reads colors when it draws, so a change of mode or color
  // setting redraws it.
  function repaint() { if (window.NcChart) window.NcChart.render(); }

  function showView(name) {
    var views = document.querySelectorAll('.view');
    for (var i = 0; i < views.length; i++) {
      views[i].classList.toggle('is-on', views[i].getAttribute('data-view') === name);
    }
    var tabs = document.querySelectorAll('[data-view-tab]');
    for (var j = 0; j < tabs.length; j++) {
      tabs[j].setAttribute('aria-selected', String(tabs[j].getAttribute('data-view-tab') === name));
    }
    window.scrollTo(0, 0);
    // Shiny pauses outputs it believes are hidden, and a view revealed by a
    // class change is not something it hears about, so it is told.
    if (window.jQuery) window.jQuery(document).trigger('shown');
    send('view', name);
    repaint();
  }

  // Appearance is remembered in this browser only. It is a preference of
  // the person at the screen, not part of any review.
  function setTheme(mode) {
    var light = mode === 'light';
    document.body.classList.toggle('light-mode', light);
    store('nonconformity-theme', light ? 'light' : 'dark');
    syncSettings();
    repaint();
  }

  function setPalette(name) {
    if (!Object.prototype.hasOwnProperty.call(PALETTE_CLASS, name)) return;
    Object.keys(PALETTE_CLASS).forEach(function (k) {
      if (PALETTE_CLASS[k]) document.body.classList.remove(PALETTE_CLASS[k]);
    });
    if (PALETTE_CLASS[name]) document.body.classList.add(PALETTE_CLASS[name]);
    store('nonconformity-palette', name);
    syncSettings();
    repaint();
  }

  // The Settings dialog is drawn by the server, so its pressed states are
  // brought into line with the page whenever it opens or a choice changes.
  function syncSettings() {
    var light = document.body.classList.contains('light-mode');
    var modes = document.querySelectorAll('[data-theme-choice]');
    for (var i = 0; i < modes.length; i++) {
      modes[i].setAttribute('aria-pressed', String((modes[i].getAttribute('data-theme-choice') === 'light') === light));
    }
    var current = saved('nonconformity-palette') || 'standard';
    var pals = document.querySelectorAll('[data-palette]');
    for (var j = 0; j < pals.length; j++) {
      pals[j].setAttribute('aria-checked', String(pals[j].getAttribute('data-palette') === current));
    }
  }

  // The samples open beneath the three ways in, and focus moves to the
  // first one so a keyboard user lands where the choice is.
  function toggleSamples(force) {
    var box = document.getElementById('start-samples');
    var way = document.getElementById('way-sample');
    if (!box) return;
    var on = typeof force === 'boolean' ? force : !box.classList.contains('is-on');
    box.classList.toggle('is-on', on);
    if (way) way.setAttribute('aria-expanded', String(on));
    if (on) {
      var first = box.querySelector('.sample-pick');
      if (first) first.focus({ preventScroll: true });
      box.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    }
  }

  // The Detection panel stays closed until asked for; most reviews never
  // need it. Shiny is told when it opens so its outputs draw.
  function toggleDetect(force) {
    var panel = document.getElementById('detect-panel');
    var btn = document.getElementById('toggle-detect');
    if (!panel) return;
    var on = typeof force === 'boolean' ? force : !panel.classList.contains('is-on');
    panel.classList.toggle('is-on', on);
    if (btn) btn.setAttribute('aria-expanded', String(on));
    if (on && window.jQuery) window.jQuery(document).trigger('shown');
  }

  // Only one menu is open at a time, and a press anywhere else closes it.
  function closeMenus(except) {
    var menus = document.querySelectorAll('.menu.is-open');
    for (var i = 0; i < menus.length; i++) {
      if (menus[i] === except) continue;
      menus[i].classList.remove('is-open');
      var b = menus[i].querySelector('[aria-haspopup]');
      if (b) b.setAttribute('aria-expanded', 'false');
    }
  }

  // Help shows one group at a time, so a reader looking for the last group
  // does not scroll past the rest.
  function helpGroup(id) {
    var panels = document.querySelectorAll('.help-panel');
    for (var i = 0; i < panels.length; i++) panels[i].classList.toggle('is-on', panels[i].id === id);
    var tabs = document.querySelectorAll('.help-group-btn');
    for (var j = 0; j < tabs.length; j++) {
      tabs[j].setAttribute('aria-selected', String(tabs[j].getAttribute('aria-controls') === id));
    }
  }

  // The tour waits for any open dialog to close, so the two never stack.
  function openTourFromHelp() {
    var close = document.querySelector('.modal.show [data-bs-dismiss="modal"], .modal.show [data-dismiss="modal"]');
    if (close) close.click();
    setTimeout(function () { if (window.NcTour) window.NcTour.open(); }, 350);
  }

  // One delegated listener serves controls the server may redraw at any
  // time, such as those in Settings, so none of them can lose its handler.
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (!t || !t.closest) return;
    var sample = t.closest('.sample-pick');
    if (sample) { send('sample', sample.getAttribute('data-sample')); return; }
    var tab = t.closest('[data-view-tab]');
    if (tab) { showView(tab.getAttribute('data-view-tab')); return; }
    var mode = t.closest('[data-theme-choice]');
    if (mode) { setTheme(mode.getAttribute('data-theme-choice')); return; }
    var pal = t.closest('[data-palette]');
    if (pal) { setPalette(pal.getAttribute('data-palette')); return; }
    if (t.closest('#toggle-detect')) { toggleDetect(); return; }
    if (t.closest('#show-tour')) { openTourFromHelp(); return; }
    var opener = t.closest('[aria-haspopup="true"]');
    if (opener) {
      var menu = opener.closest('.menu');
      var open = !menu.classList.contains('is-open');
      closeMenus(menu);
      menu.classList.toggle('is-open', open);
      opener.setAttribute('aria-expanded', String(open));
      if (open) { var first = menu.querySelector('.menu-list a, .menu-list button'); if (first) first.focus(); }
      return;
    }
    // A press inside a menu closes it once the choice is made, except in
    // a menu of checkboxes, where several choices are often made in a row.
    if (!t.closest('.menu-list')) closeMenus(null);
    else if (!t.closest('.layer')) setTimeout(function () { closeMenus(null); }, 50);
  });

  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') {
      var open = document.querySelector('.menu.is-open');
      if (open) { closeMenus(null); var b = open.querySelector('[aria-haspopup]'); if (b) b.focus(); }
    }
  });

  // Stored appearance is applied as early as the page allows, so the first
  // paint already shows it rather than flashing the default.
  function boot() {
    if (saved('nonconformity-theme') === 'light') document.body.classList.add('light-mode');
    var p = saved('nonconformity-palette');
    if (p && PALETTE_CLASS[p]) document.body.classList.add(PALETTE_CLASS[p]);
    if (window.jQuery) window.jQuery(document).on('shown.bs.modal', syncSettings);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();

  (function register() {
    if (window.Shiny && window.Shiny.addCustomMessageHandler) {
      window.Shiny.addCustomMessageHandler('show-view', function (name) { showView(name); });
    } else {
      setTimeout(register, 60);
    }
  })();

  return {
    showView: showView, setTheme: setTheme, setPalette: setPalette, toggleSamples: toggleSamples,
    toggleDetect: toggleDetect, helpGroup: helpGroup, openTourFromHelp: openTourFromHelp,
    syncSettings: syncSettings
  };
})();
