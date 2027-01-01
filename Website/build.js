#!/usr/bin/env node
/*
 * PB Studios website generator. No dependencies: `node build.js` turns src/ into dist/.
 *
 *   src/data/site.json   studio name, URL, teasers, social links
 *   src/data/games.json  every game (add a new object to add a game page)
 *   src/data/news.json   news posts, newest first
 *   src/assets/          css, js, images (copied as-is)
 *
 * Every page is plain HTML with its own title, description, canonical URL, Open Graph
 * card and JSON-LD, so search engines can read everything without running JavaScript.
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = __dirname;
const SRC = path.join(ROOT, 'src');
const DIST = path.join(ROOT, 'dist');
const readJSON = (f) => JSON.parse(fs.readFileSync(path.join(SRC, 'data', f), 'utf8'));
const site = readJSON('site.json');
const games = readJSON('games.json');
const news = readJSON('news.json');
const SR = readJSON('sr.json');
const TODAY = new Date().toISOString().slice(0, 10);

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const abs = (p) => site.url + p;
const hashOf = (file) => crypto.createHash('sha1').update(fs.readFileSync(file)).digest('hex').slice(0, 10);
const CSSV = hashOf(path.join(SRC, 'assets/css/site.css'));
const JSV = hashOf(path.join(SRC, 'assets/js/site.js'));
const VRV = hashOf(path.join(SRC, 'assets/js/run-for-life-2d.js'));
const fmtDate = (d) => new Date(d + 'T12:00:00Z').toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' });
const released = (g) => g.status === 'released';
// Every game counts the same: no main game. Lists go newest first and the big pictures take turns.
const shelf = [...games].sort((x, y) => String(y.releaseDate || '').localeCompare(String(x.releaseDate || '')));
// A paid game: "priceCents" and "paidAssets" (locked files, only the PB Studios App opens them) instead of "assets".
const paid = (g) => g.priceCents > 0;
const osesOf = (g) => Object.keys(g.paidAssets || g.assets);
// "Latest" on GitHub is always Run For Life I, so a game with its own tagPrefix names its version.
const dlUrl = (g, os) => (g.tagPrefix ? `https://github.com/${g.repo}/releases/download/${g.tagPrefix}${g.version}/${g.assets[os]}` : `https://github.com/${g.repo}/releases/latest/download/${g.assets[os]}`);
const OS_NAMES = { windows: 'Windows', macos: 'macOS', linux: 'Linux' };
const fmtSize = (b) => (b > 1e9 ? (b / 1e9).toFixed(1) + ' GB' : Math.round(b / 1e6) + ' MB');
const semverCmp = (a, b) => {
  const pa = String(a).split('.').map(Number), pb = String(b).split('.').map(Number);
  for (let i = 0; i < 3; i++) if ((pa[i] || 0) !== (pb[i] || 0)) return (pa[i] || 0) - (pb[i] || 0);
  return 0;
};

/* ---------- versions (GitHub releases) ----------
   Every game version is a GitHub release tagged vX.Y.Z (or tagPrefix + X.Y.Z); the PB Studios App is released in
   site.app.repo with tags app-vX.Y.Z. They are read at build time (cached in .cache/ for offline
   builds); site.js and the app read them again live, so a new release shows up without a deploy. */
const CACHE = path.join(ROOT, '.cache');
const LAUNCHER = path.join(ROOT, '..', 'App');
const RELEASES = {};
async function fetchReleases(repo) {
  const file = path.join(CACHE, 'releases-' + repo.replace(/\W+/g, '_') + '.json');
  try {
    const headers = { Accept: 'application/vnd.github+json', 'User-Agent': 'pbstudios-site-build' };
    if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
    const r = await fetch(`https://api.github.com/repos/${repo}/releases?per_page=100`, { headers, signal: AbortSignal.timeout(15000) });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    const list = (await r.json()).map((x) => ({
      tag_name: x.tag_name, draft: x.draft, prerelease: x.prerelease, published_at: x.published_at,
      assets: (x.assets || []).map((a) => ({ name: a.name, size: a.size, digest: a.digest || '', browser_download_url: a.browser_download_url })),
    }));
    fs.mkdirSync(CACHE, { recursive: true });
    fs.writeFileSync(file, JSON.stringify(list));
    return list;
  } catch (e) {
    console.warn(`Could not read releases of ${repo} (${e.message}); using the cached copy.`);
    try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return []; }
  }
}

function gameVersions(g) {
  const prefix = g.tagPrefix || 'v';
  const re = new RegExp(`^${prefix}(\\d+\\.\\d+\\.\\d+)$`);
  let list = (RELEASES[g.repo] || []).filter((r) => !r.draft && !r.prerelease && re.test(r.tag_name)).map((r) => {
    const files = {};
    for (const [os, name] of Object.entries(g.paidAssets || g.assets)) {
      const a = r.assets.find((x) => x.name === name);
      if (a) files[os] = { url: a.browser_download_url, size: a.size, ...(g.paidAssets ? { locked: true } : {}), ...(a.digest.startsWith('sha256:') ? { sha256: a.digest.slice(7) } : {}) };
    }
    return { version: r.tag_name.slice(prefix.length), tag: r.tag_name, date: (r.published_at || '').slice(0, 10), files };
  }).filter((v) => Object.keys(v.files).length);
  list.sort((a, b) => semverCmp(b.version, a.version));
  if (!list.length && released(g) && g.version && !paid(g)) {
    list = [{ version: g.version, tag: prefix + g.version, date: g.releaseDate || '',
      files: Object.fromEntries(Object.entries(g.assets).map(([os, f]) => [os, { url: `https://github.com/${g.repo}/releases/download/${prefix}${g.version}/${f}` }])) }];
  }
  return list;
}

function appRelease() {
  const A = site.app;
  const list = (RELEASES[A.repo] || []).filter((r) => !r.draft && !r.prerelease && r.tag_name.startsWith(A.tagPrefix))
    .map((r) => ({ version: r.tag_name.slice(A.tagPrefix.length), date: (r.published_at || '').slice(0, 10), assets: r.assets }))
    .sort((a, b) => semverCmp(b.version, a.version));
  let local = '1.0.0';
  try { local = JSON.parse(fs.readFileSync(path.join(LAUNCHER, 'package.json'), 'utf8')).version; } catch { /* no app folder */ }
  const top = list[0];
  const version = top ? top.version : local;
  const files = {};
  for (const [k, name] of Object.entries(A.assets)) {
    const a = top && top.assets.find((x) => x.name === name);
    files[k] = { url: `https://github.com/${A.repo}/releases/download/${A.tagPrefix}${version}/${name}`, size: a ? a.size : 0, ...(a && a.digest.startsWith('sha256:') ? { sha256: a.digest.slice(7) } : {}) };
  }
  return { version, date: top ? top.date : '', files };
}

/* ---------- icons ---------- */
const I = {
  windows: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M3 5.1 10.4 4v7.2H3zm8.4-1.2L21 2.5v8.7h-9.6zM3 12.6h7.4v7.3L3 18.9zm8.4 0H21v8.9l-9.6-1.4z"/></svg>',
  macos: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M16.4 12.7c0-2.4 2-3.6 2.1-3.7-1.1-1.7-2.9-1.9-3.5-1.9-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8-1.6 0-3.1 1-4 2.4-1.7 3-.4 7.4 1.2 9.8.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.1-.8 1.5 0 1.9.8 3.2.8 1.3 0 2.1-1.2 2.9-2.4.9-1.4 1.3-2.7 1.3-2.8 0 0-2.4-1-2.4-3.9zM14 5.5c.7-.8 1.1-1.9 1-3-1 0-2.1.7-2.8 1.5-.6.7-1.2 1.8-1 2.9 1 .1 2.1-.6 2.8-1.4z"/></svg>',
  linux: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" fill-rule="evenodd" d="M12 2c-2.8 0-4.5 2.3-4.5 5.2 0 1.3.3 2.2-.6 3.6C5.5 13 4 15.2 4 17.6c0 1.2.5 2 1.3 2.5l-.7 1.4c-.2.5.2 1 .7 1h3.2c.4 0 .7-.2.9-.5l.4-.7c.7.2 1.4.3 2.2.3s1.5-.1 2.2-.3l.4.7c.2.3.5.5.9.5h3.2c.5 0 .9-.5.7-1l-.7-1.4c.8-.5 1.3-1.3 1.3-2.5 0-2.4-1.5-4.6-2.9-6.8-.9-1.4-.6-2.3-.6-3.6C16.5 4.3 14.8 2 12 2zm0 9c-2 0-3.5 2.6-3.5 5.5S10 20 12 20s3.5-.6 3.5-3.5S14 11 12 11zM10.3 6a.9.9 0 1 0 0 1.8.9.9 0 0 0 0-1.8zm3.4 0a.9.9 0 1 0 0 1.8.9.9 0 0 0 0-1.8z"/></svg>',
  search: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="m20 20-4.2-4.2M17 10.5a6.5 6.5 0 1 1-13 0 6.5 6.5 0 0 1 13 0z"/></svg>',
  menu: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M4 7h16M4 12h16M4 17h16"/></svg>',
  download: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="M12 3v12m0 0 5-5m-5 5-5-5M4 19h16"/></svg>',
  arrow: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="M5 12h14m-6-6 6 6-6 6"/></svg>',
  prev: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" d="m15 5-7 7 7 7"/></svg>',
  next: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" d="m9 5 7 7-7 7"/></svg>',
  share: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M12 3v12M8 7l4-4 4 4M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7"/></svg>',
  github: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 2a10 10 0 0 0-3.2 19.5c.5.1.7-.2.7-.5v-1.7c-2.8.6-3.4-1.3-3.4-1.3-.4-1.2-1.1-1.5-1.1-1.5-.9-.6.1-.6.1-.6 1 .1 1.5 1 1.5 1 .9 1.6 2.4 1.1 2.9.8.1-.7.4-1.1.6-1.3-2.2-.3-4.6-1.1-4.6-5 0-1.1.4-2 1-2.7-.1-.3-.4-1.3.1-2.7 0 0 .8-.3 2.7 1a9.4 9.4 0 0 1 5 0c1.9-1.3 2.7-1 2.7-1 .5 1.4.2 2.4.1 2.7.6.7 1 1.6 1 2.7 0 3.9-2.3 4.7-4.6 5 .4.3.7.9.7 1.9V21c0 .3.2.6.7.5A10 10 0 0 0 12 2z"/></svg>',
  weapon: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="m4 20 8-8m2-6 4 4m-6-2 6-6 2 2-6 6m-8 6 2 2"/></svg>',
  coop: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zm-6 9c0-3.3 2.7-6 6-6s6 2.7 6 6m1.5-9.5a2.5 2.5 0 1 0 0-5M18 14c1.8.6 3 2.4 3 4.5"/></svg>',
  sword: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M14.5 17.5 3 6V3h3l11.5 11.5M13 19l6-6m-3 3 4 4m-1-5 2 2"/></svg>',
  heart: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M12 20s-7-4.4-9-9c-1.3-3 .8-6.5 4.2-6.5 2 0 3.5 1.2 4.8 3 1.3-1.8 2.8-3 4.8-3 3.4 0 5.5 3.5 4.2 6.5-2 4.6-9 9-9 9z"/></svg>',
  shrine: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M12 3c1.5 2.2 3 3.6 3 5.5a3 3 0 0 1-6 0C9 6.6 10.5 5.2 12 3zM5 21h14M7 21v-5h10v5M4 16h16"/></svg>',
  puzzle: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M10 4a2 2 0 1 1 4 0v2h4v4h-2a2 2 0 1 0 0 4h2v4h-4v-2a2 2 0 1 0-4 0v2H6v-4h2a2 2 0 1 0 0-4H6V6h4z"/></svg>',
  skull: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M12 3a8 8 0 0 0-5 14.2V21h10v-3.8A8 8 0 0 0 12 3zm-3 9.5a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3zm6 0a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3zM10 21v-2m4 2v-2"/></svg>',
  settings: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M4 7h10m4 0h2M4 17h4m4 0h8M16 5v4M10 15v4"/></svg>',
  pb: '<img class="pb-ic" src="/assets/brand/pb-mark.svg" width="22" height="22" alt="">',
  update: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M20 12a8 8 0 1 1-2.3-5.6M20 4v4.5h-4.5"/></svg>',
  versions: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M12 7v5l3 2M4 12a8 8 0 1 0 2.3-5.6M4 4v4.5h4.5"/></svg>',
  shortcut: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M4 5h16v11H4zM9 20h6M12 16v4"/></svg>',
  lang: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M4 5h9M8.5 3v2M6 5c.8 3.4 3 6 6 7.5M11 5c-.8 3.6-3.4 6.6-7 8M13 21l4-9 4 9m-6.8-3h5.6"/></svg>',
  google: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22.6 12.3c0-.8-.1-1.5-.2-2.3H12v4.3h6a5.1 5.1 0 0 1-2.2 3.4v2.8h3.6c2-1.9 3.2-4.7 3.2-8.2z"/><path fill="#34A853" d="M12 23c3 0 5.5-1 7.4-2.7l-3.6-2.8c-1 .7-2.3 1.1-3.8 1.1-2.9 0-5.4-2-6.3-4.6H2v2.9A11 11 0 0 0 12 23z"/><path fill="#FBBC05" d="M5.7 14a6.6 6.6 0 0 1 0-4.2V7H2a11 11 0 0 0 0 9.9z"/><path fill="#EA4335" d="M12 5.4c1.6 0 3.1.6 4.3 1.7l3.2-3.2A11 11 0 0 0 2 7l3.7 2.9C6.6 7.3 9.1 5.4 12 5.4z"/></svg>',
  discord: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M20.317 4.3698a19.7913 19.7913 0 00-4.8851-1.5152.0741.0741 0 00-.0785.0371c-.211.3753-.4447.8648-.6083 1.2495-1.8447-.2762-3.68-.2762-5.4868 0-.1636-.3933-.4058-.8742-.6177-1.2495a.077.077 0 00-.0785-.037 19.7363 19.7363 0 00-4.8852 1.515.0699.0699 0 00-.0321.0277C.5334 9.0458-.319 13.5799.0992 18.0578a.0824.0824 0 00.0312.0561c2.0528 1.5076 4.0413 2.4228 5.9929 3.0294a.0777.0777 0 00.0842-.0276c.4616-.6304.8731-1.2952 1.226-1.9942a.076.076 0 00-.0416-.1057c-.6528-.2476-1.2743-.5495-1.8722-.8923a.077.077 0 01-.0076-.1277c.1258-.0943.2517-.1923.3718-.2914a.0743.0743 0 01.0776-.0105c3.9278 1.7933 8.18 1.7933 12.0614 0a.0739.0739 0 01.0785.0095c.1202.099.246.1981.3728.2924a.077.077 0 01-.0066.1276 12.2986 12.2986 0 01-1.873.8914.0766.0766 0 00-.0407.1067c.3604.698.7719 1.3628 1.225 1.9932a.076.076 0 00.0842.0286c1.961-.6067 3.9495-1.5219 6.0023-3.0294a.077.077 0 00.0313-.0552c.5004-5.177-.8382-9.6739-3.5485-13.6604a.061.061 0 00-.0312-.0286zM8.02 15.3312c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9555-2.4189 2.157-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.9555 2.4189-2.1569 2.4189zm7.9748 0c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9554-2.4189 2.1569-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.946 2.4189-2.1568 2.4189Z"/></svg>',
  lock: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3"/></svg>',
  user: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm-7 8c.8-3.4 3.6-5.5 7-5.5s6.2 2.1 7 5.5"/></svg>',
  glass: '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M4 8a4 4 0 0 1 4-4h8a4 4 0 0 1 4 4v8a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4z"/><path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M8 9c1-1.3 2.3-2 4-2"/></svg>',
};
const platformIcons = (list) => `<span class="plats">${list.map((os) => `<span class="plat" title="${OS_NAMES[os]}">${I[os]}<span class="sr">${OS_NAMES[os]}</span></span>`).join('')}</span>`;

/* ---------- shared pieces ---------- */
const NAV = [['/games/', 'Games'], ['/app/', 'App'], ['/news/', 'News'], ['/about/', 'About'], ['/press/', 'Press']];

function header(active, p) {
  return `<header class="topbar">
  <div class="topbar-in wrap">
    <a class="brand" href="/" aria-label="PB Studios home"><img src="/assets/brand/pb-mark.svg" width="34" height="34" alt=""><span class="brand-word"><b>PB</b>STUDIOS</span></a>
    <nav class="mainnav" id="mainnav" aria-label="Main">
      ${NAV.map(([href, label]) => `<a href="${href}"${active === href ? ' aria-current="page"' : ''}>${label}</a>`).join('\n      ')}
    </nav>
    <a class="langsw" href="/sr${p === '/404.html' ? '/' : p}" hreflang="sr" lang="sr" title="Srpski">SR</a>
    <a class="acctbtn" href="/login/" data-acct title="Sign in">${I.user}<span data-acct-name>Sign in</span></a>
    <button class="navtoggle" type="button" aria-label="Menu" aria-expanded="false" aria-controls="mainnav">${I.menu}</button>
  </div>
</header>`;
}

const KOFI = 'https://ko-fi.com/pb_studios';
/* Shown on the home and About pages when site.json has a Discord link. */
function discordBox() {
  if (!site.social.discord) return '';
  return `<div class="tipbox discordbox"><div><h2>Join our Discord server for support and giveaways</h2><p>Ask for help, tell us about bugs and hear about giveaways.</p></div><a class="btn btn-discord" href="${esc(site.social.discord)}" rel="noopener" target="_blank">${I.discord}<span>Join our Discord</span></a></div>`;
}
const SOCIAL_NAMES = { github: 'GitHub', youtube: 'YouTube', tiktok: 'TikTok', x: 'X', discord: 'Discord' };
function footer() {
  const socials = Object.entries(site.social).filter(([, url]) => url);
  return `<footer class="footer">
  <div class="wrap">
    <div class="footer-top">
      <div class="footer-brand">
        <a class="brand" href="/" aria-label="PB Studios home"><img src="/assets/brand/pb-mark.svg" width="40" height="40" alt="" loading="lazy"><span class="brand-word"><b>PB</b>STUDIOS</span></a>
        <p>${esc(site.tagline)} Games for Windows, macOS and Linux.</p>
        ${socials.length ? `<div class="socials">${socials.map(([k, url]) => `<a href="${esc(url)}" rel="noopener" target="_blank">${esc(SOCIAL_NAMES[k] || k)}</a>`).join('')}</div>` : ''}
      </div>
      <nav class="footer-cols" aria-label="Footer">
        <div><h2>Games</h2>${games.map((g) => `<a href="/games/${g.slug}/">${esc(g.shortTitle)}</a>`).join('')}<a href="/run/for/life/2d/">Run For Life 2D</a><a href="/games/">All games</a></div>
        <div><h2>Studio</h2><a href="/app/">PB Studios App</a><a href="/about/">About PB Studios</a><a href="/news/">News</a><a href="/press/">Press kit</a><a href="${KOFI}" rel="noopener" target="_blank">Tip us on Ko-fi</a></div>
        <div><h2>Help</h2>${games.map((g) => `<a href="/games/${g.slug}/#requirements">${esc(g.shortTitle)} requirements</a><a href="/games/${g.slug}/#faq">${esc(g.shortTitle)} FAQ</a>`).join('')}</div>
      </nav>
    </div>
    <div class="footer-bottom">
      <span>© ${new Date().getFullYear()} PB Studios. All rights reserved.</span>
      <span>All trademarks are property of their respective owners.</span>
      <a href="#top" class="totop">Back to top ↑</a>
    </div>
  </div>
</footer>`;
}

const ldOrg = () => ({
  '@type': 'Organization',
  '@id': abs('/#organization'),
  name: site.name,
  url: abs('/'),
  logo: { '@type': 'ImageObject', url: abs('/assets/brand/icon-512-raw.png'), width: 512, height: 512 },
  description: site.description,
  foundingDate: site.founded,
  ...(Object.values(site.social).some(Boolean) ? { sameAs: Object.values(site.social).filter(Boolean) } : {}),
});

const ldBreadcrumbs = (items) => ({
  '@type': 'BreadcrumbList',
  itemListElement: items.map(([name, p], i) => ({ '@type': 'ListItem', position: i + 1, name, item: abs(p) })),
});

function layout({ path: p, title, description, image, imageAlt, ogType = 'website', jsonld = [], preload = '', body, active }) {
  const url = abs(p);
  const img = abs(image || '/assets/brand/og-home.jpg');
  const graph = { '@context': 'https://schema.org', '@graph': [ldOrg(), ...jsonld] };
  return `<!doctype html>
<html lang="en" id="top">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="description" content="${esc(description)}">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="en" href="${url}">
<link rel="alternate" hreflang="sr" href="${abs('/sr' + p)}">
<link rel="alternate" hreflang="x-default" href="${url}">
<meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1">
<meta name="author" content="PB Studios">
<meta name="theme-color" content="#1a0e0a">
<meta name="color-scheme" content="dark">
<meta property="og:type" content="${ogType}">
<meta property="og:site_name" content="PB Studios">
<meta property="og:locale" content="en_US">
<meta property="og:locale:alternate" content="sr_RS">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(description)}">
<meta property="og:url" content="${url}">
<meta property="og:image" content="${img}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="${esc(imageAlt || title)}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${esc(title)}">
<meta name="twitter:description" content="${esc(description)}">
<meta name="twitter:image" content="${img}">
<link rel="icon" href="/assets/brand/pb-mark.svg" type="image/svg+xml">
<link rel="icon" href="/assets/brand/favicon-48.png" sizes="48x48" type="image/png">
<link rel="icon" href="/assets/brand/favicon-32.png" sizes="32x32" type="image/png">
<link rel="apple-touch-icon" href="/assets/brand/apple-touch-icon.png">
<link rel="manifest" href="/site.webmanifest">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Alegreya+Sans:ital,wght@0,400;0,500;0,700;0,800;1,500&family=Big+Shoulders+Display:wght@800&display=swap">
<link rel="stylesheet" href="/assets/css/site.css?v=${CSSV}">
${preload}<script type="application/ld+json">${JSON.stringify(graph).replace(/</g, '\\u003c')}</script>
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
${header(active, p)}
<main id="main">
${body}
</main>
${footer()}
<script src="/assets/js/site.js?v=${JSV}" defer></script>
</body>
</html>
`;
}

/* ---------- components ---------- */
function statusBadge(g) {
  return released(g) ? `<span class="price">${esc(g.price)}</span>` : `<span class="badge soon">Coming soon</span>`;
}

function capsule(g, lazy = true) {
  const tags = [...g.genres, ...g.features].join(' ');
  return `<a class="cap" href="/games/${g.slug}/" data-search="${esc((g.title + ' ' + tags).toLowerCase())}" data-tags="${esc(tags.toLowerCase())}">
  <span class="cap-img"><img src="${g.images.capsule}" width="600" height="800" alt="${esc(g.title)} cover art"${lazy ? ' loading="lazy"' : ''}></span>
  <span class="cap-kind">${esc(g.kind)}</span>
  <span class="cap-title">${esc(g.shortTitle)}</span>
  <span class="cap-foot">${statusBadge(g)}${platformIcons(osesOf(g))}</span>
</a>`;
}

/* Games that run on the website itself, with nothing to download. */
const BROWSER_GAME = {
  title: 'Run For Life 2D', page: '/run/for/life/2d/', hero: '/assets/games/run-for-life-2d/cover.webp', flip: true, releaseDate: '2026-12-29',
  tagline: 'One lantern. The dark is right behind you.',
  summary: 'A small free game right in your browser. Stefan and Luka share one lantern, and the dark is right behind them. Alone or two on one screen, on a computer or a phone.',
  facts: 'In your browser. One or two players. In English and Serbian.',
  button: 'Play now', more: ['/games/', 'All games'],
  home: { title: 'Got five minutes?', image: '/assets/games/run-for-life-2d/cover.webp', alt: 'Run For Life 2D: Stefan and Luka run through a dark cave with a lantern', color: '#17414f',
    text: "Stefan and Luka share one lantern. When one of them falls, jump and catch his light before the ring runs out." },
};
function browserCard() {
  const tags = 'action single player local co-op browser games 2d';
  return `<a class="cap" href="/run/for/life/2d/" data-search="run for life 2d ${tags}" data-tags="${tags}">
  <span class="cap-img"><img src="/assets/games/run-for-life-2d/capsule.webp" width="600" height="800" alt="Run For Life 2D cover art"></span>
  <span class="cap-kind">Browser game</span>
  <span class="cap-title">Run For Life 2D</span>
  <span class="cap-foot"><span class="price">Free</span><span class="badge kind">Play now</span></span>
</a>`;
}

function teaserCard(t) {
  return `<div class="cap teaser" data-search="${esc(t.title.toLowerCase())}" data-tags="">
  <span class="cap-img"><img src="${t.image}" width="600" height="800" alt="${esc(t.alt)}" loading="lazy"></span>
  <span class="cap-kind">${esc(t.kind)}</span>
  <span class="cap-title">${esc(t.title)}</span>
  <span class="cap-foot"><span class="badge dev">${esc(t.status)}</span></span>
</div>`;
}

/* The download box. Its state is rendered here for search engines and first paint;
   site.js then checks GitHub for a published release and picks the visitor's OS. */
function downloadBox(g) {
  const oses = Object.keys(g.assets);
  const rel = released(g);
  const vers = gameVersions(g);
  const top = vers[0];
  const fileUrl = (os) => (top && top.files[os] ? top.files[os].url : dlUrl(g, os));
  const sizeTxt = (os) => (top && top.files[os] && top.files[os].size ? `.zip · ${fmtSize(top.files[os].size)}` : '.zip');
  return `<div class="dl" data-download data-repo="${esc(g.repo)}" data-prefix="${esc(g.tagPrefix || 'v')}" data-status="${esc(g.status)}" data-assets='${esc(JSON.stringify(g.assets))}' data-title="${esc(g.shortTitle)}" data-slug="${esc(g.slug)}">
  <a class="btn btn-app btn-block${rel ? '' : ' is-disabled'}" data-app-link href="pbstudios://install/${esc(g.slug)}">${I.pb}<span>Install with PB Studios App</span></a>
  <p class="dl-note dl-app-note" data-app-hint>One click to install, update or go back to any version. <a href="/app/">Get the app</a></p>
  <div class="dl-or"><span>or download the game</span></div>
  <a class="btn btn-primary btn-block${rel ? '' : ' is-disabled'}" data-dl-primary${rel ? ` href="${fileUrl('windows')}"` : ' aria-disabled="true"'}>${rel ? `${I.download}<span>Download free</span>` : '<span>Coming soon</span>'}</a>
  <p class="dl-note" data-dl-note>${rel ? `Free download for ${oses.map((o) => OS_NAMES[o]).join(', ')}.` : `Downloads open on release day for ${oses.map((o) => OS_NAMES[o]).join(', ').replace(/, ([^,]*)$/, ' and $1')}.`}</p>
  <label class="dl-ver" data-dl-ver-wrap${vers.length > 1 ? '' : ' hidden'}><span>Version</span><select data-dl-ver>${vers.map((v, i) => `<option value="${esc(v.version)}">${i === 0 ? `${esc(v.version)} (latest)` : esc(v.version)}</option>`).join('')}</select></label>
  <div class="dl-list" data-dl-list${rel ? '' : ' hidden'}>
    ${oses.map((os) => `<a class="dl-os" data-os="${os}" href="${fileUrl(os)}">${I[os]}<span><b>${OS_NAMES[os]}</b><small data-size>${sizeTxt(os)}</small></span>${I.download}</a>`).join('\n    ')}
  </div>
  <script type="application/json" data-versions>${JSON.stringify(vers).replace(/</g, '\\u003c')}</script>
</div>`;
}

/* A paid game is bought with credits on the account page or in the app, and only the app installs it. */
function buyBox(g) {
  const v = gameVersions(g)[0];
  const mb = v ? Object.values(v.files).map((f) => Math.round(f.size / 1e6)) : [];
  return `<div class="dl" data-buy-box="${esc(g.slug)}">
  <p class="dl-have" data-owned hidden><b>In your library</b></p>
  <a class="btn btn-primary btn-block" data-unowned href="/account/?buy=${esc(g.slug)}" rel="nofollow"><span>${esc(`Buy for ${g.price}`)}</span></a>
  <p class="dl-note" data-unowned>You pay once with PB Studios credits. You top them up on Ko-fi with PayPal or a card.</p>
  ${g.demo ? `<a class="btn btn-app btn-block" data-unowned href="/games/${g.demo}/"><span>Play the free demo</span></a>` : ''}
  <div class="dl-or" data-unowned><span>already yours?</span></div>
  <a class="btn btn-app btn-block" data-app-link href="pbstudios://install/${esc(g.slug)}">${I.pb}<span>Install with PB Studios App</span></a>
  <p class="dl-note dl-app-note" data-app-hint>The game is installed and started in the app. <a href="/app/">Get the app</a></p>
  ${mb.length ? `<p class="dl-note">${osesOf(g).map((o) => OS_NAMES[o]).join(', ')} · ${Math.min(...mb)}–${Math.max(...mb)} MB</p>` : ''}
</div>`;
}

/* Every version of a game, newest first: download any of them, or install it with the app. */
function versionsList(g) {
  const vers = gameVersions(g);
  const oses = osesOf(g);
  if (!vers.length) return '<p class="small">The first version is coming on release day.</p>';
  return `<div class="vers"${paid(g) ? '' : ' data-versions-list'} data-slug="${esc(g.slug)}">
    ${vers.map((v, i) => `<div class="ver${i === 0 ? ' is-latest' : ''}">
      <div class="ver-head"><b class="ver-num">${esc(v.version)}</b>${i === 0 ? '<span class="badge latest">Latest</span>' : ''}${v.date ? `<time datetime="${v.date}">${fmtDate(v.date)}</time>` : ''}</div>
      <div class="ver-files">
        ${(paid(g) ? [] : oses).filter((os) => v.files[os]).map((os) => `<a class="ver-file" href="${v.files[os].url}" title="${OS_NAMES[os]}">${I[os]}<span>${OS_NAMES[os]}</span>${v.files[os].size ? `<small>${fmtSize(v.files[os].size)}</small>` : ''}</a>`).join('')}
        <a class="ver-file ver-app" href="pbstudios://install/${esc(g.slug)}?version=${esc(v.version)}" data-app-link>${I.pb}<span>Install with the app</span></a>
      </div>
    </div>`).join('\n    ')}
  </div>`;
}

/* Download box of the PB Studios App (desktop store for Windows, macOS and Linux). */
function appDownloadBox() {
  const A = appRelease();
  const rows = [
    ['windows', 'Windows', 'Installer for Windows 10 and 11'],
    ['macos', 'macOS', 'Apple silicon and Intel · .dmg'],
    ['linux', 'Linux', 'AppImage · any 64-bit Linux'],
    ['linuxDeb', 'Linux', 'Debian and Ubuntu · .deb'],
  ];
  return `<div class="appdl" data-appdl data-repo="${esc(site.app.repo)}" data-prefix="${esc(site.app.tagPrefix)}" data-assets='${esc(JSON.stringify(site.app.assets))}'>
  <a class="btn btn-primary btn-lg" data-appdl-primary href="${A.files.windows.url}">${I.download}<span>Download PB Studios App</span></a>
  <p class="dl-note" data-appdl-note>Version ${esc(A.version)} · Free · Windows, macOS and Linux</p>
  <div class="appdl-list">
    ${rows.map(([k, os, sub]) => `<a class="dl-os" data-os="${k}" href="${A.files[k].url}">${I[os.toLowerCase()]}<span><b>${os}</b><small>${sub}</small></span>${I.download}</a>`).join('\n    ')}
  </div>
</div>`;
}

/* ---------- the show: every game gets the same slide, one after another ----------
   Used on the home page and behind the sign-in pages. The small script right after the slides picks
   the first one by chance, before anything is painted; site.js does the rest. */
const showGames = [
  ...shelf.filter((g) => !g.demoOf).map((g) => ({            // a demo is not a game of its own, so it gets no slide
    title: g.title, page: `/games/${g.slug}/`, hero: g.images.hero, logo: g.images.logo, releaseDate: g.releaseDate, tagline: g.tagline, summary: g.summary,
    facts: `${osesOf(g).map((o) => OS_NAMES[o]).join(', ').replace(/, ([^,]*)$/, ' and $1')}. ${g.playersText || (/2/.test(g.players) ? 'One or two players' : 'One player')}. ${g.languages === 'English' ? 'In English' : 'In English and Serbian'}.`,
    button: !released(g) ? 'Coming soon' : paid(g) ? `Buy for ${g.price}` : 'Download free', more: ['/app/', 'Get the app'],
    home: { image: `/assets/games/${g.slug}/screens/${g.home.screen}.webp`, alt: g.screens.find((s) => s.name === g.home.screen).alt, ...g.home },
  })),
  BROWSER_GAME,
].sort((x, y) => String(y.releaseDate || '').localeCompare(String(x.releaseDate || '')));
const showLogo = (g) => (g.logo ? `<img class="show-logo" src="${g.logo}" width="1500" height="420" alt="${esc(g.title)}">` : `<span class="show-logo show-word">${esc(g.title)}</span>`);
const showDots = () => `<div class="show-dots">${showGames.map((g, i) => `<button type="button" data-goto="${i}" aria-label="${esc(g.title)}" title="${esc(g.title)}"${i === 0 ? ' aria-current="true"' : ''}></button>`).join('')}</div>`;
const SHOW_START = `<script>(function (box) { var s = box.querySelectorAll('[data-slide]'), k = Math.floor(Math.random() * s.length); for (var i = 0; i < s.length; i++) s[i].classList.toggle('is-active', i === k); })(document.currentScript.parentNode);</script>`;

/* Sign in, sign up and reset: the form on the left, the games taking turns behind it. */
const authStage = (section) => `
<div class="auth-stage">
  <div class="auth-show" data-show>
    ${showGames.map((g, i) => `<div class="show-slide${i === 0 ? ' is-active' : ''}" data-slide><img class="show-bg${g.flip ? ' flip' : ''}" src="${g.hero}" alt=""><div class="auth-game">${showLogo(g)}<p>${esc(g.tagline)}</p></div></div>`).join('\n    ')}
    ${SHOW_START}
    ${showDots()}
  </div>${section}
</div>`;

/* ---------- pages ---------- */
function pageHome() {
  const body = `
<section class="opening" data-show aria-label="Our games">
  <h1 class="sr">PB Studios: ${esc(site.tagline)}</h1>
  ${showGames.map((g, i) => `<div class="show-slide${i === 0 ? ' is-active' : ''}" data-slide>
    <img class="show-bg${g.flip ? ' flip' : ''}" src="${g.hero}" alt="">
    <div class="wrap opening-in"><div data-show-copy>
      ${showLogo(g)}
      <h2>${esc(g.tagline)}</h2>
      <p class="opening-text">${esc(g.summary)}</p>
      <div class="row"><a class="btn btn-primary btn-lg" href="${g.page}"><span>${esc(g.button)}</span></a><a class="btn btn-ghost btn-lg" href="${g.more[0]}">${esc(g.more[1])}</a></div>
      <p class="opening-facts">${esc(g.facts)}</p>
    </div></div>
  </div>`).join('\n  ')}
  ${SHOW_START}
  <div class="wrap show-dots-wrap">${showDots()}</div>
</section>

<section class="wrap section home-games">
  <div class="section-head"><h2>Our games</h2><a class="link-more" href="/games/">Browse all ${I.arrow}</a></div>
  <div class="caps caps-grid">${[...shelf.map((g) => [g.releaseDate, capsule(g)]), [BROWSER_GAME.releaseDate, browserCard()]].sort((x, y) => String(y[0] || '').localeCompare(String(x[0] || ''))).map((x) => x[1]).join('\n')}</div>
</section>

<div class="bands">
${showGames.map((g) => `<section class="duo" style="--band:${g.home.color}">
  <div class="wrap duo-in">
    <div class="duo-copy">
      <h2>${esc(g.home.title)}</h2>
      <p>${esc(g.home.text)}</p>
      <a class="btn btn-primary" href="${g.page}"><span>See how it plays</span></a>
    </div>
    <div class="duo-img"><img src="${g.home.image}" width="1920" height="1080" alt="${esc(g.home.alt)}" loading="lazy"></div>
  </div>
</section>`).join('\n')}
</div>

<div class="paper">
  <section class="wrap appside">
    <img src="/assets/brand/app-shot.webp" width="1600" height="1000" alt="The PB Studios App with Run For Life I open" loading="lazy">
    <div>
      <h2>One app for all our games.</h2>
      <p>Install and update with one click, go back to any version, collect trophies, and see which friends are playing.</p>
      <a class="btn btn-primary" href="/app/">${I.download}<span>Get the app</span></a>
    </div>
  </section>
  <section class="wrap papers">
    <div class="section-head"><h2>News</h2><a class="link-more" href="/news/">All news ${I.arrow}</a></div>
    <ul class="news-rows">${news.slice(0, 4).map((n) => `<li><a href="/news/${n.slug}/"><time datetime="${n.date}">${fmtDate(n.date)}</time><b>${esc(n.title)}</b><span>${esc(n.excerpt)}</span></a></li>`).join('\n    ')}</ul>
  </section>
</div>

<section class="wrap">${discordBox()}</section>

${site.teasers.map((x) => `<section class="wrap next">
  <img src="${x.image}" width="600" height="800" alt="${esc(x.alt)}" loading="lazy">
  <div><h2>The next door is already open.</h2><p>We are working on our next game. Make a PB Studios account and it will be in your app the day it comes out.</p><a class="btn btn-ghost" href="/signup/">Make an account</a></div>
</section>`).join('')}`;
  return layout({
    path: '/',
    title: 'PB Studios: games for Windows, macOS and Linux',
    description: `Games by PB Studios: ${showGames.map((x) => x.title).join(', ')}. Download them for Windows, macOS and Linux, or play in your browser.`,
    imageAlt: 'PB Studios: Games made to be played together',
    active: '/',
    jsonld: [
      { '@type': 'WebSite', '@id': abs('/#website'), name: site.name, url: abs('/'), publisher: { '@id': abs('/#organization') }, inLanguage: 'en',
        potentialAction: { '@type': 'SearchAction', target: { '@type': 'EntryPoint', urlTemplate: abs('/games/?q={search_term_string}') }, 'query-input': 'required name=search_term_string' } },
      { '@type': 'ItemList', name: 'PB Studios games', itemListElement: showGames.map((x, i) => ({ '@type': 'ListItem', position: i + 1, url: abs(x.page), name: x.title })) },
    ],
    body,
  });
}

function pageGames() {
  const chips = ['All', 'Browser games', '2D', ...new Set(games.flatMap((g) => [...g.genres, ...g.features]))];
  const body = `
<section class="wrap page-head">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><span aria-current="page">Games</span></nav>
  <h1>All games</h1>
  <p class="lead">Download our games for Windows, macOS and Linux, or play one right in your browser.</p>
</section>
<section class="wrap section browse" data-browse>
  <div class="browse-bar">
    <label class="search search-lg">${I.search}<input type="search" data-browse-q placeholder="Search by name, genre or feature" aria-label="Search games"></label>
    <div class="chips" role="group" aria-label="Filter by genre or feature">
      ${chips.map((c, i) => `<button type="button" class="chip" data-chip="${esc(c === 'All' ? '' : c.toLowerCase())}" aria-pressed="${i === 0}">${esc(c)}</button>`).join('')}
    </div>
  </div>
  <div class="browse-group" data-browse-group>
    <div class="section-head"><h2>Games to download</h2></div>
    <div class="caps caps-grid" data-browse-list>${shelf.map((g) => capsule(g, false)).join('\n')}${site.teasers.map(teaserCard).join('\n')}</div>
  </div>
  <div class="browse-group" id="browser" data-browse-group>
    <div class="section-head"><h2>Browser games</h2></div>
    <div class="caps caps-grid" data-browse-list>${browserCard()}</div>
  </div>
  <p class="empty" data-browse-empty hidden>No games match your search yet.</p>
</section>`;
  return layout({
    path: '/games/', title: 'All games | PB Studios',
    description: `Browse every PB Studios game: ${games.map((g) => g.title).join(', ')}. For Windows, macOS and Linux.`,
    active: '/games/', body,
    jsonld: [
      ldBreadcrumbs([['Store', '/'], ['Games', '/games/']]),
      { '@type': 'CollectionPage', name: 'All games', url: abs('/games/'), isPartOf: { '@id': abs('/#website') } },
    ],
  });
}

function pageGame(g) {
  const base = `/assets/games/${g.slug}/screens/`;
  const media = g.screens.map((s) => ({ full: `${base}${s.name}.webp`, thumb: `${base}${s.name}-thumb.webp`, alt: s.alt, w: 1920, h: 1080 }));
  const oses = osesOf(g);
  const ldGame = {
    '@type': 'VideoGame',
    '@id': abs(`/games/${g.slug}/#game`),
    name: g.title,
    alternateName: g.shortTitle,
    url: abs(`/games/${g.slug}/`),
    description: g.metaDescription,
    image: [abs(g.images.og), abs(g.images.wide), abs(g.images.capsule)],
    screenshot: g.screens.map((s) => abs(`${base}${s.name}.webp`)),
    genre: g.genres,
    gamePlatform: ['PC', 'Mac', 'Linux'],
    operatingSystem: oses.map((o) => OS_NAMES[o]).join(', '),
    applicationCategory: 'GameApplication',
    playMode: g.maxPlayers ? ['SinglePlayer', 'MultiPlayer'] : g.coop === false ? ['SinglePlayer'] : ['SinglePlayer', 'CoOp'],
    numberOfPlayers: { '@type': 'QuantitativeValue', minValue: 1, maxValue: g.maxPlayers || (g.coop === false ? 1 : 2) },
    inLanguage: 'en',
    author: { '@id': abs('/#organization') },
    publisher: { '@id': abs('/#organization') },
    ...(g.characters ? { character: g.characters.map((c) => ({ '@type': 'Person', name: c.name })) } : {}),
    ...(released(g) ? {
      datePublished: g.releaseDate || undefined,
      softwareVersion: g.version || undefined,
      offers: { '@type': 'Offer', price: paid(g) ? (g.priceCents / 100).toFixed(2) : '0', priceCurrency: paid(g) ? 'EUR' : 'USD', availability: 'https://schema.org/InStock', url: abs(`/games/${g.slug}/`) },
    } : {}),
  };
  const body = `
<div class="wrap game" data-game>
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><a href="/games/">Games</a><span>/</span><span aria-current="page">${esc(g.shortTitle)}</span></nav>
  <header class="game-head">
    <h1>${esc(g.title)}</h1>
    <div class="tags">${g.genres.map((x) => `<span class="tag">${esc(x)}</span>`).join('')}${released(g) ? '' : '<span class="tag tag-soon">Coming soon</span>'}</div>
  </header>
  <nav class="game-tabs" aria-label="Sections">
    <a href="#overview">Overview</a><a href="#features">Features</a>${g.characters ? '<a href="#story">Story</a><a href="#worlds">Worlds</a>' : ''}${g.cars ? '<a href="#cars">Cars</a>' : ''}<a href="#controls">Controls</a><a href="#requirements">Requirements</a><a href="#versions">Versions</a><a href="#faq">FAQ</a>
  </nav>
  <div class="game-grid">
    <div class="game-main">
      <section class="gallery" data-gallery aria-label="Screenshots">
        <div class="gallery-main">
          <img data-gallery-img src="${media[0].full}" width="${media[0].w}" height="${media[0].h}" alt="${esc(media[0].alt)}" fetchpriority="high">
          <button type="button" class="gal-btn prev" data-gallery-prev aria-label="Previous image">${I.prev}</button>
          <button type="button" class="gal-btn next" data-gallery-next aria-label="Next image">${I.next}</button>
        </div>
        <div class="gallery-thumbs">
          ${media.map((m, i) => `<button type="button" data-gallery-thumb data-full="${m.full}" data-alt="${esc(m.alt)}" data-w="${m.w}" data-h="${m.h}"${i === 0 ? ' aria-current="true"' : ''} aria-label="Show image ${i + 1}: ${esc(m.alt)}"><img src="${m.thumb}" alt="" loading="lazy"></button>`).join('\n          ')}
        </div>
      </section>

      <section id="overview" class="block">
        <p class="lead">${esc(g.summary)}</p>
        <div class="meta-cols">
          <div><h3>Genres</h3><div class="tags">${g.genres.map((x) => `<a class="tag" href="/games/?q=${encodeURIComponent(x)}">${esc(x)}</a>`).join('')}</div></div>
          <div><h3>Features</h3><div class="tags">${g.features.map((x) => `<span class="tag">${esc(x)}</span>`).join('')}</div></div>
        </div>
        <h2>About the game</h2>
        ${g.about.map((p) => `<p>${esc(p)}</p>`).join('\n        ')}
      </section>

      <section id="features" class="block">
        <h2>Features</h2>
        <div class="feats">
          ${g.highlights.map((h) => `<div class="feat"><h3>${esc(h.title)}</h3><p>${esc(h.text)}</p></div>`).join('\n          ')}
        </div>
      </section>

      ${g.cars ? `<section id="cars" class="block">
        <h2>Cars</h2>
        <div class="table-wrap"><table class="table">
          <thead><tr><th scope="col">Car</th><th scope="col">Power</th><th scope="col">0 to 100 km/h</th><th scope="col">Top speed</th></tr></thead>
          <tbody>${g.cars.map((r) => `<tr><th scope="row">${esc(r[0])}</th><td>${esc(r[1])}</td><td>${esc(r[2])}</td><td>${esc(r[3])}</td></tr>`).join('')}</tbody>
        </table></div>
        <p class="small">${esc(g.carsNote)}</p>
      </section>` : ''}

      ${g.characters ? `<section id="story" class="block">
        <h2>Father and son</h2>
        <div class="chars">
          ${g.characters.map((c) => `<div class="char"><span class="char-initial" aria-hidden="true">${esc(c.name[0])}</span><h3>${esc(c.name)}</h3><span class="char-role">${esc(c.role)}</span><p>${esc(c.text)}</p></div>`).join('\n          ')}
        </div>
        <figure class="shot-fig"><img src="${base}split-screen.webp" width="1920" height="1080" alt="${esc(g.screens.find((s) => s.name === 'split-screen').alt)}" loading="lazy"><figcaption><b>Two players. One screen.</b> <span>${esc(g.highlights[1].text)}</span></figcaption></figure>
      </section>

      <section id="worlds" class="block">
        <h2>Four worlds</h2>
        <ol class="worlds">
          ${g.worlds.map((w, i) => `<li class="world"><span class="world-n">${String(i + 1).padStart(2, '0')}</span><div><h3>${esc(w.name)}</h3><p>${esc(w.text)}</p>${w.boss ? `<span class="world-boss">Boss: ${esc(w.boss)}</span>` : ''}</div></li>`).join('\n          ')}
        </ol>
        <h2>The ones the Veil kept</h2>
        <div class="bosses">
          ${g.bosses.map((b) => `<blockquote class="boss"><img src="${base}${b.name.toLowerCase().split(' ').pop()}.webp" width="1920" height="1080" alt="" loading="lazy"><h3>${esc(b.name)}</h3><p>${esc(b.text)}</p></blockquote>`).join('\n          ')}
        </div>
      </section>` : ''}

      <section id="controls" class="block">
        <h2>Controls</h2>
        <div class="table-wrap"><table class="table">
          <thead><tr><th scope="col">Action</th><th scope="col">Controller (Xbox / PlayStation)</th><th scope="col">${g.wheelControls ? 'Keyboard' : 'Keyboard + mouse'}</th></tr></thead>
          <tbody>${g.controls.map((r) => `<tr><th scope="row">${esc(r[0])}</th><td>${esc(r[1])}</td><td>${esc(r[2])}</td></tr>`).join('')}</tbody>
        </table></div>
        <p class="small">${esc(g.controlsNote || 'Everything can be rebound in Settings → Controls. Menus work with the controller too.')}</p>
      </section>

      <section id="requirements" class="block">
        <h2>System requirements</h2>
        <div class="tabs" data-tabs>
          <div class="tab-list" role="tablist" aria-label="Operating system">
            ${oses.map((os, i) => `<button type="button" role="tab" id="req-tab-${os}" aria-controls="req-${os}" aria-selected="${i === 0}" data-os-tab="${os}">${I[os]}${OS_NAMES[os]}</button>`).join('')}
          </div>
          ${oses.map((os, i) => `<div class="tab-panel" role="tabpanel" id="req-${os}" aria-labelledby="req-tab-${os}"${i ? ' hidden' : ''}>
            <dl class="reqs">${g.requirements[os].map(([k, v]) => `<div><dt>${esc(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl>
            <h3>How to install on ${OS_NAMES[os]}</h3>
            <ol class="steps">${g.install[os].map((s) => `<li>${esc(s)}</li>`).join('')}</ol>
          </div>`).join('\n          ')}
        </div>
        <p class="small">${esc(g.requirements.note)}</p>
      </section>

      <section id="versions" class="block">
        <h2>All versions</h2>
        <p>Every version stays available. Install the newest one, or go back to an older one whenever you want.</p>
        ${versionsList(g)}
        <a class="appnote" href="/app/">${I.pb}<span><b>Easier with the PB Studios App</b><small>Install, update and switch versions with one click. New versions arrive by themselves.</small></span>${I.arrow}</a>
      </section>

      <section id="faq" class="block">
        <h2>Questions and answers</h2>
        <div class="faq">
          ${g.faq.map(([q, a]) => `<details><summary>${esc(q)}</summary><p>${esc(a)}</p></details>`).join('\n          ')}
        </div>
      </section>

      <section class="block">
        <h2>Credits</h2>
        <ul class="credits">${g.credits.map((c) => `<li>${esc(c)}</li>`).join('')}</ul>
      </section>
    </div>

    <aside class="game-side" aria-label="Download">
      <div class="side-card">
        <img class="side-logo" src="${g.images.logo}" width="1500" height="420" alt="${esc(g.title)} logo">
        <span class="badge kind">${esc(g.kind)}</span>
        <div class="side-price">${esc(g.price)}</div>
        ${paid(g) ? buyBox(g) : downloadBox(g)}
        <button type="button" class="btn btn-ghost btn-block" data-share data-share-title="${esc(g.title)}">${I.share}<span>Share</span></button>
        <dl class="facts">
          <div><dt>Developer</dt><dd>PB Studios</dd></div>
          <div><dt>Publisher</dt><dd>PB Studios</dd></div>
          <div><dt>Release date</dt><dd data-release-date>${g.releaseDate ? fmtDate(g.releaseDate) : 'To be announced'}</dd></div>
          <div><dt>Version</dt><dd data-version>${g.version ? esc(g.version) : '—'}</dd></div>
          <div><dt>Players</dt><dd>${esc(g.players)}</dd></div>
          <div><dt>Platform</dt><dd>${platformIcons(oses)}</dd></div>
          <div><dt>Languages</dt><dd>${esc(g.languages)}</dd></div>
          <div><dt>Engine</dt><dd>${esc(g.engine)}</dd></div>
        </dl>
      </div>
    </aside>
  </div>

  ${site.teasers.length || games.length > 1 ? `<section class="section">
    <div class="section-head"><h2>More from PB Studios</h2><a class="link-more" href="/games/">All games ${I.arrow}</a></div>
    <div class="caps">${games.filter((x) => x !== g).map((x) => capsule(x)).join('')}${site.teasers.map(teaserCard).join('')}</div>
  </section>` : ''}
</div>`;
  return layout({
    path: `/games/${g.slug}/`,
    title: g.metaTitle || `${g.title}: free download for Windows, macOS & Linux | PB Studios`,
    description: g.metaDescription,
    image: g.images.og,
    imageAlt: `${g.title} key art`,
    ogType: 'website',
    active: '/games/',
    preload: `<link rel="preload" as="image" href="${media[0].full}" fetchpriority="high">\n`,
    jsonld: [
      ldGame,
      ldBreadcrumbs([['Store', '/'], ['Games', '/games/'], [g.shortTitle, `/games/${g.slug}/`]]),
      { '@type': 'FAQPage', mainEntity: g.faq.map(([q, a]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } })) },
    ],
    body,
  });
}

function pageApp() {
  const A = appRelease();
  const feats = [
    ['download', 'One-click installs', 'Pick a game and press Install. The app downloads it over several connections at once, checks every byte and sets it up for you. No zip files, no folders to unpack.'],
    ['versions', 'Any version', 'Every version of every game is in the app. Update to the newest one, or go back to an older version whenever you like.'],
    ['update', 'Updates by themselves', 'New versions of your games install automatically. The app updates itself too: press Update and restart.'],
    ['shortcut', 'Desktop icons and menus', 'Games get an icon on your desktop and show up in the Start menu, Launchpad and Spotlight, or your Linux app menu.'],
    ['lang', 'English and Srpski', 'Use the app in English or Serbian. You can switch at any time in Settings.'],
    ['glass', 'At home on your computer', 'Clear glass on macOS, Mica on Windows 11 and a clean look on Linux. Light and dark follow your system.'],
  ];
  const steps = {
    windows: ['Download the Windows installer and open it.', 'If Windows SmartScreen says it protected your PC, click More info, then Run anyway.', 'PB Studios opens by itself and adds an icon to your desktop and Start menu.'],
    macos: ['Download the .dmg and open it.', 'Drag PB Studios into your Applications folder.', 'If macOS says it cannot check PB Studios for malicious software, open System Settings → Privacy & Security, scroll down and click Open Anyway.'],
    linux: ['Download the AppImage, or the .deb for Debian and Ubuntu.', 'AppImage: make it executable (chmod +x PB-Studios-Linux.AppImage) and run it. Ubuntu may need the libfuse2 package.', '.deb: open it with your software installer, or run sudo apt install ./PB-Studios-Linux.deb'],
  };
  const cmds = {
    windows: ['Fastest, with no warnings: open PowerShell (Start menu → type PowerShell) and paste this:', 'irm https://pbstudios.web.app/install.ps1 | iex'],
    macos: ['Fastest, with no warnings: open Terminal and paste this:', 'curl -fsSL https://pbstudios.web.app/install.sh | sh'],
    linux: ['Fastest: open a terminal and paste this:', 'curl -fsSL https://pbstudios.web.app/install.sh | sh'],
  };
  const faq = [
    ['Is the app free?', 'Yes, the PB Studios App is free. Some games are free too, like Run For Life I. A paid game shows its price in the store.'],
    ['Why does my computer warn me about the app?', 'Windows and macOS show a warning for apps that are not signed with a paid certificate yet. The PB Studios App is built by GitHub from its public code, and the checksum of every file is listed on the release page. The one-command install checks that checksum for you and skips the warning.'],
    ['Do I need the app to play?', 'Free games can also be downloaded on their own pages. Paid games, like Drivers of Race, are installed and started in the app.'],
    ['Can I install an older version of a game?', 'Yes. Open the game in the app, choose a version from the list and press Install. The app will not update that game by itself until you choose the newest version again.'],
    ['Where are the games installed?', 'In your Applications folder on macOS (Applications → PB Studios), in your user folder on Windows and Linux. You can choose another folder in Settings.'],
    ['How does the app update?', 'It checks for a new version every time it starts. When one is ready, press Update and restart in the app.'],
    ['How do I remove a game?', 'Open the game in the app, press the … button and choose Uninstall. Its desktop icon and menu entry are removed too.'],
  ];
  const body = `
<section class="wrap apphero">
  <div class="apphero-copy">
    <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><span aria-current="page">App</span></nav>
    <span class="kicker">PB Studios App · Free</span>
    <h1>All our games in one app.</h1>
    <p class="lead">Install, update and play every PB Studios game with one click. Go back to any version, get new games the day they come out, and keep everything up to date by itself.</p>
    ${appDownloadBox()}
    <p class="appdl-cmd"><a href="#install">No warnings: install with one command</a></p>
  </div>
  <figure class="apphero-shot">
    <img src="/assets/brand/app-shot.webp" width="1600" height="1000" alt="The PB Studios App on macOS showing Run For Life I" fetchpriority="high">
  </figure>
</section>

<section class="wrap section">
  <div class="feats feats-3">
    ${feats.map(([ic, t, x]) => `<div class="feat"><h3>${esc(t)}</h3><p>${esc(x)}</p></div>`).join('\n    ')}
  </div>
</section>

<section class="wrap section" id="install">
  <h2>How to install</h2>
  <div class="tabs" data-tabs>
    <div class="tab-list" role="tablist" aria-label="Operating system">
      ${['windows', 'macos', 'linux'].map((os, i) => `<button type="button" role="tab" id="app-tab-${os}" aria-controls="app-${os}" aria-selected="${i === 0}" data-os-tab="${os}">${I[os]}${OS_NAMES[os]}</button>`).join('')}
    </div>
    ${['windows', 'macos', 'linux'].map((os, i) => `<div class="tab-panel" role="tabpanel" id="app-${os}" aria-labelledby="app-tab-${os}"${i ? ' hidden' : ''}>
      <p class="cmd-lead">${esc(cmds[os][0])}</p>
      <div class="cmd"><code>${esc(cmds[os][1])}</code><button class="btn btn-ghost btn-sm" type="button" data-copy><span>Copy</span></button></div>
      <p class="cmd-or">Or install it by hand:</p>
      <ol class="steps">${steps[os].map((x) => `<li>${esc(x)}</li>`).join('')}</ol>
    </div>`).join('\n    ')}
  </div>
</section>

<section class="wrap section">
  <h2>Questions and answers</h2>
  <div class="faq">
    ${faq.map(([q, a]) => `<details><summary>${esc(q)}</summary><p>${esc(a)}</p></details>`).join('\n    ')}
  </div>
</section>`;
  return layout({
    path: '/app/',
    title: 'PB Studios App: install and update our games | PB Studios',
    description: 'The free PB Studios App for Windows, macOS and Linux: install, update and play every PB Studios game with one click, and go back to any version.',
    image: '/assets/brand/og-home.jpg',
    active: '/app/',
    body,
    jsonld: [
      ldBreadcrumbs([['Store', '/'], ['App', '/app/']]),
      { '@type': 'SoftwareApplication', name: 'PB Studios App', url: abs('/app/'), applicationCategory: 'GameApplication', operatingSystem: 'Windows, macOS, Linux',
        softwareVersion: A.version, publisher: { '@id': abs('/#organization') }, image: abs('/assets/brand/app-shot.webp'),
        offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' }, downloadUrl: abs('/app/') },
      { '@type': 'FAQPage', mainEntity: faq.map(([q, a]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } })) },
    ],
  });
}

/* The catalog the PB Studios App reads: every game with its art, text (English and Serbian),
   how to start it and a snapshot of its versions. */
function catalog() {
  const A = appRelease();
  const text = (g) => ({
    title: g.title, shortTitle: g.shortTitle, kind: g.kind, price: g.price, tagline: g.tagline, summary: g.summary, about: g.about,
    genres: g.genres, features: g.features, players: g.players, languages: g.languages,
    highlights: g.highlights.map((h) => ({ title: h.title, text: h.text })),
    screens: g.screens.map((s) => s.alt),
    requirements: g.requirements,
  });
  return {
    schema: 1,
    generated: new Date().toISOString(),
    site: site.url,
    app: { repo: site.app.repo, tagPrefix: site.app.tagPrefix, assets: site.app.assets, latest: A.version, date: A.date, files: A.files, page: abs('/app/') },
    games: games.map((g) => ({
      slug: g.slug,
      status: g.status,
      repo: g.repo,
      tagPrefix: g.tagPrefix || 'v',
      // Apps older than 1.3 cannot open locked files. They only look at "assets" and "versions", so for them a paid game is "coming soon".
      assets: paid(g) ? {} : g.assets,
      ...(paid(g) ? { priceCents: g.priceCents, paidAssets: g.paidAssets, paidVersions: gameVersions(g) } : {}),
      launch: g.launch,
      page: abs(`/games/${g.slug}/`),
      icon: abs(g.icon),
      images: Object.fromEntries(Object.entries(g.images).map(([k, v]) => [k, abs(v)])),
      screens: g.screens.map((s) => ({ full: abs(`/assets/games/${g.slug}/screens/${s.name}.webp`), thumb: abs(`/assets/games/${g.slug}/screens/${s.name}-thumb.webp`) })),
      releaseDate: g.releaseDate,
      text: { en: text(g), sr: trJSON(text(g)) },
      versions: paid(g) ? [] : gameVersions(g),
      detect: g.detect || null,
      trophies: g.trophies || [],
    })),
    teasers: site.teasers.map((t) => ({ ...t, image: abs(t.image), text: { en: { title: t.title, kind: t.kind, status: t.status }, sr: trJSON({ title: t.title, kind: t.kind, status: t.status }) } })),
  };
}

function pageNews() {
  const body = `
<section class="wrap page-head">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><span aria-current="page">News</span></nav>
  <h1>News</h1>
  <p class="lead">Announcements and updates from PB Studios.</p>
</section>
<div class="wrap section posts">
  ${news.map((n) => `<article class="post" id="${n.slug}">
    <img class="post-img" src="${n.image}" alt="${esc(n.imageAlt)}" loading="lazy">
    <div class="post-body">
      <time datetime="${n.date}">${fmtDate(n.date)}</time>
      <h2><a href="/news/${n.slug}/">${esc(n.title)}</a></h2>
      ${n.body.map((p) => `<p>${esc(p)}</p>`).join('\n      ')}
      ${n.link ? `<a class="link-more" href="${n.link}">${esc(n.linkText)} ${I.arrow}</a>` : ''}
    </div>
  </article>`).join('\n  ')}
</div>`;
  return layout({
    path: '/news/', title: 'News | PB Studios', description: 'News and announcements from PB Studios: new games, releases and updates.',
    active: '/news/', body,
    jsonld: [
      ldBreadcrumbs([['Store', '/'], ['News', '/news/']]),
      { '@type': 'Blog', name: 'PB Studios News', url: abs('/news/'), publisher: { '@id': abs('/#organization') },
        blogPost: news.map((n) => ({ '@type': 'BlogPosting', headline: n.title, datePublished: n.date, url: abs(`/news/${n.slug}/`), image: abs(n.image), description: n.excerpt, author: { '@id': abs('/#organization') } })) },
    ],
  });
}

// Every post also has its own page, so search engines and shared links can point straight at it.
function pagePost(n) {
  const older = news.filter((x) => x !== n).slice(0, 3);
  const body = `
<article class="wrap story">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><a href="/news/">News</a><span>/</span><span aria-current="page">${fmtDate(n.date)}</span></nav>
  <h1>${esc(n.title)}</h1>
  <img class="story-img" src="${n.image}" alt="${esc(n.imageAlt)}" fetchpriority="high">
  <div class="prose">${n.body.map((x) => `<p>${esc(x)}</p>`).join('')}</div>
  ${n.link ? `<a class="btn btn-primary" href="${n.link}">${esc(n.linkText)}</a>` : ''}
</article>
<section class="wrap section">
  <div class="section-head"><h2>More news</h2><a class="link-more" href="/news/">All news ${I.arrow}</a></div>
  <ul class="news-rows on-dark">${older.map((x) => `<li><a href="/news/${x.slug}/"><time datetime="${x.date}">${fmtDate(x.date)}</time><b>${esc(x.title)}</b><span>${esc(x.excerpt)}</span></a></li>`).join('')}</ul>
</section>`;
  return layout({
    path: `/news/${n.slug}/`, title: `${n.title} | PB Studios`, description: n.excerpt, active: '/news/', body, ogType: 'article',
    jsonld: [
      ldBreadcrumbs([['Store', '/'], ['News', '/news/'], [n.title, `/news/${n.slug}/`]]),
      { '@type': 'NewsArticle', headline: n.title, datePublished: n.date, mainEntityOfPage: abs(`/news/${n.slug}/`), url: abs(`/news/${n.slug}/`), image: [abs(n.image)], description: n.excerpt, articleBody: n.body.join(' '),
        author: { '@id': abs('/#organization') }, publisher: { '@id': abs('/#organization') } },
    ],
  });
}

/* A small browser game (src/assets/js/run-for-life-2d.js). It loads only here. */
function pagePlay() {
  const g = games.find((x) => x.slug === 'run-for-life');
  const body = `
<section class="vr-stage"><div class="vr" data-veilrun><noscript><p>Run For Life 2D needs JavaScript.</p></noscript></div></section>
<section class="wrap section vr-about">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><a href="/games/">Games</a><span>/</span><a href="/games/#browser">Browser games</a><span>/</span><span aria-current="page">Run For Life 2D</span></nav>
  <h1>Run For Life 2D</h1>
  <p class="lead">Stefan and Luka run through the four worlds of ${esc(g.shortTitle)} with one lantern. Its light is their life: sparks and oil feed it, every fall costs some of it, and when it goes out, the Veil has them.</p>
  <div class="values">
    <div class="value"><h2>Leave no one behind</h2><p>When one of them falls, jump and catch his light before the ring runs out.</p></div>
    <div class="value"><h2>Two on one screen</h2><p>Share the keyboard, use two controllers, or each take half of a phone.</p></div>
    <div class="value"><h2>There is a way out</h2><p>Get past the Foreman, the Weeper and the Hollow Warden and you reach the portal.</p></div>
  </div>
  <div class="tipbox"><div><h2>Want the whole story?</h2><p>${esc(g.title)} is a full 3D adventure for one or two players. It is free for Windows, macOS and Linux.</p></div><a class="btn btn-primary" href="/games/${g.slug}/">${I.download}<span>Get the full game free</span></a></div>
</section>
<script src="/assets/js/run-for-life-2d.js?v=${VRV}" defer></script>`;
  return layout({
    path: '/run/for/life/2d/', title: 'Run For Life 2D: free browser game for 1 or 2 players | PB Studios', description: 'Play Run For Life 2D free in your browser. A father, a son and one lantern run through dark caves. For one or two players, on a computer or a phone.',
    image: '/assets/games/run-for-life-2d/og.jpg', imageAlt: 'Run For Life 2D: Stefan and Luka run through a dark cave with a lantern', active: '/games/', body,
    jsonld: [ldBreadcrumbs([['Store', '/'], ['Games', '/games/'], ['Run For Life 2D', '/run/for/life/2d/']]), { '@type': 'VideoGame', name: 'Run For Life 2D', url: abs('/run/for/life/2d/'), image: abs('/assets/games/run-for-life-2d/og.jpg'), gamePlatform: 'Web browser', applicationCategory: 'Game', operatingSystem: 'Any', numberOfPlayers: { '@type': 'QuantitativeValue', minValue: 1, maxValue: 2 }, offers: { '@type': 'Offer', price: '0', priceCurrency: 'EUR', availability: 'https://schema.org/InStock' }, publisher: { '@id': abs('/#organization') } }],
  });
}

function pageAbout() {
  const body = `
<section class="wrap page-head">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><span aria-current="page">About</span></nav>
  <h1>About PB Studios</h1>
  <p class="lead">An independent game studio making games for Windows, macOS and Linux.</p>
</section>
<section class="wrap section">
  <figure class="banner-fig"><img src="/assets/brand/hero-studio.webp" width="1920" height="820" alt="The PB Studios logo glowing in the dark"><figcaption><b>${esc(site.tagline)}</b><span>Independent games for Windows, macOS and Linux.</span></figcaption></figure>
  <div class="prose">
    <p>PB Studios makes games for people who like to play side by side: a parent and a child, two friends, two siblings on one couch.</p>
    ${showGames.map((g) => `<p><a href="${g.page}">${esc(g.title)}</a>: <span>${esc(g.summary)}</span></p>`).join('\n    ')}
  </div>
  <div class="values">
    <div class="value"><h2>Play together</h2><p>Co-op on one screen is at the heart of what we make.</p></div>
    <div class="value"><h2>Every computer</h2><p>Windows, macOS and Linux from day one, keyboard or controller.</p></div>
    <div class="value"><h2>Free or paid once</h2><p>Some of our games are free. The others you buy once, and they are yours to keep.</p></div>
  </div>
  <div class="tipbox"><div><h2>Support PB Studios</h2><p>Like our games? A small tip on Ko-fi helps us make the next one.</p></div><a class="btn btn-kofi" href="${KOFI}" rel="noopener" target="_blank">${I.heart}<span>Tip us on Ko-fi</span></a></div>
  ${discordBox()}
  ${site.email ? `<p class="contact">Contact: <a href="mailto:${esc(site.email)}">${esc(site.email)}</a></p>` : ''}
</section>`;
  return layout({
    path: '/about/', title: 'About PB Studios | Independent game studio', description: 'PB Studios is an independent game studio making games for Windows, macOS and Linux: ' + showGames.map((g) => g.title).join(', ') + '.',
    active: '/about/', body,
    jsonld: [ldBreadcrumbs([['Store', '/'], ['About', '/about/']]), { '@type': 'AboutPage', name: 'About PB Studios', url: abs('/about/'), about: { '@id': abs('/#organization') } }],
  });
}

function pagePress() {
  const asset = (href, label, preview, dims, light) => `<a class="asset${light ? ' light' : ''}" href="${href}" download>
    <span class="asset-img"><img src="${preview}" alt="" loading="lazy"></span><span class="asset-name">${esc(label)}</span><span class="asset-dims">${esc(dims)}</span></a>`;
  const body = `
<section class="wrap page-head">
  <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Store</a><span>/</span><span aria-current="page">Press</span></nav>
  <h1>Press kit</h1>
  <p class="lead">Logos, art and facts for writing about PB Studios and our games. Free to use in coverage.</p>
</section>
<section class="wrap section">
  <h2 class="h-sm">PB Studios</h2>
  <div class="assets">
    ${asset('/assets/brand/pb-mark.svg', 'Logo mark (SVG)', '/assets/brand/pb-mark.svg', 'Vector')}
    ${asset('/assets/brand/icon-512-raw.png', 'Logo mark (PNG)', '/assets/brand/icon-512-raw.png', '512 × 512')}
    ${asset('/assets/brand/logo-pb.png', 'Logo for dark backgrounds', '/assets/brand/logo-pb.png', '1600 × 400')}
    ${asset('/assets/brand/logo-pb-dark.png', 'Logo for light backgrounds', '/assets/brand/logo-pb-dark.png', '1600 × 400', true)}
    ${asset('/assets/brand/hero-studio.webp', 'Studio banner', '/assets/brand/hero-studio.webp', '1920 × 820')}
  </div>
  <dl class="facts facts-wide">
    <div><dt>Studio</dt><dd>PB Studios</dd></div>
    <div><dt>Founded</dt><dd>${esc(site.founded)}</dd></div>
    <div><dt>Website</dt><dd><a href="${site.url}/">${site.url.replace('https://', '')}</a></dd></div>
    <div><dt>Games</dt><dd>${games.map((g) => esc(g.title)).join(', ')}</dd></div>
    <div><dt>Brand colors</dt><dd><span class="swatch" style="--c:#FFC24D"></span>#FFC24D <span class="swatch" style="--c:#FF8A2A"></span>#FF8A2A <span class="swatch" style="--c:#F2501C"></span>#F2501C <span class="swatch" style="--c:#101012"></span>#101012</dd></div>
  </dl>
</section>
${games.map((g) => `<section class="wrap section">
  <h2 class="h-sm">${esc(g.title)}</h2>
  <div class="assets">
    ${asset(g.images.logo.replace('.webp', '.png'), 'Game logo (PNG)', g.images.logo, '1500 × 420')}
    ${asset(g.images.capsule.replace('.webp', '.png'), 'Cover art', g.images.capsule, '600 × 800')}
    ${asset(g.images.wide.replace('.webp', '.png'), 'Wide banner', g.images.wide, '1280 × 720')}
    ${asset(g.images.hero, 'Key art', g.images.hero, '1920 × 820')}
    ${g.screens.map((s) => asset(`/assets/games/${g.slug}/screens/${s.name}.webp`, `Screenshot: ${s.name.replace(/-/g, ' ')}`, `/assets/games/${g.slug}/screens/${s.name}-thumb.webp`, '1920 × 1080')).join('\n    ')}
  </div>
  <dl class="facts facts-wide">
    <div><dt>Developer / publisher</dt><dd>PB Studios</dd></div>
    <div><dt>Release date</dt><dd>${g.releaseDate ? fmtDate(g.releaseDate) : 'To be announced'}</dd></div>
    <div><dt>Platforms</dt><dd>${osesOf(g).map((o) => OS_NAMES[o]).join(', ')}</dd></div>
    <div><dt>Price</dt><dd>${esc(g.price)}</dd></div>
    <div><dt>Players</dt><dd>${esc(g.players)}</dd></div>
    <div><dt>Page</dt><dd><a href="/games/${g.slug}/">${site.url.replace('https://', '')}/games/${g.slug}/</a></dd></div>
  </dl>
  <p>${esc(g.about[1])}</p>
</section>`).join('\n')}`;
  return layout({
    path: '/press/', title: 'Press kit | PB Studios', description: 'PB Studios press kit: logos, key art, screenshots and fact sheets for our games.',
    active: '/press/', body, jsonld: [ldBreadcrumbs([['Store', '/'], ['Press', '/press/']])],
  });
}

function page404() {
  const body = `
<section class="wrap notfound">
  <img src="/assets/brand/capsule-next.webp" width="600" height="800" alt="">
  <div>
    <span class="kicker">Error 404</span>
    <h1>Lost in the Veil</h1>
    <p class="lead">This page does not exist, or it was pulled through a portal. Let's get you back.</p>
    <div class="row"><a class="btn btn-primary" href="/">Back to the store</a><a class="btn btn-ghost" href="/games/">Browse games</a></div>
  </div>
</section>`;
  return layout({ path: '/404.html', title: 'Page not found | PB Studios', description: 'This page could not be found.', body }).replace('index, follow', 'noindex');
}

/* ---------- account pages (sign in, sign up, reset, account) ---------- */
// Not indexed and not in the sitemap. All behaviour is in assets/js/account.js.
const ACCOUNT_JS = `<script type="module" src="/assets/js/account.js?v=${hashOf(path.join(SRC, 'assets/js/account.js'))}"></script>`;
const authPage = (p, title, description, body) =>
  layout({ path: p, title: `${title} | PB Studios`, description, body: body + '\n' + ACCOUNT_JS }).replace('index, follow, max-image-preview:large, max-snippet:-1', 'noindex, nofollow');
const msg = '<p class="msg" data-msg role="alert" hidden></p>';
const googleBtn = (label) => `<button class="btn btn-google btn-block" type="button" data-google>${I.google}<span>${label}</span></button>`;
const field = (label, input, hint = '') => `<label class="field"><span>${label}</span>${input}${hint ? `<small>${hint}</small>` : ''}</label>`;

function pageLogin() {
  return authPage('/login/', 'Sign in', 'Sign in to your PB Studios account.', `${authStage(`
<section class="wrap auth" data-auth="login">
  <div class="auth-card">
    <span class="kicker">PB Studios account</span>
    <h1 data-web-only>Sign in</h1>
    <h1 data-app-only hidden>Sign in to the PB Studios App</h1>
    <p class="auth-sub" data-app-only hidden>Continue with Google here, then go back to the app. You stay signed in there.</p>
    ${msg}
    ${googleBtn('Continue with Google')}
    <div class="auth-or" data-web-only><span>or</span></div>
    <form class="auth-form" data-form="login" data-web-only novalidate>
      ${field('Email', '<input type="email" name="email" autocomplete="email" required>')}
      ${field('Password', '<input type="password" name="password" autocomplete="current-password" required>')}
      <a class="auth-link" href="/reset/">Forgot password?</a>
      <button class="btn btn-primary btn-block" type="submit">Sign in</button>
    </form>
    <form class="auth-form" data-form="code" hidden novalidate>
      <p class="auth-sub">Open your authenticator app and type the 6 digits for PB Studios.</p>
      ${field('Code', '<input class="code-input" type="text" name="code" inputmode="numeric" autocomplete="one-time-code" maxlength="7" required>')}
      <button class="btn btn-primary btn-block" type="submit">Sign in</button>
      <button class="linkbtn" type="button" data-code-back>Start again</button>
    </form>
    <p class="auth-alt" data-web-only>New to PB Studios? <a href="/signup/">Create an account</a></p>
    <div class="auth-done" data-app-done hidden>
      <h2>You're signed in</h2>
      <p>Go back to the PB Studios App. You can close this tab.</p>
    </div>
  </div>
</section>`)}`);
}

function pageSignup() {
  return authPage('/signup/', 'Create account', 'Create a PB Studios account to keep your saves, trophies and games.', `${authStage(`
<section class="wrap auth" data-auth="signup">
  <div class="auth-card">
    <span class="kicker">PB Studios account</span>
    <h1>Create your account</h1>
    <p class="auth-sub">Keep your saves, trophies and games on every computer, and play with friends.</p>
    ${msg}
    ${googleBtn('Sign up with Google')}
    <div class="auth-or"><span>or</span></div>
    <form class="auth-form" data-form="signup" novalidate>
      ${field('Username', '<input type="text" name="username" autocomplete="username" minlength="3" maxlength="20" pattern="[A-Za-z0-9_]{3,20}" spellcheck="false" required>', '3 to 20 letters, numbers or _. Friends find you by it.')}
      ${field('Email', '<input type="email" name="email" autocomplete="email" required>')}
      ${field('Password', '<input type="password" name="password" autocomplete="new-password" minlength="8" required>', 'At least 8 characters.')}
      ${field('Repeat password', '<input type="password" name="password2" autocomplete="new-password" minlength="8" required>')}
      <button class="btn btn-primary btn-block" type="submit">Create account</button>
    </form>
    <p class="auth-alt">Already have an account? <a href="/login/">Sign in</a></p>
  </div>
</section>`)}`);
}

function pageReset() {
  return authPage('/reset/', 'Reset password', 'Get an email to choose a new PB Studios password.', `${authStage(`
<section class="wrap auth" data-auth="reset">
  <div class="auth-card">
    <span class="kicker">PB Studios account</span>
    <h1>Reset your password</h1>
    <p class="auth-sub">Enter your email and we will send you a link to choose a new password.</p>
    ${msg}
    <form class="auth-form" data-form="reset" novalidate>
      ${field('Email', '<input type="email" name="email" autocomplete="email" required>')}
      <button class="btn btn-primary btn-block" type="submit">Send link</button>
    </form>
    <p class="auth-alt"><a href="/login/">Back to sign in</a></p>
  </div>
</section>`)}`);
}

function pageAccount() {
  return authPage('/account/', 'Your account', 'Your PB Studios account: profile, games, credits and security.', `
<section class="wrap account" data-auth="account">
  <p class="acct-loading" data-view="loading">Loading your account…</p>

  <div class="auth-card" data-view="username" hidden>
    <span class="kicker">One last step</span>
    <h1>Choose your username</h1>
    <p class="auth-sub">Friends find you by your username. You can change it later.</p>
    ${msg}
    <form class="auth-form" data-form="username" novalidate>
      ${field('Username', '<input type="text" name="username" autocomplete="username" minlength="3" maxlength="20" pattern="[A-Za-z0-9_]{3,20}" spellcheck="false" required>', '3 to 20 letters, numbers or _.')}
      <button class="btn btn-primary btn-block" type="submit">Continue</button>
    </form>
    <p class="auth-alt"><button class="linkbtn" type="button" data-signout>Sign out</button></p>
  </div>

  <div data-view="main" hidden>
    <header class="acct-head">
      <span class="avatar avatar-lg" data-avatar><img data-avatar-img alt="" hidden><span data-avatar-letter></span></span>
      <div class="acct-who">
        <span class="kicker">PB Studios account</span>
        <h1 data-username></h1>
        <p class="small" data-email-line></p>
      </div>
      <div class="row"><a class="btn btn-ghost" href="/admin/" data-admin-link hidden>Admin</a><a class="btn btn-ghost" href="/friends/">${I.user}<span>Friends</span></a><button class="btn btn-ghost" type="button" data-signout>Sign out</button></div>
    </header>
    <p class="paid-box" data-paid-box role="status" hidden><i aria-hidden="true"></i><span data-paid-text></span></p>

    <div class="notice" data-verify hidden>
      <div><b>Verify your email</b><p>We sent a link to <span data-email></span>. Open it to finish setting up your account.</p></div>
      <div class="row"><button class="btn btn-ghost" type="button" data-resend>Send again</button><button class="btn btn-ghost" type="button" data-reload>I verified it</button></div>
    </div>
    ${msg}

    <div class="acct-grid">
      <section class="panel">
        <h2>Profile</h2>
        <form class="auth-form" data-form="profile" novalidate>
          <div class="avatar-row">
            <span class="avatar" data-avatar><img data-avatar-img alt="" hidden><span data-avatar-letter></span></span>
            <label class="btn btn-ghost filebtn">Change picture<input type="file" name="avatar" accept="image/png,image/jpeg,image/webp" hidden></label>
          </div>
          ${field('Username', '<input type="text" name="username" autocomplete="username" minlength="3" maxlength="20" pattern="[A-Za-z0-9_]{3,20}" spellcheck="false" required>')}
          ${field('Display name', '<input type="text" name="displayName" maxlength="40" autocomplete="nickname">')}
          ${field('About you', '<textarea name="bio" maxlength="300" rows="3"></textarea>')}
          <button class="btn btn-primary" type="submit">Save profile</button>
        </form>
      </section>

      <section class="panel buy-game" data-buy-game hidden>
        <h2 data-bg-title></h2>
        <dl class="buy-lines">
          <div><dt>Price</dt><dd data-bg-price></dd></div>
          <div><dt>Your credits</dt><dd data-bg-have></dd></div>
          <div class="sum"><dt data-bg-rest-name>Left after buying</dt><dd data-bg-rest></dd></div>
        </dl>
        <p class="small" data-bg-note></p>
        <div class="row"><button class="btn btn-primary" type="button" data-bg-yes></button><a class="btn btn-primary" data-bg-app hidden>Install with PB Studios App</a><button class="btn btn-ghost" type="button" data-bg-close>Cancel</button></div>
      </section>

      <section class="panel">
        <h2>Your games</h2>
        <ul class="acct-games" data-library></ul>
        <p class="small" data-library-empty hidden>No games in your account yet. Games you get from the store or the app show up here.</p>
        <a class="link-more" href="/games/">Browse games ${I.arrow}</a>
      </section>

      <section class="panel">
        <h2>Credits</h2>
        <p class="credits" data-credits>€0.00</p>
        <p class="small">You get €1 once, the first time you sign in to the PB Studios App with a verified email.</p>
        <div class="buy" data-buy>
          <h3>Buy credits</h3>
          <div class="packs">
            <button class="pack" type="button" data-pack="500"><b>€5</b><span>5 credits</span></button>
            <button class="pack" type="button" data-pack="1000"><b>€10</b><span>10 credits</span></button>
            <button class="pack" type="button" data-pack="2000"><b>€20</b><span>20 credits</span></button>
            <a class="pack" data-own-amount="50" target="_blank" rel="noopener"><b>€50</b><span>50 credits</span></a>
            <a class="pack" data-own-amount="100" target="_blank" rel="noopener"><b>€100</b><span>100 credits</span></a>
            <a class="pack" data-own-amount target="_blank" rel="noopener"><b>Any</b><span>You choose</span></a>
          </div>
          <p class="small">Pay with PayPal or a card on Ko-fi. At checkout, use your account email <b data-email></b> so we can find your payment. Your credits then appear in your account by themselves, usually within a minute.</p>
          <p class="secure">${I.lock}<span>Payment secured by Ko-fi and PayPal</span></p>
        </div>
      </section>

      <section class="panel">
        <h2>Sign-in and security</h2>
        <p class="small" data-google-note hidden>You sign in with Google. Your password and email are managed by your Google account.</p>
        <div data-pw-email hidden>
          <h3>Password</h3>
          <p class="small">Your email is verified, so password changes go through email.</p>
          <button class="btn btn-ghost" type="button" data-pw-mail>Email me a password change link</button>
        </div>
        <form class="auth-form" data-form="password" hidden novalidate>
          <h3>Change password</h3>
          ${field('Current password', '<input type="password" name="old" autocomplete="current-password" required>')}
          ${field('New password', '<input type="password" name="password" autocomplete="new-password" minlength="8" required>', 'At least 8 characters.')}
          ${field('Repeat new password', '<input type="password" name="password2" autocomplete="new-password" minlength="8" required>')}
          <button class="btn btn-ghost" type="submit">Change password</button>
        </form>
        <form class="auth-form" data-form="email" hidden novalidate>
          <h3>Change email</h3>
          ${field('New email', '<input type="email" name="email" autocomplete="email" required>')}
          ${field('Current password', '<input type="password" name="old" autocomplete="current-password" required>')}
          <button class="btn btn-ghost" type="submit">Send confirmation link</button>
        </form>
        <div class="twostep">
          <h3>Two-step sign-in</h3>
          <div data-2fa-off>
            <p class="small">Protect your account with a code from an app on your phone, like Google Authenticator, Microsoft Authenticator or 1Password.</p>
            <p class="small" data-2fa-verify-first hidden>Verify your email first, then you can turn this on.</p>
            <button class="btn btn-ghost" type="button" data-2fa-start>Turn on two-step sign-in</button>
          </div>
          <form class="auth-form" data-form="2fa" hidden novalidate>
            <p class="small">1. Scan this with your authenticator app.</p>
            <div class="qr" data-2fa-qr role="img" aria-label="QR code for your authenticator app"></div>
            <p class="small">Can't scan it? Type this key into the app: <code data-2fa-key></code></p>
            ${field('2. Type the 6 digits the app shows', '<input class="code-input" type="text" name="code" inputmode="numeric" autocomplete="one-time-code" maxlength="7" required>')}
            <div class="row"><button class="btn btn-primary" type="submit">Turn on</button><button class="btn btn-ghost" type="button" data-2fa-cancel>Cancel</button></div>
          </form>
          <div data-2fa-on hidden>
            <p class="small"><span class="tag ok">On</span> We ask for a code from your authenticator app when you sign in. If you lose your phone, contact PB Studios.</p>
            <button class="btn btn-ghost" type="button" data-2fa-stop>Turn off</button>
          </div>
        </div>
      </section>
    </div>
  </div>
</section>`);
}

function pageAdmin() {
  const tab = (id, label, on) => `<button class="tab${on ? ' on' : ''}" type="button" role="tab" data-tab="${id}" aria-selected="${on}">${label}</button>`;
  return authPage('/admin/', 'Admin', 'PB Studios admin.', `
<section class="wrap account admin" data-auth="admin">
  <p class="acct-loading" data-view="loading">Loading…</p>
  <div class="auth-card" data-view="denied" hidden>
    <h1>Admin only</h1>
    <p class="auth-sub">This page is only for the PB Studios admin.</p>
    <a class="btn btn-ghost" href="/account/">Back to your account</a>
  </div>
  <div data-view="main" hidden>
    <header class="acct-head">
      <div class="acct-who"><span class="kicker">PB Studios</span><h1>Admin</h1></div>
      <button class="btn btn-ghost" type="button" data-refresh>Refresh</button>
    </header>
    ${msg}
    <div class="stats" data-stats></div>
    <nav class="tabs" role="tablist">${tab('accounts', 'Accounts', true)}${tab('orders', 'Orders')}${tab('codes', 'Gift codes')}${tab('games', 'Games')}${tab('downloads', 'Downloads')}${tab('shop', 'Shop')}</nav>

    <section class="admin-panel" data-panel="accounts">
      <input class="admin-search" type="search" data-search placeholder="Search by username" aria-label="Search by username">
      <p class="small" data-all-free hidden>All your games are free, so every player has them already. "Give game" shows up here when you add a paid game.</p>
      <div class="table-wrap"><table class="admin-table" data-accounts></table></div>
    </section>

    <section class="admin-panel" data-panel="orders" hidden>
      <p class="small">Ko-fi payments: find the payment in your Ko-fi account (same email), then press Mark paid. Credit packs add the credits; games go to the player's library.</p>
      <div data-unmatched hidden>
        <h3>Payments without an account</h3>
        <p class="small">These buyers paid on Ko-fi with an email that has no verified PB Studios account. Ask them for their username, then give them the credits.</p>
        <div class="table-wrap"><table class="admin-table" data-payments></table></div>
        <h3>All orders</h3>
      </div>
      <div class="table-wrap"><table class="admin-table" data-orders></table></div>
    </section>

    <section class="admin-panel" data-panel="codes" hidden>
      <p class="small" data-codes-free hidden>Gift codes are for paid games. All your games are free right now, so there is nothing to give with a code yet.</p>
      <form class="admin-form" data-form="codes" novalidate>
        <label class="field"><span>Game</span><select name="game" data-game-select required></select></label>
        <label class="field"><span>How many codes</span><input type="number" name="count" min="1" max="50" value="1" required></label>
        <label class="field"><span>Uses per code</span><input type="number" name="uses" min="1" max="1000" value="1" required></label>
        <label class="field"><span>Event or note</span><input type="text" name="note" maxlength="100" placeholder="Giveaway, stream, friend…"></label>
        <button class="btn btn-primary" type="submit">Make codes</button>
      </form>
      <div class="new-codes" data-new-codes hidden><h3>New codes</h3><textarea readonly rows="4" data-new-codes-text></textarea></div>
      <div class="table-wrap"><table class="admin-table" data-codes></table></div>
    </section>

    <section class="admin-panel" data-panel="games" hidden>
      <div class="table-wrap"><table class="admin-table" data-games></table></div>
      <h3>Add a game</h3>
      <form class="admin-form" data-form="game" novalidate>
        <label class="field"><span>Game id</span><input type="text" name="id" maxlength="40" pattern="[a-z0-9_-]+" placeholder="city-life" required></label>
        <label class="field"><span>Title</span><input type="text" name="title" maxlength="100" required></label>
        <label class="field"><span>Price (€)</span><input type="number" name="price" min="0" step="0.01" value="0" required></label>
        <button class="btn btn-primary" type="submit">Add game</button>
      </form>
      <p class="small">New versions of a game come out through GitHub (a vX.Y.Z tag); the store and the PB Studios App pick them up by themselves. The download link is hidden: only players who own the game can read it.</p>
    </section>

    <section class="admin-panel" data-panel="downloads" hidden>
      <p class="small">Players: every account that has the game, without yours and your family's. Website downloads: people who pressed Download on our website, each counted once, also without an account. Updates never count.</p>
      <div class="table-wrap"><table class="admin-table" data-dl-table data-items='${esc(JSON.stringify([...games.map((g) => [g.title, g.slug]), ['PB Studios App', 'app']]))}'></table></div>
    </section>

    <section class="admin-panel" data-panel="shop" hidden>
      <p class="small">What players can buy with credits inside the games. A new price works right away, also in games that are already installed.</p>
      <div class="table-wrap"><table class="admin-table" data-shop></table></div>
      <h3>Online pass</h3>
      <p class="small">For the first online game: a month of online play, paid with credits. Keep it off until that game is out.</p>
      <form class="admin-form" data-form="pass" novalidate>
        <label class="field"><span>Price for a month (€)</span><input type="number" name="price" min="0.01" step="0.01" value="10.00" required></label>
        <label class="check"><input type="checkbox" name="published"><span>Players can buy it</span></label>
        <button class="btn btn-primary" type="submit">Save</button>
      </form>
    </section>
  </div>
</section>`);
}

function pageFriends() {
  return authPage('/friends/', 'Friends', 'Your PB Studios friends: add friends by username and see who is playing.', `
<section class="wrap account friends" data-auth="friends">
  <p class="acct-loading" data-view="loading">Loading your friends…</p>
  <div data-view="main" hidden>
    <nav class="crumbs" aria-label="Breadcrumb"><a href="/account/">Account</a><span>/</span><span aria-current="page">Friends</span></nav>
    <h1>Friends</h1>
    <section class="panel add-friend">
      <h2>Add a friend</h2>
      ${msg}
      <form class="friend-form" data-form="friend" novalidate>
        <input type="text" name="friend" maxlength="20" spellcheck="false" autocomplete="off" placeholder="Their username" aria-label="Their username" required>
        <button class="btn btn-primary" type="submit">Send request</button>
      </form>
      <p class="small">Your username is <b data-me></b>. Share it so friends can add you.</p>
    </section>
    <section class="friend-sect" data-incoming-wrap hidden><h2>Friend requests <span class="count" data-incoming-count></span></h2><ul class="friend-list" data-incoming></ul></section>
    <section class="friend-sect"><h2>Your friends</h2><ul class="friend-list" data-friends></ul><p class="small" data-friends-empty hidden>No friends yet. Add someone by their username.</p></section>
    <section class="friend-sect" data-outgoing-wrap hidden><h2>Sent requests</h2><ul class="friend-list" data-outgoing></ul></section>
  </div>
</section>`);
}

/* ---------- Serbian ---------- */
const MONTHS_SR = { January: 'januar', February: 'februar', March: 'mart', April: 'april', May: 'maj', June: 'jun', July: 'jul', August: 'avgust', September: 'septembar', October: 'oktobar', November: 'novembar', December: 'decembar' };
const unesc = (s) => s.replace(/&(amp|lt|gt|quot|#39);/g, (m, k) => ({ amp: '&', lt: '<', gt: '>', quot: '"', '#39': "'" }[k]));
const missing = new Set();
const KEEP = new Set(['Drivers of Race', 'Impostor In The Sky', 'Sky Harbor', 'Run For Life I: Escape the Veil, Drivers of Race', 'LT / L2', ...games.flatMap((g) => (g.cars || []).map((c) => c[0])), 'Lipa Ring', 'Ctrl', 'Esc', 'Shift', 'Tab', 'Godot 4.7', 'Linux', 'Windows', 'macOS', 'PB Studios', 'Run For Life I', 'website', 'summary_large_image', 'pbstudios.web.app',
  'en_US', 'sr_RS', 'PB', 'STUDIOS', 'Srpski', 'SR', 'RB / R1', 'RT / R2', 'LB / L1',
  'curl -fsSL https://pbstudios.web.app/install.sh | sh', 'irm https://pbstudios.web.app/install.ps1 | iex']);
function trSR(raw) {
  const t = raw.trim();
  if (/^€[\d.]+$/.test(t)) return raw.replace(t, `${t.slice(1).replace('.', ',')} €`);
  if (!t || !/[A-Za-z]{2}/.test(t) || KEEP.has(t) || /^\d+ km\/h$/.test(t) || /^Windows, macOS, Linux · /.test(t) || /^(https?:|#|pbstudios\.web\.app)/.test(t)) return raw;
  let out = SR[t];
  if (/^[\d.,]+ ?(KB|MB|GB)$/.test(t) || /^\.zip · [\d.,]+ ?(MB|GB)$/.test(t)) return raw;
  if (out === undefined) {
    const v = t.match(/^Version ([\d.]+) · Free · Windows, macOS and Linux$/);
    if (v) out = `Verzija ${v[1]} · Besplatno · Windows, macOS i Linux`;
    const l = t.match(/^([\d.]+) \(latest\)$/);
    if (l) out = `${l[1]} (najnovija)`;
    const m = t.match(/^(\d{1,2}) ([A-Z][a-z]+) (\d{4})$/);
    if (m && MONTHS_SR[m[2]]) out = `${m[1]}. ${MONTHS_SR[m[2]]} ${m[3]}.`;
    const hp = t.match(/^(\d+) hp$/);
    if (hp) out = `${hp[1]} KS`;
    const shot = t.match(/^Screenshot: (.+)$/);
    if (shot) out = `Slika iz igre: ${SR[shot[1]] || shot[1]}`;
    const n = t.match(/^(\d+) of (\d+)$/);
    if (n) out = `${n[1]} od ${n[2]}`;
  }
  if (out === undefined) { missing.add(t); return raw; }
  return raw.replace(t, out);
}

function trJSON(v) {
  if (typeof v === 'string') return SR[v] ?? v;
  if (Array.isArray(v)) return v.map(trJSON);
  if (v && typeof v === 'object') {
    const o = {};
    for (const [k, x] of Object.entries(v)) {
      if ((k === 'url' || k === 'item' || k === '@id') && typeof x === 'string' && x.startsWith(site.url) && !x.includes('/assets/')) o[k] = site.url + '/sr' + x.slice(site.url.length);
      else o[k] = trJSON(x);
    }
    return o;
  }
  return v;
}
function toSerbian(html, p) {
  const parts = html.split(/(<script\b[\s\S]*?<\/script>|<style\b[\s\S]*?<\/style>|<[^>]+>)/);
  const out = parts.map((seg) => {
    if (!seg) return seg;
    if (seg.startsWith('<script type="application/ld+json">')) {
      const json = seg.slice('<script type="application/ld+json">'.length, -'</script>'.length);
      return `<script type="application/ld+json">${JSON.stringify(trJSON(JSON.parse(json))).replace(/</g, '\\u003c')}</script>`;
    }
    if (seg.startsWith('<script') || seg.startsWith('<style')) return seg;
    if (seg.startsWith('<')) {
      if (/^<meta (name="(robots|viewport)"|property="og:(type|url|image)")/.test(seg) || /name="twitter:card"/.test(seg)) return seg;
      return seg
        .replace(/ (alt|title|aria-label|placeholder|content|data-share-title|data-title)="([^"]*)"/g, (m, k, v) => {
          const t = unesc(v);
          if (KEEP.has(t.trim())) return m;
          const r = trSR(t);
          return ` ${k}="${esc(r)}"`;
        })
        .replace(/ (href|action)="(\/[^"]*)"/g, (m, k, v) => (/^\/(assets\/|sr\/|site\.webmanifest|favicon)/.test(v) ? m : ` ${k}="/sr${v}"`));
    }
    const t = unesc(seg);
    if (KEEP.has(t.trim())) return seg;
    return esc(trSR(t)).replace(/&#39;/g, "'");
  }).join('');
  const url = abs(p);
  return out
    .replace('<html lang="en" id="top">', '<html lang="sr" id="top">')
    .replace(`<link rel="canonical" href="${url}">`, `<link rel="canonical" href="${abs('/sr' + p)}">`)
    .replace(`<meta property="og:url" content="${url}">`, `<meta property="og:url" content="${abs('/sr' + p)}">`)
    .replace('<meta property="og:locale" content="en_US">\n<meta property="og:locale:alternate" content="sr_RS">', '<meta property="og:locale" content="sr_RS">\n<meta property="og:locale:alternate" content="en_US">')
    .replace(/<a class="langsw" href="\/sr([^"]*)" hreflang="sr" lang="sr" title="Srpski">SR<\/a>/, (m, q) => `<a class="langsw" href="${q}" hreflang="en" lang="en" title="English">EN</a>`);
}

/* ---------- write ---------- */
function write(rel, content) {
  const file = path.join(DIST, rel);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, content);
}

(async () => {
for (const repo of new Set([...games.map((g) => g.repo), site.app.repo])) RELEASES[repo] = await fetchReleases(repo);

fs.rmSync(DIST, { recursive: true, force: true });
fs.cpSync(path.join(SRC, 'assets'), path.join(DIST, 'assets'), { recursive: true });
fs.copyFileSync(path.join(SRC, 'favicon.ico'), path.join(DIST, 'favicon.ico'));

const pages = [
  ['/', pageHome(), '1.0', 'weekly'],
  ['/games/', pageGames(), '0.9', 'weekly'],
  ...games.map((g) => [`/games/${g.slug}/`, pageGame(g), '1.0', 'weekly']),
  ['/run/for/life/2d/', pagePlay(), '0.9', 'monthly'],
  ['/app/', pageApp(), '0.9', 'weekly'],
  ['/news/', pageNews(), '0.7', 'weekly'],
  ...news.map((n) => [`/news/${n.slug}/`, pagePost(n), '0.6', 'yearly', n.date]),
  ['/about/', pageAbout(), '0.6', 'monthly'],
  ['/press/', pagePress(), '0.5', 'monthly'],
];
for (const [p, html] of pages) {
  write(p + 'index.html', html);
  write('sr' + p + 'index.html', toSerbian(html, p));
}
write('404.html', page404());
for (const [p, html] of [['/login/', pageLogin()], ['/signup/', pageSignup()], ['/reset/', pageReset()], ['/account/', pageAccount()], ['/friends/', pageFriends()], ['/admin/', pageAdmin()]]) {
  write(p + 'index.html', html);
  write('sr' + p + 'index.html', toSerbian(html, p));
}
if (missing.size) console.warn('Not translated to Serbian:\n  ' + [...missing].join('\n  '));

write('sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:image="http://www.google.com/schemas/sitemap-image/1.1" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${[...pages, ...pages.map(([p, h, ...rest]) => ['/sr' + p, h, ...rest])].map(([p, , prio, freq, mod]) => {
  const en = p.replace(/^\/sr\//, '/');
  const langs = [['en', en], ['sr', '/sr' + en], ['x-default', en]].map(([l, u]) => `<xhtml:link rel="alternate" hreflang="${l}" href="${abs(u)}"/>`).join('');
  const g = games.find((x) => p.replace(/^\/sr/, '') === `/games/${x.slug}/`);
  const imgs = g ? [g.images.og, g.images.capsule, ...g.screens.map((s) => `/assets/games/${g.slug}/screens/${s.name}.webp`)] : [];
  return `  <url><loc>${abs(p)}</loc>${langs}<lastmod>${mod || TODAY}</lastmod><changefreq>${freq}</changefreq><priority>${prio}</priority>${imgs.map((i) => `<image:image><image:loc>${abs(i)}</image:loc></image:image>`).join('')}</url>`;
}).join('\n')}
</urlset>
`);
// Files that must sit at the top of the site as they are (Google Search Console looks for its file here).
for (const f of fs.readdirSync(path.join(SRC, 'root'))) fs.copyFileSync(path.join(SRC, 'root', f), path.join(DIST, f));
// One-command installers: pbstudios.web.app/install.sh and /install.ps1
for (const f of ['install.sh', 'install.ps1']) write(f, fs.readFileSync(path.join(SRC, 'install', f)));
write('robots.txt', `User-agent: *\nAllow: /\nDisallow: /admin/\nDisallow: /sr/admin/\n\nSitemap: ${abs('/sitemap.xml')}\n`);
write('site.webmanifest', JSON.stringify({
  name: 'PB Studios', short_name: 'PB Studios', description: site.description, start_url: '/', display: 'standalone',
  background_color: '#1a0e0a', theme_color: '#1a0e0a',
  icons: [
    { src: '/assets/brand/icon-192.png', sizes: '192x192', type: 'image/png' },
    { src: '/assets/brand/icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any maskable' },
  ],
}, null, 2));

// The app's catalog, plus a copy bundled into the app for its first start without internet.
const cat = JSON.stringify(catalog(), null, 1);
write('api/catalog.json', cat);
if (fs.existsSync(path.join(LAUNCHER, 'src'))) fs.writeFileSync(path.join(LAUNCHER, 'src', 'catalog.fallback.json'), cat);

console.log(`Built ${pages.length * 2 + 1} pages into dist/ (css ${CSSV}, js ${JSV}); app ${appRelease().version}; ${games.map((g) => `${g.slug}: ${gameVersions(g).map((v) => v.version).join(', ')}`).join('; ')}.`);
})();
