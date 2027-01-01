/* Tests of the account link between the app and a running game, against the local Firebase emulators:
     cd accounts && npm run test:app
   Nothing here touches the real accounts. With GAME_TEST="<command>" the command runs with a real link
   (used to try the shop inside the game itself). With GAME_SLUG=mouysu as well, that is the game: bought first,
   for its real price, then started. */
const Module = require('module');
const fs = require('fs');
const os = require('os');
const path = require('path');
const assert = require('assert');
const { spawnSync, spawn } = require('child_process');

const realLoad = Module._load;
Module._load = (name, ...a) => (name === 'electron' ? { safeStorage: { isEncryptionAvailable: () => false } } : realLoad(name, ...a));
const accountLib = require('../src/lib/account');
const gamelink = require('../src/lib/gamelink');

const [EMU_AUTH, EMU_DB] = (process.env.PBS_EMU_PORTS || '9099:9123').split(':');
const DB = `http://127.0.0.1:${EMU_DB}`;
const NS = 'ns=pb-studios-default-rtdb';
const AUTH = `http://127.0.0.1:${EMU_AUTH}`;
const PROJECT = 'pb-studios';
const owner = { Authorization: 'Bearer owner', 'Content-Type': 'application/json' };
const seed = async (p, v) => { const r = await fetch(`${DB}/${p}.json?${NS}`, { method: 'PUT', headers: owner, body: JSON.stringify(v) }); assert(r.ok, `seed ${p} ${r.status}`); };
const peek = async (p) => (await fetch(`${DB}/${p}.json?${NS}`, { headers: owner })).json();
let n = 0;
const ok = (name, cond, info = '') => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? `  [${info}]` : ''}`); if (!cond) n++; };

async function player(name, email) {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-test-')), 'account.bin');
  const acc = accountLib.create({ file, emulators: true, site: 'http://localhost', platform: 'macos', T: (en) => en, openUrl() {}, onChange() {}, onBonus() {} });
  await acc.start();
  await acc.signUp(name, email, 'test-only-password', 'test-only-password');
  const uid = acc.info().uid;
  const r = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/projects/${PROJECT}/accounts:update`, { method: 'POST', headers: owner, body: JSON.stringify({ localId: uid, emailVerified: true }) });
  assert(r.ok, 'verify ' + r.status);
  await acc.reload();
  return { acc, uid };
}

(async () => {
  await seed('catalog/run-for-life', { title: 'Run For Life I', priceCents: 0, published: true });
  await seed('shop/run-for-life', require('../../Accounts/shop.json')['run-for-life']);
  const { acc, uid } = await player('Tester', 'tester@example.com');
  ok('sign up gives a player with the app bonus', acc.info().status === 'signedIn' && acc.info().credits === 100, `${acc.info().status} ${acc.info().credits}`);
  await seed(`wallets/${uid}/balance`, 1000);
  await seed(`admins/${uid}`, true);
  await seed(`verified/${uid}`, { at: 1 });

  const SLUG = process.env.GAME_SLUG || 'run-for-life';
  if (SLUG !== 'run-for-life') {
    const g = require('../../Website/src/data/games.json').find((x) => x.slug === SLUG) || { title: SLUG, priceCents: 1000 };
    await seed(`catalog/${SLUG}`, { title: g.title, priceCents: g.priceCents, currency: 'EUR', published: true });
    await seed(`shop/${SLUG}`, require('../../Accounts/shop.json')[SLUG]);
    await seed(`wallets/${uid}/balance`, g.priceCents + 700);
    await acc.buyGame(SLUG, g.priceCents);
    ok('the game is bought', acc.owns(SLUG) && acc.info().credits === 700, `${acc.info().credits}`);
  }
  const link = await gamelink.open({ slug: SLUG, account: acc });
  const [port, secret] = link.env.split(':');
  const call = async (p, body = {}, headers = { 'X-PBS-Secret': secret }) => { const r = await fetch(`http://127.0.0.1:${port}${p}`, { method: 'POST', headers, body: JSON.stringify(body) }); return { code: r.status, ...(await r.json()) }; };

  ok('no secret, no answer', (await call('/me', {}, {})).code === 403);
  ok('a web page is refused', (await call('/me', {}, { 'X-PBS-Secret': secret, Origin: 'https://example.com' })).code === 403);
  const me = await call('/me');
  ok('the game learns who plays', me.username === 'Tester' && me.credits === (SLUG === 'run-for-life' ? 1000 : 700) && me.admin === true && me.verified === true);
  ok('the shop has its things', Object.keys(me.shop).length === Object.keys(require('../../Accounts/shop.json')[SLUG]).length);
  ok('no login data reaches the game', !/token|email|@/i.test(JSON.stringify(me)));

  if (process.env.GAME_TEST) {
    const r = await new Promise((done) => { const c = spawn('bash', ['-c', process.env.GAME_TEST], { env: { ...process.env, PBS_LINK: link.env }, stdio: 'inherit' }); c.on('exit', done); });
    ok('the game finished its own test', r === 0, `code ${r}`);
  } else {
    const price = me.shop.gold_mace.priceCents;
    ok('a price the player did not see buys nothing', (await call('/buy', { item: 'gold_mace', priceCents: 1 })).error === 'price');
    const both = await Promise.all([call('/buy', { item: 'gold_mace', priceCents: price }), call('/buy', { item: 'gold_mace', priceCents: price })]);
    ok('two quick presses pay once', !both[0].error && both[1].error === 'owned' && (await peek(`wallets/${uid}/balance`)) === 1000 - price);
    ok('the look is owned', both[0].owned.includes('gold_mace'));
    const pack = await call('/buy', { item: 'coins_500', priceCents: me.shop.coins_500.priceCents });
    ok('a coin pack waits to be collected', pack.packs.length === 1);
    const cents = await peek(`wallets/${uid}/balance`);
    const again = await call('/buy', { item: 'coins_500', priceCents: me.shop.coins_500.priceCents });
    ok('Buy pressed again after a lost answer: the same pack, nothing paid', again.packs.length === 1 && again.packs[0].id === pack.packs[0].id && (await peek(`wallets/${uid}/balance`)) === cents);
    await seed(`purchases/${uid}/run-for-life/${encodeURIComponent(pack.packs[0].id)}/at`, Date.now() - 600000);
    ok('nor a second pack while the first one waits', (await call('/buy', { item: 'coins_500', priceCents: me.shop.coins_500.priceCents })).error === 'owned' && (await peek(`wallets/${uid}/balance`)) === cents);
    const c1 = await call('/collect', { id: pack.packs[0].id });
    const c2 = await call('/collect', { id: pack.packs[0].id });
    ok('collected once', c1.ok === true && !!c2.error, JSON.stringify([c1, c2]));
    ok('nothing left to collect', (await call('/me')).packs.length === 0);
    // The payment arrives, but its answer gets lost on the way back.
    const real = globalThis.fetch;
    let lost = 0;
    globalThis.fetch = async (u, o) => { const r = await real(u, o); if (o && o.method === 'PATCH' && !lost) { lost = 1; throw new TypeError('fetch failed'); } return r; };
    const ember = me.shop.ember_sword.priceCents, was = await peek(`wallets/${uid}/balance`);
    const first = await acc.buyItem('run-for-life', 'ember_sword', ember).catch((e) => ({ error: e.code || e.message }));
    globalThis.fetch = real;
    const second = await call('/buy', { item: 'ember_sword', priceCents: ember });
    ok('a lost answer is looked up, and paid once', lost === 1 && !first.error && first.owned.includes('ember_sword') && second.error === 'owned' && (await peek(`wallets/${uid}/balance`)) === was - ember, `${first.error || ''} ${second.error}`);
    await seed(`wallets/${uid}/balance`, 10);
    ok('not enough credits', (await call('/buy', { item: 'crimson_coat', priceCents: me.shop.crimson_coat.priceCents })).error === 'credits');
    ok('unknown item', !!(await call('/buy', { item: '../x', priceCents: 1 })).error);
  }
  // Saves in the account: two computers, one player.
  if (!process.env.GAME_TEST) {
    const player = (await call('/me')).player;
    ok('the game gets a number for the player, not the account id', /^[0-9a-f]{16}$/.test(player) && !uid.includes(player));
    ok('a new player has no save', (await call('/load', { player })).save === null);
    const one = await call('/save', { player, data: '{"coins":5}', seen: 0 });
    ok('the first save goes in', one.savedAt > 0 && (await peek(`progress/${uid}/run-for-life/saves/main/data`)) === '{"coins":5}', JSON.stringify(one));
    const old = await call('/save', { player, data: '{"coins":1}', seen: 0 });
    ok('an old computer does not write over it, but gets the newer save', !old.savedAt && old.save.data === '{"coins":5}' && old.save.savedAt === one.savedAt);
    const two = await call('/save', { player, data: '{"coins":9}', seen: one.savedAt });
    ok('the next save goes in', two.savedAt >= one.savedAt && (await call('/load', { player })).save.data === '{"coins":9}');
    const race = await Promise.all(['a', 'b'].map((x) => acc.saveGame('run-for-life', player, `"${x}"`, two.savedAt)));
    ok('two at the same moment: one goes in, the other is told', race.filter((x) => x.savedAt).length === 1 && race.filter((x) => x.save).length === 1, JSON.stringify(race));
    ok('another player cannot use this save', (await call('/load', { player: '0'.repeat(16) })).error === 'denied' && (await call('/save', { player: '', data: 'x', seen: 0 })).error === 'denied');
    ok('a save that is too big is refused', (await call('/save', { player, data: 'x'.repeat(60001), seen: 0 })).error === 'denied');
  }
  link.close();

  // A paid game: bought with credits, once, for the price in the store.
  if (!process.env.GAME_TEST) {
    const G = 'drivers-of-race';
    const no = async (seen) => { try { await acc.buyGame(G, seen); return ''; } catch (e) { return e.message; } };
    const money = () => peek(`wallets/${uid}/balance`);
    ok('a game that is not in the store cannot be bought', /not for sale/.test(await no(750)));
    await seed(`catalog/${G}`, { title: 'Drivers of Race', priceCents: 750, currency: 'EUR', published: false });
    ok('nor one that is not published', /not for sale/.test(await no(750)));
    await seed(`catalog/${G}/published`, true);
    await seed(`wallets/${uid}/balance`, 749);
    ok('one cent short buys nothing', /enough credits/.test(await no(750)) && (await money()) === 749 && !acc.owns(G));
    await seed(`wallets/${uid}/balance`, 1000);
    ok('a price the player did not see buys nothing', /price has changed/.test(await no(1)) && (await money()) === 1000);
    const twice = await Promise.all([no(750), no(750)]);
    ok('two quick presses pay once', twice.join('') === '' && (await money()) === 250, `${twice} ${await money()}`);
    ok('the game is in the library', acc.owns(G) && (await peek(`library/${uid}/${G}/source`)) === 'credits' && acc.info().credits === 250);
    await seed(`wallets/${uid}/balance`, 5000);
    ok('it is never sold to the same player twice', /already own/.test(await no(750)) && (await money()) === 5000);
    const other = (await player('Other', 'other@example.com')).acc;
    ok('another player does not own it', !other.owns(G));

    // The locked files: only an owner gets the key, and only the right key opens them.
    const crypto = require('crypto');
    const { seal, unseal } = require('../src/lib/seal');
    const denied = async (a) => { try { await a.gameKey(G); return ''; } catch (e) { return e.message; } };
    ok('before the key is there, the owner is told to wait', /cannot be installed yet/.test(await denied(acc)));
    await seed(`downloads/${G}`, { key: crypto.randomBytes(32).toString('base64') });
    const key = await acc.gameKey(G);
    ok('an owner gets the key', key.length === 32);
    ok('another player does not', /Buy the game first/.test(await denied(other)));
    ok('nor does somebody without an account', (await fetch(`${DB}/downloads/${G}.json?${NS}`)).status === 401);
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-seal-'));
    const [plain, locked, back] = ['plain', 'locked', 'back'].map((x) => path.join(dir, x));
    fs.writeFileSync(plain, crypto.randomBytes(3e6 + 7));
    await seal(plain, locked, key);
    ok('a locked file shows nothing of the game', !fs.readFileSync(locked).includes(fs.readFileSync(plain).subarray(0, 32)));
    await unseal(locked, back, key);
    ok('the key opens it, byte for byte', fs.readFileSync(back).equals(fs.readFileSync(plain)));
    const fails = async (k) => { try { await unseal(locked, back, k); return false; } catch { return !fs.existsSync(back); } };
    ok('a wrong key leaves nothing behind', await fails(crypto.randomBytes(32)));
    const b = fs.readFileSync(locked); b[1000] ^= 1; fs.writeFileSync(locked, b);
    ok('a changed file is refused', await fails(key));
    fs.rmSync(dir, { recursive: true, force: true });
    const l2 = await gamelink.open({ slug: G, account: acc }), l3 = await gamelink.open({ slug: G, account: other });
    const asks = async (l) => { const [p2, s2] = l.env.split(':'); return (await fetch(`http://127.0.0.1:${p2}/owns`, { method: 'POST', headers: { 'X-PBS-Secret': s2 } })).json(); };
    ok('the game learns if the player owns it', (await asks(l2)).owned === true && (await asks(l3)).owned === false);
    l2.close(); l3.close();
  }

  // Two-step sign-in. The emulator has no authenticator codes, so Google's two answers are played here.
  {
    const real = global.fetch;
    const jwt = `x.${Buffer.from(JSON.stringify({ user_id: uid, email_verified: true })).toString('base64url')}.x`;
    let asked = null;
    global.fetch = async (url, o) => {
      const answer = (code, b) => ({ ok: code === 200, status: code, json: async () => b });
      if (/signInWithPassword/.test(url)) return answer(200, { mfaPendingCredential: 'ticket', mfaInfo: [{ mfaEnrollmentId: 'phone-app', totpInfo: {} }], localId: uid, email: 'tester@example.com' });
      if (/v2\/accounts\/mfaSignIn:finalize/.test(url)) {
        asked = JSON.parse(o.body);
        return asked.totpVerificationInfo.verificationCode === '123456' ? answer(200, { idToken: jwt, refreshToken: 'r' }) : answer(400, { error: { message: 'INVALID_CODE : wrong' } });
      }
      if (/accounts:lookup/.test(url)) return answer(200, { users: [{ email: 'tester@example.com', emailVerified: true, providerUserInfo: [{ providerId: 'password' }] }] });
      if (/profiles/.test(url)) return answer(200, { username: 'Tester' });
      if (/wallets/.test(url)) return answer(200, { balance: 5, installBonusAt: 1 });
      return answer(200, null);
    };
    const two = accountLib.create({ file: path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-test-')), 'account.bin'), emulators: true, site: 'http://localhost', platform: 'macos', T: (en) => en, openUrl() {}, onChange() {}, onBonus() {} });
    const refused = async (c) => { try { await two.code(c); return ''; } catch (e) { return e.message; } };
    await two.signIn('tester@example.com', 'test-only-password');
    ok('with two-step sign-in the password alone is not enough', two.info().status === 'needsCode');
    ok('a short code is refused before asking Google', /6 digits/.test(await refused('12')) && asked === null);
    ok('a wrong code is refused', /not right/.test(await refused('000000')) && two.info().status === 'needsCode');
    await two.code('123 456');
    ok('the right code signs in', two.info().status === 'signedIn' && two.info().uid === uid && asked.mfaPendingCredential === 'ticket' && asked.mfaEnrollmentId === 'phone-app');
    global.fetch = real;
  }
  {
    await seed('catalog/free-game', { title: 'Free', priceCents: 0, currency: 'EUR', published: true });
    await seed('catalog/paid-game', { title: 'Paid', priceCents: 500, currency: 'EUR', published: true });
    ok('an installed free game goes into the library', await acc.noteFree('free-game') && (await peek(`library/${uid}/free-game`)).source === 'free' && acc.owns('free-game'));
    ok('and is saved only once', !(await acc.noteFree('free-game')));
    await seed(`admins/${uid}`, null); // the admin may add anything, a player may not
    ok('a paid game cannot get in this way', !(await acc.noteFree('paid-game')) && await peek(`library/${uid}/paid-game`) === null);
    await seed(`admins/${uid}`, true);
    const r = await fetch(`${DB}/realDownloads/app/windows.json?${NS}&x-http-method-override=PUT`, { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=UTF-8' }, body: '{".sv":{"increment":1}}' });
    ok('the website counts a download the way a browser sends it', r.ok && await peek('realDownloads/app/windows') === 1, String(r.status));
  }
  let closed = false;
  try { await call('/me'); } catch { closed = true; }
  ok('the door closes with the game', closed);
  console.log(n ? `${n} failed` : 'all passed');
  process.exit(n ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
