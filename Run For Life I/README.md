# RUN FOR LIFE I — Escape the Veil

A third-person horror action game made with Godot 4.7. A father (Vuk with the mace, or
Stefan with the Sword of Light) and his son Luka (slingshot) are pulled through a portal
into the Veil and must fight their way out through the Black Mine, the Weeping Caves, the
Bone Hollow and the Veil Gate.

## Download
Free for Windows, macOS and Linux: **https://pbstudios.web.app/games/run-for-life/**
(or the latest release on GitHub). Unzip and play, no Godot needed.

## Play from the source
* **macOS:** double-click `Play RunForLife.command`
* **Windows:** `play_windows.bat`
* **Linux:** `./play_linux.sh`

(Each one runs the project with Godot 4.7.)

## Controls
| Action | Controller (Xbox / PlayStation) | Keyboard + mouse |
|---|---|---|
| Move / camera | Left stick / right stick | WASD / mouse |
| Light attack | RB / R1 | Left mouse |
| Heavy attack | RT / R2 | Right mouse |
| Dodge roll | B / Circle | Shift |
| Block (tap just before a hit = parry) | LB / L1 | Q |
| Jump / climb | A / Cross | Space |
| Interact, help Luka up | Y / Triangle | E |
| Luka: shoot this target | X / Square | F |
| Lock on | R3 | Tab |
| Sprint | L3 | Ctrl |
| Hint (one per hour) | Back / Share | H |
| Pause | Start / Options | Esc |

Everything can be rebound in **Settings → Controls**. Menus work with the controller (A = OK, B = back, LB/RB = tabs).

## How it plays
* **Two players:** pick *2 Players* in New Game. The screen splits and the second controller
  plays Luka. Alone, Luka is controlled by the game and follows, helps, and shoots on your command.
* **Mace vs sword:** the mace hits hardest when you jump down onto a monster from a height;
  the Sword of Light hits hardest on the ground, with fast combos.
* **No friendly fire.** You cannot hurt each other or yourselves.
* **Falling down:** if Luka or the father goes down, the other one has a short time to help them up.
  If both are down you return to the last shrine (checkpoint).
* **Shrines** save the game, heal you, and sell upgrades for the coins dropped by monsters.
* **Puzzles** open the iron gates: lamps, levers that only Luka can reach, runes and statues.
* **Bosses:** the Foreman, the Weeper and the Hollow Warden, each with a pack of smaller monsters.
* **Monsters:** ghouls, diggers that burrow under you, crawlers, drips that drop from the ceiling,
  shades that only light can hurt, and spitters that keep their distance and spit acid.
* **Abilities** (bought once at a shrine): Luka's burning stones, the father's ground slam
  (hold the heavy attack to charge it) and a herb pouch for one more healing herb.
* **Notes:** ten pages left behind by the people the Veil took. Found notes stay in *Stories & Notes*.
* **The end:** a screen with your journey (time, monsters, falls, parries, coins, notes), then
  **New Game+**: keep your upgrades and abilities, two more upgrade levels open, the monsters get stronger.
* **Settings:** game (difficulty, subtitles, spoken voices, hints, camera shake and sensitivity, vibration),
  controls (rebind keyboard and controller), video (fullscreen, V-Sync, quality, render scale, brightness,
  field of view), audio (master, music, effects, voices), saves (3 slots), stories (every cutscene you've seen) and notes.

## Tools
* `tools/make_audio.py` creates all music and sound effects from scratch.
* `tools/make_voices_chatterbox.py` records the father's, Luka's and the narrator's lines (Chatterbox, expressive);
  `tools/make_voices.py` makes the reference voices (Kokoro) and is the fallback.
* `tools/fetch_polyhaven.py` downloads the scanned rock, wood and prop assets (CC0).
* `tools/build_characters.py` builds the characters in Blender.

Credits: scanned assets from Poly Haven (CC0), human base meshes from the Blender Foundation (CC0).
Everything else was made for this game.
