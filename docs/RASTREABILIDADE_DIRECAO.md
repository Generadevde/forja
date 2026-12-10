# Rastreabilidade — Pedido de direção v1 (docs/PEDIDO_DIRECAO_v1.md)

Uma linha por código. **Status:** feito (com teste ou captura que prova), parcial (o que falta está dito), não feito.
Atualizado na 0.9.4 (10/12/2026). As etapas seguem a ordem do pedido: a etapa N só começa quando a N−1 passou no critério de aceite, nos testes e na revisão independente.

> As versões 0.9.0 e 0.9.1 foram feitas antes de o pedido chegar, sob o pedido anterior (partes 1–3), e adiantaram partes das Etapas 4, 5 e 6. Nada delas é declarado "feito" antes da vez da etapa e da revisão independente; aqui aparecem como **parcial** com o que existe (DECISIONS 221).

## Etapa 1 — Meu Universo (conferência final da revisão independente feita na 0.9.3/0.9.4: tudo feito, menos o 1:1 em conversa do MU-06, que é da Etapa 4)

Capturas em 1366×768: `docs/capturas/etapa1/` (menu, mapa, agora, regioes, criar, descanso, mao). Revisão: DECISIONS 236; apontamentos P-198 a P-210.

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| MU-01 | feito | editors/main_menu.gd (`_build_my_universe`, MODES "meu") | test_meu_universo::test_menu_tem_uma_porta_so; captura menu.jpg | — |
| MU-02 | feito (dois restos pequenos fechados na conferência final) | presentation/ui/universe_panel.gd (Agora, Regiões, Personagens, Pôr e criar, Drama, Mão invisível, Avisos, Crônica; atalhos do mapa e da crônica daqui), runtime/universe/universe_session.gd (`fork_universe`) | test_meu_universo::test_realidade_alternativa_e_um_universo_novo; capturas agora.jpg, regioes.jpg, criar.jpg, mao.jpg | editar uma organização (papéis, sede) continua só na tela "Gerenciar universo", que agora volta para o mundo; o painel em si não tem teste de tela (P-209) |
| MU-03 | feito | universe_world.gd (`map_destinations`, `go_to`, `go_to_dir`, `trip_to`), planet_mode.gd (mapa: zoom, clique, `go_region`, `go_dir`) | test_meu_universo::test_aceite_etapa1_pelo_mapa_e_item_de_um_morador, ::test_mapa_lugar_escala_da_vida_e_save_continuo; captura mapa.jpg; `FORJA_MAPA=1` na captura confere o clique no globo (11 de 11) | o clique em si não tem teste automático (P-209) |
| MU-04 | feito | presentation/arena/arena.gd (arena da região sem salvar; `_in_my_universe`), universe_panel.gd (`_duel`) | revisão independente (roteiro duelo.gd); leitura do código | — |
| MU-05 | feito | universe_world.gd (`tick`), multiscale.gd, distant_sim.gd, npc_life.gd (`minutes_per_second` pela escala) | test_meu_universo::test_a_vida_corre_enquanto_voce_anda, ::test_mapa_lugar_escala_da_vida_e_save_continuo | — |
| MU-06 | parcial | universe_world.gd (`scale_now`, `in_action`, `rest`, `base_scale_of`, acontecimento em andamento), planet_mode.gd, arena.gd (`_open_rest`, tecla B) | test_meu_universo::test_escala_de_tempo_e_descanso, ::test_acontecimento_em_andamento_deixa_o_tempo_1_para_1; captura descanso.jpg | 1:1 **em conversa** chega com a conversa (Etapa 4; P-205); tecla B e "dormir sob um teto" sem teste automático (P-209) |
| MU-07 | feito | universe_world.gd (`attach_player`, `sync_player`), encounter_runner.gd (`registro`) | test_meu_universo (os dois aceites) | — |
| MU-08 | feito | universe_world.gd (`pending_all`), planet_mode.gd (avisos) | test_meu_universo::test_tecnicas_aprovadas_dentro_do_mundo | — |
| MU-09 | feito | arena.gd (F5, `_notification` ao fechar, F8/F9 desligados), universe_world.gd (`autosave_due`), planet_mode.gd | test_meu_universo (salvar e reabrir; `autosave_due`); `FORJA_F9=1` na captura; roteiros da revisão (save de 5 min e fechar a janela gravam) | F5 e fechar a janela sem teste automático (P-209) |
| MU-10 | feito | universe_world.gd (`ensure_planet`) | test_meu_universo::test_mundo_plano_antigo_abre_no_planeta_sem_perder_nada (instâncias, itens, crônica, viajantes) | a posição no mundo plano não vem (DECISIONS 203) |
| Aceite E1 | feito | runtime/world/sim_world.gd (`_ask_for_item`), universe_world.gd (`_ask_rule`) | test_meu_universo::test_aceite_etapa1_pelo_mapa_e_item_de_um_morador (seed fixa); roteiro da revisão pela interface (mapa → Bosque Antigo → morador → E → 1 dia → F5 → reabrir); capturas | — |

## Etapa 2 — Gameplay: encarnar, fios e manchetes (não começada)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| GP-01 | parcial | universe_panel.gd ("Controlar"), planet_presence.gd (viajante assumível) | test_meu_universo::test_mandar_viajar_e_trocar_de_personagem | encarnar qualquer pessoa viva (também população), pelo mapa e chegando perto |
| GP-02 | parcial | universe_world.gd | — | HUD com quem sou, onde estou e as ambições |
| GP-03 | parcial | npc_life.gd | — | prova de que a IA retoma de onde parou |
| GP-04 | não feito | — | — | ambições (até 3) |
| GP-05 | não feito | — | — | morte de quem encarno → papel de criador |
| GP-06 | não feito | (peso das entradas da crônica existe desde 0.9.0) | — | tela "Enquanto você estava fora" |
| GP-07 | parcial | content/procgen/drama.json (`peso`) | — | regras de importância configuráveis |
| GP-08 a GP-11 | não feito | — | — | fios |
| GP-12 | parcial | arena.gd (F7 na arena e na Nova história) | — | F7 em qualquer momento no Meu Universo |
| GP-13 | não feito | — | — | assistir um fio com a câmera do espectador |

## Etapa 3 — Nova história

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| NH-01 | parcial | editors/main_menu.gd (Início) | test_nova_historia | botão no painel do Universo |
| NH-02 | parcial | editors/story_wizard.gd (voltar, pular) | test_nova_historia | "usar sugestão" em cada passo |
| NH-03 | não feito | — | — | testar o poder no Laboratório e voltar ao mesmo ponto |
| NH-04 | parcial | story_path.gd | test_nova_historia | conferir que tudo o que nasce aqui é AUTORAL |
| NH-05 | não feito | — | — | rascunho do caminho |
| NH-06 | não feito | — | — | filtro "capítulos" na crônica com replay/vídeo |
| (passos) | parcial | story_wizard.gd | — | "Lugar" como passo próprio (existente ou novo) |
| Aceite E3 | parcial | — | P-185 | 15 min com biblioteca / 30 min do zero, cronometrado |

## Etapa 4 — Vida social e conversa (base adiantada na 0.9.0)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| VS-01 | parcial | runtime/social/social_web.gd | test_vida_social | o valor **medo** |
| VS-02 | parcial | social_web.gd, content/procgen/drama.json | test_vida_social | regras editáveis nas Regras do universo (hoje são dados globais); dar presente; quebrar promessa |
| VS-03 | parcial | social_web.gd (`remember`) | test_vida_social | fonte (viu × ouviu falar) em todas as memórias |
| VS-04 | parcial | social_web.gd (`romance_ok`, `compat`) | test_vida_social::test_menores_fora_do_romance | atração pela personalidade e pelas regras do universo |
| VS-05 | parcial | social_web.gd (`desires`) | test_vida_social | recrutar aliados |
| VS-06 | parcial | social_web.gd | test_vida_social::test_um_ano_de_drama | revisão independente |
| VS-07 | parcial | social_web.gd (`lacos`) | test_vida_social | juramento formal |
| VS-08 | parcial | social_web.gd (`_spread_rumors`) | test_vida_social | distorção no caminho |
| VS-09 | não feito | — | — | agir pelo que se acredita |
| VS-10 a VS-14 | não feito | — | — | conversa, recrutados, promessas, aba Relações |

## Etapa 5 — Narrador, novos heróis e vilões, mão invisível (base adiantada na 0.9.0–0.9.1)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| NR-01 | parcial | social_web.gd (`_narrator`), social_items.gd | test_vida_social | ligar ao EventDirector; padrões como dados |
| NR-02 | não feito | — | — | situação → fio → acontecimento |
| NR-03 | parcial | regra `frequencia` (aba Drama) | test_vida_social::test_ritmo_calmo_e_novela | limite de fios por região |
| NR-04 | não feito | — | — | padrões na biblioteca |
| SH-01 | parcial | runtime/social/social_rise.gd | test_drama_surgimento | origem "pacto" |
| SH-02 | parcial | social_rise.gd (`alignment`) | test_drama_surgimento::test_heroi_e_vilao_pela_historia | mudar de lado ao longo da vida; gratidão |
| SH-03 | parcial | runtime/social/social_items.gd (`_drift`) | test_drama_surgimento::test_aceite_arma_largada_na_vila | revisão independente |
| SH-04 | parcial | social_rise.gd (`promote`, `erase`), aba Drama | test_drama_surgimento | regra nunca/raro/normal/comum (hoje sim/não) |
| SH-05 | parcial | social_rise.gd | test_drama_surgimento::test_aceite_surgido_encontrado_no_planeta | entrar nas manchetes (GP-06); encarnar |
| SH-06 | não feito | — | — | planos de vilão como fios |
| MI-01 | parcial | runtime/social/creator_hand.gd, aba Mão invisível | test_drama_surgimento::test_mao_rumor_segredo_encontro_e_dom | rumor verdadeiro × falso escolhido por você |
| MI-02 | parcial | social_items.gd, social_web.gd | test_drama_surgimento | achar/disputar também pela percepção do mundo de corpo inteiro |
| MI-03 | parcial | creator_hand.gd (`history`), aba Crônica | test_drama_surgimento | revisão independente |
| MI-04 | parcial | social_items.gd (`_far`) | test_drama_surgimento::test_aceite_arma_largada_na_vila | rumores de pessoas poderosas também atraírem gente |

## Etapa 6 — Família, gerações, biografia e grupos (base adiantada na 0.9.0–0.9.1)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| FG-01 | parcial | runtime/social/social_family.gd | test_drama_surgimento::test_filhos_heranca_e_crescimento | frequência pelas Regras do universo |
| FG-02 | parcial | social_family.gd (`birth`) | idem | potencial herdado |
| FG-03 | parcial | social_family.gd (`_grow`), social_web.gd (`can_fight`), combat_ai.gd (criança nunca é alvo) | idem | ficha completa e objetivos ao virar adulto |
| FG-04 | parcial | social_web.gd (`kill`, `heir_of`, `_legacy`) | test_drama_surgimento::test_morte_e_legado | títulos e lideranças |
| FG-05 | não feito | — | — | árvore genealógica na ficha |
| BV-01 | parcial | social_web.gd (`deed`) | test_vida_social | "fundou um grupo" |
| BV-02 | parcial | universe_panel.gd (feitos na aba Personagens) | — | ficha com a biografia em ordem e links |
| BV-03 | parcial | (feitos ficam no estado do universo, nunca na definição) | test_drama_surgimento (ficha de antes não muda) | mostrar como "vida neste universo" |
| GR-01 a GR-04 | não feito | (organizações da 0.8.6 existem) | — | tipo grupo na biblioteca e o resto |

## Etapa 7 — Forja de Espécies (não começada)

ES-01 a ES-05, CO-01 a CO-04, MO-01 a MO-04, TI-01 a TI-05: **não feito**.

## Etapa 8 — Materiais que reagem (não começada; acrescentada ao pedido em 10/12/2026)

| Código | Status |
|---|---|
| MT-01 | não feito |
| MT-02 | não feito |
| MT-03 | não feito |
| MT-04 | não feito |
| MT-05 | não feito |
| MT-06 | não feito |
| MT-07 | não feito |
| MT-08 | não feito |

## Etapa 9 — Forja de Mundos e Construção (não começada; acrescentada ao pedido em 10/12/2026)

| Código | Status |
|---|---|
| FM-01 | não feito |
| FM-02 | não feito |
| FM-03 | não feito |
| FM-04 | não feito |
| FM-05 | não feito |
| FM-06 | não feito |
| FM-07 | não feito |
| FM-08 | não feito |
| FM-09 | não feito |
| FM-10 | não feito |
| CN-01 | não feito |
| CN-02 | não feito |
| CN-03 | não feito |
| CN-04 | não feito |
| CN-05 | não feito |
| CN-06 | não feito |
| CN-07 | não feito |
| CN-08 | não feito |
| CN-09 | não feito |
| CN-10 | não feito |

## Revisão

| Camada | Status |
|---|---|
| Testes automáticos de aceite por etapa | por etapa, com o código no nome do teste |
| Roteiro curto para o criador | no relatório de cada etapa |
| Revisão independente | um agente novo, sem o histórico desta sessão, clona o repositório e confere código por código ao fim de cada etapa |
| Desempenho na máquina de referência | **a medir aí** — esta sessão roda numa nuvem sem a Radeon 680M (P-191) |
