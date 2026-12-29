/* The door between the app and a game that is running. The app listens on 127.0.0.1 with a new secret for
   every start and gives both to the game in its environment (PBS_LINK=port:secret). The game can ask who is
   playing and if they own it, buy from its own shop, collect coin packs and keep its save in the account. It never gets the login: this process does the
   writes, and the database rules check every one of them again. The door closes when the game closes. */
const http = require('http');
const crypto = require('crypto');

const KNOWN = new Set(['credits', 'owned', 'price', 'offline', 'denied']);

function open({ slug, account }) {
  const secret = crypto.randomBytes(24).toString('hex');
  const good = Buffer.from(secret);
  const routes = {
    '/me': () => account.gameInfo(slug),
    '/owns': () => ({ owned: account.owns(slug) }),   // a paid game asks this before it starts
    '/buy': (b) => account.buyItem(slug, String(b.item || '').slice(0, 40), Number(b.priceCents)),
    '/collect': (b) => account.collectPack(slug, String(b.id || '').slice(0, 80)),
    '/load': (b) => account.loadGame(slug, String(b.player || '')),
    '/save': (b) => account.saveGame(slug, String(b.player || ''), b.data, Number(b.seen) || 0),
  };
  let turn = Promise.resolve();      // one request after the other: two quick presses never pay twice
  const server = http.createServer((req, res) => {
    const send = (code, body) => { res.writeHead(code, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }).end(JSON.stringify(body)); };
    const given = Buffer.from(String(req.headers['x-pbs-secret'] || ''));
    // A web page can reach 127.0.0.1 too, but it cannot know the secret, and browsers always send Origin.
    if (req.method !== 'POST' || req.headers.origin || given.length !== good.length || !crypto.timingSafeEqual(given, good)) return send(403, { error: 'denied' });
    const run = routes[req.url];
    if (!run) return send(404, { error: 'unknown' });
    let body = '';
    req.on('data', (c) => { body += c; if (body.length > (req.url === '/save' ? 200000 : 4000)) req.destroy(); });
    req.on('end', () => {
      turn = turn.then(async () => {
        try { send(200, await run(body ? JSON.parse(body) : {})); } catch (e) {
          const code = e.code === 'no-connection' ? 'offline' : e.code;
          if (!KNOWN.has(code)) console.warn('[gamelink]', req.url, e.code || e.message);
          send(200, { error: KNOWN.has(code) ? code : 'failed' });
        }
      });
    });
  });
  return new Promise((resolve, reject) => {
    server.on('error', reject);
    server.listen(0, '127.0.0.1', () => resolve({ env: `${server.address().port}:${secret}`, close: () => { server.close(); server.closeAllConnections(); } }));
  });
}

module.exports = { open };
