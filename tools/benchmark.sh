#!/usr/bin/env bash
# Compara os três renderizadores no hardware real (Radeon 680M / Linux Mint).
# Uso: ./tools/benchmark.sh /caminho/para/Godot_v4.7.2-stable_linux.x86_64
set -e
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
for method in mobile forward_plus gl_compatibility; do
  for n in 10 30 60; do
    echo "== $method com $n combatentes"
    "$GODOT" --path . --resolution 1366x768 --rendering-method "$method" --script res://tools/benchmark.gd -- "$n" 20 | grep -E "BENCHMARK|salvo"
  done
done
