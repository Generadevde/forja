# Rastreabilidade — "A Era dos Universos Vivos" + Anexos II e III + Expansão Gráfica

Fontes (cópias literais em `docs/especificacoes/`): `universos_vivos_expansao_mestre.md` (seções 00–46), `anexo_ii_civilizacoes_metropoles.md` (47–68), `anexo_iii_organizacoes_geografia.md` (69–80) e `expansao_grafica_mestre.md` (81–135). Recebidos em 09/12/2026. Complementam o documento mestre v1.4 e o anexo mestre de expansão (`RASTREABILIDADE_ANEXO.md` continua valendo para as seções dele).

**Etapa 0 (auditoria)**: revisado contra o código da versão 0.3.4. Estados: **D** implementado e testado • **C** parcial (existe e funciona em parte) • **A** ausente • **F** bloqueado por dependência. "Evidência" aponta teste automatizado ou captura; sem evidência = não comprovado. Nada aqui é marcado como feito por existir em documento.

Fatos da auditoria que valem para tudo abaixo:
- Godot 4.7.2; renderizador do projeto **Mobile**. As capturas deste ambiente usam **Compatibility com llvmpipe (renderização por software na CPU)**: servem para ver layout e cor, nunca para medir desempenho gráfico. Medições na Radeon 680M dependem da máquina do dono (`tools/benchmark.sh`).
- Não há nenhum arquivo `.gdshader` no projeto: materiais são `StandardMaterial3D`, partículas são `CPUParticles3D`.
- Não há áudio (nenhum `AudioStreamPlayer`); a pasta `presentation/audio` está vazia.
- O chão de toda partida é plano (`SimWorld.ground_y`) dentro de um raio (`arena_radius`); a física dos corpos usa `CharacterBody3D` contra um chão de caixa (`ArenaBuilder`).

## A Era dos Universos Vivos (00–46)

| § | Requisito (resumo) | Onde está hoje | Estado | Depende de | Etapa | Evidência |
|---|---|---|---|---|---|---|
| 00 | Ler repositório, atualizar matriz pelo código | este arquivo | D | — | 0 | — |
| 01 | Seis pilares; nada imposto a todos os universos | regras por universo (`regras`, evolução e vida opcionais) | C | — | contínuo | test_evolucao (universo sem evolução) |
| 02 | Mundo Principal contínuo por universo, persistente | `WorldStore` + modo "mundo" da arena (0.4.0); regiões do universo vivo ainda não mapeadas nele (P-119) | C | — | 1–3 | test_mundo_principal |
| 03 | Escala: chunk 256 m, presets 32–1024 chunks | `WorldCoords` | D | — | 1 | test_mundo_principal |
| 04 | Streaming por categorias, fila, histerese, orçamento | `ChunkStreamer` (física/visual/intermediária, prioridade, histerese, orçamento por quadro em `TerrainView`); geração ainda na thread principal (P-121); sem floating origin (P-117) | C | — | 1 | test_mundo_principal |
| 05 | Terreno procedural contínuo em camadas | `TerrainGenerator` (continente, elevação, colinas, cordilheiras, vulcões, rios contínuos, clima, 10 biomas); hidrografia sem fluxo (P-120); cavernas e ilhas flutuantes ausentes | C | — | 1/5 | test_mundo_principal |
| 06 | Forja de Mundos (pincéis, rios, cidades, desfazer) | — | A | terreno | 4–5 | — |
| 07 | Civilizações configuráveis com objetivos e decisões | — | A | população, assentamentos | 4 | — |
| 08 | Assentamentos hierárquicos com construções e interiores | `SettlementGenerator` (aldeia/vila/cidade, planta, nome, população); sem interiores, estradas, crescimento (P-124) | C (0.4.2) | — | 2 | test_mundo_etapa2 |
| 09 | Oficina de construções, destruição modular persistente | Oficina de Objetos (peças) serve de base; destruição só de itens | A | construções | 2/5 | P-024 |
| 10 | População e espécies (Forja de Espécies), promover civil a indivíduo | gerador: espécies em dados (humano, povo-fera, constructo, ancestral) e população de vila | C | agregados | 3–4 | test_gerador_narrativo |
| 11 | Identidade persistente: definição × instância, um lugar só | `UniverseSession` instâncias vivas, variante, aplicar definição, realidade alternativa | C (sem posição global/viagem) | mundo | 3 | test_universo_vivo |
| 12 | Heróis/vilões com objetivos próprios; origem AUTORAL/GERADO/POPULAÇÃO/TESTE | `NpcLife`, cânone autoral, gerador | C | — | — | test_canone, test_vida_npc |
| 13 | IA de vida: percepção, conhecimento, objetivos, planejamento, replanejar, explicar | `NpcLife` (utilidade, percepção do que vê); sem planejamento de várias etapas nem painel de "por quê" completo | C | navegação | 3 | test_vida_npc |
| 14 | Ações reais com cadeia causal (procurar alguém = viajar e procurar) | procurar mestre agora é viajar até a região de quem ouviu falar (motivo na crônica); disputas/achados distantes ainda por sorteio informado (`DistantSim`) | B | navegação, mundo | 2–3 | — |
| 15 | Navegação hierárquica e viagens autônomas | **0.4.3**: `RoutePlanner` (rota a pé pelo terreno), viagem com duração/posição/motivo em `UniverseSession`, partida por objetivo (mestre, explorar), viajante de corpo inteiro na rota (`WorldMode`). Faltam estradas, transporte, paradas e encontros (P-127, P-129) | B | mundo | 2 | test_viagens |
| 16 | Níveis de simulação A/B/C/D sem duplicar | 0.7.5: nível 0 (corpo inteiro), 1 (perto, só dados, visto de longe), 2 (distante: DistantSim em blocos enquanto se joga, uma região por vez, nunca a de corpo inteiro) + agregados (população, mundo) — `Multiscale` | C | — | 3 | test_multiescala, test_universo_vivo |
| 17 | Relações individuais/unilaterais, memórias, conhecimento limitado, rumores | relações coletivas no estado do universo; mentor; `conhecido` do NPC | C | — | 4 | test_eventos, test_vida_npc |
| 18 | Diálogo estruturado validado pelo motor | — | A | conhecimento | 4 | — |
| 19 | Forja de Organizações (energia compartilhada etc.) | 0.8.6: `Organizations` (tipos dos dados: guildas/ordens/academias/exércitos/grupos de heróis/crime/corporações…; nome, símbolo, fundadores, liderança, hierarquia, membros, requisitos, código, objetivos pela filosofia, recursos, território, sede, inimigos e aliados, história); NPCs fundam, entram, recusam, saem, disputam a liderança e racham; reserva compartilhada com posse, alcance, limites e cargo (validação do §19 em teste); benefícios por cargo | P (a Forja como editor para criar à mão, técnicas e poderes exclusivos, artefatos da organização: próxima fatia) | 4 | test_organizacoes |
| 20 | Itens/artefatos com identidade única, estados, NPCs disputando | `ItemSystem` (posse única, estados, gatilhos, poderes, vínculo, retorno) | C (sem "perdido/selado/em outra dimensão") | — | — | test_itens* |
| 21 | Poderes reagem com o mundo; o editor diz o que não é suportado | `PowerCompiler`/`PowerVM`, 72 tipos de nó; lacunas em `LACUNAS.md` | C | destruição | — | test_powers, test_arquetipos |
| 22 | Evolução rastreável, sem crescimento duplicado | `EvolutionSystem` | D | — | — | test_evolucao |
| 23 | Hierarquias de poder configuráveis (real × conhecido × reputação) | `power_score` interno da disputa | A | reputação | 4 | — |
| 24 | Combate no mundo aberto onde os personagens estão | combate só em arena/região | A | mundo | 2 | — |
| 25 | Economia, recursos, profissões opcionais | ofícios na ficha (texto) | A | assentamentos | 4 | — |
| 26 | Acontecimentos autorais/procedurais/emergentes sobre instâncias reais | `EventDirector`, gerador de eventos, instâncias presentes | C (emergentes: disputas distantes) | — | 5 | test_eventos, test_universo_vivo |
| 27 | Relógio/calendário, avançar até condição, notificações | relógio do universo, avançar horas/anos/até acontecimento | C (sem calendário próprio nem "até condição") | — | 3 | test_universo_vivo |
| 28 | Crônica universal pesquisável com causa e referências | cronologia do universo + crônica por personagem | C (sem busca nem histórico de cidade/artefato) | — | 5 | test_universo_vivo |
| 29 | Modos Jogador/Criador/Observador/Diretor/Simulação/Laboratório | Jogar, Criar, F2 espectador, Laboratório; Diretor e Simulação ausentes | C | mundo | 6 | capturas |
| 30 | Tela inicial "o que fazer" (continuar universo, criar universo…) | menu com Continuar, Jogar, Criar, Biblioteca, Aprender | C | — | 6 | captura do menu |
| 31 | Objetivos do jogador ligados a entidades reais | — | A | — | 6 | — |
| 32 | Mapa universal em escalas (criador × personagem) | mapa macro do mundo (M) com posição; sem camadas nem mapa do personagem | C | mundo | 6 | captura |
| 33 | Clima e dia/noite regionais com efeito lógico | 0.7.3: tempo determinístico por lugar e instante, dia/noite pela hora solar, chuva/vento mascaram a audição dos NPCs, ação "clima" real | C (sem estações, chão molhado/neve acumulada) | mundo | 5 | test_clima_basico |
| 34 | Planetas, dimensões, realidades com ancestralidade | realidade alternativa com ancestralidade (`fork`) | C | mundo | 7 | test_universo_vivo |
| 35 | Persistência particionada, autosave, incremental, migrações | escrita atômica, backups, estado por universo (um arquivo por universo) | C (monolítico por universo; sem autosave) | — | 1–3 | test_core |
| 36 | Direção de arte low poly com identidade | corpo por peças, arenas facetadas | C | — | gráfico 1–2 | capturas |
| 37 | Usabilidade: simples/avançado/especialista, busca, Testar agora, fluxo curto | três modos, ajuda com busca, Testar em várias oficinas | C | — | contínuo | test_ajuda, test_tutoriais |
| 38 | Otimização e medição no hardware alvo | `DESEMPENHO.md` (CPU de nuvem, sem render) | C (falta medir na 680M) | máquina do dono | contínuo | DESEMPENHO.md |
| 39 | Painel de depuração do universo | FPS, trace F3, linha de estado; F4: chunk, posição global, bioma, chunks por camada, fila, ms por chunk | C | mundo | 3 | captura |
| 40 | Arquitetura: fontes únicas de verdade, sem sistemas paralelos | `SimWorld`/`UniverseSession`/`ItemSystem`/`CombatResolver` únicos | C | — | contínuo | test_consistencia |
| 41 | Universo de validação "7 Esferas" sem inventar cânone | Jhon Black, Vilg Bronze e armadura autorais; Killast, Assassino Mascarado, Guerreiro Azul, Cavaleiros do Mifi, Dashkan e Askar **não existem nos dados** (nada foi fornecido sobre eles) | C | conteúdo do dono | — | test_canone |
| 42 | Cenário de aceitação principal (Killast procura o artefato…) | — | A | 1–5 | — | — |
| 43 | Etapas 0–8 | esta matriz; Etapa 1 em andamento | — | — | — | — |
| 44 | Testes e garantias (seed, costuras, streaming, transições…) | 148 testes atuais; os do mundo entram com a Etapa 1 | C | — | contínuo | TESTS.md |
| 45 | Proibições técnicas | respeitadas até aqui (sem nuvem, sem poderes por personagem, um dano só) | D | — | — | test_consistencia |
| 46 | Revisão final e documento próprio | este arquivo + especificações copiadas | D | — | — | — |

## Anexo II — civilizações, metrópoles e impacto (47–68)

| § | Requisito | Hoje | Estado | Depende de | Etapa |
|---|---|---|---|---|---|
| 47–48 | Metrópoles e geração urbana hierárquica (distritos → lotes → prédios → pavimentos → interiores) | 0.8.1: `CityPlan` — território irregular, distritos (centro, histórico, nobre, residencial, periferia, industrial, parque, porto) com riqueza/densidade/altura, malha com avenidas, radiais e anéis, quadras, lotes, edifícios (14 tipos + 10 marcos por cota de população), pavimentos, moradores; por ladrilho sob demanda; ids estáveis. `CityView` — fachadas com janelas por pavimento (acesas à noite), telhados, marquises, ruas e calçadas no chão, praças e parques, silhueta de longe, colisão. No planeta: aldeia, vila, cidade e metrópole (milhões de habitantes) 0.8.5: interiores visitáveis (`InteriorPlan`/`InteriorView`): porta da rua, corredor, cômodos com uso, escada em dois lances que o corpo sobe, andar atual ± 1 montado sob demanda | P (crescimento ao longo dos anos, cidade desenhada à mão, trânsito, móveis e gente dentro dos prédios: próximas fatias) | terreno, streaming, construções | 2 |
| 49–50 | Destruição universal e escalável, em níveis, persistente | 0.8.2: prédios das cidades levam dano de explosão pela estrutura (área construída × rigidez do tipo), ficam danificados (andares de cima perdidos) ou caem (entulho), gravados por id em `cidades/<lugar>.json` só com as diferenças; colisão e desenho refeitos | P (destruição modular por peça, regional/planetária, reconstrução: PJ7) | construções, persistência por chunk | 2/5 |
| 51 | Consequências da destruição (agregadas mas observáveis) | variáveis e locais destruídos no estado do universo (eventos) | C | população, economia | 5 |
| 52–53 | Governos e decisões com consequências reais | 0.8.3: Estados do planeta (`Civilizations`): 17 modelos de governo em dados (democracia… governo de IA, entidade sobrenatural, anarquia), líder, conselho, ministros, ideologia (liberdade, autoridade, militarismo, abertura, postura diante de super-humanos), corrupção, capacidade; estado vivo semanal (economia, tesouro, segurança, infraestrutura, comida, popularidade, estabilidade, legitimidade); governo reage com leis (toque de recolher, lei marcial, racionamento, reconstrução, registro de super-humanos, liga oficial, imposto de guerra, abertura comercial) e revoga; sucessão por eleição/conselho/herança; crise longa derruba o regime | P (Oficina de Governos, organizações, cargos como personagens, sucessão por personagens importantes: próximas fatias) | civilizações, organizações | 4 |
| 54 | Diplomacia | 0.8.3: relação entre Estados vizinhos pela afinidade de ideologia, abertura e militarismo; guerra quando a hostilidade é extrema; cansaço leva à paz; tudo na crônica | P (alianças, tratados, comércio entre Estados: próximas fatias) | governos | 4 |
| 55 | Economia funcional e agregada | 0.8.3: economia agregada por Estado (abertura, capacidade, corrupção, guerra, infraestrutura e segurança), receita e despesa, tesouro, comida; a economia do Estado pesa na comida da população das regiões | P (bens, preços, comércio, empregos: próximas fatias) | assentamentos | 4 |
| 56 | População com estado social agregado e grupos | 0.7.5: população por lugar com comida, segurança, ânimo e estado (tranquila, próspera, assustada, com fome, sitiada…), cerco e violência com consequência que fica, crônica; 0.8.2: gente de corpo inteiro na rua da cidade em que você está (quantidade pela densidade do distrito e pela hora), andando pelas calçadas, virando IA civil diante do perigo | P (sem grupos sociais, classes, migração entre lugares) | UV 3 | 4 | test_multiescala |
| 57 | Emoções individuais influenciando decisões | civis fogem/abrigam (`CombatAI` modo civil), sem emoções explícitas | C | conhecimento | 4–5 |
| 58–59 | Reputação com escopo e consequências físicas | — | A | conhecimento, notícias | 5 |
| 60 | Heróis como instituição | 0.8.6: liga oficial criada pela lei do Estado; ligas de heróis com prestígio pelos feitos e missões | P | organizações | 4 |
| 61 | Ameaças e alertas | — | A | governos | 5 |
| 62 | Notícias e rumores com origem e confiabilidade | — | A | conhecimento | 5 |
| 63 | Leis, crimes, investigação | "leis da realidade" (físicas) por lugar; leis sociais ausentes | A | governos | 5 |
| 64 | Mundo fisicamente reativo ao estado agregado | — | A | tudo acima | 5–6 |
| 65 | Granularidade variável da simulação social | intervalos por nível (regra `escalas`: nível 1 em metros, nível 2 por dia pendente, nível 3 a cada 6 h, nível 4 diário) | P | UV 3 | 4 | test_multiescala |
| 66 | Oficina de Sociedades com templates | — | A | 52–63 | 4 |
| 67 | Aceitação "Queda de uma Metrópole" | — | A | 47–66 | 5–6 |
| 68 | Ordem por dependência (terreno → urbano → persistência → navegação → destruição → população → governos…) | adotada nesta matriz | — | — | — |

## Anexo III — organizações, geografia extraordinária (69–80)

| § | Requisito | Hoje | Estado | Depende de | Etapa |
|---|---|---|---|---|---|
| 69–70 | Organizações e ligas que surgem sozinhas | 0.8.6: surgimento por motivo (governo, insegurança, crise, ameaça, vontade de ensinar) e antigas por Estado; ligas com fundadores, nome, símbolo, sede, liderança, hierarquia, ativos e reservistas (cargo), requisitos, filosofia, código, recursos, reputação, território, missões, rivais e aliados; competem por membros; heróis recusam, saem, lideram, fundam outras, agem sozinhos | P (ligas internacionais/interdimensionais, técnicas próprias, classificação de ameaças) | organizações (19) | 4–5 | test_organizacoes |
| 71 | Forças militares | — | A | governos | 4 |
| 72 | Corporações e mineradoras com lugar físico | — | A | recursos, economia | 4 |
| 73 | Geografia extraordinária com regras ambientais | biomas de arena; leis da realidade por lugar (gravidade) | C (só arena) | terreno | 5 |
| 74 | Cidades flutuantes com mecanismo de sustentação | ilhas no céu decorativas na arena | A | construções, destruição | 7 |
| 75 | Forja de Materiais e Recursos | — | A | — | 4 |
| 76 | Pesquisa e desenvolvimento | descoberta de técnicas por personagem | C | organizações | 5 |
| 77 | Identidade regional | regiões com bioma e descrição | C | terreno | 5 |
| 78 | Cadeias históricas emergentes | — | A | 69–77 | 5 |
| 79 | Escalabilidade hierárquica | blocos da simulação distante | C | — | 3 |
| 80 | Validação final | — | A | tudo | final |

## Expansão gráfica (81–135)

| § | Requisito | Hoje | Estado | Etapa gráfica |
|---|---|---|---|---|
| 81 | Auditoria gráfica | fatos no topo deste arquivo | D | 0 |
| 82–84 | Identidade "low poly cinematográfico", perfis visuais por universo, paletas | paleta do documento em `Style`; `estilo_visual` na biblioteca (6 base) aplicado por universo ao céu/luz/névoa/pós; não pinta terreno nem criações (P-122) | C (0.4.1) | 1/4 |
| 85–86 | Menu com cena 3D, pedestal que reage à criação, cenários selecionáveis | `CreationStage`: camadas, 3 luzes, 5 cenários, 9 reações pelos dados, pausa sem foco, menu sem 3D | D (0.4.1; test_identidade_visual) | 1 |
| 87 | Tema compartilhado em todas as oficinas, miniaturas, favoritos | `Style.theme()` comum; cor por tipo na biblioteca; sem miniaturas nem favoritos (P-123) | C | 1 |
| 88 | Oficina visual universal | palco da Oficina de Objetos (vistas, luz) | C | 4 |
| 89–91 | Personagens de alta qualidade, rostos/expressões, camadas de roupa/armadura | corpo por peças com cores; 0.7.6: rosto com sobrancelhas e boca, 11 expressões (neutra, alegria, raiva, medo, pavor, determinação, dor, surpresa, confiança, tristeza, concentração) vindas do estado real (fugir, ferido, canalizando, golpeando, ouviu algo, rotina) e com postura; armadura de tronco e mochila no corpo | C (sem pupilas, máscaras, partes não humanas configuráveis) | 2 |
| 92–93 | Animação (esqueleto, AnimationTree) e Oficina de Animações | 0.7.6: corpo vira malha única com Skeleton3D (ossos = juntas com nome) e a animação procedural move os ossos; voo (deitado e braços à frente em velocidade, de pé no ar parado), pouso com joelhos dobrando; Oficina de Animações ainda não | C/A | 2/4 |
| 94–95 | Materiais e shaders modulares com variantes leves | 0.7.6: um shader compartilhado por todos os corpos (cor, rugosidade, metalicidade e emissão nos vértices; só o brilho por personagem), espaço de cor certo em cada renderizador (também no chão do planeta); biblioteca de materiais nomeados ainda não | P | 2–3 |
| 96–97 | Iluminação cinematográfica com presets; oficina de céus | sol + céu procedural + névoa por arena | C | 1/5 |
| 98–100 | Terreno, vegetação, água/lava cinematográficos | — | A | 5 (começa na Etapa 1 do mundo) |
| 101–102 | Arquitetura e monumentalidade | — | A | 5 |
| 103–110 | Sistema universal de VFX, Forja de Efeitos, nós visuais, efeitos paramétricos, energias com assinatura, feixes, explosões, auras | `VfxRuntime` (partículas CPU, anéis, crateras) por evento do barramento | C | 3–4 |
| 111–114 | Transformações, temporais, gravidade/portais, velocidade e voo | efeitos de campo, portal, metamorfose visíveis (simples) | C | 3/6 |
| 115 | Impacto cinematográfico, hit-stop só de apresentação | números, faíscas, tremor de câmera | C | 6 |
| 116 | Destruição visual persistente | — | A | 6 |
| 117 | Gerenciador central de partículas com prioridades e orçamento | — | A | 3 |
| 118–119 | Câmeras e modo cinema/fotografia | `CameraRig` (terceira pessoa, espectador) | C/A | 7 |
| 120 | Pós-processamento com perfis | glow, tonemap, névoa fixos por arena | C | 1/7 |
| 121 | Áudio integrado | **nenhum áudio** | A | 3 |
| 122 | Representação visual da simulação social | — | A | depois do Anexo II |
| 123 | LOD por sistema com histerese | — (começa pelo terreno na Etapa 1) | A | 5 |
| 124–125 | Perfis gráficos e qualidade adaptativa | escala de render 3D nas configurações | C | 7 |
| 126 | Malhas e draw calls dos corpos modulares | P-062/P-075; corpo = muitas malhas | C | 2 |
| 127–128 | Hardware de referência e benchmarks A–G | `tools/benchmark.sh` (arena) | C | contínuo |
| 129 | Painel de depuração visual | — | A | 7 |
| 130 | Persistência de criações gráficas | definições versionadas e pacotes valem para o que existe | C | 4 |
| 131 | Demonstração visual das 7 Esferas | só Jhon/Vilg existem nos dados | F (conteúdo) | 6 |
| 132 | Biblioteca inicial de efeitos | — | A | 3 |
| 133–135 | Ordem, proibições e revisão | adotadas | — | — |

## Ordem adotada (dependências reais)

1. **Mundo Principal, etapa 1** (agora): coordenadas globais, chunks, streaming com histerese e orçamento, terreno contínuo em camadas por seed, chão do `SimWorld` vindo do terreno, colisão dos chunks físicos, persistência esparsa de alterações e posição, mapa macro, painel de chunks.
2. **Identidade visual, etapa 1 gráfica**: paleta como recurso, tema único, menu/pedestal reagindo à criação, fundo estático opcional.
3. Mundo etapa 2 (assentamentos e construções físicas, viagens autônomas com navegação regional) → etapa 3 (níveis de simulação e população agregada) → organizações/civilizações → acontecimentos emergentes e reputação → modos de jogo completos; VFX/áudio e personagens (etapas gráficas 2–3) intercalados quando não dependem do mundo.
