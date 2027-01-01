# Releasing

The game is on GitHub and every version is released from there. For a new version:

1. Set the version in `Run For Life I/export_presets.cfg` (three places) and `Website/src/data/games.json`, and add a post to
   `Website/src/data/news.json` (Serbian text goes into `sr.json`).
2. If the database rules or the shop changed, publish those **first** (see `Accounts/README.md`).
3. Commit, push, tag `vX.Y.Z` (game) or `app-vX.Y.Z` (app) and push the tag. GitHub builds everything.
   Do not push changes to `.github/workflows` while a release is building: GitHub then refuses to publish it (error 403).
   If that happens, run it again: `gh workflow run release.yml --ref main -f tag=vX.Y.Z`.
4. When the release is there: `cd Website && npm run deploy`, then commit `App/src/catalog.fallback.json`.

| What | Where |
|---|---|
| GitHub repository | https://github.com/bakipakilaki-cpu/RunForLife |
| Website | https://pbstudios.web.app (Firebase project **forpater**, id `forpater-game`, site `pbstudios`) |
| Game page | https://pbstudios.web.app/games/run-for-life/ |
| Build presets | `Run For Life I/export_presets.cfg` (Windows, Linux, macOS) |
| Build + release robot | `.github/workflows/release.yml` |

**Firebase stays free.** Both projects are on the Spark plan. Never add a card or upgrade to Blaze.

## Drivers of Race (a paid game)

The code is in its own **private** repository, https://github.com/bakipakilaki-cpu/DriversOfRace (folder `DriversOfRace`,
which this repository ignores). Never put its code or unlocked files here: this repository is public.

1. Raise the version in `DriversOfRace/project.godot` and `export_presets.cfg`, commit, tag `vX.Y.Z` and push the tag there.
   Its robot builds the three zips into a release that only the owner sees.
2. `cd DriversOfRace && node publish/publish.mjs X.Y.Z` locks the zips and puts them here as release `dor-vX.Y.Z`
   (never "Latest"). The key is in the accounts database, `downloads/drivers-of-race`; only owners of the game can read it,
   and the PB Studios App (1.3 or newer) uses it while installing. Keep that key: without it no player can install.
3. Set the version in `Website/src/data/games.json`, `cd Website && npm run deploy`, commit `App/src/catalog.fallback.json`.

The price is in two places: `Website/src/data/games.json` (what the pages show) and the database, `catalog/drivers-of-race`
(what players really pay). Prices of the cars and Coin packs are in the database, `shop/drivers-of-race`; a new pack also
needs its amount in `DriversOfRace/scripts/autoload/garage.gd` (`PACKS`).

## MOUYSU (a paid game)

The code is in the folder `Mouysu`, which has its own git and which this repository ignores. Never put its code or unlocked
files here: this repository is public.

1. Raise the version, run the tests, export and run `node publish/publish.mjs X.Y.Z`. All steps are in `Mouysu/README.md`.
   It locks the three builds and puts them here as release `mouysu-vX.Y.Z` (never "Latest"). The key is in the accounts
   database, `downloads/mouysu`. Keep it: without it no player can install.
2. Set the version in `Website/src/data/games.json`, `cd Website && GITHUB_TOKEN=$(gh auth token) npm run deploy`, commit
   `App/src/catalog.fallback.json`.

What players pay is in the database, `catalog/mouysu`; the packs of game money are in `shop/mouysu` (a copy is in
`Accounts/shop.json`). How much game money a pack gives is in `Mouysu/src/net/cloud.gd` (`PACKS`).

### The free MOUYSU Demo

An open download with its own page (`mouysu-demo`) and release tag `mouysu-demo-vX.Y.Z` (never "Latest"). In the private folder `Mouysu`:
`zsh publish/demo.sh <work folder> build`, then `upload` (into a draft), then `open`. `tools/demo.py` takes everything that
belongs to the paid game out of a copy, so never put any other open build of MOUYSU here. Then set the version in `games.json`
and deploy the website.

## Impostor In The Sky (a free online game)

The game is in `Impostor In The Sky/`. Its releases have the tag `iits-vX.Y.Z` and are never "Latest" (that is always Run For Life I).

1. If the room rules changed, publish the database rules first (see `Accounts/README.md`), then a new app if the app changed.
2. Set the version in `Impostor In The Sky/project.godot`, `export_presets.cfg` (three places) and `Website/src/data/games.json`.
   Players can only play together with the same version.
3. Run the tests in `Impostor In The Sky/README.md`, commit and push.
4. Export the three presets and zip them as `ImpostorInTheSky-Windows.zip`, `-macOS.zip` and `-Linux.zip`, each with `LICENSES.txt`
   (files at the top of the zip, the macOS export is already a zip). Then:

   ```bash
   gh release create iits-vX.Y.Z --target main --latest=false --title "Impostor In The Sky X.Y.Z" ImpostorInTheSky-*.zip
   ```

5. `cd Website && GITHUB_TOKEN=$(gh auth token) npm run deploy`, then commit `App/src/catalog.fallback.json`.

## The first release, for reference

1. Update the version in `Run For Life I/export_presets.cfg` (`application/file_version`, `application/product_version`,
   `application/short_version`) if you want it shown in the files.
2. Commit and push the game for the first time:

   ```bash
   git add -A
   git commit -m "Run For Life I v1.0.0"
   git push -u origin main
   ```

3. Tag the version. This starts the build on GitHub:

   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```

   GitHub Actions installs Godot 4.7.2, exports the game for **Windows, Linux and macOS** and publishes a
   release with three files: `RunForLife-Windows.zip`, `RunForLife-Linux.zip`, `RunForLife-macOS.zip`.
   Watch it under the repository's **Actions** tab (about 15–30 minutes).

4. The website's download buttons switch on by themselves as soon as the release exists
   (they link to `releases/latest/download/...`). To also update the text search engines see, edit
   `Website/src/data/games.json`:

   ```json
   "status": "released",
   "version": "1.0.0",
   "releaseDate": "2027-01-15",
   ```

   and publish the site:

   ```bash
   cd Website && npm run deploy
   ```

## Later versions

Push your changes, then tag the next version (`v1.0.1`, `v1.1.0`, …). The same three file names are used
every time, so the website always offers the newest one.

## Notes

* The macOS build is ad-hoc signed, not notarized: players right-click → **Open** the first time.
  Windows SmartScreen may ask players to click **More info → Run anyway**. The game page explains both.
* The workflow turns on *Import ETC2 ASTC* in `project.godot` only inside the build (needed for Apple
  silicon Macs). You can also turn it on in **Project Settings → Rendering → Textures** to build Macs locally.
* `Run For Life I/assets/source/` (Blender base meshes, ~95 MB) is in `.gitignore`; it is only needed by `tools/build_characters.py`.

## The PB Studios app

The desktop app (store, installer, updater and trophies for every PB Studios game) lives in `App/`
(Electron). It is released from the same repository with its own tags, `app-vX.Y.Z`, so it never
replaces the game as the "Latest" release.

1. Raise `"version"` in `App/package.json` (for example `1.0.1`) and commit.
2. Tag and push:

   ```bash
   git tag app-v1.0.1
   git push origin main app-v1.0.1
   ```

   `.github/workflows/app.yml` builds on macOS, Windows and Linux and publishes the release with
   `PB-Studios-macOS.dmg`, `PB-Studios-macOS.zip`, `PB-Studios-Windows-Setup.exe`,
   `PB-Studios-Linux.AppImage` and `PB-Studios-Linux.deb` (about 10 minutes).
3. Every copy of the app sees the new release and shows **Update and restart**.
4. Publish the site so its /app/ page and `api/catalog.json` show the new version: `cd Website && npm run deploy`.

New games, versions and trophies need no app release: the app reads `https://pbstudios.web.app/api/catalog.json`
(built from `Website/src/data/games.json`) and each game's GitHub releases. Trophies are rules over the
game's save files, listed under `"trophies"` in `games.json`.
The app finds the save files with `"detect"`: `userData` for Godot's own folder, or (app 1.4 or newer) `userDir` for a game
with its own folder name. Check every trophy with `cd App && npm run test:trophies` after the site is built.

Try the app locally with `cd App && npm install && npm start`.

### Counting real downloads

The Downloads tab on `/admin/` counts accounts that have each game. Bought games are in `library/` already; app 1.4.5 or newer
also puts installed free games there, but only if the game is in the database `catalog/` with price 0 (admin page, Games, Add a game).
Accounts listed in the database under `notPlayers/<uid>: true` are left out.
Next to it are first downloads on the website without an account (`realDownloads/`), never updates. For those a new game must be
added to `COUNTED` in `Accounts/rules/build-rules.mjs`, then `cd Accounts && npm run deploy:rules`.

### Signing the app (no more warnings)

Without certificates the app is signed ad hoc: macOS says it cannot check the app for malicious software and
Windows SmartScreen asks people to click *More info → Run anyway*. Until it is signed, the website offers
one-command installs that skip those warnings (`Website/src/install/install.sh` and `install.ps1`, served at
`pbstudios.web.app/install.sh` and `/install.ps1`). They download the newest app from GitHub and check its SHA-256.

**macOS** (Apple Developer Program, 99 USD a year). Add these repository secrets under
*Settings → Secrets and variables → Actions*. The next `app-v*` build then signs with Developer ID, notarizes the
app and the .dmg with Apple and staples the tickets (`App/scripts/build-mac.sh`):

| Secret | What |
|---|---|
| `MAC_CERT_P12_BASE64` | *Developer ID Application* certificate exported from Keychain Access as .p12, then `base64 -i cert.p12` |
| `MAC_CERT_PASSWORD` | the password you gave the .p12 |
| `APPLE_API_KEY_BASE64` | App Store Connect → Users and Access → Integrations → API key (.p8), then `base64 -i AuthKey_XXXX.p8` |
| `APPLE_API_KEY_ID` | that key's Key ID |
| `APPLE_API_ISSUER` | the Issuer ID shown above the keys |

**Windows** needs a code signing certificate from a cloud signing service (new certificates can no longer be
exported as files), for example Azure Artifact Signing, SSL.com eSigner or Certum SimplySign. Even when signed,
SmartScreen keeps warning until enough people have downloaded the app. Each service has its own GitHub Actions
step, so the workflow gets wired to the one you pick.
