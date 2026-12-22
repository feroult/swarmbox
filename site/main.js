/* swarmbox.dev — no dependencies. */
(function () {
  'use strict';
  /* First thing: .js lets the stylesheet hide what the reveal animates in. Without JS the page shows everything. */
  document.documentElement.classList.add('js');
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
  var wait = function (ms) { return new Promise(function (r) { setTimeout(r, reduce ? 0 : ms); }); };

  /* ---------- Pixel sprites, verbatim from the box (container/addons/<name>/agent/icon.svg and app/icons.js) ---------- */
  var PX = {
    claude: '<rect x="2" y="2" width="1" height="1" fill="#fbbf24" opacity=".5"/><rect x="4" y="3" width="8" height="1" fill="#e89274"/><rect x="3" y="4" width="10" height="5" fill="#d97757"/><rect x="2" y="6" width="1" height="2" fill="#d97757"/><rect x="13" y="6" width="1" height="2" fill="#d97757"/><rect x="5" y="5" width="1" height="2" fill="#1a1110"/><rect x="10" y="5" width="1" height="2" fill="#1a1110"/><rect x="4" y="9" width="8" height="1" fill="#b85c3e"/><rect x="4" y="10" width="1" height="2" fill="#d97757"/><rect x="6" y="10" width="1" height="2" fill="#d97757"/><rect x="9" y="10" width="1" height="2" fill="#d97757"/><rect x="11" y="10" width="1" height="2" fill="#d97757"/><rect x="1" y="12" width="14" height="2" fill="#5c3626"/><rect x="2" y="14" width="2" height="2" fill="#3d2217"/><rect x="12" y="14" width="2" height="2" fill="#3d2217"/>',
    codex: '<rect x="3" y="2" width="3" height="2" fill="#4ade80"/><rect x="10" y="2" width="3" height="2" fill="#4ade80"/><rect x="4" y="3" width="1" height="1" fill="#ffffff"/><rect x="5" y="3" width="1" height="1" fill="#0c1a12"/><rect x="10" y="3" width="1" height="1" fill="#ffffff"/><rect x="11" y="3" width="1" height="1" fill="#0c1a12"/><rect x="3" y="4" width="10" height="4" fill="#4ade80"/><rect x="4" y="6" width="1" height="1" fill="#166534"/><rect x="11" y="6" width="1" height="1" fill="#166534"/><rect x="5" y="7" width="6" height="1" fill="#14532d"/><rect x="4" y="8" width="8" height="3" fill="#22c55e"/><rect x="6" y="8" width="4" height="3" fill="#bbf7d0"/><rect x="3" y="10" width="2" height="2" fill="#4ade80"/><rect x="11" y="10" width="2" height="2" fill="#4ade80"/><rect x="1" y="12" width="14" height="2" fill="#1f4d3a"/><rect x="2" y="14" width="2" height="2" fill="#133326"/><rect x="12" y="14" width="2" height="2" fill="#133326"/>',
    agy: '<rect x="2" y="2" width="1" height="1" fill="#c4b5fd" opacity=".55"/><rect x="13" y="3" width="1" height="1" fill="#8ad7e6" opacity=".65"/><rect x="7" y="1" width="2" height="1" fill="#c4b5fd"/><rect x="5" y="2" width="6" height="1" fill="#a78bfa"/><rect x="4" y="3" width="8" height="2" fill="#8b5cf6"/><rect x="3" y="5" width="10" height="4" fill="#7c3aed"/><rect x="5" y="5" width="6" height="3" fill="#18122b"/><rect x="6" y="6" width="1" height="1" fill="#67e8f9"/><rect x="9" y="6" width="1" height="1" fill="#67e8f9"/><rect x="4" y="9" width="8" height="2" fill="#a78bfa"/><rect x="2" y="7" width="1" height="3" fill="#c4b5fd"/><rect x="13" y="7" width="1" height="3" fill="#c4b5fd"/><rect x="5" y="11" width="2" height="1" fill="#6d28d9"/><rect x="9" y="11" width="2" height="1" fill="#6d28d9"/><rect x="1" y="12" width="14" height="2" fill="#3b2763"/><rect x="2" y="14" width="2" height="2" fill="#261842"/><rect x="12" y="14" width="2" height="2" fill="#261842"/>',
    opencode: '<rect x="6" y="2" width="4" height="1" fill="#fde047"/><rect x="5" y="3" width="6" height="4" fill="#facc15"/><rect x="6" y="4" width="1" height="1" fill="#18181b"/><rect x="3" y="5" width="2" height="1" fill="#fb923c"/><rect x="4" y="6" width="1" height="1" fill="#f97316"/><rect x="4" y="7" width="8" height="4" fill="#eab308"/><rect x="6" y="8" width="4" height="2" fill="#fde047"/><rect x="12" y="8" width="1" height="2" fill="#facc15"/><rect x="6" y="11" width="2" height="1" fill="#f97316"/><rect x="9" y="11" width="2" height="1" fill="#f97316"/><rect x="1" y="12" width="14" height="2" fill="#6b4423"/><rect x="2" y="14" width="2" height="2" fill="#422915"/><rect x="12" y="14" width="2" height="2" fill="#422915"/>',
    copilot: '<rect x="5" y="1" width="6" height="1" fill="#bfdbfe"/><rect x="4" y="2" width="1" height="1" fill="#bfdbfe"/><rect x="5" y="2" width="6" height="1" fill="#60a5fa"/><rect x="11" y="2" width="1" height="1" fill="#bfdbfe"/><rect x="2" y="3" width="1" height="1" fill="#0b1020"/><rect x="3" y="3" width="3" height="1" fill="#fbbf24"/><rect x="6" y="3" width="1" height="1" fill="#0b1020"/><rect x="7" y="3" width="2" height="1" fill="#60a5fa"/><rect x="9" y="3" width="1" height="1" fill="#0b1020"/><rect x="10" y="3" width="3" height="1" fill="#fbbf24"/><rect x="13" y="3" width="1" height="1" fill="#0b1020"/><rect x="3" y="4" width="10" height="1" fill="#60a5fa"/><rect x="3" y="5" width="1" height="1" fill="#60a5fa"/><rect x="4" y="5" width="2" height="1" fill="#ffffff"/><rect x="6" y="5" width="4" height="1" fill="#60a5fa"/><rect x="10" y="5" width="2" height="1" fill="#ffffff"/><rect x="12" y="5" width="1" height="1" fill="#60a5fa"/><rect x="14" y="5" width="2" height="1" fill="#93c5fd"/><rect x="3" y="6" width="1" height="1" fill="#60a5fa"/><rect x="4" y="6" width="1" height="1" fill="#ffffff"/><rect x="5" y="6" width="1" height="1" fill="#0b1020"/><rect x="6" y="6" width="4" height="1" fill="#60a5fa"/><rect x="10" y="6" width="1" height="1" fill="#ffffff"/><rect x="11" y="6" width="1" height="1" fill="#0b1020"/><rect x="12" y="6" width="1" height="1" fill="#60a5fa"/><rect x="14" y="6" width="1" height="1" fill="#93c5fd"/><rect x="3" y="7" width="1" height="1" fill="#3b82f6"/><rect x="4" y="7" width="1" height="1" fill="#f472b6"/><rect x="5" y="7" width="6" height="1" fill="#3b82f6"/><rect x="11" y="7" width="1" height="1" fill="#f472b6"/><rect x="12" y="7" width="1" height="1" fill="#3b82f6"/><rect x="14" y="7" width="1" height="1" fill="#93c5fd"/><rect x="3" y="8" width="10" height="1" fill="#3b82f6"/><rect x="13" y="8" width="1" height="1" fill="#93c5fd"/><rect x="3" y="9" width="10" height="1" fill="#2563eb"/><rect x="2" y="10" width="1" height="1" fill="#2563eb"/><rect x="4" y="10" width="2" height="1" fill="#2563eb"/><rect x="7" y="10" width="2" height="1" fill="#2563eb"/><rect x="10" y="10" width="2" height="1" fill="#2563eb"/><rect x="1" y="11" width="1" height="1" fill="#2563eb"/><rect x="2" y="11" width="1" height="1" fill="#93c5fd"/><rect x="4" y="11" width="1" height="1" fill="#93c5fd"/><rect x="5" y="11" width="1" height="1" fill="#2563eb"/><rect x="7" y="11" width="1" height="1" fill="#93c5fd"/><rect x="8" y="11" width="1" height="1" fill="#2563eb"/><rect x="10" y="11" width="1" height="1" fill="#2563eb"/><rect x="11" y="11" width="1" height="1" fill="#93c5fd"/><rect x="1" y="12" width="14" height="1" fill="#1e3a8a"/><rect x="1" y="13" width="14" height="1" fill="#1e3a8a"/><rect x="2" y="14" width="2" height="1" fill="#172554"/><rect x="12" y="14" width="2" height="1" fill="#172554"/><rect x="2" y="15" width="2" height="1" fill="#172554"/><rect x="12" y="15" width="2" height="1" fill="#172554"/>',
    grok: '<rect x="5" y="1" width="6" height="1" fill="#a1a1aa"/><rect x="4" y="2" width="1" height="1" fill="#a1a1aa"/><rect x="5" y="2" width="6" height="1" fill="#e4e4e7"/><rect x="11" y="2" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="3" width="1" height="1" fill="#a1a1aa"/><rect x="4" y="3" width="8" height="1" fill="#e4e4e7"/><rect x="12" y="3" width="1" height="1" fill="#a1a1aa"/><rect x="2" y="4" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="4" width="1" height="1" fill="#e4e4e7"/><rect x="4" y="4" width="8" height="1" fill="#09090b"/><rect x="12" y="4" width="1" height="1" fill="#e4e4e7"/><rect x="13" y="4" width="1" height="1" fill="#a1a1aa"/><rect x="2" y="5" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="5" width="1" height="1" fill="#e4e4e7"/><rect x="4" y="5" width="6" height="1" fill="#09090b"/><rect x="10" y="5" width="1" height="1" fill="#fafafa"/><rect x="11" y="5" width="1" height="1" fill="#09090b"/><rect x="12" y="5" width="1" height="1" fill="#e4e4e7"/><rect x="13" y="5" width="1" height="1" fill="#a1a1aa"/><rect x="2" y="6" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="6" width="1" height="1" fill="#e4e4e7"/><rect x="4" y="6" width="5" height="1" fill="#09090b"/><rect x="9" y="6" width="1" height="1" fill="#fafafa"/><rect x="10" y="6" width="2" height="1" fill="#09090b"/><rect x="12" y="6" width="1" height="1" fill="#e4e4e7"/><rect x="13" y="6" width="1" height="1" fill="#a1a1aa"/><rect x="2" y="7" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="7" width="1" height="1" fill="#e4e4e7"/><rect x="4" y="7" width="4" height="1" fill="#09090b"/><rect x="8" y="7" width="1" height="1" fill="#fafafa"/><rect x="9" y="7" width="3" height="1" fill="#09090b"/><rect x="12" y="7" width="1" height="1" fill="#e4e4e7"/><rect x="13" y="7" width="1" height="1" fill="#a1a1aa"/><rect x="2" y="8" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="8" width="1" height="1" fill="#e4e4e7"/><rect x="4" y="8" width="3" height="1" fill="#09090b"/><rect x="7" y="8" width="1" height="1" fill="#fafafa"/><rect x="8" y="8" width="4" height="1" fill="#09090b"/><rect x="12" y="8" width="1" height="1" fill="#e4e4e7"/><rect x="13" y="8" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="9" width="1" height="1" fill="#a1a1aa"/><rect x="4" y="9" width="1" height="1" fill="#e4e4e7"/><rect x="5" y="9" width="6" height="1" fill="#09090b"/><rect x="11" y="9" width="1" height="1" fill="#e4e4e7"/><rect x="12" y="9" width="1" height="1" fill="#a1a1aa"/><rect x="4" y="10" width="1" height="1" fill="#a1a1aa"/><rect x="5" y="10" width="6" height="1" fill="#e4e4e7"/><rect x="11" y="10" width="1" height="1" fill="#a1a1aa"/><rect x="3" y="11" width="10" height="1" fill="#3f3f46"/><rect x="2" y="12" width="1" height="1" fill="#3f3f46"/><rect x="3" y="12" width="4" height="1" fill="#e4e4e7"/><rect x="7" y="12" width="2" height="1" fill="#3f3f46"/><rect x="9" y="12" width="4" height="1" fill="#e4e4e7"/><rect x="13" y="12" width="1" height="1" fill="#3f3f46"/><rect x="2" y="13" width="1" height="1" fill="#3f3f46"/><rect x="3" y="13" width="4" height="1" fill="#e4e4e7"/><rect x="7" y="13" width="2" height="1" fill="#3f3f46"/><rect x="9" y="13" width="4" height="1" fill="#e4e4e7"/><rect x="13" y="13" width="1" height="1" fill="#3f3f46"/><rect x="3" y="14" width="3" height="1" fill="#3f3f46"/><rect x="10" y="14" width="3" height="1" fill="#3f3f46"/>',
    shell: '<rect x="1" y="2" width="14" height="11" fill="#27222f"/><rect x="2" y="3" width="12" height="9" fill="#0c0b10"/><rect x="4" y="5" width="1" height="1" fill="#a78bfa"/><rect x="5" y="6" width="1" height="1" fill="#a78bfa"/><rect x="6" y="7" width="1" height="1" fill="#c4b5fd"/><rect x="5" y="8" width="1" height="1" fill="#a78bfa"/><rect x="4" y="9" width="1" height="1" fill="#a78bfa"/><rect x="8" y="9" width="4" height="1" fill="#a1a1aa"/><rect x="5" y="13" width="6" height="1" fill="#3f3a4d"/>',
    sysop: '<rect x="2" y="2" width="1" height="1" fill="#c4b5fd" opacity=".45"/><rect x="13" y="1" width="1" height="1" fill="#67e8f9" opacity=".55"/><rect x="7" y="0" width="2" height="1" fill="#67e8f9"/><rect x="7" y="1" width="1" height="2" fill="#7c3aed"/><rect x="5" y="3" width="6" height="1" fill="#c4b5fd"/><rect x="4" y="4" width="8" height="5" fill="#6d28d9"/><rect x="2" y="5" width="2" height="3" fill="#a78bfa"/><rect x="12" y="5" width="2" height="3" fill="#a78bfa"/><rect x="3" y="8" width="2" height="1" fill="#67e8f9"/><rect x="5" y="5" width="6" height="3" fill="#120e21"/><rect x="6" y="6" width="1" height="1" fill="#67e8f9"/><rect x="9" y="6" width="1" height="1" fill="#67e8f9"/><rect x="7" y="7" width="2" height="1" fill="#c4b5fd"/><rect x="4" y="9" width="8" height="3" fill="#4c1d95"/><rect x="6" y="9" width="4" height="1" fill="#a78bfa"/><rect x="6" y="10" width="1" height="1" fill="#4ade80"/><rect x="9" y="10" width="1" height="1" fill="#c4b5fd"/><rect x="1" y="12" width="14" height="2" fill="#2b1f47"/><rect x="4" y="12" width="8" height="1" fill="#5b21b6"/><rect x="2" y="14" width="2" height="2" fill="#1a132c"/><rect x="12" y="14" width="2" height="2" fill="#1a132c"/>'
  };
  $$('.px[data-px]').forEach(function (el) {
    el.innerHTML = '<svg viewBox="0 0 16 16" shape-rendering="crispEdges" aria-hidden="true">' + PX[el.dataset.px] + '</svg>';
  });

  /* ---------- Nav, section dots, reveal ---------- */
  var nav = $('#nav');
  var onScroll = function () { nav.classList.toggle('scrolled', window.scrollY > 8); };
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  var dots = $$('.dots a');
  if ('IntersectionObserver' in window) {
    var secIO = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (!e.isIntersecting) return;
        dots.forEach(function (d) { d.classList.toggle('on', d.dataset.for === e.target.id); });
      });
    }, { rootMargin: '-45% 0px -45% 0px' });
    $$('main > section').forEach(function (s) { secIO.observe(s); });

    var revIO = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add('in'); revIO.unobserve(e.target); } });
    }, { rootMargin: '0px 0px -10% 0px' });
    $$('.reveal').forEach(function (el) { revIO.observe(el); });
  } else {
    $$('.reveal').forEach(function (el) { el.classList.add('in'); });
  }

  /* Run fn while el is on screen; fn gets an `alive()` check and restarts when it comes back. */
  function whenVisible(el, fn, once) {
    var token = 0, seen = false;
    if (!('IntersectionObserver' in window)) { fn(function () { return true; }); return; }
    new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (e.isIntersecting) {
          if (once && seen) return;
          seen = true;
          var my = ++token;
          fn(function () { return my === token; });
        } else if (!once) { token++; }
      });
    }, { threshold: 0.25 }).observe(el);
  }

  /* ---------- Install: agent switcher (pressed buttons) + copy ---------- */
  var agentNames = $$('[data-agent-name]');
  $$('.install-tabs button').forEach(function (b) {
    b.addEventListener('click', function () {
      $$('.install-tabs button').forEach(function (o) { o.setAttribute('aria-pressed', o === b ? 'true' : 'false'); });
      agentNames.forEach(function (n) { n.textContent = b.dataset.agent; });
    });
  });
  $$('[data-copy]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var text = btn.parentNode.querySelector('code').textContent.replace(/^\$\s*/, '').trim();
      var done = function () { btn.classList.add('done'); setTimeout(function () { btn.classList.remove('done'); }, 1400); };
      /* The Clipboard API is refused in sandboxed frames (the Studio file viewer); fall back to a selection copy. */
      var legacy = function () {
        var ta = document.createElement('textarea'); ta.value = text; ta.style.position = 'fixed'; ta.style.opacity = '0';
        document.body.appendChild(ta); ta.select();
        var ok = false; try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
        ta.remove();
        if (ok) done();
      };
      if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(text).then(done, legacy);
      else legacy();
    });
  });

  /* ---------- Sysop Purple Light Flow (bbs-afterglow) ---------- */
  function streamGlow(el, text, opts, alive) {
    opts = opts || {};
    if (reduce) { el.textContent = text; return Promise.resolve(true); }
    return new Promise(function (resolve) {
      el.innerHTML = '';
      var cur = opts.cursor ? document.createElement('span') : null;
      if (cur) { cur.className = 'stream-cur'; el.appendChild(cur); }
      var i = 0, step = opts.step || 2, delay = opts.delay || 24, cls = opts.cls || 'bbs-glow';
      function tick() {
        if (alive && !alive()) return resolve(false);
        if (i >= text.length) {
          if (cur) setTimeout(function () { if (cur.parentNode) cur.remove(); }, 420);
          return resolve(true);
        }
        var span = document.createElement('span');
        span.className = cls;
        span.textContent = text.slice(i, i + step);
        i += step;
        if (cur) el.insertBefore(span, cur); else el.appendChild(span);
        setTimeout(tick, delay);
      }
      tick();
    });
  }

  /* Hero H1 purple light flow entrance */
  var h1flow = $('#h1flow'), h1cur = $('#h1cur');
  if (h1flow && !reduce) {
    var h1Text = h1flow.textContent;
    if (h1cur) h1cur.classList.remove('done');
    streamGlow(h1flow, h1Text, { step: 1, delay: 32, cls: 'bbs-glow-h1', cursor: false }).then(function () {
      if (h1cur) setTimeout(function () { h1cur.classList.add('done'); }, 800);
    });
  }

  /* Hero inline Sysop whisper loop */
  var siWrap = $('#sysop-inline'), siLine = $('#siline'), siStatus = $('#sistatus'), siDot = $('#sidot');
  var WHISPERS = [
    { status: 'watching 4 agents…', text: 'Auth Retry Fix passed all 24 tests — waiting on your ok to push.' },
    { status: 'checking worktrees…', text: 'Rate Limits hit a conflict in wt-91c0 — want me to have the agent resolve it?' },
    { status: 'all quiet', text: 'Checkout UI finished building — preview is ready whenever you want a look.' }
  ];
  if (siWrap && siLine) {
    whenVisible(siWrap, async function (alive) {
      var idx = 0;
      while (alive()) {
        var item = WHISPERS[idx % WHISPERS.length];
        siDot.classList.remove('idle');
        siStatus.className = 'si-status shimmer-text';
        siStatus.textContent = item.status;
        var ok = await streamGlow(siLine, item.text, { step: 2, delay: 24, cursor: true }, alive);
        if (!ok) return;
        siDot.classList.add('idle');
        siStatus.className = 'si-status';
        siStatus.textContent = 'ready';
        if (reduce) return;
        await wait(3400);
        idx++;
      }
    });
  }

  /* ---------- Terminal typing ---------- */
  var esc = function (s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); };
  /* A line is [html, typed?]. Typed lines appear char by char (markup-free text with a prompt prefix). */
  async function play(el, lines, alive, opts) {
    opts = opts || {};
    el.innerHTML = '';
    for (var i = 0; i < lines.length; i++) {
      if (!alive()) return false;
      var L = lines[i];
      if (L.type) {
        var row = document.createElement('div');
        row.innerHTML = L.pre + '<span class="t"></span><i class="caret"></i>';
        el.appendChild(row);
        var t = row.querySelector('.t');
        await wait(L.before || 350);
        for (var c = 0; c <= L.type.length; c++) {
          if (!alive()) return false;
          t.textContent = L.type.slice(0, c);
          if (!reduce) await wait(18 + Math.random() * 40);
        }
        await wait(260);
        row.querySelector('.caret').remove();
      } else {
        await wait(L.delay || 120);
        var r = document.createElement('div');
        r.innerHTML = L.html || '&nbsp;';
        el.appendChild(r);
      }
      if (opts.onLine) opts.onLine(i);
    }
    return true;
  }

  var P = '<span class="c-acc">❯</span> ';
  var boxLines = [
    { pre: P, type: 'curl -fsSL swarmbox.dev/install.sh | sh -s -- --default claude', before: 500 },
    { html: '<span class="c-green">✓</span> installed <span class="c-acc">swarmbox</span>', delay: 500 },
    { html: '' },
    { pre: P, type: 'swarmbox', before: 400 },
    { html: '<span class="c-green">✓</span> your box is ready', delay: 900 },
    { html: '' },
    { pre: '<span class="c-pink">~/shop-api</span> <span class="c-acc">❯</span> ', type: 'claude', before: 500 },
    { html: '<span class="c-acc c-b">Claude Code</span> <span class="c-dim">· ready to work</span>', delay: 500 }
  ];
  var term = $('#term');
  if (term) whenVisible(term, async function (alive) {
    await play(term, boxLines, alive);
    if (alive()) term.insertAdjacentHTML('beforeend', '<div>' + P + '<i class="caret"></i></div>');
  }, true);

  /* ---------- Studio mock: scale to fit, then loop the story ---------- */
  var stage = $('#stage'), mock = $('#mock');
  function fit() {
    if (!stage) return;
    var w = stage.clientWidth;
    var compact = w < 760;
    mock.classList.toggle('compact', compact);
    var design = compact ? 760 : 1180;
    var s = Math.min(1, w / design);
    if (!compact) s = Math.min(s, Math.max(0.56, (window.innerHeight - 440) / 680)); // keep the section one screen tall
    stage.style.setProperty('--s', s.toFixed(4));
  }
  window.addEventListener('resize', fit);
  if (stage && 'ResizeObserver' in window) new ResizeObserver(fit).observe(stage);
  fit();

  var mkLines = [
    { pre: P, type: 'fix the retry timeout failure in tests/test_orders.py', before: 300 },
    { html: '' },
    { html: '<span class="c-acc">●</span> <span class="c-b">Read</span><span class="c-dim">(tests/test_orders.py, src/shop/retry.py)</span>', delay: 700 },
    { html: '<span class="c-dim">  └ Found backoff cap set to 0.05s instead of 0.50s</span>', delay: 300 },
    { html: '' },
    { html: '<span class="c-acc">●</span> <span class="c-b">Update</span><span class="c-dim">(src/shop/retry.py)</span>', delay: 700 },
    { html: '<span class="c-red">  -    return min(base * (2 ** attempt), 0.05)</span>', delay: 200 },
    { html: '<span class="c-green">  +    return min(base * (2 ** attempt), 0.50)</span>', delay: 200 },
    { html: '' },
    { html: '<span class="c-acc">●</span> <span class="c-b">Bash</span><span class="c-dim">(pytest -q)</span>', delay: 600 },
    { html: '<span class="c-dim">  └ </span><span class="c-green">24 passed</span><span class="c-dim"> in 1.42s</span>', delay: 900 },
    { html: '' },
    { html: 'Fixed the retry backoff cap in <span class="c-acc">src/shop/retry.py</span>. All 24 tests pass.', delay: 600 }
  ];
  var mkterm = $('#mkterm'), steps = $$('#mksteps li'), card = $('#mkcard'), mkstate = $('#mkstate'), mkreply = $('#mkreply');
  var stepAt = { 0: 0, 2: 1, 3: 2, 10: 3 }; // line index -> sysop step that completes there
  function resetMock() {
    steps.forEach(function (s) { s.className = ''; });
    steps[0].className = 'run';
    if (mkreply) mkreply.innerHTML = '';
    card.classList.remove('show');
    mkstate.textContent = 'working'; mkstate.className = 'mk-state shimmer-text';
  }
  if (mock) whenVisible(mock, async function (alive) {
    while (alive()) {
      resetMock();
      var ok = await play(mkterm, mkLines, alive, {
        onLine: function (i) {
          if (!(i in stepAt)) return;
          var k = stepAt[i];
          steps[k].className = 'ok';
          if (steps[k + 1]) steps[k + 1].className = 'run';
        }
      });
      if (!ok) return;
      if (mkreply) {
        var ok2 = await streamGlow(mkreply, 'All 24 tests in Auth Retry Fix are green. Ready to push to origin/main?', { step: 2, delay: 22, cursor: true }, alive);
        if (!ok2) return;
      }
      await wait(450);
      card.classList.add('show');
      mkstate.textContent = 'allow?'; mkstate.className = 'mk-state ask';
      await wait(6000);
      if (reduce) return;
    }
  });

  /* ---------- Sysop phone ---------- */
  var ph = {
    voice: $('#phvoice'), bubble: $('#phbubble'), text: $('#phtext'), meta: $('#phmeta'),
    steps: $('#phsteps'), card: $('#phcard'), ring: $('#phring'), state: $('#phstate'), done: $('#phdone')
  };
  var phRun = 0;
  function setState(word, cls) { ph.state.textContent = word; ph.state.className = cls || ''; }
  async function phonePlay() {
    var my = ++phRun, alive = function () { return my === phRun; };
    ph.voice.classList.remove('gone');
    [ph.bubble, ph.meta, ph.steps, ph.card].forEach(function (e) { e.classList.remove('show'); });
    ph.card.classList.remove('allowed', 'cancelled');
    ph.ring.classList.remove('run');
    ph.text.textContent = '';
    setState('listening');
    await wait(1600); if (!alive()) return;
    ph.bubble.classList.add('show');
    var words = 'Fix the failing retry test and push to main'.split(' ');
    for (var i = 1; i <= words.length; i++) {
      ph.text.textContent = words.slice(0, i).join(' ') + (i < words.length ? '…' : '');
      await wait(150); if (!alive()) return;
    }
    ph.voice.classList.add('gone');
    ph.meta.classList.add('show');
    setState('working', 'shimmer-text');
    await wait(1100); if (!alive()) return;
    ph.steps.classList.add('show');
    var phReply = ph.steps.querySelector('p');
    if (phReply && !reduce) {
      var ok = await streamGlow(phReply, 'Fixed the backoff cap in retry.py. All 24 tests in Auth Retry Fix are green.', { step: 2, delay: 22, cursor: true }, alive);
      if (!ok) return;
    }
    await wait(550); if (!alive()) return;
    ph.card.classList.add('show');
    setState('confirm', 'ask');
    void ph.ring.offsetWidth; ph.ring.classList.add('run');
  }
  function decide(allowed) {
    if (!ph.card.classList.contains('show') || ph.card.classList.contains('allowed') || ph.card.classList.contains('cancelled')) return;
    phRun++;
    ph.card.classList.add(allowed ? 'allowed' : 'cancelled');
    ph.done.querySelector('span').innerHTML = allowed ? 'Pushed to <b>origin/main</b>' : 'Cancelled · nothing was pushed';
    setState(allowed ? 'done' : 'idle', allowed ? 'ok' : '');
  }
  if (ph.card) {
    $('#phallow').addEventListener('click', function () { decide(true); });
    $('#phcancel').addEventListener('click', function () { decide(false); });
    $('#phreplay').addEventListener('click', phonePlay);
    whenVisible($('#phone'), phonePlay, true);
  }

  /* ---------- Hero: a swarm of pixels assembles the SwarmBox cockpit ---------- */
  var canvas = $('#swarm');
  if (canvas && canvas.getContext) {
    var ctx = canvas.getContext('2d');
    /* The favicon 3D Cockpit Box on an exact 64x64 pixel grid (STEP = 0.5 on 32x32) with 0 asymmetric pixels. */
    var inRRect = function (x, y, x0, y0, x1, y1, r) {
      if (x < x0 || x > x1 || y < y0 || y > y1) return false;
      var cx = x < x0 + r ? x0 + r : (x > x1 - r ? x1 - r : x);
      var cy = y < y0 + r ? y0 + r : (y > y1 - r ? y1 - r : y);
      var dx = x - cx, dy = y - cy;
      return dx * dx + dy * dy <= r * r + 0.15;
    };
    /* 4 identical 6x14 round-capped pills with exact 4-cell gaps and 3-cell side margins inside the 42-col visor (i = 11..52). */
    var PILLS = [
      [14, '#f4a27f', 1],
      [24, '#67e8f9', 2],
      [34, '#6ee7b7', 3],
      [44, '#fbbf24', 4]
    ];
    var STEP = 0.5, targets = [];
    for (var j = 7; j <= 56; j++) {
      for (var i = 5; i <= 58; i++) {
        var inBase = inRRect(i, j, 5, 15, 58, 56, 12);
        var inFront = inRRect(i, j, 5, 7, 58, 50, 12);
        if (!inBase && !inFront) continue;
        var col = inFront ? '#7c3aed' : '#3b1775', agent = 0;
        /* Crisp 65%-opacity #ddd6fe top crescent highlight blended over #7c3aed (#ba9ff9) */
        if (inFront && j <= 15 && !inRRect(i, j, 5, 10, 58, 53, 12)) col = '#ba9ff9';
        /* Deep recessed visor matching #11111b */
        if (inFront && inRRect(i, j, 11, 14, 52, 43, 7)) col = '#0c0c15';
        for (var k = 0; k < PILLS.length; k++) {
          var px0 = PILLS[k][0];
          if (inRRect(i, j, px0, 22, px0 + 5, 35, 2.5)) {
            col = PILLS[k][1]; agent = PILLS[k][2];
          }
        }
        targets.push({ x: (i + 0.5) * STEP, y: (j + 0.5) * STEP, c: col, a: agent });
      }
    }
    var W = 0, H = 0, unit = 1, ox = 0, oy = 0, dpr = 1, size = 4;
    var parts = targets.map(function (t) {
      return { tx: t.x, ty: t.y, c: t.c, a: t.a, x: 0, y: 0, vx: 0, vy: 0, d: Math.random(), ph: Math.random() * 6.283 };
    });
    /* Size from the canvas's own box. The page can still be settling (fonts, the grid, a viewer iframe growing)
       when this first runs, so a ResizeObserver and a per-frame check keep the buffer square with what is shown. */
    var resize = function () {
      var r = canvas.getBoundingClientRect();
      if (r.width < 2 || r.height < 2) return;
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      W = r.width; H = r.height;
      canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr);
      unit = Math.min(W, H) * 0.86 / 28;      // the cube spans ~28 units
      ox = (W - 32 * unit) / 2; oy = (H - 32 * unit) / 2;
      size = Math.max(2, STEP * unit * 0.78);
    };
    resize();
    window.addEventListener('resize', resize);
    window.addEventListener('load', resize);
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(resize);
    if ('ResizeObserver' in window) new ResizeObserver(resize).observe(canvas);
    /* Start scattered: a loose swarm around the canvas. */
    if (!W) { W = H = 400; }
    parts.forEach(function (p) {
      var ang = Math.random() * Math.PI * 2, rad = (0.55 + Math.random() * 0.7) * Math.max(W, H) * 0.6;
      p.x = W / 2 + Math.cos(ang) * rad; p.y = H / 2 + Math.sin(ang) * rad;
    });
    var mouse = { x: -1e4, y: -1e4 };
    var art = canvas.parentNode;
    art.addEventListener('pointermove', function (e) { var r = canvas.getBoundingClientRect(); mouse.x = e.clientX - r.left; mouse.y = e.clientY - r.top; });
    art.addEventListener('pointerleave', function () { mouse.x = mouse.y = -1e4; });
    var t0 = performance.now(), visible = true;
    if ('IntersectionObserver' in window) new IntersectionObserver(function (es) { visible = es[0].isIntersecting; if (visible) requestAnimationFrame(frame); }).observe(canvas);

    var frame = function (now) {
      if (!visible) return;
      if (Math.abs(canvas.clientWidth - W) > 1 || Math.abs(canvas.clientHeight - H) > 1) resize();
      var t = (now - t0) / 1000;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, W, H);
      var bob = Math.sin(t * 1.1) * unit * 0.28;
      for (var i = 0; i < parts.length; i++) {
        var p = parts[i];
        var start = p.d * 1.1 + (p.a ? 1.2 : 0);           // agents fly in last
        var tx = ox + p.tx * unit, ty = oy + p.ty * unit + bob;
        if (p.a) ty += Math.sin(t * 2.2 + p.a * 1.3) * unit * 0.35 * Math.min(1, Math.max(0, t - 3));
        if (t > start) {
          var kx = tx - p.x, ky = ty - p.y;
          p.vx = (p.vx + kx * 0.045) * 0.82; p.vy = (p.vy + ky * 0.045) * 0.82;
        } else {
          p.vx += Math.cos(p.ph + t * 2) * 0.12; p.vy += Math.sin(p.ph + t * 2) * 0.12;
          p.vx *= 0.96; p.vy *= 0.96;
        }
        var mx = p.x - mouse.x, my = p.y - mouse.y, md = mx * mx + my * my, R = unit * 5;
        if (md < R * R && md > 0.01) { var f = (1 - Math.sqrt(md) / R) * 2.6; var dd = Math.sqrt(md); p.vx += mx / dd * f; p.vy += my / dd * f; }
        p.x += p.vx; p.y += p.vy;
        ctx.fillStyle = p.c;
        ctx.globalAlpha = t > start ? 1 : 0.55;
        ctx.fillRect(p.x - size / 2, p.y - size / 2, size, size);
      }
      ctx.globalAlpha = 1;
      if (!reduce) requestAnimationFrame(frame);
    };
    if (reduce) { parts.forEach(function (p) { p.x = ox + p.tx * unit; p.y = oy + p.ty * unit; p.d = -10; }); t0 = performance.now() - 10000; }
    requestAnimationFrame(frame);
  }

  /* ---------- Tour video player + interactive chapter jump bar ---------- */
  var tourVideo = $('#tour-video');
  var tourFrame = $('#tour-frame');
  var tourPlay = $('#tour-play');
  var heroWatch = $('#hero-watch');
  var chapBtns = $$('.tour-chapters button');

  if (tourVideo && tourFrame) {
    var startTour = function (seekSec) {
      tourVideo.controls = true;
      tourFrame.classList.add('playing');
      var doPlay = function () {
        if (typeof seekSec === 'number') {
          try { tourVideo.currentTime = seekSec; } catch (e) {}
        }
        var p = tourVideo.play();
        if (p && p.catch) p.catch(function () {});
      };
      if (typeof seekSec === 'number' && tourVideo.readyState < 1) {
        tourVideo.addEventListener('loadedmetadata', function once() {
          tourVideo.removeEventListener('loadedmetadata', once);
          doPlay();
        });
        tourVideo.load();
      } else {
        doPlay();
      }
    };

    if (tourPlay) tourPlay.addEventListener('click', function () { startTour(); });
    tourVideo.addEventListener('play', function () { tourFrame.classList.add('playing'); });
    tourVideo.addEventListener('ended', function () {
      tourFrame.classList.remove('playing');
      chapBtns.forEach(function (b) { b.classList.remove('on'); });
    });

    tourVideo.addEventListener('timeupdate', function () {
      var t = tourVideo.currentTime;
      chapBtns.forEach(function (b) {
        var s = parseFloat(b.dataset.seek), e = parseFloat(b.dataset.end);
        b.classList.toggle('on', t >= s && t < e);
      });
    });

    chapBtns.forEach(function (b) {
      b.addEventListener('click', function () { startTour(parseFloat(b.dataset.seek)); });
    });

    if (heroWatch) {
      heroWatch.addEventListener('click', function (ev) {
        ev.preventDefault();
        var sec = $('#tour');
        if (sec) sec.scrollIntoView({ behavior: reduce ? 'auto' : 'smooth', block: 'start' });
        setTimeout(function () { startTour(); }, 420);
      });
    }
  }
})();
