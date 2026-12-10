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
  FORJA_CAMADA).
- Vídeo pela linha de comando: `xvfb-run -a <godot> --headless --path . --script res://tools/cinema_cli.gd -- demo "Nome" 854x480 24 avi final`
  (`FORJA_RENDER=gl_compatibility` sem GPU).
- Versão: `core/forja.gd` (VERSION) = `versao.json` = `project.godot` (config/version).
  Cada versão vai para `main` (o ⟳ do jogo baixa dali).

## Etapa atual
**Forja de Poderes (Anexo VII, §217–231)** — "integração dos personagens e poderes" da ordem
mestre. Parte 1 feita na 0.6.0: auditoria (`docs/RASTREABILIDADE_PODERES.md`), `PowerInteraction`
(choque projétil × projétil/muralha por regra explícita → reação do universo → pressão, com
motivo), `DefenseRules` (defesas por domínio, dano composto, absolutos), reservas compartilhadas,
10 nós novos (89 tipos) e `op.defesa`. Próximo, nesta ordem:
- 0.6.1 (feita): `BeamSystem` (feixes e confrontos, §230), comportamentos de projétil
  (ricochete, gravidade, perseguir, retorno, dividir, orbitar, alterar no caminho; §226–228),
  arquétipo Emissor, crateras pedidas pela simulação (`terrain_impact`, gravadas no planeta).
  Captura: cena `feixes` (FORJA_FLUXO_A/B).
- 0.6.2: conjunto de validação de poderes incomuns com nomes genéricos (intangibilidade, mudar
  de tamanho, absorver poderes, duplicação, controle mental, probabilidade, reflexão, anulação),
  cada um só em dados ou com a lacuna registrada.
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

## Decisões recentes
DECISIONS.md 101–123 (viagens, Cinema, planeta). As que mais pesam daqui para a frente: 113
(posições planetárias em precisão dupla fora do Vector3), 116 (referencial local por face),
117 (detalhe do terreno não pode vir do ruído de 32 bits em coordenadas globais).

## Últimos testes
0.5.3: 204 testes, 0 falhas (grupos novos: test_viagens, test_cinema, test_planeta_fundacao,
test_planeta_geografia, test_planeta_superficie). Custo medido aqui (CPU de nuvem, sem GPU):
chunk físico ~53 ms, visual ~14 ms, intermediário ~3 ms (`tools/bench_planeta.gd`). Exportação real de vídeo medida: 888 quadros
conferidos (`docs/RASTREABILIDADE_CINEMA.md`).

## Problemas conhecidos mais importantes
P-135 (no planeta ainda faltam lugares, regiões, viajantes e horizonte — etapa atual), P-139
(custo de montar chunks em GDScript), P-138 (ruído de 32 bits só na macro),
P-130/P-131 (busca e determinismo no Cinema), P-126 (no mundo só as viagens andam com o
relógio). Lista completa: `PROBLEMAS.md`.

## Próximas prioridades (depois da etapa 4)
UV 3 (simulação hierárquica, população agregada) → EG 2–3 (personagens, materiais, VFX, áudio)
→ Cinema 2–4 → civilizações/organizações/metrópoles → universo emergente → destruição em
escala → Cinema 5–7 → modos → refinamento → revisão final (poderes incomuns). Detalhes e
motivos em `docs/ROADMAP_CONSOLIDADO.md`.
