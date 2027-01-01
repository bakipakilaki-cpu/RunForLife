/* PB Studios accounts on the website (Firebase project pb-studios):
   sign in, sign up, password reset, the account page, and the Google sign-in hand-off for the PB Studios App.
   On localhost it talks to the local Firebase emulators instead (add ?live to use the real project). */
import { initializeApp } from 'https://www.gstatic.com/firebasejs/13.5.1/firebase-app.js';
import {
  getAuth, connectAuthEmulator, onAuthStateChanged, signInWithEmailAndPassword, createUserWithEmailAndPassword,
  GoogleAuthProvider, signInWithPopup, sendEmailVerification, sendPasswordResetEmail, signOut,
  reauthenticateWithCredential, EmailAuthProvider, updatePassword, verifyBeforeUpdateEmail,
  multiFactor, getMultiFactorResolver, TotpMultiFactorGenerator,
} from 'https://www.gstatic.com/firebasejs/13.5.1/firebase-auth.js';
import {
  increment, onValue, query, orderByChild, limitToLast,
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
    'auth/invalid-verification-code': t('That code is not right. Type the newest 6 digits from your app.', 'Kod nije tačan. Upiši najnovijih 6 cifara iz aplikacije.'),
    'auth/missing-code': t('Type the 6 digits from your app.', 'Upiši 6 cifara iz aplikacije.'),
    'auth/code-expired': t('That took too long. Start again.', 'Trajalo je predugo. Počni ponovo.'),
    'auth/invalid-multi-factor-session': t('That took too long. Sign in again.', 'Trajalo je predugo. Prijavi se ponovo.'),
    'auth/operation-not-allowed': t('Two-step sign-in is not turned on for PB Studios yet.', 'Prijava u dva koraka još nije uključena za PB Studios.'),
    'auth/unverified-email': t('Verify your email first.', 'Prvo potvrdi svoj email.'),
    'auth/second-factor-already-in-use': t('Two-step sign-in is already on.', 'Prijava u dva koraka je već uključena.'),
    'auth/user-token-expired': t('Sign in again to continue.', 'Prijavi se ponovo da nastaviš.'),
    'username-taken': t('That username is taken. Try another one.', 'To korisničko ime je zauzeto. Probaj drugo.'),
    'username-bad': t('Username: 3 to 20 letters, numbers or _.', 'Korisničko ime: 3 do 20 slova, brojeva ili _.'),
    'password-short': t('Password must be at least 8 characters.', 'Lozinka mora imati bar 8 znakova.'),
    'password-mismatch': t('The passwords do not match.', 'Lozinke se ne poklapaju.'),
    'user-not-found': t('No player has that username.', 'Nijedan igrač nema to korisničko ime.'),
    self: t('That is your own username.', 'To je tvoje korisničko ime.'),
    'order-not-pending': t('This one was already handled. The list is refreshed.', 'Ovo je već rešeno. Lista je osvežena.'),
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

/* ---------- two-step sign-in (authenticator app) ---------- */
const needsCode = (e) => e && e.code === 'auth/multi-factor-auth-required';
const sixDigits = (v) => { const c = String(v || '').replace(/\D/g, ''); if (c.length !== 6) throw fail('auth/missing-code'); return c; };
function finishWithCode(e, code) {
  const resolver = getMultiFactorResolver(auth, e);
  const hint = resolver.hints.find((h) => h.factorId === TotpMultiFactorGenerator.FACTOR_ID) || resolver.hints[0];
  return resolver.resolveSignIn(TotpMultiFactorGenerator.assertionForSignIn(hint.uid, sixDigits(code)));
}
// Confirms the password again before a change; asks for the code when two-step sign-in is on.
async function confirmPassword(user, password) {
  try { await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, password)); }
  catch (e) {
    if (!needsCode(e)) throw e;
    await finishWithCode(e, prompt(t('Type the 6 digits from your authenticator app:', 'Upiši 6 cifara iz aplikacije za kodove:')));
  }
}

/* ---------- header button (site.js reads this on every page) ---------- */
// "owned" is the games in the library, so a game's own page does not offer to sell them again.
function setChip(name, owned) {
  let old = null;
  try { old = JSON.parse(localStorage.getItem('pb.account') || 'null'); } catch (e) { /* ignore */ }
  if (name) localStorage.setItem('pb.account', JSON.stringify({ name, owned: owned || (old && old.name === name && old.owned) || [] }));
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

  // Second step: the first one was right, now the 6 digits from the authenticator app.
  const cform = $('[data-form="code"]', root);
  const cbtn = $('button[type="submit"]', cform);
  let waiting = null;
  const askCode = (e) => {
    waiting = e;
    $$('[data-google], [data-web-only], [data-app-only]', root).forEach((el) => (el.hidden = true));
    cform.hidden = false;
    cform.code.focus();
  };
  cform.addEventListener('submit', (ev) => {
    ev.preventDefault();
    act(cbtn, card, async () => {
      busy = true;
      try {
        const res = await finishWithCode(waiting, cform.code.value);
        location.href = (await hasProfile(res.user)) ? nextUrl() : BASE + '/account/';
      } catch (e) { cform.code.select(); throw e; }
    });
  });
  $('[data-code-back]', cform).addEventListener('click', () => location.reload());

  const gbtn = $('[data-google]', root);
  gbtn.addEventListener('click', () => act(gbtn, card, async () => {
    busy = true;
    let res = null;
    let cred = null;
    try { res = await google(); cred = GoogleAuthProvider.credentialFromResult(res); }
    catch (e) {
      if (!needsCode(e)) throw e;
      if (!appMode) { askCode(e); return; }
      cred = GoogleAuthProvider.credentialFromError(e); // the app asks for the code itself
    }
    if (appMode) {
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
      try { await signInWithEmailAndPassword(auth, form.email.value.trim(), form.password.value); }
      catch (e) { if (needsCode(e)) { askCode(e); return; } throw e; }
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
    try { await google(); }
    catch (e) { if (needsCode(e)) { location.href = BASE + '/login/'; return; } throw e; }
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
const PACKS = {
  500: 'https://ko-fi.com/s/d263972bb8',
  1000: 'https://ko-fi.com/s/d74f9aea37',
  2000: 'https://ko-fi.com/s/bd93100316',
};
// The "choose your amount" product. Empty hides the button. Its code is also CUSTOM in accounts/kofi-script/Code.gs.
const CUSTOM = 'https://ko-fi.com/s/bf57c9c492';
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
  let watching = '';

  // Shows credits the moment a Ko-fi payment arrives. Ko-fi sends buyers back to /account/?paid=1. That link itself
  // gives nothing: the credits come from Ko-fi's own message to the payment script (accounts/kofi-script).
  function watchCredits(uid) {
    if (watching === uid) return;
    watching = uid;
    const box = $('[data-paid-box]', root);
    const text = $('[data-paid-text]', root);
    const back = params.get('paid') === '1';
    const KEY = 'pbs-seen-payments';
    const seen = () => { try { return JSON.parse(localStorage.getItem(KEY)) || []; } catch { return []; } };
    let done = false;
    if (back) {
      box.hidden = false;
      text.textContent = t('Thank you! Adding your credits…', 'Hvala! Dodajemo tvoje kredite…');
      history.replaceState(null, '', location.pathname);
      setTimeout(() => {
        if (done) return;
        box.classList.add('late');
        text.textContent = t(
          `Your credits are not here yet. If you paid with ${user.email}, they will show up on this page by themselves. If you paid with a different email, we match the payment by hand.`,
          `Krediti još nisu stigli. Ako si platio/la sa ${user.email}, pojaviće se na ovoj stranici sami. Ako si platio/la drugim emailom, uplatu povezujemo ručno.`);
      }, 60000);
    }
    const quiet = (e) => console.warn(e);
    onValue(ref(db, `wallets/${uid}/balance`), (x) => {
      $('[data-credits]', root).textContent = money(x.val() || 0);
      if (bgData && !bgBusy) paintBuyGame(bgData.games, bgData.owned, x.val() || 0); // enough credits arrived: the Buy button appears
    }, quiet);
    onValue(query(ref(db, `orders/${uid}`), orderByChild('createdAt'), limitToLast(20)), (x) => {
      const old = seen();
      const fresh = Object.entries(x.val() || {}).filter(([id, o]) => o.status === 'paid' && o.pack && Date.now() - o.paidAt < 30 * 60 * 1000 && !old.includes(id));
      if (!fresh.length) return;
      done = true;
      try { localStorage.setItem(KEY, JSON.stringify([...old, ...fresh.map(([id]) => id)].slice(-50))); } catch { /* private mode */ }
      const sum = fresh.reduce((n, [, o]) => n + o.pack, 0);
      box.hidden = false;
      box.classList.remove('late');
      box.classList.add('ok');
      text.textContent = t(`${money(sum)} of credits added. Enjoy!`, `Dodato ${money(sum)} kredita. Uživaj!`);
    }, quiet);
  }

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
    const [p, av, wallet, lib, cat, badge] = await Promise.all(
      [`profiles/${uid}`, `avatars/${uid}`, `wallets/${uid}`, `library/${uid}`, 'catalog', `verified/${uid}`].map((x) => get(ref(db, x))),
    );
    if (!p.exists()) {
      setChip(null);
      const suggestion = (user.displayName || user.email || '').split('@')[0].replace(/[^A-Za-z0-9_]/g, '').slice(0, 20);
      if (!uform.username.value && suggestion.length >= 3) uform.username.value = suggestion;
      show('username');
      return;
    }
    profile = p.val();
    setChip(profile.username, Object.keys(lib.val() || {}));
    show('main');

    const password = user.providerData.some((x) => x.providerId === 'password');
    $('[data-username]', root).textContent = profile.displayName || profile.username;
    if (badge.exists()) $('[data-username]', root).insertAdjacentHTML('beforeend', CHECK);
    $('[data-email-line]', root).textContent = `@${profile.username} · ${user.email || ''} · ${user.emailVerified ? t('verified', 'potvrđen') : t('not verified', 'nije potvrđen')}`;
    $$('[data-email]', root).forEach((el) => (el.textContent = user.email || ''));
    $('[data-verify]', root).hidden = user.emailVerified || !password;
    amAdmin(user).then((yes) => { const a = $('[data-admin-link]', root); if (a) a.hidden = !yes; });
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
    paintBuyGame(games, Object.fromEntries(owned), wallet.exists() ? wallet.val().balance || 0 : 0);
    watchCredits(uid);

    $('[data-google-note]', root).hidden = password;
    $('[data-pw-email]', root).hidden = !password || !user.emailVerified;
    $('[data-form="password"]', root).hidden = !password || user.emailVerified;
    $('[data-form="email"]', root).hidden = !password;
    paintTwoStep();
  }

  // Buy a paid game with credits: /account/?buy=<game id>. The wallet and the library change in one write;
  // the database rules check the price, the balance and that the game is not owned yet.
  const bg = $('[data-buy-game]', root);
  let bgNow = null; // { id, price, have } as the player sees it
  let bgBusy = false;
  let bgData = null;
  function paintBuyGame(games, owned, have) {
    bgData = { games, owned };
    const id = (params.get('buy') || '').toLowerCase();
    const g = /^[a-z0-9_-]{1,40}$/.test(id) ? games[id] : null;
    bgNow = null;
    bg.hidden = !g || !((g.published && g.priceCents > 0) || owned[id]);
    if (bg.hidden) return;
    const has = !!owned[id];
    const short = g.priceCents - have;
    bgNow = { id, price: g.priceCents, have };
    $('[data-bg-title]', bg).textContent = has ? t(`${g.title} is yours!`, `${g.title} je tvoja igra!`) : t(`Buy ${g.title}`, `Kupi: ${g.title}`);
    $('.buy-lines', bg).hidden = has;
    $('[data-bg-price]', bg).textContent = money(g.priceCents);
    $('[data-bg-have]', bg).textContent = money(have);
    $('[data-bg-rest-name]', bg).textContent = short > 0 ? t('Still needed', 'Još treba') : t('Left after buying', 'Ostaje posle kupovine');
    $('[data-bg-rest]', bg).textContent = money(Math.abs(short));
    $('[data-bg-note]', bg).textContent = has ? t('It is in your library. Install and play it with the PB Studios App.', 'U tvojoj je biblioteci. Instaliraj je i igraj uz PB Studios aplikaciju.')
      : short <= 0 ? t('You play it with the PB Studios App.', 'Igraš je uz PB Studios aplikaciju.')
      : user.emailVerified ? t(`Buy at least ${money(short)} in credits below. This box changes by itself when they arrive.`, `Kupi bar ${money(short)} kredita ispod. Ovo polje se samo promeni kad stignu.`)
      : t('Verify your email first, then you can buy credits.', 'Prvo potvrdi svoj email, pa možeš da kupiš kredite.');
    const yes = $('[data-bg-yes]', bg);
    yes.hidden = has || short > 0;
    yes.textContent = t(`Buy for ${money(g.priceCents)}`, `Kupi za ${money(g.priceCents)}`);
    const inst = $('[data-bg-app]', bg);
    inst.hidden = !has;
    inst.href = `pbstudios://install/${id}`;
    $('[data-bg-close]', bg).textContent = has ? t('Close', 'Zatvori') : t('Cancel', 'Otkaži');
  }
  $('[data-bg-close]', bg).addEventListener('click', () => { params.delete('buy'); bg.hidden = true; bgNow = null; history.replaceState(null, '', location.pathname); });
  $('[data-bg-yes]', bg).addEventListener('click', (e) => {
    if (!bgNow || bgBusy) return;
    bgBusy = true;
    const { id, price, have } = bgNow;
    act(e.currentTarget, main, async () => {
      try {
        await update(ref(db), {
          [`wallets/${user.uid}/balance`]: have - price,
          [`wallets/${user.uid}/lastSpend`]: { gameId: id, at: serverTimestamp() },
          [`library/${user.uid}/${id}`]: { source: 'credits', at: serverTimestamp() },
        });
      } catch (err) {
        if (!denied(err)) throw err;
        await load(); // the price or the balance changed somewhere else: show the new numbers
        say(main, t('The price or your credits have changed. Nothing was paid. Look again and try once more.', 'Cena ili tvoji krediti su se promenili. Ništa nije plaćeno. Pogledaj i probaj ponovo.'));
        return;
      }
      await load();
      say(main, t('Bought. The game is in your library.', 'Kupljeno. Igra je u tvojoj biblioteci.'), 'ok');
    }).finally(() => { bgBusy = false; });
  });

  // Two-step sign-in: scan a QR code with an authenticator app, type its 6 digits, done.
  const tf = { off: $('[data-2fa-off]', root), on: $('[data-2fa-on]', root), form: $('[data-form="2fa"]', root) };
  let secret = null;
  function paintTwoStep() {
    const on = multiFactor(user).enrolledFactors.length > 0;
    tf.on.hidden = !on;
    tf.off.hidden = on || !!secret;
    tf.form.hidden = on || !secret;
    $('[data-2fa-start]', root).disabled = !user.emailVerified;
    $('[data-2fa-verify-first]', root).hidden = user.emailVerified;
  }
  const again = (e) => { if (e.code === 'auth/user-token-expired') location.href = `${BASE}/login/?next=${encodeURIComponent(location.pathname)}`; throw e; };
  const start2 = $('[data-2fa-start]', root);
  start2.addEventListener('click', () => act(start2, main, async () => {
    secret = await TotpMultiFactorGenerator.generateSecret(await multiFactor(user).getSession());
    const { qrSvg } = await import('./qr.js?v=1');
    $('[data-2fa-qr]', root).innerHTML = qrSvg(secret.generateQrCodeUrl(user.email, 'PB Studios'));
    $('[data-2fa-key]', root).textContent = secret.secretKey.replace(/(.{4})/g, '$1 ').trim();
    paintTwoStep();
    tf.form.code.focus();
  }));
  $('[data-2fa-cancel]', root).addEventListener('click', () => { secret = null; tf.form.reset(); $('[data-2fa-qr]', root).replaceChildren(); $('[data-2fa-key]', root).textContent = ''; paintTwoStep(); });
  const tfbtn = $('button[type="submit"]', tf.form);
  tf.form.addEventListener('submit', (e) => {
    e.preventDefault();
    act(tfbtn, main, async () => {
      const code = sixDigits(tf.form.code.value);
      await multiFactor(user).enroll(TotpMultiFactorGenerator.assertionForEnrollment(secret, code), t('Authenticator app', 'Aplikacija za kodove'));
      $('[data-2fa-cancel]', root).click();
      say(main, t('Two-step sign-in is on. From now on we ask for a code when you sign in.', 'Prijava u dva koraka je uključena. Od sada pri prijavi tražimo i kod.'), 'ok');
    });
  });
  const stop2 = $('[data-2fa-stop]', root);
  stop2.addEventListener('click', () => {
    if (!confirm(t('Turn off two-step sign-in? Your account will be protected only by your password or Google.', 'Isključiti prijavu u dva koraka? Nalog će štititi samo lozinka ili Google.'))) return;
    act(stop2, main, async () => {
      try { await multiFactor(user).unenroll(multiFactor(user).enrolledFactors[0]); } catch (e) { again(e); }
      paintTwoStep();
      say(main, t('Two-step sign-in is off.', 'Prijava u dva koraka je isključena.'), 'ok');
    });
  });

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
      await confirmPassword(user, pw.old.value);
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
      await confirmPassword(user, em.old.value);
      await verifyBeforeUpdateEmail(user, to, back('/account/'));
      em.reset();
      say(main, t(`We sent a confirmation link to ${to}. Your email changes when you open it.`, `Poslali smo link za potvrdu na ${to}. Email se menja kada ga otvoriš.`), 'ok');
    });
  });

  // €50, €100 and any other amount go through the "choose your amount" product: the buyer types the amount there.
  $$('[data-own-amount]', root).forEach((own) => {
    own.hidden = !CUSTOM;
    if (CUSTOM) own.href = CUSTOM;
    own.addEventListener('click', () => {
      const n = own.dataset.ownAmount;
      say(main, n ? t(`Ko-fi opened in a new tab. Type ${n} as the amount there; ${n} credits then appear here by themselves.`, `Ko-fi je otvoren u novoj kartici. Tamo upiši iznos ${n}; ${n} kredita se zatim sami pojave ovde.`)
        : t('Ko-fi opened in a new tab. Type any amount there; you get the same amount in credits.', 'Ko-fi je otvoren u novoj kartici. Tamo upiši bilo koji iznos; dobijaš isto toliko kredita.'), 'ok');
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
      say(main, t('Ko-fi opened in a new tab. Finish paying there; your credits then appear here by themselves.', 'Ko-fi je otvoren u novoj kartici. Završi plaćanje tamo; krediti se zatim sami pojave ovde.'), 'ok');
    });
  }));

  onAuthStateChanged(auth, (u) => {
    if (!u) {
      setChip(null);
      location.replace(`${BASE}/login/?next=${encodeURIComponent(location.pathname + (params.get('paid') === '1' ? '?paid=1' : /^[a-z0-9_-]{1,40}$/.test(params.get('buy') || '') ? `?buy=${params.get('buy')}` : ''))}`);
      return;
    }
    user = u;
    load().catch((e) => { console.warn(e); show('main'); say(main, errText(e)); });
  });
}

/* ---------- friends ---------- */
const escHtml = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const CHECK = `<svg class="vcheck" viewBox="0 0 24 24" role="img" aria-label="${t('Verified', 'Verifikovan')}"><title>${t('Verified by PB Studios', 'Verifikovao PB Studios')}</title><path fill="currentColor" d="m12 1.6 2.7 2 3.3-.1 1 3.2 2.7 1.9-1.1 3.1 1.1 3.2-2.7 1.9-1 3.2-3.3-.1-2.7 2-2.7-2-3.3.1-1-3.2-2.7-1.9 1.1-3.2-1.1-3.1L5 6.7l1-3.2 3.3.1z"/><path fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="m8 12 2.8 2.8L16.2 9.4"/></svg>`;
function initFriends() {
  const views = Object.fromEntries($$('[data-view]', root).map((v) => [v.dataset.view, v]));
  const main = views.main;
  const form = $('[data-form="friend"]', root);
  const fbtn = $('button[type="submit"]', form);
  let user = null;
  let me = null;
  const GAMES = { 'run-for-life': 'Run For Life I', 'drivers-of-race': 'Drivers of Race' };

  const read = async (p) => { try { const s = await get(ref(db, p)); return s.exists() ? s.val() : null; } catch { return null; } };
  async function person(id, extra = {}) {
    const [p, a, st, v] = await Promise.all([read(`profiles/${id}`), read(`avatars/${id}`), extra.status ? read(`status/${id}`) : null, read(`verified/${id}`)]);
    const fresh = st && st.state !== 'offline' && Date.now() - (st.lastChanged || 0) < 11 * 60 * 1000;
    return { uid: id, verified: !!v, username: (p && p.username) || extra.username || '?', displayName: (p && p.displayName) || '',
      avatar: typeof a === 'string' && a.startsWith('data:image/') ? a : '', state: fresh ? st.state : 'offline', game: (fresh && st.game) || '' };
  }
  const statusText = (p) => (p.state === 'in-game' ? t(`Playing ${GAMES[p.game] || p.game}`, `Igra ${GAMES[p.game] || p.game}`)
    : p.state === 'offline' ? t('Offline', 'Van mreže') : t('Online', 'Na mreži'));
  function row(p, sub, buttons) {
    const letter = escHtml((p.displayName || p.username).charAt(0).toUpperCase());
    return `<li class="friend"><span class="avatar">${p.avatar ? `<img src="${escHtml(p.avatar)}" alt="">` : letter}</span>
      <div class="friend-info"><b>${escHtml(p.displayName || p.username)}${p.verified ? CHECK : ''}</b><span>@${escHtml(p.username)} · ${sub}</span></div><div class="row">${buttons}</div></li>`;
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

/* ---------- admin ---------- */
// Everything here is enforced by the database rules too: only bakipakilaki@gmail.com (verified) or admins/<uid> can do it.
const ADMIN_EMAIL = 'bakipakilaki@gmail.com';
async function amAdmin(u) {
  if (u.email === ADMIN_EMAIL && u.emailVerified) return true;
  try { return (await get(ref(db, `admins/${u.uid}`))).val() === true; } catch { return false; }
}
function initAdmin() {
  const views = Object.fromEntries($$('[data-view]', root).map((v) => [v.dataset.view, v]));
  const show = (name) => Object.entries(views).forEach(([k, v]) => (v.hidden = k !== name));
  const main = views.main;
  const E = escHtml;
  let D = {};
  let query = '';

  const read = async (p) => { const s = await get(ref(db, p)); return s.exists() ? s.val() : null; };
  const when = (ms) => (ms ? new Date(ms).toLocaleString(SRB ? 'sr-Latn-RS' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short' }) : '—');
  const day = (ms) => (ms ? new Date(ms).toLocaleDateString(SRB ? 'sr-Latn-RS' : 'en-GB', { dateStyle: 'medium' }) : '—');
  const nameOf = (uid) => (D.profiles[uid] && D.profiles[uid].username) || uid.slice(0, 8);
  const gameTitle = (id) => (D.catalog[id] && D.catalog[id].title) || id;
  const online = (uid) => { const s = D.status[uid]; return s && s.state !== 'offline' && Date.now() - (s.lastChanged || 0) < 11 * 60 * 1000 ? s : null; };
  const empty = (cols, text) => `<tr><td class="empty" colspan="${cols}">${E(text)}</td></tr>`;
  const btn = (attrs, label, cls = 'btn-ghost') => `<button class="btn ${cls} btn-sm" type="button" ${attrs}>${E(label)}</button>`;

  // Downloads: our own counter (realDownloads, first downloads only), and next to it every file GitHub sent out.
  async function loadDownloads() {
    const table = $('[data-dl-table]', root);
    const items = JSON.parse(table.dataset.items);
    const me = auth.currentUser ? auth.currentUser.uid : '';
    const [real, library, catalog] = await Promise.all(['realDownloads', 'library', 'catalog'].map((p) => read(p).catch(() => null)));
    const files = {};
    try {
      for (const repo of new Set(items.map((x) => x[1]))) {
        files[repo] = [];
        for (let page = 1, got = 100; got === 100; page++) {
          const r = await fetch(`https://api.github.com/repos/${repo}/releases?per_page=100&page=${page}`, { cache: 'no-cache' });
          if (!r.ok) throw new Error('HTTP ' + r.status);
          const part = await r.json();
          got = part.length;
          files[repo].push(...part);
        }
      }
    } catch (e) { console.warn('[downloads]', e); items.forEach((x) => { files[x[1]] = null; }); }
    const rows = items.map(([title, repo, prefix, id]) => {
      const c = (real || {})[id] || {};
      const os = ['windows', 'macos', 'linux'].map((k) => c[k] || 0);
      const paid = ((catalog || {})[id] || {}).priceCents > 0;
      return {
        title, os, sum: os[0] + os[1] + os[2],
        owners: paid && library ? Object.entries(library).filter(([uid, l]) => uid !== me && l && l[id]).length : null,
        all: files[repo] && files[repo].filter((r) => !r.draft && r.tag_name.startsWith(prefix) && /^\d+\.\d+\.\d+$/.test(r.tag_name.slice(prefix.length)))
          .reduce((n, r) => n + r.assets.reduce((m, x) => m + x.download_count, 0), 0),
      };
    }).sort((a, b) => b.sum - a.sum || (b.all || 0) - (a.all || 0));
    table.innerHTML = `<thead><tr>${[t('Game', 'Igra'), t('Real downloads', 'Prava preuzimanja'), 'Windows', 'macOS', 'Linux', t('Players who own it', 'Igrači koji je imaju'), t('All files', 'Svi fajlovi')].map((h) => `<th>${E(h)}</th>`).join('')}</tr></thead><tbody>${
      rows.map((n) => `<tr><td class="who"><b>${E(n.title)}</b></td><td><b>${n.sum}</b></td>${n.os.map((x) => `<td>${x}</td>`).join('')}<td>${n.owners ?? '—'}</td><td class="sub">${n.all ?? '—'}</td></tr>`).join('')}</tbody>`;
  }

  async function load() {
    loadDownloads();
    const keys = ['profiles', 'wallets', 'library', 'status', 'orders', 'giftCodes', 'catalog', 'bans', 'downloads', 'payments', 'verified', 'shop', 'config'];
    const vals = await Promise.all(keys.map(read));
    D = Object.fromEntries(keys.map((k, i) => [k, vals[i] || {}]));
    render();
  }

  function render() {
    const uids = Object.keys(D.profiles);
    const orders = Object.entries(D.orders).flatMap(([uid, list]) => Object.entries(list || {}).map(([id, o]) => ({ uid, id, ...o })))
      .sort((a, b) => (b.status === 'pending') - (a.status === 'pending') || (b.createdAt || 0) - (a.createdAt || 0));
    const pending = orders.filter((o) => o.status === 'pending').length;
    const credits = Object.values(D.wallets).reduce((n, w) => n + ((w && w.balance) || 0), 0);
    const codes = Object.entries(D.giftCodes);
    const live = codes.filter(([, c]) => c.active !== false && c.uses < c.maxUses).length;
    $('[data-stats]', root).innerHTML = [
      [uids.length, t('accounts', 'naloga')], [uids.filter(online).length, t('online now', 'na mreži sada')],
      [pending, t('orders waiting', 'porudžbina čeka')], [money(credits), t('credits held', 'kredita kod igrača')], [live, t('gift codes left', 'poklon kodova')],
    ].map(([n, l]) => `<div class="stat"><b>${E(n)}</b><span>${E(l)}</span></div>`).join('');

    // Accounts
    const q = query.trim().toLowerCase();
    const list = uids.filter((u) => !q || nameOf(u).toLowerCase().includes(q) || (D.profiles[u].displayName || '').toLowerCase().includes(q))
      .sort((a, b) => (D.profiles[b].createdAt || 0) - (D.profiles[a].createdAt || 0));
    // Free games belong to everyone already, so only paid games can be given away.
    const gameOpts = (uid) => Object.keys(D.catalog).filter((g) => D.catalog[g].priceCents > 0 && !(D.library[uid] || {})[g]).map((g) => `<option value="${E(g)}">${E(gameTitle(g))}</option>`).join('');
    $('[data-accounts]', root).innerHTML = `<thead><tr><th>${E(t('Player', 'Igrač'))}</th><th>${E(t('Joined', 'Od'))}</th><th>${E(t('Status', 'Status'))}</th><th>${E(t('Credits', 'Krediti'))}</th><th>${E(t('Games', 'Igre'))}</th><th></th></tr></thead><tbody>${
      list.length ? list.map((uid) => {
        const p = D.profiles[uid];
        const ban = D.bans[uid];
        const st = online(uid);
        const owned = Object.keys(D.library[uid] || {});
        const opts = gameOpts(uid);
        return `<tr>
          <td class="who"><b>${E(p.displayName || p.username)}${D.verified[uid] ? CHECK : ''}</b><span>@${E(p.username)} · ${E(uid.slice(0, 8))}</span></td>
          <td>${E(day(p.createdAt))}</td>
          <td>${ban ? `<span class="tag bad">${E(t('Banned', 'Banovan'))}</span>` : st ? `<span class="tag ok">${E(st.state === 'in-game' ? t('Playing', 'Igra') + ' ' + gameTitle(st.game) : t('Online', 'Na mreži'))}</span>` : `<span class="tag">${E(t('Offline', 'Van mreže'))}</span>`}</td>
          <td>${E(money((D.wallets[uid] || {}).balance))}</td>
          <td class="sub">${owned.length ? owned.map((g) => E(gameTitle(g))).join(', ') : '—'}</td>
          <td><div class="acts">
            ${btn(`data-credits="${E(uid)}"`, t('Credits…', 'Krediti…'))}
            ${opts ? `<select data-give-select="${E(uid)}" aria-label="${E(t('Game to give', 'Igra za poklon'))}">${opts}</select>${btn(`data-give="${E(uid)}"`, t('Give game', 'Daj igru'))}` : ''}
            ${D.verified[uid] ? btn(`data-unverify="${E(uid)}"`, t('Remove check', 'Skini kvačicu')) : btn(`data-give-check="${E(uid)}"`, t('Verify', 'Verifikuj'))}
            ${ban ? btn(`data-unban="${E(uid)}"`, t('Unban', 'Skini ban')) : btn(`data-ban="${E(uid)}"`, t('Ban', 'Banuj'))}
          </div></td></tr>`;
      }).join('') : empty(6, t('No accounts found.', 'Nema naloga.'))}</tbody>`;

    // Orders
    const tagFor = (s) => ({ pending: 'warn', paid: 'ok', cancelled: '', failed: 'bad', refunded: 'bad' }[s] || '');
    const statusText = (s) => ({ pending: t('Waiting', 'Čeka'), paid: t('Paid', 'Plaćeno'), cancelled: t('Cancelled', 'Otkazano'), failed: t('Failed', 'Neuspelo'), refunded: t('Refunded', 'Vraćeno') }[s] || s);
    $('[data-orders]', root).innerHTML = `<thead><tr><th>${E(t('Date', 'Datum'))}</th><th>${E(t('Player', 'Igrač'))}</th><th>${E(t('Email', 'Email'))}</th><th>${E(t('Item', 'Stavka'))}</th><th>${E(t('Price', 'Cena'))}</th><th>${E(t('Status', 'Status'))}</th><th></th></tr></thead><tbody>${
      orders.length ? orders.map((o) => `<tr>
        <td>${E(when(o.createdAt))}</td>
        <td class="who"><b>${E(nameOf(o.uid))}</b></td>
        <td class="sub">${E(o.email || '—')}</td>
        <td>${E(o.pack ? t(`${o.pack / 100} credits`, `${o.pack / 100} kredita`) : gameTitle(o.gameId))}</td>
        <td>${E(money(o.priceCents))}</td>
        <td><span class="tag ${tagFor(o.status)}">${E(statusText(o.status))}</span>${o.paidAt ? `<div class="sub">${E(when(o.paidAt))}</div>` : ''}</td>
        <td><div class="acts">${o.status === 'pending' ? btn(`data-paid="${E(o.uid)}/${E(o.id)}"`, t('Mark paid', 'Plaćeno'), 'btn-primary') + btn(`data-cancel-order="${E(o.uid)}/${E(o.id)}"`, t('Cancel', 'Otkaži')) : ''}</div></td></tr>`).join('')
      : empty(7, t('No orders yet.', 'Još nema porudžbina.'))}</tbody>`;

    // Ko-fi payments whose email is not a verified account
    const lost = Object.entries(D.payments).filter(([, x]) => x.status === 'unmatched').sort((a, b) => b[1].at - a[1].at);
    $('[data-unmatched]', root).hidden = !lost.length;
    $('[data-payments]', root).innerHTML = `<tbody>${lost.map(([tx, x]) => `<tr><td>${E(when(x.at))}</td><td>${E(x.email || '—')}</td><td>${E(money(x.cents))}</td><td class="sub">${E(tx)}</td><td><div class="acts">${btn(`data-assign="${E(tx)}"`, t('Give to player…', 'Daj igraču…'), 'btn-primary')}</div></td></tr>`).join('')}</tbody>`;

    // Gift codes
    const paid = Object.keys(D.catalog).filter((g) => D.catalog[g].priceCents > 0);
    $('[data-all-free]', root).hidden = paid.length > 0;
    $('[data-codes-free]', root).hidden = paid.length > 0;
    $('[data-form="codes"]', root).hidden = !paid.length;
    $('[data-game-select]', root).innerHTML = paid.map((g) => `<option value="${E(g)}">${E(gameTitle(g))}</option>`).join('');
    codes.sort((a, b) => (b[1].createdAt || 0) - (a[1].createdAt || 0));
    $('[data-codes]', root).innerHTML = `<thead><tr><th>${E(t('Code', 'Kod'))}</th><th>${E(t('Game', 'Igra'))}</th><th>${E(t('Used', 'Iskorišćeno'))}</th><th>${E(t('Note', 'Napomena'))}</th><th>${E(t('Made', 'Napravljen'))}</th><th></th></tr></thead><tbody>${
      codes.length ? codes.map(([code, c]) => `<tr>
        <td><code>${E(code)}</code> ${c.active === false ? `<span class="tag">${E(t('Off', 'Isključen'))}</span>` : c.uses >= c.maxUses ? `<span class="tag">${E(t('Used up', 'Potrošen'))}</span>` : `<span class="tag ok">${E(t('Active', 'Aktivan'))}</span>`}</td>
        <td>${E(gameTitle(c.gameId))}</td>
        <td>${E(c.uses)} / ${E(c.maxUses)}</td>
        <td class="sub">${E(c.note || c.event || '—')}</td>
        <td>${E(day(c.createdAt))}</td>
        <td><div class="acts">${c.active === false ? btn(`data-code-on="${E(code)}"`, t('Turn on', 'Uključi')) : btn(`data-code-off="${E(code)}"`, t('Turn off', 'Isključi'))}${c.uses === 0 ? btn(`data-code-del="${E(code)}"`, t('Delete', 'Obriši')) : ''}</div></td></tr>`).join('')
      : empty(6, t('No gift codes yet.', 'Još nema poklon kodova.'))}</tbody>`;

    // Games
    const games = Object.entries(D.catalog);
    $('[data-games]', root).innerHTML = `<thead><tr><th>${E(t('Game', 'Igra'))}</th><th>${E(t('Title', 'Naziv'))}</th><th>${E(t('Price (€)', 'Cena (€)'))}</th><th>${E(t('In store', 'U prodavnici'))}</th><th>${E(t('Hidden download link', 'Skriveni link za preuzimanje'))}</th><th>${E(t('Owners', 'Vlasnici'))}</th><th></th></tr></thead><tbody>${
      games.length ? games.map(([id, g]) => `<tr data-game-row="${E(id)}">
        <td><code>${E(id)}</code></td>
        <td><input type="text" name="title" maxlength="100" value="${E(g.title)}"></td>
        <td><input type="number" name="price" min="0" step="0.01" value="${E(((g.priceCents || 0) / 100).toFixed(2))}"></td>
        <td><input type="checkbox" name="published" ${g.published ? 'checked' : ''} aria-label="${E(t('In store', 'U prodavnici'))}"></td>
        <td><input type="url" name="url" placeholder="https://…" value="${E((D.downloads[id] || {}).url || '')}"></td>
        <td>${E(uids.filter((u) => (D.library[u] || {})[id]).length)}</td>
        <td><div class="acts">${btn(`data-save-game="${E(id)}"`, t('Save', 'Sačuvaj'), 'btn-primary')}</div></td></tr>`).join('')
      : empty(7, t('No games yet.', 'Još nema igara.'))}</tbody>`;

    // Things sold for credits inside the games, and the online pass
    const items = Object.entries(D.shop).flatMap(([g, list]) => Object.entries(list || {}).map(([id, i]) => ({ g, id, ...i })))
      .sort((a, b) => a.g.localeCompare(b.g) || b.priceCents - a.priceCents);
    $('[data-shop]', root).innerHTML = `<thead><tr><th>${E(t('Item', 'Stvar'))}</th><th>${E(t('Game', 'Igra'))}</th><th>${E(t('Kind', 'Vrsta'))}</th><th>${E(t('Price (€)', 'Cena (€)'))}</th><th>${E(t('For sale', 'U prodaji'))}</th><th></th></tr></thead><tbody>${
      items.length ? items.map((i) => `<tr data-shop-row="${E(i.g)}/${E(i.id)}">
        <td><b>${E(i.title)}</b></td><td>${E(gameTitle(i.g))}</td>
        <td class="sub">${E(i.kind === 'once' ? t('Look, bought once', 'Izgled, kupuje se jednom') : t('Coins, any number of times', 'Novčići, koliko god puta'))}</td>
        <td><input type="number" name="price" min="0.01" step="0.01" value="${E((i.priceCents / 100).toFixed(2))}" aria-label="${E(t('Price (€)', 'Cena (€)'))}"></td>
        <td><input type="checkbox" name="published" ${i.published ? 'checked' : ''} aria-label="${E(t('For sale', 'U prodaji'))}"></td>
        <td><div class="acts">${btn(`data-save-item="${E(i.g)}/${E(i.id)}"`, t('Save', 'Sačuvaj'), 'btn-primary')}</div></td></tr>`).join('')
      : empty(6, t('Nothing is for sale yet.', 'Još ništa nije u prodaji.'))}</tbody>`;
    const pass = D.config.onlinePass || { priceCents: 1000, published: false };
    const pf = $('[data-form="pass"]', root);
    if (!pf.contains(document.activeElement)) { pf.price.value = (pass.priceCents / 100).toFixed(2); pf.published.checked = !!pass.published; }
  }

  /* ---------- actions ---------- */
  const run = (b, fn, okText) => act(b, main, async () => { await fn(); await load(); if (okText) say(main, okText, 'ok'); });

  const ALPHA = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const newCode = () => {
    const r = crypto.getRandomValues(new Uint8Array(12));
    const c = Array.from(r, (x) => ALPHA[x % ALPHA.length]).join('');
    return `PB-${c.slice(0, 4)}-${c.slice(4, 8)}-${c.slice(8, 12)}`;
  };

  root.addEventListener('click', (e) => {
    const tabBtn = e.target.closest('[data-tab]');
    if (tabBtn) {
      $$('[data-tab]', root).forEach((x) => { x.classList.toggle('on', x === tabBtn); x.setAttribute('aria-selected', x === tabBtn); });
      $$('[data-panel]', root).forEach((p) => (p.hidden = p.dataset.panel !== tabBtn.dataset.tab));
      return;
    }
    const b = e.target.closest('button');
    if (!b) return;
    const d = b.dataset;
    if (d.refresh !== undefined) run(b, async () => {});
    else if (d.credits) {
      const now = ((D.wallets[d.credits] || {}).balance || 0) / 100;
      const v = prompt(t(`New credit balance for ${nameOf(d.credits)} in € (now ${now.toFixed(2)}):`, `Novo stanje kredita za ${nameOf(d.credits)} u € (sada ${now.toFixed(2)}):`), now.toFixed(2));
      if (v === null) return;
      const cents = Math.round(parseFloat(String(v).replace(',', '.')) * 100);
      if (!Number.isFinite(cents) || cents < 0) { say(main, t('Enter an amount like 5 or 2.50.', 'Unesi iznos, npr. 5 ili 2,50.')); return; }
      run(b, () => update(ref(db), { [`wallets/${d.credits}/balance`]: cents }), t('Credits saved.', 'Krediti sačuvani.'));
    } else if (d.give) {
      const game = $(`[data-give-select="${d.give}"]`, root).value;
      if (!game || !confirm(t(`Give ${gameTitle(game)} to ${nameOf(d.give)}?`, `Dati ${gameTitle(game)} igraču ${nameOf(d.give)}?`))) return;
      run(b, () => set(ref(db, `library/${d.give}/${game}`), { source: 'admin', at: serverTimestamp() }), t('Game given.', 'Igra je data.'));
    } else if (d.giveCheck) {
      if (!confirm(t(`Give ${nameOf(d.giveCheck)} the blue check? Everyone will see it next to their name.`, `Dati igraču ${nameOf(d.giveCheck)} plavu kvačicu? Svi će je videti pored imena.`))) return;
      run(b, () => set(ref(db, `verified/${d.giveCheck}`), { at: serverTimestamp() }), t('Player verified.', 'Igrač je verifikovan.'));
    } else if (d.unverify) {
      if (!confirm(t(`Remove the blue check from ${nameOf(d.unverify)}?`, `Skinuti plavu kvačicu igraču ${nameOf(d.unverify)}?`))) return;
      run(b, () => set(ref(db, `verified/${d.unverify}`), null), t('Check removed.', 'Kvačica je skinuta.'));
    } else if (d.saveItem) {
      const row = $(`[data-shop-row="${d.saveItem}"]`, root);
      const cents = Math.round(parseFloat(String(row.querySelector('[name=price]').value).replace(',', '.')) * 100);
      if (!Number.isFinite(cents) || cents < 1) { say(main, t('Enter a price like 1 or 0.50.', 'Unesi cenu, npr. 1 ili 0,50.')); return; }
      run(b, () => update(ref(db), { [`shop/${d.saveItem}/priceCents`]: cents, [`shop/${d.saveItem}/published`]: row.querySelector('[name=published]').checked }), t('Saved.', 'Sačuvano.'));
    } else if (d.ban) {
      const reason = prompt(t(`Ban ${nameOf(d.ban)}? They can no longer use their account. Reason (optional):`, `Banovati ${nameOf(d.ban)}? Više neće moći da koristi nalog. Razlog (nije obavezno):`), '');
      if (reason === null) return;
      run(b, () => set(ref(db, `bans/${d.ban}`), { at: serverTimestamp(), ...(reason.trim() ? { reason: reason.trim().slice(0, 200) } : {}) }), t('Account banned.', 'Nalog je banovan.'));
    } else if (d.unban) {
      run(b, () => set(ref(db, `bans/${d.unban}`), null), t('Ban removed.', 'Ban je skinut.'));
    } else if (d.paid) {
      const [uid, id] = d.paid.split('/');
      const o = D.orders[uid][id];
      const what = o.pack ? t(`${money(o.pack)} of credits`, `${money(o.pack)} kredita`) : gameTitle(o.gameId);
      if (!confirm(t(`Mark ${money(o.priceCents)} from ${nameOf(uid)} as paid on Ko-fi and give them ${what}?`, `Označiti ${money(o.priceCents)} od ${nameOf(uid)} kao plaćeno na Ko-fi i dati ${what}?`))) return;
      run(b, async () => {
        // Ko-fi may have paid it automatically since this page loaded.
        const now = await read(`orders/${uid}/${id}/status`);
        if (now !== 'pending') { await load(); throw fail('order-not-pending'); }
        const changes = { [`orders/${uid}/${id}/status`]: 'paid', [`orders/${uid}/${id}/paidAt`]: serverTimestamp(), [`orders/${uid}/${id}/method`]: 'kofi' };
        if (o.pack) {
          changes[`wallets/${uid}/balance`] = increment(o.pack);
          changes[`wallets/${uid}/paidCents`] = increment(o.pack);
        } else {
          changes[`library/${uid}/${o.gameId}`] = { source: 'purchase', at: serverTimestamp(), orderId: id };
        }
        await update(ref(db), changes);
      }, t('Marked paid.', 'Označeno kao plaćeno.'));
    } else if (d.assign) {
      const pay = D.payments[d.assign];
      const name = prompt(t(`Username of the player who paid ${money(pay.cents)} (${pay.email}):`, `Korisničko ime igrača koji je platio ${money(pay.cents)} (${pay.email}):`), '');
      if (!name || !name.trim()) return;
      const uid = Object.keys(D.profiles).find((u) => nameOf(u).toLowerCase() === name.trim().toLowerCase());
      if (!uid) { say(main, t('No player with that username.', 'Nema igrača sa tim korisničkim imenom.')); return; }
      if (!confirm(t(`Give ${money(pay.cents)} of credits to ${nameOf(uid)}?`, `Dati ${money(pay.cents)} kredita igraču ${nameOf(uid)}?`))) return;
      run(b, async () => {
        if ((await read(`payments/${d.assign}/status`)) !== 'unmatched') { await load(); throw fail('order-not-pending'); }
        await update(ref(db), {
          [`payments/${d.assign}/status`]: 'credited', [`payments/${d.assign}/uid`]: uid,
          [`wallets/${uid}/balance`]: increment(pay.cents), [`wallets/${uid}/paidCents`]: increment(pay.cents),
        });
      }, t('Credits given.', 'Krediti su dati.'));
    } else if (d.cancelOrder) {
      const [uid, id] = d.cancelOrder.split('/');
      if (!confirm(t('Cancel this order?', 'Otkazati ovu porudžbinu?'))) return;
      run(b, () => update(ref(db), { [`orders/${uid}/${id}/status`]: 'cancelled' }));
    } else if (d.codeOff || d.codeOn) {
      const code = d.codeOff || d.codeOn;
      run(b, () => update(ref(db), { [`giftCodes/${code}/active`]: !!d.codeOn }));
    } else if (d.codeDel) {
      if (!confirm(t(`Delete code ${d.codeDel}?`, `Obrisati kod ${d.codeDel}?`))) return;
      run(b, () => set(ref(db, `giftCodes/${d.codeDel}`), null));
    } else if (d.saveGame) {
      const row = $(`[data-game-row="${d.saveGame}"]`, root);
      const title = row.querySelector('[name=title]').value.trim();
      const cents = Math.round(parseFloat(row.querySelector('[name=price]').value || '0') * 100);
      const url = row.querySelector('[name=url]').value.trim();
      if (!title || !Number.isFinite(cents) || cents < 0) { say(main, t('Fill in a title and a price.', 'Upiši naziv i cenu.')); return; }
      if (url && !/^https:\/\//.test(url)) { say(main, t('The download link must start with https://', 'Link za preuzimanje mora počinjati sa https://')); return; }
      run(b, () => update(ref(db), {
        [`catalog/${d.saveGame}/title`]: title, [`catalog/${d.saveGame}/priceCents`]: cents, [`catalog/${d.saveGame}/currency`]: 'EUR',
        [`catalog/${d.saveGame}/published`]: row.querySelector('[name=published]').checked, [`downloads/${d.saveGame}`]: url ? { url } : null,
      }), t('Game saved.', 'Igra sačuvana.'));
    }
  });

  $('[data-search]', root).addEventListener('input', (e) => { query = e.target.value; render(); });

  const codeForm = $('[data-form="codes"]', root);
  codeForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const game = codeForm.game.value;
    const count = Math.min(50, Math.max(1, parseInt(codeForm.count.value, 10) || 1));
    const uses = Math.min(1000, Math.max(1, parseInt(codeForm.uses.value, 10) || 1));
    const note = codeForm.note.value.trim().slice(0, 100);
    if (!game) return;
    run($('button[type=submit]', codeForm), async () => {
      const made = Array.from({ length: count }, newCode);
      const changes = {};
      for (const c of made) changes[`giftCodes/${c}`] = { gameId: game, maxUses: uses, uses: 0, active: true, createdAt: serverTimestamp(), ...(note ? { note } : {}) };
      await update(ref(db), changes);
      $('[data-new-codes]', root).hidden = false;
      $('[data-new-codes-text]', root).value = made.join('\n');
      codeForm.note.value = '';
    }, t(`Made ${count} code(s). Copy them from the box below.`, `Napravljeno kodova: ${count}. Kopiraj ih iz polja ispod.`));
  });

  const passForm = $('[data-form="pass"]', root);
  passForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const cents = Math.round(parseFloat(String(passForm.price.value).replace(',', '.')) * 100);
    const on = passForm.published.checked;
    if (!Number.isFinite(cents) || cents < 1) { say(main, t('Enter a price like 10.', 'Unesi cenu, npr. 10.')); return; }
    if (on && !confirm(t(`Start selling the online pass for ${money(cents)} a month? Do this only when an online game is out.`, `Pustiti online propusnicu u prodaju za ${money(cents)} mesečno? Uradi to tek kad izađe online igra.`))) return;
    run($('button[type=submit]', passForm), () => set(ref(db, 'config/onlinePass'), { priceCents: cents, published: on }), t('Saved.', 'Sačuvano.'));
  });

  const gameForm = $('[data-form="game"]', root);
  gameForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const id = gameForm.id.value.trim().toLowerCase();
    const title = gameForm.title.value.trim();
    const cents = Math.round(parseFloat(gameForm.price.value || '0') * 100);
    if (!/^[a-z0-9_-]{1,40}$/.test(id) || !title || !Number.isFinite(cents) || cents < 0) { say(main, t('Game id: small letters, numbers, - or _. Fill in the title and price.', 'Id igre: mala slova, brojevi, - ili _. Upiši naziv i cenu.')); return; }
    if (D.catalog[id]) { say(main, t('A game with that id already exists.', 'Igra sa tim id-om već postoji.')); return; }
    run($('button[type=submit]', gameForm), async () => {
      await set(ref(db, `catalog/${id}`), { title, priceCents: cents, currency: 'EUR', published: false });
      gameForm.reset();
    }, t('Game added. Tick "In store" when it should show.', 'Igra dodata. Štikliraj „U prodavnici" kad treba da se prikaže.'));
  });

  onAuthStateChanged(auth, async (u) => {
    if (!u) { setChip(null); location.replace(`${BASE}/login/?next=${encodeURIComponent(location.pathname)}`); return; }
    await u.reload().catch(() => {});
    if (!(await amAdmin(u))) { show('denied'); return; }
    await u.getIdToken(true).catch(() => {}); // the rules read email_verified from a fresh token
    const p = await get(ref(db, `profiles/${u.uid}/username`)).catch(() => null);
    if (p && p.exists()) setChip(p.val());
    try { localStorage.setItem('pb.nocount', '1'); } catch { /* ignore */ } // the admin's own downloads are not counted
    show('main');
    try { await load(); } catch (e) { say(main, errText(e)); }
  });
}

/* ---------- start ---------- */
if (PAGE === 'login') initLogin();
else if (PAGE === 'signup') initSignup();
else if (PAGE === 'reset') initReset();
else if (PAGE === 'account') initAccount();
else if (PAGE === 'friends') initFriends();
else if (PAGE === 'admin') initAdmin();

// Keep the header button right on these pages too.
if (PAGE !== 'account') {
  auth.authStateReady().then(async () => {
    const u = auth.currentUser;
    if (!u) return setChip(null);
    const s = await get(ref(db, `profiles/${u.uid}/username`)).catch(() => null);
    setChip(s && s.exists() ? s.val() : null);
  });
}
