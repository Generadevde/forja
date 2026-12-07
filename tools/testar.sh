#!/usr/bin/env bash
# Roda a suíte de testes headless. Uso: ./tools/testar.sh /caminho/para/godot [filtro]
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --script res://tests/run_tests.gd -- "${2:-}"
