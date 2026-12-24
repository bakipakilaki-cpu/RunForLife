#!/bin/zsh
# Dvoklik: snima nove glasove za RunForLife I (oko 30-40 min). Mozes da zatvoris prozor bilo kad,
# sledeci put nastavlja gde je stao. Pokreni kad ne koristis racunar.
cd "$(dirname "$0")"
nice -n 19 ~/.cache/runforlife_tts/cb_venv/bin/python tools/make_voices_chatterbox.py 2>&1 | grep --line-buffered -E "lines|^  [0-9]|done|Godot|Error|Traceback"
echo
echo "Gotovo. Mozes da zatvoris ovaj prozor."
