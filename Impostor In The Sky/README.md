# Impostor In The Sky

A free online game for 4 to 8 friends, made with Godot 4.7. No ads and nothing for sale.
/ Besplatna igra za 4 do 8 prijatelja.

**Early version 0.5: whole rounds with computer players, in a realistic town.** Roles, 8 jobs, 3 sabotages, meetings with
votes, ghosts, an end screen, computer players and practice, with sounds and music, in English and Serbian. A round needs
at least 4 players; computer players count.

## How playing together works

* The player signs in in the **PB Studios app** and starts the game there. The game gets `PBS_LINK=port:secret` and talks
  only to the app on the same computer. It never sees a password, a login token or an email.
* The player who makes the room is the **host**. Everyone connects directly to that computer (WebRTC). Players never
  connect to each other, only to the host.
* The database only introduces two computers to each other. The game asks nothing from it while a round is played.
* Some internet connections cannot reach each other, because we use no paid relay server. Then the game says "Could not
  connect". It counts how often that happens in `user://connections.cfg` and shows the numbers in the menu.

## Computer players and practice

* Computer players take the empty places when the host starts a round (a room setting). They have a robot sign by their
  name. They run on the host's computer (`scripts/round/bots.gd`), but each one gets only what a real player in its place
  would get, and the same checks decide what it may do (`scripts/round/robot.gd`).
* **Practise** in the menu needs no app, no account and no internet. It sends nothing and does not count for trophies.
  An online round counts when at least two real players are in it.
* The wait between two catches depends on the group (`FAIR` in `scripts/round/logic.gd`), so that both sides win about
  half of the rounds between computer players. It is not measured with real people yet.

## The town

* `scripts/bake/` builds the town (houses, islands, stalls, machines) from photo textures and saves it as
  `assets/world/town.scn`. After a change: `godot --headless --path . -s scripts/bake/bake.gd`
* `Harbor.can_stand()` in `scripts/world/harbor.gd` is the one truth about where a player may be. New big things in the
  town need a place in `PROPS` there too.
* The picture is Low, Normal or High (`scripts/world/look.gd`). Computers without a strong graphics card start with Low.
* Tests without a screen use simple gray boxes, so they stay fast. `-- --look` builds the real town in them too.

## Sounds, languages and keys

* `tools/make_sounds.py` makes every sound and the music from nothing (it uses the sound maths of Run For Life I and
  ffmpeg). `python3 tools/make_sounds.py bell` makes only one. How loud each one is: `LOUD` in `scripts/autoload/sound.gd`.
* `scripts/world/ears.gd` decides what a player hears in a round. It knows only what that player may know anyway, so nobody
  can hear who the Impostor is. New sounds must keep it like that.
* The scripts are in English and `scripts/autoload/words.gd` has the Serbian. After a new text: `python3 tools/check_texts.py`.
  Names of players must fit in any sentence without changing, so write "Uhvati: Mila", not "Uhvati Milu".
* Keys and controller buttons are in `scripts/autoload/keys.gd`. In a text write `{use}` and not the letter E.
* All settings are in `user://settings.cfg`. Tests never read or change that file.

## Good to know

* **A cheating host is possible.** The host's computer decides everything and knows the roles. A guest with a changed
  game cannot jump, walk too fast, catch from far, vote twice or see another player's role: the host checks everything and tells each player
  only what that player may know. Play with people you trust.
* Players in one room could technically find out each other's internet address (IP). The game says this once.
* There is no typing and no voice. Rooms are found only with their number.

## Trophies

The game counts what the player did in `user://save_1.json` (`scripts/autoload/record.gd`), only on this computer. The PB
Studios app (1.4 or newer) reads it and gives the 18 trophies in `Website/src/data/games.json`.

## Test it (no windows)

```bash
cd "Impostor In The Sky" && godot --headless --path . --import
```

```bash
cd Accounts && GAME="$PWD/../Impostor In The Sky" npm run test:rooms
```

The second one starts local copies of the database, one host and seven players. `PART=game` runs only the games and
`PART=ends` only the rooms that end badly. `godot --headless --path . -- --test=screens` checks that every menu fits (also with `--lang=sr` and `--big`),
`--test=options` tries own keys, the language and the sounds, `--test=jobs` does every small job, and `--test=practice --role=crew` (or `impostor`) plays a practice round. More tests:

* `godot --headless --path . -s scripts/test/rounds.gd -- --rounds=100`: whole rounds without a network, and cheating.
  Luck moves one run by about 5 wins, so run it a few times before you change the balance
* `PLAYERS=3` before `npm run test:rooms`: three real games and five computer players
* `PLAYERS=6 LEAVE=play,talk:rudely,vote` before `npm run test:rooms`: players leave in the middle
* `DELAY=150 LOSS=0.03` before `npm run test:rooms`: slow internet that loses packets
* `cd App && GAME="$PWD/../Impostor In The Sky" node scripts/test-trophies.js test-build/game.json`: the trophies

## Test copies for a friend

"PB Studios Test" is a separate app with this game packed inside. It has its own data, no updates, and never touches the
real PB Studios app. Export the game with the three presets into `App/dist-test/game/{win,linux,mac}` (unpack the macOS
zip), then run `node scripts/build-test.js win` (or `linux`, `mac`) in `App`. Both players need the same game version.

The exported game has no self-tests (`exclude_filter` in the presets). How to release it: `RELEASING.md`.

## Parts made by others

* [webrtc-native](https://github.com/godotengine/webrtc-native) 1.2.2, the official Godot plugin, in `addons/webrtc_native`
  with its licenses. Only the parts for Windows, macOS and Linux are here.
* People and their movements: [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox), MIT license,
  changed for this game (coat, cap, goggles, scarf).
* Photo textures, small models and the sky: [Poly Haven](https://polyhaven.com), CC0.
