/* PB Studios site behaviour. Everything works without this file; it only adds polish. */
(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const SRB = document.documentElement.lang === 'sr';

  /* ---- mobile menu ---- */
  const toggle = $('.navtoggle');
  const nav = $('#mainnav');
  if (toggle && nav) {
    toggle.addEventListener('click', () => {
      const open = nav.classList.toggle('is-open');
      toggle.setAttribute('aria-expanded', String(open));
    });
  }

  /* ---- home hero carousel ---- */
  const hero = $('[data-carousel]');
  if (hero) {
    const slides = $$('[data-slide]', hero);
    const items = $$('.hero-item', hero);
    const dots = $$('.hero-dots button', hero);
    const MS = 7000;
    hero.style.setProperty('--slide-ms', MS + 'ms');
    let cur = 0;
    let timer = null;
    const show = (i) => {
      cur = (i + slides.length) % slides.length;
      slides.forEach((s, k) => {
        const on = k === cur;
        s.classList.toggle('is-active', on);
        s.setAttribute('aria-hidden', String(!on));
        $$('a', s).forEach((a) => (on ? a.removeAttribute('tabindex') : a.setAttribute('tabindex', '-1')));
      });
      items.forEach((b, k) => {
        b.classList.toggle('is-active', k === cur);
        b.setAttribute('aria-selected', String(k === cur));
        const bar = $('.hero-progress', b);
        if (bar) { bar.style.animation = 'none'; void bar.offsetWidth; bar.style.animation = ''; }
      });
      dots.forEach((d, k) => d.setAttribute('aria-current', String(k === cur)));
    };
    const start = () => {
      if (reduceMotion || slides.length < 2) return;
      clearInterval(timer);
      timer = setInterval(() => { if (!hero.classList.contains('is-paused')) show(cur + 1); }, MS);
    };
    $$('[data-goto]', hero).forEach((b) => b.addEventListener('click', () => { show(+b.dataset.goto); start(); }));
    hero.addEventListener('mouseenter', () => hero.classList.add('is-paused'));
    hero.addEventListener('mouseleave', () => hero.classList.remove('is-paused'));
    hero.addEventListener('focusin', () => hero.classList.add('is-paused'));
    hero.addEventListener('focusout', () => hero.classList.remove('is-paused'));
    start();
  }

  /* ---- game page gallery ---- */
  const gal = $('[data-gallery]');
  if (gal) {
    const img = $('[data-gallery-img]', gal);
    const thumbs = $$('[data-gallery-thumb]', gal);
    let cur = 0;
    const show = (i) => {
      cur = (i + thumbs.length) % thumbs.length;
      const t = thumbs[cur];
      img.src = t.dataset.full;
      img.alt = t.dataset.alt;
      img.width = +t.dataset.w;
      img.height = +t.dataset.h;
      thumbs.forEach((b, k) => b.setAttribute('aria-current', String(k === cur)));
      t.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: reduceMotion ? 'auto' : 'smooth' });
    };
    thumbs.forEach((b, k) => b.addEventListener('click', () => show(k)));
    $('[data-gallery-prev]', gal).addEventListener('click', () => show(cur - 1));
    $('[data-gallery-next]', gal).addEventListener('click', () => show(cur + 1));
    gal.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowLeft') show(cur - 1);
      if (e.key === 'ArrowRight') show(cur + 1);
    });
    // Preload the full-size screenshots once the page is idle.
    (window.requestIdleCallback || setTimeout)(() => thumbs.forEach((t) => { new Image().src = t.dataset.full; }));
  }

  /* ---- section tabs highlight ---- */
  const tabLinks = $$('.game-tabs a');
  if (tabLinks.length && 'IntersectionObserver' in window) {
    const map = new Map(tabLinks.map((a) => [a.getAttribute('href').slice(1), a]));
    const io = new IntersectionObserver((entries) => {
      entries.forEach((en) => {
        if (en.isIntersecting) {
          tabLinks.forEach((a) => a.classList.remove('is-active'));
          const a = map.get(en.target.id);
          if (a) a.classList.add('is-active');
        }
      });
    }, { rootMargin: '-40% 0px -55% 0px' });
    map.forEach((_, id) => { const el = document.getElementById(id); if (el) io.observe(el); });
  }

  /* ---- requirements tabs ---- */
  $$('[data-tabs]').forEach((box) => {
    const tabs = $$('[role="tab"]', box);
    const select = (t) => {
      tabs.forEach((x) => {
        const on = x === t;
        x.setAttribute('aria-selected', String(on));
        x.tabIndex = on ? 0 : -1;
        document.getElementById(x.getAttribute('aria-controls')).hidden = !on;
      });
    };
    tabs.forEach((t, i) => {
      t.tabIndex = i === 0 ? 0 : -1;
      t.addEventListener('click', () => select(t));
      t.addEventListener('keydown', (e) => {
        const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
        if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; select(n); n.focus(); }
      });
    });
    // Open the visitor's own OS first.
    const mine = detectOS();
    const t = mine && tabs.find((x) => x.dataset.osTab === mine);
    if (t) select(t);
  });

  /* ---- downloads ---- */
  function detectOS() {
    const ua = navigator.userAgent || '';
    const plat = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || '';
    if (/Android|iPhone|iPad|iPod/i.test(ua)) return null;
    if (/Win/i.test(plat) || /Windows/i.test(ua)) return 'windows';
    if (/Mac/i.test(plat) || /Mac OS X/i.test(ua)) return 'macos';
    if (/Linux|X11|CrOS/i.test(plat + ' ' + ua)) return 'linux';
    return null;
  }
  const OS = { windows: 'Windows', macos: 'macOS', linux: 'Linux' };
  const fmtSize = (b) => (b > 1e9 ? (b / 1e9).toFixed(1) + ' GB' : Math.round(b / 1e6) + ' MB');
  const isMobile = /Android|iPhone|iPad|iPod/i.test(navigator.userAgent || '');

  $$('[data-download]').forEach(async (box) => {
    const repo = box.dataset.repo;
    const assets = JSON.parse(box.dataset.assets || '{}');
    const primary = $('[data-dl-primary]', box);
    const note = $('[data-dl-note]', box);
    const list = $('[data-dl-list]', box);
    const mine = detectOS();

    const enable = (urls, sizes, version) => {
      const os = mine && urls[mine] ? mine : null;
      primary.classList.remove('is-disabled');
      primary.removeAttribute('aria-disabled');
      primary.href = urls[os || 'windows'] || Object.values(urls)[0];
      primary.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="M12 3v12m0 0 5-5m-5 5-5-5M4 19h16"/></svg><span></span>';
      primary.querySelector('span').textContent = os ? (SRB ? `Preuzmi za ${OS[os]}` : `Download for ${OS[os]}`) : (SRB ? 'Preuzmi besplatno' : 'Download free');
      list.hidden = false;
      $$('.dl-os', list).forEach((a) => {
        const k = a.dataset.os;
        if (!urls[k]) { a.remove(); return; }
        a.href = urls[k];
        a.classList.toggle('is-mine', k === os);
        const small = $('[data-size]', a);
        if (small && sizes[k]) small.textContent = `.zip · ${fmtSize(sizes[k])}`;
      });
      if (isMobile) note.textContent = SRB ? `${box.dataset.title} je igra za računar. Otvori ovu stranicu na Windowsu, macOS-u ili Linuxu da bi igrao.` : `${box.dataset.title} is a computer game. Open this page on Windows, macOS or Linux to play.`;
      else note.textContent = version ? (SRB ? `Verzija ${version} · besplatno preuzimanje` : `Version ${version} · free download`) : (SRB ? 'Besplatno preuzimanje' : 'Free download');
      if (version) { const v = $('[data-version]'); if (v) v.textContent = version; }
    };

    const direct = Object.fromEntries(Object.entries(assets).map(([k, f]) => [k, `https://github.com/${repo}/releases/latest/download/${f}`]));
    if (box.dataset.status === 'released') enable(direct, {}, '');

    // Ask GitHub whether a release exists. This turns the buttons on automatically on release day.
    if (!repo) return;
    const KEY = 'pb-rel:' + repo;
    let rel = null;
    try {
      const cached = JSON.parse(sessionStorage.getItem(KEY) || 'null');
      if (cached && Date.now() - cached.t < 10 * 60 * 1000) rel = cached.rel;
    } catch (e) { /* ignore */ }
    if (!rel) {
      try {
        const r = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers: { Accept: 'application/vnd.github+json' } });
        const raw = r.ok ? await r.json() : null;
        // Keep only what we need. `url` is the real file link (browser_download_url);
        // GitHub's own `url` field is an API address that shows JSON instead of downloading.
        rel = raw ? { tag_name: raw.tag_name, published_at: raw.published_at, assets: (raw.assets || []).map((a) => ({ name: a.name, size: a.size, url: a.browser_download_url })) } : { none: true };
        try { sessionStorage.setItem(KEY, JSON.stringify({ t: Date.now(), rel })); } catch (e) { /* ignore */ }
      } catch (e) { return; }
    }
    if (!rel || rel.none || !rel.assets) return;
    const urls = {}, sizes = {};
    Object.entries(assets).forEach(([k, f]) => {
      const a = rel.assets.find((x) => x.name === f);
      if (a && a.url) { urls[k] = a.url; sizes[k] = a.size; }
    });
    if (Object.keys(urls).length) {
      enable(urls, sizes, (rel.tag_name || '').replace(/^v/, ''));
      const d = $('[data-release-date]');
      if (d && rel.published_at && /announced/i.test(d.textContent)) d.textContent = new Date(rel.published_at).toLocaleDateString(SRB ? 'sr-Latn-RS' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric' });
    }
  });

  /* ---- share ---- */
  $$('[data-share]').forEach((b) => b.addEventListener('click', async () => {
    const data = { title: b.dataset.shareTitle, url: location.href.split('#')[0] };
    try {
      if (navigator.share) await navigator.share(data);
      else { await navigator.clipboard.writeText(data.url); const s = $('span', b); const old = s.textContent; s.textContent = SRB ? 'Link je kopiran' : 'Link copied'; setTimeout(() => (s.textContent = old), 1800); }
    } catch (e) { /* cancelled */ }
  }));

  /* ---- browse / search ---- */
  const browse = $('[data-browse]');
  if (browse) {
    const q = $('[data-browse-q]', browse);
    const chips = $$('[data-chip]', browse);
    const cards = $$('[data-browse-list] > *', browse);
    const empty = $('[data-browse-empty]', browse);
    let chip = '';
    const apply = () => {
      const term = q.value.trim().toLowerCase();
      let shown = 0;
      cards.forEach((c) => {
        const ok = (!term || (c.dataset.search || '').includes(term)) && (!chip || (c.dataset.tags || '').includes(chip));
        c.hidden = !ok;
        if (ok) shown++;
      });
      empty.hidden = shown > 0;
    };
    chips.forEach((c) => c.addEventListener('click', () => {
      chip = c.dataset.chip;
      chips.forEach((x) => x.setAttribute('aria-pressed', String(x === c)));
      apply();
    }));
    q.addEventListener('input', apply);
    const initial = new URLSearchParams(location.search).get('q');
    if (initial) { q.value = initial; const hq = $('.topbar .search input'); if (hq) hq.value = initial; }
    apply();
  }
})();
