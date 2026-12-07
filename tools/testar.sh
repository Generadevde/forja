#!/usr/bin/env bash
# Roda a suíte de testes headless. Uso: ./tools/testar.sh /caminho/para/godot [filtro]
# Falha também quando aparece SCRIPT ERROR: um erro de script interrompe o teste no meio e o
# executor (GDScript) não consegue contá-lo como falha sozinho.
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1
out=$("$GODOT" --headless --path . --script res://tests/run_tests.gd -- "${2:-}" 2>&1)
code=$?
echo "$out"
if echo "$out" | grep -q "SCRIPT ERROR"; then
	echo "ERRO: houve SCRIPT ERROR durante os testes (veja acima)." >&2
	exit 1
fi
exit $code
