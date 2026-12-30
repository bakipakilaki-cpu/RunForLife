/* Rooms of Impostor In The Sky: how friends find each other. The database only introduces the players; after
   that the game runs directly between their computers. No open connections: every step is one short request.
   The game never sees an account id, only the same short number it knows from /me. The database rules check
   everything here again (Accounts/rules/build-rules.mjs). */
const crypto = require('crypto');

const GAME = 'impostor-in-the-sky';
const TOO_OLD = 2 * 3600000;      // an older room counts as closed
const WRONG_MAX = 5, WRONG_WAIT = 30000;
const GHOST = 45000;              // a player who took a place but never connected loses it

function create({ get, patch, put, now, fail, me, playerId }) {
  let room = null;                // { code, host (uid), seat }
  let wrong = 0, waitUntil = 0, looked = 0;
  const people = new Map();       // player number -> { uid, name }
  const names = new Map();        // uid -> name

  const need = () => { if (!room) throw fail('no-room'); return room; };
  const hosting = () => { const r = need(); if (r.host !== me().uid) throw fail('denied'); return r; };
  const who = (id) => { const p = people.get(String(id || '')); if (!p) throw fail('denied'); return p.uid; };
  const know = (uid, name) => { const id = playerId(uid); people.set(id, { uid, name }); return id; };
  const seatOf = (uid, seat, code) => ({
    [`roomMembers/${code}/${uid}`]: { name: me().name, seat: String(seat), joinedAt: now },
    [`roomSeats/${code}/${seat}`]: uid,
  });
  const nothing = (code) => ({ [`roomMembers/${code}`]: null, [`roomSeats/${code}`]: null, [`roomBans/${code}`]: null, [`roomSignals/${code}`]: null });
  const wipe = (code) => patch('', { ...nothing(code), [`rooms/${code}`]: null, [`hostRooms/${me().uid}`]: null });
  const nameOf = async (uid) => {
    if (!names.has(uid)) names.set(uid, (await get(`profiles/${uid}/username`, false)) || '?');
    return names.get(uid);
  };
  const candidates = (ice) => Object.fromEntries((Array.isArray(ice) ? ice : []).slice(0, 20)
    .map((x, i) => [i, { c: String(x.c || '').slice(0, 300), m: String(x.m || '').slice(0, 20), i: Number(x.i) || 0 }]));
  const fromDb = (s) => ({ type: s.type, sdp: s.sdp, ice: Object.values(s.ice || {}) });

  const api = {
    make: async ({ version, max }) => {
      const uid = me().uid;
      if (room) await api.leave();
      const old = await get(`hostRooms/${uid}`);
      if (old) await wipe(old).catch(() => {});       // left behind when the computer was switched off
      for (let i = 0; i < 8; i++) {
        const code = String(crypto.randomInt(100000, 1000000));
        try {
          await patch('', { [`rooms/${code}`]: { host: uid, version: String(version || ''), state: 'making', max: String(max), createdAt: now }, [`hostRooms/${uid}`]: code });
        } catch (e) { if (e.code === 'denied') continue; throw e; }   // this number is in use
        await patch('', nothing(code));                // what an old room with this number left behind
        await patch('', { ...seatOf(uid, 1, code), [`rooms/${code}/state`]: 'open' });
        room = { code, host: uid, seat: 1 };
        looked = Date.now();
        return { code, seat: 1 };
      }
      throw fail('denied');
    },

    join: async ({ code, version }) => {
      const uid = me().uid;
      code = String(code || '').replace(/\s/g, '');
      if (Date.now() < waitUntil) throw Object.assign(fail('wait'), { seconds: Math.ceil((waitUntil - Date.now()) / 1000) });
      const r = /^[1-9]\d{5}$/.test(code) ? await get(`rooms/${code}`) : null;
      if (!r || Date.now() - r.createdAt > TOO_OLD) {
        if (++wrong >= WRONG_MAX) { wrong = 0; waitUntil = Date.now() + WRONG_WAIT; }
        throw fail('wrong');
      }
      wrong = 0;
      if (r.version !== version) throw fail('version');
      if (r.state !== 'open') throw fail('started');
      if (r.host === uid) throw fail('own-room');
      if (room) await api.leave().catch(() => {});
      for (let seat = 2; seat <= Number(r.max); seat++) {
        try { await patch('', seatOf(uid, seat, code)); } catch (e) { if (e.code === 'denied') continue; throw e; }
        room = { code, host: r.host, seat };
        return { code, seat, host: { id: know(r.host, await nameOf(r.host)), name: await nameOf(r.host) } };
      }
      const [again, removed] = await Promise.all([get(`rooms/${code}`), get(`roomBans/${code}/${uid}`)]);
      throw fail(removed ? 'removed' : again && again.state !== 'open' ? 'started' : 'full');
    },

    // The one offer or answer that connects two computers, with all its addresses in it.
    send: async ({ to, type, sdp, ice }) => {
      const r = need(), uid = me().uid;
      const msg = { type: String(type), sdp: String(sdp || ''), at: now, ice: candidates(ice) };
      if (r.host !== uid) await put(`roomSignals/${r.code}/${r.host}/${uid}`, msg);
      else { const other = who(to); await patch('', { [`roomSignals/${r.code}/${other}/${uid}`]: msg, [`roomSignals/${r.code}/${uid}/${other}`]: null }); }
      return { ok: true };
    },

    // What arrived for me. The host says who is really connected ("here"), so an empty place can be freed.
    signals: async ({ here } = {}) => {
      const r = need(), uid = me().uid;
      if (r.host !== uid) {
        const s = await get(`roomSignals/${r.code}/${uid}/${r.host}`);
        if (!s) return { list: [] };
        await patch('', { [`roomSignals/${r.code}/${uid}/${r.host}`]: null });
        return { list: [{ id: playerId(r.host), ...fromDb(s) }] };
      }
      const got = (await get(`roomSignals/${r.code}/${uid}`)) || {};
      const senders = Object.keys(got);
      if (!senders.length && Date.now() - looked < 30000) return { list: [] };
      looked = Date.now();
      const members = (await get(`roomMembers/${r.code}`)) || {};
      const connected = new Set(Array.isArray(here) ? here : []);
      for (const [u, m] of Object.entries(members)) {
        if (u !== uid && !connected.has(know(u, m.name)) && !got[u] && Date.now() - m.joinedAt > GHOST) await free(r.code, u, m.seat);
      }
      return { list: senders.filter((u) => members[u]).map((u) => ({ id: know(u, members[u].name), name: members[u].name, seat: Number(members[u].seat), ...fromDb(got[u]) })) };
    },

    state: async ({ state, max }) => {
      const r = hosting();
      if (state !== 'open' && state !== 'playing') throw fail('denied');
      await patch('', { [`rooms/${r.code}/state`]: state, ...(max ? { [`rooms/${r.code}/max`]: String(max) } : {}), [`roomSignals/${r.code}`]: null });
      return { ok: true };
    },

    // how: "gone" (left by themself), "remove" (cannot come back to this room) or "block" (to none of my rooms)
    remove: async ({ id, how }) => {
      const r = hosting(), other = who(id);
      // The ban first: the other game leaves by itself at the same moment, and nothing may stop the ban.
      if (how === 'remove' || how === 'block') await put(`roomBans/${r.code}/${other}`, true);
      if (how === 'block') await put(`blocked/${me().uid}/${other}`, true);
      const m = await get(`roomMembers/${r.code}/${other}`);
      if (m) await free(r.code, other, m.seat).catch((e) => { if (e.code !== 'denied') throw e; });      // they were faster
      return { ok: true };
    },

    leave: async () => {
      if (!room) return { ok: true };
      const r = room, uid = me().uid;
      room = null;
      if (r.host === uid) await wipe(r.code);
      else {
        await patch('', { [`roomSignals/${r.code}/${r.host}/${uid}`]: null, [`roomSignals/${r.code}/${uid}/${r.host}`]: null }).catch(() => {});
        await free(r.code, uid, r.seat).catch((e) => { if (e.code !== 'denied') throw e; });   // the host was faster
      }
      return { ok: true };
    },

    friends: async () => {
      const mine = Object.keys((await get(`friends/${me().uid}`)) || {}).slice(0, 60);
      return { friends: await Promise.all(mine.map(async (u) => {
        const [name, s] = await Promise.all([nameOf(u), get(`status/${u}`).catch(() => null)]);
        const fresh = s && s.state !== 'offline' && Date.now() - (s.lastChanged || 0) < 11 * 60000;
        return { id: know(u, name), name, online: !!fresh, game: (fresh && s.game) || '' };
      })) };
    },
    invite: async ({ id }) => {
      const r = need(), to = who(id);
      if (await get(`blocked/${me().uid}/${to}`)) throw fail('denied');
      await put(`roomInvites/${to}/${me().uid}`, { code: r.code, at: now });
      return { ok: true };
    },
    invites: async () => {
      const uid = me().uid, all = Object.entries((await get(`roomInvites/${uid}`)) || {});
      const old = all.filter(([, v]) => Date.now() - v.at > TOO_OLD).map(([u]) => [`roomInvites/${uid}/${u}`, null]);
      if (old.length) await patch('', Object.fromEntries(old)).catch(() => {});
      return { invites: await Promise.all(all.filter(([, v]) => Date.now() - v.at <= TOO_OLD).slice(0, 10)
        .map(async ([u, v]) => { const name = await nameOf(u); return { id: know(u, name), name, code: v.code }; })) };
    },
    uninvite: async ({ id }) => { await patch('', { [`roomInvites/${me().uid}/${who(id)}`]: null }); return { ok: true }; },
  };
  const free = (code, uid, seat) => patch('', { [`roomMembers/${code}/${uid}`]: null, [`roomSeats/${code}/${seat}`]: null });
  return api;
}

module.exports = { create, GAME };
