/* PB Studios site behaviour. Everything works without this file; it only adds polish. */
(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const SRB = document.documentElement.lang === 'sr';

  /* ---- header account button: "Sign in", or your username once signed in (set by account.js) ---- */
  const acct = $('[data-acct]');
  if (acct) {
    let who = null;
    try { who = JSON.parse(localStorage.getItem('pb.account') || 'null'); } catch (e) { /* ignore */ }
    if (who && who.name) {
      acct.href = (SRB ? '/sr' : '') + '/account/';
      $('[data-acct-name]', acct).textContent = who.name;
      acct.title = who.name;
      acct.classList.add('is-in');
      // Already in your library: the page offers to install the game, not to buy it again.
      $$('[data-buy-box]').forEach((box) => {
        if (!(who.owned || []).includes(box.dataset.buyBox)) return;
        $$('[data-unowned]', box).forEach((x) => { x.hidden = true; });
        $$('[data-owned]', box).forEach((x) => { x.hidden = false; });
      });
    }
  }

  /* ---- mobile menu ---- */
  const toggle = $('.navtoggle');
  const nav = $('#mainnav');
  if (toggle && nav) {
    toggle.addEventListener('click', () => {
      const open = nav.classList.toggle('is-open');
      toggle.setAttribute('aria-expanded', String(open));
    });
  }

  /* ---- the show: games take turns on the home page and behind the sign-in pages ---- */
  $$('[data-show]').forEach((box) => {
    const slides = $$('[data-slide]', box);
    const dots = $$('[data-goto]', box);
    let cur = Math.max(0, slides.findIndex((s) => s.classList.contains('is-active')));
    let timer = null;
    const show = (i) => {
      cur = (i + slides.length) % slides.length;
      slides.forEach((s, k) => { s.classList.toggle('is-active', k === cur); s.inert = k !== cur; });
      dots.forEach((d, k) => d.setAttribute('aria-current', String(k === cur)));
    };
    const start = () => {
      clearInterval(timer);
      if (reduceMotion || slides.length < 2) return;
      timer = setInterval(() => {
        // Wait while someone reads or is about to press a button, or looks at another tab.
        if (document.hidden || $('[data-show-copy]:hover, [data-show-copy] :focus-visible', box)) return;
        show(cur + 1);
      }, 7000);
    };
    dots.forEach((d, k) => d.addEventListener('click', () => { show(k); start(); }));
    show(cur);
    start();
  });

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

  // One request lists every release of a repo (game versions vX.Y.Z and app versions app-vX.Y.Z).
  const releasesOf = async (repo) => {
    const KEY = 'pb-rels:' + repo;
    try {
      const cached = JSON.parse(sessionStorage.getItem(KEY) || 'null');
      if (cached && Date.now() - cached.t < 10 * 60 * 1000) return cached.list;
    } catch (e) { /* ignore */ }
    const r = await fetch(`https://api.github.com/repos/${repo}/releases?per_page=100`, { headers: { Accept: 'application/vnd.github+json' } });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    const list = (await r.json()).filter((x) => !x.draft && !x.prerelease).map((x) => ({
      tag: x.tag_name, date: (x.published_at || '').slice(0, 10),
      assets: (x.assets || []).map((a) => ({ name: a.name, size: a.size, url: a.browser_download_url })),
    }));
    try { sessionStorage.setItem(KEY, JSON.stringify({ t: Date.now(), list })); } catch (e) { /* ignore */ }
    return list;
  };
  const cmpVer = (a, b) => { const x = a.split('.').map(Number), y = b.split('.').map(Number); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
  const gameVersionsFrom = (list, assets, prefix) => list.filter((r) => r.tag.startsWith(prefix) && /^\d+\.\d+\.\d+$/.test(r.tag.slice(prefix.length))).map((r) => {
    const files = {};
    Object.entries(assets).forEach(([os, f]) => { const a = r.assets.find((x) => x.name === f); if (a) files[os] = { url: a.url, size: a.size }; });
    return { version: r.tag.slice(prefix.length), date: r.date, files };
  }).filter((v) => Object.keys(v.files).length).sort((a, b) => cmpVer(b.version, a.version));
  const fmtDay = (d) => new Date(d + 'T12:00:00Z').toLocaleDateString(SRB ? 'sr-Latn-RS' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' });
  const esc = (t) => String(t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  $$('[data-download]').forEach(async (box) => {
    const repo = box.dataset.repo;
    const assets = JSON.parse(box.dataset.assets || '{}');
    const primary = $('[data-dl-primary]', box);
    const note = $('[data-dl-note]', box);
    const list = $('[data-dl-list]', box);
    const verWrap = $('[data-dl-ver-wrap]', box);
    const verSel = $('[data-dl-ver]', box);
    const mine = detectOS();
    let versions = [];
    try { versions = JSON.parse(($('[data-versions]', box) || {}).textContent || '[]'); } catch (e) { /* ignore */ }

    // Show one version's files in the box. The first version in the list is the newest.
    const show = (v) => {
      if (!v) return;
      const urls = {}, sizes = {};
      Object.entries(v.files).forEach(([k, f]) => { urls[k] = f.url; sizes[k] = f.size; });
      const os = mine && urls[mine] ? mine : null;
      const latest = v === versions[0];
      primary.classList.remove('is-disabled');
      primary.removeAttribute('aria-disabled');
      primary.href = urls[os || 'windows'] || Object.values(urls)[0];
      primary.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="M12 3v12m0 0 5-5m-5 5-5-5M4 19h16"/></svg><span></span>';
      primary.querySelector('span').textContent = os ? (SRB ? `Preuzmi za ${OS[os]}` : `Download for ${OS[os]}`) : (SRB ? 'Preuzmi besplatno' : 'Download free');
      list.hidden = false;
      $$('.dl-os', list).forEach((a) => {
        const k = a.dataset.os;
        a.hidden = !urls[k];
        if (!urls[k]) return;
        a.href = urls[k];
        a.classList.toggle('is-mine', k === os);
        const small = $('[data-size]', a);
        if (small) small.textContent = sizes[k] ? `.zip · ${fmtSize(sizes[k])}` : '.zip';
      });
      if (isMobile) note.textContent = SRB ? `${box.dataset.title} je igra za računar. Otvori ovu stranicu na Windowsu, macOS-u ili Linuxu da bi igrao.` : `${box.dataset.title} is a computer game. Open this page on Windows, macOS or Linux to play.`;
      else if (latest) note.textContent = SRB ? `Verzija ${v.version} · besplatno preuzimanje` : `Version ${v.version} · free download`;
      else note.textContent = SRB ? `Starija verzija ${v.version} · najnovija je ${versions[0].version}` : `Older version ${v.version} · the newest is ${versions[0].version}`;
      const app = $('[data-app-link]', box);
      if (app) app.href = `pbstudios://install/${box.dataset.slug}${latest ? '' : '?version=' + v.version}`;
    };
    const fillSelect = () => {
      if (!verSel) return;
      const cur = verSel.value;
      verSel.innerHTML = versions.map((v, i) => `<option value="${esc(v.version)}">${esc(v.version)}${i === 0 ? (SRB ? ' (najnovija)' : ' (latest)') : ''}</option>`).join('');
      if (versions.some((v) => v.version === cur)) verSel.value = cur;
      verWrap.hidden = versions.length < 2;
    };
    if (verSel) verSel.addEventListener('change', () => show(versions.find((v) => v.version === verSel.value)));

    if (box.dataset.status === 'released' && versions.length) show(versions[0]);

    // Ask GitHub for the live list of versions. New versions appear without rebuilding the site,
    // and the buttons switch on by themselves on release day.
    if (!repo) return;
    let live;
    try { live = gameVersionsFrom(await releasesOf(repo), assets, box.dataset.prefix || 'v'); } catch (e) { return; }
    if (!live.length) return;
    versions = live;
    fillSelect();
    show(versions.find((v) => verSel && v.version === verSel.value) || versions[0]);
    const vEl = $('[data-version]'); if (vEl) vEl.textContent = versions[0].version;
    const d = $('[data-release-date]');
    if (d && /announced|najav/i.test(d.textContent)) d.textContent = fmtDay(versions[versions.length - 1].date);
    renderVersions(versions);
  });

  /* ---- all versions list ---- */
  function renderVersions(versions) {
    const box = $('[data-versions-list]');
    if (!box || !versions.length) return;
    const icons = {};
    $$('.ver-file[title]', box).forEach((a) => { const k = Object.keys(OS).find((o) => OS[o] === a.title); if (k && !icons[k]) icons[k] = $('svg', a).outerHTML; });
    const pb = ($('.ver-app .pb-ic', box) || {}).outerHTML || '';
    const slug = box.dataset.slug;
    box.innerHTML = versions.map((v, i) => `<div class="ver${i === 0 ? ' is-latest' : ''}">
      <div class="ver-head"><b class="ver-num">${esc(v.version)}</b>${i === 0 ? `<span class="badge latest">${SRB ? 'Najnovija' : 'Latest'}</span>` : ''}${v.date ? `<time datetime="${v.date}">${fmtDay(v.date)}</time>` : ''}</div>
      <div class="ver-files">${Object.keys(OS).filter((os) => v.files[os]).map((os) => `<a class="ver-file" href="${esc(v.files[os].url)}" title="${OS[os]}">${icons[os] || ''}<span>${OS[os]}</span>${v.files[os].size ? `<small>${fmtSize(v.files[os].size)}</small>` : ''}</a>`).join('')}<a class="ver-file ver-app" href="pbstudios://install/${esc(slug)}?version=${esc(v.version)}" data-app-link>${pb}<span>${SRB ? 'Instaliraj preko aplikacije' : 'Install with the app'}</span></a></div>
    </div>`).join('');
    bindAppLinks(box);
  }

  /* ---- download counter ----
     One anonymous +1 the first time this browser downloads the app or a game. Updates and other versions are not counted,
     and neither is the admin's own browser (account.js sets pb.nocount). */
  document.addEventListener('click', (e) => {
    const a = e.target.closest && e.target.closest('a[href*="/releases/"][href*="/download/"]');
    if (!a) return;
    const file = a.href.split('/').pop();
    const own = a.closest('[data-slug]');
    const item = /^PB-Studios-/.test(file) ? 'app' : own && own.dataset.slug;
    const os = /windows/i.test(file) ? 'windows' : /macos/i.test(file) ? 'macos' : 'linux';
    if (!item) return;
    try {
      if (localStorage.getItem('pb.nocount') || localStorage.getItem('pb.got.' + item)) return;
      localStorage.setItem('pb.got.' + item, '1');
      navigator.sendBeacon(`https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app/realDownloads/${item}/${os}.json?x-http-method-override=PUT`, '{".sv":{"increment":1}}');
    } catch (err) { /* the download itself goes on */ }
  });

  /* ---- PB Studios App download box ---- */
  $$('[data-appdl]').forEach(async (box) => {
    const assets = JSON.parse(box.dataset.assets || '{}');
    const primary = $('[data-appdl-primary]', box);
    const note = $('[data-appdl-note]', box);
    const mine = detectOS();
    const pick = () => {
      const a = $(`.dl-os[data-os="${mine}"]`, box);
      $$('.dl-os', box).forEach((x) => x.classList.toggle('is-mine', x.dataset.os === mine));
      if (!a) return;
      primary.href = a.href;
      primary.querySelector('span').textContent = SRB ? `Preuzmi za ${OS[mine]}` : `Download for ${OS[mine]}`;
    };
    pick();
    try {
      const prefix = box.dataset.prefix;
      const rels = (await releasesOf(box.dataset.repo)).filter((r) => r.tag.startsWith(prefix))
        .sort((a, b) => cmpVer(b.tag.slice(prefix.length), a.tag.slice(prefix.length)));
      const top = rels[0];
      if (!top) return;
      $$('.dl-os', box).forEach((x) => {
        const f = top.assets.find((a) => a.name === assets[x.dataset.os]);
        if (!f) return;
        x.href = f.url;
        const small = $('small', x);
        if (small && !/MB|GB/.test(small.textContent)) small.textContent += ` · ${fmtSize(f.size)}`;
      });
      note.textContent = SRB ? `Verzija ${top.tag.slice(prefix.length)} · Besplatno · Windows, macOS i Linux` : `Version ${top.tag.slice(prefix.length)} · Free · Windows, macOS and Linux`;
      pick();
    } catch (e) { /* keep the links from the page */ }
  });

  /* ---- "Install with PB Studios App" links ----
     pbstudios:// opens the app. If nothing happens (the app is not installed yet), point to /app/. */
  // Copy buttons next to install commands.
  document.addEventListener('click', async (e) => {
    const b = e.target.closest('[data-copy]');
    if (!b) return;
    const code = b.parentElement.querySelector('code');
    const span = b.querySelector('span');
    try {
      await navigator.clipboard.writeText(code.textContent.trim());
      const old = span.textContent;
      span.textContent = SRB ? 'Kopirano' : 'Copied';
      setTimeout(() => (span.textContent = old), 1600);
    } catch { getSelection().selectAllChildren(code); }
  });

  function bindAppLinks(root) {
    $$('[data-app-link]', root).forEach((a) => {
      if (a.dataset.bound) return;
      a.dataset.bound = '1';
      a.addEventListener('click', () => {
        if (a.classList.contains('is-disabled')) return;
        let left = false;
        const onBlur = () => { left = true; };
        window.addEventListener('blur', onBlur, { once: true });
        document.addEventListener('visibilitychange', onBlur, { once: true });
        setTimeout(() => {
          window.removeEventListener('blur', onBlur);
          document.removeEventListener('visibilitychange', onBlur);
          if (left) return;
          let tip = $('.app-tip');
          if (!tip) {
            tip = document.createElement('div');
            tip.className = 'app-tip';
            tip.setAttribute('role', 'status');
            document.body.appendChild(tip);
          }
          tip.innerHTML = SRB
            ? 'Ništa se nije otvorilo? Prvo instaliraj <a href="/sr/app/">PB Studios aplikaciju</a>, pa klikni ponovo.'
            : 'Nothing opened? Install the <a href="/app/">PB Studios App</a> first, then click again.';
          tip.classList.add('is-on');
          clearTimeout(tip._t);
          tip._t = setTimeout(() => tip.classList.remove('is-on'), 9000);
        }, 1600);
      });
    });
  }
  bindAppLinks(document);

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
    const groups = $$('[data-browse-group]', browse);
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
      groups.forEach((g) => { g.hidden = !$$('[data-browse-list] > *', g).some((c) => !c.hidden); });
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
