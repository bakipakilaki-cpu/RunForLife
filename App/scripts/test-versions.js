/* Does a new version show up when GitHub does not answer?   node scripts/test-versions.js   (no internet needed) */
const { versionsFor, reader } = require('../src/lib/releases');
const selfupdate = require('../src/lib/selfupdate');
const { PLATFORM } = require('../src/lib/util');
let bad = 0;
const ok = (name, cond, info = '') => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? `  [${info}]` : ''}`); if (!cond) bad++; };
const names = { windows: 'G-Windows.pbs', macos: 'G-macOS.pbs', linux: 'G-Linux.pbs' };
const rel = (v, o = {}) => ({ tag_name: 'g-v' + v, draft: false, prerelease: false, published_at: '2026-12-30T10:00:00Z', assets: Object.values(names).map((n) => ({ name: n, size: 5, browser_download_url: `https://x/${v}/${n}`, digest: 'sha256:aa' })), ...o });
const site = (v) => ({ version: v, date: '2026-12-30', files: Object.fromEntries(Object.entries(names).map(([os, n]) => [os, { url: `https://x/${v}/${n}`, size: 5, locked: true, sha256: 'aa' }])) });
const g = { slug: 'g', repo: 'a/b', tagPrefix: 'g-v', assets: {}, paidAssets: names, versions: [], paidVersions: [site('0.1.4'), site('0.1.3'), site('0.1.2')] };
const vs = (l) => l.map((v) => v.version).join(' ');

(async () => {
  let asked = 0, answer;
  global.fetch = async () => { asked++; await new Promise((r) => setTimeout(r, 5)); return answer(); };
  const yes = (d) => () => ({ ok: true, status: 200, json: async () => d, headers: { get: () => 'e1' } });
  const limit = () => ({ ok: false, status: 403, headers: { get: () => '' } });
  const cache = {}; let saved = 0;
  const ask = reader(cache, () => { saved++; });

  answer = yes([rel('0.1.2'), rel('0.1.1'), rel('0.2.0', { draft: true }), { ...rel('9.9.9'), tag_name: 'app-v9.9.9' }]);
  const [a, b] = await Promise.all([ask('a/b'), ask('a/b')]);
  ok('two games in one repository: one question', a && b && asked === 1 && saved === 1, `${asked}`);
  ok('GitHub answers: its list, no drafts, no other games', vs(versionsFor(g, cache['a/b'].data, true)) === '0.1.2 0.1.1');

  answer = limit;
  const fresh = await ask('a/b');
  const l = versionsFor(g, cache['a/b'].data, fresh);
  ok('too many questions: the new version still shows', !fresh && vs(l) === '0.1.4 0.1.3 0.1.2 0.1.1', vs(l));
  for (const os of ['windows', 'macos', 'linux']) ok(`and has its file for ${os}`, l[0].files[os].url.endsWith(names[os]) && l[0].files[os].locked && l[0].files[os].sha256 === 'aa');
  ok('a new computer without any list', vs(versionsFor(g, undefined, false)) === '0.1.4 0.1.3 0.1.2');
  ok('GitHub is ahead of the website', vs(versionsFor({ ...g, paidVersions: [site('0.1.1')] }, cache['a/b'].data, false)) === '0.1.2 0.1.1');
  ok('a free game too', vs(versionsFor({ ...g, paidAssets: undefined, paidVersions: undefined, assets: names, versions: [site('1.0.0')] }, undefined, false)) === '1.0.0');
  answer = () => ({ ok: false, status: 304, headers: { get: () => 'e1' } });
  ok('nothing new at GitHub counts as an answer', await ask('a/b') === true);

  // the app itself
  const file = { macos: 'PB-Studios-macOS.zip', windows: 'PB-Studios-Windows-Setup.exe', linux: process.env.APPIMAGE ? 'PB-Studios-Linux.AppImage' : 'PB-Studios-Linux.deb' }[PLATFORM];
  const s = { latest: '1.5.0', files: { x: { url: 'https://x/other.zip', size: 1, sha256: 'cc' }, y: { url: `https://x/${file}`, size: 9, sha256: 'bb' } } };
  const q = { repo: 'a/b', prefix: 'app-v', current: '1.4.3' };
  answer = limit;
  const u = await selfupdate.check({ ...q, site: s });
  ok('too many questions: the app still sees its own update', u.available && u.latest === '1.5.0' && u.url.endsWith(file) && u.sha256 === 'bb');
  ok('and none when it is the newest', !(await selfupdate.check({ ...q, current: '1.5.0', site: s })).available);
  ok('never a file without a checksum', await selfupdate.check({ ...q, site: { latest: '1.5.0', files: { y: { url: `https://x/${file}`, size: 9 } } } }).then(() => false, () => true));
  console.log(bad ? `${bad} failed` : 'all passed');
  process.exit(bad ? 1 : 0);
})();
