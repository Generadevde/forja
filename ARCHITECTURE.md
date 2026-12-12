# FORJA — Arquitetura

Godot 4.7.2 • GDScript tipado • Linux Mint (alvo) • renderizador padrão Mobile (ver DECISIONS.md).

## Camadas

```
core/            dados e serviços sem jogo: IDs, JSON atômico, biblioteca, relógio, barramento
runtime/         simulação (roda headless, testável sem cena)
  properties/    PropertySet: propriedades tipadas + modificadores
  powers/        catálogo de nós → compilador → IR → PowerVM; massas de energia; instâncias de poder
  combat/        CombatResolver: ÚNICO lugar que altera integridade
  entities/      EntityState (instância), ControlIntent, MotionController
  world/         SimWorld (um mundo/arena), SpatialHash, Sweep (CCD analítico)
  ai/            CombatAI por utilidade (usa os MESMOS verbos via ControlIntent)
  procgen/       ProcRng, bibliotecas de regras, geradores de poder/entidade/arena/encontro, runner
presentation/    só lê a simulação: atores, VFX, câmera, HUD, cenário, registro de visuais
editors/         menu principal, Forja de Personagem, Forja de Poderes
content/base/    conteúdo base somente leitura (JSON)
content/procgen/ regras do gerador (JSON, ampliável em user://forja/procgen)
tests/           suíte headless
tools/           capturas, benchmark, verificação de scripts
```

Regras: a simulação nunca referencia `presentation/` nem `editors/`. A apresentação nunca altera estado de jogo (só lê e mostra). O único autoload (`Forja`) é a raiz de composição: biblioteca, configurações, sessão e navegação.

## Fluxo de um tick (60 Hz)

```
arena._physics_process
  ├─ entrada do jogador → ControlIntent         (IA escreve o mesmo ControlIntent)
  ├─ SimClock.step(real_dt) → dt                (relógio único; hitstop e câmera lenta são escalas dele)
  └─ SimWorld.step(dt)
       ├─ CombatAI.update (entidades "ia")
       ├─ _apply_intent → PowerInstance (pressionar/segurar/soltar/aplicação) → PowerVM.run(IR)
       ├─ MotionController (move_and_slide ou integração headless)
       ├─ PropertySet.tick (durações, regen) + CombatResolver.tick_entity (golpes, retorno)
       └─ massas: na mão / projétil (varredura CCD) / ancorada → evento "acertar" no grafo
  EncounterRunner.tick → objetivo, ondas, vitória/derrota
```

## Dados

- Formato de intercâmbio e fonte de verdade do conteúdo do usuário: **JSON versionado** (`schema_version`, `revision`, `id`).
- Conteúdo do usuário em `user://forja/biblioteca/<tipo>/<id>.json` com envelope (cabeçalho + SHA-256), escrita atômica, 3 backups, lixeira.
- Tipos: `universo` (com `regras` = RuleSet e `propriedades_padrao`), `entidade`, `poder`, `grafo`, `snapshot`, `pacote`.
- Herança opcional (`herda`), dependências e detecção de ciclos; exclusão bloqueada por referências.
- Pacotes de exportação: manifesto + hashes canônicos; conflito de id → manter, substituir ou importar como cópia.
- Nunca carregar `.tres/.res` vindos do usuário (podem conter script).

## Propriedades

Pipeline: base → `somar` → `multiplicar` → `sobrescrever` (maior prioridade vence) → `minimo`/`maximo` de modificadores → limites da definição (`max` ou `max_de` outra propriedade) → limite de segurança finito. `teto: "sem_teto"` remove o máximo narrativo sem virar infinito. `chave@regen` é a taxa por segundo, também modificável. Modificadores podem ser **vinculados** a outra propriedade (`vinculo: {chave, escala}`), com guarda de ciclo.

## Poderes

- **Poder** = capacidade persistente (reserva, propriedades concedidas, formas, parâmetros, verbos, aplicações, permissões de operação).
- **Verbo** = um grafo (JSON) com eventos `pressionar`, `segurar`, `soltar`, `acertar`, `cancelar`.
- **Aplicação** = macro de verbos existentes (passo "segurar" fica ativo enquanto a tecla estiver pressionada).
- Compilador: valida tipos de porta, nós/portas inexistentes, fluxo para nó de dados, uso antes de definir, ciclos de fluxo e de dados, eventos duplicados, permissões; gera IR com registradores, desvios e fontes (constante/registrador/parâmetro). Cache por grafo+revisão.
- VM: orçamento de instruções, profundidade de eventos, trace opcional (F3), falha parcial sem derrubar o grafo, transações em `transferir`.
- Ordem de parâmetros: passo da aplicação → verbo → poder → padrão do grafo → padrão do nó.

### Como acrescentar um verbo novo (sem código)
Crie um JSON `tipo: "grafo"` com nós do catálogo e referencie no poder (`verbos: [{id, nome, grafo}]`). Se faltar uma **operação**, isso é extensão do motor: implemente o nó em `power_vm.gd`, registre em `node_catalog.gd` e o teste `test_catalog_every_node_has_real_implementation` cobra a implementação.

### Confronto e defesas (Anexo VII, 0.6.0)
- `PowerInteraction` (em `SimWorld.interactions`): traços de uma massa (energia, densidade, estabilidade, natureza, elemento, etiquetas, forma, absoluto) vêm do poder. `_mass_clashes` varre o movimento relativo das massas em voo; o choque segue regra explícita (`interacoes` do poder, por prioridade) → reação do universo (`regras.reacoes`) → pressão. Resultado e motivo em `interactions.log` e na crônica.
- `DefenseRules`: `defesas` da ficha + `memory.defesas_temp` (op.defesa). `CombatResolver.damage(…, flags)` aplica na ordem converter → imune → inverter → absorver → refletir → resistir/vulnerável e guarda `last_defense` (motivos, indeterminado). `damage_from_power` divide o dano pelos `componentes_dano` do poder.
- Feixes (0.6.1): `BeamSystem` (em `SimWorld.beams`, passo depois do movimento e antes das massas) guarda `PowerBeam` (sustentado por `op.feixe`, pago por segundo) e `BeamClash` (ponto, carga, instabilidade, aliados). A apresentação (`VfxRuntime._sync_beams`) só lê `path` e os confrontos.
- Projéteis (0.6.1): `EnergyMass.behavior` (ricochete, gravidade, perseguir, retorno), `orbit` (estado `orbitando`) e `override` (elemento/natureza trocados no caminho); `SimWorld.split_masses`, `orbit_masses`, `turn_toward`. Crateras: sinal `terrain_impact`, gravado pelo `PlanetMode`.
- Poderes incomuns (0.6.2): defesa "atravessar" e condição `chance`; `DefenseRules.shields_from` protege de efeitos que não são dano; `SimWorld.convert_side` (controle da vontade, com volta e janela de resistência); `propriedade_fase` no `MotionController`; `op.invocar` com `@conjurador`; IA escolhe entre todos os poderes (`ControlIntent.select_power`).
- Reserva compartilhada: `PowerInstance.reserve_props` devolve o poço do mundo (`SimWorld.shared_pool`) quando o poder tem `reserva_compartilhada`; os poços regeneram no passo e vão no snapshot.

### Voo e escala (Júpiter etapa 4, 0.7.0)
- `MotionController._fly` e `integrate_swept` (varredura contra o chão que segue o relevo); `EntityState.flying`; intenções `fly_toggle`, `descend_held`, `look_dir`.
- `LocalFrame.maybe_rebase`: origem também sobe com quem voa alto; volta ao nível médio perto do chão.
- `PlanetMode`: decide `min_ring`/`enabled` da superfície pela altura e velocidade, atualiza o `HorizonView` (horizonte em escala real, cortado onde há chunks), ajusta alcance da câmera e neblina; `PlanetShading` é o material comum.

### Viagens no planeta (Júpiter etapa 4, 0.7.1)
- `runtime/planet/planet_places.gd` (lugares por célula da quadtree), `planet_regions.gd` (regiões do universo → lugares, gravado em `regioes_planeta`), `planet_route.gd` (A* regional + geodésicas + contorno de áreas bloqueadas; `point_at`, `progress_near`, `first_block`).
- `UniverseSession`: `attach_planet`, `region_planet`, `travel_means`, `plan_planet_trip`, `planet_dir`, `blockades`/`add_blockade`, `replan_from`; viagens com `planeta: true` andam por `_advance_planet_travel`.
- `runtime/planet/planet_presence.gd`: o universo em volta de quem joga (regiões e viajantes de corpo inteiro), sem desenho; o `PlanetMode` mostra (avisos, nomes dos lugares, globo M com rotas).

### Áudio (Anexo VIII, 0.7.2)
- `runtime/audio/sound_world.gd`: eventos sonoros da simulação (de `bus.fx`, derrotas, passos e quedas), audição dos NPCs (`heard`), sinal `emitted`. `sound_profiles.gd`: perfis de referência (o universo troca pela regra `sons`), passos e materiais. `audio_synth.gd`: síntese procedural e cache de WAV. `voice_pool.gd`: prioridade, virtualização, volume, direção.
- `presentation/audio/audio_runtime.gd`: 24 vozes 3D, canal do mixer pelo evento, legendas de som, mono; acompanha a troca de origem.
- Chão: `GroundSource.material_at` (plano: bioma do terreno; planeta: bioma do ponto; arena: pedra).

### Clima e dia/noite (0.7.3)
- `runtime/world/weather_system.gd`: tempo por lugar e instante (determinístico), climas impostos, direção do sol (`sun_enu`). `GroundSource.place_climate`/`north_at` (plano, planeta, arena).
- `SimWorld.weather` (a cada segundo), `impose_weather`, `universe_time` (dia do universo às 8 h); `SoundWorld` usa `ruido_db` (mascaramento) e faz trovões.
- `presentation/world/weather_view.gd`: chuva/neve/cinzas, céu, neblina, sol pela hora solar, lua, relâmpago (respeita reduzir flashes), linha do tempo na HUD; fundo sonoro de vento, chuva e pássaros no `AudioRuntime`.

### Simulação em escalas (UV 3, 0.7.5)
- `runtime/universe/multiscale.gd`: `classify` (níveis 0/1/2), `tick` (DistantSim uma região por vez via `DistantSim.run_region`), população agregada (`ensure_population`, `advance_aggregates`, `note_violence`, `under_blockade`) e `indicators`; `UniverseSession.advance` também avança os agregados.
- `PlanetMode`: chama o `Multiscale` depois da presença, marcadores do nível 1, violência perto de lugares de corpo inteiro, linha "Escalas" no F4.

### Corpos (EG 2, 0.7.6)
- `presentation/actor/body_baker.gd`: peças → malha única com Skeleton3D (ossos = juntas), shader compartilhado (cor sRGB em CUSTOM1, PBR em CUSTOM0, brilho por personagem), `sync` das juntas para os ossos. `ActorVisual` monta como antes, junta (`bake_body`), expressões (`EXPRESSOES`, `expression_for`), voo e pouso.
- `tools/expressoes.gd`: retrato das expressões; `tools/capture.gd` imprime chamadas de desenho (`FORJA_SEM_FUSAO=1` compara com o corpo por peças).

### Cinema — direção de personagens (Etapa 2, 0.7.7)
- `CinemaModel`: ações `expressao`, `pose`, `pegar_item`, `soltar_item`, `entregar_item`, `voar_ate`; `EMOCOES`, `POSES`; `visual_at` (rosto e pose no instante t); assistente "narrativa"; validação de emoções, poses e gestos.
- `CinemaDirector`: canais "rosto"/"pose" (só apresentação), "objeto" (ItemSystem), voo no canal de movimento. `CinemaStage._present` escreve `memory.emocao`/`cinema_pose` a partir da linha do tempo; `ActorVisual.POSES_CORPO`.
- `tools/cinema_cli.gd -- demo2`: cena narrativa + demonstração de poder.

## Combate

`CombatResolver` lê as chaves do RuleSet (`propriedade_integridade`, `propriedade_resistencia`, `dano.k_resistencia`, `derrota.limite`, `impulso_max`, `hitstop_mult`, `gravidade`). Derrota por entidade: `morrer`, `incapacitar` (imortal volta), `retorno` com condição genérica (`proximidade_tag`, `propriedade`). Projéteis: varredura segmento×cápsula/caixa/cilindro/chão por tick (sem atravessar a 800 m/s). Choque com muralhas e com explosões.

## Geração procedural (cap. 28)

`ProcRng` hierárquico → `PowerGenerator` (só verbos existentes) / `EntityGenerator` / `ArenaGenerator` → `EncounterGenerator` (orçamento de ameaça, fonte minhas/gerado/mistura, leis alternativas, validação e simulação IA×IA) → `EncounterRunner` (objetivo, ondas, resumo sem invenção). `GeneratedContent` converte qualquer gerado em itens normais da biblioteca.

## Apresentação substituível (cap. 29)

- `VisualRegistry.create_actor(e, corpo)`: hoje `ActorVisual` procedural; registre outro construtor para `corpo.modelo_tipo` (ex.: `glb` com Skeleton3D) sem tocar na simulação.
- `ActorVisual` usa juntas com nomes do futuro esqueleto e expõe `get_socket()`.
- `VfxRuntime` reage a `mass_added/mass_removed` e a eventos `fx` (impacto, explosao, revestir…); a forma escolhe o visual por `formas.<x>.visual`.
- Interface em código (`Style`), sem arquivos binários; layout segue `docs/referencias/`.

## Fase 2 — operações do mundo
`runtime/world/world_effects.gd` guarda o que vive além de um tick: campos (atrair, repelir, direcional, tempo, estado), portais (pares com transformação de posição e velocidade), telecinese (presos e arremessados), investidas (varredura contínua), invocações e histórico para retorno. `runtime/combat/status_system.gd` aplica os **estados definidos no universo** (modificadores, dano por segundo, pilhas, cancelamentos, imunidades, bloqueio de ações). A escala de tempo é por entidade e por massa, num relógio só.

## Forja de Eventos (cap. 30)
```
content/.../eventos/*.json ──► EventDirector (runtime/events/event_director.gd)
                                 ├─ gatilhos (biblioteca observada, agendados, surpresa)
                                 ├─ instâncias: papéis → entidades, etapas ativas, objetivos, variáveis
                                 ├─ ações → SimWorld / CombatResolver / StatusSystem / transform_entity
                                 ├─ bus.narrative ──► EventPresenter (letreiros, falas, clima, câmera, fenômenos)
                                 └─ desfecho ──► UniverseState (runtime/events/universe_state.gd, escrita atômica)
EventGenerator (runtime/procgen/event_generator.gd) gera eventos comuns a partir de textos da biblioteca.
```
Reações vêm da IA: `ai_state.comportamento` = civil | fugir | abrigar | pedir_ajuda | observar | intervir → combater | proteger | explorar; relações entre equipes em `SimWorld.team_rel`; rivalidades do universo puxam o alvo.

## FORJA Cinema (anexo V, 0.5.0)
- `runtime/cinema/cinema_model.gd` — dados da produção (tipo `cinematica` da biblioteca): cenas, atores (elenco congelado), trilhas (câmera, corte, ator, diálogo, texto, luz), clipes e quadros-chave; edição (mover, redimensionar, dividir, duplicar, travar, silenciar, isolar, encaixar), enquadramentos pelo tamanho do ator, validação com o lugar do problema, assistentes.
- `runtime/cinema/cinema_timeline.gd` — avaliação SEM estado das trilhas avaliáveis (câmera, cortes, luz, textos, falas) e curvas de interpolação; SRT.
- `runtime/cinema/cinema_director.gd` — clipes de ator → `ControlIntent` a cada passo (canais movimento/poder/controle); só para a frente; registro com resultado e motivo.
- `runtime/cinema/cinema_playback.gd` — UMA cena num `SimWorld` de laboratório (arena do bioma), passo fixo de 1/60 s, remontar para buscar para trás, amostras de pose a 30 Hz para arrastar o cursor sem rodar lógica.
- `runtime/cinema/auto_director.gd` — diretor automático (Etapa 3): momentos da cena gravada (`CinemaPlayback.moments` + poses), estilos (`ESTILOS`, `mix`), candidatas por plano/lado/ângulo, pontos (clareza, estilo, composição, eixo, repetição, obstáculos, corpos, distância) julgados no plano inteiro, registro das decisões; `apply` troca as trilhas "auto" da cena (cortes + câmeras) e `direct_scene` simula e aplica. Não toca a simulação.
- `runtime/cinema/replay_recorder.gd` — gravação estruturada (Etapa 4): amostras incrementais de corpos/massas/feixes/campos, acontecimentos, instantâneos, cópia das definições; buffer circular com `mark()`/`moment_captured` para momentos importantes; `build(t0, t1)` monta o trecho.
- `runtime/cinema/replay_store.gd` — gravações em `user://forja/replays` (ZSTD + índice), proteção, limite de espaço.
- `runtime/cinema/replay_player.gd` — leitura: pose interpolada por corpo, massas/feixes/campos no instante, acontecimentos, `compat()`.
- `CinemaPlayback` em modo replay (`scene.fonte.tipo == "replay"`): mundo sem simular, bonecos postos no estado gravado a cada passo, efeitos reemitidos com ids traduzidos; `CinemaModel.replay_scene` cria a cena; arena: F7 (`gravar_replay`) e buffer dos momentos.
- `presentation/cinema/cinema_export.gd` (era runtime/cinema até a 0.9.3) — trabalho de renderização (cópia da produção), sobreposição de resolução só no modo filme, argumentos da instância separada, leitor de AVI que conta quadros, FFmpeg opcional.
- `presentation/cinema/cinema_stage.gd` — palco: cenário (ArenaBuilder), visuais (VisualRegistry), efeitos (VfxRuntime), câmera e luz da timeline, textos; modo ao vivo × amostra.
- `presentation/cinema/cinema_render.gd` + `scenes/cinema_render.tscn` — ponto de entrada da exportação (Movie Maker, `--fixed-fps`): quadro i = instante i/fps.
- `presentation/cinema/timeline_view.gd` + `editors/cinema_studio.gd` — estúdio.
- Autoridades não mudam: PowerVM (poderes), CombatResolver (combate), ItemSystem (itens), UniverseSession (instâncias vivas). O Cinema só coordena.

## Planeta — Projeto Júpiter (anexo VI, 0.5.1)
- `runtime/planet/planet_math.gd` — vetores em precisão dupla (PackedFloat64Array), esfera cúbica equiangular (face ↔ direção), lat/lon, slerp geodésico.
- `runtime/planet/planet_spec.gd` — configuração do planeta (raio de Júpiter por padrão; gravidade, atmosfera, dia, ano, inclinação, luas, oceanos… vêm das regras) e números derivados.
- `runtime/planet/planet_coord.gd` — localização (face, chunk, metros locais, altitude), conversão global ida e volta, chave de chunk de 64 bits, distâncias pela superfície e em linha reta, JSON.
- `runtime/planet/planet_quadtree.gd` — nós por chave, filhos, pai, vizinhos entre faces, seleção por distância.
- `runtime/planet/local_frame.gd` — referencial local da física (origem flutuante), "para cima" e gravidade radial em cada ponto, transformação de troca de origem.
- `runtime/planet/planet_generator.gd` — geografia macro (agrupamento, continentes com mar calibrado, cordilheiras, colinas, vulcões, clima, biomas) e cores das camadas do mapa.
- `presentation/planet/globe_view.gd` + `editors/planet_map_screen.gd` (`scenes/planeta.tscn`) — globo com LOD por quadtree e o mapa planetário.
- `runtime/planet/precise_noise.gd` — Perlin 3D em precisão dupla (rede de inteiros de 64 bits).
- `runtime/planet/planet_terrain.gd` — altura da superfície (macro em rede fixa + detalhe + alterações por chunk), grades de chunk, entrada em terra firme.
- `runtime/world/ground_source.gd` + `runtime/planet/planet_ground.gd` — o chão que o `SimWorld` consulta (plano ou planeta, mesma triangulação da malha).
- `runtime/world/sim_world.gd: rebase(t)` e `world_effects.gd: rebase(t)` — origem flutuante na simulação.
- `presentation/planet/planet_surface_view.gd` — anéis de chunks em threads no referencial atual; `presentation/planet/planet_mode.gd` — o Mundo Principal no planeta (entrar, trocar origem, salvar posição, F4, globo no M).
- Matriz e plano de migração: `docs/RASTREABILIDADE_JUPITER.md`.

## Cidades (0.8.1)
- `runtime/city/city_plan.gd` — plano hierárquico: território, distritos (Voronoi), malha + avenidas + radiais + anéis, marcos com quadra reservada, `tile(t)` (quadras, lotes, edifícios, abertos) sob demanda, `roads_in_tile`, `skyline()`, chão em grade de 8 m e água em grade de 16 m (cache).
- `presentation/city/city_view.gd` — ladrilhos detalhados (um mesh por ladrilho, shader de fachada), silhueta por supertile refeita só em volta da área detalhada, colisão (StaticBody com caixas exatas + caixas da simulação), noite.
- `PlanetMode._update_cities` — abre/fecha cidades perto (referencial tangente fixo por lugar), mato fora delas (`PlanetSurfaceView.set_tree_exclusions`); `PlanetPlaces` ganhou a metrópole.
- `tools/cidade_amostra.gd` — imagens de uma cidade sem o planeta (aérea, do alto, rua; dia/noite).
- **Camadas (0.9.3)**: `tests/test_camadas.gd` confere que runtime/ e core/ não citam presentation/, editors/ nem scenes/ (exceção: `core/forja.gd`, a casca do aplicativo). `runtime/planet/planet_replay_ground.gd` (chão das gravações do planeta), `core/content/universe_rules.gd` (leis editáveis), `presentation/cinema/cinema_export.gd` e `presentation/ui/tutorial_overlay.gd` (movidos).
- `runtime/social/social_web.gd` (0.9.0) — **vida social e drama** em `state.data.social` (`UniverseSession.social()`): sentimentos A→B, `_meet` (idade, família, vínculos e mestre da ficha), convivência por região, rumores e segredos, desejos (`desires`/`act`), narrador (`_narrator`/`_situation`), enfrentamentos fora da tela (`_confront`, `kill`, `_legacy`), perseguições entre regiões, crônica por frases-modelo (`line`, `content/procgen/drama.json`) e feitos. Anda em `Multiscale.advance_aggregates` (dias inteiros desde `desde`; quem está de corpo inteiro não tem nada físico nos dados). `SocialWeb.populate` povoa uma região pelo `HeroSheetGenerator`. Painel J: aba Drama.
- `runtime/social/social_talk.gd` (0.9.11, Etapa 4) — **conversa, recrutas, juramentos e promessas** (`SocialWeb.talk`): `options`, `say`, `greeting`, `recruit`, `leave`, `backing`, `promise`, `check_promises`, `step`; dados em `social.seguidores`, `social.juramentos`, `social.promessas`; falas em `content/procgen/conversa.json`. No `SocialWeb`: medo (`ME`), `event_mult`/`event_rules`, memória com fonte, rumor com `versoes` (`_distort`, `hear`, `beliefs`), `relations_report`, `romance_locked`, `_mark_full` (limite por região). No `UniverseWorld`: `can_talk`, `talk_begin`, `talk_say`, `talk_end`, `mark_followers`. Telas: `presentation/ui/talk_panel.gd` (tecla F), `presentation/ui/relations_view.gd`.
- `runtime/social/social_groups.gd` (0.9.14, Etapa 6) — **grupos com agenda** (`SocialWeb.groups`; `social.grupos`): `found`, `found_from_def`, `join`, `leave`, `split`, `leak`, `on_death`, `step`/`_week`, `describe`; tipos em `content/procgen/grupos.json`; tipo de definição "grupo" em `DefTypes`. `SocialFamily`: `rate`, `_old_age`, `_come_of_age`, `_newcomers`; `social.herdado`. `SocialWeb`: `_succession`, `titles`, `family_tree`, `biography`, `give_up`, caches por passo (`_def_rules`, `_place_cache`, `_fast`).
- `runtime/materials/materials.gd` (0.9.18, Etapa 8) — **materiais que reagem**, só leitura: peças e material de um item, reações (limiar, escala), estado nas propriedades do item (`mat_<estado>`), fatores de efeito, texto da ficha, custo de conserto, bancada. Quem muda o mundo é `ItemSystem` (`material_react`, `material_hit`, `material_repair`, `_apply_material`), chamado por `CombatResolver` (dano, escudo, golpe) e pelos nós `op.reagir_material`/`op.consertar`. Fora da tela: `runtime/social/social_crafts.gd` (ofícios, conserto, ferrugem). Editor: `editors/material_forge.gd`.
- `presentation/actor/hero_body.gd` (0.9.16) — **corpo novo dos humanoides** (só apresentação): monta corpo base + traje em peças + cabeça + cabelo num esqueleto de 65 ossos, tinge, aplica medidas por osso, liga a biblioteca de animações e a expressão. `ActorVisual` usa-o quando a forma é humanoide (`use_hero`), escolhe a animação pelo estado da entidade, troca para o corpo de blocos a mais de 55 m e recebe o equipamento vestido (`wear`). Itens na mão ficam num `BoneAttachment3D` (`bone_anchor`). Nada em runtime/ ou core/ sabe disso.
- `runtime/species/species.gd` (0.9.15, Etapa 7) — **espécies**: leitura da definição `especie` e das regras de `content/procgen/especies.json` (anatomias, relações, corpo e nome de um indivíduo, ficha de bicho). Sem estado. `SimWorld._apply_body_and_props` usa para colisão, golpes naturais (`EntityState.natural`), propriedades e poderes inatos; `ItemSystem` para onde equipa e para o vínculo.
- `runtime/social/social_monsters.gd` (0.9.15) — **ninhos e bestiário** (`SocialWeb.monsters`; `social.monstros`, `social.bestiario`): passo diário próprio (sorteio próprio), ataque, migração, caçada, domar, senhor.
- `runtime/social/social_titans.gd` (0.9.15) — **titãs** (`SocialWeb.titans`; `social.titas`): criar (ficha GERADA), despertar, rota, evacuação, reação das organizações, heróis, combate por partes fora da tela, acontecimento de fases para o EventDirector.
- `runtime/universe/universe_world.gd` `creatures_live` (0.9.15) — o que disso aparece de corpo inteiro: bando do ninho (equipe 50, não é instância), bicho domado ligado ao dono, titã com partes e fases; devolve os avisos. `presentation/actor/creature_builder.gd` monta os corpos não humanoides; `editors/species_forge.gd` é a Forja.
- `runtime/story/narrator.gd` (0.9.13, Etapa 5) — **narrador** (`SocialWeb.narrator`): padrões (`patterns`, `save_user_pattern`), `candidates`, `open`, `step`, `fire`/`_do`, `pending_live`, `live_event_def`, `live_done`; estado em `social.narrador`. `runtime/social/social_plans.gd` — **planos de vilão**, reação dos heróis e gente atraída pela fama (`SocialWeb.plans`; `social.planos`, `social.dominios`). `UniverseWorld.narrator_live` liga a situação madura ao EventDirector. `SocialRise`: `rate`, `region_free`, `_power_changes`, `_review_sides`, `turn`. `CreatorHand`: `true_facts`, `spread_rumor(…, fato)`.
- `runtime/social/social_rise.gd` (0.9.1) — surgimento de heróis e vilões (`step`, `_trigger`, `alignment`, `awaken`, `promote`, `erase`); `social_family.gd` — filhos, adoção, herança de traços/dom/rancores, crescimento; `social_items.gd` — itens notáveis (achado, cobiça e disputa, quem vem de longe, mudança de quem carrega); `creator_hand.gd` — mão invisível (`social.intervencoes` + `causa` nas consequências). Todos pendurados no `SocialWeb` (`rise`, `family`, `items`, `hand`) e andando no mesmo passo diário. Painel J: abas Drama (surgidos, regra) e Mão invisível; Crônica com o filtro "minhas intervenções".
- `runtime/universe/story_path.gd` (0.8.8) — **Nova história**: histórias no universo (`historias`), ideia → título/resumo, acontecimento de confronto no formato da Forja de Eventos, instância do herói, preparar o "viver", capítulo jogado/filmado na crônica, filme do Cinema com direção automática. `editors/story_wizard.gd` (cena `nova_historia.tscn`) é a tela; a arena começa o acontecimento e grava quando `nav.historia` (`_story_begin`/`_story_end`). `presentation/planet/planet_set.gd` remonta o pedaço do planeta e as cidades no Cinema. `ForgeCommon.back_button` + `nav.voltar` para voltar das Forjas e do Cinema.
- `runtime/universe/story_path.gd` (0.8.x; Etapa 3 na 0.9.8) — **Nova história** em dados: `create`, `drafts`, `suggest_*`, `library_cast`, `archetypes`, `archetype_power`, `quick_character`, `give_power`, `lab_nav`, `new_place`, `build_event`/`save_event`, `prepare_play` (papel heroi|vilao|criador), `played`, `make_film`, `filmed`, `chapters`. Tela: `editors/story_wizard.gd` (seis passos); entradas: Início, painel do universo ("✎ Nova história", Crônica → Capítulos).
- `runtime/story/` (0.9.5, Etapa 2) — **gameplay em dados**, sem tela: `ambitions.gd` (`Ambitions.of`: até 3 ambições derivadas do estado; `where_rid`, `nearest_region`), `headlines.gd` (`Headlines.since/score/rules/mark_read`: manchetes pela importância, regras em `content/procgen/gameplay.json` + `state.data.manchetes_regras`), `story_threads.gd` (`StoryThreads.derive/refresh/list/closed` em `state.data.fios`, via `UniverseSession.threads()`; atualizado em `Multiscale.advance_aggregates` uma vez por dia do universo enquanto você anda, e uma vez no fim de cada avanço pelo painel; `fios.expirados` guarda o que expirou).
- Etapa 2 no `UniverseWorld`: `can_incarnate`, `incarnate`, `leave_body`, `is_creator`, `_resolve_falls` (derrotas ao vivo → `SocialWeb.live_defeat`; morte de quem você encarna), `_live_threads`. Na apresentação: `PlanetMode.incarnate/leave_body/_enter_as_creator/nearest_person/map_people/_tick_identity`, `Arena._is_eye/_incarnate_near`, `UniversePanel._headlines/_threads/_who_block`. O criador é o `EntityState` "olhar" criado em `EncounterRunner._spawn` (fora de `world.entities`).
- `runtime/universe/universe_world.gd` (0.8.7) — **Meu Universo**: o universo vivido no planeta. Você como instância (`attach_player`, `sync_player`), presença das regiões e viajantes (`PlanetPresence`, agora com escala de tempo e `unload_all`), multiescala, decisões de partir por hora, itens soltos no planeta, passar o tempo (`advance_hours`), técnicas pendentes (`pending_all`/`decide`), regiões e pessoas para o painel, ir até uma região (`go_to`), mandar viajar, trocar de personagem, `ensure_planet` (cria ou migra o mundo plano). `presentation/ui/universe_panel.gd` — painel J. `PlanetMode` usa o UniverseWorld; `EncounterRunner` cria o jogador a partir do registro da instância. `DistantSim._summary` escreve o que cada região fez na crônica. **0.9.2**: `scale_now`/`in_action` (escala por ação), `rest`, `go_to_dir`/`trip_to` (qualquer ponto do planeta), `_ask_rule` (pedir item pela vida social, ligado em `SimWorld.ask_rule`). `PlanetMode`: mapa clicável (`map_destinations`, `go_region`, `go_dir`), rótulo da escala, save a cada 5 min. `SimWorld._ask_for_item`: "pegar" sem item ao alcance pede a quem está perto.
- `runtime/civ/organizations.gd` (0.8.6) — organizações em `state.data.organizacoes`: surgimento por motivo (Estado e personagens), antigas por Estado, semana de cada uma (recrutar, sair, sucessão e racha, recursos, efeitos no Estado, missões, relações, fim), `credit` pelos feitos; tipos em `content/procgen/organizacoes.json`. `runtime/civ/org_presence.gd` — no mundo carregado: reserva compartilhada (posse, cargo, alcance, limite), benefícios por cargo (`org:<id>`), feitos pelo `bus.defeated`. `UniverseSession.organizations()/org_people()/territory_of()`; `Multiscale.advance_orgs`.
- `runtime/city/interior_plan.gd` (0.8.5) — planta de um prédio por dentro pelo id (pavimentos, paredes com vãos, cômodos com uso, núcleo da escada), só dados. `presentation/city/interior_view.gd` — monta o andar atual ± 1 (lajes com o vão da escada, paredes, casca interna com a porta da rua, escada em dois lances com degraus desenhados e rampa de colisão, escadinha de entrada, luminárias, material próprio) e as caixas `interior:<id>` da simulação; `CityView` abre/fecha pela distância da porta e tira/põe a caixa sólida do prédio.
- `runtime/city/city_state.gd` (0.8.2) — dano e destruição de prédios por id, gravados por cidade; `runtime/city/city_crowd.gd` — moradores de corpo inteiro nas calçadas da cidade em que o jogador está (controle "cidade", IA civil com perigo). `PlanetMode._on_city_fx` aplica explosões às cidades abertas.

## Civilizações (0.8.3)
- `runtime/civ/civilizations.gd` — Estados: `base(pid)` gerada (nunca gravada), `touch/advance/incident` sobre `state.data.estados`, governo (leis), sucessão, crise, diplomacia, `describe`. Dados em `content/procgen/governos.json`.
- `UniverseSession.civs` (criado em `attach_planet`); `Multiscale.advance_states` anda os Estados tocados e manda para a crônica; a população das regiões usa a economia do Estado; `PlanetMode` avisa em que Estado você entrou, registra prédios caídos como incidente e mostra "Aqui: …" no mapa (M).
- **Mundos M1 (0.9.19)**: `runtime/world/world_profile.gd` (perfil: identidade, densidades, modo simples, perfis iniciais de `content/procgen/mundos.json`), `runtime/world/world_hierarchy.gd` (continente → região → sub-região pela seed; `modifier`), `PlanetTerrain.profile/hierarchy/density_at/set_profile`, `WorldStore.profile/set_profile/can_resize` (`perfil` em mundo.json; geografia travada em mundo pisado), `PlanetPlaces.set_fixed` (lugares ancorados), `runtime/world/world_preview.gd` (prévia: mapa do mundo, amostra, contagem), `editors/world_forge.gd` + `scenes/forja_mundos.tscn`. Quem lê densidade: `PlanetPlaces` (construções, habitantes), `PlanetSurfaceView` (vegetação, rochas), `SocialMonsters._spawn_natural` (criaturas).
- **Mundos M2 (0.9.21)**: `runtime/world/world_points.gd` (pontos de interesse por célula e escala; `in_cell`, `near`, `influence_at`, `travel_rhythm`), `runtime/world/world_compositions.gd` (`expand`, `extent`), `UniverseSession.points` e `discover` (`achados` no estado), `presentation/world/piece_meshes.gd` (peças em código), `presentation/planet/points_view.gd` (um ponto = uma malha; referencial tangente por ponto; `tree_zones`), `PlanetMode._update_points`, `PlanetSurfaceView.set_point_exclusions`, `WorldPreview.points_stats` e vista "pontos", `tools/ritmo_mundo.gd`.
- **Mundos M3 (0.9.22)**: `PlanetTerrain.grids/paints` (grade 33×33 por chunk; `brush`, `paint`, `restore_area`, `snapshot`/`restore_snapshot`, `paint_at`, `locked`; `grid_delta` lido em `_apply_edits`), `WorldStore.brush_terrain/paint_terrain/restore_terrain/restore_snapshot/flush_grids/locks/toggle_lock` (`grade` e `pintura` nos arquivos de chunk; `travas` em mundo.json), `runtime/world/creator_history.gd`, `presentation/planet/creator_mode.gd` (`PlanetMode.creator`, `toggle_creator`), `memory.modo_criador` (sem dano em `CombatResolver.damage`, voo em `MotionController`), `PlanetSurfaceView._build` lê a pintura do chunk (cor, árvores, arbustos, capim), `PieceMeshes.mesh_of`.
- **Mundos M4a (0.9.23)**: `runtime/planet/planet_water.gd` (PlanetWater: `level_at`, `river_hit`, `plan_river`, `make_lake`, `body_at`), `PlanetTerrain.water/water_level_at/grid_apply/carve_river/dam_lake`, `WorldStore.make_lake/make_river/remove_water/set_waters/waters` (`aguas` em mundo.json), `GroundSource.water_at` → `PlanetGround.water_at` → `SimWorld.water_at`, `MotionController._swim` (leis `agua.nado`, `agua.afunda_massa` em `UniverseRules.LEIS`), `presentation/planet/water_view.gd` (`PlanetMode.water_view`), ferramenta Água no `CreatorMode`.
- **Mundos M4b (0.9.24)**: `runtime/planet/planet_roads.gd` (PlanetRoads: `links_of` vizinhança relativa, `linked`, `edge`/`_trace`, `near`, `make_drawn`, `route` A*), `PlanetTerrain.drawn_roads`, `WorldStore.make_road/roads/set_roads/remove_road` (`estradas` em mundo.json), `UniverseSession.roads` + `plan_planet_trip` (`por_estrada`, velocidade × 1,3), `presentation/planet/road_view.gd` (RoadView em thread; `build_road` fita e ponte com colisão; `segments` → `PlanetSurfaceView.set_road_exclusions`), opções de estrada na ferramenta 9 do `CreatorMode`.
- **Mundos M6a (0.9.31)**: `PlanetTerrain.climates/climate_at`, `WorldStore.set_place_climate/place_climates/set_place_climates` (meta `climas_lugar`), `PlanetGround.place_climate` (imposto, hora_fixa), `SimWorld.refresh_weather`; ferramenta "Clima e luz" do `CreatorMode` (tecla −). `UniverseSession.regions()` com `lugares_editados` por cima, `edit_place/move_place/linked`, `plan_planet_trip(..., ligado)`; `UniverseWorld.trip` usa a ligação; `PlanetMode.move_region_here` e linhas das ligações no mapa; `PlanetPlaces` dá preferência ao lugar `movido`; editor no painel do universo (aba Regiões).
- **Mundos M5e (0.9.30)**: `WorldBuilds` estático `_models`/`_scenes` e `import_models/load_model/model_instance/models` (peças `modelo:*` somadas em `pieces_def`), `regras`/`rule`/`check_rules`/`check_obra`; `WorldStore.set_build_rules` (meta `regras_construcao`); `presentation/planet/build_panel.gd` (BuildPanel: Simples, Avançado, Especialista); `CreatorMode.open_panel/panel_change/panel_rules`, página de modelos (I) e grade pela regra do mundo; `BuildView` desenha a cena dos modelos e caixas na prévia/destaque.
- **Mundos M5d (0.9.29)**: `WorldStore.make_city/cities/set_cities/remove_city` (meta `cidades_criador`) → `PlanetTerrain.custom_places` → `PlanetPlaces.in_cell` (e `cell_key`, `clear_cache`, `NIVEL`); `CityPlan.poly` (contorno, `inside` por polígono); `CityState.set_removed/removed`; `CityView.building_data` e marcas `cidade`/`edificio` nas caixas; `PlanetMode.city_entry/refresh_places` e estilo da cidade do criador; modo cidade do `CreatorMode` (`finish_city`, `remove_city_building`, `swap_city_building`).
- **Mundos M5c (0.9.28)**: `BuildView` registra caixas `obra:<id>` na simulação (`static_key`, `_add_statics`, `clear_statics`, recebe o `SimWorld`); `UniverseSession.builds_near_region/assign_homes/home_door/workshop_near/war_raids/record_new_builds` (dados `moradias`, `ataques_semana`, `obras_na_cronica`); `PlanetPresence._place_residents`; `SocialCrafts._workshop`; `Multiscale.advance_aggregates` chama `war_raids`; `WorldBuilds.rev`; regras em `construcao.vida`.
- **Mundos M5b (0.9.27)**: `WorldBuilds` ganhou `furniture_ids/is_furniture`, `infer_function/function_of`, `damage_at/ruin_fraction/repair`, `copy_pieces/remove_pieces/group_pieces/align_pieces/restyle_pieces`, `piece_center/piece_size`; `BuildView.set_selection` (destaque); `PlanetMode._on_build_fx` (explosões do barramento → dano nas obras → `UniverseSession.record_ruin`, crônica `destruicao`); escolha e prancheta no `CreatorMode`.
- **Mundos M5a (0.9.26)**: `runtime/world/world_builds.gd` (WorldBuilds: obras em `construcoes.json`; `obra_near/new_obra/add_piece/remove_piece/frame_of`, `blueprints/place_blueprint/save_blueprint`, `piece_boxes/pick` (raio contra as caixas), `line_positions/line_giro/fill_positions`, `snapshot/restore`), `WorldStore.builds/save_builds` (meta `construcoes` = contagem; `can_resize` falso com construções), `presentation/planet/build_view.gd` (BuildView: malha + StaticBody por obra a até 1,5 km, prévia transparente), ferramentas "construir" do `CreatorMode` (Tab), `AtomicFile.write_plain_json`, dados `content/procgen/construcao.json` e `plantas.json`. A simulação não conhece `BuildView`.
- **Mundos M4c (0.9.25)**: `runtime/world/world_quality.gd` (WorldQuality: `analyze`, `fix`, `mark_intentional`, `TIPOS`), `WorldStore.hidden_points/hide_points/intentional_marks/mark_intentional` (`pontos_ocultos`, `intencional` em mundo.json), `WorldPoints.hidden` e `_coarse_places`, `PlanetTerrain.ARVORES_DENSIDADE/ROCHAS_DENSIDADE` (antes só na apresentação), `WorldPreview.quality_map`, painel "Qualidade do mundo" e vista "qualidade" em `editors/world_forge.gd`.
