# PB Studios

Everything that makes PB Studios: the game, the website, the app and the accounts.
/ Sve za PB Studios na jednom mestu.

| Folder | What is inside / Šta je unutra |
|---|---|
| [`Run For Life I`](Run%20For%20Life%20I) | **Run For Life I: Escape the Veil** (Godot 4.7). On a Mac, play it with `Play RunForLife.command`. |
| [`Impostor In The Sky`](Impostor%20In%20The%20Sky) | A free online game for up to 8 friends (Godot 4.7). Early version. |
| [`Website`](Website) | https://pbstudios.web.app (English and Serbian) |
| [`App`](App) | The PB Studios app for Windows, macOS and Linux |
| [`Accounts`](Accounts) | Sign-in, friends, credits, the shop and Ko-fi |
| `Upload` | Ready to upload: ads, videos, post texts and the Google files. Only on this computer, not on GitHub. |

## Download

* Game: https://pbstudios.web.app/games/run-for-life/
* App: https://pbstudios.web.app/app/

## Work on it

```bash
cd Website && npm run build      # build the website into Website/dist
cd Website && npm run deploy     # build it and put it online
cd App && npm start              # start the app
cd Accounts && npm test          # test the database rules
```

New versions are explained in [RELEASING.md](RELEASING.md).
