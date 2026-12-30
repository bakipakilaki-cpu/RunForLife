/* Tests of the rooms of Impostor In The Sky against the local Firebase emulators:
     cd Accounts && npm run test:rooms
   Nothing here touches the real accounts. It also counts how much the database sends (the free plan has a limit).
   With GAME_BIN="<exported game>" too, the exported copy is tested instead of the project.
   With GAME="<godot project folder>" one host and seven players run the real game, without windows. */
const Module = require('module');
const fs = require('fs');
const net = require('net');
const os = require('os');
const path = require('path');
const assert = require('assert');
const { spawn } = require('child_process');

const [EMU_AUTH, EMU_DB] = (process.env.PBS_EMU_PORTS || '9099:9123').split(':').map(Number);
const PROXY = EMU_DB + 100;
process.env.PBS_EMU_PORTS = `${EMU_AUTH}:${PROXY}`;      // the app talks to the database through the counter below
const realLoad = Module._load;
Module._load = (name, ...a) => (name === 'electron' ? { safeStorage: { isEncryptionAvailable: () => false } } : realLoad(name, ...a));
const accountLib = require('../src/lib/account');
const gamelink = require('../src/lib/gamelink');

const G = 'impostor-in-the-sky';
const NS = 'ns=pb-studios-default-rtdb';
const owner = { Authorization: 'Bearer owner', 'Content-Type': 'application/json' };
const at = (p) => `http://127.0.0.1:${EMU_DB}/${p}.json?${NS}`;
const seed = async (p, v) => { const r = await fetch(at(p), { method: 'PUT', headers: owner, body: JSON.stringify(v) }); assert(r.ok, `seed ${p} ${r.status}`); };
const peek = async (p) => (await fetch(at(p), { headers: owner })).json();
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let bad = 0;
const ok = (name, cond, info = '') => { console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${info ? `  [${info}]` : ''}`); if (!cond) bad++; };

// Every byte the database sends back, and every connection (a real one also costs about 5 KB for the encryption).
const sent = { bytes: 0, connections: 0, requests: 0 };
const proxy = net.createServer((c) => {
  sent.connections++;
  const d = net.connect(EMU_DB, '127.0.0.1');
  c.on('data', (b) => { sent.requests += (b.toString('latin1').match(/^(GET|PUT|PATCH) /gm) || []).length; d.write(b); });
  d.on('data', (b) => { sent.bytes += b.length; c.write(b); });
  for (const [x, y] of [[c, d], [d, c]]) { x.on('end', () => y.end()); x.on('error', () => y.destroy()); }
});
const measure = async (what, fn) => {
  const a = { ...sent };
  const r = await fn();
  const kb = (sent.bytes - a.bytes) / 1024, con = sent.connections - a.connections;
  console.log(`      ${what}: ${sent.requests - a.requests} requests, ${kb.toFixed(1)} KB + ${con} connections`);
  return Object.assign(r || {}, { kb, con });
};

async function player(name) {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'pbs-test-')), 'account.bin');
  const acc = accountLib.create({ file, emulators: true, site: 'http://localhost', platform: 'macos', T: (en) => en, openUrl() {}, onChange() {}, onBonus() {} });
  await acc.start();
  await acc.signUp(name, `${name.toLowerCase()}@example.com`, 'test-only-password', 'test-only-password');
  const uid = acc.info().uid;
  assert(uid, `sign up ${name}: ${JSON.stringify(acc.info())}`);
  const link = await gamelink.open({ slug: G, account: acc });
  const [port, secret] = link.env.split(':');
  const call = async (p, body = {}) => { const r = await fetch(`http://127.0.0.1:${port}${p}`, { method: 'POST', headers: { 'X-PBS-Secret': secret }, body: JSON.stringify(body) }); return r.json(); };
  return { name, acc, uid, link, call, id: (await call('/me')).player };
}

/* Bad internet: every packet between two games goes through here, DELAY ms later in each direction, and LOSS of them
   never arrive. The addresses in the offer and the answer are changed, so the games connect to this instead. */
const dgram = require('dgram');
const http = require('http');
const DELAY = Number(process.env.DELAY || 0), LOSS = Number(process.env.LOSS || 0);
const pairs = {}, lost = { all: 0, gone: 0 };
async function pairOf(guest) {
  if (pairs[guest]) return pairs[guest];
  const side = () => new Promise((r) => { const s = dgram.createSocket('udp4'); s.bind(0, () => r(s)); });
  const p = { toGuest: await side(), toHost: await side(), guest: null, host: null };      // toGuest is the socket the guest talks to
  const pass = (from, out, where) => from.on('message', (m) => {
    lost.all++;
    if (Math.random() < LOSS) { lost.gone++; return; }
    setTimeout(() => { const w = p[where]; if (w) out.send(m, w.port, w.ip, () => {}); }, DELAY);
  });
  pass(p.toGuest, p.toHost, 'host');
  pass(p.toHost, p.toGuest, 'guest');
  return (pairs[guest] = p);
}
async function badLink(p) {
  const [port, secret] = p.link.env.split(':');
  const s = http.createServer(async (q, a) => {
    let text = ''; for await (const c of q) text += c;
    const body = JSON.parse(text || '{}');
    if (q.url === '/room/send') {
      const pair = await pairOf(body.to || p.id);
      const c = body.ice.map((x) => ({ x, m: /(\d+\.\d+\.\d+\.\d+) (\d+) typ host/.exec(x.c) })).find((y) => y.m);
      pair[body.to ? 'host' : 'guest'] = { ip: c.m[1], port: Number(c.m[2]) };
      const mine = (body.to ? pair.toGuest : pair.toHost).address().port;
      body.ice = [{ ...c.x, c: c.x.c.replace(`${c.m[1]} ${c.m[2]} typ`, `${c.m[1]} ${mine} typ`) }];
      body.sdp = body.sdp.split('\r\n').filter((l) => !l.startsWith('a=candidate') && !l.startsWith('a=end-of')).join('\r\n');
    }
    const r = await fetch(`http://127.0.0.1:${port}${q.url}`, { method: 'POST', headers: { 'X-PBS-Secret': secret }, body: JSON.stringify(body) }).catch(() => null);
    a.writeHead(r ? r.status : 500, { 'Content-Type': 'application/json' }); a.end(r ? await r.text() : '{}');
  });
  await new Promise((r) => s.listen(0, '127.0.0.1', r));
  p.env = `${s.address().port}:${secret}`;
}

(async () => {
  await new Promise((r) => proxy.listen(PROXY, '127.0.0.1', r));
  await seed('catalog/run-for-life', { title: 'Run For Life I', priceCents: 0, published: true });
  const P = await Promise.all(['Hosty', 'Mila', 'Vuk', 'Teo', 'Ana', 'Luka', 'Sara', 'Iva', 'Late'].map(player));
  const [host, mila, vuk] = P, late = P[8], version = '0.1.0';

  if (!process.env.PART) {
  // another game has no rooms
  const other = await gamelink.open({ slug: 'run-for-life', account: host.acc });
  const [op, os2] = other.env.split(':');
  ok('another game cannot use rooms', (await fetch(`http://127.0.0.1:${op}/room/make`, { method: 'POST', headers: { 'X-PBS-Secret': os2 }, body: '{}' })).status === 404);
  other.close();

  const made = await host.call('/room/make', { version, max: 8 });
  ok('a room has a 6-digit number', /^[1-9]\d{5}$/.test(made.code), JSON.stringify(made));
  const code = made.code;
  ok('the host sits in place 1', (await peek(`roomSeats/${code}/1`)) === host.uid);
  ok('another version is told so', (await mila.call('/room/join', { code, version: '0.0.9' })).error === 'version');
  ok('the host cannot join the own room', (await host.call('/room/join', { code, version })).error === 'own-room');
  const spaced = `${code.slice(0, 3)} ${code.slice(3)}`;
  const j = await mila.call('/room/join', { code: spaced, version });
  ok('joining with the number, also with the space', j.seat === 2 && j.host.name === 'Hosty' && j.host.id === host.id, JSON.stringify(j));
  ok('no account id reaches the game', !JSON.stringify(j).includes(host.uid));

  const ice = Array.from({ length: 30 }, (_, i) => ({ c: `candidate:${i}`, m: '0', i: 0 }));
  ok('the offer goes out', (await mila.call('/room/send', { type: 'offer', sdp: 'v=0 offer', ice })).ok === true);
  const sig = (await host.call('/room/signals', { here: [] })).list;
  ok('the host gets it with name and place', sig.length === 1 && sig[0].id === mila.id && sig[0].name === 'Mila' && sig[0].seat === 2 && sig[0].ice.length === 20, JSON.stringify(sig).slice(0, 120));
  ok('the answer goes back', (await host.call('/room/send', { to: mila.id, type: 'answer', sdp: 'v=0 answer', ice: [] })).ok === true);
  ok('the host sees nothing more', (await host.call('/room/signals', { here: [mila.id] })).list.length === 0);
  ok('the player gets the answer once', (await mila.call('/room/signals')).list[0].sdp === 'v=0 answer' && (await mila.call('/room/signals')).list.length === 0);
  ok('nothing about the connection stays in the database', (await peek(`roomSignals/${code}`)) === null);
  ok('a guest cannot start the round', (await mila.call('/room/state', { state: 'playing' })).error === 'denied');
  ok('a guest cannot remove anyone', (await mila.call('/room/remove', { id: host.id, how: 'remove' })).error === 'denied');

  await seed(`friends/${host.uid}/${vuk.uid}`, true); await seed(`friends/${vuk.uid}/${host.uid}`, true);
  const fr = (await host.call('/friends')).friends;
  ok('friends can be listed', fr.length === 1 && fr[0].name === 'Vuk' && fr[0].id === vuk.id && !JSON.stringify(fr).includes(vuk.uid));
  ok('a friend can be invited', (await host.call('/invite', { id: vuk.id })).ok === true);
  ok('a stranger cannot be invited', !!(await host.call('/invite', { id: late.id })).error);
  const inv = (await vuk.call('/invites')).invites;
  ok('the friend sees the invitation', inv.length === 1 && inv[0].name === 'Hosty' && inv[0].code === code);
  await vuk.call('/uninvite', { id: inv[0].id });
  ok('and it is gone afterwards', (await vuk.call('/invites')).invites.length === 0);

  for (const p of P.slice(2, 8)) ok(`${p.name} joins`, !(await p.call('/room/join', { code, version })).error);
  ok('the ninth player: the room is full', (await late.call('/room/join', { code, version })).error === 'full');
  await vuk.call('/room/leave');
  ok('a place is free again', (await peek(`roomMembers/${code}/${vuk.uid}`)) === null && (await late.call('/room/join', { code, version })).seat === 3);
  await late.call('/room/send', { type: 'offer', sdp: 'v=0', ice: [] });
  await host.call('/room/signals', { here: [mila.id] });
  ok('the host removes a player', (await host.call('/room/remove', { id: late.id, how: 'remove' })).ok === true);
  ok('who cannot come back', (await late.call('/room/join', { code, version })).error === 'removed');
  await host.call('/room/state', { state: 'playing' });
  ok('a started round is closed', (await vuk.call('/room/join', { code, version })).error === 'started');
  await host.call('/room/state', { state: 'open' });
  ok('and open again after it', (await vuk.call('/room/join', { code, version })).seat === 3);
  await host.call('/room/leave');
  ok('the host takes the whole room away', (await Promise.all(['rooms', 'roomMembers', 'roomSeats', 'roomBans', 'roomSignals'].map((p) => peek(`${p}/${code}`)))).every((x) => x === null) && (await peek(`hostRooms/${host.uid}`)) === null);
  ok('a player can still leave a room that is gone', (await vuk.call('/room/leave')).ok === true);

  const wrong = [];
  for (let i = 0; i < 6; i++) wrong.push(await vuk.call('/room/join', { code: '100000', version }));
  ok('five wrong numbers, then a pause', wrong.slice(0, 5).every((x) => x.error === 'wrong') && wrong[5].error === 'wait' && wrong[5].seconds > 25, JSON.stringify(wrong[5]));

  const crashed = await host.call('/room/make', { version, max: 6 });
  const again = await host.call('/room/make', { version, max: 6 });
  ok('a new room takes the old one of the same host away', (await peek(`rooms/${crashed.code}`)) === null && !!again.code);
  await host.call('/room/leave');

  // the host removes a player whose game leaves at the same moment (it does: it gets the message directly)
  let came = 0;
  for (let i = 0; i < 6; i++) {
    const { code } = await host.call('/room/make', { version, max: 4 });
    await mila.call('/room/join', { code, version });
    await host.call('/room/signals', { here: [] });
    await mila.call('/room/send', { type: 'offer', sdp: 'x', ice: [] });
    await host.call('/room/signals', { here: [] });
    await Promise.all([host.call('/room/remove', { id: mila.id, how: 'remove' }), sleep(i * 4).then(() => mila.call('/room/leave'))]);
    if ((await mila.call('/room/join', { code, version })).error !== 'removed') came++;
    await host.call('/room/leave');
  }
  ok('removed and leaving at the same moment: still cannot come back', came === 0, `${came} of 6 came back`);
  }

  // ---------- one full room with the real game ----------
  if (process.env.GAME) {
    const LIMIT = Number(process.env.SECONDS || 240) * 1000;      // a frozen game is a failed test, never an endless one
    // Godot's plugin says this once when another computer is switched off in the middle of a packet. The round goes on.
    const SWITCHED_OFF = /ERROR: Method\/function failed\. Returning: ERR_UNAVAILABLE\n\s+at: get_packet .*\nERROR: Error getting packet! 2\n/g;
    const run = (p, args) => new Promise((done) => {
      let out = '';
      const g = spawn(process.env.GAME_BIN || 'godot', ['--headless', ...(process.env.GAME_BIN ? [] : ['--path', process.env.GAME]), '--', ...args], { env: { ...process.env, PBS_LINK: p.env || p.link.env, IITS_STUN: process.env.IITS_STUN || 'off' } });
      const stop = setTimeout(() => { out += '\nRESULT FAILED: frozen, stopped by the test'; g.kill('SIGKILL'); }, LIMIT);
      for (const s of [g.stdout, g.stderr]) s.on('data', (b) => { out += b; if (/PLAYING/.test(b)) sent.from = sent.requests; if (/PLAYED/.test(b)) sent.round = sent.requests - sent.from; const m = out.match(/ROOM (\d{6})/); if (m && p.onRoom) { p.onRoom(m[1]); p.onRoom = null; } });
      g.on('exit', (c) => (clearTimeout(stop), done({ code: /SCRIPT ERROR|^ERROR/m.test(args.some((a) => /leavers=[1-9]/.test(a)) ? out.replace(SWITCHED_OFF, '') : out) && !args[0].includes('dies') ? 99 : c, out })));
    });
    if (DELAY || LOSS) for (const p of P) await badLink(p);
    const size = Number(process.env.PLAYERS || 8);
    const LEAVE = process.env.LEAVE ? process.env.LEAVE.split(',') : [];      // who leaves when: play,talk:rudely,vote
    const team = P.slice(0, size);
    let total;
    if (process.env.PART !== 'ends') {
    const res = await measure('one full room, from making it to closing it', async () => {
      const roomCode = new Promise((r) => { host.onRoom = r; });
      const h = run(host, ['--test=host', `--players=${size}`, `--leavers=${LEAVE.length}`]);
      const c = await Promise.race([roomCode, h.then((x) => { console.log(x.out); return ''; })]);
      if (!c) return { all: [] };
      const all = [h];
      for (const [i, p] of team.slice(1).entries()) {
        await sleep(400);
        const [when, how] = (LEAVE[team.length - 2 - i] || '').split(':');
        all.push(run(p, ['--test=join', `--code=${c}`, `--players=${size}`, ...(when ? [`--leave=${when}`] : []), ...(how ? [`--${how}`] : [])]));
      }
      return { all: await Promise.all(all) };
    });
    total = res;
    if (DELAY || LOSS) console.log(`      bad internet: ${DELAY} ms later in each direction, ${lost.gone} of ${lost.all} packets lost`);
    ok('no database requests while the round is played', sent.round <= 1 + 2 * LEAVE.length, `${sent.round}`);      // 1 = "the round has started"; who leaves frees the seat with 2
    res.all.forEach((r, i) => {
      const rude = i && (LEAVE[team.length - 1 - i] || '').includes('rudely');      // that computer just switches off
      ok(`${team[i].name}'s game finished its test`, rude ? r.code === null : r.code === 0, `code ${r.code}`);
      if ((r.code !== 0 && !rude) || process.env.LOUD) console.log(r.out.split('\n').slice(-40).join('\n'));
      else console.log(r.out.split('\n').filter((l) => /RESULT/.test(l)).map((l) => '      ' + l).join('\n'));
    });
    }
    if (process.env.GAME_MORE !== '0') {
      // three small rooms at the same time, each with its own players
      const line = (r) => r.out.split('\n').filter((l) => /RESULT/.test(l)).join(' ');
      const say = (name, r) => { ok(name, r.code === 0, line(r)); if (r.code !== 0) console.log(r.out.split('\n').slice(-30).join('\n')); };
      const room = async (p, args) => {
        const code = new Promise((r) => { p.onRoom = r; });
        const h = run(p, args);
        return [await Promise.race([code, h.then(() => '')]), h];
      };
      const [, , , teo, ana, luka, sara, iva] = P;
      await Promise.all([
        (async () => {
          const [c, h] = await room(host, ['--test=host-dies']);
          const r = await run(mila, ['--test=host-dies-guest', `--code=${c}`]);
          await h;
          say('the host computer switches off: the guest gets a clear message', r);
        })(),
        (async () => {
          const [c, h] = await room(vuk, ['--test=host-odd', '--remove=Teo']);
          const all = [run(teo, ['--test=odd-removed', `--code=${c}`]), run(ana, ['--test=odd-quits', `--code=${c}`])];
          let max;
          for (let i = 0; i < 60 && max !== '6'; i++) { await sleep(400); max = await peek(`rooms/${c}/max`); }
          ok('the host makes the room bigger', max === '6', `max ${max}`);
          say('a removed player gets a message and cannot come back', await all[0]);
          say('a player closes the game while connected', await all[1]);
          say('the host sees both leave, and closes the game', await h);
        })(),
        (async () => {
          const mine = fs.readFileSync(path.join(process.env.GAME, 'project.godot'), 'utf8').match(/config\/version="(.+)"/)[1];      // the same version as the game that joins
          const { code } = await luka.call('/room/make', { version: mine, max: 4 });
          say('a host who never answers: no endless loading', await run(sara, ['--test=nobody', `--code=${code}`]));
          await luka.call('/room/leave');
        })(),
      ]);
    }
    if (total) {
      const kb = total.kb + total.con * 5;
      console.log(`      with encryption about ${kb.toFixed(0)} KB for one room; 10 GB a month = ${Math.floor(10 * 1048576 / 30 / kb)} rooms a day if nothing else used it`);
    }
  }
  for (const p of P) p.link.close();
  await sleep(300);
  console.log(bad ? `${bad} failed` : 'all passed');
  process.exit(bad ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
