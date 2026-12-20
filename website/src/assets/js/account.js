/* PB Studios accounts on the website (Firebase project pb-studios):
   sign in, sign up, password reset, the account page, and the Google sign-in hand-off for the PB Studios App.
   On localhost it talks to the local Firebase emulators instead (add ?live to use the real project). */
import { initializeApp } from 'https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js';
import {
  getAuth, connectAuthEmulator, onAuthStateChanged, signInWithEmailAndPassword, createUserWithEmailAndPassword,
  GoogleAuthProvider, signInWithPopup, sendEmailVerification, sendPasswordResetEmail, signOut,
  reauthenticateWithCredential, EmailAuthProvider, updatePassword, verifyBeforeUpdateEmail,
} from 'https://www.gstatic.com/firebasejs/13.5.1/firebase-auth.js';
import {
  getDatabase, connectDatabaseEmulator, ref, get, set, push, update, serverTimestamp,
} from 'https://www.gstatic.com/firebasejs/13.5.1/firebase-database.js';

const CONFIG = {
  apiKey: 'AIzaSyBtMpG5Iqhhkvlykt2NebCHgZGd6iv8SaI',
  authDomain: 'pb-studios.firebaseapp.com',
  databaseURL: 'https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app',
  projectId: 'pb-studios',
  storageBucket: 'pb-studios.firebasestorage.app',
  messagingSenderId: '1071066934676',
  appId: '1:1071066934676:web:a5b100ce78457b370a7381',
};

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const SRB = document.documentElement.lang === 'sr';
const t = (en, sr) => (SRB ? sr : en);
const BASE = SRB ? '/sr' : '';
const params = new URLSearchParams(location.search);
const LOCAL = ['localhost', '127.0.0.1'].includes(location.hostname) && !params.has('live');

const app = initializeApp(CONFIG);
const auth = getAuth(app);
const db = getDatabase(app);
if (LOCAL) {
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectDatabaseEmulator(db, '127.0.0.1', 9123);
}
auth.languageCode = SRB ? 'sr' : 'en';

const root = $('[data-auth]');
const PAGE = root ? root.dataset.auth : '';
const USERNAME = /^[A-Za-z0-9_]{3,20}$/;
const back = (p) => ({ url: location.origin + BASE + p });

/* ---------- messages ---------- */
const fail = (code) => Object.assign(new Error(code), { code });
const denied = (e) => /permission.denied/i.test((e && (e.code || e.message)) || '');
function errText(e) {
  const code = denied(e) ? 'denied' : (e && (e.code || e.message)) || 'unknown';
  const wrong = t('Wrong email or password.', 'Pogrešan email ili lozinka.');
  const M = {
    'auth/invalid-credential': wrong,
    'auth/wrong-password': wrong,
    'auth/user-not-found': wrong,
    'auth/invalid-email': t('Enter a valid email address.', 'Unesi ispravnu email adresu.'),
    'auth/missing-email': t('Enter your email.', 'Unesi email.'),
    'auth/missing-password': t('Enter your password.', 'Unesi lozinku.'),
    'auth/email-already-in-use': t('An account with this email already exists. Sign in instead.', 'Nalog sa ovim emailom već postoji. Prijavi se.'),
    'auth/weak-password': t('Password must be at least 8 characters.', 'Lozinka mora imati bar 8 znakova.'),
    'auth/too-many-requests': t('Too many tries. Wait a few minutes and try again.', 'Previše pokušaja. Sačekaj par minuta pa probaj ponovo.'),
    'auth/network-request-failed': t('No connection. Check your internet and try again.', 'Nema veze. Proveri internet i probaj ponovo.'),
    'auth/popup-blocked': t('Your browser blocked the Google window. Allow pop-ups for this site and try again.', 'Pregledač je blokirao Google prozor. Dozvoli iskačuće prozore za ovaj sajt i probaj ponovo.'),
    'auth/requires-recent-login': t('For your safety, sign out, sign in again and repeat this.', 'Radi sigurnosti, odjavi se, prijavi ponovo i ponovi ovo.'),
    'auth/account-exists-with-different-credential': t('This email already has an account with a password. Sign in with your password.', 'Ovaj email već ima nalog sa lozinkom. Prijavi se lozinkom.'),
    'auth/user-disabled': t('This account is turned off. Contact PB Studios.', 'Ovaj nalog je isključen. Javi se PB Studiosu.'),
    'auth/unauthorized-domain': t('Sign-in is not allowed on this address.', 'Prijava nije dozvoljena na ovoj adresi.'),
    'username-taken': t('That username is taken. Try another one.', 'To korisničko ime je zauzeto. Probaj drugo.'),
    'username-bad': t('Username: 3 to 20 letters, numbers or _.', 'Korisničko ime: 3 do 20 slova, brojeva ili _.'),
    'password-short': t('Password must be at least 8 characters.', 'Lozinka mora imati bar 8 znakova.'),
    'password-mismatch': t('The passwords do not match.', 'Lozinke se ne poklapaju.'),
    'user-not-found': t('No player has that username.', 'Nijedan igrač nema to korisničko ime.'),
    self: t('That is your own username.', 'To je tvoje korisničko ime.'),
    'already-friends': t('You are already friends.', 'Već ste prijatelji.'),
    'image-bad': t('Use a PNG, JPG or WebP picture.', 'Izaberi PNG, JPG ili WebP sliku.'),
    'image-big': t('That picture is too big. Try a smaller one.', 'Slika je prevelika. Probaj manju.'),
    denied: t('That was not allowed. Refresh the page and try again.', 'To nije dozvoljeno. Osveži stranicu i probaj ponovo.'),
  };
  return M[code] || t(`Something went wrong (${code}). Try again.`, `Nešto nije u redu (${code}). Probaj ponovo.`);
}
const quiet = (e) => ['auth/popup-closed-by-user', 'auth/cancelled-popup-request', 'auth/user-cancelled'].includes(e && e.code);

function say(scope, text, kind = 'error') {
  const el = $('[data-msg]', scope);
  if (!el) return;
  el.textContent = text;
  el.className = 'msg msg-' + kind;
  el.hidden = !text;
  if (text) el.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
}
const clear = (scope) => say(scope, '');

// Runs an action with its button disabled; shows the error under the card.
async function act(btn, scope, fn) {
  if (btn.disabled) return;
  btn.disabled = true;
  btn.classList.add('is-busy');
  clear(scope);
  try { await fn(); }
  catch (e) { if (!quiet(e)) { console.warn(e); say(scope, errText(e)); } }
  finally { btn.disabled = false; btn.classList.remove('is-busy'); }
}

/* ---------- header button (site.js reads this on every page) ---------- */
function setChip(name) {
  if (name) localStorage.setItem('pb.account', JSON.stringify({ name }));
  else localStorage.removeItem('pb.account');
  const a = $('[data-acct]');
  if (!a) return;
  a.href = BASE + (name ? '/account/' : '/login/');
  $('[data-acct-name]', a).textContent = name || t('Sign in', 'Prijavi se');
  a.title = name || t('Sign in', 'Prijavi se');
}

/* ---------- profile ---------- */
// Same reserved names as the database rules (accounts/rules/build-rules.mjs); only the admin may take them.
const RESERVED = ['branko', 'admin', 'administrator', 'pbstudios', 'pb_studios', 'support', 'moderator', 'mod', 'system', 'official', 'staff'];
async function usernameFree(name, uid) {
  if (RESERVED.includes(name.toLowerCase()) && !(auth.currentUser && auth.currentUser.email === 'bakipakilaki@gmail.com')) return false;
  const s = await get(ref(db, `usernames/${name.toLowerCase()}`));
  return !s.exists() || s.val() === uid;
}

async function createProfile(user, name) {
  if (!USERNAME.test(name)) throw fail('username-bad');
  if (!(await usernameFree(name, user.uid))) throw fail('username-taken');
  const profile = { username: name, createdAt: serverTimestamp() };
  if (user.displayName) profile.displayName = user.displayName.slice(0, 40);
  try {
    await update(ref(db), {
      [`usernames/${name.toLowerCase()}`]: user.uid,
      [`profiles/${user.uid}`]: profile,
      [`users/${user.uid}/createdAt`]: serverTimestamp(),
      [`users/${user.uid}/lang`]: SRB ? 'sr' : 'en',
    });
  } catch (e) {
    throw denied(e) ? fail('username-taken') : e;
  }
}

const hasProfile = async (user) => (await get(ref(db, `profiles/${user.uid}/username`))).exists();

function google() {
  const provider = new GoogleAuthProvider();
  provider.setCustomParameters({ prompt: 'select_account' });
  return signInWithPopup(auth, provider);
}

const nextUrl = () => {
  const n = params.get('next') || '';
  return /^\/[^/\\]/.test(n) ? n : BASE + '/account/';
};

/* ---------- sign in (and the PB Studios App hand-off) ---------- */
function initLogin() {
  const card = $('.auth-card', root);
  // The app opens /login/?app=<port>&state=<random>; after Google sign-in we post the Google token
  // to the app's own one-time listener on this computer (127.0.0.1), never to anywhere else.
  const port = Number(params.get('app'));
  const state = params.get('state') || '';
  const appMode = Number.isInteger(port) && port >= 1024 && port <= 65535 && /^[A-Za-z0-9_-]{16,128}$/.test(state);
  const showApp = (on) => {
    $$('[data-app-only]', root).forEach((el) => (el.hidden = !on));
    $$('[data-web-only]', root).forEach((el) => (el.hidden = on));
  };
  if (params.has('done')) {
    showApp(true);
    $$('[data-app-only], [data-google], [data-msg]', root).forEach((el) => (el.hidden = true));
    $('[data-app-done]', root).hidden = false;
    return;
  }
  showApp(appMode);
  let busy = false;
  if (!appMode) auth.authStateReady().then(() => { if (auth.currentUser && !busy) location.replace(nextUrl()); });

  const gbtn = $('[data-google]', root);
  gbtn.addEventListener('click', () => act(gbtn, card, async () => {
    busy = true;
    const res = await google();
    if (appMode) {
      const cred = GoogleAuthProvider.credentialFromResult(res);
      if (!cred || !cred.idToken) throw fail('no-google-token');
      const f = document.createElement('form');
      f.method = 'POST';
      f.action = `http://127.0.0.1:${port}/auth`;
      for (const [k, v] of Object.entries({ state, id_token: cred.idToken, lang: SRB ? 'sr' : 'en' })) {
        const i = document.createElement('input');
        i.type = 'hidden'; i.name = k; i.value = v;
        f.append(i);
      }
      document.body.append(f);
      f.submit();
      return;
    }
    location.href = (await hasProfile(res.user)) ? nextUrl() : BASE + '/account/';
  }));

  const form = $('[data-form="login"]', root);
  const sbtn = $('button[type="submit"]', form);
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    act(sbtn, card, async () => {
      busy = true;
      await signInWithEmailAndPassword(auth, form.email.value.trim(), form.password.value);
      location.href = nextUrl();
    });
  });
}

/* ---------- sign up ---------- */
function initSignup() {
  const card = $('.auth-card', root);
  let busy = false;
  auth.authStateReady().then(() => { if (auth.currentUser && !busy) location.replace(BASE + '/account/'); });

  const gbtn = $('[data-google]', root);
  gbtn.addEventListener('click', () => act(gbtn, card, async () => {
    busy = true;
    await google();
    location.href = BASE + '/account/';
  }));

  const form = $('[data-form="signup"]', root);
  const sbtn = $('button[type="submit"]', form);
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    act(sbtn, card, async () => {
      const name = form.username.value.trim();
      if (!USERNAME.test(name)) throw fail('username-bad');
      if (form.password.value.length < 8) throw fail('password-short');
      if (form.password.value !== form.password2.value) throw fail('password-mismatch');
      if (!(await usernameFree(name))) throw fail('username-taken');
      busy = true;
      const { user } = await createUserWithEmailAndPassword(auth, form.email.value.trim(), form.password.value);
      try { await createProfile(user, name); } catch (err) { console.warn(err); } // the account page asks again
      try { await sendEmailVerification(user, back('/account/')); } catch (err) { console.warn(err); }
      location.href = BASE + '/account/';
    });
  });
}

/* ---------- reset password ---------- */
function initReset() {
  const card = $('.auth-card', root);
  const form = $('[data-form="reset"]', root);
  const sbtn = $('button[type="submit"]', form);
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    act(sbtn, card, async () => {
      try { await sendPasswordResetEmail(auth, form.email.value.trim(), back('/login/')); }
      catch (err) { if (err.code !== 'auth/user-not-found') throw err; }
      say(card, t('If an account uses that email, we sent it a link. Check your inbox and spam folder.', 'Ako nalog koristi taj email, poslali smo link. Proveri inbox i spam.'), 'ok');
    });
  });
}

/* ---------- account page ---------- */
// Credit packs (euro cents) and their Ko-fi shop items. Must match CREDIT_PACKS in accounts/rules/build-rules.mjs.
const KOFI_SHOP = 'https://ko-fi.com/pb_studios/shop';
const PACKS = { 500: KOFI_SHOP, 1000: KOFI_SHOP, 2000: KOFI_SHOP };
const money = (cents) => new Intl.NumberFormat(SRB ? 'sr-Latn-RS' : 'en-IE', { style: 'currency', currency: 'EUR' }).format((cents || 0) / 100);
const SOURCE = {
  free: t('Free', 'Besplatno'), code: t('Gift code', 'Poklon kod'), credits: t('Bought with credits', 'Kupljeno kreditima'),
  purchase: t('Bought', 'Kupljeno'), admin: t('Gift from PB Studios', 'Poklon od PB Studiosa'), event: t('Event', 'Događaj'),
};

async function toAvatar(file) {
  if (!/^image\/(png|jpeg|webp)$/.test(file.type)) throw fail('image-bad');
  const bmp = await createImageBitmap(file);
  const S = 256;
  const c = document.createElement('canvas');
  c.width = c.height = S;
  const side = Math.min(bmp.width, bmp.height);
  c.getContext('2d').drawImage(bmp, (bmp.width - side) / 2, (bmp.height - side) / 2, side, side, 0, 0, S, S);
  let url = c.toDataURL('image/webp', 0.85);
  if (!url.startsWith('data:image/webp')) url = c.toDataURL('image/jpeg', 0.85); // browsers without WebP export
  if (url.length > 150000) url = c.toDataURL('image/jpeg', 0.7);
  if (url.length > 150000) throw fail('image-big');
  return url;
}

function paintAvatar(src, name) {
  $$('[data-avatar]', root).forEach((a) => {
    const img = $('[data-avatar-img]', a);
    img.hidden = !src;
    if (src) img.src = src;
    $('[data-avatar-letter]', a).textContent = src ? '' : (name || '?').charAt(0).toUpperCase();
  });
}

function initAccount() {
  const views = Object.fromEntries($$('[data-view]', root).map((v) => [v.dataset.view, v]));
  const show = (name) => Object.entries(views).forEach(([k, v]) => (v.hidden = k !== name));
  const main = views.main;
  let user = null;
  let profile = null;

  // Username step (new Google accounts, or a sign-up whose name was taken meanwhile).
  const uform = $('[data-form="username"]', root);
  const ubtn = $('button[type="submit"]', uform);
  uform.addEventListener('submit', (e) => {
    e.preventDefault();
    act(ubtn, views.username, async () => {
      await createProfile(user, uform.username.value.trim());
      await load();
    });
  });

  $$('[data-signout]', root).forEach((b) => b.addEventListener('click', async () => {
    await signOut(auth);
    setChip(null);
    location.href = BASE + '/';
  }));

  async function load() {
    await user.reload().catch(() => {});
    const uid = user.uid;
    const [p, av, wallet, lib, cat] = await Promise.all(
      [`profiles/${uid}`, `avatars/${uid}`, `wallets/${uid}`, `library/${uid}`, 'catalog'].map((x) => get(ref(db, x))),
    );
    if (!p.exists()) {
      setChip(null);
      const suggestion = (user.displayName || user.email || '').split('@')[0].replace(/[^A-Za-z0-9_]/g, '').slice(0, 20);
      if (!uform.username.value && suggestion.length >= 3) uform.username.value = suggestion;
      show('username');
      return;
    }
    profile = p.val();
    setChip(profile.username);
    show('main');

    const password = user.providerData.some((x) => x.providerId === 'password');
    $('[data-username]', root).textContent = profile.displayName || profile.username;
    $('[data-email-line]', root).textContent = `@${profile.username} · ${user.email || ''} · ${user.emailVerified ? t('verified', 'potvrđen') : t('not verified', 'nije potvrđen')}`;
    $$('[data-email]', root).forEach((el) => (el.textContent = user.email || ''));
    $('[data-verify]', root).hidden = user.emailVerified || !password;
    paintAvatar(av.exists() ? av.val() : '', profile.username);

    const pf = $('[data-form="profile"]', root);
    pf.username.value = profile.username;
    pf.displayName.value = profile.displayName || '';
    pf.bio.value = profile.bio || '';

    const owned = Object.entries(lib.val() || {});
    const games = cat.val() || {};
    const list = $('[data-library]', root);
    list.replaceChildren(...owned.map(([id, g]) => {
      const li = document.createElement('li');
      const b = document.createElement('b');
      b.textContent = (games[id] && games[id].title) || id;
      const s = document.createElement('span');
      s.textContent = SOURCE[g.source] || '';
      li.append(b, s);
      return li;
    }));
    $('[data-library-empty]', root).hidden = owned.length > 0;
    $('[data-credits]', root).textContent = money(wallet.exists() ? wallet.val().balance : 0);
    $('[data-buy]', root).hidden = !user.emailVerified;

    $('[data-google-note]', root).hidden = password;
    $('[data-pw-email]', root).hidden = !password || !user.emailVerified;
    $('[data-form="password"]', root).hidden = !password || user.emailVerified;
    $('[data-form="email"]', root).hidden = !password;
  }

  // Verify email
  const resend = $('[data-resend]', root);
  resend.addEventListener('click', () => act(resend, main, async () => {
    await sendEmailVerification(user, back('/account/'));
    say(main, t('Sent. Check your inbox and spam folder.', 'Poslato. Proveri inbox i spam.'), 'ok');
  }));
  const reload = $('[data-reload]', root);
  reload.addEventListener('click', () => act(reload, main, async () => {
    await user.reload();
    await user.getIdToken(true); // the database sees the new "verified" only with a fresh token
    await load();
    if (!user.emailVerified) say(main, t('Not verified yet. Open the link in the email first.', 'Još nije potvrđen. Prvo otvori link iz emaila.'));
  }));

  // Profile
  const pf = $('[data-form="profile"]', root);
  const pbtn = $('button[type="submit"]', pf);
  pf.addEventListener('submit', (e) => {
    e.preventDefault();
    act(pbtn, main, async () => {
      const uid = user.uid;
      const name = pf.username.value.trim();
      const up = {};
      if (name !== profile.username) {
        if (!USERNAME.test(name)) throw fail('username-bad');
        if (name.toLowerCase() !== profile.username.toLowerCase()) {
          if (!(await usernameFree(name, uid))) throw fail('username-taken');
          up[`usernames/${name.toLowerCase()}`] = uid;
          up[`usernames/${profile.username.toLowerCase()}`] = null;
        }
        up[`profiles/${uid}/username`] = name;
      }
      up[`profiles/${uid}/displayName`] = pf.displayName.value.trim().slice(0, 40) || null;
      up[`profiles/${uid}/bio`] = pf.bio.value.trim().slice(0, 300) || null;
      try { await update(ref(db), up); } catch (err) { throw denied(err) && up[`usernames/${name.toLowerCase()}`] ? fail('username-taken') : err; }
      await load();
      say(main, t('Profile saved.', 'Profil je sačuvan.'), 'ok');
    });
  });
  const file = $('input[name="avatar"]', pf);
  file.addEventListener('change', () => {
    const f = file.files[0];
    file.value = '';
    if (!f) return;
    act(pbtn, main, async () => {
      const url = await toAvatar(f);
      await update(ref(db), { [`avatars/${user.uid}`]: url, [`profiles/${user.uid}/avatarAt`]: serverTimestamp() });
      paintAvatar(url, profile.username);
      say(main, t('Picture updated.', 'Slika je promenjena.'), 'ok');
    });
  });

  // Password: verified email -> change by email link; otherwise with the current password.
  const pwMail = $('[data-pw-mail]', root);
  pwMail.addEventListener('click', () => act(pwMail, main, async () => {
    await sendPasswordResetEmail(auth, user.email, back('/login/'));
    say(main, t(`We sent a password change link to ${user.email}.`, `Poslali smo link za promenu lozinke na ${user.email}.`), 'ok');
  }));
  const pw = $('[data-form="password"]', root);
  const pwbtn = $('button[type="submit"]', pw);
  pw.addEventListener('submit', (e) => {
    e.preventDefault();
    act(pwbtn, main, async () => {
      if (pw.password.value.length < 8) throw fail('password-short');
      if (pw.password.value !== pw.password2.value) throw fail('password-mismatch');
      await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, pw.old.value));
      await updatePassword(user, pw.password.value);
      pw.reset();
      say(main, t('Password changed.', 'Lozinka je promenjena.'), 'ok');
    });
  });
  const em = $('[data-form="email"]', root);
  const embtn = $('button[type="submit"]', em);
  em.addEventListener('submit', (e) => {
    e.preventDefault();
    act(embtn, main, async () => {
      const to = em.email.value.trim();
      await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, em.old.value));
      await verifyBeforeUpdateEmail(user, to, back('/account/'));
      em.reset();
      say(main, t(`We sent a confirmation link to ${to}. Your email changes when you open it.`, `Poslali smo link za potvrdu na ${to}. Email se menja kada ga otvoriš.`), 'ok');
    });
  });

  // Buy credits: note the order (so we can match the Ko-fi payment to this account), then open Ko-fi.
  $$('[data-pack]', root).forEach((b) => b.addEventListener('click', () => {
    const cents = Number(b.dataset.pack);
    const tab = window.open('about:blank', '_blank'); // opened right away so pop-up blockers allow it
    act(b, main, async () => {
      try {
        await set(push(ref(db, `orders/${user.uid}`)), { pack: cents, priceCents: cents, status: 'pending', createdAt: serverTimestamp(), email: (user.email || '').slice(0, 200) });
      } catch (e) { if (tab) tab.close(); throw e; }
      if (tab) { tab.opener = null; tab.location.href = PACKS[cents]; } else location.href = PACKS[cents];
      say(main, t('Ko-fi opened in a new tab. Finish paying there; your credits arrive within 24 hours.', 'Ko-fi je otvoren u novoj kartici. Završi plaćanje tamo; krediti stižu u roku od 24 sata.'), 'ok');
    });
  }));

  onAuthStateChanged(auth, (u) => {
    if (!u) {
      setChip(null);
      location.replace(`${BASE}/login/?next=${encodeURIComponent(location.pathname)}`);
      return;
    }
    user = u;
    load().catch((e) => { console.warn(e); show('main'); say(main, errText(e)); });
  });
}

/* ---------- friends ---------- */
const escHtml = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
function initFriends() {
  const views = Object.fromEntries($$('[data-view]', root).map((v) => [v.dataset.view, v]));
  const main = views.main;
  const form = $('[data-form="friend"]', root);
  const fbtn = $('button[type="submit"]', form);
  let user = null;
  let me = null;
  const GAMES = { 'run-for-life': 'Run For Life I' };

  const read = async (p) => { try { const s = await get(ref(db, p)); return s.exists() ? s.val() : null; } catch { return null; } };
  async function person(id, extra = {}) {
    const [p, a, st] = await Promise.all([read(`profiles/${id}`), read(`avatars/${id}`), extra.status ? read(`status/${id}`) : null]);
    const fresh = st && st.state !== 'offline' && Date.now() - (st.lastChanged || 0) < 11 * 60 * 1000;
    return { uid: id, username: (p && p.username) || extra.username || '?', displayName: (p && p.displayName) || '',
      avatar: typeof a === 'string' && a.startsWith('data:image/') ? a : '', state: fresh ? st.state : 'offline', game: (fresh && st.game) || '' };
  }
  const statusText = (p) => (p.state === 'in-game' ? t(`Playing ${GAMES[p.game] || p.game}`, `Igra ${GAMES[p.game] || p.game}`)
    : p.state === 'offline' ? t('Offline', 'Van mreže') : t('Online', 'Na mreži'));
  function row(p, sub, buttons) {
    const letter = escHtml((p.displayName || p.username).charAt(0).toUpperCase());
    return `<li class="friend"><span class="avatar">${p.avatar ? `<img src="${escHtml(p.avatar)}" alt="">` : letter}</span>
      <div class="friend-info"><b>${escHtml(p.displayName || p.username)}</b><span>@${escHtml(p.username)} · ${sub}</span></div><div class="row">${buttons}</div></li>`;
  }
  const btn = (kind, uid, label, cls = 'btn-ghost') => `<button class="btn ${cls} btn-sm" type="button" data-${kind}="${escHtml(uid)}">${escHtml(label)}</button>`;

  async function load() {
    const uid = user.uid;
    const [mine, incoming, sent] = await Promise.all([read(`friends/${uid}`), read(`friendRequests/${uid}`), read(`sentRequests/${uid}`)]);
    const [friends, asks, outgoing] = await Promise.all([
      Promise.all(Object.keys(mine || {}).map((id) => person(id, { status: true }))),
      Promise.all(Object.entries(incoming || {}).map(([id, r]) => person(id, r))),
      Promise.all(Object.keys(sent || {}).map((id) => person(id))),
    ]);
    friends.sort((x, y) => (x.state === 'offline') - (y.state === 'offline') || x.username.localeCompare(y.username));
    $('[data-incoming-wrap]', root).hidden = !asks.length;
    $('[data-incoming-count]', root).textContent = asks.length;
    $('[data-incoming]', root).innerHTML = asks.map((p) => row(p, escHtml(t('wants to be your friend', 'želi da budete drugari')),
      btn('accept', p.uid, t('Accept', 'Prihvati'), 'btn-primary') + btn('decline', p.uid, t('Decline', 'Odbij')))).join('');
    $('[data-friends]', root).innerHTML = friends.map((p) => row(p, `<i class="dot ${escHtml(p.state)}"></i>${escHtml(statusText(p))}`,
      `<button class="btn btn-ghost btn-sm" type="button" data-unfriend="${escHtml(p.uid)}" data-name="${escHtml(p.username)}">${escHtml(t('Remove', 'Ukloni'))}</button>`)).join('');
    $('[data-friends-empty]', root).hidden = friends.length > 0;
    $('[data-outgoing-wrap]', root).hidden = !outgoing.length;
    $('[data-outgoing]', root).innerHTML = outgoing.map((p) => row(p, escHtml(t('waiting for an answer', 'čeka odgovor')), btn('cancel', p.uid, t('Cancel', 'Otkaži')))).join('');
  }

  form.addEventListener('submit', (e) => {
    e.preventDefault();
    act(fbtn, main, async () => {
      const name = form.friend.value.trim();
      if (!USERNAME.test(name)) throw fail('username-bad');
      const s = await get(ref(db, `usernames/${name.toLowerCase()}`));
      if (!s.exists()) throw fail('user-not-found');
      const to = s.val();
      const uid = user.uid;
      if (to === uid) throw fail('self');
      if (await read(`friends/${uid}/${to}`)) throw fail('already-friends');
      if (await read(`friendRequests/${uid}/${to}`)) {
        // They already asked: accept instead.
        await update(ref(db), { [`friends/${uid}/${to}`]: true, [`friends/${to}/${uid}`]: true, [`friendRequests/${uid}/${to}`]: null, [`sentRequests/${to}/${uid}`]: null });
      } else {
        await update(ref(db), { [`friendRequests/${to}/${uid}`]: { at: serverTimestamp(), username: me.username }, [`sentRequests/${uid}/${to}`]: true });
      }
      form.friend.value = '';
      await load();
      say(main, t(`Request sent to ${name}.`, `Zahtev je poslat igraču ${name}.`), 'ok');
    });
  });

  root.addEventListener('click', (e) => {
    const b = e.target.closest('button[data-accept], button[data-decline], button[data-cancel], button[data-unfriend]');
    if (!b) return;
    const uid = user.uid;
    const d = b.dataset;
    let changes = null;
    if (d.accept) changes = { [`friends/${uid}/${d.accept}`]: true, [`friends/${d.accept}/${uid}`]: true, [`friendRequests/${uid}/${d.accept}`]: null, [`sentRequests/${d.accept}/${uid}`]: null };
    else if (d.decline) changes = { [`friendRequests/${uid}/${d.decline}`]: null, [`sentRequests/${d.decline}/${uid}`]: null };
    else if (d.cancel) changes = { [`friendRequests/${d.cancel}/${uid}`]: null, [`sentRequests/${uid}/${d.cancel}`]: null };
    else if (d.unfriend) {
      if (!confirm(t(`Remove ${d.name} from your friends?`, `Ukloniti ${d.name} iz drugara?`))) return;
      changes = { [`friends/${uid}/${d.unfriend}`]: null, [`friends/${d.unfriend}/${uid}`]: null };
    }
    act(b, main, async () => { await update(ref(db), changes); await load(); });
  });

  onAuthStateChanged(auth, async (u) => {
    if (!u) { setChip(null); location.replace(`${BASE}/login/?next=${encodeURIComponent(location.pathname)}`); return; }
    user = u;
    try {
      me = await read(`profiles/${u.uid}`);
      if (!me) { location.replace(BASE + '/account/'); return; }
      setChip(me.username);
      $('[data-me]', root).textContent = me.username;
      views.loading.hidden = true;
      main.hidden = false;
      await load();
      setInterval(() => { if (!document.hidden) load().catch(() => {}); }, 30000);
    } catch (e) { views.loading.hidden = true; main.hidden = false; say(main, errText(e)); }
  });
}

/* ---------- start ---------- */
if (PAGE === 'login') initLogin();
else if (PAGE === 'signup') initSignup();
else if (PAGE === 'reset') initReset();
else if (PAGE === 'account') initAccount();
else if (PAGE === 'friends') initFriends();

// Keep the header button right on these pages too.
if (PAGE !== 'account') {
  auth.authStateReady().then(async () => {
    const u = auth.currentUser;
    if (!u) return setChip(null);
    const s = await get(ref(db, `profiles/${u.uid}/username`)).catch(() => null);
    setChip(s && s.exists() ? s.val() : null);
  });
}
