// Builds database.rules.json for the PB Studios accounts database (Firebase project pb-studios).
// Run: npm run rules   (then npm test, then npm run deploy:rules)
// The data layout these rules protect is described in ../README.md.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ADMIN_EMAIL = 'bakipakilaki@gmail.com';
const INSTALL_BONUS_CENTS = 100; // 1.00 in the store currency, once per account
// Credit packs sold through Ko-fi, in euro cents. Must match the Ko-fi shop items.
const CREDIT_PACKS = [500, 1000, 2000];
// Only the admin can take these usernames ("branko" is the admin's own).
// The online pass for future online games: 10.00 a month in credits. Sold only while
// config/onlinePass/published is true in the database (the admin panel switches it on).
const PASS_DAYS = 30;
const RESERVED = ['branko', 'admin', 'administrator', 'pbstudios', 'pb_studios', 'support', 'moderator', 'mod', 'system', 'official', 'staff'];

// What the download counter knows. A new game must be added here, then npm run deploy:rules.
const COUNTED = ['app', 'run-for-life', 'drivers-of-race', 'impostor-in-the-sky', 'mouysu', 'mouysu-demo'];

// ---------- helpers ----------
const signedIn = 'auth != null';
const isAdmin = `(auth != null && ((auth.token.email == '${ADMIN_EMAIL}' && auth.token.email_verified == true) || root.child('admins').child(auth.uid).val() == true))`;
// The Ko-fi payment server (kofi-script/Code.gs). Real players can never have this uid.
const isServer = "(auth != null && auth.uid == 'service:kofi')";
// A banned player (bans/<uid>, set by the admin) can no longer read or change their own data.
const own = (v) => `(auth != null && auth.uid == ${v} && !root.child('bans').child(auth.uid).exists())`;
const ownOrAdmin = (v) => `(${own(v)} || ${isAdmin})`;
// The whole database as it will be after this write ("root" is the database before it).
const newRoot = (depth) => 'newData' + '.parent()'.repeat(depth);
const and = (...xs) => '(' + xs.join(' && ') + ')';
const or = (...xs) => '(' + xs.join(' || ') + ')';
const v = (expr) => ({ '.validate': expr });
const str = (max) => v(`newData.isString() && newData.val().length <= ${max}`);
const oneOf = (...words) => v(`newData.isString() && newData.val().matches(/^(${words.join('|')})$/)`);
const int = (min = 0) => v(`newData.isNumber() && newData.val() >= ${min} && newData.val() % 1 == 0`);
const ts = v('newData.isNumber()');
const bool = v('newData.isBoolean()');
const closed = v('false');
const keyOk = (k, max = 40) => and(`${k}.length <= ${max}`, `${k}.matches(/^[a-z0-9_-]+$/)`);

// ---------- rooms of Impostor In The Sky: only for players to find each other ----------
// The game itself runs directly between the players and never through this database.
const ROOM_HOURS = 2; // an older room counts as closed and its number can be used again
const roomAt = (code) => `root.child('rooms').child(${code})`;
const roomFresh = (code) => `${roomAt(code)}.child('createdAt').val() > now - ${ROOM_HOURS * 3600000}`;
const roomHost = (code) => `${roomAt(code)}.child('host').val()`;
const inRoom = (code, uid) => `root.child('roomMembers').child(${code}).child(${uid}).exists()`;
const notBanned = "(auth != null && !root.child('bans').child(auth.uid).exists())";
const codeOk = "$code.matches(/^[1-9][0-9][0-9][0-9][0-9][0-9]$/)";
const iAmHost = and(notBanned, `${roomHost('$code')} == auth.uid`);
// Only the host may clear away everything under a room number (at the end, or what an old room left behind).
const hostClears = and(iAmHost, '!newData.exists()');

// ---------- library: how a player may add a game to their own library ----------
// /library/$uid/$gameId  (depth 3)
const L = newRoot(3);
const libraryFree = and(
  "newData.child('source').val() == 'free'",
  "newData.child('at').val() == now",
  "root.child('catalog').child($gameId).child('priceCents').val() == 0",
);
const libraryCode = and(
  "newData.child('source').val() == 'code'",
  "newData.child('at').val() == now",
  "newData.child('ref').isString()",
  "root.child('giftCodes').child(newData.child('ref').val()).child('gameId').val() == $gameId",
  "!root.child('giftCodeRedemptions').child(newData.child('ref').val()).child($uid).exists()",
  `${L}.child('giftCodeRedemptions').child(newData.child('ref').val()).child($uid).val() == now`,
);
const libraryCredits = and(
  "newData.child('source').val() == 'credits'",
  "newData.child('at').val() == now",
  // The same write must pay for the game itself, not for something small from its shop.
  `!${L}.child('wallets').child($uid).child('lastSpend').child('itemId').exists()`,
  `${L}.child('wallets').child($uid).child('lastSpend').child('gameId').val() == $gameId`,
  `${L}.child('wallets').child($uid).child('lastSpend').child('at').val() == now`,
);

// ---------- wallet: the only two changes a player may make to their own credits ----------
// /wallets/$uid  (depth 2)
const W = newRoot(2);
const same = (field) => `newData.child('${field}').val() == data.child('${field}').val()`;
const walletBonus = and(
  'auth.token.email_verified == true',
  "!data.child('installBonusAt').exists()",
  "newData.child('installBonusAt').val() == now",
  or(
    and("data.child('balance').exists()", `newData.child('balance').val() == data.child('balance').val() + ${INSTALL_BONUS_CENTS}`),
    and("!data.child('balance').exists()", `newData.child('balance').val() == ${INSTALL_BONUS_CENTS}`),
  ),
  same('earnedCents'), same('paidCents'), same('lastSpend/gameId'), same('lastSpend/at'), same('lastSpend/itemId'), same('lastSpend/purchaseId'),
);
const spendGame = "newData.child('lastSpend/gameId').val()";
const spendPrice = `root.child('catalog').child(${spendGame}).child('priceCents').val()`;
// (Comparing a missing value with a number refuses the whole write, so isNumber() always comes first.)
const walletSpend = and(
  "newData.child('lastSpend/at').val() == now",
  "newData.child('lastSpend/gameId').isString()",
  "!newData.child('lastSpend/itemId').exists()",
  `root.child('catalog').child(${spendGame}).child('priceCents').isNumber()`,
  `${spendPrice} > 0`,
  "data.child('balance').exists()",
  `newData.child('balance').val() == data.child('balance').val() - ${spendPrice}`,
  `!root.child('library').child($uid).child(${spendGame}).exists()`,
  `${W}.child('library').child($uid).child(${spendGame}).child('source').val() == 'credits'`,
  same('installBonusAt'), same('earnedCents'), same('paidCents'),
);

// Something from a game's own shop (shop/<gameId>/<itemId>): the wallet pays exactly the price in the shop
// and the same write creates exactly one new purchase. lastSpend names that purchase, so one payment can
// never be used for two things.
const itemPath = "child(newData.child('lastSpend/gameId').val()).child(newData.child('lastSpend/itemId').val())";
const buyPath = "child($uid).child(newData.child('lastSpend/gameId').val()).child(newData.child('lastSpend/purchaseId').val())";
const walletItem = and(
  "newData.child('lastSpend/at').val() == now",
  "newData.child('lastSpend/gameId').isString()",
  "newData.child('lastSpend/itemId').isString()",
  "newData.child('lastSpend/purchaseId').isString()",
  `root.child('shop').${itemPath}.child('published').val() == true`,
  `root.child('shop').${itemPath}.child('priceCents').isNumber()`,
  "data.child('balance').exists()",
  `newData.child('balance').val() == data.child('balance').val() - root.child('shop').${itemPath}.child('priceCents').val()`,
  `!root.child('purchases').${buyPath}.exists()`,
  `${W}.child('purchases').${buyPath}.child('itemId').val() == newData.child('lastSpend/itemId').val()`,
  same('installBonusAt'), same('earnedCents'), same('paidCents'),
);
// /purchases/$uid/$gameId/$purchaseId  (depth 4)
const P = newRoot(4);
const spent = (f) => `${P}.child('wallets').child($uid).child('lastSpend').child('${f}').val()`;
const buyItem = and(
  own('$uid'),
  '!data.exists()',
  "newData.child('at').val() == now",
  `${spent('at')} == now`,
  `${spent('gameId')} == $gameId`,
  `${spent('itemId')} == newData.child('itemId').val()`,
  `${spent('purchaseId')} == $purchaseId`,
  "newData.child('priceCents').val() == root.child('shop').child($gameId).child(newData.child('itemId').val()).child('priceCents').val()",
  // A look is owned once: its purchase is named after it. A pack can be bought again: <item>~<random>.
  or(
    and("root.child('shop').child($gameId).child(newData.child('itemId').val()).child('kind').val() == 'once'", "$purchaseId == newData.child('itemId').val()"),
    and("root.child('shop').child($gameId).child(newData.child('itemId').val()).child('kind').val() == 'pack'", "$purchaseId.beginsWith(newData.child('itemId').val() + '~')"),
  ),
  "!newData.child('usedAt').exists()",
);
// A pack is picked up once, by the game that adds its coins.
const usePack = and(
  own('$uid'), 'data.exists()', "!data.child('usedAt').exists()", "newData.child('usedAt').val() == now",
  "newData.child('itemId').val() == data.child('itemId').val()",
  "newData.child('priceCents').val() == data.child('priceCents').val()",
  "newData.child('at').val() == data.child('at').val()",
);

// The online pass: pays config/onlinePass/priceCents and moves passes/<uid>/until 30 days on.
const passPrice = "root.child('config/onlinePass/priceCents').val()";
const walletPass = and(
  "newData.child('lastSpend/at').val() == now",
  "newData.child('lastSpend/gameId').val() == 'online-pass'",
  "!newData.child('lastSpend/itemId').exists()",
  "root.child('config/onlinePass/published').val() == true",
  "root.child('config/onlinePass/priceCents').isNumber()",
  "data.child('balance').exists()",
  `newData.child('balance').val() == data.child('balance').val() - ${passPrice}`,
  `${W}.child('passes').child($uid).child('paidAt').val() == now`,
  same('installBonusAt'), same('earnedCents'), same('paidCents'),
);
const PASS_MS = PASS_DAYS * 24 * 3600 * 1000;
const buyPass = and(
  own('$uid'),
  "newData.child('paidAt').val() == now",
  "(!data.child('paidAt').exists() || data.child('paidAt').val() < now)",
  `${newRoot(2)}.child('wallets').child($uid).child('lastSpend/gameId').val() == 'online-pass'`,
  `${newRoot(2)}.child('wallets').child($uid).child('lastSpend/at').val() == now`,
  or(
    and("data.child('until').exists()", "data.child('until').val() > now", `newData.child('until').val() == data.child('until').val() + ${PASS_MS}`),
    and(or("!data.child('until').exists()", "data.child('until').val() <= now"), `newData.child('until').val() <= now + ${PASS_MS}`),
  ),
);

// ---------- gift codes ----------
// /giftCodeRedemptions/$code/$uid  (depth 3)
const GC = "root.child('giftCodes').child($code)";
const R = newRoot(3);
const redeem = and(
  own('$uid'),
  '!data.exists()',
  'newData.val() == now',
  `${GC}.exists()`,
  `${GC}.child('active').val() != false`,
  or(`!${GC}.child('expiresAt').exists()`, `${GC}.child('expiresAt').val() > now`),
  `${GC}.child('uses').val() < ${GC}.child('maxUses').val()`,
  `${R}.child('giftCodes').child($code).child('uses').val() == ${GC}.child('uses').val() + 1`,
  `${R}.child('library').child($uid).child(${GC}.child('gameId').val()).child('ref').val() == $code`,
);

// ---------- the rules ----------
const rules = {
  rules: {
    '.read': false,
    '.write': false,

    // Extra admins by uid: set by hand in the Firebase console only.
    admins: { '.read': isAdmin, '.write': false },
    // Banned accounts: only the admin sets them; the player can see their own ban (the apps show it).
    bans: {
      '.read': isAdmin,
      $uid: {
        '.read': or(isAdmin, '(auth != null && auth.uid == $uid)'),
        '.write': isAdmin,
        '.validate': "newData.hasChildren(['at'])",
        at: ts,
        reason: str(200),
        $other: closed,
      },
    },

    // Store data: public to read, admin writes.
    catalog: {
      '.read': true,
      $gameId: {
        '.write': isAdmin,
        '.validate': and(keyOk('$gameId'), "newData.hasChildren(['title', 'priceCents'])"),
        title: str(100),
        priceCents: int(0),
        currency: oneOf('EUR', 'USD'),
        published: bool,
      },
    },
    events: { '.read': true, $eventId: { '.write': isAdmin } },

    // What a game sells for credits inside the game. The game knows the names and the looks.
    shop: {
      '.read': true,
      $gameId: {
        $itemId: {
          '.write': isAdmin,
          '.validate': and(keyOk('$itemId'), "root.child('catalog').child($gameId).exists()", "newData.hasChildren(['title', 'priceCents', 'kind'])"),
          title: str(100),
          priceCents: int(1),
          kind: oneOf('once', 'pack'),
          published: bool,
          $other: closed,
        },
      },
    },
    purchases: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        $gameId: {
          $purchaseId: {
            '.write': or(isAdmin, buyItem, usePack),
            '.validate': and('$purchaseId.length <= 80', "newData.hasChildren(['itemId', 'priceCents', 'at'])"),
            itemId: str(40),
            priceCents: int(0),
            at: ts,
            usedAt: ts,
            $other: closed,
          },
        },
      },
    },

    // The blue check next to a name: the admin gives it, everyone can see it.
    verified: {
      '.read': isAdmin,
      $uid: { '.read': true, '.write': isAdmin, '.validate': "newData.hasChildren(['at'])", at: ts, $other: closed },
    },

    // Online pass for future online games.
    config: {
      '.read': true,
      onlinePass: { '.write': isAdmin, '.validate': "newData.hasChildren(['priceCents', 'published'])", priceCents: int(1), published: bool, $other: closed },
      $other: closed,
    },
    passes: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        '.write': or(isAdmin, buyPass),
        '.validate': "newData.hasChildren(['until', 'paidAt'])",
        until: ts,
        paidAt: ts,
        $other: closed,
      },
    },

    // Hidden download links for paid games: only players who own the game can read them.
    downloads: {
      '.read': isAdmin,
      $gameId: {
        '.read': or(isAdmin, and(signedIn, "root.child('library').child(auth.uid).child($gameId).exists()")),
        '.write': isAdmin,
      },
    },

    // First downloads, without updates. Anyone may add exactly one; only the admin sees the numbers. Nothing about the person is kept.
    realDownloads: {
      '.read': isAdmin,
      $item: {
        $os: {
          '.write': and(
            `$item.matches(/^(${COUNTED.join('|')})$/)`, '$os.matches(/^(windows|macos|linux)$/)',
            or('(!data.exists() && newData.val() == 1)', '(data.isNumber() && newData.val() == data.val() + 1)'),
          ),
          '.validate': 'newData.isNumber()',
        },
      },
    },

    // Accounts of the owner and family: the Downloads tab on /admin/ leaves them out. Only the admin sees this list.
    notPlayers: { '.read': isAdmin, '.write': isAdmin, $uid: bool },

    // Private account data.
    users: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        '.write': ownOrAdmin('$uid'),
        createdAt: ts,
        lang: oneOf('en', 'sr'),
        appInstalledAt: ts,
        settings: {
          $key: v(and('$key.length <= 40', or('newData.isBoolean()', 'newData.isNumber()', and('newData.isString()', 'newData.val().length <= 200')))),
        },
        $other: closed,
      },
    },

    // Public profile: anyone can open one by uid, nobody but the admin can list them all.
    profiles: {
      '.read': isAdmin,
      $uid: {
        '.read': true,
        '.write': or(
          isAdmin,
          and(own('$uid'), or('newData.exists()', `!${newRoot(2)}.child('usernames').child(data.child('username').val().toLowerCase()).exists()`)),
        ),
        '.validate': "newData.hasChildren(['username', 'createdAt'])",
        username: v(and(
          'newData.isString()',
          `${newRoot(3)}.child('usernames').child(newData.val().toLowerCase()).val() == $uid`,
          // Changing username frees the old one in the same write (no squatting several names).
          or('!data.exists()', 'data.val().toLowerCase() == newData.val().toLowerCase()', `!${newRoot(3)}.child('usernames').child(data.val().toLowerCase()).exists()`),
        )),
        displayName: str(40),
        bio: str(300),
        avatarAt: ts,
        createdAt: ts,
        // Games shown on the profile: only games the player owns.
        games: { $gameId: v(and('newData.val() == true', `${newRoot(4)}.child('library').child($uid).child($gameId).exists()`)) },
        $other: closed,
      },
    },

    // username (lowercase) -> uid. Used to add friends by username.
    usernames: {
      '.read': isAdmin,
      $name: {
        '.read': true,
        '.write': or(isAdmin, and(signedIn, or(
          and('!data.exists()', 'newData.val() == auth.uid', `!$name.matches(/^(${RESERVED.join('|')})$/)`),
          and('data.val() == auth.uid', '!newData.exists()', or(
            `!${newRoot(2)}.child('profiles').child(auth.uid).child('username').exists()`,
            `${newRoot(2)}.child('profiles').child(auth.uid).child('username').val().toLowerCase() != $name`,
          )),
        ))),
        '.validate': and(
          'newData.isString()',
          '$name.length >= 3', '$name.length <= 20', '$name.matches(/^[a-z0-9_]+$/)',
          `${newRoot(2)}.child('profiles').child(newData.val()).child('username').isString()`,
          `${newRoot(2)}.child('profiles').child(newData.val()).child('username').val().toLowerCase() == $name`,
        ),
      },
    },

    // Profile picture as a small data URL (the app resizes it to 256 px before upload).
    avatars: {
      $uid: {
        '.read': true,
        '.write': ownOrAdmin('$uid'),
        '.validate': and('newData.isString()', 'newData.val().length <= 150000', or(
          "newData.val().beginsWith('data:image/webp;base64,')",
          "newData.val().beginsWith('data:image/jpeg;base64,')",
          "newData.val().beginsWith('data:image/png;base64,')",
        )),
      },
    },

    // Online / offline / in-game, for the friends list.
    status: {
      '.read': isAdmin,
      $uid: {
        '.read': signedIn,
        '.write': own('$uid'),
        '.validate': "newData.hasChildren(['state', 'lastChanged'])",
        state: oneOf('online', 'offline', 'away', 'in-game'),
        lastChanged: ts,
        game: str(40),
        $other: closed,
      },
    },

    // ---------- friends ----------
    blocked: {
      $uid: {
        '.read': own('$uid'),
        $other: { '.write': own('$uid'), '.validate': 'newData.val() == true' },
      },
    },
    // friendRequests/<to>/<from>
    friendRequests: {
      $to: {
        '.read': own('$to'),
        $from: {
          '.read': own('$from'),
          '.write': or(
            and(own('$from'), '$from != $to', or('!newData.exists()', and(
              '!data.exists()',
              "root.child('profiles').child($to).exists()",
              "!root.child('friends').child($from).child($to).exists()",
              "!root.child('blocked').child($to).child($from).exists()",
            ))),
            and(own('$to'), '!newData.exists()'),
          ),
          '.validate': "newData.hasChildren(['at', 'username'])",
          at: v('newData.val() == now'),
          username: v("newData.isString() && newData.val() == root.child('profiles').child($from).child('username').val()"),
          $other: closed,
        },
      },
    },
    // sentRequests/<from>/<to> = true: the sender's own list of pending requests (same write as the request).
    // The receiver removes it when accepting or declining.
    sentRequests: {
      $uid: {
        '.read': own('$uid'),
        $to: {
          '.write': or(own('$uid'), and(own('$to'), '!newData.exists()')),
          '.validate': and('newData.val() == true', `${newRoot(3)}.child('friendRequests').child($to).child($uid).exists()`),
        },
      },
    },
    // friends/<uid>/<friendUid> = true, written on both sides when a request is accepted.
    friends: {
      $uid: {
        '.read': ownOrAdmin('$uid'),
        $other: {
          '.write': and(signedIn, '$uid != $other', or(
            and('!newData.exists()', or('auth.uid == $uid', 'auth.uid == $other')),
            and('!data.exists()', or(
              and('auth.uid == $uid', "root.child('friendRequests').child($uid).child($other).exists()"),
              and('auth.uid == $other', "root.child('friendRequests').child($other).child($uid).exists()"),
            )),
          )),
          '.validate': 'newData.val() == true',
        },
      },
    },

    // ---------- voice chat (WebRTC signalling between friends) ----------
    callInbox: {
      $uid: {
        '.read': own('$uid'),
        $callId: {
          '.write': and(signedIn, or(
            and('auth.uid == $uid', '!newData.exists()'),
            and('!newData.exists()', "data.child('from').val() == auth.uid"),
            and(
              '!data.exists()',
              "newData.child('from').val() == auth.uid",
              "root.child('friends').child($uid).child(auth.uid).exists()",
              "root.child('friends').child(auth.uid).child($uid).exists()",
              "!root.child('blocked').child($uid).child(auth.uid).exists()",
            ),
          )),
          '.validate': "newData.hasChildren(['from', 'at'])",
          from: v('newData.isString()'),
          at: v('newData.val() == now'),
          $other: closed,
        },
      },
    },
    calls: {
      $callId: {
        '.read': and(signedIn, or("data.child('from').val() == auth.uid", "data.child('to').val() == auth.uid")),
        '.write': and(signedIn, or(
          and('data.exists()', or("data.child('from').val() == auth.uid", "data.child('to').val() == auth.uid")),
          and(
            '!data.exists()',
            "newData.child('from').val() == auth.uid",
            "newData.child('to').isString()",
            "root.child('friends').child(auth.uid).child(newData.child('to').val()).exists()",
          ),
        )),
        '.validate': "newData.hasChildren(['from', 'to', 'createdAt'])",
        from: v("newData.isString() && (!data.exists() || newData.val() == data.val())"),
        to: v("newData.isString() && (!data.exists() || newData.val() == data.val())"),
        createdAt: v("newData.isNumber() && (!data.exists() || newData.val() == data.val())"),
        status: oneOf('ringing', 'accepted', 'declined', 'ended', 'missed'),
        offer: { type: str(20), sdp: str(30000), $other: closed },
        answer: { type: str(20), sdp: str(30000), $other: closed },
        callerCandidates: { $id: { candidate: str(1000), sdpMid: str(50), sdpMLineIndex: int(0), usernameFragment: str(100), $other: closed } },
        calleeCandidates: { $id: { candidate: str(1000), sdpMid: str(50), sdpMLineIndex: int(0), usernameFragment: str(100), $other: closed } },
        $other: closed,
      },
    },

    // ---------- rooms (Impostor In The Sky) ----------
    // Separate paths on purpose: permission to read a parent opens everything under it. Nothing here can be listed.
    rooms: {
      $code: {
        '.read': notBanned,
        '.write': and(notBanned, or(
          and("data.child('host').val() == auth.uid", or('!newData.exists()', "newData.child('host').val() == auth.uid")),
          and(
            or('!data.exists()', `data.child('createdAt').val() <= now - ${ROOM_HOURS * 3600000}`),
            "newData.child('host').val() == auth.uid",
            "newData.child('createdAt').val() == now",
          ),
        )),
        '.validate': and(codeOk, "newData.hasChildren(['host', 'version', 'state', 'max', 'createdAt'])",
          // one room for each host, so nobody can fill the database with rooms
          `${newRoot(2)}.child('hostRooms').child(auth.uid).val() == $code`),
        host: v('newData.val() == auth.uid'),
        version: v('newData.isString() && newData.val().matches(/^[0-9][0-9.]*$/) && newData.val().length <= 12'),
        state: oneOf('making', 'open', 'playing'),
        max: oneOf('4', '5', '6', '7', '8'),
        createdAt: v("newData.val() == now || (newData.val() == data.val() && data.parent().child('host').val() == auth.uid)"),
        $other: closed,
      },
    },
    // hostRooms/<uid> = the room this player has open. It changes only when the old room is gone or too old.
    hostRooms: {
      $uid: {
        '.read': own('$uid'),
        '.write': and(own('$uid'), or(
          '!data.exists()',
          'newData.val() == data.val()',
          `${newRoot(2)}.child('rooms').child(data.val()).child('host').val() != $uid`,
          `${roomAt('data.val()')}.child('createdAt').val() <= now - ${ROOM_HOURS * 3600000}`,
        )),
        '.validate': and('newData.isString()', `${newRoot(2)}.child('rooms').child(newData.val()).child('host').val() == $uid`),
      },
    },
    // A player takes a numbered place in the same write. Rules cannot count children, but eight places are eight players.
    roomMembers: {
      $code: {
        '.read': and(notBanned, or(`${roomHost('$code')} == auth.uid`, "data.child(auth.uid).exists()")),
        '.write': hostClears,
        $uid: {
          '.write': or(
            // leaving, or removed by the host: the place becomes free in the same write
            and('!newData.exists()', or(own('$uid'), iAmHost),
              `${newRoot(3)}.child('roomSeats').child($code).child(data.child('seat').val()).val() != $uid`),
            and(own('$uid'), '!data.exists()', roomFresh('$code'), or(
              `${roomHost('$code')} == $uid`,
              and(
                `${roomAt('$code')}.child('state').val() == 'open'`,
                "!root.child('roomBans').child($code).child($uid).exists()",
                `!root.child('blocked').child(${roomHost('$code')}).child($uid).exists()`,
              ),
            )),
          ),
          '.validate': "newData.hasChildren(['name', 'seat', 'joinedAt'])",
          name: v("newData.isString() && newData.val().length <= 20 && newData.val() == root.child('profiles').child($uid).child('username').val()"),
          seat: v(and('newData.isString()', 'newData.val().matches(/^[1-8]$/)', `newData.val() <= ${roomAt('$code')}.child('max').val()`,
            `${newRoot(4)}.child('roomSeats').child($code).child(newData.val()).val() == $uid`)),
          joinedAt: v('newData.val() == now'),
          $other: closed,
        },
      },
    },
    roomSeats: {
      $code: {
        '.write': hostClears,
        $seat: {
          '.write': or(
            and('!newData.exists()', or("data.val() == auth.uid", iAmHost),
              `!${newRoot(3)}.child('roomMembers').child($code).child(data.val()).exists()`),
            and(notBanned, '!data.exists()', 'newData.val() == auth.uid', `!${inRoom('$code', 'auth.uid')}`),
          ),
          '.validate': and('newData.isString()', '$seat.matches(/^[1-8]$/)',
            `${newRoot(3)}.child('roomMembers').child($code).child(newData.val()).child('seat').val() == $seat`),
        },
      },
    },
    // Players the host removed: they cannot come back into this room.
    roomBans: {
      $code: {
        '.write': hostClears,
        $uid: {
          '.read': own('$uid'),
          '.write': and(iAmHost, '$uid != auth.uid'),
          '.validate': 'newData.val() == true',
        },
      },
    },
    // roomSignals/<CODE>/<to>/<from>: how two computers find each other. Only the host and one player, never two guests.
    roomSignals: {
      $code: {
        '.write': hostClears,
        $to: {
          '.read': own('$to'),
          $from: {
            '.read': own('$from'),
            '.write': or(
              and('!newData.exists()', or(own('$from'), own('$to'))),
              and(own('$from'), '$from != $to', roomFresh('$code'), inRoom('$code', '$from'), inRoom('$code', '$to'),
                or(`${roomHost('$code')} == $from`, `${roomHost('$code')} == $to`)),
            ),
            '.validate': "newData.hasChildren(['type', 'sdp', 'at'])",
            type: oneOf('offer', 'answer'),
            sdp: str(4000),
            at: v('newData.val() == now'),
            ice: {
              $n: {
                '.validate': and('$n.matches(/^([0-9]|1[0-9])$/)', "newData.hasChildren(['c', 'm', 'i'])"),
                c: str(300), m: str(20), i: v('newData.isNumber() && newData.val() >= 0 && newData.val() <= 9 && newData.val() % 1 == 0'),
                $other: closed,
              },
            },
            $other: closed,
          },
        },
      },
    },
    // roomInvites/<uid>/<from> = the room a friend plays in
    roomInvites: {
      $uid: {
        '.read': own('$uid'),
        $from: {
          '.write': or(
            and('!newData.exists()', or(own('$from'), own('$uid'))),
            and(
              own('$from'), '$from != $uid',
              "root.child('friends').child($uid).child($from).exists()",
              "root.child('friends').child($from).child($uid).exists()",
              "!root.child('blocked').child($uid).child($from).exists()",
              inRoom("newData.child('code').val()", '$from'),
            ),
          ),
          '.validate': "newData.hasChildren(['code', 'at'])",
          code: v('newData.isString() && newData.val().matches(/^[1-9][0-9][0-9][0-9][0-9][0-9]$/)'),
          at: v('newData.val() == now'),
          $other: closed,
        },
      },
    },

    // ---------- games ----------
    // Saves, trophies and strength level, per game, only for the player.
    progress: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        $gameId: {
          '.write': ownOrAdmin('$uid'),
          '.validate': "root.child('catalog').child($gameId).exists()",
          updatedAt: ts,
          strength: v('newData.isNumber() && newData.val() >= 0 && newData.val() <= 1000000'),
          playSeconds: int(0),
          trophies: { $trophyId: v(and(keyOk('$trophyId'), 'newData.isNumber()')) },
          saves: {
            $slot: {
              '.validate': and(keyOk('$slot', 20), "newData.hasChildren(['data', 'savedAt'])"),
              data: str(500000),
              savedAt: ts,
              label: str(80),
              $other: closed,
            },
          },
          $other: closed,
        },
      },
    },

    // Games a player owns. Players can add a game only: free, with a gift code, or paid with credits.
    library: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        $gameId: {
          '.write': or(isAdmin, and(own('$uid'), '!data.exists()', or(libraryFree, libraryCode, libraryCredits))),
          '.validate': and("newData.hasChildren(['source', 'at'])", "root.child('catalog').child($gameId).exists()"),
          source: oneOf('free', 'code', 'credits', 'purchase', 'admin', 'event'),
          at: ts,
          ref: str(100),
          orderId: str(100),
          $other: closed,
        },
      },
    },

    // Credits, in cents of the store currency.
    wallets: {
      '.read': isAdmin,
      $uid: {
        '.read': ownOrAdmin('$uid'),
        '.write': or(isAdmin, isServer, and(own('$uid'), or(walletBonus, walletSpend, walletItem, walletPass))),
        '.validate': "newData.hasChildren(['balance'])",
        balance: int(0),
        installBonusAt: ts,
        installPlatform: oneOf('windows', 'macos', 'linux', 'android', 'ios'),
        earnedCents: int(0),
        paidCents: int(0),
        lastSpend: { '.validate': "newData.hasChildren(['gameId', 'at'])", gameId: str(40), itemId: str(40), purchaseId: str(80), at: ts, $other: closed },
        $other: closed,
      },
    },

    // Gift codes: the admin makes them; a player can read one only by knowing it.
    giftCodes: {
      '.read': isAdmin,
      $code: {
        '.read': signedIn,
        '.write': isAdmin,
        '.validate': and('$code.length >= 8', '$code.length <= 40', '$code.matches(/^[A-Z0-9-]+$/)', "newData.hasChildren(['gameId', 'maxUses', 'uses', 'createdAt'])"),
        gameId: v("newData.isString() && root.child('catalog').child(newData.val()).exists()"),
        maxUses: int(1),
        uses: {
          '.write': and(
            signedIn,
            'newData.val() == data.val() + 1',
            "!root.child('giftCodeRedemptions').child($code).child(auth.uid).exists()",
            `${newRoot(3)}.child('giftCodeRedemptions').child($code).child(auth.uid).val() == now`,
          ),
          '.validate': "newData.isNumber() && newData.val() >= 0 && newData.val() <= newData.parent().child('maxUses').val()",
        },
        active: bool,
        expiresAt: ts,
        event: str(100),
        note: str(200),
        createdAt: ts,
        $other: closed,
      },
    },
    giftCodeRedemptions: {
      '.read': isAdmin,
      $code: {
        '.read': isAdmin,
        $uid: {
          '.read': ownOrAdmin('$uid'),
          '.write': or(isAdmin, redeem),
          '.validate': 'newData.isNumber()',
        },
      },
    },

    // ---------- payments (Ko-fi) ----------
    carts: {
      $uid: {
        '.read': ownOrAdmin('$uid'),
        $gameId: {
          '.write': ownOrAdmin('$uid'),
          '.validate': and("root.child('catalog').child($gameId).exists()", "newData.hasChildren(['at'])"),
          at: ts,
          $other: closed,
        },
      },
    },
    // A player opens a pending order; only the admin / payment server marks it paid.
    orders: {
      '.read': isAdmin,
      $uid: {
        '.read': or(ownOrAdmin('$uid'), isServer),
        '.indexOn': ['createdAt'],
        $orderId: {
          '.write': or(isAdmin, isServer, and(own('$uid'), or(
            and('!data.exists()', "newData.child('status').val() == 'pending'", "newData.child('createdAt').val() == now"),
            and("data.child('status').val() == 'pending'", '!newData.exists()'),
          ))),
          // Either a game (gameId) or a credit pack (pack), never both.
          '.validate': and("newData.hasChildren(['priceCents', 'status', 'createdAt'])", "newData.hasChild('gameId') != newData.hasChild('pack')"),
          gameId: v("newData.isString() && root.child('catalog').child(newData.val()).exists()"),
          // The payment server may also record an own amount.
          pack: v(`newData.isNumber() && (${CREDIT_PACKS.map((c) => `newData.val() == ${c}`).join(' || ')} || (${isServer} && newData.val() >= 100 && newData.val() % 1 == 0) || newData.val() == data.val())`),
          priceCents: v(or(
            "newData.isNumber() && newData.parent().hasChild('gameId') && newData.val() == root.child('catalog').child(newData.parent().child('gameId').val()).child('priceCents').val()",
            "newData.isNumber() && newData.parent().hasChild('pack') && newData.val() == newData.parent().child('pack').val()",
          )),
          email: str(200),
          status: oneOf('pending', 'paid', 'cancelled', 'failed', 'refunded'),
          createdAt: ts,
          paidAt: ts,
          method: oneOf('kofi', 'paypal', 'card', 'credits', 'code', 'admin'),
          kofiTxId: str(100),
          creditsEarnedCents: int(0),
          $other: closed,
        },
      },
    },
    // What the account page shows about payment methods (PayPal email, last card digits).
    // Written only by the payment server; full card data is never stored anywhere here.
    billing: {
      '.read': isAdmin,
      $uid: { '.read': ownOrAdmin('$uid'), '.write': isAdmin },
    },
    // One entry per Ko-fi payment. The payment server can create it once and never change it, so nothing is credited twice.
    payments: {
      '.read': isAdmin,
      '.write': isAdmin,
      $tx: { '.read': isServer, '.write': and(isServer, '!data.exists()', 'newData.exists()') },
    },
  },
};

const out = fileURLToPath(new URL('../database.rules.json', import.meta.url));
writeFileSync(out, JSON.stringify(rules, null, 2) + '\n');
console.log('wrote', out);
