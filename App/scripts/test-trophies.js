/* Tests of the trophies: every rule can be reached, nothing unlocks from an empty save, and the save folder is found.
     node scripts/test-trophies.js [more catalog files]      (no internet and no accounts needed) */
const fs = require('fs');
const os = require('os');
const path = require('path');
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-trophies-'));
Object.assign(process.env, { HOME: home, USERPROFILE: home, APPDATA: path.join(home, 'AppData', 'Roaming') });
delete process.env.XDG_DATA_HOME;
const { evaluate, saveDir } = require('../src/lib/trophies');

let bad = 0;
const ok = (name, cond, info = '') => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? `  [${info}]` : ''}`); if (!cond) bad++; };
const app = fs.readFileSync(path.join(__dirname, '../src/renderer/app.js'), 'utf8');
const icons = new Set([...app.slice(app.indexOf('const ICON'), app.indexOf('const GOOGLE')).matchAll(/^\s+([a-z]+): '</gm)].map((m) => m[1]));

// A save that just meets a rule, and one that just misses it.
function make(rule, save, less) {
  if (rule.all) { rule.all.forEach((r) => make(r, save, less)); return save; }
  if (rule.any) { (less ? rule.any : rule.any.slice(0, 1)).forEach((r) => make(r, save, less)); return save; }
  if (rule.op === 'union') { rule.paths.forEach((p, i) => { save[p] = Array.from({ length: i ? 1 : rule.value - (less ? 1 : 0) }, (_, k) => 'k' + k); }); return save; }
  const keys = rule.path.split('.'), last = keys.pop();
  const o = keys.reduce((a, k) => (a[k] = a[k] || {}), save);
  const n = rule.value - (less ? 1 : 0);
  if (rule.op === 'exists') { if (!less) o[last] = 'x'; }
  else if (rule.op === 'eq') { if (!less) o[last] = rule.value; }
  else if (rule.op === 'gte') o[last] = Math.max(n, Number(o[last]) || 0);
  else if (rule.op === 'count') o[last] = Object.fromEntries(Array.from({ length: n }, (_, i) => ['k' + i, 1]));
  else if (rule.op === 'sum') o[last] = { a: n };
  else if (rule.op === 'max') o[last] = { a: n, b: 1 };
  else if (rule.op === 'lte') o[last] = rule.value + (less ? 0.1 : 0);
  else throw new Error('unknown rule ' + rule.op);
  return save;
}

const files = [path.join(__dirname, '../src/catalog.fallback.json'), ...process.argv.slice(2)];
const games = files.flatMap((f) => { const c = JSON.parse(fs.readFileSync(f, 'utf8')); return c.games || [c]; }).filter((g) => (g.trophies || []).length);
for (const g of games) {
  const dir = saveDir(g.detect);
  ok(`${g.slug}: the save folder is inside this user's home`, dir.startsWith(home) && dir.length > home.length, dir.slice(home.length));
  fs.mkdirSync(dir, { recursive: true });
  const name = ['save_1.json', 'records.json', 'record.json'].find((f) => new RegExp(g.detect.saves || '^save_').test(f));
  const file = path.join(dir, name);
  const T = g.trophies, wrong = [];
  const put = (s) => fs.writeFileSync(file, JSON.stringify(s));
  const at = (id) => evaluate(g).list.find((x) => x.id === id);
  for (const t of T) {
    if (!['en', 'sr'].every((l) => t.name[l] && t.text[l])) wrong.push(`${t.id}: a language is missing`);
    if (!icons.has(t.icon)) wrong.push(`${t.id}: no picture "${t.icon}"`);
    put(make(t.when, {}, false)); if (!at(t.id).unlocked) wrong.push(`${t.id}: cannot be reached`);
    put(make(t.when, {}, true)); if (at(t.id).unlocked) wrong.push(`${t.id}: unlocks too early`);
    put({ ...make(t.when, {}, false), cheats: true }); if (at(t.id).unlocked) wrong.push(`${t.id}: unlocks with cheats`);
  }
  ok(`${g.slug}: ${T.length} trophies, each can be reached, never too early`, !wrong.length, wrong.join('; '));
  ok(`${g.slug}: every trophy has its own id and name`, new Set(T.map((t) => t.id)).size === T.length && new Set(T.map((t) => t.name.en)).size === T.length);
  put({}); ok(`${g.slug}: an empty save unlocks nothing`, !evaluate(g).fresh.length);
  fs.writeFileSync(file, '{"rounds": 5'); ok(`${g.slug}: half a file is no problem`, !evaluate(g).fresh.length);
  put(make(T[0].when, {}, false));
  const first = evaluate(g), known = { [T[0].id]: first.list[0].at };
  fs.rmSync(file);
  const later = evaluate(g, known);
  ok(`${g.slug}: a trophy stays when the save is deleted, and is told only once`, first.fresh.includes(T[0].id) && later.list[0].unlocked && !later.fresh.length);
}
// The real game writes its file in two test rounds, and the app reads it:  GAME="<folder of the game>"
if (process.env.GAME) {
  const g = games.find((x) => x.slug === 'impostor-in-the-sky');
  const r = require('child_process').spawnSync('godot', ['--headless', '--path', process.env.GAME, '--', '--test=record'], { encoding: 'utf8', timeout: 60000 });
  ok('the game counts everything once', r.status === 0 && /RESULT OK/.test(r.stdout) && !/SCRIPT ERROR|^ERROR/m.test(r.stdout + r.stderr), ((r.stdout + r.stderr).match(/RESULT.*|SCRIPT ERROR.*/g) || ['no result']).join(' | '));
  const got = evaluate(g).fresh.sort();
  const want = ['all_jobs', 'both', 'bridge', 'crew_win', 'face', 'first', 'found', 'full', 'imp_win', 'vote', 'wind'];
  ok('the app unlocks exactly the right trophies from it', got.join() === want.join(), got.join(', '));
}
fs.rmSync(home, { recursive: true, force: true });
console.log(bad ? `${bad} failed` : 'all passed');
process.exit(bad ? 1 : 0);
