/* "Update and restart" for the PB Studios App itself. New app versions are GitHub releases
   tagged app-vX.Y.Z. macOS swaps the .app bundle, Windows hands over to the new installer,
   Linux replaces the AppImage (or opens the new .deb in the software installer). */
const fs = require('fs');
const path = require('path');
const os = require('os');
const { spawn, execFile } = require('child_process');
const { PLATFORM, cmpVer, getJSON } = require('./util');
const { download } = require('./download');

const ASSET = {
  macos: 'PB-Studios-macOS.zip',
  windows: 'PB-Studios-Windows-Setup.exe',
  linux: process.env.APPIMAGE ? 'PB-Studios-Linux.AppImage' : 'PB-Studios-Linux.deb',
};

// site: what our website says about the newest app, for when GitHub does not answer (too many questions from one connection).
async function check({ repo, prefix, current, site }) {
  let data;
  try { ({ data } = await getJSON(`https://api.github.com/repos/${repo}/releases?per_page=50`)); } catch (e) {
    const f = site && site.files && Object.values(site.files).find((x) => x.url.endsWith('/' + ASSET[PLATFORM]));
    if (!f || !f.sha256) throw e;
    if (cmpVer(site.latest, current) <= 0) return { available: false, latest: current };
    return { available: true, latest: site.latest, date: site.date || '', url: f.url, size: f.size, sha256: f.sha256 };
  }
  const rel = data.filter((r) => !r.draft && !r.prerelease && r.tag_name.startsWith(prefix))
    .map((r) => ({ version: r.tag_name.slice(prefix.length), date: (r.published_at || '').slice(0, 10), notes: r.body || '', assets: r.assets || [] }))
    .sort((a, b) => cmpVer(b.version, a.version))[0];
  if (!rel || cmpVer(rel.version, current) <= 0) return { available: false, latest: rel ? rel.version : current };
  const a = rel.assets.find((x) => x.name === ASSET[PLATFORM]);
  if (!a) return { available: false, latest: rel.version };
  return { available: true, latest: rel.version, date: rel.date, url: a.browser_download_url, size: a.size, sha256: (a.digest || '').replace(/^sha256:/, '') || undefined };
}

// The running .app bundle, e.g. /Applications/PB Studios.app
const macBundle = () => path.resolve(process.execPath, '..', '..', '..');

function canApply(app) {
  if (!app.isPackaged) return { ok: false, reason: 'dev' };
  if (PLATFORM === 'macos') {
    const b = macBundle();
    if (b.includes('/AppTranslocation/')) return { ok: false, reason: 'translocated' };
    try { fs.accessSync(path.dirname(b), fs.constants.W_OK); } catch { return { ok: false, reason: 'readonly' }; }
  }
  return { ok: true };
}

async function apply({ app, info, signal, onProgress }) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'pbstudios-update-'));
  const file = path.join(dir, ASSET[PLATFORM]);
  await download({ url: info.url, dest: file, size: info.size, sha256: info.sha256, signal, onProgress });
  const pid = process.pid;

  if (PLATFORM === 'macos') {
    const bundle = macBundle();
    const parent = path.dirname(bundle);
    const stage = path.join(parent, '.PB Studios update');
    fs.rmSync(stage, { recursive: true, force: true });
    await new Promise((ok, bad) => execFile('ditto', ['-x', '-k', file, stage], (e) => (e ? bad(e) : ok())));
    const next = fs.readdirSync(stage).find((f) => f.endsWith('.app'));
    if (!next) throw new Error('The update file is damaged.');
    const script = `while kill -0 ${pid} 2>/dev/null; do sleep 0.3; done
rm -rf "${bundle}.old"; mv "${bundle}" "${bundle}.old" && mv "${stage}/${next}" "${bundle}" && rm -rf "${bundle}.old" "${stage}" "${dir}"
open "${bundle}"`;
    spawn('/bin/sh', ['-c', script], { detached: true, stdio: 'ignore' }).unref();
  } else if (PLATFORM === 'windows') {
    // The same hand-off electron-updater uses: the installer closes this app, updates it and starts it again.
    spawn(file, ['--updated', '/S', '--force-run'], { detached: true, stdio: 'ignore' }).unref();
  } else if (process.env.APPIMAGE) {
    const target = process.env.APPIMAGE;
    const next = target + '.new';
    fs.copyFileSync(file, next);
    fs.chmodSync(next, 0o755);
    fs.renameSync(next, target); // the running copy keeps working until it quits
    spawn('/bin/sh', ['-c', `while kill -0 ${pid} 2>/dev/null; do sleep 0.3; done; "${target}" &`], { detached: true, stdio: 'ignore' }).unref();
  } else {
    // Installed from the .deb: hand the new package to the system's software installer.
    spawn('xdg-open', [file], { detached: true, stdio: 'ignore' }).unref();
    return { restarting: false, handedOff: true };
  }
  setTimeout(() => app.exit(0), 300);
  return { restarting: true };
}

module.exports = { check, apply, canApply };
