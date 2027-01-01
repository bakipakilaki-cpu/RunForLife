// Tests for database.rules.json against the local Realtime Database emulator.
// Run: npm test   (needs Java; the emulator only runs while the tests run)

import { test, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';

const NOW = { '.sv': 'timestamp' };
const CODE = 'PBS-AAAA-BBBB';
const OLD_CODE = 'PBS-OLD0-CODE';
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-pb-studios',
    database: { rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearDatabase();
  await env.withSecurityRulesDisabled((ctx) => ctx.database().ref().set({
    catalog: {
      'run-for-life': { title: 'Run For Life I', priceCents: 0, published: true },
      'city-life': { title: 'City Life', priceCents: 500, published: true },
      'cheap-game': { title: 'Cheap', priceCents: 100, published: true },
    },
    downloads: { 'city-life': { url: 'https://example.com/secret.zip' } },
    giftCodes: {
      [CODE]: { gameId: 'city-life', maxUses: 1, uses: 0, createdAt: 1 },
      [OLD_CODE]: { gameId: 'city-life', maxUses: 5, uses: 0, createdAt: 1, expiresAt: 2 },
    },
  }));
});

const user = (uid, verified = true) =>
  env.authenticatedContext(uid, { email: `${uid}@example.com`, email_verified: verified }).database();
const admin = () =>
  env.authenticatedContext('admin-uid', { email: 'bakipakilaki@gmail.com', email_verified: true }).database();
const guest = () => env.unauthenticatedContext().database();

const signUp = (db, uid, username) => db.ref().update({
  [`usernames/${username.toLowerCase()}`]: uid,
  [`profiles/${uid}`]: { username, createdAt: NOW },
  [`users/${uid}`]: { createdAt: NOW, lang: 'sr' },
});

async function makeFriends(a, b) {
  await assertSucceeds(user(a).ref(`friendRequests/${b}/${a}`).set({ at: NOW, username: a }));
  await assertSucceeds(user(b).ref().update({
    [`friends/${b}/${a}`]: true,
    [`friends/${a}/${b}`]: true,
    [`friendRequests/${b}/${a}`]: null,
  }));
}

test('sign up, usernames and privacy', async () => {
  await assertSucceeds(signUp(user('alice'), 'alice', 'Alice'));
  await assertFails(signUp(user('bob'), 'bob', 'alice')); // taken
  await assertFails(signUp(user('bob'), 'bob', 'Branko')); // reserved for the admin
  await assertFails(signUp(user('bob'), 'bob', 'ab')); // too short
  await assertSucceeds(signUp(admin(), 'admin-uid', 'Branko'));
  await assertFails(user('bob').ref('usernames/mallory').set('alice')); // a name for someone else

  await assertSucceeds(guest().ref('profiles/alice').get());
  await assertSucceeds(guest().ref('usernames/alice').get());
  await assertFails(guest().ref('profiles').get()); // no listing everyone
  await assertFails(guest().ref('usernames').get());
  await assertFails(guest().ref('users/alice').get());
  await assertFails(user('bob').ref('users/alice').get());
  await assertSucceeds(user('alice').ref('users/alice').get());
  await assertSucceeds(admin().ref('users').get());
  await assertFails(user('alice').ref('admins/alice').set(true));
  await assertFails(user('bob').ref('profiles/alice/bio').set('hacked'));
});

test('changing username frees the old one', async () => {
  await signUp(user('alice'), 'alice', 'Alice');
  await signUp(user('bob'), 'bob', 'Bob');
  await assertFails(user('alice').ref().update({ 'usernames/alicia': 'alice', 'profiles/alice/username': 'Alicia' }));
  await assertSucceeds(user('alice').ref().update({
    'usernames/alicia': 'alice', 'usernames/alice': null, 'profiles/alice/username': 'Alicia',
  }));
  await assertFails(user('bob').ref('usernames/alicia').remove());
  await assertSucceeds(user('alice').ref('profiles/alice/displayName').set('Ali'));
});

test('avatars', async () => {
  await assertSucceeds(user('alice').ref('avatars/alice').set('data:image/webp;base64,AAAA'));
  await assertFails(user('alice').ref('avatars/alice').set('https://evil.example/x.png'));
  await assertFails(user('bob').ref('avatars/alice').set('data:image/webp;base64,BBBB'));
});

test('friends: request, accept, unfriend', async () => {
  for (const u of ['alice', 'bob', 'carol']) await signUp(user(u), u, u);
  await assertFails(user('alice').ref('friendRequests/bob/alice').set({ at: NOW, username: 'Somebody' }));
  await assertFails(user('carol').ref('friendRequests/bob/alice').set({ at: NOW, username: 'alice' }));
  await assertSucceeds(user('alice').ref('friendRequests/bob/alice').set({ at: NOW, username: 'alice' }));
  await assertSucceeds(user('bob').ref('friendRequests/bob').get());
  await assertFails(user('carol').ref('friendRequests/bob').get());

  await assertFails(user('carol').ref('friends/bob/carol').set(true)); // no request
  await assertFails(user('alice').ref('friends/alice/bob').set(true)); // alice sent it, bob must accept
  await assertSucceeds(user('bob').ref().update({
    'friends/bob/alice': true, 'friends/alice/bob': true, 'friendRequests/bob/alice': null,
  }));
  await assertSucceeds(user('alice').ref('friends/alice').get());
  await assertFails(user('carol').ref('friends/alice').get());

  await assertSucceeds(user('bob').ref('blocked/bob/carol').set(true));
  await assertFails(user('carol').ref('friendRequests/bob/carol').set({ at: NOW, username: 'carol' }));

  await assertSucceeds(user('alice').ref().update({ 'friends/alice/bob': null, 'friends/bob/alice': null }));
});

test('sent requests list follows the request', async () => {
  for (const u of ['alice', 'bob', 'carol']) await signUp(user(u), u, u);
  await assertFails(user('alice').ref('sentRequests/alice/bob').set(true)); // no request behind it
  await assertSucceeds(user('alice').ref().update({
    'friendRequests/bob/alice': { at: NOW, username: 'alice' }, 'sentRequests/alice/bob': true,
  }));
  await assertSucceeds(user('alice').ref('sentRequests/alice').get());
  await assertFails(user('bob').ref('sentRequests/alice').get());
  await assertFails(user('carol').ref('sentRequests/alice/bob').remove());
  // Bob declines: removes both.
  await assertSucceeds(user('bob').ref().update({ 'friendRequests/bob/alice': null, 'sentRequests/alice/bob': null }));
  // Alice asks again and cancels herself.
  await assertSucceeds(user('alice').ref().update({
    'friendRequests/bob/alice': { at: NOW, username: 'alice' }, 'sentRequests/alice/bob': true,
  }));
  await assertSucceeds(user('alice').ref().update({ 'friendRequests/bob/alice': null, 'sentRequests/alice/bob': null }));
  // Asks again, Bob accepts and clears her list in the same write.
  await assertSucceeds(user('alice').ref().update({
    'friendRequests/bob/alice': { at: NOW, username: 'alice' }, 'sentRequests/alice/bob': true,
  }));
  await assertSucceeds(user('bob').ref().update({
    'friends/bob/alice': true, 'friends/alice/bob': true, 'friendRequests/bob/alice': null, 'sentRequests/alice/bob': null,
  }));
});

test('voice calls only between friends', async () => {
  for (const u of ['alice', 'bob', 'carol']) await signUp(user(u), u, u);
  await makeFriends('alice', 'bob');
  const call = { from: 'alice', to: 'bob', createdAt: NOW, status: 'ringing', offer: { type: 'offer', sdp: 'v=0' } };
  await assertSucceeds(user('alice').ref().update({ 'calls/c1': call, 'callInbox/bob/c1': { from: 'alice', at: NOW } }));
  await assertSucceeds(user('bob').ref('callInbox/bob').get());
  await assertSucceeds(user('bob').ref('calls/c1').get());
  await assertFails(user('carol').ref('calls/c1').get());
  await assertSucceeds(user('bob').ref('calls/c1').update({ answer: { type: 'answer', sdp: 'v=0' }, status: 'accepted' }));
  await assertSucceeds(user('bob').ref('calls/c1/calleeCandidates').push({ candidate: 'candidate:1', sdpMid: '0', sdpMLineIndex: 0 }));
  await assertFails(user('bob').ref('calls/c1/from').set('bob'));
  await assertFails(user('carol').ref('calls/c2').set({ from: 'carol', to: 'bob', createdAt: NOW }));
  await assertFails(user('carol').ref('callInbox/bob/c2').set({ from: 'carol', at: NOW }));
  await assertSucceeds(user('alice').ref().update({ 'calls/c1': null, 'callInbox/bob/c1': null }));
});

test('game progress: saves, trophies, strength', async () => {
  const p = { strength: 12, updatedAt: NOW, trophies: { start: 1 }, saves: { save_1: { data: '{"hp":3}', savedAt: 1 } } };
  await assertSucceeds(user('alice').ref('progress/alice/run-for-life').set(p));
  await assertSucceeds(user('alice').ref('progress/alice/run-for-life/strength').set(13));
  await assertFails(user('alice').ref('progress/bob/run-for-life').set(p));
  await assertFails(user('alice').ref('progress/alice/not-a-game').set(p));
  await assertFails(user('bob').ref('progress/alice').get());
  await assertFails(guest().ref('progress/alice').get());
  await assertFails(user('alice').ref('progress/alice/run-for-life/strength').set(-5));
});

test('library and hidden download links', async () => {
  await assertSucceeds(user('alice').ref('library/alice/run-for-life').set({ source: 'free', at: NOW }));
  await assertFails(user('alice').ref('library/alice/city-life').set({ source: 'free', at: NOW }));
  await assertFails(user('alice').ref('library/alice/city-life').set({ source: 'admin', at: NOW }));
  await assertFails(user('alice').ref('library/alice/city-life').set({ source: 'purchase', at: NOW }));
  await assertFails(user('alice').ref('library/alice/run-for-life').remove());
  await assertSucceeds(admin().ref('library/bob/city-life').set({ source: 'admin', at: NOW }));
  await assertSucceeds(user('bob').ref('downloads/city-life').get());
  await assertFails(user('alice').ref('downloads/city-life').get());
  await assertFails(guest().ref('downloads/city-life').get());
  await assertFails(user('bob').ref('downloads').get());
  await assertFails(user('alice').ref('profiles/alice/games/city-life').set(true));
});

test('gift codes', async () => {
  await signUp(user('alice'), 'alice', 'alice');
  await assertFails(user('alice').ref('giftCodes').get()); // can't list codes
  await assertSucceeds(user('alice').ref(`giftCodes/${CODE}`).get());
  await assertFails(guest().ref(`giftCodes/${CODE}`).get());

  // Each part alone is refused.
  await assertFails(user('alice').ref('library/alice/city-life').set({ source: 'code', ref: CODE, at: NOW }));
  await assertFails(user('alice').ref().update({
    'library/alice/city-life': { source: 'code', ref: CODE, at: NOW },
    [`giftCodeRedemptions/${CODE}/alice`]: NOW,
  }));
  await assertFails(user('alice').ref(`giftCodes/${CODE}/maxUses`).set(100));

  const redeem = (uid, code) => user(uid).ref().update({
    [`library/${uid}/city-life`]: { source: 'code', ref: code, at: NOW },
    [`giftCodeRedemptions/${code}/${uid}`]: NOW,
    [`giftCodes/${code}/uses`]: 1,
  });
  await assertSucceeds(redeem('alice', CODE));
  await assertFails(redeem('bob', CODE)); // max uses reached
  await assertFails(redeem('bob', OLD_CODE)); // expired
  await assertSucceeds(admin().ref(`giftCodes/PBS-NEW0-CODE`).set({ gameId: 'city-life', maxUses: 10, uses: 0, createdAt: NOW, event: 'Winter giveaway' }));
  await assertFails(user('alice').ref(`giftCodes/PBS-MINE-CODE`).set({ gameId: 'city-life', maxUses: 10, uses: 0, createdAt: NOW }));
});

test('credits: install bonus once, spend on a game', async () => {
  await assertFails(user('alice', false).ref('wallets/alice').set({ balance: 100, installBonusAt: NOW })); // email not verified
  await assertFails(user('alice').ref('wallets/alice').set({ balance: 1000, installBonusAt: NOW }));
  await assertSucceeds(user('alice').ref('wallets/alice').set({ balance: 100, installBonusAt: NOW, installPlatform: 'macos' }));
  await assertFails(user('alice').ref('wallets/alice').update({ balance: 200, installBonusAt: NOW }));
  await assertFails(user('alice').ref('wallets/alice/balance').set(5000));

  // Credits pay only for a game being added in the same write, at its catalog price.
  await assertFails(user('alice').ref().update({
    'wallets/alice/balance': 50, 'wallets/alice/lastSpend': { gameId: 'cheap-game', at: NOW },
    'library/alice/cheap-game': { source: 'credits', at: NOW },
  }));
  await assertFails(user('alice').ref('library/alice/cheap-game').set({ source: 'credits', at: NOW }));
  await assertSucceeds(user('alice').ref().update({
    'wallets/alice/balance': 0, 'wallets/alice/lastSpend': { gameId: 'cheap-game', at: NOW },
    'library/alice/cheap-game': { source: 'credits', at: NOW },
  }));
  await assertFails(user('alice').ref().update({
    'wallets/alice/balance': -500, 'wallets/alice/lastSpend': { gameId: 'city-life', at: NOW },
    'library/alice/city-life': { source: 'credits', at: NOW },
  }));
  await assertSucceeds(admin().ref('wallets/alice').update({ balance: 100, earnedCents: 100, paidCents: 1000 }));
  await assertFails(user('bob').ref('wallets/alice').get());
});

test('orders: player opens, only admin marks paid', async () => {
  await assertSucceeds(user('alice').ref('orders/alice/o1').set({ gameId: 'city-life', priceCents: 500, status: 'pending', createdAt: NOW }));
  await assertFails(user('alice').ref('orders/alice/o2').set({ gameId: 'city-life', priceCents: 1, status: 'pending', createdAt: NOW }));
  await assertFails(user('alice').ref('orders/alice/o3').set({ gameId: 'city-life', priceCents: 500, status: 'paid', createdAt: NOW }));
  await assertFails(user('alice').ref('orders/alice/o1/status').set('paid'));
  await assertFails(user('bob').ref('orders/alice').get());
  await assertSucceeds(admin().ref('orders/alice/o1').update({ status: 'paid', paidAt: NOW, method: 'paypal' }));
  // Credit packs: only the listed packs, price equal to the pack, never with a game.
  await assertSucceeds(user('alice').ref('orders/alice/c1').set({ pack: 1000, priceCents: 1000, status: 'pending', createdAt: NOW, email: 'alice@example.com' }));
  await assertFails(user('alice').ref('orders/alice/c2').set({ pack: 1000, priceCents: 500, status: 'pending', createdAt: NOW }));
  await assertFails(user('alice').ref('orders/alice/c3').set({ pack: 700, priceCents: 700, status: 'pending', createdAt: NOW }));
  await assertFails(user('alice').ref('orders/alice/c4').set({ pack: 500, gameId: 'city-life', priceCents: 500, status: 'pending', createdAt: NOW }));
  await assertFails(user('alice').ref('wallets/alice').set({ balance: 1000 }));
  await assertSucceeds(admin().ref().update({ 'orders/alice/c1/status': 'paid', 'orders/alice/c1/paidAt': NOW, 'orders/alice/c1/method': 'paypal', 'wallets/alice/balance': 1000, 'wallets/alice/paidCents': 1000 }));
  await assertFails(user('alice').ref('billing/alice').set({ paypalEmail: 'x@example.com' }));
  await assertSucceeds(user('alice').ref('billing/alice').get());
  await assertSucceeds(user('alice').ref('carts/alice/city-life').set({ at: NOW }));
});

test('bans: only the admin bans; a banned player is locked out of their own data', async () => {
  await signUp(user('alice'), 'alice', 'alice');
  await assertFails(user('alice').ref('bans/alice').set({ at: NOW }));
  await assertSucceeds(user('alice').ref('profiles/alice/bio').set('hi'));
  await assertSucceeds(admin().ref('bans/alice').set({ at: NOW, reason: 'cheating' }));
  await assertSucceeds(user('alice').ref('bans/alice').get());
  await assertFails(user('alice').ref('profiles/alice/bio').set('back'));
  await assertFails(user('alice').ref('wallets/alice').get());
  await assertFails(user('alice').ref('status/alice').set({ state: 'online', lastChanged: NOW }));
  await assertSucceeds(admin().ref('status').get());
  await assertSucceeds(admin().ref('bans/alice').remove());
  await assertSucceeds(user('alice').ref('profiles/alice/bio').set('back'));
});

/* ---------- the shop inside a game ---------- */
const SHOP = {
  'run-for-life': {
    gold_mace: { title: 'Golden Mace', priceCents: 200, kind: 'once', published: true },
    hidden: { title: 'Not yet', priceCents: 50, kind: 'once', published: false },
    coins_500: { title: '500 coins', priceCents: 100, kind: 'pack', published: true },
  },
  'city-life': { hat: { title: 'Hat', priceCents: 100, kind: 'once', published: true } },
};
const seed = (data) => env.withSecurityRulesDisabled((ctx) => ctx.database().ref().update(data));
const buyWrite = (item, pid, price, left, game = 'run-for-life') => ({
  'wallets/alice/balance': left,
  'wallets/alice/lastSpend': { gameId: game, itemId: item, purchaseId: pid, at: NOW },
  [`purchases/alice/${game}/${pid}`]: { itemId: item, priceCents: price, at: NOW },
});

test('shop: buy a look once, packs again and again, always at the shop price', async () => {
  await seed({ shop: SHOP, 'wallets/alice': { balance: 1000 } });
  const alice = user('alice').ref();
  await assertSucceeds(guest().ref('shop/run-for-life').get());
  await assertFails(user('alice').ref('shop/run-for-life/gold_mace/priceCents').set(1));
  await assertFails(alice.update(buyWrite('gold_mace', 'gold_mace', 200, 1000))); // paid nothing
  await assertFails(alice.update(buyWrite('gold_mace', 'gold_mace', 1, 999))); // own price
  await assertFails(alice.update(buyWrite('hidden', 'hidden', 50, 950))); // not on sale
  await assertFails(alice.update(buyWrite('gold_mace', 'gold_mace~2', 200, 800))); // a look is named after itself
  await assertSucceeds(alice.update(buyWrite('gold_mace', 'gold_mace', 200, 800)));
  await assertFails(alice.update(buyWrite('gold_mace', 'gold_mace', 200, 600))); // already owned
  await assertFails(user('alice').ref('purchases/alice/run-for-life/coins_500~a').set({ itemId: 'coins_500', priceCents: 100, at: NOW })); // no payment
  await assertSucceeds(alice.update(buyWrite('coins_500', 'coins_500~a', 100, 700)));
  await assertSucceeds(alice.update(buyWrite('coins_500', 'coins_500~b', 100, 600)));
  await assertFails(user('bob').ref('purchases/alice').get());
  // one payment never buys two things
  await assertFails(alice.update({ ...buyWrite('coins_500', 'coins_500~c', 100, 500), 'purchases/alice/run-for-life/coins_500~d': { itemId: 'coins_500', priceCents: 100, at: NOW } }));
  await assertFails(user('alice').ref('purchases/alice/run-for-life/gold_mace').remove());
});

test('shop: a pack is collected once', async () => {
  await seed({ shop: SHOP, 'wallets/alice': { balance: 100 } });
  await assertSucceeds(user('alice').ref().update(buyWrite('coins_500', 'coins_500~a', 100, 0)));
  await assertFails(user('alice').ref().update(buyWrite('coins_500', 'coins_500~b', 100, -100))); // no credits left
  const used = user('alice').ref('purchases/alice/run-for-life/coins_500~a/usedAt');
  await assertSucceeds(used.set(NOW));
  await assertFails(used.set(NOW));
  await assertFails(used.remove());
});

test('shop: buying a small item never unlocks the whole game', async () => {
  await seed({ shop: SHOP, 'wallets/alice': { balance: 1000 } });
  await assertFails(user('alice').ref().update({ ...buyWrite('hat', 'hat', 100, 900, 'city-life'), 'library/alice/city-life': { source: 'credits', at: NOW } }));
  await assertFails(user('alice').ref().update({ // the price of the game must not hide a free item
    'wallets/alice/balance': 500, 'wallets/alice/lastSpend': { gameId: 'city-life', itemId: 'hat', purchaseId: 'hat', at: NOW },
    'library/alice/city-life': { source: 'credits', at: NOW }, 'purchases/alice/city-life/hat': { itemId: 'hat', priceCents: 100, at: NOW },
  }));
  await assertSucceeds(user('alice').ref().update(buyWrite('hat', 'hat', 100, 900, 'city-life')));
});

test('verified badge: only the admin gives it, everyone sees it', async () => {
  await assertFails(user('alice').ref('verified/alice').set({ at: NOW }));
  await assertSucceeds(admin().ref('verified/alice').set({ at: NOW }));
  await assertSucceeds(guest().ref('verified/alice').get());
  await assertFails(user('bob').ref('verified').get());
  await assertFails(user('alice').ref('verified/alice').remove());
  await assertSucceeds(admin().ref('verified/alice').remove());
});

test('online pass: off until the admin opens it, then 10.00 for 30 days', async () => {
  const DAY = 86400000;
  const pay = (left, until) => user('alice').ref().update({
    'wallets/alice/balance': left, 'wallets/alice/lastSpend': { gameId: 'online-pass', at: NOW }, 'passes/alice': { until, paidAt: NOW },
  });
  await seed({ 'wallets/alice': { balance: 2500 }, 'config/onlinePass': { priceCents: 1000, published: false } });
  await assertFails(pay(1500, Date.now() + 29 * DAY)); // not on sale yet
  await assertFails(user('alice').ref('config/onlinePass/published').set(true));
  await assertSucceeds(admin().ref('config/onlinePass/published').set(true));
  await assertFails(user('alice').ref('passes/alice').set({ until: Date.now() + 29 * DAY, paidAt: NOW })); // no payment
  await assertFails(pay(1500, Date.now() + 60 * DAY)); // too long
  const until = Date.now() + 29 * DAY;
  await assertSucceeds(pay(1500, until));
  await assertSucceeds(pay(500, until + 30 * DAY)); // a second month is added to the first
  await assertFails(pay(-500, until + 60 * DAY));
});

// ---------- rooms of Impostor In The Sky ----------
const HOUR = 3600000;
const names = (...uids) => seed(Object.fromEntries(uids.map((u) => [`profiles/${u}/username`, u])));
const room = (uid, over = {}) => ({ host: uid, version: '0.1.0', state: 'open', max: '8', createdAt: NOW, ...over });
const makeRoom = (uid, code = '482915', over = {}) => user(uid).ref().update({ [`rooms/${code}`]: room(uid, over), [`hostRooms/${uid}`]: code });
const sit = (uid, seat, code = '482915', over = {}) => user(uid).ref().update({
  [`roomMembers/${code}/${uid}`]: { name: uid, seat: String(seat), joinedAt: NOW, ...over }, [`roomSeats/${code}/${seat}`]: uid,
});
const signal = (over = {}) => ({ type: 'offer', sdp: 'v=0', at: NOW, ice: { 0: { c: 'candidate:1 1 UDP 1 192.0.2.1 5000 typ host', m: '0', i: 0 } }, ...over });
const wipe = (uid, code = '482915') => user(uid).ref().update(Object.fromEntries(
  [...['rooms', 'roomMembers', 'roomSeats', 'roomBans', 'roomSignals'].map((p) => [`${p}/${code}`, null]), [`hostRooms/${uid}`, null]]));

test('rooms: making one', async () => {
  await names('alice', 'bob');
  await assertFails(guest().ref('rooms/482915').set(room('alice')));
  for (const bad of ['099999', '12345', '1234567', '48291a', 'ABCDEF']) await assertFails(makeRoom('alice', bad));
  await assertFails(user('alice').ref('rooms/482915').set(room('alice'))); // not noted as this host's one room
  await assertFails(makeRoom('alice', '482915', { host: 'bob' }));
  await assertFails(makeRoom('alice', '482915', { createdAt: 5 }));
  await assertFails(makeRoom('alice', '482915', { max: '9' }));
  await assertFails(makeRoom('alice', '482915', { state: 'secret' }));
  await assertFails(makeRoom('alice', '482915', { version: 'x'.repeat(13) }));
  await assertFails(makeRoom('alice', '482915', { impostor: 'bob' })); // no unknown fields, no roles
  await assertSucceeds(makeRoom('alice'));
  await assertFails(makeRoom('bob')); // the number is in use
  await assertFails(makeRoom('alice', '500000')); // one room for each host
  await assertSucceeds(user('bob').ref('rooms/482915').get());
  await assertFails(guest().ref('rooms/482915').get());
  for (const p of ['rooms', 'roomMembers', 'roomSeats', 'roomSignals', 'roomInvites', 'roomBans', 'hostRooms']) await assertFails(user('bob').ref(p).get());
  await assertFails(user('bob').ref('rooms/482915/state').set('playing'));
  await assertFails(user('bob').ref('rooms/482915').remove());
  await assertFails(user('alice').ref('rooms/482915/host').set('bob'));
  await assertFails(user('alice').ref('hostRooms/alice').remove()); // the room is still there
  await assertSucceeds(user('alice').ref('rooms/482915/state').set('playing'));
  await assertSucceeds(wipe('alice'));
  await assertSucceeds(makeRoom('alice', '500000'));
});

test('rooms: an old number can be used again, a banned player cannot play', async () => {
  await names('alice', 'bob', 'carol');
  await seed({ 'rooms/482915': { ...room('alice'), createdAt: Date.now() - 3 * HOUR }, 'hostRooms/alice': '482915', 'roomMembers/482915/carol': { name: 'carol', seat: '2', joinedAt: 1 }, 'roomSeats/482915/2': 'carol' });
  await assertFails(sit('bob', 3)); // too old to join
  await assertSucceeds(makeRoom('alice', '600000')); // the old one does not hold its host back
  await assertSucceeds(makeRoom('bob', '482915', { state: 'making' }));
  await assertSucceeds(user('bob').ref().update({ 'roomMembers/482915': null, 'roomSeats/482915': null, 'roomBans/482915': null, 'roomSignals/482915': null }));
  await assertSucceeds(sit('bob', 1));
  await assertFails(sit('carol', 2)); // still being made
  await seed({ 'bans/carol': { at: 1 } });
  await user('bob').ref('rooms/482915/state').set('open');
  await assertFails(sit('carol', 2));
  await assertFails(makeRoom('carol', '700000'));
  await assertFails(user('carol').ref('rooms/482915').get());
});

test('rooms: joining, places, leaving and being removed', async () => {
  const all = ['alice', 'p2', 'p3', 'p4', 'p5', 'p6', 'p7', 'p8', 'p9'];
  await names(...all);
  await assertFails(sit('p2', 2)); // no such room
  await makeRoom('alice');
  await assertSucceeds(sit('alice', 1));
  await assertFails(user('p2').ref('roomMembers/482915/p2').set({ name: 'p2', seat: '2', joinedAt: NOW })); // no place taken
  await assertFails(user('p2').ref('roomSeats/482915/2').set('p2')); // a place without a player
  await assertFails(sit('p2', 1)); // taken
  await assertFails(sit('p2', 9));
  await assertFails(sit('p2', 2, '482915', { name: 'alice' })); // someone else's name
  await assertFails(sit('p2', 2, '482915', { role: 'crew' }));
  await assertFails(user('p2').ref().update({ 'roomMembers/482915/p3': { name: 'p3', seat: '2', joinedAt: NOW }, 'roomSeats/482915/2': 'p3' }));
  await assertFails(user('p2').ref('roomMembers/482915').get()); // not a member yet
  for (let i = 2; i <= 8; i++) await assertSucceeds(sit(`p${i}`, i));
  await assertFails(sit('p9', 8)); // full
  await assertFails(sit('p2', 3));
  await assertSucceeds(user('p2').ref('roomMembers/482915').get());
  await assertFails(user('p9').ref('roomMembers/482915').get());
  await assertFails(user('p2').ref('roomSeats/482915/2').remove()); // a player without a place would be a ninth
  await assertFails(user('p2').ref('roomMembers/482915/p2').remove()); // and a place without a player blocks others
  await assertFails(user('p2').ref().update({ 'roomMembers/482915/p3': null, 'roomSeats/482915/3': null }));
  await assertFails(user('p2').ref('roomMembers/482915').remove());
  await assertSucceeds(user('p2').ref().update({ 'roomMembers/482915/p2': null, 'roomSeats/482915/2': null }));
  await assertSucceeds(sit('p9', 2));
  await assertFails(user('p3').ref('roomBans/482915/p9').set(true));
  await assertSucceeds(user('alice').ref().update({ 'roomMembers/482915/p9': null, 'roomSeats/482915/2': null, 'roomBans/482915/p9': true }));
  await assertFails(sit('p9', 2)); // removed by the host
  await assertSucceeds(user('p9').ref('roomBans/482915/p9').get());
  await assertFails(user('p9').ref('roomBans/482915/p9').remove());
  await user('alice').ref('blocked/alice/p2').set(true);
  await assertFails(sit('p2', 2)); // blocked by the host
  await user('alice').ref('blocked/alice/p2').remove();
  await user('alice').ref('rooms/482915/state').set('playing');
  await assertFails(sit('p2', 2)); // the round has started
  await assertSucceeds(user('p3').ref().update({ 'roomMembers/482915/p3': null, 'roomSeats/482915/3': null }));
  await assertSucceeds(wipe('alice'));
});

test('rooms: a smaller room has fewer places', async () => {
  await names('alice', 'p2', 'p5');
  await makeRoom('alice', '482915', { max: '4' });
  await sit('alice', 1);
  await assertFails(sit('p5', 5));
  await assertSucceeds(sit('p5', 4));
});

test('rooms: connection messages only between the host and one player', async () => {
  await names('alice', 'bob', 'carol', 'dave');
  await makeRoom('alice');
  await sit('alice', 1); await sit('bob', 2); await sit('carol', 3);
  const at = (to, from) => `roomSignals/482915/${to}/${from}`;
  await assertSucceeds(user('bob').ref(at('alice', 'bob')).set(signal()));
  await assertFails(user('bob').ref(at('carol', 'bob')).set(signal())); // two guests
  await assertFails(user('bob').ref(at('alice', 'carol')).set(signal())); // in someone else's name
  await assertFails(user('dave').ref(at('alice', 'dave')).set(signal())); // not in the room
  await assertFails(user('bob').ref(at('alice', 'bob')).set(signal({ sdp: 'x'.repeat(4001) })));
  await assertFails(user('bob').ref(at('alice', 'bob')).set(signal({ type: 'role' })));
  await assertFails(user('bob').ref(at('alice', 'bob')).set(signal({ extra: 1 })));
  await assertFails(user('bob').ref(at('alice', 'bob')).set(signal({ ice: { 20: { c: 'x', m: '0', i: 0 } } })));
  await assertFails(user('bob').ref(at('alice', 'bob')).set(signal({ ice: { 0: { c: 'x'.repeat(301), m: '0', i: 0 } } })));
  await assertSucceeds(user('alice').ref('roomSignals/482915/alice').get()); // the host reads everything sent to the host
  await assertFails(user('carol').ref('roomSignals/482915/alice').get());
  await assertFails(user('carol').ref(at('alice', 'bob')).get());
  await assertFails(user('carol').ref(at('alice', 'bob')).remove());
  await assertSucceeds(user('alice').ref().update({ [at('bob', 'alice')]: signal({ type: 'answer' }), [at('alice', 'bob')]: null }));
  await assertSucceeds(user('bob').ref(at('bob', 'alice')).get());
  await assertFails(user('carol').ref(at('bob', 'alice')).get());
  await assertSucceeds(user('bob').ref(at('bob', 'alice')).remove());
});

test('rooms: invitations only from friends', async () => {
  await names('alice', 'bob', 'carol');
  await makeRoom('alice');
  await sit('alice', 1);
  const invite = (from, to, over = {}) => user(from).ref(`roomInvites/${to}/${from}`).set({ code: '482915', at: NOW, ...over });
  await assertFails(invite('alice', 'bob')); // not friends
  await makeFriends('alice', 'bob');
  await assertSucceeds(invite('alice', 'bob'));
  await assertFails(invite('bob', 'alice')); // not in that room
  await assertFails(invite('alice', 'bob', { code: '48291' }));
  await assertFails(invite('alice', 'bob', { text: 'hi' }));
  await assertSucceeds(user('bob').ref('roomInvites/bob').get());
  await assertFails(user('carol').ref('roomInvites/bob').get());
  await assertSucceeds(user('bob').ref('roomInvites/bob/alice').remove());
  await user('bob').ref('blocked/bob/alice').set(true);
  await assertFails(invite('alice', 'bob'));
});

test('download counter: one at a time, only the admin reads it', async () => {
  const one = { '.sv': { increment: 1 } };
  await assertSucceeds(guest().ref('realDownloads/app/windows').set(one));
  await assertSucceeds(guest().ref('realDownloads/app/windows').set(one));
  await assertSucceeds(user('alice').ref('realDownloads/mouysu/macos').set(one));
  await assertFails(guest().ref('realDownloads/app/windows').set({ '.sv': { increment: 5 } }));
  await assertFails(guest().ref('realDownloads/app/windows').set(1000));
  await assertFails(guest().ref('realDownloads/app/linux').set(50));
  await assertFails(guest().ref('realDownloads/app/windows').remove());
  await assertFails(guest().ref('realDownloads/app').set({ windows: 1 }));
  await assertFails(guest().ref('realDownloads/other/windows').set(one));
  await assertFails(guest().ref('realDownloads/app/amiga').set(one));
  await assertFails(guest().ref('realDownloads').get());
  await assertFails(user('alice').ref('realDownloads/app').get());
  const s = await assertSucceeds(admin().ref('realDownloads').get());
  if (s.val().app.windows !== 2 || s.val().mouysu.macos !== 1) throw new Error(JSON.stringify(s.val()));
});

test('the list of accounts that are not players is only for the admin', async () => {
  await assertSucceeds(admin().ref('notPlayers/alice').set(true));
  await assertSucceeds(admin().ref('notPlayers').get());
  await assertFails(user('alice').ref('notPlayers').get());
  await assertFails(user('alice').ref('notPlayers/alice').remove());
  await assertFails(guest().ref('notPlayers').get());
});
