# PB Studios accounts database

> **We do not pay for Firebase.** This project stays on the free Spark plan: no card, no Blaze.

Firebase project **Pb Studios** (`pb-studios`), Realtime Database
`https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app` (europe-west1).
Website and app logins use Firebase Authentication in this same project.

```bash
npm install           # once
npm run rules         # rules/build-rules.mjs -> database.rules.json
npm test              # rules tests on the local emulator (needs Java 21+, already installed)
npm run deploy:rules  # build + publish the rules to pb-studios
```

Edit `rules/build-rules.mjs`, never `database.rules.json` by hand (it is generated).

## Admin

The admin is the account with email `bakipakilaki@gmail.com` **once that email is verified**
(Google sign-in counts as verified). Username `Branko` and the other names in `RESERVED`
(`admin`, `pbstudios`, `support`, ...) can only be taken by the admin. More admins can be added by hand
in the console: `admins/<uid> = true`. The admin can read everything and writes the catalog, events,
gift codes, download links, orders, wallets and billing.

## Data layout

| Path | Who reads | Who writes |
|---|---|---|
| `catalog/<gameId>` `{title, priceCents, currency, published}` | everyone | admin |
| `events/<id>` (giveaways, news) | everyone | admin |
| `bans/<uid>` an account the admin has banned (it can no longer read or change its own data) | the player and the admin | admin |
| `downloads/<gameId>` hidden links of paid games | owners of that game | admin |
| `users/<uid>` `{createdAt, lang, appInstalledAt, settings/*}` | player | player |
| `profiles/<uid>` `{username, displayName, bio, avatarAt, createdAt, games/<gameId>}` | anyone who knows the uid (no listing) | player |
| `usernames/<lowercase name>` = uid | lookup by name (no listing) | player, one name at a time |
| `avatars/<uid>` = `data:image/webp;base64,...` (resize to 256 px first) | everyone | player |
| `status/<uid>` `{state: online/offline/away/in-game, lastChanged, game}` | signed-in players | player |
| `friendRequests/<to>/<from>` `{at, username}` | both players | sender creates, both can delete |
| `friends/<uid>/<friendUid>` = true | player | the receiver of a request, on accept (both sides in one write) |
| `blocked/<uid>/<otherUid>` = true | player | player |
| `calls/<callId>` WebRTC offer/answer/candidates, `callInbox/<uid>/<callId>` | the two friends | friends only |
| `progress/<uid>/<gameId>` `{strength, playSeconds, updatedAt, trophies/<id>, saves/<slot>{data, savedAt, label}}` | player | player (game must be in the catalog). Drivers of Race keeps Coins, cars and colors in slot `main` |
| `library/<uid>/<gameId>` `{source, at, ref, orderId}` | player | admin, or player for: free game, gift code, credits |
| `wallets/<uid>` `{balance, installBonusAt, installPlatform, earnedCents, paidCents, lastSpend}` | player | admin; player only for the bonus and spending |
| `giftCodes/<CODE>` `{gameId, maxUses, uses, active, expiresAt, event, note, createdAt}` | a player who knows the code (no listing) | admin; players only add 1 to `uses` when redeeming |
| `giftCodeRedemptions/<CODE>/<uid>` | player (own), admin | player when redeeming |
| `carts/<uid>/<gameId>` `{at}` | player | player |
| `orders/<uid>/<orderId>` `{gameId, priceCents, status, createdAt, paidAt, method, kofiTxId, creditsEarnedCents}` | player | player opens `pending`; admin / payment server marks `paid` |
| `billing/<uid>` `{paypalEmail, cardLast4}` | player | admin / payment server only |
| `payments` (raw Ko-fi webhooks) | admin | admin / payment server |

Money is in **euro cents** (`100` = €1.00). The store currency is EUR.

### Rooms (Impostor In The Sky)

Nobody can list rooms: you need the 6-digit number. Banned players cannot make or join one.

* `rooms/<number>` host, game version, state (open or playing), most players, time. Closed for others after 2 hours.
* `hostRooms/<uid>` the one room a player may have at a time.
* `roomMembers/<number>/<uid>` and `roomSeats/<number>/<seat>` who is in it. The seats keep it at 8 players.
* `roomBans/<number>/<uid>` players the host removed.
* `roomSignals/<number>/<to>/<from>` how two computers find each other: only the host and one player, deleted after use.
* `roomInvites/<uid>/<from>` an invitation from a friend.

Test them with `npm test` and `npm run test:rooms`.

## The writes the apps must make

All of these are single multi-path `update()` calls at the database root, with
`{".sv": "timestamp"}` for every `at` / `createdAt` / `savedAt`. The rules refuse each part on its own.

- **Sign up**: `usernames/<name>`, `profiles/<uid>` (`username`, `createdAt`), `users/<uid>`.
- **Change username**: new `usernames/<new>`, `usernames/<old>: null`, `profiles/<uid>/username`.
- **Accept a friend**: `friends/<me>/<them>: true`, `friends/<them>/<me>: true`, `friendRequests/<me>/<them>: null`.
- **Install bonus** (once per account, verified email): `wallets/<uid>` `{balance: old + 100, installBonusAt, installPlatform}`.
- **Redeem a gift code**: read `giftCodes/<CODE>`, then `library/<uid>/<gameId>: {source: "code", ref: CODE, at}`,
  `giftCodeRedemptions/<CODE>/<uid>: now`, `giftCodes/<CODE>/uses: uses + 1`.
- **Buy with credits**: `wallets/<uid>/balance: balance - priceCents`, `wallets/<uid>/lastSpend: {gameId, at}`,
  `library/<uid>/<gameId>: {source: "credits", at}`.
- **Free game**: `library/<uid>/<gameId>: {source: "free", at}`.

## Known limits (no server yet)

- Credits bought on Ko-fi arrive by themselves (see below). Paid games ordered on Ko-fi and the "1 credit back per
  10 spent" have no automatic step, so the admin grants them by hand in the admin panel. Do not plan Cloud Functions
  for this: they need the paid Blaze plan.
- Ko-fi does not send card digits in its webhook, only the payer's email, so `cardLast4` stays empty.
- The install bonus cannot prove the app was really installed; it is limited to once per verified account.
- Saves, trophies and strength are written by the game itself, so a player could edit their own numbers.

## Automatic Ko-fi credits (`kofi-script/`)

A free Google Apps Script web app (no Blaze plan, no card). Ko-fi calls it after each payment. It checks Ko-fi's verification token, finds the account whose **verified** email paid, and adds the credits. `payments/<transaction id>` can be created only once, so a payment never counts twice. If the database is unreachable, the payment is kept and tried again on the next call (or run `retryNow`). Payments with an unknown email appear in the admin panel under Orders.

Ko-fi sends buyers back to `/account/?paid=1`, which only shows the credits arriving. The link itself gives nothing, because every buyer gets the same link.

Setup, with the Google account that owns the Firebase project pb-studios:
1. New project on https://script.google.com with `Code.gs` and `appsscript.json` from `kofi-script/`.
2. Project Settings > Script properties: `KOFI_TOKEN` = the verification token from https://ko-fi.com/manage/webhooks
3. Run `checkSetup` once and allow access.
4. Deploy > New deployment > Web app (execute as me, access: anyone). Put its `/exec` address in Ko-fi as the Webhook URL.
5. To see what happened to the last 10 calls, run `showLast`.
6. After changing the code: Deploy > Manage deployments > edit > New version (this keeps the address).

The Ko-fi item codes in `Code.gs` must match PACKS on the website and in the app. `npm test` runs the real `Code.gs`.
