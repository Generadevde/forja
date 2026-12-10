# Rastreabilidade — Anexo mestre de expansão (rev. 1.0, 07/12/2026)

Fonte: `docs/especificacoes/anexo_mestre_expansao.md` (cópia literal do anexo). Registrado como **referência de expansão**: o roteiro atual continua (itens → evolução → NPCs autônomos → simulação distante), e cada parte do anexo entra quando chegar a fase correspondente (seção 18 do anexo).

Estados: **D** = implementado e testado • **C** = parcial (existe e funciona em parte) • **A/B** = previsto, ainda ausente • **F** = bloqueado por dependência • **E** = patch depois da 1.0. "Teste" aponta o teste automatizado que comprova o que existe; sem teste = não comprovado.

Revisado contra o código em 07/12/2026, versão 0.2.7.

| Seção | Requisito (resumo) | Onde está hoje | Estado | Depende de | Fase | Teste / aceitação |
|---|---|---|---|---|---|---|
| 00 | Matriz requisito→módulo→estado | este arquivo | D | — | agora | — |
| 01 | Modos transversais (criador, jogador, espectador, diretor, laboratório) | `main_menu.gd`, arena (F2 espectador), laboratório | C | — | 6 | T18 |
| 01 | Tela inicial (continuar, jogar, criar, universos, biblioteca, ECO, atualizações) | menu: Jogar/Criar/Biblioteca/Config/⟳ | C (sem ECO, sem "Universos") | ECO, universos múltiplos | 6 | — |
| 01 | "Testar agora" em todas as oficinas, em cópia | Forja de Poderes, Eventos, Grafo (bancada), **Oficina de Objetos** | C (falta Personagem, Regras) | — | 3 | test_oficina_objetos |
| 01 | Definição × instância; editar definição não sobrescreve instâncias | itens: exemplar com estado próprio | C (só itens) | — | 5 | test_itens* |
| 01 | Experiências (batalha, cerco, torneio, sobrevivência, campanha, aventura) | gerador de confrontos: batalha, torneio, chefe, sobrevivência; acontecimentos | C | — | 2/5 | test_procedural*, test_eventos |
| 02 | Editor de mundo, gerador de mundos, exploração, viagens, dimensões | arenas geradas por bioma | A | Fase 4 | 4 | T16 |
| 03 | Construção modular, bases, destruição persistente | — (destruição não visual: P-024) | A | Fase 4 | 4 | T14, T15 |
| 04 | Oficina corporal | Forja de Personagem (proporções, cores) | C | esqueleto (Fase 3) | 3 | — |
| 04.1 | Origem AUTORAL/GERADO/POPULAÇÃO/TESTE; esconder exemplos; universo vazio | `DefTypes.origin_of`, `ContentRegistry.listed/remove_test_content/ids_in_saves`, `UniverseSession.create_empty/add_region/remove_demo`; Biblioteca e Universo vivo | D (0.3.3) | — | 5 | T01: test_canone |
| 04.1 | Gerador narrativo de heróis com aprovação | `HeroSheetGenerator` + `content/procgen/biografias.json` + tela Gerador de personagens | D (0.3.4; sem IA local de prosa, P-115) | — | 5 | T02: test_gerador_narrativo |
| 05 | Capacidade/verbos, radial, favoritos | PowerCompiler/VM, roda, aplicações | D | — | 2 | test_operacoes, test_arquetipos |
| 05 | InteractionRule (frio+água, calor+gelo…) | estados do universo com cancelamentos | C | regras de material | 5 | test_regras_universo |
| 05 | Confronto de manifestações | massas colidem/redirecionam | C | regras de interação | 5 | T08 |
| 05 | Herói que congela o chão ao andar | — (gatilho por deslocamento falta) | A | operação térmica/material | 5 | T07 |
| 06 | Combate físico (socos/chutes/agarrões/bloqueio) | golpe em combo de 3, esquiva; armas e escudo (0.2.6) | C | animação (Fase 3) | 3 | test_combat, test_itens_b |
| 06 | Estilos de combate como perfis | IA genérica com agressividade/cautela | C | — | 5 | test_ia_* |
| 06 | Companheiros, ordens, troca de controle | Tab troca de personagem; aliados com papel | C | — | 5 | T09 |
| 07 | Itens: exemplares, posse única, transações | ItemSystem | D | — | 3 | test_itens (400 operações) |
| 07 | Oficina visual de itens | **Oficina de Objetos** (peças, pontos, propriedades, uso, poderes, gatilhos, regras) | C (sem GLB, sem gizmo 3D, sem miniatura) | — | 3 | test_oficina_objetos |
| 07 | Itens concedem/armazenam poderes, gatilhos, vínculo, retorno, indestrutível | ItemSystem Etapa C | D | — | 3 | test_itens_c |
| 07 | Inventário configurável e tela | bolsa por regra + tela (I) | C (sem arrastar, sem pilhas) | — | 3 | test_itens_b |
| 07 | Vilg volta só perto da armadura | item + `proximidade_tag` | D | — | 3 | test_caso_a, test_vilg_returns_only_near_armor |
| 07 | Itens conscientes, múltiplas formas | — | A | IA de objetos | 5 | — |
| 07 | Crafting por receitas | — | A (opcional) | — | 5+ | — |
| 08 | Evolução, curvas, treino, maestria, técnicas | — | A | Etapa D do cap. 32 | próximo | T12 |
| 08 | NPCs evoluem sozinhos; simulação distante | — | A | Etapas E/F | depois | T13 |
| 09 | Relato de teste real (combate travado, dois botões, lança, físico, bots perfeitos) | registrado em PROBLEMAS P-082…P-087 | registrado, não reproduzido | build do proprietário | refinamento | T03–T06 |
| 10 | Universo compartilhado, região-vitrine densa | — | A | Fase 4 | 4–6 | T16 |
| 11 | Forja de Eventos completa (formulários, timeline) | Forja de Eventos (formulário + JSON validado) | C | formulários de ações (já existem para itens) | 5 | test_eventos, test_editores_dados |
| 11 | Ameaça e reação; eventos espontâneos por objetivos | diretor, civis, oportunistas, gerador de eventos | C | objetivos de NPC | 5 | test_eventos |
| 12 | Diálogo estruturado, organizações, reputação | organizações com prestígio pelos feitos (0.8.6); diálogo estruturado ainda não | P | — | 5 | test_organizacoes |
| 13 | ECO (comunidade simulada offline) | — | A/E | fatos do diretor (cronologia já existe) | após 1.0 | T19–T21 |
| 14 | Direção artística low poly | provisório de propósito (cap. 29) | C | Fase 3 | 3 / patch | T22 |
| 15 | Modos simples/avançado/especialista, ajuda, tutoriais | seletor de modo, central de ajuda F1, formulários | C (sem tutoriais interativos) | — | G | T23 |
| 16 | Veículos, espécies, medicina, furtividade, fusão, governos | — | E | — | após 1.0 | — |
| 17 | Atualização por botão, backup, desfazer | ForjaUpdater | C (sem hash/assinatura; não remove arquivos apagados: P-051) | — | 7 | test_atualizador, T25 |
| 17 | GitHub Releases, CI | repositório público do usuário; pacote Linux local | C | autorização para publicar releases | 7 | — |
| 19 | Matriz T01–T26 | — | nenhum executado como bateria | — | por fase | — |

## Conflitos com o que já existe (para decidir depois, sem mudar agora)
- **Exemplos no universo** (04.1): resolvido na 0.3.3 — exemplos escondidos por padrão, universo vazio, origem por definição e instância, remoção segura de fixtures (test_canone).
- **Controles** (09.3): o perfil atual usa clique esquerdo para golpe/lançar e direito para o verbo ativo. O anexo propõe outro perfil. Antes de mudar: documentar o significado atual dos dois botões (está na ajuda F1 da arena) e reproduzir o relato.
- **Itens no Laboratório**: 11 itens de exemplo aparecem no laboratório; são "TESTE" no sentido do anexo, não cânone.
