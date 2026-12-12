# FORJA — Documento de continuidade

Para quem continuar o trabalho (outra sessão, outra pessoa): este arquivo diz onde o projeto
está e o que vem a seguir, sem depender da memória de nenhuma conversa. A fonte de requisitos é
`docs/especificacoes/` (216 seções + a ordem mestre de execução autônoma); a ordem de execução
por dependência está em `docs/ROADMAP_CONSOLIDADO.md`.

## Como verificar o estado real
- Testes: `bash tools/testar.sh <godot>` (falha em qualquer SCRIPT ERROR). Um grupo:
  `<godot> --headless --path . --script res://tests/run_tests.gd -- <filtro>`.
- Sintaxe: `<godot> --headless --path . --script res://tools/check_scripts.gd` (rodar `--import`
  depois de criar `class_name` novo).
- Capturas: `xvfb-run -a <godot> --path . --rendering-method gl_compatibility --resolution 1366x768 --script res://tools/capture.gd -- <cena> tools/_saida/<nome> <segundos…>`
  (cenas: menu, arena_lab, universo, mundo[:seed], mundo_viagem, cinema, cinema_exportar,
  planeta; variáveis FORJA_ALTO, FORJA_MAPA, FORJA_TELE, FORJA_VIAGEM, FORJA_ALT, FORJA_LATLON,
  FORJA_CAMADA; no Meu Universo: FORJA_PAINEL=<aba>, FORJA_POVOAR, FORJA_DRAMA=<dias>, FORJA_CRIADOR=1,
  FORJA_MAPA=1|regiao, FORJA_E2=encarnar|tecla|morrer|sair|gravar, FORJA_CAPITULOS=1; roteiros pela tela da Nova história:
  cenas historia_roteiro, historia_roteiro2, historia_roteiro3, historia_roteiro4).
- Vídeo pela linha de comando: `xvfb-run -a <godot> --headless --path . --script res://tools/cinema_cli.gd -- demo "Nome" 854x480 24 avi final`
  (`FORJA_RENDER=gl_compatibility` sem GPU).
- Versão: `core/forja.gd` (VERSION) = `versao.json` = `project.godot` (config/version).
  Cada versão vai para `main` (o ⟳ do jogo baixa dali). **Antes do commit da versão:**
  `git add -A && python3 tools/gerar_manifesto.py && git add manifesto.json` (o atualizador usa o
  manifesto para conferir o pacote e apagar com segurança o que saiu; `test_manifesto_do_repositorio`
  falha se ele ficar velho).

## Etapa atual
**Respostas do criador (09/12/2026)** — `docs/especificacoes/RESPOSTAS_DO_CRIADOR_E_ANEXO_VII_232_286.txt`
responde as 52 dúvidas e traz as §232–286 do Anexo VII. Vale daqui em diante:
- Fila depois do voo: (1) viagens autônomas planetárias, com os contratos mínimos de simulação
  distante, posição persistente, tempo, eventos e streaming antes ou junto; (2) fundação de áudio
  (Anexo VIII A0–A2) + clima básico; (3) simulação multiescala; (4) esqueleto e materiais;
  (5) Cinema 2–4; (6) civilizações e cidades. As §232–286 entram onde forem dependência.
- Lacunas de poder, nesta ordem: contratos comuns → tempo individual e campos → teleportar
  outros → invisibilidade/filtros de sentido → transformar em objeto/outra forma → elasticidade
  e vínculo de dor → regras locais em luta → parada global do tempo.
- Repositório público por enquanto: não mudar visibilidade nem histórico, não publicar material
  autoral novo; separar aos poucos motor, exemplos, saves e conteúdo autoral.
- Revisão curta por fatia, ampla a cada ~3 versões, as cinco completas nos marcos.
- Níveis de maturidade 0–5 nas matrizes; nível 5 só com validação humana/hardware-alvo.

**Júpiter etapa 4 — parte 1 feita na 0.7.0**: voo (propriedade `voo`, sem teto de velocidade),
varredura contra o chão em qualquer velocidade, origem que sobe com a altitude, anéis de chunks
pela altura/velocidade, horizonte em escala real (`HorizonView`), material comum do chão
(`PlanetShading`) e a correção do chão escuro (faces invertidas). **Parte 2 feita na 0.7.1**: lugares e regiões no
planeta, rotas geodésicas com grafo regional, meios de viagem, obstáculos (desvio, volta, parado),
viajante de corpo inteiro perto de você, assumir e soltar, globo com rotas. Etapa 4 fechada nos
critérios do §213 (11, 14, 15, 19); o que sobra está em P-151 a P-153. Próximo da fila: fundação
de áudio (Anexo VIII A0–A2) com clima básico.

**Áudio — fundação feita na 0.7.2** (`docs/RASTREABILIDADE_AUDIO.md`): auditoria (o jogo não tinha
som nenhum), eventos sonoros da simulação, audição dos NPCs, síntese de 15 presets, mixer com
canais, vozes 3D com prioridade, passos e quedas pelo material do chão, legendas de som. Clima básico
feito na 0.7.3: tempo determinístico por lugar e instante, chuva/neve/cinzas/tempestade, vento,
neblina, dia e noite pela hora solar, fundo sonoro, mascaramento para os NPCs. Simulação multiescala
(UV 3) — parte 1 feita na 0.7.5: níveis 0/1/2 por relevância, vida distante andando enquanto se
joga, população agregada por lugar com consequências, indicadores do mundo. EG 2 parte 1 na 0.7.6:
corpo em malha única com esqueleto (chamadas de desenho −27% no Laboratório), expressões pelo
estado, voo e pouso na pose, espaço de cor certo por renderizador. Cinema 2 feito na 0.7.7
(expressões e poses como clipes, objetos e voo de verdade, emoção e gesto na fala, cena narrativa e
demonstração de poder renderizadas). Cinema 3 feito na 0.7.8: diretor automático (a cena gravada
vira planos e cortes editáveis por pontos, 6 estilos misturáveis, planos julgados do começo ao fim,
registro com o porquê, versões diferentes da mesma luta). Cinema 4 feito na 0.8.0: F7 grava na
arena, replay no Cinema sem simular de novo, outro ângulo, momentos importantes opcionais.
Cidades parte 1 feita na 0.8.1 (geração hierárquica e metrópoles no planeta), parte 2 na 0.8.2
(dano e destruição gravados, gente na rua); civilizações parte 1 na 0.8.3 (Estados, governo,
economia, diplomacia). **Próximo:** interiores visitáveis, organizações e Oficina de Governos
(governos, economia — UV4/PJ5); EG 2 parte 2 (materiais, rosto) quando couber; itens
respondidos (fase com chão 6.3, nome do planeta 5.1, fixtures 2.3, benchmark 3.4, perfis 3.3, i18n
9.3, separação de universos 4.6); §232–286 onde forem dependência.

### Histórico da etapa anterior
**Forja de Poderes (Anexo VII, §217–231)** — "integração dos personagens e poderes" da ordem
mestre. Parte 1 feita na 0.6.0: auditoria (`docs/RASTREABILIDADE_PODERES.md`), `PowerInteraction`
(choque projétil × projétil/muralha por regra explícita → reação do universo → pressão, com
motivo), `DefenseRules` (defesas por domínio, dano composto, absolutos), reservas compartilhadas,
10 nós novos (89 tipos) e `op.defesa`. Próximo, nesta ordem:
- 0.6.1 (feita): `BeamSystem` (feixes e confrontos, §230), comportamentos de projétil
  (ricochete, gravidade, perseguir, retorno, dividir, orbitar, alterar no caminho; §226–228),
  arquétipo Emissor, crateras pedidas pela simulação (`terrain_impact`, gravadas no planeta).
  Captura: cena `feixes` (FORJA_FLUXO_A/B).
- 0.6.2 (feita): nove poderes incomuns na Anomalia (`test_poderes_incomuns`), IA com vários
  poderes, lacunas em `RASTREABILIDADE_PODERES.md`.
- Depois volta ao Projeto Júpiter etapa 4 (abaixo).

**Projeto Júpiter, etapa 4 — viagens em escala planetária** (Anexo VI §203–205, §207, §213 itens
11, 14–15, 19). Feitas: UV 1–2, EG 1, Cinema 0–1 (0.5.0), Júpiter 1 (0.5.1), 2 (0.5.2) e 3
(0.5.3).

Plano da etapa 4: horizonte distante (quadtree do globo no referencial local, abaixo dos chunks)
e voo/altitude com o LOD pela altura; lugares habitados e regiões do universo ancorados no
planeta (o `SettlementGenerator` ganha uma versão por célula da esfera); viagens com rota
geodésica + A* local perto do destino; viajantes vistos no mapa planetário e no caminho.

Etapa 3 (feita na 0.5.3) — como ficou:
1. Ruído de detalhe em precisão dupla (rede inteira 3D de 64 bits, gradiente, fBm) — o
   FastNoiseLite usa float de 32 bits e erra metros a 70 mil km (decisão 117, P-138).
2. `PlanetTerrain`: altura = geografia macro (`PlanetGenerator`) + detalhe local; grades de chunk
   uniformes em (s, t) (bordas iguais entre chunks vizinhos, inclusive entre faces); alterações
   de terreno (crateras) guardadas por chave de chunk de 64 bits.
3. Adaptador de chão para o `SimWorld` (mesma interface `surface_at` do terreno plano), no
   referencial local; `ground_at` segue a triangulação da malha.
4. Origem flutuante no jogo: `SimWorld.rebase(Transform3D)` (entidades, massas, efeitos) +
   apresentação (efeitos soltos, câmera). Novo referencial alinhado ao anterior (transporte
   paralelo do eixo x) para não girar a câmera.
5. `PlanetSurfaceView`: anéis de chunks (físico com colisão, visual, intermediário) em threads,
   nós reposicionados na troca de origem; horizonte distante com o globo.
6. `PlanetMode` (como o `WorldMode`): entrar, salvar posição (`PlanetCoord`), painel F4 do §212.
7. Menu: mundo novo escolhe formato **Planeta** (padrão) ou **Plano** (opcional); mundos planos
   existentes continuam iguais.
8. Testes: continuidade das grades, chão = malha, caminhada de 10 km com trocas de origem,
   persistência de posição e de cratera em chunk descarregado, memória limitada no streaming.

## Últimas implementações
| Versão | O quê | Arquivos principais |
|---|---|---|
| 0.4.3 | Viagens com rota a pé, duração, motivo, viajante no caminho | runtime/world/route_planner.gd, runtime/universe/universe_session.gd, presentation/world/world_mode.gd |
| 0.5.0 | FORJA Cinema etapas 0–1 | runtime/cinema/*, presentation/cinema/*, editors/cinema_studio.gd, tools/cinema_cli.gd |
| 0.5.1 | Júpiter 1: matemática planetária | runtime/planet/planet_math.gd, planet_spec.gd, planet_coord.gd, planet_quadtree.gd, local_frame.gd |
| 0.5.2 | Júpiter 2: geografia macro, globo, mapa planetário | runtime/planet/planet_generator.gd, presentation/planet/globe_view.gd, editors/planet_map_screen.gd |
| 0.5.3 | Júpiter 3: andar no planeta | runtime/planet/precise_noise.gd, planet_terrain.gd, planet_ground.gd, runtime/world/ground_source.gd, sim_world.gd (rebase), presentation/planet/planet_surface_view.gd, planet_mode.gd, presentation/arena/arena.gd, editors/main_menu.gd |
| 0.6.0–0.6.2 | Forja de Poderes: interações, defesas, feixes, projéteis, poderes incomuns | runtime/powers/power_interaction.gd, beam_system.gd, runtime/combat/defense_rules.gd |
| 0.7.0 | Júpiter 4 parte 1: voo, altitude, horizonte; fogo amigo e resistência ao controle como regras | runtime/entities/motion_controller.gd, runtime/planet/local_frame.gd, presentation/planet/horizon_view.gd, planet_shading.gd, planet_mode.gd |
| 0.7.1 | Júpiter 4 parte 2: viagens autônomas no planeta | runtime/planet/planet_places.gd, planet_regions.gd, planet_route.gd, planet_presence.gd, runtime/universe/universe_session.gd, presentation/planet/planet_mode.gd |
| 0.7.2 | FORJA Audio A0–A2 (fundação) | runtime/audio/*, presentation/audio/audio_runtime.gd, runtime/ai/combat_ai.gd (_investigate), tools/audio_amostras.gd |
| 0.7.3 | Clima básico e dia/noite, fundo sonoro | runtime/world/weather_system.gd, presentation/world/weather_view.gd, runtime/audio/* |
| 0.7.4 | Atualizador com manifesto (P-051) | core/updater.gd, tools/gerar_manifesto.py, manifesto.json |
| 0.7.5 | UV 3 parte 1: níveis de simulação, população agregada | runtime/universe/multiscale.gd, runtime/universe/distant_sim.gd (run_region), presentation/planet/planet_mode.gd, editors/universe_screen.gd |
| 0.7.6 | EG 2 parte 1: corpo com esqueleto, expressões, voo/pouso | presentation/actor/body_baker.gd, presentation/actor/actor_visual.gd, presentation/planet/planet_shading.gd, tools/expressoes.gd |
| 0.7.7 | Cinema 2: direção de personagens | runtime/cinema/cinema_model.gd, cinema_director.gd, presentation/cinema/cinema_stage.gd, presentation/actor/actor_visual.gd, editors/cinema_studio.gd, tools/cinema_cli.gd |
| 0.7.8 | Cinema 3: diretor automático | runtime/cinema/auto_director.gd, runtime/cinema/cinema_playback.gd (momentos), editors/cinema_studio.gd (Direção automática), tools/cinema_cli.gd (demo3), runtime/procgen/arena_generator.gd (borda) |
| 0.7.9 | Revisão: mundos descartados saem da memória (P-163); diretor com ação rápida (P-164) | runtime/world/sim_world.gd (dispose), runtime/cinema/cinema_playback.gd, runtime/cinema/auto_director.gd, tests/test_itens_b.gd |
| 0.8.0 | Cinema 4: gravação e replay | runtime/cinema/replay_recorder.gd, replay_store.gd, replay_player.gd, cinema_playback.gd (modo replay), cinema_model.gd (replay_scene), presentation/arena/arena.gd (F7, momentos), editors/cinema_studio.gd (Replays), editors/main_menu.gd (Configurações) |
| 0.8.1 | Cidades parte 1: geração hierárquica, metrópoles no planeta | runtime/city/city_plan.gd, presentation/city/city_view.gd, presentation/planet/planet_mode.gd (_update_cities), planet_surface_view.gd (mato fora da cidade), runtime/planet/planet_places.gd (metrópole), tools/cidade_amostra.gd |
| 0.8.2 | Cidades parte 2: dano/destruição persistentes, gente na rua | runtime/city/city_state.gd, runtime/city/city_crowd.gd, presentation/city/city_view.gd (entulho, refresh), presentation/planet/planet_mode.gd (_on_city_fx, multidão) |
| 0.8.3 | Civilizações parte 1: Estados, governo, economia, diplomacia | runtime/civ/civilizations.gd, content/procgen/governos.json, runtime/universe/multiscale.gd (advance_states), universe_session.gd (civs), presentation/planet/planet_mode.gd |
| 0.9.15 | Etapa 7: espécies, corpos não humanoides, monstros, titãs, Forja de Espécies; correções da conferência da Etapa 5 e da revisão da Etapa 6 | runtime/species/species.gd, runtime/social/social_monsters.gd, social_titans.gd, presentation/actor/creature_builder.gd, editors/species_forge.gd, content/procgen/especies.json, content/base/especies/, tests/test_especies_etapa7.gd |
| 0.9.16 | Personagens low poly heroicos (corpo de artista, traje em peças, animações, equipamento no corpo); correções N3 e N4 da conferência final das Etapas 5 e 6 | presentation/actor/hero_body.gd, presentation/actor/actor_visual.gd, presentation/vfx/world_effects_view.gd, editors/character_forge.gd, assets/quaternius/, tests/test_personagens_heroicos.gd |
| 0.9.17 | Correções da revisão independente da Etapa 7 | runtime/universe/universe_session.gd, runtime/social/social_monsters.gd, runtime/social/social_titans.gd, runtime/combat/combat_resolver.gd, runtime/ai/combat_ai.gd, runtime/world/spatial_hash.gd, runtime/entities/entity_state.gd, runtime/items/item_system.gd, tests/test_revisao_etapa7.gd |
| 0.9.18 | Etapa 8 — Materiais que reagem; correções da conferência da Etapa 7 | runtime/materials/materials.gd, runtime/items/item_system.gd, runtime/combat/combat_resolver.gd, runtime/social/social_crafts.gd, editors/material_forge.gd, editors/object_workshop.gd, content/procgen/materiais.json, content/base/materiais/, tests/test_materiais_etapa8.gd |
| 0.9.19 | Mundos M1: perfil, densidades, hierarquia, Forja de Mundos; pedido de mundos em docs/PEDIDO_MUNDOS.md; plano das seis fatias em DECISIONS 348 | runtime/world/world_profile.gd, world_hierarchy.gd, world_preview.gd, editors/world_forge.gd, content/procgen/mundos.json |
| 0.9.20 | Correções da revisão independente da Etapa 8 (DECISIONS 353) | runtime/materials/materials.gd, core/content/def_types.gd, content/procgen/materiais.json |
| 0.9.21 | Mundos M2: pontos de interesse, composições, zonas de influência, ritmo de exploração (DECISIONS 354–357) | runtime/world/world_points.gd, world_compositions.gd, presentation/planet/points_view.gd, presentation/world/piece_meshes.gd, content/procgen/pontos.json, composicoes.json |
| 0.9.22 | Mundos M3: modo criador (FM-01..04, FM-06 parcial, seção 18 parcial) — DECISIONS 358–362 | presentation/planet/creator_mode.gd, runtime/world/creator_history.gd, runtime/planet/planet_terrain.gd, runtime/world/world_store.gd |
| 0.9.23 | Mundos M4a: água do criador e nado (FM-05 parcial) — DECISIONS 363–365 | runtime/planet/planet_water.gd, presentation/planet/water_view.gd, runtime/entities/motion_controller.gd |
| 0.9.24 | Mundos M4b: estradas, pontes e viagens pela rede (seção 13, FM-10 parcial) — DECISIONS 366–369 | runtime/planet/planet_roads.gd, presentation/planet/road_view.gd |
| 0.9.25 | Mundos M4c: análise de qualidade do mundo (seção 22) — DECISIONS 370–371 | runtime/world/world_quality.gd, editors/world_forge.gd, runtime/world/world_points.gd |
| 0.9.31 | Mundos M6a: clima e luz por lugar (FM-07), editor de lugares (FM-09, resolve P-112) — DECISIONS 389–390 | runtime/world/world_store.gd, runtime/planet/planet_terrain.gd, planet_ground.gd, runtime/world/sim_world.gd, runtime/universe/universe_session.gd, presentation/ui/universe_panel.gd, presentation/planet/creator_mode.gd, planet_mode.gd |
| 0.9.30 | Mundos M5e: modelos glTF/GLB como peças (CN-08); painel da obra com os modos simples, avançado e especialista (CN-10). Construção da Etapa 9 completa (CN-01..10) — DECISIONS 387–388 | runtime/world/world_builds.gd, presentation/planet/build_panel.gd, presentation/planet/creator_mode.gd, build_view.gd |
| 0.9.29 | Mundos M5d: cidade pelo contorno com o gerador de sempre, ajuste à mão dos prédios (CN-06) — DECISIONS 384–386 | runtime/world/world_store.gd, runtime/planet/planet_places.gd, runtime/city/city_plan.gd, city_state.gd, presentation/city/city_view.gd, presentation/planet/creator_mode.gd, planet_mode.gd |
| 0.9.28 | Mundos M5c: obras na simulação — caixas para tiros e IA (CN-07), moradores, ferraria, ataques às muralhas e crônica (CN-09); CN-04 e CN-05 completos — DECISIONS 380–383 | presentation/planet/build_view.gd, runtime/universe/universe_session.gd, runtime/social/social_crafts.gd, runtime/planet/planet_presence.gd, runtime/universe/multiscale.gd |
| 0.9.27 | Mundos M5b: escolher/copiar/mover/agrupar/alinhar/pintar (CN-02), móveis e função (CN-05 parcial), dano e ruínas das obras na crônica (CN-04 parcial) — DECISIONS 376–379 | runtime/world/world_builds.gd, presentation/planet/creator_mode.gd, build_view.gd, planet_mode.gd, runtime/universe/universe_session.gd |
| 0.9.26 | Mundos M5a: construção por peças e plantas no modo criador (CN-01, CN-03; CN-02 e CN-04 parciais) — DECISIONS 372–375 | runtime/world/world_builds.gd, presentation/planet/build_view.gd, presentation/planet/creator_mode.gd, content/procgen/construcao.json, plantas.json |
| 0.9.14 | Etapa 6: família, gerações, biografia, grupos; equilíbrio e desempenho de universos longos; correções da revisão da Etapa 5 | runtime/social/social_groups.gd, social_family.gd, social_web.gd, social_talk.gd, social_rise.gd, social_plans.gd, runtime/story/narrator.gd, universe_world.gd, content/procgen/grupos.json, drama.json, core/content/def_types.gd, universe_panel.gd, tests/test_familia_etapa6.gd |
| 0.9.13 | Etapa 5: narrador, surgimento (4 níveis, pacto, virada), planos de vilão, rumor falso × verdadeiro; restos da conferência da Etapa 4 | runtime/story/narrator.gd, runtime/social/social_plans.gd, social_rise.gd, creator_hand.gd, social_talk.gd, content/procgen/situacoes.json, universe_world.gd, universe_panel.gd, tests/test_narrador_etapa5.gd |
| 0.9.12 | Correções da revisão independente da Etapa 4 (P-272 a P-285) | runtime/social/social_talk.gd, social_web.gd, content/procgen/conversa.json, presentation/ui/talk_panel.gd, universe_panel.gd, universe_world.gd, tests/test_social_etapa4b.gd |
| 0.9.11 | Etapa 4: vida social e conversa (medo, regras por universo, rumores que distorcem, conversa, recrutas, promessas, Relações) | runtime/social/social_talk.gd, social_web.gd, content/procgen/conversa.json, drama.json, presentation/ui/talk_panel.gd, relations_view.gd, universe_panel.gd, arena.gd, universe_world.gd, combat_ai.gd, tests/test_social_etapa4.gd |
| 0.9.10 | Conferência final da Etapa 3: histórias antigas mantêm o acontecimento, aviso do ajuste manual no passo 5, morto na cronologia bloqueia | runtime/universe/story_path.gd, editors/story_wizard.gd |
| 0.9.9 | Correções da revisão independente da Etapa 3 (P-245 a P-262): acontecimento remontado quando o elenco muda, problemas de elenco explicados, vilão no universo, gravação protegida, rascunho apagável, universo escolhido | runtime/universe/story_path.gd, editors/story_wizard.gd, editors/character_forge.gd, editors/event_editor.gd, presentation/arena/arena.gd |
| 0.9.8 | Etapa 3 do pedido de direção: Nova história em seis passos (sugestões, ficha simples, arquétipo, Laboratório com volta, lugar, papel no capítulo, rascunho, capítulos) | runtime/universe/story_path.gd, editors/story_wizard.gd, editors/main_menu.gd, editors/power_forge.gd, presentation/ui/universe_panel.gd, presentation/arena/arena.gd, tests/test_historia_etapa3.gd |
| 0.9.7 | Conferência final da Etapa 2: criança protegida pela idade, `release_instance` na sessão, piso das manchetes pelo tipo | runtime/universe/universe_session.gd, runtime/planet/planet_presence.gd, runtime/story/headlines.gd, editors/main_menu.gd |
| 0.9.6 | Correções da revisão independente da Etapa 2 (P-220 a P-233): viajante encarnado retoma a viagem, confirmações de viagem, repercussões do que você faz, crianças sem dano, fios e manchetes | runtime/social/social_web.gd, runtime/story/*, runtime/universe/universe_world.gd, runtime/combat/combat_resolver.gd, presentation/ui/universe_panel.gd, presentation/arena/arena.gd |
| 0.9.5 | Etapa 2 do pedido de direção: encarnar qualquer pessoa, papel de criador sem corpo, ambições, morte de quem você encarna, manchetes, fios, derrota ao vivo na história; pedido ganhou as Etapas 8 e 9 | runtime/story/*, runtime/universe/universe_world.gd, runtime/social/social_web.gd, presentation/planet/planet_mode.gd, presentation/ui/universe_panel.gd, presentation/arena/arena.gd, content/procgen/gameplay.json, tests/test_gameplay_etapa2.gd |
| 0.9.4 | Restos da conferência final da Etapa 1; Etapa 8 no pedido | presentation/ui/universe_panel.gd, docs/PEDIDO_DIRECAO_v1.md |
| 0.9.3 | Correções da revisão independente da Etapa 1 (P-198 a P-210): F8/F9, mapa com zoom e clique, realidade alternativa de verdade, painel completo, camadas com teste | presentation/arena/arena.gd (_in_my_universe), presentation/planet/planet_mode.gd (_map_zoom, _mark_size, _lift), runtime/universe/universe_session.gd (fork_universe), runtime/universe/universe_world.gd (map_destinations, autosave_due, advance_until_event), runtime/planet/planet_replay_ground.gd, core/content/universe_rules.gd, tests/test_camadas.gd |
| 0.9.2 | Etapa 1 do pedido de direção: mapa clicável, escala de tempo por ação, descansar, pedir item, painel com tudo, save contínuo, arena de região como laboratório, 1366×768 | runtime/universe/universe_world.gd, runtime/world/sim_world.gd (_ask_for_item), presentation/planet/planet_mode.gd (mapa), presentation/ui/universe_panel.gd (_create, _duel, atalhos), presentation/arena/arena.gd (_open_rest, _notification), editors/main_menu.gd (_fit_right), tests/test_meu_universo.gd |
| 0.9.1 | Heróis e vilões que surgem, família e gerações, artefatos na vida social, mão invisível; pedido de direção v1 vira a especificação | runtime/social/social_rise.gd, social_family.gd, social_items.gd, creator_hand.gd, presentation/ui/universe_panel.gd (_hand, _chronicle_tab), docs/PEDIDO_DIRECAO_v1.md, docs/RASTREABILIDADE_DIRECAO.md, tests/test_drama_surgimento.gd |
| 0.9.0 | Vida social e drama, fatia 1 (parte 3 do pedido de 10/12: A, B, C e G): sentimentos, memória, rumores, desejos, narrador, vinganças, herança, feitos | runtime/social/social_web.gd, content/procgen/drama.json, runtime/universe/multiscale.gd (advance_aggregates), presentation/ui/universe_panel.gd (_drama), tests/test_vida_social.gd |
| 0.8.8 | Nova história (parte 2 do pedido de 10/12): caminho guiado no Início, gravação no planeta e filme no Cinema | runtime/universe/story_path.gd, editors/story_wizard.gd, presentation/planet/planet_set.gd, presentation/arena/arena.gd (_story_begin/_story_end), tests/test_nova_historia.gd |
| 0.8.7 | Meu Universo (parte 1 do pedido de 10/12): porta única no planeta, você como instância, tempo que corre no mundo, painel J, ir até regiões, mundos planos migrados | runtime/universe/universe_world.gd, presentation/ui/universe_panel.gd, presentation/planet/planet_mode.gd, editors/main_menu.gd (_build_my_universe), tests/test_meu_universo.gd |
| 0.8.6 | Organizações parte 1: surgimento, antigas, membros e efetivo, recrutar/recusar, sucessão e racha, efeitos no Estado, missões, prestígio pelos feitos, reserva compartilhada, benefícios por cargo | runtime/civ/organizations.gd, runtime/civ/org_presence.gd, content/procgen/organizacoes.json, editors/universe_screen.gd (_orgs_box) |
| 0.8.5 | Interiores visitáveis: planta pelo id, andar atual ± 1, escada que o corpo sobe, caixa do prédio sai enquanto está aberto | runtime/city/interior_plan.gd, presentation/city/interior_view.gd, presentation/city/city_view.gd (_update_interior), tools/escada_fisica.gd |
| 0.8.4 | Revisão: índice espacial do cenário estático (P-170), teste do trovão sem acaso (P-169) | runtime/world/sim_world.gd (statics_near), runtime/ai/combat_ai.gd, runtime/powers/beam_system.gd |

## Decisões recentes
DECISIONS.md 101–188 (viagens, Cinema, planeta, poderes, voo, respostas do criador). As que mais pesam daqui para a frente: 113
(posições planetárias em precisão dupla fora do Vector3), 116 (referencial local por face),
117 (detalhe do terreno não pode vir do ruído de 32 bits em coordenadas globais).

## Últimos testes
0.5.3: 204 testes, 0 falhas (grupos novos: test_viagens, test_cinema, test_planeta_fundacao,
test_planeta_geografia, test_planeta_superficie). Custo medido aqui (CPU de nuvem, sem GPU):
chunk físico ~53 ms, visual ~14 ms, intermediário ~3 ms (`tools/bench_planeta.gd`). Exportação real de vídeo medida: 888 quadros
conferidos (`docs/RASTREABILIDADE_CINEMA.md`).

## Problemas conhecidos mais importantes
P-135 (lugares do planeta ainda sem construções), P-147 (no OpenGL a vista vai a ~10 km), P-139
(custo de montar chunks em GDScript), P-138 (ruído de 32 bits só na macro),
P-130/P-131 (busca e determinismo no Cinema), P-126 (no mundo só as viagens andam com o
relógio). Lista completa: `PROBLEMAS.md`.

## Próximas prioridades (depois da etapa 4)
UV 3 (simulação hierárquica, população agregada) → EG 2–3 (personagens, materiais, VFX, áudio)
→ Cinema 2–4 → civilizações/organizações/metrópoles → universo emergente → destruição em
escala → Cinema 5–7 → modos → refinamento → revisão final (poderes incomuns). Detalhes e
motivos em `docs/ROADMAP_CONSOLIDADO.md`.
