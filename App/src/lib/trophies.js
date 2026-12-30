/* Trophies. Each game lists its trophies in the catalog with a rule over its save files
   (Godot's user://, detect.userData and detect.saves say which). The app reads every file, unlocks a trophy when any
   file meets its rule, and remembers it with the date, even if that save is deleted later. */
const fs = require('fs');
const path = require('path');
const os = require('os');
const { PLATFORM } = require('./util');

// d is the game's "detect": userData = the folder Godot makes by itself, userDir = a folder with its own name.
function saveDir(d) {
  const home = os.homedir();
  const base = PLATFORM === 'macos' ? path.join(home, 'Library', 'Application Support')
    : PLATFORM === 'windows' ? process.env.APPDATA || path.join(home, 'AppData', 'Roaming')
      : process.env.XDG_DATA_HOME || path.join(home, '.local', 'share');
  return d.userDir ? path.join(base, d.userDir) : path.join(base, PLATFORM === 'linux' ? 'godot' : 'Godot', 'app_userdata', d.userData);
}

function readSaves(game) {
  const d = game.detect;
  if (!d || !(d.userDir || d.userData)) return [];
  const dir = saveDir(d);
  const re = new RegExp(d.saves || '^save_\\d+\\.json$');
  let files = [];
  try { files = fs.readdirSync(dir).filter((f) => re.test(f)); } catch { return []; }
  const out = [];
  for (const f of files) {
    try {
      const s = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
      if (!s.cheats) out.push(s); // a game where the admin's tools were used unlocks nothing
    } catch { /* being written */ }
  }
  return out;
}

const get = (o, p) => p.split('.').reduce((a, k) => (a == null ? undefined : a[k]), o);
const size = (v) => (Array.isArray(v) ? v.length : v && typeof v === 'object' ? Object.keys(v).length : 0);
const sum = (v) => (v && typeof v === 'object' ? Object.values(v).reduce((a, b) => a + (Number(b) || 0), 0) : Number(v) || 0);

const most = (v) => (v && typeof v === 'object' ? Object.values(v).reduce((a, b) => Math.max(a, Number(b) || 0), 0) : Number(v) || 0);

// Returns { ok, have, need } — have/need are set for rules with a number to reach.
function test(rule, save) {
  if (rule.all) { const r = rule.all.map((x) => test(x, save)); return { ok: r.every((x) => x.ok) }; }
  if (rule.any) { const r = rule.any.map((x) => test(x, save)); return { ok: r.some((x) => x.ok) }; }
  const v = rule.path ? get(save, rule.path) : undefined;
  switch (rule.op) {
    case 'exists': return { ok: v !== undefined && v !== null };
    case 'eq': return { ok: v === rule.value };
    case 'gte': return { ok: (Number(v) || 0) >= rule.value, have: Math.min(Number(v) || 0, rule.value), need: rule.value };
    case 'count': return { ok: size(v) >= rule.value, have: Math.min(size(v), rule.value), need: rule.value };
    case 'sum': return { ok: sum(v) >= rule.value, have: Math.min(sum(v), rule.value), need: rule.value };
    case 'lte': return { ok: Number(v) > 0 && Number(v) <= rule.value };                     // a time to beat
    case 'max': { const m = most(v); return { ok: m >= rule.value, have: Math.min(m, rule.value), need: rule.value }; }
    case 'union': {                                                                          // different things in several lists
      const n = new Set(rule.paths.flatMap((p) => { const l = get(save, p); return Array.isArray(l) ? l : []; })).size;
      return { ok: n >= rule.value, have: Math.min(n, rule.value), need: rule.value };
    }
    default: return { ok: false };
  }
}

/**
 * evaluate(game, known) -> { list: [{ id, unlocked, at, have, need }], fresh: [ids unlocked just now] }
 * known: { [trophyId]: isoDate } already unlocked earlier (kept by the app).
 */
function evaluate(game, known = {}) {
  const saves = readSaves(game);
  const fresh = [];
  const list = (game.trophies || []).map((t) => {
    let best = { ok: false, have: 0, need: 0 };
    for (const s of saves) {
      const r = test(t.when, s);
      if (r.ok) { best = r; break; }
      if ((r.have || 0) > (best.have || 0)) best = r;
    }
    let at = known[t.id] || null;
    if (best.ok && !at) { at = new Date().toISOString(); fresh.push(t.id); }
    return { id: t.id, unlocked: !!at, at, have: best.have || 0, need: best.need || 0 };
  });
  return { list, fresh };
}

module.exports = { evaluate, saveDir };
