/* PB Studios App: the window. Store, library, downloads and settings. */
(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const ICON = {
    store: '<path d="M4 9.5 5.5 4h13L20 9.5M4 9.5h16M4 9.5c0 1.4 1.1 2.5 2.7 2.5s2.6-1.1 2.6-2.5c0 1.4 1.2 2.5 2.7 2.5s2.7-1.1 2.7-2.5c0 1.4 1 2.5 2.6 2.5S20 10.9 20 9.5M5.5 12v8h13v-8M10 20v-5h4v5"/>',
    cart: '<path d="M3 4h2.4l2.2 11.2h10.6L20.4 8H6.4"/><circle cx="9" cy="19" r="1.4"/><circle cx="17" cy="19" r="1.4"/>',
    library: '<path d="M4 5h4v14H4zM10 5h4v14h-4zM16 6l3.5-1 2 13.5-3.5 1z"/>',
    downloads: '<path d="M12 3v12m0 0 5-5m-5 5-5-5M4 19h16"/>',
    settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
    back: '<path d="m15 5-7 7 7 7"/>',
    play: '<path d="M7 4.5v15l13-7.5z" fill="currentColor"/>',
    more: '<circle cx="5" cy="12" r="1.6" fill="currentColor"/><circle cx="12" cy="12" r="1.6" fill="currentColor"/><circle cx="19" cy="12" r="1.6" fill="currentColor"/>',
    x: '<path d="M6 6l12 12M18 6 6 18"/>',
    check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
    update: '<path d="M20 12a8 8 0 1 1-2.3-5.6M20 4v4.5h-4.5"/>',
    folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    desktop: '<path d="M4 5h16v11H4zM9 20h6M12 16v4"/>',
    menu: '<path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z"/>',
    wrench: '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.6 2.6-2.4-.6-.6-2.4z"/>',
    trash: '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 3.7 5.6 3.7 9s-1.2 6.4-3.7 9c-2.5-2.6-3.7-5.6-3.7-9S9.5 5.6 12 3z"/>',
    chevron: '<path d="m6 9 6 6 6-6"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    trophies: '<path d="M8 4h8v5a4 4 0 0 1-8 0zM8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 20h8M9 17h6"/>',
    trophy: '<path d="M8 4h8v5a4 4 0 0 1-8 0zM8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 20h8M9 17h6"/>',
    lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    door: '<path d="M6 21V4h12v17M4 21h16M14 12h.01"/>',
    sword: '<path d="M14.5 17.5 3 6V3h3l11.5 11.5M13 19l6-6m-3 3 4 4m-1-5 2 2"/>',
    coop: '<path d="M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zm-6 9c0-3.3 2.7-6 6-6s6 2.7 6 6m1.5-9.5a2.5 2.5 0 1 0 0-5M18 14c1.8.6 3 2.4 3 4.5"/>',
    skull: '<path d="M12 3a8 8 0 0 0-5 14.2V21h10v-3.8A8 8 0 0 0 12 3zM9 12.5h.01M15 12.5h.01M10 21v-2m4 2v-2"/>',
    map: '<path d="M9 4 3 6v14l6-2 6 2 6-2V4l-6 2zM9 4v14M15 6v14"/>',
    home: '<path d="M3 11 12 4l9 7M5 10v10h5v-6h4v6h5V10"/>',
    shield: '<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/>',
    shrine: '<path d="M12 3c1.5 2.2 3 3.6 3 5.5a3 3 0 0 1-6 0C9 6.6 10.5 5.2 12 3zM5 21h14M7 21v-5h10v5M4 16h16"/>',
    heart: '<path d="M12 20s-7-4.4-9-9c-1.3-3 .8-6.5 4.2-6.5 2 0 3.5 1.2 4.8 3 1.3-1.8 2.8-3 4.8-3 3.4 0 5.5 3.5 4.2 6.5-2 4.6-9 9-9 9z"/>',
    note: '<path d="M6 3h9l4 4v14H6zM14 3v5h5M9 12h7M9 16h7"/>',
    friends: '<path d="M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zm-6 9c0-3.3 2.7-6 6-6s6 2.7 6 6m1.5-9.5a2.5 2.5 0 1 0 0-5M18 14c1.8.6 3 2.4 3 4.5"/>',
    user: '<path d="M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm-7 8c.8-3.4 3.6-5.5 7-5.5s6.2 2.1 7 5.5"/>',
    mail: '<path d="M4 6h16v12H4zM4 7l8 6 8-6"/>',
    logout: '<path d="M10 4H5v16h5M15 8l4 4-4 4M19 12H9"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    flag: '<path d="M5 21V4m0 1h13l-3 4 3 4H5"/>',
    wheel: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="2"/><path d="M3.8 11 10 12M20.2 11 14 12M12 14v6.5"/>',
    car: '<path d="M4 16v-4l2-5h12l2 5v4zM4 12h16M7 16v2.5M17 16v2.5M7.5 14h.01M16.5 14h.01"/>',
    coin: '<circle cx="12" cy="12" r="8"/><path d="M12 8v8M9.5 10.5c0-1 1-1.5 2.5-1.5s2.5.6 2.5 1.6c0 2.4-5 1.2-5 3.6 0 1 1.1 1.8 2.5 1.8s2.5-.6 2.5-1.5"/>',
  };
  const GOOGLE = '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22.6 12.3c0-.8-.1-1.5-.2-2.3H12v4.3h6a5.1 5.1 0 0 1-2.2 3.4v2.8h3.6c2-1.9 3.2-4.7 3.2-8.2z"/><path fill="#34A853" d="M12 23c3 0 5.5-1 7.4-2.7l-3.6-2.8c-1 .7-2.3 1.1-3.8 1.1-2.9 0-5.4-2-6.3-4.6H2v2.9A11 11 0 0 0 12 23z"/><path fill="#FBBC05" d="M5.7 14a6.6 6.6 0 0 1 0-4.2V7H2a11 11 0 0 0 0 9.9z"/><path fill="#EA4335" d="M12 5.4c1.6 0 3.1.6 4.3 1.7l3.2-3.2A11 11 0 0 0 2 7l3.7 2.9C6.6 7.3 9.1 5.4 12 5.4z"/></svg>';
  const ic = (n, cls = '') => `<svg class="ic ${cls}" viewBox="0 0 24 24" aria-hidden="true"><g fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${ICON[n]}</g></svg>`;

  let S = null;                       // state from the main process
  let route = { view: 'store' };
  const history = [];
  let lastSig = '';
  let query = '';
  // account screens (shown over the whole app until signed in)
  let authView = 'signin';            // signin | signup | reset
  let authMsg = null;                 // { kind: 'error' | 'ok', text }
  let authBusy = false;
  let lastAuthSig = '';
  const authVals = {};                // typed values survive re-renders
  // friends
  let F = { friends: [], incoming: [], outgoing: [], loaded: false };
  let friendVal = '';
  let friendMsg = null;

  const L = () => window.I18N[(S && S.settings.language) || 'en'];
  const t = (k, vars) => { let s = L()[k] ?? window.I18N.en[k] ?? k; if (vars) for (const [a, b] of Object.entries(vars)) s = s.replace('{' + a + '}', b); return s; };
  const lang = () => (S && S.settings.language) || 'en';
  const txt = (g) => (g.text && (g.text[lang()] || g.text.en)) || {};
  const fmtSize = (b) => (!b ? '—' : b > 1e9 ? (b / 1e9).toFixed(1) + ' GB' : Math.round(b / 1e6) + ' MB');
  const fmtSpeed = (b) => (b > 1e6 ? (b / 1e6).toFixed(1) + ' MB/s' : Math.round(b / 1e3) + ' KB/s');
  const fmtTime = (s) => { s = Math.max(0, Math.round(s)); const m = Math.floor(s / 60); return m >= 60 ? `${Math.floor(m / 60)} h ${m % 60} min` : m ? `${m} min ${s % 60} s` : `${s} s`; };
  const fmtDate = (d) => (d ? new Date(d.length === 10 ? d + 'T12:00:00Z' : d).toLocaleDateString(lang() === 'sr' ? 'sr-Latn-RS' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric' }) : '—');
  const fmtPlay = (s) => (!s ? '—' : s >= 3600 ? t('hours', { n: (s / 3600).toFixed(1) }) : t('minutes', { n: Math.max(1, Math.round(s / 60)) }));
  const cmpVer = (a, b) => { const x = String(a).split('.').map(Number), y = String(b).split('.').map(Number); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
  const OSK = { macos: 'mac', windows: 'win', linux: 'lin' };

  const game = (slug) => S.catalog.games.find((g) => g.slug === slug);
  // Every game counts the same: lists go newest first, and the big pictures take turns (see "taking turns").
  const shelf = () => [...S.catalog.games].sort((a, b) => String(b.releaseDate || '').localeCompare(String(a.releaseDate || '')));
  const vers = (slug) => S.versions[slug] || [];
  const rec = (slug) => S.installs[slug];
  const hasUpdate = (slug) => { const r = rec(slug), v = vers(slug)[0]; return !!(r && v && !r.pinned && cmpVer(v.version, r.version) > 0); };
  const trophyList = (slug) => (S.trophies || {})[slug] || [];
  const trophyCount = (slug) => trophyList(slug).filter((x) => x.unlocked).length;
  const priceOf = (slug) => { const g = game(slug); return (g && g.priceCents) || 0; };
  const owned = (slug) => !priceOf(slug) || (A().library || []).includes(slug);
  const priceText = (g) => (!g.priceCents ? txt(g).price || t('free') : owned(g.slug) ? t('yours') : money(g.priceCents));
  const busy = (slug) => (S.job && S.job.slug === slug) || S.queue.some((q) => q.slug === slug);

  /* ---------- actions ---------- */
  const act = async (fn) => { try { await fn(); } catch (e) { toast('error', e.message); } };
  const go = (r, remember = true) => { if (remember && route.view !== r.view || remember && route.slug !== r.slug) history.push(route); route = r; render(true); $('#view').scrollTop = 0; };
  const goBack = () => { route = history.pop() || { view: 'store' }; render(true); };

  /* ---------- toasts ---------- */
  function toast(kind, text) {
    const el = document.createElement('div');
    el.className = `toast ${kind}`;
    el.innerHTML = `${ic(kind === 'error' ? 'x' : kind === 'ok' ? 'check' : kind === 'trophy' ? 'trophy' : 'update')}<span>${esc(text)}</span>`;
    $('#toasts').appendChild(el);
    requestAnimationFrame(() => el.classList.add('on'));
    setTimeout(() => { el.classList.remove('on'); setTimeout(() => el.remove(), 400); }, kind === 'error' ? 8000 : 5000);
  }

  /* ---------- popup menu ---------- */
  function openMenu(anchor, items) {
    const m = $('#menu');
    m.innerHTML = items.map((it, i) => (it === '-' ? '<hr>' : `<button type="button" data-i="${i}" class="${it.danger ? 'danger' : ''}${it.on !== undefined ? ' toggle' : ''}">${ic(it.icon)}<span>${esc(it.label)}</span>${it.on !== undefined ? `<i class="sw${it.on ? ' on' : ''}"></i>` : ''}</button>`)).join('');
    m.hidden = false;
    const r = anchor.getBoundingClientRect();
    const w = m.offsetWidth, h = m.offsetHeight;
    m.style.left = Math.min(innerWidth - w - 12, Math.max(12, r.right - w)) + 'px';
    m.style.top = (r.bottom + h + 12 > innerHeight ? r.top - h - 8 : r.bottom + 8) + 'px';
    $$('button', m).forEach((b) => b.addEventListener('click', () => { m.hidden = true; items[+b.dataset.i].run(); }));
    setTimeout(() => document.addEventListener('mousedown', function close(e) { if (!m.contains(e.target)) { m.hidden = true; document.removeEventListener('mousedown', close); } }), 0);
  }

  /* ---------- the main button of a game ---------- */
  function actionButton(slug, big = false, chosen) {
    const r = rec(slug), list = vers(slug), top = list[0];
    const cls = `btn ${big ? 'btn-lg' : ''}`;
    if (S.job && S.job.slug === slug) {
      return `<div class="prog-btn ${big ? 'big' : ''}" data-prog="${esc(slug)}"><div class="prog-fill"></div><span class="prog-label"></span><button class="prog-x" type="button" data-cancel="${esc(slug)}" title="${esc(t('cancel'))}">${ic('x')}</button></div>`;
    }
    if (S.queue.some((q) => q.slug === slug)) return `<button class="${cls} btn-soft" type="button" data-cancel="${esc(slug)}">${ic('clock')}<span>${esc(t('queued'))}</span></button>`;
    if (!top) return `<button class="${cls} btn-soft" type="button" disabled>${esc(t('comingSoon'))}</button>`;
    const want = chosen && list.find((v) => v.version === chosen);
    if (!top.files[S.platform] && !r) return `<button class="${cls} btn-soft" type="button" disabled>${esc(t('notForYou'))}</button>`;
    if (!owned(slug)) return `<button class="${cls} btn-accent" type="button" data-buy-game="${esc(slug)}">${ic('cart')}<span>${esc(t('buyFor', { p: money(priceOf(slug)) }))}</span></button>`;
    if (r && want && want.version !== r.version) {
      const label = want === top ? t('updateTo', { v: want.version }) : t('switchTo', { v: want.version });
      return `<button class="${cls} btn-accent" type="button" data-install="${esc(slug)}" data-version="${esc(want.version)}">${ic('update')}<span>${esc(label)}</span></button>`;
    }
    if (r && S.running[slug]) return `<button class="${cls} btn-play is-running" type="button" disabled>${ic('play')}<span>${esc(t('playing'))}</span></button>`;
    if (r && hasUpdate(slug) && !big) return `<button class="${cls} btn-accent" type="button" data-install="${esc(slug)}" data-version="${esc(top.version)}">${ic('update')}<span>${esc(t('update'))}</span></button>`;
    if (r) return `<button class="${cls} btn-play" type="button" data-play="${esc(slug)}">${ic('play')}<span>${esc(t('play'))}</span></button>`;
    const v = want || top;
    return `<button class="${cls} btn-accent" type="button" data-install="${esc(slug)}" data-version="${esc(v.version)}">${ic('downloads')}<span>${esc(v === top ? t('install') : t('installV', { v: v.version }))}</span></button>`;
  }

  /* ---------- buying a game ---------- */
  let buy = null;   // { slug, busy, waiting } while the buy window is open
  function renderBuy() {
    let box = $('#buybox');
    if (!buy || A().status !== 'signedIn') { buy = null; if (box) box.remove(); return; }
    const g = game(buy.slug), a = A(), p = priceOf(buy.slug), have = a.credits || 0, short = p - have;
    const line = (k, v, c = '') => `<div class="buy-line ${c}"><span>${esc(k)}</span><b>${esc(v)}</b></div>`;
    let body;
    if (owned(buy.slug)) {
      body = `<h2>${esc(t('bought'))}</h2><p class="muted">${esc(t('boughtText', { g: txt(g).shortTitle }))}</p>
        <div class="row">${rec(buy.slug) || !(vers(buy.slug)[0] || { files: {} }).files[S.platform] ? '' : `<button class="btn btn-accent" type="button" data-install="${esc(buy.slug)}" data-buy-close>${ic('downloads')}<span>${esc(t('install'))}</span></button>`}<button class="btn btn-soft" type="button" data-buy-close>${esc(t('close'))}</button></div>`;
    } else if (short <= 0) {
      body = `<h2>${esc(t('buyTitle', { g: txt(g).shortTitle }))}</h2>
        ${line(t('price'), money(p))}${line(t('yourCredits'), money(have))}${line(t('after'), money(have - p), 'sum')}
        <div class="row"><button class="btn btn-accent" type="button" data-buy-yes${buy.busy ? ' disabled' : ''}>${ic('cart')}<span>${esc(t(buy.busy ? 'buyingNow' : 'buyFor', { p: money(p) }))}</span></button><button class="btn btn-soft" type="button" data-buy-close>${esc(t('cancel'))}</button></div>`;
    } else {
      // The smallest packs that are enough, and the exact amount (typed on Ko-fi, which takes 1 euro or more).
      const packs = [500, 1000, 2000].filter((c) => c >= short).slice(0, 2);
      const exact = Math.max(100, short);
      const typed = (exact / 100).toFixed(2);
      body = `<h2>${esc(t('buyTitle', { g: txt(g).shortTitle }))}</h2>
        ${line(t('price'), money(p))}${line(t('yourCredits'), money(have))}${line(t('missing'), money(short), 'sum')}
        ${a.emailVerified ? `<div class="packs">${packs.map((c) => `<button class="pack" type="button" data-buy-pack="${c}"><b>${esc(money(c))}</b><span>${esc(t('nCredits', { n: c / 100 }))}</span></button>`).join('')}${packs.includes(exact) ? '' : `<button class="pack" type="button" data-buy-pack="0" data-type-in="${typed}"><b>${esc(money(exact))}</b><span>${esc(t('justEnough'))}</span></button>`}</div>
        <p class="muted small">${esc(t('buyHow', { email: a.email }))}</p>
        ${buy.waiting ? `<p class="buy-wait"><i class="spin"></i><span>${esc(t('waitingPay'))}</span></p>` : ''}
        <p class="secure">${ic('lock')}<span>${esc(t('secured'))}</span></p>` : `<p class="muted">${esc(t('verifyToBuy'))}</p>`}
        <div class="row"><button class="btn btn-soft" type="button" data-buy-close>${esc(t('cancel'))}</button></div>`;
    }
    const html = `<div class="buy-card" role="dialog" aria-modal="true" aria-label="${esc(t('buyTitle', { g: txt(g).shortTitle }))}">${body}</div>`;
    if (!box) {
      box = document.createElement('div');
      box.id = 'buybox';
      box.addEventListener('mousedown', (e) => { if (e.target === box) { buy = null; renderBuy(); } });
      document.body.appendChild(box);
    }
    if (box.lastHtml === html) return;
    const first = !box.lastHtml;
    box.lastHtml = html;
    box.innerHTML = html;
    if (first) { const b = $('button', box); if (b) b.focus(); }
  }

  function progressText() {
    const j = S.job;
    if (!j) return '';
    const pct = j.total ? Math.floor((j.done / j.total) * 100) : 0;
    if (j.phase === 'install') return `${t('installing')}…`;
    return `${t('downloading')} ${pct}%`;
  }
  function updateProgress() {
    const j = S.job;
    $$('[data-prog]').forEach((el) => {
      if (!j || el.dataset.prog !== j.slug) return;
      const pct = j.phase === 'install' ? 100 : j.total ? (j.done / j.total) * 100 : 0;
      $('.prog-fill', el).style.width = pct + '%';
      el.classList.toggle('installing', j.phase === 'install');
      $('.prog-label', el).textContent = progressText();
    });
    $$('[data-prog-detail]').forEach((el) => {
      if (!j) return;
      const left = j.speed ? (j.total - j.done) / j.speed : 0;
      el.textContent = j.phase === 'install' ? `${t('installing')}…` : `${fmtSize(j.done)} ${t('of')} ${fmtSize(j.total)} · ${fmtSpeed(j.speed || 0)}${left ? ` · ${fmtTime(left)} ${t('left')}` : ''}`;
    });
    const badge = $('#nav [data-view="downloads"] .count');
    if (badge && j) badge.style.setProperty('--p', (j.total ? j.done / j.total : 0) * 100 + '%');
  }

  /* ---------- taking turns: the sign-in background and the store picture show one game after another ---------- */
  const TURN_MS = 7000;
  let turnAt = Math.floor(Math.random() * 1000);   // not always the same game first when the app starts
  let turnTimer = null;
  const turn = (n) => (n ? turnAt % n : 0);
  const turnDots = (list, now) => (list.length < 2 ? '' : `<div class="turn-dots">${list.map((g, i) => `<button type="button" data-turn-to="${i}" class="${i === now ? 'on' : ''}" aria-label="${esc(txt(g).shortTitle)}" title="${esc(txt(g).shortTitle)}"></button>`).join('')}</div>`);
  function showTurn() {
    $$('[data-turns]').forEach((box) => {
      const slides = $$('[data-turn]', box), now = turn(slides.length);
      slides.forEach((el, i) => { el.classList.toggle('on', i === now); el.inert = i !== now; });
      $$('[data-turn-to]', box).forEach((el, i) => el.classList.toggle('on', i === now));
    });
  }
  function startTurns() {
    clearInterval(turnTimer);
    turnTimer = setInterval(() => {
      // Wait while someone is about to press a button in the store picture.
      if (document.hidden || $('.heroes .hero-copy:hover, .heroes .hero-copy :focus-visible')) return;
      turnAt += 1; showTurn();
    }, TURN_MS);
  }
  function renderAuthShow(show) {
    const box = $('#auth-show');
    box.hidden = !show;
    if (!show) { box.innerHTML = ''; box.dataset.sig = ''; return; }
    const list = shelf(), sig = JSON.stringify([lang(), list.map((g) => [g.slug, g.images.hero, g.images.logo])]);
    if (sig === box.dataset.sig) return;            // typing or an error message must not restart the pictures
    box.dataset.sig = sig;
    const now = turn(list.length);
    box.innerHTML = list.map((g, i) => `<div class="auth-slide${i === now ? ' on' : ''}" data-turn><img src="${esc(g.images.hero)}" alt="" decoding="async"><div class="auth-game"><img src="${esc(g.images.logo)}" alt="${esc(txt(g).title)}"><p>${esc(txt(g).tagline)}</p></div></div>`).join('') + turnDots(list, now);
  }

  /* ---------- views ---------- */
  function viewStore() {
    const all = shelf();
    const list = all.filter((g) => !query || (txt(g).title + ' ' + (txt(g).genres || []).join(' ')).toLowerCase().includes(query));
    const now = turn(all.length);
    const hero = all.length && !query ? `<section class="heroes" data-turns>
      ${all.map((f, i) => `<div class="hero${i === now ? ' on' : ''}" data-turn${i === now ? '' : ' inert'}><img src="${esc(f.images.hero)}" alt="" decoding="async">
      <div class="hero-copy">
        <span class="kicker">${esc(f.status === 'released' ? priceText(f) : t('comingSoon'))}</span>
        <img class="hero-logo" src="${esc(f.images.logo)}" alt="${esc(txt(f).title)}">
        <p>${esc(txt(f).tagline)}</p>
        <div class="row">${actionButton(f.slug, true)}<button class="btn btn-glass btn-lg" type="button" data-open="${esc(f.slug)}">${esc(t('about'))}</button></div>
      </div>
      </div>`).join('')}
      ${turnDots(all, now)}
    </section>` : '';
    const teasers = query ? [] : (S.catalog.teasers || []);
    return `${hero}
    <section class="sect">
      <h2>${esc(t('allGames'))}</h2>
      <div class="caps">
        ${list.map((g) => `<button class="cap" type="button" data-open="${esc(g.slug)}">
          <span class="cap-img"><img src="${esc(g.images.capsule)}" alt="" loading="lazy">${hasUpdate(g.slug) ? `<span class="pill">${esc(t('updateAvail'))}</span>` : rec(g.slug) ? `<span class="pill ok">${ic('check')}${esc(t('installed'))}</span>` : ''}</span>
          <span class="cap-kind">${esc(txt(g).kind || '')}</span>
          <span class="cap-title">${esc(txt(g).shortTitle)}</span>
          <span class="cap-sub">${esc(g.status === 'released' ? priceText(g) : t('comingSoon'))}</span>
        </button>`).join('')}
        ${teasers.map((x) => { const tt = (x.text && (x.text[lang()] || x.text.en)) || x; return `<div class="cap teaser"><span class="cap-img"><img src="${esc(x.image)}" alt="" loading="lazy"></span><span class="cap-kind">${esc(tt.kind)}</span><span class="cap-title">${esc(tt.title)}</span><span class="cap-sub">${esc(tt.status)}</span></div>`; }).join('')}
      </div>
      ${!query ? `<div class="more-note">${ic('globe')}<div><b>${esc(t('moreGames'))}</b><span>${esc(t('moreGamesText'))}</span></div></div>` : ''}
    </section>`;
  }

  function versionPicker(slug) {
    const r = rec(slug), list = vers(slug);
    if (!list.length) return '';
    const sel = route.version || (r ? r.version : list[0].version);
    return `<label class="select" title="${esc(t('version'))}"><span class="select-k">${esc(t('version'))}</span><select data-version-pick="${esc(slug)}">
      ${list.map((v, i) => `<option value="${esc(v.version)}"${v.version === sel ? ' selected' : ''}${v.files[S.platform] ? '' : ' disabled'}>${esc(v.version)}${i === 0 ? ` (${t('latest')})` : ''}${r && r.version === v.version ? ` · ${t('installedV')}` : ''}</option>`).join('')}
    </select>${ic('chevron')}</label>`;
  }

  function viewGame() {
    const g = game(route.slug);
    if (!g) return viewStore();
    const x = txt(g), r = rec(g.slug), list = vers(g.slug);
    const req = (x.requirements || {})[S.platform] || [];
    const chosen = route.version || (r ? r.version : list[0] && list[0].version);
    return `<section class="ghero" style="--img:url('${esc(g.images.hero)}')">
      <div class="ghero-copy">
        <img class="hero-logo" src="${esc(g.images.logo)}" alt="${esc(x.title)}">
        <p class="tagline">${esc(x.tagline)}</p>
      </div>
    </section>
    <div class="actionbar glass">
      ${actionButton(g.slug, true, chosen)}
      ${versionPicker(g.slug)}
      <div class="actionbar-info">${r ? `<span><b>${esc(r.external ? t('foundHere') : t('installed'))}</b> · ${esc(r.version === '?' ? t('unknownVersion') : r.version)}${r.pinned ? ` · <span class="warn">${esc(t('older'))}</span>` : ''}</span><span>${esc(t('playTime'))}: ${esc(fmtPlay(r.playTime))}</span>` : `<span>${esc(t('notInstalled'))}</span>${list[0] && list[0].files[S.platform] ? `<span>${esc(fmtSize(list[0].files[S.platform].size))}</span>` : ''}`}</div>
      ${r ? `<button class="icon-btn" type="button" data-manage="${esc(g.slug)}" title="${esc(t('manage'))}">${ic('more')}</button>` : ''}
    </div>
    ${S.job && S.job.slug === g.slug ? `<p class="prog-detail" data-prog-detail></p>` : ''}
    <div class="ggrid">
      <div>
        <section class="sect">
          <div class="shots">${g.screens.map((s, i) => `<button type="button" class="shot" data-shot="${i}"><img src="${esc(s.thumb)}" alt="${esc((x.screens || [])[i] || '')}" loading="lazy"></button>`).join('')}</div>
        </section>
        ${(g.trophies || []).length ? `<section class="sect">
          <div class="t-title"><h2>${esc(t('trophies'))}</h2><button class="link" type="button" data-trophies="${esc(g.slug)}">${esc(t('seeAll'))}</button></div>
          ${trophyHead(g)}${trophyGrid(g, 6)}
        </section>` : ''}
        <section class="sect">
          <h2>${esc(t('about'))}</h2>
          <p class="lead">${esc(x.summary)}</p>
          ${(x.about || []).map((p) => `<p>${esc(p)}</p>`).join('')}
        </section>
        <section class="sect">
          <h2>${esc(t('features'))}</h2>
          <div class="feats">${(x.highlights || []).map((h) => `<div class="feat glass"><h3>${esc(h.title)}</h3><p>${esc(h.text)}</p></div>`).join('')}</div>
        </section>
      </div>
      <aside class="gside">
        <div class="card glass">
          <h3>${esc(t('details'))}</h3>
          <dl class="facts">
            <div><dt>${esc(t('genres'))}</dt><dd>${esc((x.genres || []).join(', '))}</dd></div>
            <div><dt>${esc(t('players'))}</dt><dd>${esc(x.players)}</dd></div>
            <div><dt>${esc(t('languages'))}</dt><dd>${esc(x.languages)}</dd></div>
            <div><dt>${esc(t('released'))}</dt><dd>${esc(fmtDate(g.releaseDate))}</dd></div>
            ${r ? `<div><dt>${esc(t('size'))}</dt><dd>${esc(fmtSize(r.size))}</dd></div><div><dt>${esc(t('lastPlayed'))}</dt><dd>${esc(r.lastPlayed ? fmtDate(r.lastPlayed) : t('never'))}</dd></div>` : ''}
          </dl>
          <button class="link" type="button" data-web="${esc(g.page)}">${ic('globe')}<span>${esc(t('website'))}</span></button>
        </div>
        ${req.length ? `<div class="card glass"><h3>${esc(t('requirements'))} · ${esc(t(OSK[S.platform]))}</h3><dl class="facts">${req.map(([k, v]) => `<div><dt>${esc(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl></div>` : ''}
      </aside>
    </div>`;
  }

  function trophyGrid(g, limit) {
    const st = trophyList(g.slug);
    let defs = g.trophies || [];
    if (limit) defs = defs.slice().sort((a, b) => (st.find((x) => x.id === b.id) || {}).unlocked - (st.find((x) => x.id === a.id) || {}).unlocked).slice(0, limit);
    return `<div class="trophies">${defs.map((t) => {
      const x = st.find((y) => y.id === t.id) || {};
      const name = t.name[lang()] || t.name.en, text = t.text[lang()] || t.text.en;
      return `<div class="trophy glass${x.unlocked ? ' on' : ''}" title="${esc(text)}">
        <span class="t-ic">${ic(x.unlocked ? (ICON[t.icon] ? t.icon : 'trophy') : 'lock')}</span>
        <span class="t-txt"><b>${esc(name)}</b><small>${esc(text)}</small>
        ${x.unlocked ? `<small class="t-date">${esc(fmtDate(x.at))}</small>` : x.need ? `<span class="t-bar"><i style="width:${Math.round((x.have / x.need) * 100)}%"></i></span><small class="t-date">${x.have} / ${x.need}</small>` : ''}</span>
      </div>`;
    }).join('')}</div>`;
  }
  function trophyHead(g) {
    const n = trophyCount(g.slug), m = (g.trophies || []).length;
    return `<div class="t-head"><div class="t-ring" style="--p:${m ? (n / m) * 100 : 0}%"><span>${n}</span></div><div><b>${esc(t('trophiesOf', { n, m }))}</b><small>${esc(t('trophiesHow'))}</small></div></div>`;
  }
  function viewTrophies() {
    const all = S.catalog.games.filter((g) => (g.trophies || []).length);
    const one = all.find((g) => g.slug === route.slug);
    const list = one ? [one] : all;
    const have = (l) => l.reduce((a, g) => a + trophyCount(g.slug), 0), of = (l) => l.reduce((a, g) => a + g.trophies.length, 0);
    const tab = (slug, name, l) => `<button type="button" role="radio" aria-checked="${(one ? one.slug : '') === slug}" data-trophies="${esc(slug)}">${esc(name)} <small>${have(l)}/${of(l)}</small></button>`;
    return `<section class="sect"><h1>${esc(t('trophies'))}</h1>
      ${all.length > 1 ? `<div class="seg t-pick" role="radiogroup" aria-label="${esc(t('gamesSection'))}">${tab('', t('allGames'), all)}${all.map((g) => tab(g.slug, txt(g).shortTitle || txt(g).title, [g])).join('')}</div>` : ''}
      ${list.map((g) => `<div class="sect"><div class="t-game"><img src="${esc(g.images.capsule)}" alt=""><div><h2>${esc(txt(g).title)}</h2>${trophyHead(g)}</div></div>${trophyGrid(g)}</div>`).join('')}
    </section>`;
  }

  function viewLibrary() {
    const mine = S.catalog.games.filter((g) => rec(g.slug) || busy(g.slug) || (priceOf(g.slug) && owned(g.slug))).filter((g) => !query || txt(g).title.toLowerCase().includes(query));
    if (!mine.length) return `<div class="empty">${ic('library', 'big')}<h2>${esc(t('emptyLib'))}</h2><p>${esc(t('emptyLibText'))}</p><button class="btn btn-accent" type="button" data-go="store">${esc(t('goStore'))}</button></div>`;
    return `<section class="sect"><h1>${esc(t('library'))}</h1><div class="lib">
      ${mine.map((g) => { const r = rec(g.slug); return `<div class="lib-row glass">
        <button class="lib-art" type="button" data-open="${esc(g.slug)}"><img src="${esc(g.images.wide)}" alt=""></button>
        <div class="lib-info"><button class="lib-title" type="button" data-open="${esc(g.slug)}">${esc(txt(g).title)}</button>
          <span>${r ? `${esc(t('version'))} ${esc(r.version === '?' ? t('unknownVersion') : r.version)} · ${esc(fmtSize(r.size))} · ${esc(t('playTime'))}: ${esc(fmtPlay(r.playTime))}${(g.trophies || []).length ? ` · ${ic('trophy', 'inline')} ${trophyCount(g.slug)}/${g.trophies.length}` : ''}` : esc(t(busy(g.slug) ? 'queued' : 'notInstalled'))}${hasUpdate(g.slug) ? ` · <b class="accent">${esc(t('updateAvail'))}</b>` : ''}</span></div>
        <div class="row">${actionButton(g.slug)}${r ? `<button class="icon-btn" type="button" data-manage="${esc(g.slug)}" title="${esc(t('manage'))}">${ic('more')}</button>` : ''}</div>
      </div>`; }).join('')}
    </div></section>`;
  }

  function viewDownloads() {
    const j = S.job;
    if (!j && !S.queue.length) return `<div class="empty">${ic('downloads', 'big')}<h2>${esc(t('noDownloads'))}</h2><p>${esc(t('noDownloadsText'))}</p></div>`;
    const row = (slug, v, now) => { const g = game(slug); return `<div class="dl-row glass">
      <img src="${esc(g.images.capsule)}" alt="">
      <div class="dl-info"><b>${esc(txt(g).title)}</b><span>${esc(t('version'))} ${esc(v)}</span>${now ? '<span class="muted" data-prog-detail></span>' : ''}</div>
      ${now ? actionButton(slug) : `<button class="btn btn-soft" type="button" data-cancel="${esc(slug)}">${ic('x')}<span>${esc(t('cancel'))}</span></button>`}
    </div>`; };
    return `<section class="sect"><h1>${esc(t('downloads'))}</h1>${j ? row(j.slug, j.version, true) : ''}
      ${S.queue.length ? `<h2 class="sub">${esc(t('upNext'))}</h2>${S.queue.map((q) => row(q.slug, q.version, false)).join('')}` : ''}</section>`;
  }

  /* ---------- account ---------- */
  const A = () => (S && S.account) || { status: 'loading' };
  const money = (c) => new Intl.NumberFormat(lang() === 'sr' ? 'sr-Latn-RS' : 'en-IE', { style: 'currency', currency: 'EUR' }).format((c || 0) / 100);
  const vcheck = (p) => (p && p.verified ? `<svg class="vcheck" viewBox="0 0 24 24" role="img" aria-label="${esc(t('verifiedBy'))}"><title>${esc(t('verifiedBy'))}</title><path fill="currentColor" d="m12 1.6 2.7 2 3.3-.1 1 3.2 2.7 1.9-1.1 3.1 1.1 3.2-2.7 1.9-1 3.2-3.3-.1-2.7 2-2.7-2-3.3.1-1-3.2-2.7-1.9 1.1-3.2-1.1-3.1L5 6.7l1-3.2 3.3.1z"/><path fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="m8 12 2.8 2.8L16.2 9.4"/></svg>` : '');
  function avatar(p, cls = '') {
    const src = p && typeof p.avatar === 'string' && p.avatar.startsWith('data:image/') ? p.avatar : '';
    const letter = ((p && (p.displayName || p.username)) || '?').charAt(0).toUpperCase();
    return `<span class="avatar ${cls}">${src ? `<img src="${esc(src)}" alt="">` : esc(letter)}</span>`;
  }
  const field = (name, label, type = 'text', extra = '') => `<label class="field"><span>${esc(label)}</span><input name="${name}" type="${type}" value="${esc(authVals[name] || '')}" spellcheck="false" ${extra}></label>`;
  const msgHtml = (m) => (m && m.text ? `<p class="msg msg-${m.kind}" role="alert">${esc(m.text)}</p>` : '');

  function authCard() {
    const a = A();
    if (a.status === 'loading') return `<div class="auth-card glass"><div class="spinner"></div><p class="muted">${esc(t('loadingAccount'))}</p></div>`;
    if (a.status === 'needsUsername') {
      if (authVals.username === undefined && a.suggestion && a.suggestion.length >= 3) authVals.username = a.suggestion;
      return `<form class="auth-card glass" data-auth-form="username">
        <h1>${esc(t('chooseUsername'))}</h1><p class="muted">${esc(t('chooseUsernameText'))}</p>${msgHtml(authMsg)}
        ${field('username', t('username'), 'text', 'maxlength="20" autocomplete="username" autofocus')}<small class="hint">${esc(t('usernameHint'))}</small>
        <button class="btn btn-accent btn-lg" type="submit"${authBusy ? ' disabled' : ''}>${esc(t('continue'))}</button>
        <p class="auth-alt"><button class="link" type="button" data-auth-signout>${esc(t('signOut'))}</button></p></form>`;
    }
    if (a.status === 'needsCode') return `<form class="auth-card glass" data-auth-form="code">
      <h1>${esc(t('codeTitle'))}</h1><p class="muted">${esc(t('codeText'))}</p>${msgHtml(authMsg)}
      ${field('code', t('code'), 'text', 'class="code-input" inputmode="numeric" maxlength="7" autocomplete="one-time-code" autofocus')}
      <button class="btn btn-accent btn-lg" type="submit"${authBusy ? ' disabled' : ''}>${esc(t('signIn'))}</button>
      <p class="auth-alt"><button class="link" type="button" data-auth-code-cancel>${esc(t('backToSignIn'))}</button></p></form>`;
    if (a.waitingGoogle) return `<div class="auth-card glass"><div class="spinner"></div><h1>${esc(t('googleWaiting'))}</h1><p class="muted">${esc(t('googleWaitingText'))}</p>
      <button class="btn btn-soft btn-lg" type="button" data-auth-google-cancel>${esc(t('cancel'))}</button></div>`;
    const google = `<button class="btn btn-google btn-lg" type="button" data-auth-google${authBusy ? ' disabled' : ''}>${GOOGLE}<span>${esc(t('withGoogle'))}</span></button><div class="auth-or"><span>${esc(t('or'))}</span></div>`;
    const err = a.error && !authMsg ? { kind: 'error', text: a.error } : authMsg;
    if (authView === 'signup') return `<form class="auth-card glass" data-auth-form="signup">
      <h1>${esc(t('createAccount'))}</h1><p class="muted">${esc(t('createAccountText'))}</p>${msgHtml(err)}${google}
      ${field('username', t('username'), 'text', 'maxlength="20" autocomplete="username"')}<small class="hint">${esc(t('usernameHint'))}</small>
      ${field('email', t('email'), 'email', 'autocomplete="email"')}${field('password', t('password'), 'password', 'autocomplete="new-password"')}<small class="hint">${esc(t('passwordHint'))}</small>
      ${field('password2', t('repeatPassword'), 'password', 'autocomplete="new-password"')}
      <button class="btn btn-accent btn-lg" type="submit"${authBusy ? ' disabled' : ''}>${esc(t('createAccount'))}</button>
      <p class="auth-alt">${esc(t('haveAccount'))} <button class="link" type="button" data-auth-view="signin">${esc(t('signIn'))}</button></p></form>`;
    if (authView === 'reset') return `<form class="auth-card glass" data-auth-form="reset">
      <h1>${esc(t('resetTitle'))}</h1><p class="muted">${esc(t('resetText'))}</p>${msgHtml(err)}
      ${field('email', t('email'), 'email', 'autocomplete="email"')}
      <button class="btn btn-accent btn-lg" type="submit"${authBusy ? ' disabled' : ''}>${esc(t('sendLink'))}</button>
      <p class="auth-alt"><button class="link" type="button" data-auth-view="signin">${esc(t('backToSignIn'))}</button></p></form>`;
    return `<form class="auth-card glass" data-auth-form="signin">
      <h1>${esc(t('signInTitle'))}</h1><p class="muted">${esc(t('signInText'))}</p>${msgHtml(err)}${google}
      ${field('email', t('email'), 'email', 'autocomplete="email"')}${field('password', t('password'), 'password', 'autocomplete="current-password"')}
      <button class="link forgot" type="button" data-auth-view="reset">${esc(t('forgot'))}</button>
      <button class="btn btn-accent btn-lg" type="submit"${authBusy ? ' disabled' : ''}>${esc(t('signIn'))}</button>
      <p class="auth-alt">${esc(t('noAccount'))} <button class="link" type="button" data-auth-view="signup">${esc(t('createAccount'))}</button></p></form>`;
  }
  function renderAuth() {
    const a = A();
    const box = $('#auth');
    const show = a.status !== 'signedIn';
    document.body.classList.toggle('locked', show);
    box.hidden = !show;
    renderAuthShow(show);
    if (!show) { lastAuthSig = ''; return; }
    const sig = JSON.stringify([a.status, a.waitingGoogle, a.error, a.suggestion, authView, authMsg, authBusy, lang(), S.dark]);
    if (sig === lastAuthSig) return;
    lastAuthSig = sig;
    const focused = document.activeElement && document.activeElement.name;
    box.innerHTML = `<div class="auth-drag"></div><div class="auth-brand"><img src="assets/pb-mark.svg" alt=""><span><b>PB</b> STUDIOS</span></div>${authCard()}
      <div class="auth-lang">${[['en', 'English'], ['sr', 'Srpski']].map(([v, l]) => `<button type="button" data-set="language" data-val="${v}" class="${lang() === v ? 'on' : ''}">${l}</button>`).join('')}</div>`;
    const f = focused && box.querySelector(`input[name="${focused}"]`);
    if (f) { f.focus(); f.setSelectionRange(f.value.length, f.value.length); }
  }
  async function authRun(fn, okText) {
    authBusy = true; authMsg = null; renderAuth();
    try { await fn(); if (okText) authMsg = { kind: 'ok', text: okText }; }
    catch (e) { if (e.message) authMsg = { kind: 'error', text: e.message }; }
    finally { authBusy = false; lastAuthSig = ''; renderAuth(); }
  }

  function viewAccount() {
    const a = A();
    return `<section class="sect"><h1>${esc(t('account'))}</h1>
      <div class="card glass acct-head">${avatar(a, 'avatar-lg')}<div><h2>${esc(a.displayName || a.username)}${vcheck(a)}</h2><p class="muted">@${esc(a.username)} · ${esc(a.email)} · ${esc(a.emailVerified ? t('verified') : t('notVerified'))}</p></div></div>
      ${a.password && !a.emailVerified ? `<div class="card glass notice"><div><b>${esc(t('verifyTitle'))}</b><p class="muted">${esc(t('verifyText', { email: a.email }))}</p></div>
        <div class="row"><button class="btn btn-soft" type="button" data-acct-resend>${esc(t('sendAgain'))}</button><button class="btn btn-soft" type="button" data-acct-reload>${esc(t('iVerified'))}</button></div></div>` : ''}
      <div class="card glass"><h3>${esc(t('credits'))}</h3><p class="credits">${esc(money(a.credits))}</p>
        <p class="muted">${esc(a.emailVerified ? t('creditsText') : t('creditsPending'))}</p>
        ${a.emailVerified ? `<div class="buy"><b>${esc(t('buyCredits'))}</b>
          <div class="packs">${[500, 1000, 2000].map((c) => `<button class="pack" type="button" data-buy-pack="${c}"><b>${esc(money(c))}</b><span>${esc(t('nCredits', { n: c / 100 }))}</span></button>`).join('')}${[5000, 10000].map((c) => `<button class="pack" type="button" data-buy-pack="0" data-type-in="${c / 100}"><b>${esc(money(c))}</b><span>${esc(t('nCredits', { n: c / 100 }))}</span></button>`).join('')}<button class="pack" type="button" data-buy-pack="0"><b>${esc(t('anyAmount'))}</b><span>${esc(t('youChoose'))}</span></button></div>
          <p class="muted small">${esc(t('buyHow', { email: a.email }))}</p>
          <p class="secure">${ic('lock')}<span>${esc(t('secured'))}</span></p></div>` : ''}</div>
      <div class="card glass"><h3>${esc(t('tip'))}</h3>
        <div class="set-row"><span><b>${esc(t('tipText'))}</b><small>ko-fi.com/pb_studios</small></span><button class="btn btn-kofi" type="button" data-web="https://ko-fi.com/pb_studios">${ic('heart')}<span>${esc(t('tipBtn'))}</span></button></div></div>
      <div class="card glass"><h3>${esc(t('account'))}</h3>
        <div class="set-row"><span><b>${esc(t('manageWeb'))}</b><small>${esc(t('manageWebText'))}</small></span><button class="btn btn-soft" type="button" data-acct-web>${ic('globe')}<span>${esc(t('website2'))}</span></button></div>
        <div class="set-row"><span><b>${esc(t('signOut'))}</b><small>${esc(t('signOutText'))}</small></span><button class="btn btn-soft" type="button" data-auth-signout>${ic('logout')}<span>${esc(t('signOut'))}</span></button></div>
      </div></section>`;
  }

  /* ---------- friends ---------- */
  async function loadFriends() {
    if (A().status !== 'signedIn') return;
    try { F = { ...(await window.pb.friends.list()), loaded: true }; }
    catch (e) { F = { ...F, loaded: true }; if (route.view === 'friends') friendMsg = { kind: 'error', text: e.message }; }
    render();
  }
  const statusText = (p) => (p.state === 'in-game' ? t('playingGame', { g: (game(p.game) && txt(game(p.game)).shortTitle) || p.game || '' }) : p.state === 'online' || p.state === 'away' ? t('online') : t('offlineState'));
  function personRow(p, buttons, sub) {
    return `<div class="friend glass">${avatar(p)}<div class="friend-info"><b>${esc(p.displayName || p.username)}${vcheck(p)}</b><span class="muted">@${esc(p.username)}${sub ? ` · ${sub}` : ''}</span></div><div class="row">${buttons}</div></div>`;
  }
  function viewFriends() {
    const sorted = [...F.friends].sort((x, y) => (x.state === 'offline') - (y.state === 'offline') || x.username.localeCompare(y.username));
    return `<section class="sect friends"><h1>${esc(t('friends'))}</h1>
      <form class="card glass add-friend" data-friend-form><h3>${esc(t('addFriend'))}</h3>
        <div class="add-row"><label class="field grow"><input name="friend" type="text" maxlength="20" spellcheck="false" placeholder="${esc(t('friendPlaceholder'))}" value="${esc(friendVal)}"></label>
        <button class="btn btn-accent" type="submit">${ic('plus')}<span>${esc(t('sendRequest'))}</span></button></div>${msgHtml(friendMsg)}
        <small class="hint">${esc(t('yourUsername', { u: A().username || '' }))}</small></form>
      ${F.incoming.length ? `<h2 class="sub">${esc(t('requests'))} <i class="count">${F.incoming.length}</i></h2>${F.incoming.map((p) => personRow(p,
        `<button class="btn btn-accent" type="button" data-friend-accept="${esc(p.uid)}">${esc(t('accept'))}</button><button class="btn btn-soft" type="button" data-friend-decline="${esc(p.uid)}">${esc(t('decline'))}</button>`, esc(t('wantsToBeFriends')))).join('')}` : ''}
      <h2 class="sub">${esc(t('yourFriends'))}${F.friends.length ? ` <span class="muted">${F.friends.length}</span>` : ''}</h2>
      ${!F.loaded ? `<p class="muted">${esc(t('loading'))}</p>` : sorted.length ? sorted.map((p) => personRow(p,
        `<button class="icon-btn" type="button" data-friend-remove="${esc(p.uid)}" data-name="${esc(p.username)}" title="${esc(t('removeFriend'))}">${ic('x')}</button>`,
        `<span class="dot ${esc(p.state)}"></span>${esc(statusText(p))}`)).join('') : `<p class="muted">${esc(t('noFriends'))}</p>`}
      ${F.outgoing.length ? `<h2 class="sub">${esc(t('sent'))}</h2>${F.outgoing.map((p) => personRow(p,
        `<button class="btn btn-soft" type="button" data-friend-cancel="${esc(p.uid)}">${esc(t('cancelRequest'))}</button>`, esc(t('waitingAnswer')))).join('')}` : ''}
    </section>`;
  }

  function seg(key, options) {
    return `<div class="seg" role="radiogroup">${options.map(([v, label]) => `<button type="button" role="radio" aria-checked="${S.settings[key] === v}" data-set="${key}" data-val="${v}">${esc(label)}</button>`).join('')}</div>`;
  }
  function toggle(key, label, sub) {
    return `<label class="set-row"><span><b>${esc(label)}</b>${sub ? `<small>${esc(sub)}</small>` : ''}</span><input type="checkbox" class="switch" data-toggle="${key}"${S.settings[key] ? ' checked' : ''}></label>`;
  }
  function appUpdateBlock() {
    const u = S.appUpdate || {};
    if (!S.packaged) return `<p class="muted">${esc(t('devBuild'))}</p>`;
    if (u.state === 'available') return `<div class="upd"><span>${esc(t('updateReady', { v: u.latest }))}</span><button class="btn btn-accent" type="button" data-app-update>${ic('update')}<span>${esc(t('updateRestart'))}</span></button></div>`;
    if (u.state === 'downloading') return `<div class="upd"><span>${esc(t('updatingApp'))} ${u.total ? Math.floor((u.done / u.total) * 100) : 0}%</span></div>`;
    return `<div class="upd"><span class="muted">${esc(u.state === 'checking' ? t('checking') : u.state === 'latest' ? t('upToDate') : u.state === 'error' ? t('updateError') : '')}</span><button class="btn btn-soft" type="button" data-check-update>${esc(t('checkUpdates'))}</button></div>`;
  }
  function viewSettings() {
    const P = S.platform;
    return `<section class="sect settings"><h1>${esc(t('settings'))}</h1>
      <div class="card glass"><h3>${esc(t('general'))}</h3>
        <div class="set-row"><span><b>${esc(t('language'))}</b></span>${seg('language', [['en', 'English'], ['sr', 'Srpski']])}</div>
      </div>
      <div class="card glass"><h3>${esc(t('look'))}</h3>
        <div class="set-row"><span><b>${esc(t('appearance'))}</b></span>${seg('theme', [['system', t('themeSystem')], ['light', t('themeLight')], ['dark', t('themeDark')]])}</div>
        ${P === 'macos' ? `<div class="set-row"><span><b>${esc(t('glass'))}</b></span>${seg('glass', [['clear', t('glassClear')], ['tinted', t('glassTinted')], ['solid', t('glassSolid')]])}</div>` : ''}
        ${P === 'windows' ? `<div class="set-row"><span><b>${esc(t('backdrop'))}</b></span>${seg('backdrop', [['mica', t('mica')], ['acrylic', t('acrylic')], ['solid', t('solid')]])}</div>` : ''}
        ${P !== 'linux' ? `<div class="set-row"><span><b>${esc(t('accent'))}</b></span>${seg('accent', [['system', t('accentSystem')], ['brand', t('accentBrand')]])}</div>` : ''}
      </div>
      <div class="card glass"><h3>${esc(t('gamesSection'))}</h3>
        <div class="set-row"><span><b>${esc(t('gamesFolder'))}</b><small class="path">${esc(S.settings.libraryDir)}</small></span><button class="btn btn-soft" type="button" data-folder>${esc(t('change'))}</button></div>
        ${toggle('autoUpdateGames', t('autoUpdate'), t('autoUpdateSub'))}
        ${toggle('desktopShortcut', t('newDesktop'))}
        ${P !== 'macos' ? toggle('menuShortcut', t('newMenu')) : ''}
        ${toggle('hideWhilePlaying', t('hideWhilePlaying'))}
      </div>
      <div class="card glass"><h3>${esc(t('app'))}</h3>
        <div class="set-row"><span><b>PB Studios</b><small>${esc(t('appVersion', { v: S.appVersion }))}</small></span><button class="link" type="button" data-web="https://pbstudios.web.app/app/">${ic('globe')}<span>${esc(t('website2'))}</span></button></div>
        ${appUpdateBlock()}
      </div>
    </section>`;
  }

  /* ---------- sidebar ---------- */
  function renderSide() {
    const updates = Object.keys(S.installs).filter(hasUpdate).length;
    const dl = (S.job ? 1 : 0) + S.queue.length;
    const items = [['store', t('store')], ['library', t('library'), updates], ['trophies', t('trophies')], ['friends', t('friends'), F.incoming.length], ['downloads', t('downloads'), dl], ['settings', t('settings')]];
    const cur = route.view === 'game' ? 'store' : route.view;
    $('#nav').innerHTML = items.map(([v, label, n]) => `<button type="button" data-view="${v}" class="${cur === v ? 'on' : ''}">${ic(v)}<span>${esc(label)}</span>${n ? `<i class="count${v === 'downloads' && S.job ? ' ring' : ''}">${n}</i>` : ''}</button>`).join('');
    const u = S.appUpdate || {};
    const a = A();
    $('#side-foot').innerHTML = `${a.status === 'signedIn' ? `<button class="me${route.view === 'account' ? ' on' : ''}" type="button" data-view="account">${avatar(a)}<span><b>${esc(a.displayName || a.username)}</b><small>${esc(money(a.credits))}${a.offline ? ' · ' + esc(t('offlineState')) : ''}</small></span></button>` : ''}
      ${u.state === 'available' ? `<button class="upd-pill" type="button" data-app-update>${ic('update')}<span><b>${esc(t('updateRestart'))}</b><small>${esc(t('updateReady', { v: u.latest }))}</small></span></button>` : ''}
      ${u.state === 'downloading' ? `<div class="upd-pill"><span><b>${esc(t('updatingApp'))}</b><small>${u.total ? Math.floor((u.done / u.total) * 100) : 0}%</small></span></div>` : ''}
      ${!S.online ? `<p class="offline">${esc(t('offline'))}</p>` : ''}
      <span class="ver">PB Studios ${esc(S.appVersion)}</span>`;
  }

  /* ---------- render ---------- */
  function signature() {
    const j = S.job;
    return JSON.stringify([route, query, S.settings, S.installs, Object.keys(S.versions).map((k) => S.versions[k].length + (S.versions[k][0] || {}).version), S.queue, j && [j.slug, j.phase === 'install'], S.running, S.appUpdate && [S.appUpdate.state, S.appUpdate.state === 'downloading' ? Math.floor((S.appUpdate.done / (S.appUpdate.total || 1)) * 50) : 0], S.catalog.generated, S.online, S.accent, S.dark, S.trophies, S.account, F, friendMsg]);
  }
  function applyLook() {
    const h = document.documentElement;
    h.dataset.os = S.platform;
    h.dataset.theme = S.dark ? 'dark' : 'light';
    h.dataset.glass = S.settings.glass;
    h.dataset.backdrop = S.settings.backdrop;
    h.lang = lang();
    h.style.setProperty('--accent', S.accent);
    $('#q').placeholder = t('search');
    const skip = $('#intro-skip'); if (skip) skip.textContent = t('skip');
    $('#back').innerHTML = ic('back');
    $('#back').title = t('back');
    $('#back').hidden = route.view !== 'game';
  }
  function render(force) {
    if (!S) return;
    renderAuth();
    renderBuy();
    const sig = signature();
    if (!force && sig === lastSig) { updateProgress(); return; }
    lastSig = sig;
    applyLook();
    renderSide();
    const v = $('#view');
    const scroll = v.scrollTop;
    v.innerHTML = ({ store: viewStore, game: viewGame, library: viewLibrary, trophies: viewTrophies, downloads: viewDownloads, settings: viewSettings, friends: viewFriends, account: A().status === 'signedIn' ? viewAccount : viewStore }[route.view] || viewStore)();
    v.dataset.view = route.view;
    if (!force) v.scrollTop = scroll;
    updateProgress();
  }

  /* ---------- events ---------- */
  document.addEventListener('click', (e) => {
    const b = e.target.closest('button, [data-open]');
    if (!b) return;
    const d = b.dataset;
    if (d.buyClose !== undefined) { buy = null; renderBuy(); if (!d.install) return; }
    if (d.turnTo !== undefined) { turnAt = Number(d.turnTo); showTurn(); startTurns(); }
    else if (d.authView) { authView = d.authView; authMsg = null; renderAuth(); }
    else if (d.authGoogle !== undefined) authRun(() => window.pb.account.google());
    else if (d.authGoogleCancel !== undefined) window.pb.account.cancelGoogle();
    else if (d.authCodeCancel !== undefined) { authMsg = null; authVals.code = ""; window.pb.account.cancelCode(); }
    else if (d.authSignout !== undefined) { authView = 'signin'; authMsg = null; F = { friends: [], incoming: [], outgoing: [], loaded: false }; route = { view: 'store' }; act(() => window.pb.account.signOut()); }
    else if (d.acctResend !== undefined) act(async () => { await window.pb.account.resendVerify(); toast('ok', t('sentCheckInbox')); });
    else if (d.acctReload !== undefined) act(async () => { await window.pb.account.reload(); if (!A().emailVerified) toast('error', t('notVerifiedYet')); });
    else if (d.acctWeb !== undefined) act(() => window.pb.account.openWeb());
    else if (d.buyGame) { buy = { slug: d.buyGame }; renderBuy(); }
    else if (d.buyYes !== undefined) {
      if (!buy || buy.busy) return;
      const b = buy;
      b.busy = true; renderBuy();
      act(() => window.pb.account.buyGame(b.slug, priceOf(b.slug))).finally(() => { b.busy = false; renderBuy(); });
    }
    else if (d.buyPack) act(async () => { if (buy) { buy.waiting = true; renderBuy(); } await window.pb.account.buyCredits(Number(d.buyPack)); toast('ok', d.typeIn ? t('buyOpenedType', { n: d.typeIn }) : t('buyOpened')); });
    else if (d.friendAccept) act(async () => { await window.pb.friends.accept(d.friendAccept); await loadFriends(); });
    else if (d.friendDecline) act(async () => { await window.pb.friends.decline(d.friendDecline); await loadFriends(); });
    else if (d.friendCancel) act(async () => { await window.pb.friends.cancel(d.friendCancel); await loadFriends(); });
    else if (d.friendRemove) { if (confirm(t('removeConfirm', { u: d.name }))) act(async () => { await window.pb.friends.remove(d.friendRemove); await loadFriends(); }); }
    else if (d.trophies !== undefined) go({ view: 'trophies', slug: d.trophies }, route.view !== 'trophies');
    else if (d.view) { go({ view: d.view }); if (d.view === 'friends') { friendMsg = null; loadFriends(); } }
    else if (d.go) go({ view: d.go });
    else if (d.open) go({ view: 'game', slug: d.open });
    else if (d.install) act(() => window.pb.install(d.install, d.version));
    else if (d.play) act(() => window.pb.play(d.play));
    else if (d.cancel) act(() => window.pb.cancel(d.cancel));
    else if (d.web) act(() => window.pb.openExternal(d.web));
    else if (d.set) act(() => window.pb.set({ [d.set]: d.val }));
    else if (d.folder !== undefined) act(() => window.pb.chooseFolder());
    else if (d.appUpdate !== undefined) act(() => window.pb.applyAppUpdate());
    else if (d.checkUpdate !== undefined) act(() => window.pb.checkAppUpdate());
    else if (d.shot !== undefined) { const g = game(route.slug); if (g) openShot(g, +d.shot); }
    else if (d.manage) {
      const slug = d.manage, r = rec(slug);
      openMenu(b, [
        { icon: 'folder', label: t('openFolder'), run: () => act(() => window.pb.openFolder(slug)) },
        { icon: 'desktop', label: t('desktopIcon'), on: !!r.desktop, run: () => act(() => window.pb.shortcut(slug, 'desktop', !r.desktop)) },
        ...(S.platform === 'macos' ? [] : [{ icon: 'menu', label: t('menuEntry'), on: !!r.menu, run: () => act(() => window.pb.shortcut(slug, 'menu', !r.menu)) }]),
        { icon: 'wrench', label: t('repair'), run: () => act(() => window.pb.repair(slug)) },
        '-',
        { icon: 'trash', label: t('uninstall'), danger: true, run: () => act(() => window.pb.uninstall(slug)) },
      ]);
    }
  });
  document.addEventListener('change', (e) => {
    const el = e.target;
    if (el.dataset.versionPick) { route = { ...route, version: el.value }; render(true); }
    if (el.dataset.toggle) act(() => window.pb.set({ [el.dataset.toggle]: el.checked }));
  });
  document.addEventListener('input', (e) => {
    const el = e.target;
    if (el.closest('#auth') && el.name) authVals[el.name] = el.value;
    if (el.name === 'friend') friendVal = el.value;
  });
  document.addEventListener('submit', (e) => {
    e.preventDefault();
    const f = e.target;
    const v = (n) => (f.elements[n] ? f.elements[n].value : '');
    const kind = f.dataset.authForm;
    if (kind === 'signin') authRun(() => window.pb.account.signIn(v('email'), v('password')));
    else if (kind === 'signup') authRun(() => window.pb.account.signUp(v('username'), v('email'), v('password'), v('password2')));
    else if (kind === 'reset') authRun(() => window.pb.account.reset(v('email')), t('resetSent'));
    else if (kind === 'code') authRun(() => window.pb.account.code(v('code')).finally(() => { authVals.code = ''; }));
    else if (kind === 'username') authRun(() => window.pb.account.chooseUsername(v('username')));
    else if (f.dataset.friendForm !== undefined) {
      const name = v('friend').trim();
      if (!name) return;
      window.pb.friends.add(name)
        .then(() => { friendVal = ''; friendMsg = { kind: 'ok', text: t('requestSent', { u: name }) }; return loadFriends(); })
        .catch((err) => { friendMsg = { kind: 'error', text: err.message }; render(); });
    }
  });
  // Friend requests and online status refresh by themselves.
  setInterval(() => { if (A().status === 'signedIn' && (route.view === 'friends' || document.hasFocus())) loadFriends(); }, 30000);
  window.addEventListener('focus', () => { if (A().status === 'signedIn') loadFriends(); });
  $('#back').addEventListener('click', goBack);
  $('#q').addEventListener('input', (e) => { query = e.target.value.trim().toLowerCase(); if (!['store', 'library'].includes(route.view)) route = { view: 'store' }; render(); });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { if (!$('#menu').hidden) $('#menu').hidden = true; else if (buy) { buy = null; renderBuy(); } else if ($('.lightbox')) $('.lightbox').remove(); else if (route.view === 'game') goBack(); }
    if ((e.metaKey || e.ctrlKey) && e.key === 'f') { e.preventDefault(); $('#q').focus(); }
  });

  function openShot(g, i) {
    const box = document.createElement('div');
    box.className = 'lightbox';
    const show = () => { box.innerHTML = `<img src="${esc(g.screens[i].full)}" alt=""><button class="icon-btn lb-x" type="button">${ic('x')}</button>`; };
    show();
    box.addEventListener('click', (e) => { if (e.target.closest('.lb-x') || e.target === box) box.remove(); else { i = (i + 1) % g.screens.length; show(); } });
    document.body.appendChild(box);
  }

  /* ---------- intro: plays every time the app starts ---------- */
  function intro() {
    const box = $('#intro'), v = $('#intro-video');
    let done = false;
    const end = () => {
      if (done) return;
      done = true;
      box.classList.add('out');
      document.body.classList.add('ready');
      window.pb.introDone();
      setTimeout(() => { box.remove(); }, 700);
    };
    v.addEventListener('ended', end);
    v.addEventListener('error', end);
    box.addEventListener('click', end);
    document.addEventListener('keydown', function k(e) { if (['Escape', 'Enter', ' '].includes(e.key)) { end(); document.removeEventListener('keydown', k); } });
    v.play().catch(() => { v.muted = true; v.play().catch(end); });
    setTimeout(end, 9000);
  }

  /* ---------- start ---------- */
  window.pb.onState((s) => {
    const was = S && S.account && S.account.status;
    S = s;
    (s.notices || []).forEach((n) => toast(n.kind === 'error-quiet' ? 'error' : n.kind, n.text));
    if (s.account && s.account.status === 'signedIn' && was !== 'signedIn') { authVals.password = authVals.password2 = ''; loadFriends(); }
    render();
  });
  window.pb.onNavigate((n) => go(n.view === 'game' ? { view: 'game', slug: n.slug } : { view: n.view }));
  intro();
  startTurns();
  window.pb.state().then((s) => { S = s; render(true); window.pb.ready(); });
})();
