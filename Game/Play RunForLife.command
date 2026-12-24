#!/bin/bash
# Double-click to play RunForLife I on macOS (needs Godot 4.7: brew install --cask godot)
cd "$(dirname "$0")"
for g in godot /opt/homebrew/bin/godot /Applications/Godot.app/Contents/MacOS/Godot; do
	if command -v "$g" >/dev/null 2>&1 || [ -x "$g" ]; then exec "$g" --path . ; fi
done
osascript -e 'display alert "Godot 4.7 is not installed" message "Install it with: brew install --cask godot"'
