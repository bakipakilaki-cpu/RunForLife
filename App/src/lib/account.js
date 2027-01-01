/* PB Studios account in the app: Firebase Auth and Realtime Database over REST (Firebase project pb-studios).
   The login is kept on this computer, encrypted with the system keychain when one is available.
   Google sign-in happens on the website: the app opens /login/?app=<port>&state=<random> in the browser and
   listens once on 127.0.0.1:<port> for the Google token the page sends back.
   Development only: PBS_EMULATORS=1 uses the local Firebase emulators (see Accounts/README.md). */
const fs = require('fs');
const http = require('http');
const crypto = require('crypto');
const rooms = require('./rooms');
const { safeStorage } = require('electron');

const API_KEY = 'AIzaSyBtMpG5Iqhhkvlykt2NebCHgZGd6iv8SaI';
const NS = 'pb-studios-default-rtdb';
const USERNAME = /^[A-Za-z0-9_]{3,20}$/;
const BONUS_CENTS = 100;
// Credit packs (euro cents) and their Ko-fi shop items. Must match CREDIT_PACKS in Accounts/rules/build-rules.mjs.
const PACKS = {
  500: 'https://ko-fi.com/s/d263972bb8',
  1000: 'https://ko-fi.com/s/d74f9aea37',
  2000: 'https://ko-fi.com/s/bd93100316',
};
const OWN_AMOUNT = 'https://ko-fi.com/s/bf57c9c492'; // the player chooses how much to pay
const ADMIN_EMAIL = 'bakipakilaki@gmail.com';
const RESERVED = ['branko', 'admin', 'administrator', 'pbstudios', 'pb_studios', 'support', 'moderator', 'mod', 'system', 'official', 'staff'];
const NOW = { '.sv': 'timestamp' };
// Development only, with PBS_EMULATORS=1: other emulator ports, as auth:database.
const [EMU_AUTH, EMU_DB] = (process.env.PBS_EMU_PORTS || '9099:9123').split(':').map(Number);

function create({ file, emulators, site, platform, T, openUrl, onChange, onBonus }) {
  const AUTH = emulators ? `http://127.0.0.1:${EMU_AUTH}/identitytoolkit.googleapis.com/v1` : 'https://identitytoolkit.googleapis.com/v1';
  const AUTH2 = AUTH.replace(/v1$/, 'v2'); // the second sign-in step lives in v2
  const TOKEN = emulators ? `http://127.0.0.1:${EMU_AUTH}/securetoken.googleapis.com/v1/token` : 'https://securetoken.googleapis.com/v1/token';
  const DB = emulators ? `http://127.0.0.1:${EMU_DB}` : 'https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app';

  let session = null;            // { uid, email, refreshToken, idToken, expiresAt, cache }
  let info = { status: 'loading' };
  let googleCancel = null;
  let buying = false;
  let second = null;             // { cred, id } while the player types the code from their authenticator app

  /* ---------- errors ---------- */
  const fail = (code) => Object.assign(new Error(code), { code });
  function message(e) {
    const c = (e && e.code) || '';
    const wrong = T('Wrong email or password.', 'Pogrešan email ili lozinka.');
    const M = {
      INVALID_LOGIN_CREDENTIALS: wrong, INVALID_PASSWORD: wrong, EMAIL_NOT_FOUND: wrong,
      INVALID_EMAIL: T('Enter a valid email address.', 'Unesi ispravnu email adresu.'),
      MISSING_EMAIL: T('Enter your email.', 'Unesi email.'),
      MISSING_PASSWORD: T('Enter your password.', 'Unesi lozinku.'),
      EMAIL_EXISTS: T('An account with this email already exists. Sign in instead.', 'Nalog sa ovim emailom već postoji. Prijavi se.'),
      WEAK_PASSWORD: T('Password must be at least 8 characters.', 'Lozinka mora imati bar 8 znakova.'),
      'password-short': T('Password must be at least 8 characters.', 'Lozinka mora imati bar 8 znakova.'),
      'password-mismatch': T('The passwords do not match.', 'Lozinke se ne poklapaju.'),
      TOO_MANY_ATTEMPTS_TRY_LATER: T('Too many tries. Wait a few minutes and try again.', 'Previše pokušaja. Sačekaj par minuta pa probaj ponovo.'),
      USER_DISABLED: T('This account is turned off. Contact PB Studios.', 'Ovaj nalog je isključen. Javi se PB Studiosu.'),
      'username-taken': T('That username is taken. Try another one.', 'To korisničko ime je zauzeto. Probaj drugo.'),
      'username-bad': T('Username: 3 to 20 letters, numbers or _.', 'Korisničko ime: 3 do 20 slova, brojeva ili _.'),
      'user-not-found': T('No player has that username.', 'Nijedan igrač nema to korisničko ime.'),
      self: T('That is your own username.', 'To je tvoje korisničko ime.'),
      'verify-first': T('Verify your email first.', 'Prvo potvrdi svoj email.'),
      'already-friends': T('You are already friends.', 'Već ste prijatelji.'),
      'google-timeout': T('Google sign-in took too long. Try again.', 'Google prijava je trajala predugo. Probaj ponovo.'),
      INVALID_CODE: T('That code is not right. Type the newest 6 digits from your app.', 'Kod nije tačan. Upiši najnovijih 6 cifara iz aplikacije.'),
      'code-missing': T('Type the 6 digits from your app.', 'Upiši 6 cifara iz aplikacije.'),
      INVALID_MFA_PENDING_CREDENTIAL: T('That took too long. Sign in again.', 'Trajalo je predugo. Prijavi se ponovo.'),
      SESSION_EXPIRED: T('That took too long. Sign in again.', 'Trajalo je predugo. Prijavi se ponovo.'),
      'no-connection': T('No connection. Check your internet and try again.', 'Nema veze. Proveri internet i probaj ponovo.'),
      credits: T('You do not have enough credits.', 'Nemaš dovoljno kredita.'),
      price: T('The price has changed. Look again before you buy.', 'Cena se promenila. Pogledaj ponovo pre kupovine.'),
      owned: T('You already own this game.', 'Već imaš ovu igru.'),
      'not-sold': T('This game is not for sale yet.', 'Ova igra još nije u prodaji.'),
      denied: T('That was not allowed. Try again.', 'To nije dozvoljeno. Probaj ponovo.'),
      cancelled: '',
    };
    return c in M ? M[c] : T(`Something went wrong (${c || e.message}). Try again.`, `Nešto nije u redu (${c || e.message}). Probaj ponovo.`);
  }
  // Errors leave here already translated, for the window to show as they are.
  const wrap = (fn) => async (...a) => {
    try { return await fn(...a); } catch (e) { console.warn('[account]', e.code || e.message); throw new Error(message(e)); }
  };

  /* ---------- HTTP ---------- */
  async function call(url, opts) {
    let r;
    try { r = await fetch(url, { ...opts, signal: AbortSignal.timeout(20000) }); } catch { throw fail('no-connection'); }
    const body = await r.json().catch(() => null);
    if (!r.ok) {
      const m = (body && body.error && (body.error.message || body.error)) || `HTTP ${r.status}`;
      throw fail(/permission denied/i.test(m) ? 'denied' : String(m).split(/[ :]/)[0]);
    }
    return body;
  }
  const post = (path, data) => call(`${AUTH}/${path}?key=${API_KEY}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) });
  const dbUrl = (p, tok) => `${DB}/${p}.json?${emulators ? `ns=${NS}&` : ''}${tok ? `auth=${encodeURIComponent(tok)}` : ''}`;
  const dbGet = async (p, auth = true) => call(dbUrl(p, auth ? await token() : ''), {});
  const dbPatch = async (p, data) => call(dbUrl(p, await token()), { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) });
  const dbPut = async (p, data) => call(dbUrl(p, await token()), { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) });

  /* ---------- session on disk ---------- */
  function save() {
    try {
      if (!session) { fs.rmSync(file, { force: true }); return; }
      const data = JSON.stringify({ uid: session.uid, email: session.email, refreshToken: session.refreshToken, cache: session.cache || null });
      const buf = safeStorage.isEncryptionAvailable() ? Buffer.concat([Buffer.from('E1'), safeStorage.encryptString(data)]) : Buffer.from('P1' + data);
      fs.writeFileSync(file, buf, { mode: 0o600 });
    } catch (e) { console.warn('[account] save', e.message); }
  }
  function restore() {
    try {
      const buf = fs.readFileSync(file);
      const tag = buf.subarray(0, 2).toString();
      const data = tag === 'E1' ? safeStorage.decryptString(buf.subarray(2)) : tag === 'P1' ? buf.subarray(2).toString() : null;
      return data ? JSON.parse(data) : null;
    } catch { return null; }
  }

  function setSession(r) {
    session = {
      uid: r.localId || r.user_id, email: r.email || (session && session.email) || '',
      refreshToken: r.refreshToken || r.refresh_token, idToken: r.idToken || r.id_token,
      expiresAt: Date.now() + Number(r.expiresIn || r.expires_in || 3600) * 1000, cache: (session && session.cache) || null,
    };
    save();
  }
  // The first step was right. With two-step sign-in on, Google answers with a ticket instead of a login,
  // and the window asks for the 6 digits.
  async function signedIn(r) {
    if (!r.mfaPendingCredential) { second = null; setSession(r); return load(); }
    const f = (r.mfaInfo || []).find((x) => x.totpInfo) || (r.mfaInfo || [])[0];
    if (!f) throw fail('MFA');
    second = { cred: r.mfaPendingCredential, id: f.mfaEnrollmentId, email: r.email || '' };
    set({ status: 'needsCode' });
  }
  async function token(force = false) {
    if (!session) throw fail('denied');
    if (!force && session.idToken && session.expiresAt - 60000 > Date.now()) return session.idToken;
    try {
      const r = await call(TOKEN + `?key=${API_KEY}`, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: `grant_type=refresh_token&refresh_token=${encodeURIComponent(session.refreshToken)}` });
      setSession(r);
      return session.idToken;
    } catch (e) {
      if (e.code !== 'no-connection') { session = null; save(); set({ status: 'signedOut' }); }
      throw e;
    }
  }
  const claims = (tok) => { try { return JSON.parse(Buffer.from(tok.split('.')[1], 'base64url').toString()); } catch { return {}; } };

  /* After "Buy credits": look at the wallet for 20 minutes, so the new balance shows up without a restart. */
  let watchTimer = null;
  function watchCredits() {
    clearInterval(watchTimer);
    const uid = session.uid;
    const until = Date.now() + 20 * 60 * 1000;
    watchTimer = setInterval(async () => {
      if (!session || session.uid !== uid || Date.now() > until) return clearInterval(watchTimer);
      try {
        const balance = await dbGet(`wallets/${uid}/balance`);
        if (session && session.uid === uid && (balance || 0) !== (info.credits || 0)) await load();
      } catch { /* offline: try again next time */ }
    }, 10000);
    if (watchTimer.unref) watchTimer.unref();
  }

  /* ---------- account info for the window ---------- */
  function set(next) { info = next; onChange(); }

  async function load() {
    if (!session) return set({ status: 'signedOut' });
    try {
      let tok = await token();
      const u = (await post('accounts:lookup', { idToken: tok })).users[0];
      if (u.emailVerified && !claims(tok).email_verified) tok = await token(true); // rules need the fresh "verified"
      const uid = session.uid;
      const [profile, avatar, wallet, verified, library] = await Promise.all([dbGet(`profiles/${uid}`), dbGet(`avatars/${uid}`, false), dbGet(`wallets/${uid}`), dbGet(`verified/${uid}`, false).catch(() => null), dbGet(`library/${uid}`)]);
      const providers = (u.providerUserInfo || []).map((p) => p.providerId);
      const base = { uid, email: u.email || '', emailVerified: !!u.emailVerified, google: providers.includes('google.com'), password: providers.includes('password') };
      if (!profile) {
        const suggestion = (u.displayName || u.email || '').split('@')[0].replace(/[^A-Za-z0-9_]/g, '').slice(0, 20);
        return set({ status: 'needsUsername', ...base, suggestion });
      }
      let credits = (wallet && wallet.balance) || 0;
      if (u.emailVerified && !(wallet && wallet.installBonusAt)) {
        try {
          await dbPatch(`wallets/${uid}`, { balance: credits + BONUS_CENTS, installBonusAt: NOW, installPlatform: platform });
          credits += BONUS_CENTS;
          onBonus();
        } catch (e) { console.warn('[account] bonus', e.code || e.message); }
      }
      session.cache = { username: profile.username, displayName: profile.displayName || '', avatar: avatar || '', credits, verified: !!verified, library: Object.keys(library || {}), ...base };
      save();
      set({ status: 'signedIn', ...session.cache, bonusPending: !u.emailVerified });
    } catch (e) {
      if (!session) return set({ status: 'signedOut' });
      // Offline: keep the player signed in with what we saw last time.
      if (session.cache) return set({ status: 'signedIn', ...session.cache, offline: true });
      set({ status: 'signedOut', error: message(e) });
    }
  }

  async function usernameFree(name, uid) {
    // Same reserved names as the database rules (Accounts/rules/build-rules.mjs); only the admin may take them.
    if (RESERVED.includes(name.toLowerCase()) && !(session && session.email === ADMIN_EMAIL)) return false;
    const v = await dbGet(`usernames/${name.toLowerCase()}`, false);
    return v === null || v === uid;
  }

  async function createProfile(name) {
    name = String(name || '').trim();
    if (!USERNAME.test(name)) throw fail('username-bad');
    if (!(await usernameFree(name, session.uid))) throw fail('username-taken');
    const uid = session.uid;
    const profile = { username: name, createdAt: NOW };
    try {
      await dbPatch('', {
        [`usernames/${name.toLowerCase()}`]: uid,
        [`profiles/${uid}`]: profile,
        [`users/${uid}/createdAt`]: NOW,
        [`users/${uid}/lang`]: T('en', 'sr'),
        [`users/${uid}/appInstalledAt`]: NOW,
      });
    } catch (e) { throw e.code === 'denied' ? fail('username-taken') : e; }
    await load();
  }

  /* ---------- Google through the website ---------- */
  function googleToken(lang) {
    return new Promise((resolve, reject) => {
      const state = crypto.randomBytes(24).toString('base64url');
      const page = `${site}${lang === 'sr' ? '/sr' : ''}/login/`;
      let timer = null;
      const server = http.createServer((req, res) => {
        if (req.method !== 'POST' || req.url !== '/auth') { res.writeHead(404).end(); return; }
        let body = '';
        req.on('data', (c) => { body += c; if (body.length > 20000) req.destroy(); });
        req.on('end', () => {
          const f = new URLSearchParams(body);
          if (f.get('state') !== state || !f.get('id_token')) { res.writeHead(400, { 'Content-Type': 'text/plain' }).end('Bad request'); return; }
          res.writeHead(303, { Location: `${page}?done=1` }).end();
          finish(null, f.get('id_token'));
        });
      });
      const finish = (err, tok) => {
        clearTimeout(timer);
        googleCancel = null;
        server.close();
        if (err) reject(err); else resolve(tok);
      };
      googleCancel = () => finish(fail('cancelled'));
      timer = setTimeout(() => finish(fail('google-timeout')), 5 * 60 * 1000);
      server.on('error', (e) => finish(e));
      server.listen(0, '127.0.0.1', () => openUrl(`${page}?app=${server.address().port}&state=${state}`));
    });
  }

  /* ---------- actions the window can ask for ---------- */
  // A game knows its player by this number only, so two accounts on one computer do not share a garage.
  const playerId = (uid) => crypto.createHash('sha256').update('pbs-player:' + uid).digest('hex').slice(0, 16);
  const savePath = (uid, slug) => `progress/${uid}/${slug}/saves/main`;
  const playing = (player) => {
    if (!session || info.status !== 'signedIn' || player !== playerId(session.uid)) throw fail('denied');
    return session.uid;
  };
  // Reads or writes with the version tag of the database: a write with an old tag is refused (412).
  async function withTag(url, opts) {
    let r, body;
    try { r = await fetch(url, { ...opts, signal: AbortSignal.timeout(15000) }); body = await r.json(); } catch { throw fail('no-connection'); }
    if (r.status === 412) return { newer: true };
    if (!r.ok) throw fail(r.status === 401 || r.status === 403 ? 'denied' : `HTTP ${r.status}`);
    return { etag: r.headers.get('etag'), body };
  }

  // Pays for one thing from a game's own shop (buyItem below).
  async function payItem(slug, item, seen) {
    const uid = session.uid;
    const [it, balance, mine] = await Promise.all([
      dbGet(`shop/${slug}/${item}`, false), dbGet(`wallets/${uid}/balance`), dbGet(`purchases/${uid}/${slug}`).then((x) => x || {}),
    ]);
    if (mine[item]) throw fail('owned');
    const waiting = Object.entries(mine).filter(([k, p]) => k.startsWith(`${item}~`) && !p.usedAt).map(([, p]) => p.at);
    if (waiting.length) {
      if (Date.now() - Math.max(...waiting) < 180000) return api.gameInfo(slug); // the same purchase: hand it over, take nothing
      throw fail('owned');
    }
    if (!it || !it.published) throw fail('denied');
    if (it.priceCents !== seen) throw fail('price');
    if ((balance || 0) < it.priceCents) throw fail('credits');
    const id = it.kind === 'pack' ? `${item}~${Date.now().toString(36)}${crypto.randomBytes(5).toString('hex')}` : item;
    try {
      await dbPatch('', {
        [`wallets/${uid}/balance`]: balance - it.priceCents,
        [`wallets/${uid}/lastSpend`]: { gameId: slug, itemId: item, purchaseId: id, at: NOW },
        [`purchases/${uid}/${slug}/${id}`]: { itemId: item, priceCents: it.priceCents, at: NOW },
      });
    } catch (e) {
      // No answer: it may still have worked, so look before saying that nothing was paid.
      if (e.code !== 'no-connection' || !(await dbGet(`purchases/${uid}/${slug}/${id}`).catch(() => null))) throw e;
    }
    load().catch(() => {}); // the balance in the window
    return api.gameInfo(slug);
  }

  const api = {
    info: () => info,
    start: async () => {
      const saved = restore();
      if (saved && saved.refreshToken) { session = { ...saved, idToken: '', expiresAt: 0 }; if (saved.cache) info = { status: 'signedIn', ...saved.cache, offline: true }; }
      await load();
    },
    signIn: wrap(async (email, password) => {
      await signedIn(await post('accounts:signInWithPassword', { email: String(email || '').trim(), password: String(password || ''), returnSecureToken: true }));
    }),
    code: wrap(async (code) => {
      const digits = String(code || '').replace(/\D/g, '');
      if (!second) throw fail('SESSION_EXPIRED');
      if (digits.length !== 6) throw fail('code-missing');
      let r;
      try {
        r = await call(`${AUTH2}/accounts/mfaSignIn:finalize?key=${API_KEY}`, { method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ mfaPendingCredential: second.cred, mfaEnrollmentId: second.id, totpVerificationInfo: { verificationCode: digits } }) });
      } catch (e) {
        if (['INVALID_MFA_PENDING_CREDENTIAL', 'SESSION_EXPIRED'].includes(e.code)) { second = null; set({ status: 'signedOut' }); }
        throw e;
      }
      await signedIn({ ...r, localId: claims(r.idToken).user_id, email: second.email });
    }),
    cancelCode: () => { second = null; set({ status: 'signedOut' }); },
    signUp: wrap(async (username, email, password, password2) => {
      username = String(username || '').trim();
      if (!USERNAME.test(username)) throw fail('username-bad');
      if (String(password || '').length < 8) throw fail('password-short');
      if (password !== password2) throw fail('password-mismatch');
      if (!(await usernameFree(username))) throw fail('username-taken');
      setSession(await post('accounts:signUp', { email: String(email || '').trim(), password, returnSecureToken: true }));
      try { await createProfile(username); } catch (e) { console.warn('[account] profile', e.code); await load(); }
      try { await post('accounts:sendOobCode', { requestType: 'VERIFY_EMAIL', idToken: await token(), continueUrl: `${site}/account/` }); } catch (e) { console.warn('[account] verify mail', e.code); }
    }),
    google: wrap(async (lang) => {
      if (googleCancel) googleCancel();
      set({ ...info, waitingGoogle: true });
      let res;
      try {
        const g = await googleToken(lang);
        res = await post('accounts:signInWithIdp', { postBody: `id_token=${encodeURIComponent(g)}&providerId=google.com`, requestUri: 'http://localhost', returnSecureToken: true, returnIdpCredential: true });
      } finally { if (info.waitingGoogle) set({ ...info, waitingGoogle: false }); }
      await signedIn(res);
    }),
    cancelGoogle: () => { if (googleCancel) googleCancel(); },
    reset: wrap(async (email) => {
      try { await post('accounts:sendOobCode', { requestType: 'PASSWORD_RESET', email: String(email || '').trim(), continueUrl: `${site}/login/` }); }
      catch (e) { if (e.code !== 'EMAIL_NOT_FOUND') throw e; }
    }),
    chooseUsername: wrap((name) => createProfile(name)),
    resendVerify: wrap(async () => { await post('accounts:sendOobCode', { requestType: 'VERIFY_EMAIL', idToken: await token(), continueUrl: `${site}/account/` }); }),
    reload: wrap(async () => { await token(true); await load(); }),
    signOut: () => { session = null; save(); set({ status: 'signedOut' }); },

    // Buy credits: note the order (so the Ko-fi payment can be matched to this account), then open Ko-fi.
    // 0 = own amount; that order is written when the payment arrives.
    buyCredits: wrap(async (cents) => {
      cents = Number(cents);
      if (cents !== 0 && !PACKS[cents]) throw fail('denied');
      if (!session || !info.emailVerified) throw fail('verify-first');
      if (cents === 0) { openUrl(OWN_AMOUNT); watchCredits(); return; }
      const id = Date.now().toString(36) + crypto.randomBytes(6).toString('hex');
      await dbPut(`orders/${session.uid}/${id}`, { pack: cents, priceCents: cents, status: 'pending', createdAt: NOW, email: String(info.email || '').slice(0, 200) });
      openUrl(PACKS[cents]);
      watchCredits();
    }),

    // Paid games: what this account owns (also offline, from the last time we looked).
    owns: (slug) => info.status === 'signedIn' && (info.library || []).includes(slug),
    // Buy a whole game with credits. "seen" is the price the player saw, in cents. The wallet and the library
    // change in one write, and the database rules check the price, the balance and that it is not owned yet.
    buyGame: wrap(async (slug, seen) => {
      if (buying) return;
      if (!session || info.status !== 'signedIn') throw fail('denied');
      if (!/^[a-z0-9_-]{1,40}$/.test(slug)) throw fail('denied');
      buying = true;
      try {
        const uid = session.uid;
        const [g, balance, mine] = await Promise.all([dbGet(`catalog/${slug}`, false), dbGet(`wallets/${uid}/balance`), dbGet(`library/${uid}/${slug}`)]);
        if (mine) { await load(); throw fail('owned'); }
        if (!g || !g.published || !(g.priceCents > 0)) throw fail('not-sold');
        if (g.priceCents !== Number(seen)) throw fail('price');
        if ((balance || 0) < g.priceCents) throw fail('credits');
        try {
          await dbPatch('', {
            [`wallets/${uid}/balance`]: balance - g.priceCents,
            [`wallets/${uid}/lastSpend`]: { gameId: slug, at: NOW },
            [`library/${uid}/${slug}`]: { source: 'credits', at: NOW },
          });
        } catch (e) {
          // No answer: it may still have worked, so look before saying that it failed.
          if (e.code !== 'no-connection' || !(await dbGet(`library/${uid}/${slug}`).catch(() => null))) throw e;
        }
        await load();
      } finally { buying = false; }
    }),

    /* ---------- for a running game (lib/gamelink.js) ---------- */
    // The key that unlocks the files of a paid game (lib/seal.js). The rules show it only to its owners.
    gameKey: async (slug) => {
      if (!session || info.status !== 'signedIn') throw new Error(T('Sign in first.', 'Prvo se prijavi.'));
      const d = await dbGet(`downloads/${slug}`).catch((e) => { throw e.code === 'no-connection' ? e : new Error(T('Buy the game first.', 'Prvo kupi igru.')); });
      const key = Buffer.from(String((d && d.key) || ''), 'base64');
      if (key.length !== 32) throw new Error(T('This game cannot be installed yet. Try again later.', 'Ova igra još ne može da se instalira. Probaj kasnije.'));
      return key;
    },
    // A free game that is installed goes into the player's library, like a bought one, so the admin page can count players.
    noteFree: async (slug) => {
      if (!session || info.status !== 'signedIn' || (info.library || []).includes(slug)) return false;
      const uid = session.uid;
      try { await dbPut(`library/${uid}/${slug}`, { source: 'free', at: NOW }); } catch { return false; } // next time then
      if (session && session.uid === uid && info.status === 'signedIn') info.library = [...(info.library || []), slug];
      return true;
    },
    gameInfo: async (slug) => {
      if (!session || info.status !== 'signedIn') throw fail('denied');
      const uid = session.uid;
      const [items, mine, wallet, extra, badge] = await Promise.all([
        dbGet(`shop/${slug}`, false), dbGet(`purchases/${uid}/${slug}`), dbGet(`wallets/${uid}`),
        dbGet(`admins/${uid}`).catch(() => null), // only an admin may read this
        dbGet(`verified/${uid}`, false),
      ]);
      const bought = Object.entries(mine || {});
      const isPack = (p) => p.includes('~');
      return {
        player: playerId(uid), username: session.cache ? session.cache.username : '', credits: (wallet && wallet.balance) || 0,
        admin: extra === true || (session.email === ADMIN_EMAIL && info.emailVerified === true), verified: !!badge,
        shop: Object.fromEntries(Object.entries(items || {}).filter(([, i]) => i.published).map(([id, i]) => [id, { priceCents: i.priceCents, kind: i.kind }])),
        owned: bought.filter(([id]) => !isPack(id)).map(([, p]) => p.itemId),
        packs: bought.filter(([id, p]) => isPack(id) && !p.usedAt).map(([id, p]) => ({ id, item: p.itemId })),
      };
    },
    // Nothing is paid twice: one purchase at a time, a look or a car only once, and a coin pack not again while
    // the last one still waits for the game (then the answer got lost, and the player pressed Buy again).
    buyItem: async (slug, item, seen) => {
      if (!session || info.status !== 'signedIn') throw fail('denied');
      if (!/^[a-z0-9_-]{1,40}$/.test(item)) throw fail('denied');
      if (buying) throw fail('busy');
      buying = true;
      try { return await payItem(slug, item, seen); } finally { buying = false; }
    },
    // What the player has in a game (Coins, cars, colors) lives in progress/<uid>/<game>/saves/<slot>. A save only
    // goes in if nothing newer is there: "seen" is the savedAt the game last saw. Otherwise the game gets the
    // newer one back, puts both together and tries again.
    loadGame: async (slug, player) => {
      const uid = playing(player);
      return { save: (await dbGet(savePath(uid, slug))) || null };
    },
    saveGame: async (slug, player, data, seen) => {
      const uid = playing(player);
      if (typeof data !== 'string' || !data || data.length > 60000) throw fail('denied');
      const url = dbUrl(savePath(uid, slug), await token());
      const { etag, body } = await withTag(url, { headers: { 'X-Firebase-ETag': 'true' } });
      if (((body && body.savedAt) || 0) !== seen) return { save: body || null };
      const put = await withTag(url, { method: 'PUT', headers: { 'Content-Type': 'application/json', 'if-match': etag }, body: JSON.stringify({ data, savedAt: NOW }) });
      if (put.newer) return { save: (await dbGet(savePath(uid, slug))) || null };
      return { savedAt: put.body.savedAt };
    },
    // Rooms for the online game (lib/rooms.js), new for every start of the game.
    openRooms: () => rooms.create({
      get: dbGet, patch: dbPatch, put: dbPut, now: NOW, fail, playerId,
      me: () => { if (!session || info.status !== 'signedIn') throw fail('denied'); return { uid: session.uid, name: session.cache ? session.cache.username : '' }; },
    }),
    collectPack: async (slug, id) => {
      if (!session || !/^[a-z0-9_-]{1,40}~[a-z0-9]{1,40}$/.test(id)) throw fail('denied');
      const p = await dbGet(`purchases/${session.uid}/${slug}/${id}`);
      if (!p || p.usedAt) throw fail('denied');
      await dbPut(`purchases/${session.uid}/${slug}/${id}/usedAt`, NOW);
      return { ok: true };
    },

    /* ---------- friends ---------- */
    friends: wrap(async () => {
      if (!session) return { friends: [], incoming: [], outgoing: [] };
      const uid = session.uid;
      const [mine, incoming, sent] = await Promise.all([dbGet(`friends/${uid}`), dbGet(`friendRequests/${uid}`), dbGet(`sentRequests/${uid}`)]);
      const person = async (id, extra = {}) => {
        const [p, a, s, v] = await Promise.all([
          dbGet(`profiles/${id}`, false).catch(() => null), dbGet(`avatars/${id}`, false).catch(() => null),
          extra.status ? dbGet(`status/${id}`).catch(() => null) : null,
          dbGet(`verified/${id}`, false).catch(() => null),
        ]);
        const fresh = s && s.state !== 'offline' && Date.now() - (s.lastChanged || 0) < 11 * 60 * 1000;
        return { uid: id, username: (p && p.username) || extra.username || '?', displayName: (p && p.displayName) || '', avatar: a || '', verified: !!v,
          state: fresh ? s.state : 'offline', game: (fresh && s.game) || '', at: extra.at || 0 };
      };
      return {
        friends: await Promise.all(Object.keys(mine || {}).map((id) => person(id, { status: true }))),
        incoming: await Promise.all(Object.entries(incoming || {}).map(([id, r]) => person(id, r))),
        outgoing: await Promise.all(Object.keys(sent || {}).map((id) => person(id))),
      };
    }),
    addFriend: wrap(async (name) => {
      name = String(name || '').trim();
      if (!USERNAME.test(name)) throw fail('username-bad');
      const to = await dbGet(`usernames/${name.toLowerCase()}`, false);
      if (!to) throw fail('user-not-found');
      const uid = session.uid;
      if (to === uid) throw fail('self');
      if (await dbGet(`friends/${uid}/${to}`)) throw fail('already-friends');
      if (await dbGet(`friendRequests/${uid}/${to}`)) return api.acceptFriend(to); // they already asked me
      await dbPatch('', { [`friendRequests/${to}/${uid}`]: { at: NOW, username: session.cache.username }, [`sentRequests/${uid}/${to}`]: true });
    }),
    acceptFriend: wrap(async (from) => {
      const uid = session.uid;
      await dbPatch('', { [`friends/${uid}/${from}`]: true, [`friends/${from}/${uid}`]: true, [`friendRequests/${uid}/${from}`]: null, [`sentRequests/${from}/${uid}`]: null });
    }),
    declineFriend: wrap(async (from) => {
      await dbPatch('', { [`friendRequests/${session.uid}/${from}`]: null, [`sentRequests/${from}/${session.uid}`]: null });
    }),
    cancelRequest: wrap(async (to) => {
      await dbPatch('', { [`friendRequests/${to}/${session.uid}`]: null, [`sentRequests/${session.uid}/${to}`]: null });
    }),
    removeFriend: wrap(async (other) => {
      await dbPatch('', { [`friends/${session.uid}/${other}`]: null, [`friends/${other}/${session.uid}`]: null });
    }),
    // Online / in-game for friends. Best effort: never stops the app.
    setStatus: async (state, game) => {
      if (!session || info.status !== 'signedIn') return;
      try { await dbPut(`status/${session.uid}`, { state, lastChanged: NOW, ...(game ? { game } : {}) }); } catch { /* offline */ }
    },
  };
  return api;
}

module.exports = { create };
