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
| test_procgen | Fase 2: 40 arquétipos gerados válidos com ≥3 aplicações e enxertos reproduzíveis; 10 seeds consecutivas (emboscada, torneio, chefe em fases…) válidas, com aliados por papel e engajamento simulado; torneio chama o próximo; chefe muda de forma a 60% e chama reforços. Fase 1: determinismo por seed; 60 poderes gerados compilam só com verbos existentes; arenas válidas e variadas; arena impossível reprovada; 24 encontros válidos em modos/fontes/escalas/dificuldades; ondas crescentes e reproduzíveis; chefe com artefato (vitória só após destruir); simulação IA×IA engaja; gerado salvo na biblioteca e jogável |
| test_arquetipos | portão dos 10 arquétipos (só dados, ≥3 aplicações, compilam); efeito real de cada aplicação: campos, estados e interações (fogo×gelo, pilhas → congelado), investida sem túnel, teleporte, tempo local, telecinese e massa máxima, invocações (limite por tipo, somem quando o conjurador cai, sacrifício), metamorfose com frações preservadas, cópia sem recursão e expiração, portais, cura/dreno/passivo/último recurso, retorno de 3 s só do próprio corpo; IA joga cada arquétipo |
| test_eventos | evento base válido e duplicável; etapas, ramos por variável, paralelas e desfecho; gatilho de morte e encadeamento; consequências persistem entre sessões (cronologia, morte permanente, memória, local destruído e reconstrução, variável, relação, agendado); nível resumido para escala interplanetária; cenário de validação do Devorador do início ao fim; eventos gerados válidos, reproduzíveis e surpresa disparando sozinha |
| test_editor_grafo | todos os grafos base abrem no editor e compilam para a mesma IR; ligar/desligar com checagem de tipo e de fluxo, valor fixo e @parâmetro, desfazer/refazer, remover nó sem ligações órfãs, duplicar; erros e avisos por nó; bancada roda o grafo e mostra trace, dano e estado, e reflete a edição; conteúdo base somente leitura e cópia salva com posições |
| test_editores_dados | regras do universo: regra aninhada, estado novo com modificador, dano contínuo, impedimento, pilhas e cancelamento; erros de referência apontados; remover estado limpa referências; universo salvo vale no mundo. Formulário de eventos: modelo em branco jogável, entidade inexistente, papel sem participante, ação desconhecida, JSON quebrado, etapas e saídas, desfecho do tempo; evento do formulário roda; vocabulário do motor implementado |
| test_ajuda | todo nó/ação/condição/gatilho/tela tem explicação; exemplos das ações e condições passam na validação do formulário; busca por nome e finalidade (empurrar, voltar no tempo, congelar…); toda mensagem real dos validadores tem "como corrigir" |
| test_itens | Etapa A: ids únicos, pegar/soltar/arremessar/consumir/entregar, recusas sem efeito colateral (longe, pesado, já carregado, consumido), superforça, propriedades compartilhadas e destruição, história, 400 operações aleatórias de jogador e NPC (agora também equipar, guardar, retirar, bolsa/mão) mantendo invariantes e sem bônus de item sobrando, snapshot com itens na mão/no chão sem corpos duplicados, portador que sai de cena deixa cair |
| test_itens_b | Etapa B: equipar 25× sem acumular bônus, região ocupada recusada, soltar remove bônus, objeto sem anatomia; regras de bolsa (espaços com mãos primeiro, mochila +6, "nenhum", peso, dimensional não pesa); recipientes (em si mesmo e ciclo recusados, massa com conteúdo, baú destruído derrama, aninhamento após carregar); espada aumenta dano e gasta; escudo bloqueia pela frente e não por trás, quebra e sai da mão; Caso A completo com salvar/carregar; botões da tela de inventário fazem a ação real |
| test_itens_c | Etapa C: poder do cajado gasta a reserva do CAJADO (não a de quem segura), some na bolsa, reserva recarrega guardada, entregar passa o MESMO poder, 30 ciclos sem duplicar; poder de item salva e carrega (verbo e reserva); amuleto salva uma vez da queda; martelo recusa vilão, indestrutível, volta ao dono; onda de choque ao acertar com recarga; escudo-espelho guarda carga ao bloquear e libera ao usar; lâmina fere quem não é vilão; gatilhos ao_criar/ao_pegar/ao_soltar/intervalo com condição/ao_aproximar; artefatos base válidos |
| test_oficina_objetos | Oficina: peças, encaixe, tamanho nunca zero, duplicar/remover/ordem/grupo, desfazer e refazer exatos, apoiar no chão, corpo físico pelas peças, caixa com rotação e espelho; propriedade inventada com chave limpa; validação (massa, poder inexistente, aproximar sem alvo, condição aninhada); ida e volta de todos os itens base; modelo vira cópia nova; item feito só pela oficina funciona no mundo (vínculo, gatilho, poder, equipar); formulários de ação/condição pertencem ao vocabulário do motor |
| test_teclas | trocas de tecla, entradas inválidas, conflitos, aplicação e restauração no InputMap, rótulos em português |
| test_acceptance | critério 1 (personagem + poder novos → salvar → reabrir → jogar) e desempenho da simulação com 40 combatentes |

Critério 4 (exportar/importar com dependências) está em `test_core::test_package_export_import`. Critério 5 (nenhuma função anunciada sem estar pronta) é garantido na interface: itens futuros aparecem desabilitados com a fase.

## Último resultado
Ver `tests/ultimo_resultado.txt` (gerado a cada execução).
