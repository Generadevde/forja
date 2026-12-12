# Rastreabilidade — Pedido de direção v1 (docs/PEDIDO_DIRECAO_v1.md)

Uma linha por código. **Status:** feito (com teste ou captura que prova), parcial (o que falta está dito), não feito.
Atualizado na 0.9.10 (10/12/2026). As etapas seguem a ordem do pedido: a etapa N só começa quando a N−1 passou no critério de aceite, nos testes e na revisão independente.

> As versões 0.9.0 e 0.9.1 foram feitas antes de o pedido chegar, sob o pedido anterior (partes 1–3), e adiantaram partes das Etapas 4, 5 e 6. Nada delas é declarado "feito" antes da vez da etapa e da revisão independente; aqui aparecem como **parcial** com o que existe (DECISIONS 221).

## Etapa 1 — Meu Universo (conferência final da revisão independente feita na 0.9.3/0.9.4: tudo feito; o 1:1 em conversa do MU-06 foi fechado na Etapa 4, 0.9.11)

Capturas em 1366×768: `docs/capturas/etapa1/` (menu, mapa, agora, regioes, criar, descanso, mao). Revisão: DECISIONS 236; apontamentos P-198 a P-210.

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| MU-01 | feito | editors/main_menu.gd (`_build_my_universe`, MODES "meu") | test_meu_universo::test_menu_tem_uma_porta_so; captura menu.jpg | — |
| MU-02 | feito (dois restos pequenos fechados na conferência final) | presentation/ui/universe_panel.gd (Agora, Regiões, Personagens, Pôr e criar, Drama, Mão invisível, Avisos, Crônica; atalhos do mapa e da crônica daqui), runtime/universe/universe_session.gd (`fork_universe`) | test_meu_universo::test_realidade_alternativa_e_um_universo_novo; capturas agora.jpg, regioes.jpg, criar.jpg, mao.jpg | editar uma organização (papéis, sede) continua só na tela "Gerenciar universo", que agora volta para o mundo; o painel em si não tem teste de tela (P-209) |
| MU-03 | feito | universe_world.gd (`map_destinations`, `go_to`, `go_to_dir`, `trip_to`), planet_mode.gd (mapa: zoom, clique, `go_region`, `go_dir`) | test_meu_universo::test_aceite_etapa1_pelo_mapa_e_item_de_um_morador, ::test_mapa_lugar_escala_da_vida_e_save_continuo; captura mapa.jpg; `FORJA_MAPA=1` na captura confere o clique no globo (11 de 11) | o clique em si não tem teste automático (P-209) |
| MU-04 | feito | presentation/arena/arena.gd (arena da região sem salvar; `_in_my_universe`), universe_panel.gd (`_duel`) | revisão independente (roteiro duelo.gd); leitura do código | — |
| MU-05 | feito | universe_world.gd (`tick`), multiscale.gd, distant_sim.gd, npc_life.gd (`minutes_per_second` pela escala) | test_meu_universo::test_a_vida_corre_enquanto_voce_anda, ::test_mapa_lugar_escala_da_vida_e_save_continuo | — |
| MU-06 | feito (0.9.11) | universe_world.gd (`scale_now`, `in_action`, `rest`, `base_scale_of`, acontecimento em andamento), planet_mode.gd, arena.gd (`_open_rest`, tecla B) | test_meu_universo::test_escala_de_tempo_e_descanso, ::test_acontecimento_em_andamento_deixa_o_tempo_1_para_1; captura descanso.jpg | 1:1 em conversa fechado na 0.9.11 (`talk_begin` liga `talking`; test_social_etapa4::test_conversa_ao_vivo…); tecla B e "dormir sob um teto" sem teste automático (P-209) |
| MU-07 | feito | universe_world.gd (`attach_player`, `sync_player`), encounter_runner.gd (`registro`) | test_meu_universo (os dois aceites) | — |
| MU-08 | feito | universe_world.gd (`pending_all`), planet_mode.gd (avisos) | test_meu_universo::test_tecnicas_aprovadas_dentro_do_mundo | — |
| MU-09 | feito | arena.gd (F5, `_notification` ao fechar, F8/F9 desligados), universe_world.gd (`autosave_due`), planet_mode.gd | test_meu_universo (salvar e reabrir; `autosave_due`); `FORJA_F9=1` na captura; roteiros da revisão (save de 5 min e fechar a janela gravam) | F5 e fechar a janela sem teste automático (P-209) |
| MU-10 | feito | universe_world.gd (`ensure_planet`) | test_meu_universo::test_mundo_plano_antigo_abre_no_planeta_sem_perder_nada (instâncias, itens, crônica, viajantes) | a posição no mundo plano não vem (DECISIONS 203) |
| Aceite E1 | feito | runtime/world/sim_world.gd (`_ask_for_item`), universe_world.gd (`_ask_rule`) | test_meu_universo::test_aceite_etapa1_pelo_mapa_e_item_de_um_morador (seed fixa); roteiro da revisão pela interface (mapa → Bosque Antigo → morador → E → 1 dia → F5 → reabrir); capturas | — |

## Etapa 2 — Gameplay: encarnar, fios e manchetes (PRONTA na 0.9.7: revisão independente e conferência final feitas — GP-04 e GP-11 parciais, declarados)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| GP-01 | feito | universe_world.gd (`can_incarnate`, `incarnate`), planet_mode.gd (`incarnate`, `nearest_person`, `map_people`), universe_panel.gd (Personagens, Manchetes, Fios), arena.gd (`_incarnate_near`, tecla N) | tests/test_gameplay_etapa2.gd::test_encarnar_qualquer_pessoa_e_a_ia_retoma; capturas `FORJA_E2=encarnar`, `FORJA_E2=tecla`, `FORJA_MAPA=regiao` (docs/capturas/etapa2/mapa.jpg, gente.jpg) | crianças não são encarnadas (DECISIONS 247); telas sem teste automático (P-217). Revisão: viajante encarnado perdia a viagem (P-220, corrigido) |
| GP-02 | feito | universe_world.gd (`attach_player`), ambitions.gd, planet_mode.gd (`_tick_identity`, `where_text`) | mesmo teste (corpo = instância, nome, força ganha); docs/capturas/etapa2/hud.jpg, encarnar.jpg | — |
| GP-03 | feito | universe_world.gd (`release_player`: `controle = "ia"`, `leave_body`) | mesmo teste ("a IA retomou", mesmo objetivo e atividade, o tempo dela anda) e test_revisao_viajante_aliado_e_morte_de_npc (quem viajava retoma a viagem) | — |
| GP-04 | parcial | runtime/story/ambitions.gd, content/procgen/gameplay.json (`ambicoes`) | tests/test_gameplay_etapa2.gd::test_ambicoes_saem_da_vida_e_mudam_com_ela | fichas sem objetivos nem laços (ex.: Jhon Black de exemplo) mostram "sem ambição forte agora" (P-219) |
| GP-05 | feito | universe_world.gd (`_resolve_falls`), social_web.gd (`live_defeat`, `kill`, regra `morte_encarnado`), planet_mode.gd (`_become_creator`), universe_panel.gd (aba Drama) | tests/test_gameplay_etapa2.gd::test_morte_de_quem_encarno_devolve_o_papel_de_criador; captura `FORJA_E2=morrer` (docs/capturas/etapa2/morrer.jpg) | "ferido" não leva para outro lugar (P-218) |
| GP-06 | feito | runtime/story/headlines.gd, universe_panel.gd (`_headlines`), arena.gd (abre ao entrar) | tests/test_gameplay_etapa2.gd::test_manchetes_pela_importancia_configuravel e o aceite; docs/capturas/etapa2/manchetes.jpg | — |
| GP-07 | feito | headlines.gd (`score`, `rules`, `set_rule`), gameplay.json (`manchetes`), painel ("Mostrar até", "pesa mais") | mesmo teste (trocar pesos muda a ordem; regra por universo salva) | romance e traição pesam desde já; a Etapa 4 só acrescenta fontes |
| GP-08 | feito | runtime/story/story_threads.gd (`derive`, `_thread`), gameplay.json (`fios`) | tests/test_gameplay_etapa2.gd::test_fios_abrem_resolvem_e_expiram | — |
| GP-09 | feito | story_threads.gd (`list`), universe_panel.gd (`_threads`), planet_mode.gd (`incarnate(iid, go_rid)`), arena.gd (`_go_after`) | mesmo teste (filtros); aceite (encarnar sugerido e viajar); docs/capturas/etapa2/fios.jpg | — |
| GP-10 | feito | story_threads.gd (`refresh`, `_outcome`), social_web.gd (`live_defeat`), universe_world.gd (`_resolve_falls`) | mesmo teste (resolve pelo que acontece; expira parado; não reabre) e tests/test_gameplay_etapa2.gd::test_fios_dos_estados_e_dos_acontecimentos (a crise passa sozinha); repercussões do que você faz (DECISIONS 256) | passando o tempo pelo painel, os fios atualizam uma vez no fim (P-230) |
| GP-11 | parcial | story_threads.gd (`derive`) | os dois testes de fios (jura, rivais, artefato, mestre, viagem, Estados, acontecimento agendado) | nada agenda sozinho acontecimentos gerados (chegada, invasão) — é do narrador, Etapa 5 (P-216) |
| GP-12 | feito | arena.gd (`_toggle_record`, `_replay_opts`), replay_recorder.gd | tests/test_gameplay_etapa2.gd::test_criador_assiste_e_grava_no_meu_universo; captura `FORJA_E2=gravar` (replay "planeta" na lista do Cinema) | — |
| GP-13 | feito | planet_mode.gd (`leave_body(watch_rid)`, `_enter_as_creator`), universe_world.gd (`go_to_dir` sem corpo), encounter_runner.gd (o "olhar") | mesmo teste (o olhar vai, o tempo não passa, ninguém encarnado); docs/capturas/etapa2/criador.jpg | — |
| Aceite E2 | feito | — | tests/test_gameplay_etapa2.gd::test_aceite_etapa2_manchetes_fio_encarnar_resolver_trocar_e_consequencia (semente fixa — os dias depois da morte usam 300+k desde a 0.9.15, DECISIONS 316 / P-318; 3 execuções seguidas iguais) | Feito pela API no teste (declarado): a morte inicial (`SocialWeb.kill`), a regra "vinganças podem matar" desligada, o golpe que resolve (`combat.damage`), a viagem por `UniverseWorld.go_to` e a recarga do mundo pelo ajudante `_enter` (as telas equivalentes foram conferidas por captura, P-217). Emergem do jogo: a jura, o fio, o desfecho, as repercussões e as manchetes do mês |

## Etapa 3 — Nova história (PRONTA na 0.9.10: revisão independente e conferência final feitas — aceite parcial declarado: falta você cronometrar)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| NH-01 | feito | editors/main_menu.gd (Início), presentation/ui/universe_panel.gd ("✎ Nova história") | docs/capturas/etapa3/inicio_continuar.jpg, painel_capitulos.jpg | — |
| NH-02 | feito | editors/story_wizard.gd (`_suggest_button`, "Voltar um passo", "Pular este passo"), runtime/universe/story_path.gd (`suggest_idea_parts`, `suggest_cast`, `suggest_place`, `suggest_event`, `quick_character`), content/procgen/gameplay.json (`historia`) | tests/test_historia_etapa3.gd::test_sugestoes_em_cada_passo; roteiro pela tela `historia_roteiro` (sugestão apertada em 4 passos) | revisão: pular o passo 4 travava o 5 (P-249, corrigido) |
| NH-03 | feito | story_path.gd (`lab_nav`, `give_power`, `archetype_power`), story_wizard.gd ("Testar no Laboratório", "Ajustar o poder na Forja de Poderes"), editors/power_forge.gd (botão de volta) | tests/test_historia_etapa3.gd::test_laboratorio_lugar_rascunho_e_capitulos; roteiro `historia_roteiro2` ("no Laboratório como…", "de volta: passo 2, mesma história: true, mesmo herói: true") | a volta da Forja de Poderes foi conferida pelo revisor apertando os botões; a da Forja de Personagem e a da Forja de Eventos pelo roteiro `historia_roteiro4` |
| NH-04 | feito | story_path.gd (`quick_character`, `give_power`, `save_event`, `prepare_play`) | tests/test_historia_etapa3.gd::test_ficha_simples_e_poder_de_arquetipo_nascem_autorais e test_aceite_etapa3_do_zero (personagens, poderes, acontecimento e filme AUTORAIS; instâncias do herói e do vilão no universo escolhido) e test_revisao_e3_elenco_trocado_mortos_reviver_refilmar | o vilão só vira morador depois do capítulo (P-260) |
| NH-05 | feito | story_path.gd (`drafts`), main_menu.gd ("Continuar a história"), universe_panel.gd (Capítulos → Rascunhos) | mesmo teste do laboratório (salva no meio, reabre, mesmo passo e escolhas); roteiro `historia_roteiro3` | a frase da ideia só vira rascunho quando você aperta "Próximo" no passo 1 |
| NH-06 | feito | story_path.gd (`chapters`), universe_panel.gd (`_chapters`, filtro "Capítulos") | os dois testes de aceite (capítulo com replay e filme); docs/capturas/etapa3/painel_capitulos.jpg | o vídeo exportado não fica ligado ao capítulo (P-241); gravação protegida, reviver e refilmar tratados (P-253) |
| (passos) | feito | story_wizard.gd (`_idea`, `_cast`, `_place`, `_event`, `_live`, `_film`) | docs/capturas/etapa3/1_ideia.jpg … 6_filmado.jpg | lugar novo sem escolher o ponto no mapa (P-240) |
| Aceite E3 | parcial | — | tests/test_historia_etapa3.gd::test_aceite_etapa3_com_a_biblioteca e test_aceite_etapa3_do_zero; docs/capturas/etapa3/roteiros_pela_tela.txt (11 e 13 apertos de botão, sem JSON nem grafo) | os 15 e 30 minutos precisam ser cronometrados por você (P-239); as telas não têm teste automático (P-259). Nos testes e roteiros o capítulo é encerrado por dano direto no vilão, não por luta de teclado |

## Etapa 4 — Vida social e conversa (PRONTA: revisão independente na 0.9.11, correções na 0.9.12, conferência final aprovada; restos N1–N6 fechados na 0.9.13)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| VS-01 | feito | runtime/social/social_web.gd (`KEYS`, `ME`, `feel`), content/procgen/drama.json (`sentimentos.medo`) | test_social_etapa4::test_medo_regras_do_universo_e_o_que_o_tempo_apaga (seis valores; vetor antigo de 5 continua lendo) | — |
| VS-02 | parcial (declarado) | social_web.gd (`_apply_event`, `event_mult`, `set_event_mult`, `event_rules`, `_decay`), drama.json (`eventos`, `eventos_rotulos`, `esquecer`), universe_panel.gd (Drama → "Regras dos sentimentos") | ::test_medo_regras_do_universo_e_o_que_o_tempo_apaga (os 8 acontecimentos pedidos existem em dados; peso ×0 e ×2 por universo, gravado; mágoa ≥ 70 não se apaga); docs/capturas/etapa4/regras.jpg | os números de cada regra se editam no arquivo de dados; na tela edita-se o peso (×0, ×0,5, ×1, ×2) — P-266 |
| VS-03 | feito | social_web.gd (`remember` com fonte, `memory_source`, `memory_fact`, `hear`) | ::test_memoria_com_fonte_e_atracao_pela_personalidade; ::test_relacoes_o_que_sente_sabe_e_a_verdade | — |
| VS-04 | feito | social_web.gd (`romance_compat`, `romance_rate`, `romance_ok`, `romance_locked`), drama.json (`romance_regra`) | ::test_memoria_com_fonte…, ::test_romance_travado_por_personagem_e_limite_de_vida_social; test_vida_social::test_menores_fora_do_romance; no aceite, todo casal é de adultos sem parentesco; test_social_etapa4b::test_romance_regra_trava_e_parentes (regra e trava valem para NPC e casamento; avós, tios, primos) | — |
| VS-05 | feito | social_web.gd (`desires`, `act`: aproximar, cortejar, casar, proteger, vingar, conspirar, trair, reconciliar, recrutar) | test_vida_social (os antigos); ::test_aceite_etapa4; test_social_etapa4b::test_aproximar_acontece… (aproximar passa do limiar e acontece em 6 meses), ::test_recruta_por_medo… (NPC quer recrutar, até 3) | — |
| VS-06 | feito | social_web.gd (tudo sai de `desires` e de `_apply_event`; não há roteiro) | ::test_aceite_etapa4_um_ano_e_depois_eu_converso; test_vida_social::test_um_ano_de_drama | — |
| VS-07 | feito | social_web.gd (`lacos`: namoro, casal, rivais), social_talk.gd (`recruit` → juramento; `leave` → juramento quebrado) | ::test_recrutar_seguir_abandonar_e_trair (juramento nasce e é quebrado) | — |
| VS-08 | feito | social_web.gd (`rumor` com `versoes`, `_distort`, `_spread_rumors`, crônica "rumor"), drama.json (`distorcao`) | ::test_rumor_distorce_e_as_pessoas_agem_pelo_que_acreditam; ::test_aceite_etapa4 (rumor chegou a outra região) | viajantes levam o rumor pela regra de regiões vizinhas, não pessoa a pessoa na estrada — P-267 |
| VS-09 | feito | social_web.gd (`hear` age pela versão ouvida; `beliefs`; crônica "crenca") | ::test_rumor_distorce… (o irmão passa a odiar quem "matou" alguém que está vivo) | — |
| VS-10 | feito | runtime/social/social_talk.gd (`options`, `say`, `greeting`), content/procgen/conversa.json, presentation/ui/talk_panel.gd, arena.gd (`_talk_near`, tecla F) | ::test_conversa_resultado_depende_de_quem_ouve; ::test_conversa_ao_vivo…; docs/capturas/etapa4/conversa.jpg, recrutar.jpg, prometer.jpg (botões apertados pela tela) | — |
| VS-11 | feito | social_talk.gd (`say` usa `_apply_event`, `_court`, `hear`, `reveal` — as mesmas funções dos NPCs) | ::test_conversa_resultado_depende_de_quem_ouve (amiga × quem tem mágoa × quem tem medo) | — |
| VS-12 | feito | social_talk.gd (`recruit`, `leave`, `backing`, `step`), universe_world.gd (`mark_followers`, seguidores viajam junto), combat_ai.gd (`_follow`) | ::test_recrutar_seguir_abandonar_e_trair; ::test_conversa_ao_vivo_recruta_segue_e_luta_do_seu_lado; test_social_etapa4b::test_recruta_por_medo_fica_e_recruta_trai_voce, ::test_ao_vivo_equipe_luta_e_viagem | luta real contra inimigo com o recruta ao lado não tem teste (prova-se a troca de equipe); troca de lado que dura: test_social_etapa4b::test_traicao_de_lado_dura…; recruta que fica para trás numa viagem para fora de uma região não alcança você sozinho — P-268 |
| VS-13 | feito | social_talk.gd (`promise`, `check_promises`, `_close`), conversa.json (`promessas`) | ::test_promessas_cumpridas_e_quebradas; ::test_aceite_etapa4; test_social_etapa4b::test_promessas_sem_atalho | quatro tipos de promessa (proteger, trazer artefato, derrubar alguém, voltar) — P-269 |
| VS-14 | feito | social_web.gd (`relations_report`), presentation/ui/relations_view.gd, universe_panel.gd (`_relations`), talk_panel.gd (botão Relações) | ::test_relacoes_o_que_sente_sabe_e_a_verdade; docs/capturas/etapa4/relacoes.jpg (criador) e relacoes_sem.jpg | — |
| Aceite | feito (em dados) / parcial (pela tela) | tests/test_social_etapa4.gd | ::test_aceite_etapa4_um_ano_e_depois_eu_converso (semente 404 de novo desde a 0.9.15 — foi 409 na 0.9.14; ver DECISIONS 302, 319 e P-312: o roteiro inteiro passa em 4 de 9 sementes — posta antes de criar o universo, ritmo normal: 30 comuns + 2 heróis, 1 ano → a assinatura do ano é impressa pelo teste e foi igual em 3 execuções do revisor na 0.9.12 (328|18|6|23); muda quando a simulação muda — na 0.9.13, com o narrador novo, é outra, também fixa; depois pergunto, recruto em 4 dias de conversa, prometo, quebro e vejo a consequência) | a parte "eu converso" é provada em dados e por capturas com botões reais; não há teste automático da tela (P-259) |

## Etapa 5 — Narrador, novos heróis e vilões, mão invisível (construída na 0.9.13; revisão independente na 0.9.13: não pronta; correções na 0.9.14; conferência final a seguir)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| NR-01 | parcial (declarado: o narrador mora na vida social e usa o EventDirector só para confrontos de corpo inteiro — DECISIONS 287, P-290, P-305) | runtime/story/narrator.gd (`candidates`, `open`, `step`), content/procgen/situacoes.json, universe_world.gd (`narrator_live` → EventDirector) | test_narrador_etapa5::test_cinco_padroes_viram_fio_e_acontecimento (os 5 padrões pedidos enxergam a situação certa), ::test_situacao_madura_vira_acontecimento_do_eventdirector | — |
| NR-02 | feito | narrator.gd (`fire`, `_do`, `live_event_def`, `live_done`), story_threads.gd (fio "situacao") | ::test_cinco_padroes… (fio aberto, acontecimento na crônica marcado com a situação, fio resolvido com desfecho); ::test_situacao_madura… (acontecimento do EventDirector em andamento, hostis só entre si, desfecho) | de corpo inteiro só os confrontos passam pelo EventDirector (P-290) |
| NR-03 | feito | regra `frequencia` (já existia) e `fios_por_regiao`; universe_panel.gd (`_narrator_rules`) | ::test_intensidade_e_limite_por_regiao (novela abre mais que calmo; nunca passa do limite; 0 desliga; gravado); docs/capturas/etapa5/drama.jpg | — |
| NR-04 | parcial (declarado, P-291) | narrator.gd (`patterns`, `validate`, `save_user_pattern`, `delete_user_pattern`, `set_enabled`), situacoes.json, painel (criar padrão) | ::test_padrao_meu | os seus ficam num arquivo do usuário, não na Biblioteca; 6 tipos de condição (P-291) |
| SH-01 | feito (com desvio declarado: ficha GERADA nova em vez de `ganhar_poder` — DECISIONS 293) | runtime/social/social_rise.gd (`_trigger`: acidente, artefato, dom, treino, pacto; herança) | test_drama_surgimento; test_narrador_etapa5::test_surgimento_regra_pacto_gratidao_e_virada | — |
| SH-02 | feito | social_rise.gd (`alignment` com gratidão, `_review_sides`, `turn`) | test_drama_surgimento::test_heroi_e_vilao_pela_historia; ::test_surgimento_regra_pacto_gratidao_e_virada (herói vira vilão e volta, com motivo na crônica) | — |
| SH-03 | feito | social_rise.gd (`_power_changes`), social_items.gd (`_drift`, artefato amaldiçoado) | ::test_surgimento_regra… (pacto → sombra, crônica "mudanca"); test_drama_surgimento::test_aceite_arma_largada_na_vila | — |
| SH-04 | feito | social_rise.gd (`rate_name`, `rate`, `region_free`, `promote`, `erase`), painel (nunca/raro/normal/comum) | ::test_surgimento_regra… (4 níveis, compatível com sim/não, "nunca" não deixa surgir em 8 meses com artefato na mão); test_drama_surgimento (promover, apagar) | — |
| SH-05 | feito | social_rise.gd (`awaken`), headlines (peso 9) | ::test_aceite_etapa5_arma_na_vila_e_surgido_no_planeta (corpo no planeta, origem na crônica e na ficha, GERADO, encarnar) | — |
| SH-06 | feito | runtime/social/social_plans.gd (`make`, `_advance`, `_heroes_react`, `drop`), story_threads.gd (fio "plano_vilao", domínio) | ::test_plano_de_vilao_vira_fio_e_o_heroi_reage (dominar em 3 fases, fio, herói reage e liberta; planos de vingança e de artefato) | vilão AUTORAL também planeja, sem trava (P-292) |
| MI-01 | feito | runtime/social/creator_hand.gd (`place_item`, `spread_rumor` falso/verdadeiro, `true_facts`, `reveal_secret`, `provoke_meeting`, `awaken`), aba Mão invisível | test_drama_surgimento::test_mao_rumor_segredo_encontro_e_dom; ::test_mao_rumor_verdadeiro_falso_e_gente_que_vem_de_longe | — |
| MI-02 | feito | social_web.gd (`rumor`, `hear`, `_spread_rumors`), social_items.gd (`_pick_up`, `covet`, `dispute`) | os dois aceites (arma achada, disputada); rumor plantado corre e distorce como qualquer outro | achar pela percepção de corpo inteiro: o item largado está no mundo e pode ser pego por quem passa (regra dos itens), sem teste próprio desta etapa |
| MI-03 | feito | creator_hand.gd (`history`), aba Crônica ("minhas intervenções") | ::test_mao_rumor… (a crônica não fala de você; 2 intervenções no seu filtro); os aceites | — |
| MI-04 | feito | social_items.gd (`_far`: artefatos), social_plans.gd (`_drawn`, `arrived`: pessoas poderosas) | ::test_mao_rumor… (alguém sai de outra região pela fama e chega); aceite (quem veio de longe pela arma) | — |
| Aceite | feito (em dados) / parcial (pela tela) | tests/test_narrador_etapa5.gd | ::test_aceite_etapa5_arma_na_vila_e_surgido_no_planeta (semente 558 — ver P-313 —, regras padrão: quem achou, quem disputou, como o portador mudou, quem veio de longe; um surgido com origem explicada, encontrado de corpo inteiro e encarnado) | pela tela: capturas do painel (P-259) |

## Etapa 6 — Família, gerações, biografia e grupos (0.9.14; revisão independente: não pronta — achados corrigidos na 0.9.15, conferência final pedida)

Status revistos pela revisão independente (P-311, DECISIONS 318): FG-02, FG-03, FG-04, BV-02 e GR-01 estavam "feito" sem prova bastante. Depois das correções da 0.9.15 a prova nova é `tests/test_familia_etapa6.gd::test_revisao_lider_que_sai_titulos_velhice_crianca_e_limites_de_grupo`. Continuam **parciais**: FG-02 (das relações dos pais só passam os rancores; aparência/dom/potencial provados só pelo rótulo do que veio de quem), GR-01 (pelo painel escolhe-se nome, tipo e líder; objetivo e segredo vêm do tipo), GR-02 ("fora da lei" é rótulo — P-308). O aceite passa com a montagem declarada; sem ela o artefato herdado aparece em 2 de 5 sementes.

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| FG-01 | feito | runtime/social/social_family.gd (`rate`, `_births`), drama.json (`filhos_regra`), painel (Drama: "Casais têm filhos") | test_familia_etapa6::test_filhos_regra_heranca_crescer_e_o_filho_do_inimigo ("nenhum": 6 anos sem nascer ninguém); aceite (nascimentos em 30 anos) | "depois, pela espécie" é da Etapa 7 |
| FG-02 | feito | social_family.gd (`birth`: corpo, personalidade, dom, potencial, rancores; `social.herdado`), social_web.gd (`kill`: filho menor guarda o assassino) | ::test_filhos_regra… (herda aparência, rancor do inimigo jurado, memória de onde veio) | aparência = corpo de um dos pais com cores misturadas (P-309) |
| FG-03 | feito | social_family.gd (`_grow`, `_come_of_age`), social_web.gd (`can_fight`, `romance_ok`), combat_resolver.gd (criança não leva dano) | ::test_filhos_regra… (criança não luta nem namora; aos 16 age pelo rancor; aos 18 adulto com objetivos e descrição) | — |
| FG-04 | feito | social_web.gd (`_legacy`, `_succession`, `titles`), social_groups.gd (`on_death`, `_succeed`), social_family.gd (`_old_age`) | ::test_morte_heranca_sucessao_e_arvore (artefato para a viúva, filha disputa, título e seguidor passam, velhice, AUTORAL não morre de velhice); ::test_grupos_com_agenda (sucessão de líder) | — |
| FG-05 | feito | social_web.gd (`family_tree`), universe_panel.gd (`_family_and_bio`) | ::test_morte_heranca… (avós, pais, irmãos, filhos, netos; vivo/morto, idade); docs/capturas/etapa6/ficha.jpg | — |
| BV-01 | feito | social_web.gd (`deed` em todos os caminhos: amou, perdeu, venceu, traiu, ganhou_poder, fundou_grupo, morreu…) | ::test_biografia_viva | — |
| BV-02 | feito | social_web.gd (`biography`), universe_panel.gd ("ver na crônica", passado proposto à parte) | ::test_biografia_viva (em ordem, link para a entrada certa, passado proposto separado); captura ficha.jpg | o botão "ver na crônica" é conferido por captura, não por teste (P-259) |
| BV-03 | feito | social_web.gd (`biography`: rótulo "Vida neste universo"), nada escreve na definição | ::test_biografia_viva (definição AUTORAL idêntica caractere a caractere, revisão igual, `feitos` vazio) | — |
| GR-01 | feito | core/content/def_types.gd (tipo "grupo"), content/procgen/grupos.json (6 tipos), runtime/social/social_groups.gd (`found`, `found_from_def`, `describe`) | ::test_grupos_com_agenda (definição na biblioteca → universo; líder, membros, objetivo, rivais, território, segredos) | a Biblioteca (tela geral) não tem editor próprio de grupo; cria-se pelo painel (Drama → Grupos) |
| GR-02 | feito / parcial com Estados | social_groups.gd (`_week`: recrutar, expulsar, `split`, conspirar, guerra, fora da lei) | ::test_grupos_com_agenda (expulsão, racha, conspiração, guerra, sucessão); aceite (surgiu, recrutou, rachou) | com os Estados: segurança e "fora da lei", sem batalha (P-308) |
| GR-03 | feito | social_groups.gd (`_bond`, `leak`, `leaked`), ambitions.gd (objetivo do grupo), story_threads.gd (fios "segredo_grupo", "guerra_grupos") | ::test_grupos_com_agenda (confiança sobe, rival é estranhado, ambição do grupo, segredo vazado vira rumor e fio) | — |
| GR-04 | feito | social_talk.gd (opção "grupo": entrar, fundar, chamar, trair) | ::test_grupo_pela_conversa | pela tela: mesma conversa da Etapa 4 (captura não refeita) |
| Aceite | feito (em dados) | tests/test_familia_etapa6.gd | ::test_aceite_etapa6_trinta_anos (semente 630, 2 cidades, 30 anos: filho que cresceu e agiu por rancor herdado; artefato por herança; grupo que surgiu, recrutou e rachou; três biografias contando) | o artefato começa com um velho de família (P-311); leva ~2 min |

## Etapa 7 — Forja de Espécies: raças, monstros e titãs (construída na 0.9.15; revisão independente a seguir)

| Código | Status | Arquivos | Prova | O que falta |
|---|---|---|---|---|
| ES-01 | feito (titãs fora da Forja — P-324) | core/content/def_types.gd (tipo `especie`), runtime/species/species.gd, content/base/especies/*.json, content/procgen/especies.json, editors/species_forge.gd, scenes/forja_especies.tscn | tests/test_especies_etapa7.gd::test_tipo_especie_na_biblioteca; docs/capturas/etapa7/forja_simples.jpg, forja_avancado.jpg | roteiro de cliques automático na Forja (a tela é provada por captura; os dados, pelas mesmas chamadas) |
| ES-02 | feito | runtime/procgen/hero_sheet_generator.gd (`_especie`, nome, idade, corpo, `to_def`), social_web.gd (`populate(..., especie)`), sim_world.gd (propriedades e poderes da espécie), editors/character_forge.gd (seletor) | ::test_ficha_tem_especie_e_geradores_usam | — |
| ES-03 | feito (fecha P-079) | runtime/items/item_system.gd (`allowed`: `especie`, `linhagem`), editors/object_workshop.gd (Regras → Vínculo), editors/objects/object_model.gd | ::test_vinculo_por_especie_e_linhagem | na vida social fora da tela (quem pega artefato por trás) o vínculo por espécie não é consultado |
| ES-04 | feito | social_web.gd (`species_relations`, `set_species_relation`, `_species_first`), runtime/story/narrator.gd (`odio_especies`), situacoes.json (padrão "ódio antigo"), painel J → Criaturas | ::test_relacoes_entre_especies_sentimentos_e_narrador; docs/capturas/etapa7/painel.jpg | as relações valem como primeira impressão (DECISIONS 309); não mexem em diplomacia de Estados |
| ES-05 | parcial | universe_session.gd (`set_region_species`, `region_species`, `architecture_at`, `org_species_label`), creator_hand.gd (`found_town`), presentation/city/city_view.gd (cores), painel | ::test_ficha_tem_especie_e_geradores_usam (lugar da espécie), ::test_aceite_etapa7… (cidade da espécie nova) | arquitetura só nas cores (P-317); "Estado de uma espécie" é rótulo calculado pelos membros; a cor da cidade ao vivo não tem teste nem captura |
| CO-01 | parcial | sim_world.gd (`_apply_body_and_props`), presentation/actor/creature_builder.gd, actor_visual.gd, especies.json (anatomias) | ::test_anatomias_colisao_movimento_golpes_e_ia; docs/capturas/etapa7/corpos.jpg | uma cápsula por corpo (P-316); o colosso usa o corpo humanoide pesado |
| CO-02 | feito | runtime/combat/combat_resolver.gd (`resolve_strike`: golpes naturais), runtime/ai/combat_ai.gd (distância entre superfícies, `_natural_reach`, voo, `_roam`) | ::test_anatomias_colisao_movimento_golpes_e_ia; ::test_ao_vivo_encarno_a_especie_nova_e_luto_com_o_monstro; test_arquetipos::test_ia_usa_os_arquetipos (formas da Muda) | sem combate aéreo sustentado (P-325) |
| CO-03 | feito | content/base/poderes/metamorfose.json (formas com `corpo.forma`) | ::test_metamorfo_e_equipar_por_anatomia; test_arquetipos::test_metamorfo | Miúdo = quadrúpede pequeno (DECISIONS 308); sem animação de transição |
| CO-04 | feito | item_system.gd (`regions_of` por anatomia), especies.json (`regioes`) | ::test_metamorfo_e_equipar_por_anatomia | não há item "sela" de exemplo na biblioteca base (o teste cria um) |
| MO-01 | feito (com limites — P-326) | runtime/social/social_monsters.gd (`place`, `step`, `capacity`, `_migrate`, `_raid`) | ::test_monstros_ninho_ataque_migracao_bestiario_domar | território = região; caça = fome × capacidade do bioma |
| MO-02 | feito | social_monsters.gd (`danger`), runtime/story/story_threads.gd (fio `ninho`), painel | ::test_monstros… (perigo, fio); ::test_aceite_etapa7… | — |
| MO-03 | feito | social_monsters.gd (`see`, `bestiary`, `bestiary_text`), universe_world.gd (`creatures_live`), painel | ::test_monstros… (NPC); ::test_ao_vivo_encarno… (você) | — |
| MO-04 | feito | social_monsters.gd (`tame`, `companions_of`, `_week`: senhor), creator_hand.gd (`tame`), universe_world.gd (vínculo de invocador ao vivo) | ::test_monstros… (domar, vilão); ::test_ao_vivo_encarno… (bicho domado ao vivo) | domar pelo painel, não por gesto na cena (P-326) |
| TI-01 | feito | runtime/social/social_titans.gd (`make_def`, `create`), creator_hand.gd (`bury_titan`) | ::test_tita_desperta_anda_evacua_e_e_enfrentado | — |
| TI-02 | feito (rota por regiões — P-327) | social_titans.gd (`_route`, `_depart`, `_arrive`, `_evacuate`, `_state_reacts`, `_heroes_decide`), story_threads.gd (fios `tita`, `tita_dorme`) | ::test_tita_desperta… ; ::test_aceite_etapa7… | — |
| TI-03 | feito | combat_resolver.gd (`_titan_part`), social_titans.gd (`face`, `live_event_def`), universe_world.gd (`_spawn_titan`, estrago), actor_visual.gd (pontos fracos) | ::test_ao_vivo_tita_partes_pontos_fracos_e_fases; docs/capturas/etapa7/tita.jpg ("1 prédio desabou") | partes sem corpo próprio (DECISIONS 313) |
| TI-04 | feito | creator_hand.gd (`awaken_titan`), social_titans.gd (`step`: regra; `_villains`), gameplay.json (manchetes) | ::test_tita_desperta… (mão, regra, vilão, manchete) | — |
| TI-05 | **não feito (não medido)** | — | — | medir na máquina de referência (P-323) |
| Aceite | feito (em dados e de corpo inteiro) / parcial (pela tela da Forja) | tests/test_especies_etapa7.gd | ::test_aceite_etapa7_povo_novo_monstro_tita_e_luta (semente 777) | montagem declarada (P-328); as telas por captura |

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

## Etapa 9 — Forja de Mundos e Construção (começada na 0.9.22, junto com o pedido de mundos — DECISIONS 347/348)

| Código | Status |
|---|---|
| FM-01 | feito (0.9.22): F10 e pausa, voo livre, sem dano, barra, tempo parado ou correndo — presentation/planet/creator_mode.gd; test_criador_sem_dano_e_voo_livre; captura docs/capturas/mundos/criador_terreno.jpg |
| FM-02 | feito (0.9.22): desfazer/refazer de pincel, pintura, restaurar e travas — runtime/world/creator_history.gd; test_criador_desfazer_refazer_e_gravar, test_criador_restaurar_e_travar_area |
| FM-03 | feito (0.9.22): grade e pintura por chunk em chunks/<chave>.json, convivem com crateras; reabrir lê igual; chão da simulação muda junto — world_store.gd; test_criador_desfazer_refazer_e_gravar, test_criador_pintura_de_bioma_chao_e_vegetacao |
| FM-04 | feito (0.9.22): levantar, abaixar, aplainar, suavizar, cavar, textura natural; tamanho 4–400 m e força — planet_terrain.gd `brush`; test_criador_pinceis_de_terreno |
| FM-05 | parcial (0.9.23): lagos (encher área até um nível, com represa), rios desenhados que descem do alto para o baixo com leito cavado, cachoeiras, mar (chão abaixo de 0); nadar e afundar pelas leis `agua.nado` e `agua.afunda_massa`. Falta: correnteza, cortina de cachoeira, mapa e NPCs que sabem da água (P-364) — runtime/planet/planet_water.gd, presentation/planet/water_view.gd, MotionController `_swim`; tests/test_mundos_agua.gd; capturas criador_lago.jpg, criador_rio.jpg |
| FM-06 | parcial (0.9.22): pintar bioma, chão (grama, terra, areia, pedra, neve), árvores, arbustos e capim com densidade, e apagar; a pintura é só visual para a simulação (P-361) — planet_terrain.gd `paint`, planet_surface_view.gd; test_criador_pintura_de_bioma_chao_e_vegetacao; captura criador_pintura.jpg |
| FM-07 | feito (0.9.31): clima (limpo, nublado, chuva, tempestade, neve, neblina, cinzas) e hora (fixa ou ciclo) por lugar, pelo modo criador (tecla −), com desfazer e gravado — runtime/world/world_store.gd (`set_place_climate`), runtime/planet/planet_terrain.gd (`climate_at`), planet_ground.gd, runtime/world/sim_world.gd, weather_system.gd; test_mundos_clima_por_lugar; captura clima_neve.jpg |
| FM-08 | não feito |
| FM-09 | feito (0.9.31): editor de lugares no painel do universo (nome, descrição, área, ligações dos dois lados, mover para onde você está), também no universo de exemplos (no save); ligação = caminho conhecido na viagem e linha no mapa; resolve P-112 — runtime/universe/universe_session.gd (`edit_place`, `move_place`, `linked`), presentation/ui/universe_panel.gd, presentation/planet/planet_mode.gd; test_mundos_editor_de_lugares; capturas editor_lugares.jpg, mapa_ligacoes.jpg |
| FM-10 | parcial (0.9.24): estradas e caminhos desenhados no chão pelo modo criador; pontes automáticas sobre água do criador (com colisão); rede gerada entre os lugares; viajantes do universo vão pelas estradas quando é mais rápido. Falta: desenhar no mapa, NPCs do mundo carregado seguirem as estradas (P-366) — runtime/planet/planet_roads.gd, presentation/planet/road_view.gd; tests/test_mundos_estradas.gd; capturas estradas_geradas.jpg, criador_ponte.jpg |
| CN-01 | feito (0.9.26): dez peças (parede, piso, telhado, porta, janela, escada, coluna, cerca, cubo, rampa) com malha e colisão do mesmo dado; prévia transparente na mira; grade de 1 m ou livre; girar 90°/15°, escalar (e só a altura), espelhar; repetir em linha (emendada ao longo do arrasto) e preencher área; tirar peça; desfazer/refazer; gravado no mundo — runtime/world/world_builds.gd, presentation/planet/build_view.gd, presentation/planet/creator_mode.gd, content/procgen/construcao.json; test_construcao_pecas_do_pedido, test_construcao_obra_gravada_e_mira, test_construcao_linha_e_area, test_construcao_no_modo_criador; capturas construir_previa.jpg, construir_vila.jpg |
| CN-02 | feito (0.9.27): escolher peça ou obra (Q / Shift+Q, destaque), copiar e colar (Ctrl+C), mover (Ctrl+X e colar), apagar (Del), agrupar (Ctrl+G), alinhar (Ctrl+L), trocar o material (N) e pintar (K), com desfazer — runtime/world/world_builds.gd (`copy_pieces`, `remove_pieces`, `group_pieces`, `align_pieces`, `restyle_pieces`), presentation/planet/creator_mode.gd; test_construcao_escolher_copiar_mover; captura construir_escolha.jpg |
| CN-03 | feito (0.9.26): biblioteca inicial (casa de pedra, torre de vigia, muralha, ponte, templo, taverna) em content/procgen/plantas.json; P escolhe e põe a planta inteira, girada; Ctrl+S guarda a obra como planta do jogador (user://forja/plantas.json, JSON simples) — runtime/world/world_builds.gd; test_construcao_plantas, test_construcao_arquivos_do_jogador_sao_json_simples, test_construcao_no_modo_criador; capturas construir_vila.jpg, construir_vila_alto.jpg |
| CN-04 | feito (0.9.28): decorativa, física ou habitável (H) com função (U ou pelos móveis); explosões quebram as físicas e habitáveis pela dureza do material, ruínas ficam gravadas (resolve P-024 para as obras do criador) e entram na crônica; consertar (Ctrl+R); nas habitáveis, gente do lugar mora (casas) e trabalha (ferraria) — WorldBuilds `damage_at`, PlanetMode `_on_build_fx`, UniverseSession `record_ruin`, `assign_homes`, `workshop_near`; test_construcao_destruir_e_ruinas, test_construcao_ruina_na_cronica, test_construcao_moradores, test_construcao_ferreiro_usa_a_ferraria; captura construir_ruinas.jpg |
| CN-05 | feito (0.9.27–0.9.28): cama, mesa, banco, bigorna, baú, altar, lareira, barril e estante, com malha e colisão; a função do cômodo vem dos móveis (camas → casa/quartel e moradores; bigorna → ferraria que o ferreiro usa) — content/procgen/construcao.json, WorldBuilds `infer_function`; test_construcao_moveis_e_funcao, test_construcao_moradores, test_construcao_ferreiro_usa_a_ferraria; captura construir_moveis.jpg |
| CN-06 | feito (0.9.29): contorno arrastado no modo cidade (C), tamanho (R), estilo (N) e cultura (K); o gerador de cidades preenche ruas e prédios só dentro; apagar (botão direito) e trocar por planta (P + clique) prédios gerados; colocar plantas como sempre; desfazer; gravado — runtime/world/world_store.gd (`make_city`), runtime/planet/planet_places.gd, runtime/city/city_plan.gd, city_state.gd, presentation/city/city_view.gd, presentation/planet/creator_mode.gd; test_construcao_cidade_pelo_contorno; capturas construir_cidade.jpg (de cima, o L), construir_cidade_perto.jpg |
| CN-07 | feito (0.9.28): corpo físico (pisar, parede para o jogador) e caixas da simulação (tiros, mira, desvio da IA) por obra; mexer numa obra refaz só ela; origem nova acompanha. Limite: caixa de peça girada fora de 0°/90° é maior (P-372) — presentation/planet/build_view.gd; test_construcao_colisao_na_simulacao, test_construcao_no_modo_criador |
| CN-08 | feito (0.9.30): .glb/.gltf da pasta de modelos viram peças (I), com colisor de caixa, prévia, plantas; arquivos ruins recusados com motivo; cena do Godot nunca lida — runtime/world/world_builds.gd (`import_models`, `load_model`, `model_instance`), presentation/planet/build_view.gd; test_construcao_modelos_importados; captura construir_modelo.jpg |
| CN-09 | feito (0.9.28), com limites (P-372): gente do lugar mora nas casas do criador e aparece na porta; o ferreiro usa a ferraria (conserto da Etapa 8 na metade do tempo); exércitos de Estados em guerra atacam as muralhas do criador (nos dados do universo); a crônica registra construções, mudanças, ataques e ruínas — runtime/universe/universe_session.gd (`assign_homes`, `home_door`, `workshop_near`, `war_raids`, `record_new_builds`, `record_ruin`), runtime/social/social_crafts.gd, runtime/planet/planet_presence.gd; test_construcao_moradores, test_construcao_ferreiro_usa_a_ferraria, test_construcao_exercito_ataca_muralha, test_construcao_ruina_na_cronica |
| CN-10 | feito (0.9.30): painel da obra (O) com Simples (resumo e teclas), Avançado (nome, modo, função, regras do mundo) e Especialista (JSON da obra e das regras, conferido), todos nos mesmos dados, com desfazer — presentation/planet/build_panel.gd, WorldBuilds `check_obra`/`check_rules`/`rule`, WorldStore `set_build_rules`; test_construcao_tres_modos; capturas construir_painel.jpg, construir_painel_json.jpg |

## Revisão

| Camada | Status |
|---|---|
| Testes automáticos de aceite por etapa | por etapa, com o código no nome do teste |
| Roteiro curto para o criador | no relatório de cada etapa |
| Revisão independente | um agente novo, sem o histórico desta sessão, clona o repositório e confere código por código ao fim de cada etapa |
| Desempenho na máquina de referência | **a medir aí** — esta sessão roda numa nuvem sem a Radeon 680M (P-191) |

## Pedidos recebidos em 10/12/2026 (fora do Pedido de direção v1)

| Pedido | Documento | Status | Ordem (DECISIONS 320) |
|---|---|---|---|
| Mundos: geração, organização e vida (25 seções, 12 critérios de conclusão) | docs/PEDIDO_MUNDOS.md | parcial — fatia M1 de 6 feita na 0.9.19; ver a tabela "Mundos" no fim | DECISIONS 347, 348 |
| Personagens low poly heroicos (10 itens + critério de aceite) | docs/PEDIDO_PERSONAGENS_LOW_POLY.md | feito na 0.9.16, com limites declarados — ver a tabela "Personagens low poly heroicos" abaixo; falta o criador ver as capturas e a medida na máquina de referência | — |
| Aventuras, Campanhas e Vida (9 fases) | docs/PEDIDO_AVENTURAS.md | não começado | fases 1 a 5 depois dos personagens; 6 a 9 depois das Etapas 8 e 9 |

## Etapa 8 — Materiais que reagem (0.9.18)

Testes: `tests/test_materiais_etapa8.gd` (9 testes). Capturas: `docs/capturas/etapa8/`.

| Código | Situação | Arquivos | Prova | Limite declarado |
|---|---|---|---|---|
| MT-01 | feito | core/content/def_types.gd, content/base/materiais/*.json (12), content/procgen/materiais.json, runtime/materials/materials.gd | test_mt01_tipo_material_e_os_doze | — |
| MT-02 | parcial | materials.gd (`pieces`, `liters`, `mass_for`), content/base/itens/*.json, editors/object_workshop.gd, editors/objects/object_model.gd, editors/character_forge.gd, runtime/city/city_state.gd | test_mt02_material_por_peca, test_mt02_construcoes_corpos_e_oficina | estado por item, não por peça; um material por povoado e por corpo (P-347) |
| MT-03 | feito | materials.gd (`reactions`, `threshold`, `react`), materiais.json (famílias), runtime/social/social_crafts.gd (ferrugem), presentation/ui/universe_panel.gd (regra) | test_mt03_reacoes_por_material, test_mt07… (ferrugem) | fogo não se espalha (P-348) |
| MT-04 | feito | runtime/items/item_system.gd (`material_react`, `_apply_material`, `_apply_equip_mods`), runtime/combat/combat_resolver.gd | test_mt04_estado_muda_o_item_na_luta | — |
| MT-05 | parcial | presentation/actor/actor_visual.gd (`set_material_look`), presentation/vfx/world_effects_view.gd, runtime/audio/sound_profiles.gd, sound_world.gd, presentation/ui/inventory_panel.gd | test_mt05_estado_no_visual_no_som_e_na_ficha; capturas forja_espada_entortada, forja_armadura_amassada, forja_avancado_escudo_rachado | armadura vestida no corpo novo não muda de desenho (P-346) |
| MT-06 | parcial | social_crafts.gd, runtime/universe/universe_world.gd (`_talk_repair`), runtime/powers (op.consertar), content/base/poderes/reparo.json | test_mt06_conserto | custo é tempo, não dinheiro (P-345) |
| MT-07 | feito | runtime/powers/node_catalog.gd, power_vm.gd (op.reagir_material), combat_resolver.gd (`_materials_take`), content/base/poderes/ressonancia.json, brasa_da_mata.json | test_mt07_poderes_miram_materiais_e_ferrugem | — |
| MT-08 | feito | editors/material_forge.gd, scenes/forja_materiais.tscn, editors/main_menu.gd, presentation/arena/arena.gd (teste_itens), content/ajuda/ajuda.json | capturas forja_simples, forja_avancado…, forja_especialista, laboratorio_amostras; bancada: test_aceite_etapa8… | telas conferidas por captura (P-349) |
| Aceite | feito | — | test_aceite_etapa8_material_criado_reage_na_luta_como_configurei | as telas são exercidas pelas mesmas chamadas, não por clique |

## Etapa 7 — conferência do revisor na 0.9.17: "sim, com ressalvas"

Achados altos resolvidos. Corrigidos na 0.9.18 os novos A, B, C, D (test_conferencia_viagem_maos_artigos_e_limiar). Pendentes: P-350, TI-05 (P-323), P-343.

## Etapa 7 — correções na 0.9.17

MO-04: corrigido (test_bicho_domado_continua_bicho_e_segue_o_dono). TI-03: corrigido no que a revisão apontou (test_soco_e_tiro_ferem_o_tita_por_partes, test_tita_grande_enxerga_e_acerta), com o limite P-343. CO-02 e CO-04: corrigidos (test_ia_alterna_golpes_e_sem_maos_nao_empunha). MO-01/MO-02: ninhos naturais por regra (test_ninhos_naturais_e_tita_descansa). TI-02: titã descansa. Textos: test_textos_de_monstros_e_titas_concordam. Proteções: test_protecoes_crianca_autoral_e_encarnado. Arquivo: tests/test_revisao_etapa7.gd (7 testes). TI-05 continua não medido (P-323). O texto abaixo é o veredito sobre a 0.9.15, mantido como registro.

## Etapa 7 — veredito da revisão independente (0.9.15): NÃO pronta

MO-04 **quebrado** (P-337). TI-03 **parcial** (P-338, P-339). CO-02 e CO-04 **parciais** (P-340 a, b). ES-01, MO-01, MO-02 e TI-02 feitos com ressalvas (P-340). TI-05 não medido (P-323). Onde a tabela da Etapa 7 acima diz "feito" para esses códigos, vale o que está aqui até a correção.

## Personagens low poly heroicos (0.9.16)

Teste novo: `tests/test_personagens_heroicos.gd` (3 testes, 106 verificações). Capturas: `docs/capturas/personagens/`.

| Item do pedido | Situação | Arquivos | Prova | Limite declarado |
|---|---|---|---|---|
| 1 Importar, conferir, registrar licença | feito | assets/quaternius/ (corpos, cabelos, trajes, animacoes, LICENCA.txt em cada), docs/LICENCAS_TERCEIROS.md | test_pacotes_no_projeto_e_troca_de_corpo_base | texturas reduzidas (DECISIONS 328) |
| 2 Corpo base (homem e mulher, medidas por osso) | feito | presentation/actor/hero_body.gd (`build`, `sex_of`, `_proportions`) | mesmo teste; test_traje_em_pecas… (limites de ombro e cabeça); capturas jhon_parado, mulher_parado | só a proporção Superhero (P-329) |
| 3 Animações, poses, expressões, voo | feito | actor_visual.gd (`_animate_hero`, `POSES_HEROI`), hero_body.gd (`_library`, `set_expression`) | test_ator_anima_equipa_e_troca_de_longe; capturas *_andar, *_golpe_espada, *_voo, *_raiva | sem boca; poses aproximadas; voo com nado (P-330) |
| 4 Traje em peças por região | feito | hero_body.gd (`default_outfit`, `_graft`, `_tint`) | test_traje_em_pecas_cabelo_cores_e_ficha_antiga | 2 trajes (P-329) |
| 5 Equipamento aparece como peça | feito | actor_visual.gd (`wear`, `_sync_worn_look`), world_effects_view.gd (`_sync_held_items`, `_sync_worn`) | test_ator_anima… (aparece, some, espada no osso da mão, corpo refeito); capturas vilg_armadura, jhon_golpe_espada | armadura de Vilg = ombreira + bronze (P-329); mochila continua cópia (P-330) |
| 6 Forja de Personagens | feito | editors/character_forge.gd (aba Traje, penteados), editors/forge_common.gd | capturas forja_traje, forja_cabelo (1366×768, barra cabe) | proporção sem opções; tela sem teste automático (P-332) |
| 7 Todos os personagens | feito | actor_visual.gd (`use_hero`), power_forge.gd, creation_stage.gd | capturas jhon_*, vilg_*, hab_parado, meu_universo | — |
| 8 Sombreamento liso | feito | materiais dos modelos (normais suaves), `SHADER_TRAJE` | capturas *_zoom_rosto | — |
| 9 Versão leve de longe | feito | actor_visual.gd (`_lod`, `set_far`, 55 m) | test_ator_anima… ("longe, o personagem usa o corpo leve") | é o corpo antigo, não um simplificado do novo |
| 10 Luz | feito | forge_common.gd (três pontos); sol com sombra já existia no mundo (weather_view.gd) | capturas forja_*, jhon_parado (sombra no chão) | sombra fraca com céu nublado (P-332) |
| Cuidados: fichas antigas, colisão e alcance iguais | feito | — | test_traje_em_pecas… (ficha antiga monta e não muda); test_ator_anima… (raio e altura iguais); bateria inteira sem mudança nos testes de combate | — |
| Cuidado: desempenho 10/50/100 antes e depois | **não feito aqui** | tools/medir_personagens.gd, docs/DESEMPENHO.md | só contagem de triângulos e desenhos | P-331 |
| Aceite: "o criador viu as capturas e disse que o visual deixou de parecer infantil" | **aguardando o criador** | — | — | — |

## Mundos: geração, organização e vida (docs/PEDIDO_MUNDOS.md)

Plano em seis fatias: DECISIONS 348. Testes em `tests/test_mundos.gd`; capturas em `docs/capturas/mundos/`.

| Seção do pedido | Status | Onde | Prova |
|---|---|---|---|
| 3 Hierarquia do mundo | parcial (0.9.19): continente → região → sub-região com nome; índole pesa no caráter, caráter multiplica densidades, feição ajusta mato e pedra. Falta: continente pela massa de terra, influência em bioma/localidade/pontos de interesse (P-352) | runtime/world/world_hierarchy.gd | test_mundos_hierarquia_influencia_o_que_vem_abaixo |
| 4 Identidade de cada mundo | parcial (0.9.19): relevo, temperatura, umidade, mar, gravidade, atmosfera, cores, tamanho. Falta: fauna, civilizações, arquitetura, magia, anomalias, física especial, comportamento dos habitantes | runtime/world/world_profile.gd, planet_generator.gd, planet_terrain.gd | test_mundos_identidade_perfis_e_conteudo_manual; capturas forja_mundos_* e jogo_* |
| 5 Densidade por categoria | parcial (0.9.21): 9 de 10 com efeito — falta acontecimentos (test_pontos_seguem_as_densidades). Na 0.9.19: 5 de 10 (P-351); vazio intencional ("Nada") funciona | planet_places.gd, planet_surface_view.gd, social_monsters.gd | test_mundos_densidade_muda_o_que_nasce, test_mundos_criaturas_seguem_a_densidade |
| 6 Zonas de influência | parcial (0.9.21): em volta de aldeia, vila, cidade e metrópole nascem fazendas, moinhos, pomares, torres, postos de troca, cercas, marcos; rareiam com a distância; ruínas ficam longe. Falta: estradas, patrulhas, movimento de habitantes (M4/M6) | runtime/world/world_points.gd `influence_at` | test_pontos_zonas_de_influencia; captura ponto_fazenda |
| 7 Geografia coerente | não feito (rios, clareiras, caminhos) | — | M4 |
| 8 Transições naturais | não feito (o bioma já varia por clima e altura; falta a faixa de transição desenhada) | — | M2 |
| 9 Pontos de interesse em 4 escalas | parcial (0.9.21): 38 tipos nas quatro escalas, por seed, ampliáveis por arquivo. Falta: colisão, uso por NPCs, edição em tela (P-357, P-358) | world_points.gd, content/procgen/pontos.json, presentation/planet/points_view.gd | test_pontos_quatro_escalas_e_dados_completos, test_pontos_achados_e_desenho; capturas ponto_* |
| 10 Ritmo de exploração | feito (0.9.21) para deslocamento a pé; em voo rápido não medido | world_points.gd `travel_rhythm`, tools/ritmo_mundo.gd | test_pontos_ritmo_de_exploracao |
| 11 Composições ambientais | parcial (0.9.21): 38 composições reutilizáveis e parametrizadas, em dados. Falta: criar na Forja (P-358) | runtime/world/world_compositions.gd, content/procgen/composicoes.json, presentation/world/piece_meshes.gd | test_composicoes_ambientais |
| 12 Cidades organizadas | não feito além do CityPlan que já existia | — | M5 |
| 13 Rede de caminhos | parcial (0.9.24): hierarquia estrada/caminho, liga destinos reais (vizinhança relativa), conexa dentro do alcance, desvia de ladeira e do mar; viagens usam. Falta: estradas da cidade emendadas, placas, pontes sobre rios da semente | runtime/planet/planet_roads.gd | test_estradas_rede_gerada_entre_lugares, test_estradas_rota_de_viagem |
| 14 Acontecimentos do mundo | não feito além da vida social que já existia | — | M6 |
| 15 História ambiental | não feito | — | M6 |
| 16 Verticalidade | parcial (0.9.19): só o relevo (plano a extremo) | world_profile.gd | test_mundos_identidade… |
| 17 Persistência das consequências | parcial: terreno alterado, posições e lugares ancorados sobrevivem à troca de perfil (0.9.19); terreno e pintura do criador gravados por cima da semente (0.9.22) | world_store.gd, planet_places.gd `set_fixed` | test_mundos_identidade… |
| 18 Geração híbrida | parcial (0.9.22): travar áreas (nada do criador mexe dentro) e restaurar o natural numa área (regeneração seletiva por cima da semente). Falta: regerar com outra semente, trava contra troca de perfil, camada temporária (P-362) | world_store.gd `toggle_lock`/`restore_terrain`, planet_terrain.gd `restore_area` | test_criador_restaurar_e_travar_area |
| 19 Editor de mundos | parcial (0.9.19): modo simples com os nove ajustes (Exploração e Atividade guardadas, sem efeito ainda), avançado (categorias, clima, cores, vistas de bioma/densidade/regiões, sementes não), especialista (JSON). Pintar, travar e restaurar entraram no modo criador do jogo (0.9.22). Falta: teste rápido de região | editors/world_forge.gd, runtime/world/world_preview.gd | test_mundos_previa_da_forja; capturas |
| 20 Perfis iniciais | feito (0.9.19): os dez pedidos; guardar, duplicar (partir de um e renomear), importar e exportar (JSON) — guardar/apagar sem teste automático (P-354) | content/procgen/mundos.json, world_forge.gd | test_mundos_identidade…; captura |
| 21 Otimização | não medido; rochas e mato extra usam o mesmo instanciamento das árvores | — | medir no notebook |
| 22 Análise de qualidade | parcial (0.9.25): vazio, congestionado, sobreposto, chão torto, sem estrada, repetição, transição brusca, peso de desenho, alagado, conflito de perfil; correções automáticas e marca "é de propósito"; vista no mapa. Falta: mundo inteiro, sem travar a tela, prédios sobrepostos, caminhos de NPC (P-368) | runtime/world/world_quality.gd, editors/world_forge.gd | tests/test_mundos_qualidade.gd; captura forja_qualidade.jpg |
| 23 Não só RPG | atendido pelo desenho (nada aqui exige campanha) | — | — |
| 24 Critérios 1 a 12 | 1 parcial, 2 parcial (0.9.21), 4 parcial (estradas, 0.9.24), 5 parcial (0.9.21), 6 feito menos acontecimentos (0.9.21), 7 parcial (a pé medido; ar não), 8 parcial (travas e grade por cima da semente, 0.9.22), 9 parcial (restaurar, 0.9.22), 11 feito, 12 parcial; 3 e 10 não feitos | — | — |

Revisão independente da Etapa 8 (0.9.18): **"Sim, com ressalvas"** — 442 testes, 0 falhas; aceite confere; seis achados médios corrigidos na 0.9.20 (DECISIONS 353; `test_revisao_e8_pecas_tipos_validacao_ferrugem_e_exclusao`); baixos e 23 defeitos injetados sem teste em P-355/P-356. MT-06: a conversa de conserto foi exercitada à mão pelo revisor, sem teste automático.
