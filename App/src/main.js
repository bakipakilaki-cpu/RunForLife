/* PB Studios App: main process. Window and themes, the game catalog, installs, updates. */
const { app, BrowserWindow, ipcMain, nativeTheme, shell, dialog, Menu, systemPreferences, Notification, powerSaveBlocker, net } = require('electron');
const fs = require('fs');
const path = require('path');
const { PLATFORM, readJSON, writeJSON, cmpVer, defaultLibraryDir, getJSON } = require('./lib/util');
const games = require('./lib/games');
const selfupdate = require('./lib/selfupdate');
const trophies = require('./lib/trophies');
const accountLib = require('./lib/account');
const gamelink = require('./lib/gamelink');

const SITE = 'https://pbstudios.web.app';
const CATALOG_URL = process.env.PBS_CATALOG || `${SITE}/api/catalog.json`;
const APP_REPO = 'bakipakilaki-cpu/RunForLife';
const APP_PREFIX = 'app-v';
const PROTOCOL = 'pbstudios';
// A test copy for friends (scripts/build-test.js): its own name and data, one game that is packed inside, no updates and
// no pbstudios:// links, so the real app on the same computer never notices it.
const TEST = require('../package.json').pbsTest || null;
// Development only: PBS_EMULATORS=1 signs in against the local Firebase emulators, PBS_SITE=<url> uses a local website.
const DEV_EMULATORS = !app.isPackaged && process.env.PBS_EMULATORS === '1';
const ACCOUNT_SITE = (!app.isPackaged && process.env.PBS_SITE) || SITE;

/* ---------- single instance + deep links (pbstudios://install/<slug>?version=1.1.0) ---------- */
// Developer aid: PBS_DATA=<folder> runs a second, separate copy with its own data (used for screenshots).
if (process.env.PBS_DATA && !app.isPackaged) app.setPath('userData', process.env.PBS_DATA);
if (process.env.PBS_SHOT && !app.isPackaged) app.commandLine.appendSwitch('disable-backgrounding-occluded-windows');
if (!app.requestSingleInstanceLock()) { app.quit(); process.exit(0); }
const PICTURE = !!process.env.PBS_SHOT && !app.isPackaged;
if (PICTURE && process.platform === 'darwin') app.setActivationPolicy('accessory'); // no Dock icon, never comes to the front
if (TEST || (process.env.PBS_DATA && !app.isPackaged)) { /* a test copy must not take over pbstudios:// links */ }
else if (process.defaultApp) app.setAsDefaultProtocolClient(PROTOCOL, process.execPath, [path.resolve(process.argv[1] || '.')]);
else app.setAsDefaultProtocolClient(PROTOCOL);
let pendingLink = process.argv.find((a) => a.startsWith(PROTOCOL + '://')) || null;
app.on('open-url', (e, url) => { e.preventDefault(); handleLink(url); });
app.on('second-instance', (e, argv) => {
  const url = argv.find((a) => a.startsWith(PROTOCOL + '://'));
  if (win) { if (win.isMinimized()) win.restore(); win.show(); win.focus(); }
  if (url) handleLink(url);
});

/* ---------- state ---------- */
const DATA = app.getPath('userData');
const F = { trophies: path.join(DATA, 'trophies.json'), settings: path.join(DATA, 'settings.json'), installs: path.join(DATA, 'installs.json'), cache: path.join(DATA, 'catalog-cache.json'), rel: path.join(DATA, 'releases-cache.json') };
const sysLang = () => (/^(sr|hr|bs|sh|cnr)/i.test(app.getPreferredSystemLanguages()[0] || app.getLocale()) ? 'sr' : 'en');
const settings = Object.assign({
  language: '', theme: 'system', glass: 'clear', backdrop: 'mica', accent: 'brand', libraryDir: defaultLibraryDir(),
  autoUpdateGames: true, desktopShortcut: true, menuShortcut: true, hideWhilePlaying: true,
}, readJSON(F.settings, {}));
if (!settings.language) settings.language = sysLang();
const installs = readJSON(F.installs, {});
const relCache = readJSON(F.rel, {});
const unlocked = readJSON(F.trophies, {});   // slug -> { trophyId: isoDate }
const trophyState = {};                       // slug -> [{ id, unlocked, at, have, need }]
let catalog = readJSON(F.cache, null) || readJSON(path.join(__dirname, 'catalog.fallback.json'), { games: [], teasers: [] });
const versions = {};           // slug -> [{ version, date, files }]
const queue = [];              // [{ slug, version }]
let job = null;                // the install running now
const running = {};            // slug -> true while the game is open
const notices = [];
let appUpdate = { state: 'idle' };
let win = null;
let online = true;
let account = null;             // PB Studios account (lib/account.js), made once the app is ready
let wasSignedIn = false;

const saveSettings = () => writeJSON(F.settings, settings);
const saveInstalls = () => writeJSON(F.installs, installs);
const gameOf = (slug) => catalog.games.find((g) => g.slug === slug);
const T = (en, sr) => (settings.language === 'sr' ? sr : en);
const titleOf = (g) => (g.text && g.text.en ? g.text.en.shortTitle : g.slug);

/* ---------- send state to the window ---------- */
let sendTimer = null;
function state() {
  return {
    platform: PLATFORM, appVersion: app.getVersion(), packaged: app.isPackaged, online,
    settings, installs, catalog, versions, running, trophies: trophyState,
    queue: queue.map((q) => ({ ...q })), job: job && { slug: job.slug, version: job.version, phase: job.phase, done: job.done, total: job.total, speed: job.speed },
    appUpdate, accent: accentColor(), dark: nativeTheme.shouldUseDarkColors, notices: notices.splice(0),
    account: account ? account.info() : { status: 'loading' },
  };
}
function push() {
  if (sendTimer) return;
  sendTimer = setTimeout(() => { sendTimer = null; if (win && !win.isDestroyed()) win.webContents.send('state', state()); }, 60);
}
function notify(kind, text, slug) {
  notices.push({ kind, text, slug, id: Date.now() + Math.random() });
  push();
  if (win && !win.isFocused() && Notification.isSupported() && kind !== 'error-quiet') new Notification({ title: 'PB Studios', body: text, silent: false }).show();
}

/* ---------- catalog and versions ---------- */
async function refreshCatalog() {
  if (TEST) { useTestGame(); push(); return; }
  try {
    const { data } = await getJSON(CATALOG_URL);
    if (data && Array.isArray(data.games)) { catalog = data; writeJSON(F.cache, data); }
    online = true;
  } catch { online = false; }
  for (const g of catalog.games) if (!versions[g.slug]) versions[g.slug] = g.paidVersions || g.versions || [];
  push();
  await Promise.all(catalog.games.map(refreshVersions));
  push();
}

// The packed game counts as installed. It is looked up at every start, because the app may have moved.
function useTestGame() {
  catalog = { games: [TEST.game], teasers: [] };
  const { slug } = TEST.game, dir = path.join(process.resourcesPath, 'game');
  const was = installs[slug] || {};
  installs[slug] = { version: TEST.version, dir, entry: TEST.game.launch[PLATFORM], size: 0, installedAt: '', playTime: was.playTime || 0, lastPlayed: was.lastPlayed || null, desktop: null, menu: null };
  versions[slug] = [{ version: TEST.version, date: TEST.game.releaseDate, files: { [PLATFORM]: { url: '', size: 0 } } }];
}

async function refreshVersions(g) {
  const prefix = g.tagPrefix || 'v';
  const re = new RegExp('^' + prefix.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '(\\d+\\.\\d+\\.\\d+)$');
  const key = g.repo;
  try {
    const c = relCache[key] || {};
    const res = await getJSON(`https://api.github.com/repos/${g.repo}/releases?per_page=100`, { etag: c.etag });
    if (!res.notModified) { relCache[key] = { etag: res.etag, data: res.data.map((r) => ({ tag: r.tag_name, draft: r.draft, prerelease: r.prerelease, date: (r.published_at || '').slice(0, 10), assets: (r.assets || []).map((a) => ({ name: a.name, size: a.size, url: a.browser_download_url, digest: a.digest || '' })) })) }; writeJSON(F.rel, relCache); }
  } catch { /* offline or rate-limited: use the cache or the catalog snapshot */ }
  const rels = relCache[key] && relCache[key].data;
  if (!rels) return;
  const list = rels.filter((r) => !r.draft && !r.prerelease && re.test(r.tag)).map((r) => {
    const files = {};
    // Files of a paid game are locked. They are listed apart from "assets", so apps older than 1.3 do not offer them.
    for (const [os, name] of Object.entries(g.paidAssets || g.assets)) {
      const a = r.assets.find((x) => x.name === name);
      if (a) files[os] = { url: a.url, size: a.size, ...(g.paidAssets ? { locked: true } : {}), ...(a.digest.startsWith('sha256:') ? { sha256: a.digest.slice(7) } : {}) };
    }
    return { version: re.exec(r.tag)[1], date: r.date, files };
  }).filter((v) => Object.keys(v.files).length).sort((a, b) => cmpVer(b.version, a.version));
  if (list.length) versions[g.slug] = list;
}

// Install new versions by themselves (unless the player chose an older version on purpose).
function autoUpdate() {
  if (!settings.autoUpdateGames) return;
  for (const [slug, rec] of Object.entries(installs)) {
    const top = (versions[slug] || [])[0];
    if (!top || !gameOf(slug) || !canPlay(gameOf(slug)) || rec.pinned || rec.external || running[slug] || !top.files[PLATFORM]) continue;
    if (cmpVer(top.version, rec.version) > 0 && !queue.some((q) => q.slug === slug) && !(job && job.slug === slug)) enqueue(slug, top.version, true);
  }
}

/* ---------- install queue ---------- */
const signedIn = () => !!account && account.info().status === 'signedIn';
// A free game needs nothing; a paid one must be in the account's library.
const canPlay = (g) => !(g.priceCents > 0) || (!!account && account.owns(g.slug));
const needOwned = (slug) => { if (!canPlay(gameOf(slug))) throw new Error(T('Buy the game first.', 'Prvo kupi igru.')); };
function enqueue(slug, version, auto = false) {
  if (!signedIn()) throw new Error(T('Sign in first.', 'Prvo se prijavi.'));
  const g = gameOf(slug);
  const list = versions[slug] || [];
  const v = version ? list.find((x) => x.version === version) : list[0];
  if (g) needOwned(slug);
  if (!g || !v) throw new Error(T('This version is not available.', 'Ova verzija nije dostupna.'));
  if (!v.files[PLATFORM]) throw new Error(T('This version is not available for your computer.', 'Ova verzija nije dostupna za tvoj računar.'));
  if (running[slug]) throw new Error(T('Close the game first.', 'Prvo zatvori igru.'));
  const i = queue.findIndex((q) => q.slug === slug);
  if (i >= 0) queue.splice(i, 1);
  if (job && job.slug === slug) cancel(slug);
  queue.push({ slug, version: v.version, auto, pinned: v.version !== list[0].version });
  push();
  next();
}

async function next() {
  if (job || !queue.length) return;
  const q = queue.shift();
  const g = gameOf(q.slug);
  const v = (versions[q.slug] || []).find((x) => x.version === q.version);
  if (!g || !v) return next();
  const ctrl = new AbortController();
  job = { slug: q.slug, version: q.version, phase: 'download', done: 0, total: (v.files[PLATFORM] || {}).size || 0, speed: 0, ctrl };
  const blocker = powerSaveBlocker.start('prevent-app-suspension');
  push();
  const prev = installs[q.slug];
  const title = titleOf(g);
  try {
    fs.mkdirSync(settings.libraryDir, { recursive: true });
    const rec = await games.install({
      game: g, version: v, libraryDir: prev && !prev.external ? path.dirname(prev.dir) : settings.libraryDir, title, signal: ctrl.signal,
      getKey: () => account.gameKey(q.slug),
      onPhase: (p) => { job.phase = p; push(); },
      onProgress: (p) => { job.done = p.done; job.total = p.total; job.speed = p.speed; push(); if (win) win.setProgressBar(p.total ? p.done / p.total : 2); },
    });
    const keep = prev && !prev.external ? prev : { playTime: prev ? prev.playTime : 0, lastPlayed: prev ? prev.lastPlayed : null };
    installs[q.slug] = { ...rec, pinned: q.pinned, playTime: keep.playTime || 0, lastPlayed: keep.lastPlayed || null, desktop: keep.desktop || null, menu: keep.menu || null };
    // Shortcuts: refresh the ones that exist, create new ones on a first install.
    const desc = g.text.en.tagline;
    const first = !prev || prev.external;
    if (first ? settings.desktopShortcut : keep.desktop) installs[q.slug].desktop = safeShortcut('desktop', q.slug, installs[q.slug], title, desc);
    if (first ? settings.menuShortcut : keep.menu) installs[q.slug].menu = safeShortcut('menu', q.slug, installs[q.slug], title, desc);
    saveInstalls();
    // The copy found on the computer is now replaced: move it to the Trash so only one is left.
    if (prev && prev.external) await shell.trashItem(path.join(prev.dir, prev.entry)).catch(() => {});
    const verb = !prev ? T('is installed', 'je instalirana') : cmpVer(v.version, prev.version) > 0 ? T('is updated to', 'je ažurirana na') : T('is now on version', 'je sada na verziji');
    notify('ok', !prev ? `${title} ${verb}.` : `${title} ${verb} ${v.version}.`, q.slug);
  } catch (e) {
    if (!(e.cancelled || ctrl.signal.aborted)) notify('error', `${title}: ${e.message}`, q.slug);
  } finally {
    powerSaveBlocker.stop(blocker);
    if (win) win.setProgressBar(-1);
    job = null;
    push();
    next();
  }
}

function safeShortcut(kind, slug, rec, title, desc) {
  try { return games.addShortcut(kind, slug, rec, title, desc); } catch (e) { notify('error-quiet', `${title}: ${e.message}`, slug); return null; }
}

function cancel(slug) {
  const i = queue.findIndex((q) => q.slug === slug);
  if (i >= 0) queue.splice(i, 1);
  if (job && job.slug === slug) job.ctrl.abort();
  push();
}

/* ---------- self update ---------- */
async function checkAppUpdate(manual) {
  if (TEST) { appUpdate = { state: 'latest', latest: app.getVersion() }; push(); return; }
  if (appUpdate.state === 'downloading') return;
  appUpdate = { ...appUpdate, state: 'checking' }; push();
  try {
    const info = await selfupdate.check({ repo: APP_REPO, prefix: APP_PREFIX, current: app.getVersion() });
    appUpdate = info.available ? { state: 'available', ...info, can: selfupdate.canApply(app) } : { state: 'latest', latest: info.latest };
    if (info.available && !manual) notify('info', T(`PB Studios ${info.latest} is ready. Press Update and restart.`, `PB Studios ${info.latest} je spreman. Pritisni Ažuriraj i restartuj.`));
  } catch { appUpdate = { state: 'error' }; }
  push();
}
async function applyAppUpdate() {
  if (appUpdate.state !== 'available') return;
  const can = selfupdate.canApply(app);
  if (!can.ok) {
    if (can.reason === 'translocated' || can.reason === 'readonly') {
      dialog.showMessageBox(win, { type: 'info', message: T('Move PB Studios to your Applications folder first.', 'Prvo premesti PB Studios u folder Applications.'), detail: T('Then open it from there and press Update and restart again.', 'Zatim ga otvori odatle i ponovo pritisni Ažuriraj i restartuj.') });
    } else shell.openExternal(`${SITE}/app/`);
    return;
  }
  const info = appUpdate;
  const ctrl = new AbortController();
  appUpdate = { ...info, state: 'downloading', done: 0, total: info.size }; push();
  try {
    const r = await selfupdate.apply({ app, info, signal: ctrl.signal, onProgress: (p) => { appUpdate.done = p.done; appUpdate.total = p.total; push(); } });
    if (r.handedOff) { appUpdate = { ...info, state: 'available' }; notify('info', T('Finish the update in the installer that just opened.', 'Završi ažuriranje u instalaciji koja se upravo otvorila.')); }
  } catch (e) { appUpdate = { ...info, state: 'available' }; notify('error', e.message); }
  push();
}

/* ---------- deep links ---------- */
function handleLink(url) {
  if (!win || !win.webContents || win.webContents.isLoading() || !ready) { pendingLink = url; return; }
  let u;
  try { u = new URL(url); } catch { return; }
  const action = u.hostname; // install | game
  const slug = u.pathname.replace(/^\/+|\/+$/g, '');
  if (!gameOf(slug)) return;
  win.webContents.send('navigate', { view: 'game', slug });
  if (action === 'install') {
    const ver = u.searchParams.get('version') || undefined;
    const rec = installs[slug];
    if (rec && (!ver || rec.version === ver)) return; // already there
    try { enqueue(slug, ver); } catch (e) { notify('error', e.message, slug); }
  }
}

/* ---------- window, themes and the OS look ---------- */
function accentColor() {
  if (settings.accent !== 'system') return '#f0561d';
  try { const c = systemPreferences.getAccentColor(); if (c) return '#' + c.slice(0, 6); } catch { /* linux */ }
  return '#f0561d';
}

function applyTheme() {
  nativeTheme.themeSource = settings.theme;
  if (!win) return;
  if (PLATFORM === 'macos') win.setVibrancy(settings.glass === 'solid' ? null : 'under-window');
  if (PLATFORM === 'windows') {
    try { win.setBackgroundMaterial(settings.backdrop === 'solid' ? 'none' : settings.backdrop); } catch { /* Windows 10 */ }
    win.setTitleBarOverlay({ color: '#00000000', symbolColor: nativeTheme.shouldUseDarkColors ? '#ffffff' : '#1b1b1f', height: 44 });
  }
  push();
}

let ready = false;
function createWindow() {
  const opts = {
    width: 1280, height: 800, minWidth: 980, minHeight: 640, show: false, title: 'PB Studios',
    backgroundColor: '#00000000',
    icon: path.join(__dirname, 'renderer', 'assets', 'app-icon.png'),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true, nodeIntegration: false, autoplayPolicy: 'no-user-gesture-required', spellcheck: false },
  };
  if (PLATFORM === 'macos') Object.assign(opts, { titleBarStyle: 'hiddenInset', trafficLightPosition: { x: 20, y: 20 }, vibrancy: settings.glass === 'solid' ? undefined : 'under-window', visualEffectState: 'followWindow', transparent: false, roundedCorners: true });
  if (PLATFORM === 'windows') Object.assign(opts, { titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: '#ffffff', height: 44 }, backgroundMaterial: settings.backdrop === 'solid' ? 'none' : settings.backdrop });
  if (PLATFORM === 'linux') Object.assign(opts, { backgroundColor: '#1a0e0a', autoHideMenuBar: true });
  win = new BrowserWindow(opts);
  if (PLATFORM === 'macos') win.setWindowButtonVisibility(false); // hidden while the intro plays
  win.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  win.once('ready-to-show', () => { if (PICTURE) win.showInactive(); else win.show(); applyTheme(); });
  // Development only: with PBS_SITE the art comes from the local website, so new pictures show before they are published.
  if (ACCOUNT_SITE !== SITE && !win.localArt) {
    win.localArt = true;
    try { win.webContents.session.protocol.handle('https', (r) => net.fetch(r.url.startsWith(SITE) ? ACCOUNT_SITE + r.url.slice(SITE.length) : r.url, { bypassCustomProtocolHandlers: true })); } catch {}
  }
  // Developer aid: PBS_SHOT=file.png [PBS_VIEW=settings|game:<slug>] saves a picture of the window and quits.
  if (process.env.PBS_SHOT && !app.isPackaged) {
    win.webContents.setAudioMuted(true);
    win.webContents.setBackgroundThrottling(false);
    win.setOpacity(0); win.setIgnoreMouseEvents(true);   // stays out of the way; the page is still painted
    win.webContents.on('console-message', (e) => console.log('[page]', e.level, e.message, e.sourceId + ':' + e.lineNumber));
    setTimeout(() => {
      const [view, slug] = (process.env.PBS_VIEW || 'store').split(':');
      win.webContents.executeJavaScript("document.querySelector('#intro')?.remove(); document.body.classList.add('ready')").catch(() => {});
      win.webContents.send('navigate', { view, slug });
      setTimeout(async () => {
        try {
          const img = await win.webContents.capturePage();
          fs.writeFileSync(process.env.PBS_SHOT.replace(/\.png$/, '-page.png'), img.toPNG());
          app.exit(0);
        } catch (e) { console.error(e); app.exit(1); }
      }, 3000);
    }, Number(process.env.PBS_WAIT || 9000));
  }
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  win.webContents.setWindowOpenHandler(({ url }) => { if (/^https:\/\//.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  win.on('closed', () => { win = null; });
  if (app.isPackaged) win.webContents.on('before-input-event', (e, i) => { if ((i.control || i.meta) && ['r', 'R'].includes(i.key)) e.preventDefault(); });
}

function buildMenu() {
  if (PLATFORM !== 'macos') { Menu.setApplicationMenu(null); return; }
  const send = (view) => () => win && win.webContents.send('navigate', { view });
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: 'PB Studios', submenu: [
      { role: 'about', label: T('About PB Studios', 'O aplikaciji PB Studios') },
      { label: T('Check for Updates…', 'Proveri ažuriranja…'), click: () => checkAppUpdate(true) },
      { type: 'separator' },
      { label: T('Settings…', 'Podešavanja…'), accelerator: 'Cmd+,', click: send('settings') },
      { type: 'separator' }, { role: 'hide' }, { role: 'hideOthers' }, { role: 'unhide' }, { type: 'separator' }, { role: 'quit' },
    ] },
    { role: 'editMenu' },
    { label: T('Go', 'Idi'), submenu: [
      { label: T('Store', 'Prodavnica'), accelerator: 'Cmd+1', click: send('store') },
      { label: T('Library', 'Biblioteka'), accelerator: 'Cmd+2', click: send('library') },
      { label: T('Downloads', 'Preuzimanja'), accelerator: 'Cmd+3', click: send('downloads') },
    ] },
    { role: 'windowMenu' },
  ]));
}

// Linux AppImage: put the app itself in the app menu and register pbstudios:// links.
function linuxIntegrate() {
  if (TEST || PLATFORM !== 'linux' || !process.env.APPIMAGE) return;
  try {
    const share = process.env.XDG_DATA_HOME || path.join(require('os').homedir(), '.local', 'share');
    const icon = path.join(share, 'icons', 'hicolor', '512x512', 'apps', 'pbstudios-app.png');
    fs.mkdirSync(path.dirname(icon), { recursive: true });
    fs.copyFileSync(path.join(__dirname, 'renderer', 'assets', 'app-icon.png'), icon);
    const file = path.join(share, 'applications', 'pbstudios-app.desktop');
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, `[Desktop Entry]\nType=Application\nName=PB Studios\nComment=Install, update and play PB Studios games\nExec="${process.env.APPIMAGE}" %u\nIcon=pbstudios-app\nTerminal=false\nCategories=Game;\nMimeType=x-scheme-handler/${PROTOCOL};\nStartupWMClass=PB Studios\n`, { mode: 0o755 });
    require('child_process').execFile('xdg-mime', ['default', 'pbstudios-app.desktop', `x-scheme-handler/${PROTOCOL}`], () => {});
    require('child_process').execFile('update-desktop-database', [path.dirname(file)], () => {});
  } catch { /* not critical */ }
}

/* ---------- trophies ---------- */
function checkTrophies(quiet) {
  for (const g of catalog.games) {
    if (!g.trophies || !g.trophies.length) continue;
    const known = unlocked[g.slug] || (unlocked[g.slug] = {});
    const r = trophies.evaluate(g, known);
    trophyState[g.slug] = r.list;
    if (r.fresh.length) {
      for (const id of r.fresh) known[id] = r.list.find((x) => x.id === id).at;
      writeJSON(F.trophies, unlocked);
      if (!quiet) for (const id of r.fresh) {
        const t = g.trophies.find((x) => x.id === id);
        notify('trophy', T(`Trophy unlocked: ${t.name.en}`, `Otključan trofej: ${t.name.sr || t.name.en}`), g.slug);
      }
    }
  }
  push();
}

/* ---------- games that are already on this computer ---------- */
async function detectInstalled() {
  if (TEST) return;
  for (const g of catalog.games) {
    const rec = installs[g.slug];
    if (rec && !rec.broken) {
      // Check the version of a copy the app found earlier (it may have been replaced by hand).
      if (rec.external) {
        const v = await games.identify(path.join(rec.dir, rec.entry), versions[g.slug] || []).catch(() => null);
        if (v && v !== rec.version) { rec.version = v; saveInstalls(); push(); }
      }
      continue;
    }
    if (job && job.slug === g.slug) continue;
    try {
      const found = await games.detect(g, versions[g.slug] || [], settings.libraryDir);
      if (found) {
        installs[g.slug] = { ...found, playTime: rec ? rec.playTime || 0 : 0, lastPlayed: rec ? rec.lastPlayed : null, desktop: null, menu: null };
        saveInstalls();
        const title = titleOf(g);
        notify('info', found.version === '?' ? T(`Found ${title} on your computer.`, `Pronađena je igra ${title} na tvom računaru.`)
          : T(`Found ${title} ${found.version} on your computer.`, `Pronađena je igra ${title} ${found.version} na tvom računaru.`), g.slug);
      } else if (rec && rec.broken) { delete installs[g.slug]; saveInstalls(); }
    } catch { /* not found */ }
  }
  push();
}

/* ---------- IPC ---------- */
const H = (name, fn) => ipcMain.handle(name, async (e, ...a) => {
  if (!win || e.sender !== win.webContents) throw new Error('denied');
  try { return { ok: true, value: await fn(...a) }; } catch (err) { return { ok: false, error: err.message }; }
});
const needGame = (slug) => { if (!gameOf(slug)) throw new Error('Unknown game'); return slug; };
H('state', () => state());
H('ready', () => { ready = true; if (pendingLink) { const l = pendingLink; pendingLink = null; setTimeout(() => handleLink(l), 200); } });
H('intro-done', () => { if (PLATFORM === 'macos' && win) win.setWindowButtonVisibility(true); });
H('install', (slug, version) => enqueue(needGame(slug), version));
H('cancel', (slug) => cancel(needGame(slug)));
H('uninstall', async (slug) => {
  needGame(slug);
  if (TEST) throw new Error(T('The game is part of this test app.', 'Igra je deo ove test aplikacije.'));
  const rec = installs[slug];
  if (!rec) return;
  if (running[slug]) throw new Error(T('Close the game first.', 'Prvo zatvori igru.'));
  const title = titleOf(gameOf(slug));
  const r = await dialog.showMessageBox(win, { type: 'warning', buttons: [T('Uninstall', 'Deinstaliraj'), T('Cancel', 'Otkaži')], defaultId: 1, cancelId: 1,
    message: T(`Uninstall ${title}?`, `Deinstalirati ${title}?`), detail: rec.external
      ? T(`${path.join(rec.dir, rec.entry)} is moved to the Trash. Your saved games stay.`, `${path.join(rec.dir, rec.entry)} se premešta u Kantu za otpatke. Sačuvane igre ostaju.`)
      : T('The game files, its desktop icon and menu entry are removed. Your saved games stay.', 'Brišu se fajlovi igre, ikonica na desktopu i stavka u meniju. Sačuvane igre ostaju.') });
  if (r.response !== 0) return;
  games.removeShortcut(rec.desktop);
  games.removeShortcut(rec.menu);
  await games.uninstall(rec);
  delete installs[slug];
  saveInstalls();
  notify('ok', T(`${title} was uninstalled.`, `${title} je deinstalirana.`), slug);
});
H('play', async (slug) => {
  needGame(slug);
  if (!signedIn()) throw new Error(T('Sign in first.', 'Prvo se prijavi.'));
  needOwned(slug);
  const rec = installs[slug];
  if (!rec || running[slug]) return;
  if (!games.verify(rec)) throw new Error(T('The game files are missing. Use Repair to install them again.', 'Fajlovi igre nedostaju. Izaberi Popravi da ih ponovo instaliraš.'));
  running[slug] = true;
  // Credits and the shop inside the game. Without it the game still starts, only its shop is closed.
  const link = await gamelink.open({ slug, account }).catch((e) => { console.warn('[gamelink]', e.message); return null; });
  account.setStatus('in-game', slug);
  rec.lastPlayed = new Date().toISOString();
  saveInstalls();
  push();
  const poll = setInterval(() => checkTrophies(false), 15000);
  games.launch(rec, (secs, err) => {
    clearInterval(poll);
    if (link) link.close();
    setTimeout(() => checkTrophies(false), 1500);
    delete running[slug];
    account.setStatus('online');
    if (installs[slug]) { installs[slug].playTime = (installs[slug].playTime || 0) + Math.round(secs); saveInstalls(); }
    if (err) notify('error', err.message, slug);
    if (settings.hideWhilePlaying && win && !win.isVisible()) win.show();
    push();
    autoUpdate();
  }, link && link.env);
  if (settings.hideWhilePlaying && win) setTimeout(() => { if (running[slug] && win) win.hide(); }, 1500);
});
H('open-folder', (slug) => { const rec = installs[needGame(slug)]; if (rec) shell.showItemInFolder(path.join(rec.dir, rec.entry)); });
H('shortcut', (slug, kind, on) => {
  needGame(slug);
  const rec = installs[slug];
  if (!rec || !['desktop', 'menu'].includes(kind)) return;
  games.removeShortcut(rec[kind]);
  rec[kind] = on ? games.addShortcut(kind, slug, rec, titleOf(gameOf(slug)), gameOf(slug).text.en.tagline) : null;
  saveInstalls(); push();
});
H('repair', (slug) => { const rec = installs[needGame(slug)]; if (rec) enqueue(slug, rec.version); });
H('set', (patch) => {
  const allowed = { language: ['en', 'sr'], theme: ['system', 'light', 'dark'], glass: ['clear', 'tinted', 'solid'], backdrop: ['mica', 'acrylic', 'solid'], accent: ['system', 'brand'] };
  for (const [k, v] of Object.entries(patch || {})) {
    if (allowed[k] && allowed[k].includes(v)) settings[k] = v;
    else if (['autoUpdateGames', 'desktopShortcut', 'menuShortcut', 'hideWhilePlaying'].includes(k)) settings[k] = !!v;
  }
  saveSettings(); applyTheme(); buildMenu(); autoUpdate();
});
H('choose-folder', async () => {
  const r = await dialog.showOpenDialog(win, { properties: ['openDirectory', 'createDirectory'], defaultPath: settings.libraryDir });
  if (r.canceled || !r.filePaths[0]) return;
  settings.libraryDir = r.filePaths[0]; saveSettings(); push();
});
H('refresh', async () => { await refreshCatalog(); await detectInstalled(); checkTrophies(false); autoUpdate(); });
H('check-app-update', () => checkAppUpdate(true));
H('apply-app-update', () => applyAppUpdate());
H('open-external', (url) => { if (DEV_EMULATORS && /^https:\/\/ko-fi/.test(url)) return; if (/^https:\/\/(pbstudios\.web\.app|github\.com|ko-fi\.com)\//.test(url)) shell.openExternal(url); });

/* account: the window only ever gets the result, never the login tokens */
const str = (v) => String(v ?? '').slice(0, 200);
H('acct-signin', (email, password) => account.signIn(str(email), str(password)));
H('acct-signup', (username, email, password, password2) => account.signUp(str(username), str(email), str(password), str(password2)));
H('acct-code', (code) => account.code(str(code)));
H('acct-code-cancel', () => account.cancelCode());
H('acct-google', () => account.google(settings.language));
H('acct-google-cancel', () => account.cancelGoogle());
H('acct-reset', (email) => account.reset(str(email)));
H('acct-username', (name) => account.chooseUsername(str(name)));
H('acct-resend', () => account.resendVerify());
H('acct-reload', () => account.reload());
H('acct-signout', async () => { await account.setStatus('offline'); account.signOut(); });
H('acct-web', () => shell.openExternal(`${ACCOUNT_SITE}${settings.language === 'sr' ? '/sr' : ''}/account/`));
H('friends', () => account.friends());
H('buy-game', (slug, seen) => account.buyGame(needGame(slug), seen));
H('buy-credits', (cents) => account.buyCredits(cents));
H('friend-add', (name) => account.addFriend(str(name)));
H('friend-accept', (uid) => account.acceptFriend(str(uid)));
H('friend-decline', (uid) => account.declineFriend(str(uid)));
H('friend-cancel', (uid) => account.cancelRequest(str(uid)));
H('friend-remove', (uid) => account.removeFriend(str(uid)));

/* ---------- start ---------- */
app.setAppUserModelId(TEST ? 'rs.pbstudios.app.test' : 'rs.pbstudios.app');
app.whenReady().then(async () => {
  account = accountLib.create({
    file: path.join(DATA, DEV_EMULATORS ? 'account-emulators.bin' : 'account.bin'),
    emulators: DEV_EMULATORS, site: ACCOUNT_SITE, platform: PLATFORM, T,
    // With the local emulators nobody may pay real money: Ko-fi links go to a pretend page of the local website.
    openUrl: (url) => shell.openExternal(DEV_EMULATORS && url.startsWith('https://ko-fi.com/') ? `${ACCOUNT_SITE}/pretend-kofi?item=${encodeURIComponent(url.split('/').pop())}` : url),
    onChange: () => { push(); const on = signedIn(); if (on && !wasSignedIn) account.setStatus('online'); wasSignedIn = on; },
    onBonus: () => notify('ok', T('You got €1 in credits for using the PB Studios App.', 'Dobio si 1 € kredita za korišćenje PB Studios aplikacije.')),
  });
  account.start();
  setInterval(() => { if (signedIn()) account.setStatus(Object.keys(running)[0] ? 'in-game' : 'online', Object.keys(running)[0]); }, 5 * 60 * 1000);
  buildMenu();
  nativeTheme.themeSource = settings.theme;
  createWindow();
  nativeTheme.on('updated', applyTheme);
  if (PLATFORM === 'windows') systemPreferences.on('accent-color-changed', push);
  if (PLATFORM === 'macos') systemPreferences.subscribeNotification('AppleColorPreferencesChangedNotification', push);
  linuxIntegrate();
  // Games whose folder was deleted by hand are looked for again (or forgotten).
  if (TEST) useTestGame();
  for (const rec of Object.values(installs)) if (!games.verify(rec)) rec.broken = true;
  checkTrophies(true);
  await refreshCatalog();
  await detectInstalled();
  checkTrophies(false);
  autoUpdate();
  checkAppUpdate(false);
  setInterval(() => { refreshCatalog().then(autoUpdate); checkAppUpdate(false); }, 3 * 60 * 60 * 1000);

  // macOS: offer to move the app into Applications so it can update itself.
  if (!TEST && PLATFORM === 'macos' && app.isPackaged && !app.isInApplicationsFolder()) {
    const r = await dialog.showMessageBox(win, { type: 'question', buttons: [T('Move to Applications', 'Premesti u Applications'), T('Not now', 'Ne sada')], defaultId: 0, cancelId: 1,
      message: T('Move PB Studios to your Applications folder?', 'Premestiti PB Studios u folder Applications?'), detail: T('It then shows up in Launchpad and can update itself.', 'Tada se pojavljuje u Launchpadu i može sam da se ažurira.') });
    if (r.response === 0) { try { app.moveToApplicationsFolder(); } catch (e) { notify('error', e.message); } }
  }
});
// Friends see you as offline once the app closes.
let statusClosed = false;
app.on('will-quit', (e) => {
  if (statusClosed || !signedIn()) return;
  statusClosed = true;
  e.preventDefault();
  Promise.race([account.setStatus('offline'), new Promise((r) => setTimeout(r, 1500))]).finally(() => app.quit());
});
app.on('activate', () => { if (!win) createWindow(); else win.show(); });
app.on('window-all-closed', () => { if (PLATFORM !== 'macos') app.quit(); });
app.on('before-quit', (e) => {
  if (job && !app._confirmedQuit) {
    e.preventDefault();
    dialog.showMessageBox(win, { type: 'question', buttons: [T('Quit', 'Izađi'), T('Keep going', 'Nastavi')], defaultId: 1, cancelId: 1, message: T('A game is still installing. Quit anyway?', 'Igra se još instalira. Ipak izaći?') })
      .then((r) => { if (r.response === 0) { app._confirmedQuit = true; job && job.ctrl.abort(); app.quit(); } });
  }
});
