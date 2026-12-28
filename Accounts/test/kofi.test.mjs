// Ko-fi webhook -> credits, on the database emulator with the real rules.
import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import vm from 'node:vm';
import { initializeTestEnvironment, assertFails } from '@firebase/rules-unit-testing';

// Runs kofi-script/Code.gs as it is, with small stand-ins for Google's services.
const [HOST, PORT] = (process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9123').split(':');
const NS = 'demo-pb-kofi';
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const JWT = `${b64({ alg: 'none', typ: 'JWT' })}.${b64({ sub: 'service:kofi', user_id: 'service:kofi', uid: 'service:kofi', aud: 'demo-pb-kofi', iss: 'https://securetoken.google.com/demo-pb-kofi', iat: now, exp: now + 3600 })}.`;
const props = {};
let broken = false; let hideSeen = 0;
const g = vm.createContext({
  console: { log() {}, error() {} },
  LockService: { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) },
  PropertiesService: { getScriptProperties: () => ({
    getProperty: (k) => props[k] ?? null, getProperties: () => ({ ...props }), setProperty: (k, v) => { props[k] = v; }, deleteProperty: (k) => { delete props[k]; } }) },
  ScriptApp: { getOAuthToken: () => 'x' },
  Utilities: { sleep() {} },
  ContentService: { createTextOutput: (t) => t },
  UrlFetchApp: { fetch(url, o) {
    const out = (code, text) => ({ getResponseCode: () => code, getContentText: () => text });
    if (broken) return out(503, 'down');
    if (url.includes('identitytoolkit')) {
      const email = JSON.parse(o.payload).email[0];
      const users = { 'ana@example.com': { localId: 'ana', emailVerified: true }, 'fake@example.com': { localId: 'eve', emailVerified: false } };
      return out(200, JSON.stringify(users[email] ? { users: [users[email]] } : {}));
    }
    const path = new URL(url).pathname;
    if (hideSeen && path.startsWith('/payments/')) { hideSeen--; return out(200, 'null'); }
    const args = ['-s', '-w', '\n%{http_code}', '-X', o.method.toUpperCase(), `http://${HOST}:${PORT}${path}?ns=${NS}&auth=${JWT}`];
    if (o.payload) args.push('--data-binary', o.payload);
    const r = execFileSync('curl', args, { encoding: 'utf8' });
    const i = r.lastIndexOf('\n');
    return out(Number(r.slice(i + 1)), r.slice(0, i));
  } },
});
vm.runInContext(readFileSync(new URL('../kofi-script/Code.gs', import.meta.url), 'utf8'), g);
g.CUSTOM = 'owncustom1';
const CODE = Object.fromEntries(Object.entries(g.PACKS).map(([k, v]) => [v, k]));
let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-pb-kofi',
    database: { host: HOST, port: Number(PORT), rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => { await env.clearDatabase(); for (const k in props) delete props[k]; props.KOFI_TOKEN = 'secret'; broken = false; hideSeen = 0; });

const pay = (over = {}) => g.doPost({ parameter: { data: JSON.stringify({
  verification_token: 'secret', type: 'Shop Order', kofi_transaction_id: '00000000-1111-2222', email: 'Ana@Example.com',
  amount: '10.00', currency: 'EUR', shop_items: [{ direct_link_code: CODE[1000], quantity: 1 }], ...over }) } });
const all = async () => { let v; await env.withSecurityRulesDisabled(async (c) => { v = (await c.database().ref().get()).val() || {}; }); return v; };
const seed = (x) => env.withSecurityRulesDisabled((c) => c.database().ref().update(x));

test('pays the waiting order and adds the credits', async () => {
  await seed({ 'wallets/ana': { balance: 100 }, 'orders/ana/o1': { pack: 1000, priceCents: 1000, status: 'pending', createdAt: 1 } });
  assert.equal(pay(), 'credited');
  const d = await all();
  assert.equal(d.wallets.ana.balance, 1100);
  assert.equal(d.wallets.ana.paidCents, 1000);
  assert.equal(d.orders.ana.o1.status, 'paid');
  assert.equal(Object.keys(d.orders.ana).length, 1);
});
test('works with no waiting order and no wallet, and counts quantity', async () => {
  assert.equal(pay({ shop_items: [{ direct_link_code: CODE[500], quantity: 2 }] }), 'credited');
  const d = await all();
  assert.equal(d.wallets.ana.balance, 1000);
  assert.equal(Object.values(d.orders.ana).filter((o) => o.status === 'paid').length, 2);
});
test('the same payment never counts twice, even at the same moment', async () => {
  assert.equal(pay(), 'credited');
  assert.equal(pay(), 'already done');
  hideSeen = 1; // the second call looked before the first one finished: the rules must stop it
  assert.equal(pay(), 'already done');
  assert.equal((await all()).wallets.ana.balance, 1000);
});
test('own amount gives what was paid', async () => {
  const item = [{ direct_link_code: 'owncustom1', quantity: 1 }];
  assert.equal(pay({ amount: '7.35', shop_items: item }), 'credited');
  assert.equal((await all()).wallets.ana.balance, 735);
  assert.equal(pay({ amount: '7.35', currency: 'USD', shop_items: item, kofi_transaction_id: 'other-0001' }), 'ignored');
  // Own amount and a pack in one order: the total is still exactly what was paid.
  assert.equal(pay({ amount: '13.00', shop_items: [...item, { direct_link_code: CODE[1000], quantity: 1 }], kofi_transaction_id: 'other-0002' }), 'credited');
  assert.equal((await all()).wallets.ana.balance, 735 + 1300);
  const ana = env.authenticatedContext('ana', { email: 'ana@example.com', email_verified: true }).database();
  await assertFails(ana.ref('orders/ana/x').set({ pack: 735, priceCents: 735, status: 'pending', createdAt: { '.sv': 'timestamp' } }));
});
test('if the database is down, the payment is kept and credited later', async () => {
  broken = true;
  assert.equal(pay(), 'saved for later');
  assert.ok(!JSON.stringify(props).includes('verification_token'));
  broken = false;
  assert.equal(pay({ type: 'Tip', kofi_transaction_id: 'tip-00000001' }), 'ignored');
  assert.equal((await all()).wallets.ana.balance, 1000);
  assert.deepEqual(Object.keys(props).sort(), ['KOFI_TOKEN', 'LAST']);
  assert.ok(!/example\.com|secret/i.test(props.LAST));
  assert.equal(JSON.parse(props.LAST).length, 2);
});
test('wrong token, tips, other items and broken data give nothing', async () => {
  assert.equal(pay({ verification_token: 'x' }), 'wrong token');
  assert.equal(pay({ verification_token: undefined }), 'wrong token');
  assert.equal(pay({ type: 'Tip' }), 'ignored');
  assert.equal(pay({ shop_items: [{ direct_link_code: 'other' }] }), 'ignored');
  assert.equal(g.doPost({ parameter: {} }), 'bad request');
  delete props.KOFI_TOKEN;
  assert.equal(pay({ verification_token: undefined }), 'wrong token');
  assert.deepEqual(await all(), {});
});
test('an email that is not verified gets nothing', async () => {
  assert.equal(pay({ email: 'fake@example.com' }), 'unmatched');
  assert.equal((await all()).wallets, undefined);
});
test('an unknown email waits for the admin; nobody else can take it', async () => {
  await seed({ 'orders/eve/o1': { pack: 1000, priceCents: 1000, status: 'pending', createdAt: 1, email: 'zed@example.com' } });
  assert.equal(pay({ email: 'zed@example.com' }), 'unmatched');
  const d = await all();
  assert.equal(d.wallets, undefined);
  assert.equal(d.payments['00000000-1111-2222'].status, 'unmatched');
  const eve = env.authenticatedContext('eve', { email: 'eve@example.com', email_verified: true }).database();
  await assertFails(eve.ref('payments').get());
  await assertFails(eve.ref('payments/newpayment1').set({ cents: 1000 }));
  const server = env.authenticatedContext('service:kofi').database();
  await assertFails(server.ref('payments/00000000-1111-2222/status').set('credited'));
});

test('from Ko-fi to a paid game: top up, buy for the price in the store, once', async () => {
  const NOW = { '.sv': 'timestamp' };
  await seed({ 'catalog/drivers-of-race': { title: 'Drivers of Race', priceCents: 750, currency: 'EUR', published: true }, 'wallets/ana': { balance: 100, installBonusAt: 1 } });
  const ana = env.authenticatedContext('ana', { email: 'ana@example.com', email_verified: true }).database();
  const buy = (balance) => ana.ref().update({
    'wallets/ana/balance': balance, 'wallets/ana/lastSpend': { gameId: 'drivers-of-race', at: NOW }, 'library/ana/drivers-of-race': { source: 'credits', at: NOW } });
  await assertFails(buy(-650));                                            // 1.00 is not enough
  assert.equal(pay({ amount: '6.50', shop_items: [{ direct_link_code: 'owncustom1', quantity: 1 }] }), 'credited'); // "just enough"
  assert.equal((await all()).wallets.ana.balance, 750);
  await assertFails(buy(749));                                             // cheaper than the store says
  await buy(0);
  const after = await all();
  assert.equal(after.wallets.ana.balance, 0);
  assert.equal(after.library.ana['drivers-of-race'].source, 'credits');
  await seed({ 'wallets/ana/balance': 2000 });
  await assertFails(buy(1250));                                            // never paid for twice
});
