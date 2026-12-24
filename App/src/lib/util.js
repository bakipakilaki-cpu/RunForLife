/* Small helpers shared by the main process: JSON files, versions, paths, HTTP. */
const fs = require('fs');
const path = require('path');
const os = require('os');

const PLATFORM = process.platform === 'darwin' ? 'macos' : process.platform === 'win32' ? 'windows' : 'linux';

function readJSON(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return fallback; }
}

// Write through a temp file so a crash never leaves half a file behind.
function writeJSON(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(data, null, 1));
  fs.renameSync(tmp, file);
}

function cmpVer(a, b) {
  const x = String(a).split('.').map(Number), y = String(b).split('.').map(Number);
  for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
  return 0;
}

function defaultLibraryDir() {
  const home = os.homedir();
  if (PLATFORM === 'macos') return path.join(home, 'Applications', 'PB Studios');
  if (PLATFORM === 'windows') return path.join(process.env.LOCALAPPDATA || path.join(home, 'AppData', 'Local'), 'PB Studios', 'Games');
  return path.join(process.env.XDG_DATA_HOME || path.join(home, '.local', 'share'), 'pb-studios', 'games');
}

const UA = 'PBStudiosApp';
async function getJSON(url, { etag, timeout = 15000 } = {}) {
  const headers = { 'User-Agent': UA, Accept: 'application/json' };
  if (url.includes('api.github.com')) headers.Accept = 'application/vnd.github+json';
  if (etag) headers['If-None-Match'] = etag;
  const r = await fetch(url, { headers, signal: AbortSignal.timeout(timeout) });
  if (r.status === 304) return { notModified: true, etag };
  if (!r.ok) throw new Error(`HTTP ${r.status} for ${url}`);
  return { data: await r.json(), etag: r.headers.get('etag') || '' };
}

function dirSize(dir) {
  let total = 0;
  const walk = (d) => {
    let list = [];
    try { list = fs.readdirSync(d, { withFileTypes: true }); } catch { return; }
    for (const e of list) {
      const p = path.join(d, e.name);
      if (e.isSymbolicLink()) continue;
      if (e.isDirectory()) walk(p);
      else { try { total += fs.statSync(p).size; } catch { /* gone */ } }
    }
  };
  walk(dir);
  return total;
}

module.exports = { PLATFORM, readJSON, writeJSON, cmpVer, defaultLibraryDir, getJSON, dirSize, UA };
