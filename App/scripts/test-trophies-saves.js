/* Tests of the trophy rules, with made-up save files in a temporary folder:  node scripts/test-trophies-saves.js */
const fs = require('fs');
const os = require('os');
const path = require('path');
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-trophies-'));
os.homedir = () => home;
process.env.APPDATA = path.join(home, 'AppData', 'Roaming'); process.env.XDG_DATA_HOME = path.join(home, '.local', 'share');
const { evaluate, saveDir } = require('../src/lib/trophies');
const games = require('../../Website/src/data/games.json');
const app = fs.readFileSync(path.join(__dirname, '../src/renderer/app.js'), 'utf8');
let bad = 0;
const ok = (name, cond, info = '') => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? `  [${info}]` : ''}`); if (!cond) bad++; };
const save = (g, files) => { const d = saveDir(g.detect); fs.rmSync(d, { recursive: true, force: true }); fs.mkdirSync(d, { recursive: true }); for (const [n, v] of Object.entries(files)) fs.writeFileSync(path.join(d, n), typeof v === 'string' ? v : JSON.stringify(v)); };
const got = (g, known) => evaluate(g, known).list.filter((x) => x.unlocked).map((x) => x.id).sort().join(' ');

for (const g of games) {
  const t = g.trophies || [];
  ok(`${g.slug} has trophies, each with its own id, both languages and a picture`, t.length > 0 && new Set(t.map((x) => x.id)).size === t.length && t.every((x) => x.name.en && x.name.sr && x.text.en && x.text.sr && app.includes(`\n    ${x.icon}: '<`)), `${t.length} ${t.filter((x) => !app.includes(`\n    ${x.icon}: '<`)).map((x) => x.icon)}`);
}
const d = games.find((g) => g.slug === 'drivers-of-race'), r = games.find((g) => g.slug === 'run-for-life');
ok('never played: nothing', got(d) === '');
save(d, { 'garage.json': { coins: 500, cars: ['orvane'], account: [], found: [], paints: [], test: {} } });
ok('a new garage unlocks nothing', got(d) === '', got(d));
save(d, { 'garage.json': { coins: 500, cars: ['orvane', 'brusk'], account: ['vantor', 'brusk'], found: ['d1'], paints: ['4', '5', '6'], test: { orvane: 40, brusk: 70 } }, 'records.json': { lipa: 94.75, trap1: 203, trap3: 251, races: 4, wins: 1, clean_laps: 9 } });
ok('what was done, and only that', got(d) === 'cars3 disc fast lap paint race test-b trap win', got(d));
const p = evaluate(d).list.find((x) => x.id === 'clean'); ok('shows how far it is', p.have === 9 && p.need === 10);
save(d, { 'garage.json': { cars: ['orvane', 'brusk', 'falka', 'merano'], account: ['norda', 'silvan', 'aurex', 'vantor'], found: Array.from({ length: 30 }, (_, i) => 'd' + i), paints: ['4', '5', '6'], test: { orvane: 95 } }, 'records.json': { lipa: 89.9, trap0: 300, races: 20, wins: 12, wins_champion: 1, wins_rain: 1, rivals: 5, clean_laps: 10 } });
ok('every trophy can be won', got(d).split(' ').length === d.trophies.length, got(d));
save(d, { 'garage.json': '{"cars": [', 'garage.json.old': { found: ['d1'] } });
ok('a half written file does no harm, old ones stay', got(d, { win: '2026-12-29T10:00:00Z' }) === 'win', got(d, { win: '2026-12-29T10:00:00Z' }));
save(r, { 'save_1.json': { saved_at: 1, area: 2, coins: 10, stats: { kills: 100 } } });
ok('Run For Life I still works', got(r) === 'caves hollow hunter start', got(r));
fs.rmSync(home, { recursive: true, force: true });
console.log(bad ? `${bad} failed` : 'all good');
process.exit(bad);
