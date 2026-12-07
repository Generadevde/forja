# FORJA — Testes

## Como rodar
```
./tools/testar.sh /caminho/para/Godot_v4.7.2-stable_linux.x86_64          # tudo
./tools/testar.sh /caminho/para/godot procgen                              # só um grupo
```
Saída também em `tests/ultimo_resultado.txt`. Código de saída 1 se algo falhar. Um teste que não executa nenhuma verificação (erro de script) conta como falha.

Verificação de sintaxe de todos os scripts: `godot --headless --path . --script res://tools/check_scripts.gd`.
Capturas de tela automáticas: `xvfb-run godot --path . --rendering-method gl_compatibility --script res://tools/capture.gd -- arena_lab tools/_saida/lab 3`.

## O que cobre
| Arquivo | Cobertura |
|---|---|
| test_core | UUID; escrita atômica, backups, arquivo truncado, checksum, tmp órfão; biblioteca: base válida, salvar/duplicar/excluir com referências, herança e ciclo, pacote exporta/importa/remapeia/rejeita adulteração |
| test_properties | ordem do pipeline, limites, sem teto finito, empilhamento, duração, regen, vínculos, ciclo de vínculos, snapshot, clones independentes |
| test_powers | todo nó do catálogo implementado e documentado; grafos base compilam; compilador rejeita 9 tipos de erro; condensar conserva energia; falha parcial sem energia; 3+ aplicações do mesmo poder (critério 2); orçamento e trace da VM |
| test_combat | CCD a 500 m/s; deduplicação/perfuração; fórmula de dano; golpe revestido; imortal volta; Vilg volta só perto da armadura e não volta com ela destruída; muralha bloqueia; snapshot; IA usa os mesmos verbos (critério 3) |
| test_procgen | determinismo por seed; 60 poderes gerados compilam só com verbos existentes; arenas válidas e variadas; arena impossível reprovada; 24 encontros válidos em modos/fontes/escalas/dificuldades; ondas crescentes e reproduzíveis; chefe com artefato (vitória só após destruir); simulação IA×IA engaja; gerado salvo na biblioteca e jogável |
| test_acceptance | critério 1 (personagem + poder novos → salvar → reabrir → jogar) e desempenho da simulação com 40 combatentes |

Critério 4 (exportar/importar com dependências) está em `test_core::test_package_export_import`. Critério 5 (nenhuma função anunciada sem estar pronta) é garantido na interface: itens futuros aparecem desabilitados com a fase.

## Último resultado
37 testes, 603 verificações, 0 falhas (3563 ms) — Godot 4.7.2-stable (official)
