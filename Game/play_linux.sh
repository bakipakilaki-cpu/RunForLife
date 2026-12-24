#!/bin/sh
# Play RunForLife I on Linux (needs Godot 4.7 on PATH as "godot", e.g. flatpak or the official binary)
cd "$(dirname "$0")" && exec godot --path .
