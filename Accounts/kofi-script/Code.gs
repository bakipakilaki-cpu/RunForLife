// PB Studios: adds credits to a player's account after a Ko-fi payment. Free Google Apps Script web app.
// Ko-fi calls it after every payment (Ko-fi > More > API > Webhook URL). Setup steps: Accounts/README.md.
// The Ko-fi verification token is kept in Project Settings > Script properties > KOFI_TOKEN. Never put it in this file.

var PROJECT = 'pb-studios';
var DB = 'https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app';
var AUTH = 'https://identitytoolkit.googleapis.com/v1/projects/' + PROJECT + '/accounts:lookup';
// The code in https://ko-fi.com/s/<code> and its credits in euro cents. Must match PACKS on the website and in the app.
var PACKS = { d263972bb8: 500, d74f9aea37: 1000, bd93100316: 2000 };
// The "choose your amount" product: gives as many credits as were paid.
var CUSTOM = 'bf57c9c492';
var NOW = { '.sv': 'timestamp' };

function doPost(e) {
  var props = PropertiesService.getScriptProperties();
  var p = null;
  var done = function (text) { remember_(props, p, text); return reply_(text); };
  var lock = LockService.getScriptLock();
  lock.waitLock(25000);
  try {
    retryFailed_(props);
    try { p = JSON.parse(e.parameter.data); } catch (err) { return done('bad request'); }
    var token = String(props.getProperty('KOFI_TOKEN') || '').trim();
    if (!token || !p || p.verification_token !== token) return done('wrong token');
    delete p.verification_token;
    try {
      return done(credit_(p));
    } catch (err) {
      // Keep the payment and try again on the next call (or run retryNow by hand).
      console.error('kofi failed: ' + err);
      var id = txOf_(p);
      if (id) props.setProperty('failed_' + id, JSON.stringify({ type: p.type, kofi_transaction_id: id, email: p.email, amount: p.amount, currency: p.currency, shop_items: p.shop_items }));
      return done('saved for later');
    }
  } finally {
    lock.releaseLock();
  }
}

function doGet() { return reply_('PB Studios payments'); }

// Run this once by hand after pasting the script: Google asks for permission, and it checks that everything is reachable.
function checkSetup() {
  var hasToken = !!PropertiesService.getScriptProperties().getProperty('KOFI_TOKEN');
  db_('get', 'payments/setup-check');
  findUser_('nobody@example.com');
  console.log(hasToken ? 'OK: everything is ready.' : 'Google and the database work. KOFI_TOKEN is missing in Script properties.');
}

// Google hides the logs of outside calls, so the last 10 answers are kept here. No emails and no token.
function remember_(props, p, text) {
  try {
    var list = JSON.parse(props.getProperty('LAST') || '[]');
    var items = p && Array.isArray(p.shop_items) ? p.shop_items.slice(0, 5).map(function (i) { return String(i && i.direct_link_code).slice(0, 20); }) : [];
    list.unshift([new Date().toISOString(), text, String(p && p.type || '').slice(0, 30), txOf_(p || {}).slice(0, 8), items.join(' ')].join(' | '));
    props.setProperty('LAST', JSON.stringify(list.slice(0, 10)));
  } catch (err) { console.error('list: ' + err); }
}

// Run by hand to see the last 10 calls and any payments waiting for another try.
function showLast() {
  var all = PropertiesService.getScriptProperties().getProperties();
  JSON.parse(all.LAST || '[]').forEach(function (line) { console.log(line); });
  console.log('Waiting for another try: ' + Object.keys(all).filter(function (k) { return k.indexOf('failed_') === 0; }).length);
}

function retryNow() { retryFailed_(PropertiesService.getScriptProperties()); }

function retryFailed_(props) {
  var all = props.getProperties();
  Object.keys(all).filter(function (k) { return k.indexOf('failed_') === 0; }).slice(0, 5).forEach(function (k) {
    try { credit_(JSON.parse(all[k])); props.deleteProperty(k); } catch (err) { console.error('still failing ' + k + ': ' + err); }
  });
}

function txOf_(p) {
  var tx = String(p.kofi_transaction_id || p.message_id || '');
  return /^[A-Za-z0-9-]{8,100}$/.test(tx) ? tx : '';
}

function credit_(p) {
  if (p.type !== 'Shop Order') return 'ignored';
  var packs = [];
  var custom = false;
  (Array.isArray(p.shop_items) ? p.shop_items : []).forEach(function (item) {
    var code = String(item.direct_link_code || '');
    if (CUSTOM && code === CUSTOM) { custom = true; return; }
    var cents = Object.prototype.hasOwnProperty.call(PACKS, code) ? PACKS[code] : 0;
    var count = Math.min(100, Math.max(1, parseInt(item.quantity, 10) || 1));
    for (var i = 0; cents && i < count; i++) packs.push(cents);
  });
  var sum = function () { return packs.reduce(function (a, b) { return a + b; }, 0); };
  if (custom) {
    // Own amount: what was paid, minus any fixed packs in the same order.
    var rest = Math.round(parseFloat(p.amount) * 100) - sum();
    if (p.currency === 'EUR' && rest >= 100) packs.push(rest);
  }
  if (!packs.length) return 'ignored';

  var tx = txOf_(p);
  if (!tx) return 'no transaction id';
  if (db_('get', 'payments/' + tx) !== null) return 'already done';

  var email = String(p.email || '').trim().toLowerCase().slice(0, 200);
  var total = sum();
  var uid = email ? findUser_(email) : null;
  // The rules let this script create payments/<tx> only once, and this is one all-or-nothing write,
  // so the same payment can never add credits twice.
  var payment = { at: NOW, email: email, cents: total, amount: String(p.amount || ''), currency: String(p.currency || ''), status: uid ? 'credited' : 'unmatched' };
  var changes = {};
  changes['payments/' + tx] = payment;
  if (uid) {
    payment.uid = uid;
    changes['wallets/' + uid + '/balance'] = { '.sv': { increment: total } };
    changes['wallets/' + uid + '/paidCents'] = { '.sv': { increment: total } };
    var orders = db_('get', 'orders/' + uid) || {};
    var waiting = Object.keys(orders).filter(function (id) { return orders[id].status === 'pending' && orders[id].pack; })
      .sort(function (a, b) { return orders[b].createdAt - orders[a].createdAt; });
    packs.forEach(function (pack, i) {
      var id = waiting.filter(function (x) { return orders[x].pack === pack; })[0];
      if (id) {
        waiting.splice(waiting.indexOf(id), 1);
        var at = 'orders/' + uid + '/' + id + '/';
        changes[at + 'status'] = 'paid'; changes[at + 'paidAt'] = NOW; changes[at + 'method'] = 'kofi'; changes[at + 'kofiTxId'] = tx;
      } else {
        changes['orders/' + uid + '/kofi-' + tx + '-' + i] = { pack: pack, priceCents: pack, createdAt: NOW, email: email, status: 'paid', paidAt: NOW, method: 'kofi', kofiTxId: tx };
      }
    });
  }
  try {
    db_('patch', '', changes);
  } catch (err) {
    if (db_('get', 'payments/' + tx) !== null) return 'already done';
    throw err;
  }
  return uid ? 'credited' : 'unmatched';
}

// The database rules still apply: this script acts as "service:kofi", which may only do what payments need.
function db_(method, path, body) {
  var url = DB + '/' + path + '.json?auth_variable_override=' + encodeURIComponent(JSON.stringify({ uid: 'service:kofi' }));
  return fetch_(url, method, body);
}

// The account with this email, only if the email is verified. Otherwise someone could collect another person's payment.
function findUser_(email) {
  var u = ((fetch_(AUTH, 'post', { email: [email] }) || {}).users || [])[0];
  return u && u.emailVerified && !u.disabled ? u.localId : null;
}

function fetch_(url, method, body) {
  var options = {
    method: method,
    headers: { Authorization: 'Bearer ' + ScriptApp.getOAuthToken(), 'x-goog-user-project': PROJECT },
    muteHttpExceptions: true,
  };
  if (body !== undefined) { options.contentType = 'application/json'; options.payload = JSON.stringify(body); }
  var last;
  for (var i = 0; i < 3; i++) {
    if (i) Utilities.sleep(700 * i);
    var res = UrlFetchApp.fetch(url, options);
    var code = res.getResponseCode();
    if (code === 200) return JSON.parse(res.getContentText());
    last = code + ' ' + res.getContentText().slice(0, 200);
    if (code < 500 && code !== 429) break;
  }
  throw new Error(last);
}

function reply_(text) {
  console.log('kofi: ' + text);
  return ContentService.createTextOutput(text);
}
