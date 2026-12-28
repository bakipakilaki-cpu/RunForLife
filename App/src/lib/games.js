/* Installing, starting and removing games, plus desktop icons and app-menu entries
   for Windows (Start menu), macOS (Applications/Launchpad/Spotlight) and Linux (.desktop). */
const fs = require('fs');
const path = require('path');
const os = require('os');
const { spawn, execFile, execFileSync } = require('child_process');
const { PLATFORM, dirSize, UA } = require('./util');
const { download } = require('./download');
const { unseal } = require('./seal');

const run = (cmd, args) => new Promise((ok, bad) => execFile(cmd, args, { maxBuffer: 1 << 24 }, (e, out, err) => (e ? bad(new Error((err || e.message).toString().trim())) : ok(out))));
const META = '.pbstudios';

/* ---------- install ---------- */
async function extract(zip, dest) {
  fs.mkdirSync(dest, { recursive: true });
  if (PLATFORM === 'macos') return run('ditto', ['-x', '-k', zip, dest]);
  const extractZip = require('extract-zip');
  return extractZip(zip, { dir: path.resolve(dest) });
}

// Find what to start inside an extracted game.
function findEntry(dir, hint) {
  const list = fs.readdirSync(dir);
  if (hint && list.includes(hint)) return hint;
  if (PLATFORM === 'macos') return list.find((f) => f.endsWith('.app'));
  if (PLATFORM === 'windows') return list.find((f) => /\.exe$/i.test(f) && !/console/i.test(f));
  return list.find((f) => /\.(x86_64|arm64|AppImage)$/.test(f)) || list.find((f) => !f.includes('.') && fs.statSync(path.join(dir, f)).isFile());
}

async function freeSpace(dir) {
  try { const s = await fs.promises.statfs(dir); return s.bavail * s.bsize; } catch { return Infinity; }
}

/**
 * install({ game, version, libraryDir, signal, getKey(), onPhase(phase), onProgress(p) }) -> install record
 * Downloads the zip of `version` for this computer, unpacks it next to the old copy and swaps
 * them, so a failed or cancelled update never breaks the version that is already installed.
 */
async function install({ game, version, libraryDir, title, signal, getKey, onPhase, onProgress }) {
  const file = version.files[PLATFORM];
  if (!file) throw new Error('This version is not available for your computer.');
  const tmp = path.join(libraryDir, '.pbstudios-tmp');
  fs.mkdirSync(tmp, { recursive: true });
  const need = (file.size || 0) * (file.locked ? 3.3 : 2.3);
  if (need && (await freeSpace(libraryDir)) < need) throw new Error(`Not enough free disk space. You need about ${Math.ceil(need / 1e9)} GB.`);

  const zip = path.join(tmp, `${game.slug}-${version.version}.zip`);
  const stage = path.join(tmp, `${game.slug}-${version.version}-new`);
  fs.rmSync(stage, { recursive: true, force: true });
  onPhase('download');
  // A paid game: the key first, so nobody downloads files they cannot open.
  const key = file.locked ? await getKey() : null;
  const got = key ? `${zip}.locked` : zip;
  await download({ url: file.url, dest: got, size: file.size, sha256: file.sha256, signal, onProgress });
  if (signal.aborted) { fs.rmSync(got, { force: true }); throw new Error('cancelled'); }
  onPhase('install');
  try {
    if (key) {
      await unseal(got, zip, key, signal).catch((e) => { throw signal.aborted ? e : new Error('The game files could not be unlocked. Please try again.'); });
      fs.rmSync(got, { force: true });
    }
    await extract(zip, stage);
    let entry = findEntry(stage, game.launch && game.launch[PLATFORM]);
    if (!entry) throw new Error('The game files look incomplete. Please try again.');
    if (PLATFORM === 'macos') {
      const nice = `${title}.app`;
      if (entry !== nice) { fs.renameSync(path.join(stage, entry), path.join(stage, nice)); entry = nice; }
      await run('xattr', ['-dr', 'com.apple.quarantine', path.join(stage, entry)]).catch(() => {});
    } else if (PLATFORM === 'linux') {
      fs.chmodSync(path.join(stage, entry), 0o755);
    }
    // Icon for shortcuts and menus.
    fs.mkdirSync(path.join(stage, META), { recursive: true });
    await saveIcon(game.icon, path.join(stage, META)).catch(() => {});

    const final = path.join(libraryDir, game.slug);
    const old = path.join(tmp, `${game.slug}-old-${Date.now()}`);
    if (fs.existsSync(final)) fs.renameSync(final, old);
    try { fs.renameSync(stage, final); } catch (e) { if (fs.existsSync(old)) fs.renameSync(old, final); throw e; }
    fs.rm(old, { recursive: true, force: true }, () => {});
    if (PLATFORM === 'macos') registerMacApp(path.join(final, entry));
    return { version: version.version, dir: final, entry, size: dirSize(final), installedAt: new Date().toISOString() };
  } finally {
    fs.rmSync(got, { force: true });
    fs.rmSync(zip, { force: true });
    fs.rmSync(stage, { recursive: true, force: true });
  }
}

async function saveIcon(url, dir) {
  if (!url) return;
  const r = await fetch(url, { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(15000) });
  if (!r.ok) return;
  const png = Buffer.from(await r.arrayBuffer());
  fs.writeFileSync(path.join(dir, 'icon.png'), png);
  // Windows shortcuts want .ico: a single 256 px PNG inside an ICO header works on Windows Vista and newer.
  const head = Buffer.alloc(22);
  head.writeUInt16LE(0, 0); head.writeUInt16LE(1, 2); head.writeUInt16LE(1, 4);
  head.writeUInt8(0, 6); head.writeUInt8(0, 7); head.writeUInt8(0, 8); head.writeUInt8(0, 9);
  head.writeUInt16LE(1, 10); head.writeUInt16LE(32, 12); head.writeUInt32LE(png.length, 14); head.writeUInt32LE(22, 18);
  fs.writeFileSync(path.join(dir, 'icon.ico'), Buffer.concat([head, png]));
}

function registerMacApp(appPath) {
  const ls = '/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister';
  execFile(ls, ['-f', appPath], () => {});
  execFile('mdimport', [appPath], () => {});
}

function verify(rec) {
  return !!(rec && rec.dir && rec.entry && fs.existsSync(path.join(rec.dir, rec.entry)));
}

async function uninstall(rec) {
  if (!rec || !rec.dir) return;
  if (rec.external) {
    // A copy the app found but did not install: remove only the game itself, never its folder.
    const target = path.join(rec.dir, rec.entry);
    if (fs.existsSync(target)) await require('electron').shell.trashItem(target);
    return;
  }
  if (fs.existsSync(path.join(rec.dir, META))) await fs.promises.rm(rec.dir, { recursive: true, force: true });
}

/* ---------- play ---------- */
function launch(rec, onExit, link) {
  const target = path.join(rec.dir, rec.entry);
  let child;
  // link: how the game reaches the account in this app (lib/gamelink.js). In the environment, not in the
  // arguments, because every user of the computer can read those.
  if (PLATFORM === 'macos') child = spawn('open', ['-W', ...(link ? ['--env', `PBS_LINK=${link}`] : []), target], { detached: true, stdio: 'ignore' });
  else child = spawn(target, [], { cwd: rec.dir, detached: true, stdio: 'ignore', env: { ...process.env, ...(link ? { PBS_LINK: link } : {}) } });
  const started = Date.now();
  let ended = false;
  const end = (err) => { if (!ended) { ended = true; onExit((Date.now() - started) / 1000, err); } };
  child.on('error', (e) => end(e));
  child.on('exit', () => end());
  child.unref();
  return child;
}

/* ---------- desktop icons and menus ---------- */
const desktopDir = () => {
  try { const { app } = require('electron'); return app.getPath('desktop'); } catch { /* not in electron */ }
  if (PLATFORM === 'linux') { try { return execFileSync('xdg-user-dir', ['DESKTOP']).toString().trim(); } catch { /* none */ } }
  return path.join(os.homedir(), 'Desktop');
};
const safe = (t) => t.replace(/[\\/:*?"<>|]/g, '');
const deQuote = (p) => `"${p.replace(/(["`$\\])/g, '\\$1')}"`;

function linuxEntry(rec, title, comment) {
  const target = path.join(rec.dir, rec.entry);
  const icon = path.join(rec.dir, META, 'icon.png');
  return `[Desktop Entry]\nType=Application\nName=${title}\nComment=${comment || ''}\nExec=${deQuote(target)}\nPath=${rec.dir}\n${fs.existsSync(icon) ? `Icon=${icon}\n` : ''}Terminal=false\nCategories=Game;ActionGame;\nStartupNotify=true\n`;
}

function shortcutPath(kind, slug, title) {
  if (kind === 'desktop') {
    const d = desktopDir();
    if (PLATFORM === 'windows') return path.join(d, `${safe(title)}.lnk`);
    if (PLATFORM === 'macos') return path.join(d, `${safe(title)}.app`);
    return path.join(d, `pbstudios-${slug}.desktop`);
  }
  if (PLATFORM === 'windows') return path.join(process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'), 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'PB Studios', `${safe(title)}.lnk`);
  if (PLATFORM === 'linux') return path.join(process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'applications', `pbstudios-${slug}.desktop`);
  return null; // macOS: games live in ~/Applications, so Launchpad and Spotlight find them by themselves.
}

function addShortcut(kind, slug, rec, title, comment) {
  const p = shortcutPath(kind, slug, title);
  const target = path.join(rec.dir, rec.entry);
  // macOS menu: nothing to create (the game already sits in ~/Applications). Return a marker, never the app path.
  if (!p) return PLATFORM === 'macos' && kind === 'menu' ? 'applications-folder' : null;
  fs.mkdirSync(path.dirname(p), { recursive: true });
  if (PLATFORM === 'windows') {
    const { shell } = require('electron');
    const ico = path.join(rec.dir, META, 'icon.ico');
    const ok = shell.writeShortcutLink(p, 'create', { target, cwd: rec.dir, description: comment || title, ...(fs.existsSync(ico) ? { icon: ico, iconIndex: 0 } : {}) });
    if (!ok) throw new Error('Could not create the shortcut.');
  } else if (PLATFORM === 'macos') {
    fs.rmSync(p, { force: true });
    fs.symlinkSync(target, p);
  } else {
    fs.writeFileSync(p, linuxEntry(rec, title, comment), { mode: 0o755 });
    fs.chmodSync(p, 0o755);
    if (kind === 'desktop') execFile('gio', ['set', p, 'metadata::trusted', 'true'], () => {});
    else execFile('update-desktop-database', [path.dirname(p)], () => {});
  }
  return p;
}

function removeShortcut(p) {
  if (!p || !path.isAbsolute(p) || /\.pbstudios-tmp|[\\/]PB Studios[\\/][^\\/]+[\\/][^\\/]+\.app$/.test(p)) return;
  try { if (fs.lstatSync(p)) fs.rmSync(p, { force: true }); } catch { /* already gone */ }
  if (PLATFORM === 'windows') { try { fs.rmdirSync(path.dirname(p)); } catch { /* not empty */ } }
}

module.exports = { install, uninstall, launch, verify, addShortcut, removeShortcut, shortcutPath, findEntry };

/* ---------- find a copy that is already on this computer ----------
   (downloaded by hand from the website, or installed before the app existed) */
const ZIP_SIZES = {};
// Read only the end of a release zip over the network (its table of contents) to learn file sizes.
async function zipEntrySizes(url) {
  if (ZIP_SIZES[url]) return ZIP_SIZES[url];
  const tail = await fetch(url, { headers: { 'User-Agent': UA, Range: 'bytes=-70000' }, signal: AbortSignal.timeout(20000) });
  if (tail.status !== 206) return {};
  const total = Number((/\/(\d+)$/.exec(tail.headers.get('content-range') || '') || [])[1] || 0);
  const buf = Buffer.from(await tail.arrayBuffer());
  const start = total - buf.length;
  const e = buf.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  if (e < 0) return {};
  const cdSize = buf.readUInt32LE(e + 12), cdOff = buf.readUInt32LE(e + 16);
  let cd;
  if (cdOff >= start) cd = buf.subarray(cdOff - start, cdOff - start + cdSize);
  else {
    const r = await fetch(tail.url || url, { headers: { 'User-Agent': UA, Range: `bytes=${cdOff}-${cdOff + cdSize - 1}` }, signal: AbortSignal.timeout(20000) });
    cd = Buffer.from(await r.arrayBuffer());
  }
  const out = {};
  for (let p = 0; p + 46 <= cd.length && cd.readUInt32LE(p) === 0x02014b50;) {
    const n = cd.readUInt16LE(p + 28), x = cd.readUInt16LE(p + 30), c = cd.readUInt16LE(p + 32);
    out[cd.toString('utf8', p + 46, p + 46 + n)] = cd.readUInt32LE(p + 24);
    p += 46 + n + x + c;
  }
  ZIP_SIZES[url] = out;
  return out;
}

function shallowFind(roots, test, depth = 3) {
  const found = [];
  const walk = (d, level) => {
    let list = [];
    try { list = fs.readdirSync(d, { withFileTypes: true }); } catch { return; }
    for (const e of list) {
      if (e.name.startsWith('.') || e.name === 'node_modules' || e.name === 'Library') continue;
      const p = path.join(d, e.name);
      if (test(e, p)) found.push(p);
      else if (e.isDirectory() && level < depth && !e.name.endsWith('.app')) walk(p, level + 1);
    }
  };
  for (const r of roots) walk(r, 1);
  return found;
}

// The version of a copy found on disk: from the app itself, or by matching its size to each release.
async function identify(file, versions) {
  if (PLATFORM === 'macos') {
    const v = await run('plutil', ['-extract', 'CFBundleShortVersionString', 'raw', path.join(file, 'Contents', 'Info.plist')]).catch(() => '');
    if (/^\d+\.\d+\.\d+/.test(v.trim())) return v.trim().split('.').slice(0, 3).join('.');
  }
  if (PLATFORM === 'windows') {
    const v = await run('powershell.exe', ['-NoProfile', '-Command', `(Get-Item -LiteralPath '${file.replace(/'/g, "''")}').VersionInfo.ProductVersion`]).catch(() => '');
    if (/^\d+\.\d+\.\d+/.test(v.trim())) return v.trim().split('.').slice(0, 3).join('.');
  }
  try {
    const size = fs.statSync(file).size;
    for (const v of versions) {
      const f = v.files[PLATFORM];
      if (!f) continue;
      const sizes = await zipEntrySizes(f.url).catch(() => ({}));
      if (Object.entries(sizes).some(([name, s]) => s === size && path.basename(name) === path.basename(file))) return v.version;
    }
  } catch { /* unknown */ }
  return null;
}

async function detect(game, versions, libraryDir) {
  const hint = (game.launch || {})[PLATFORM];
  const home = os.homedir();
  let hits = [];
  if (PLATFORM === 'macos') {
    const id = (game.detect || {}).macosBundleId;
    if (id) hits = (await run('mdfind', [`kMDItemCFBundleIdentifier == '${id.replace(/'/g, '')}'`]).catch(() => '')).split('\n').filter(Boolean);
    if (!hits.length) hits = shallowFind(['/Applications', path.join(home, 'Applications'), path.join(home, 'Downloads'), path.join(home, 'Desktop')], (e) => e.isDirectory() && e.name === hint, 3);
    hits = hits.filter((p) => !p.startsWith('/Volumes/') && !p.includes('/.Trash/') && !p.includes('/AppTranslocation/'));
  } else {
    const roots = ['Downloads', 'Desktop', 'Documents', 'Games', 'Igre'].map((d) => path.join(home, d));
    if (PLATFORM === 'windows') roots.push('C:\\Games', path.join(process.env.LOCALAPPDATA || '', 'Programs'));
    hits = shallowFind(roots, (e) => e.isFile() && e.name === hint, 3);
  }
  hits = hits.filter((p) => !p.startsWith(libraryDir + path.sep) && !p.includes('.pbstudios-tmp'));
  if (!hits.length) return null;
  // Prefer the newest version among the copies found.
  let best = null;
  for (const p of hits.slice(0, 6)) {
    const version = await identify(p, versions);
    if (!best || (version && (!best.version || version.localeCompare(best.version, undefined, { numeric: true }) > 0))) best = { file: p, version };
  }
  return { dir: path.dirname(best.file), entry: path.basename(best.file), version: best.version || '?', external: true, size: PLATFORM === 'macos' ? dirSize(best.file) : fs.statSync(best.file).size, installedAt: new Date().toISOString() };
}

module.exports.detect = detect;
module.exports.identify = identify;
