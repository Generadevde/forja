#!/usr/bin/env bash
# Monta a FORJA portátil para Linux: motor Godot + jogo já importado + lançador.
# Uso: ./tools/empacotar_linux.sh /caminho/para/Godot_v4.7.2-stable_linux.x86_64 [pasta_saida]
# O jogo fica como pasta (não .pck) para o botão ⟳ Atualizar continuar funcionando.
set -euo pipefail
GODOT="${1:?informe o binário do Godot 4.7.2}"
OUT="${2:-build}"
cd "$(dirname "$0")/.."
VER=$(python3 -c "import json;print(json.load(open('versao.json'))['versao'])")
DEST="$OUT/FORJA"
rm -rf "$DEST" && mkdir -p "$DEST/motor" "$DEST/jogo"
git archive HEAD | tar -x -C "$DEST/jogo"
cp "$GODOT" "$DEST/motor/godot" && chmod +x "$DEST/motor/godot"
"$DEST/motor/godot" --headless --path "$DEST/jogo" --import >/dev/null 2>&1 || true
cat > "$DEST/forja.sh" <<'L'
#!/usr/bin/env bash
# Abre a FORJA. Na primeira vez (ou depois de atualizar) prepara os arquivos.
cd "$(dirname "$(readlink -f "$0")")"
chmod +x motor/godot 2>/dev/null || true
if [ ! -f jogo/.godot/global_script_class_cache.cfg ]; then
  ./motor/godot --headless --path ./jogo --import >/dev/null 2>&1
fi
exec ./motor/godot --path ./jogo "$@"
L
cat > "$DEST/instalar_atalho.sh" <<'L'
#!/usr/bin/env bash
# Cria o atalho "FORJA" no menu de aplicativos (Linux Mint, Ubuntu…).
DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/forja.desktop" <<D
[Desktop Entry]
Type=Application
Name=FORJA
Comment=Simulador de Universos
Exec="$DIR/forja.sh"
Icon=$DIR/jogo/icon.svg
Terminal=false
Categories=Game;
D
chmod +x "$HOME/.local/share/applications/forja.desktop"
echo "Atalho criado: procure FORJA no menu."
L
cat > "$DEST/LEIA-ME.txt" <<L
FORJA $VER — versão portátil para Linux

ABRIR
  Dê dois cliques em forja.sh (se perguntar, escolha "Executar").
  Ou no terminal:  ./forja.sh

ATALHO NO MENU (opcional)
  Rode uma vez:  ./instalar_atalho.sh

ATUALIZAR
  No menu da FORJA, botão ⟳ → Procurar atualização → Baixar e instalar → Reiniciar agora.
  Os arquivos novos entram na pasta "jogo". Dá para desfazer na mesma tela.

SUAS CRIAÇÕES
  Ficam em ~/.local/share/godot/app_userdata/FORJA/ (fora desta pasta).
  Apagar ou trocar esta pasta não apaga personagens, poderes, saves nem a cronologia.

SE NÃO ABRIR
  No terminal, dentro desta pasta:  chmod +x forja.sh instalar_atalho.sh motor/godot
  e depois ./forja.sh

Conteúdo: motor/ (Godot 4.7.2, licença MIT), jogo/ (a FORJA), forja.sh (lançador).
L
chmod +x "$DEST/forja.sh" "$DEST/instalar_atalho.sh"
tar -C "$OUT" -czf "$OUT/FORJA_${VER}_linux.tar.gz" FORJA
echo "$OUT/FORJA_${VER}_linux.tar.gz"
