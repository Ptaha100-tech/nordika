#!/bin/sh
# Собирает версию для браузера в l2/web (нужен Godot 4.4.1 с шаблонами экспорта)
cd "$(dirname "$0")/../client" && rm -f ../web/index.* && ${GODOT:-/opt/godot/Godot_v4.4.1-stable_linux.x86_64} --headless --path . --export-release Web ../web/index.html
