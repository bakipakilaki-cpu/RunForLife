#!/bin/sh
# Installs the PB Studios app on macOS or Linux.
#
#   curl -fsSL https://pbstudios.web.app/install.sh | sh
#
# It downloads the newest app from GitHub, checks its SHA-256, puts it in your
# Applications folder (macOS) or ~/.local/share/pb-studios (Linux) and opens it.
set -eu

SITE="https://pbstudios.web.app"
REPO="bakipakilaki-cpu/RunForLife"
say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { printf 'PB Studios: %s\n' "$*" >&2; exit 1; }

case "$(uname -s)" in
  Darwin) OS=macos; ASSET="PB-Studios-macOS.zip" ;;
  Linux)  OS=linux; ASSET="PB-Studios-Linux.AppImage"
          [ "$(uname -m)" = "x86_64" ] || die "the Linux app needs a 64-bit Intel or AMD computer (x86_64)." ;;
  *)      die "use install.ps1 on Windows: irm $SITE/install.ps1 | iex" ;;
esac
command -v curl >/dev/null 2>&1 || die "curl is needed."

say "PB Studios: finding the newest version…"
VER="$(curl -fsSL "$SITE/api/catalog.json" | sed -n 's/.*"latest": *"\([0-9][0-9.]*\)".*/\1/p' | head -1)"
[ -n "$VER" ] || die "could not reach $SITE. Check your internet connection."
TAG="app-v$VER"
URL="https://github.com/$REPO/releases/download/$TAG/$ASSET"

# The file's checksum, as GitHub lists it for the release.
SUM="$(curl -fsSL -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPO/releases/tags/$TAG" 2>/dev/null \
  | awk -v n="\"$ASSET\"" 'index($0, "\"name\": " n) { f = 1 } f && /"digest"/ { sub(/.*sha256:/, ""); sub(/".*/, ""); print; exit }' || true)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
say "Downloading PB Studios $VER…"
curl -fL --progress-bar -o "$TMP/$ASSET" "$URL" || die "the download failed."

if [ -n "$SUM" ]; then
  if command -v shasum >/dev/null 2>&1; then GOT="$(shasum -a 256 "$TMP/$ASSET" | cut -d' ' -f1)"
  else GOT="$(sha256sum "$TMP/$ASSET" | cut -d' ' -f1)"; fi
  [ "$GOT" = "$SUM" ] || die "the downloaded file is damaged (checksum does not match). Please try again."
  say "Checksum OK."
fi

if [ "$OS" = macos ]; then
  DEST="/Applications"
  [ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
  ditto -x -k "$TMP/$ASSET" "$TMP/app"
  NEW="$(find "$TMP/app" -maxdepth 1 -name '*.app' | head -1)"
  [ -n "$NEW" ] || die "the download did not contain the app."
  osascript -e 'tell application id "rs.pbstudios.app" to quit' >/dev/null 2>&1 || true
  # First install only: one anonymous +1 for the download counter.
  [ -e "$DEST/PB Studios.app" ] || curl -fsS -m 10 -X PUT -d '{".sv":{"increment":1}}' "https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app/realDownloads/app/$OS.json" >/dev/null 2>&1 || true
  rm -rf "$DEST/PB Studios.app"
  ditto "$NEW" "$DEST/PB Studios.app"
  say "Installed in $DEST/PB Studios.app"
  open "$DEST/PB Studios.app"
else
  DEST="${XDG_DATA_HOME:-$HOME/.local/share}/pb-studios"
  mkdir -p "$DEST"
  [ -e "$DEST/PB-Studios.AppImage" ] || curl -fsS -m 10 -X PUT -d '{".sv":{"increment":1}}' "https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app/realDownloads/app/$OS.json" >/dev/null 2>&1 || true
  install -m 755 "$TMP/$ASSET" "$DEST/PB-Studios.AppImage"
  say "Installed in $DEST/PB-Studios.AppImage"
  # The app adds itself to your app menu the first time it starts.
  nohup "$DEST/PB-Studios.AppImage" >/dev/null 2>&1 &
  say "If it does not open, install FUSE 2 (Ubuntu: sudo apt install libfuse2) and run it again."
fi
say "Done. Enjoy!"
