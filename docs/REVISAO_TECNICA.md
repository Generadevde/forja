# FORJA — Revisão técnica independente do documento mestre (v1.0)

Revisão feita antes de escrever código, como pede o capítulo 26. Para cada ponto: o problema, por que importa e a resolução adotada (registrada também em `DECISIONS.md`).

## 1. Leitura geral

O documento é coerente e tem uma tese forte: **poder = capacidade persistente com verbos; habilidade = aplicação salva**. Essa tese é o que separa a FORJA de um RPG de slots e é o que mais precisa ser protegido. Todo o resto (mundo, IA, lore, direção) depende de três coisas estarem certas desde a Fase 1:

1. um **modelo de propriedades** genérico (nada de HP/mana universais);
2. um **motor de operações genéricas** compilado a partir de dados (grafo → IR → VM);
3. uma **camada de controle em tempo real** que expõe os verbos do poder sem abrir editor.

Se essas três peças nascerem corretas, as fases 2–7 são expansão. Se nascerem erradas (ex.: "Condensar" escrito como função GDScript), tudo depois vira catálogo disfarçado. Por isso a Fase 1 implementa os verbos da energia vermelha **como grafos em JSON** executados por operações genéricas, e não como código do herói.

## 2. Dependências entre capítulos

```
cap.04 dados/biblioteca ──► cap.06 propriedades ──► cap.07–09 poderes ──► cap.10 controle
        │                          │                        │                    │
        ▼                          ▼                        ▼                    ▼
cap.20 persistência        cap.15 dano/estados      cap.12 VFX/áudio      cap.14 combate
                                   │                        │                    │
                                   └──────────► cap.17 IA (usa as MESMAS ações) ◄┘
cap.16 mundo/construção ─► cap.18 história/direção (consome log de eventos do cap.15/17)
```

Consequências de ordem:
- **IA (cap.17) não pode vir antes do controle (cap.10)**: a IA precisa emitir as mesmas *intenções* que o jogador. Resolvido com uma estrutura única `ControlIntent` usada por teclado e por IA.
- **Lore/cânone (cap.18) depende de um log de eventos estruturado** desde o início. Por isso o `EventBus` da simulação já registra eventos com causa (quem, o quê, em quem, quanto) na Fase 1, mesmo sem a aba História.
- **Persistência (cap.20) depende de separar definição de instância (cap.04)** desde a primeira linha. Implementado: `EntityDefinition` (JSON) × `EntityState` (runtime); dois clones não compartilham propriedades.

## 3. Contradições encontradas e resolução

| # | Tensão | Resolução adotada |
|---|--------|-------------------|
| C1 | "Combate não exige barra de vida universal" × arena precisa saber quem perdeu e a IA precisa avaliar progresso | O **RuleSet do universo** declara quais propriedades contam como integridade/resistência e qual condição define derrota. O HUD e a IA leem isso — não existe "HP" no código. |
| C2 | "Força sem teto" × "não usar infinito IEEE" × física estável | Propriedade com `teto: "sem_teto"`: sem máximo narrativo, mas o valor é sempre finito e a simulação aplica um **limite de segurança** separado (documentado, ajustável). A **intensidade** escolhida na roda do mouse é a ponte: o Jhon Black pode tudo, mas escolhe quanto usa. |
| C3 | "Um único relógio de simulação" × menu radial que desacelera o tempo × manipulador temporal × hitstop | Um relógio só (`SimClock`) com **escala hierárquica**: global × hitstop. Escalas por região/entidade entram na Fase 2 como multiplicadores do mesmo relógio, nunca como relógios novos. UI e câmera usam tempo real. |
| C4 | `.tres` internos + JSON de intercâmbio = dois formatos que divergem; e `.tres/.res` podem conter scripts | **JSON é a única fonte de verdade do conteúdo do usuário.** `.tres` só para assets internos do motor. Nunca chamar `ResourceLoader.load()` em arquivo importado pelo usuário (um `.tres` pode embutir GDScript = execução de código arbitrário). |
| C5 | "Imortal pode ser derrotado" × "dano não implica morte" × regra de derrota | Política de derrota **por entidade** (`morrer`, `incapacitar`, `retorno` com condição). Vilg Bronze usa `retorno` com condição genérica `proximidade_tag` (armadura), não código dele. |
| C6 | Imagens de referência mostram "Nv. 10", barra azul tipo mana, joystick de celular | Tratadas como **referência de clima visual**, não de regras. Nível/mana só existem se o universo os declarar. Controles de toque estão fora do escopo (alvo é notebook). |
| C7 | Replays por snapshot × física não determinística (Jolt/GodotPhysics) | Lógica que importa (poderes, projéteis, dano) roda no **tick próprio da simulação** com **varreduras analíticas** e RNG com seed — reproduzível na mesma máquina. Corpos rígidos/estilhaços são marcados como cosméticos e não entram no replay. |
| C8 | "Testar 1280×720 e 1920×1080" × hardware real do criador | O notebook do criador tem tela **1366×768**. Base da UI: 1366×768 com `stretch=canvas_items/expand`; 1280×720 e 1920×1080 continuam nos testes. |
| C9 | "GraphEdit" como editor avançado × estabilidade da API | GraphEdit ainda tem partes marcadas como experimentais no Godot 4. O editor fica atrás de um adaptador (`ForgeUI`), e o **modelo do grafo não depende da UI**: o compilador lê JSON, não nós de interface. |
| C10 | Extensões "Lua isolada" × Godot não tem Lua nativo | Lua exigiria GDExtension de terceiros (licença, manutenção, superfície de ataque). Proposta: primeiro uma **linguagem de expressões própria** (só matemática + leitura de propriedades) compilada para a mesma IR. Lua só depois de auditoria (Fase 7). |
| C11 | "Começar a brincar em menos de 1 minuto" × tela inicial cheia de módulos | "Arena rápida" e "Continuar" são os dois primeiros botões e carregam conteúdo pronto. Módulos ainda não implementados aparecem **desabilitados com o rótulo da fase** (critério 5). |

## 4. Viabilidade técnica no hardware de referência

Ryzen 7 7735HS + Radeon 680M (RDNA2, 12 CUs, memória compartilhada), Linux Mint.

- **Renderizador**: o 680M roda Vulkan bem via Mesa/RADV. Escolha provisória: **Mobile** (Vulkan, passe único, glow suportado, menos custo fixo que Forward+ em GPU integrada). Forward+ e Compatibility ficam disponíveis por linha de comando e o código **não usa recurso exclusivo do Forward+** (SDFGI, névoa volumétrica, SSR) na base. A decisão final sai do `tools/benchmark.gd` rodado na máquina real — não foi medido aqui (não há GPU AMD neste ambiente).
- **Partículas**: Fase 1 usa `CPUParticles3D` em pool (idêntico nos três renderizadores, contagens baixas). GPU entra quando o editor de VFX exigir milhares de partículas.
- **Luzes dinâmicas**: no máximo 6 `OmniLight3D` de efeitos ao mesmo tempo, atribuídas às massas mais próximas da câmera; o resto brilha só por emissão + glow. Isso respeita o limite de 8 luzes por malha do Mobile.
- **Escala de render**: opção de 3D em 75% com FSR 1 para quando faltar GPU — UI continua nítida.
- **Memória**: 24 GB é folgado. O gargalo provável é GPU (fill-rate de transparências sobrepostas) e CPU de física com muitas entidades — por isso projéteis não são corpos físicos, e sim massas com varredura analítica.
- **Meta**: 30 FPS estáveis em 720p como piso, buscando 60. Nada foi afirmado como atingido; o benchmark grava p50/p95/p99.

## 5. Escala, números e física

- Velocidades extremas: projéteis usam **varredura segmento × cápsula** por tick (CCD analítico), então não atravessam alvos mesmo a 300 m/s (teste de regressão incluso).
- Grandezas cósmicas: propriedades guardam valores finitos; a exibição usa **magnitude** (k, M, G, T…) e o limite de segurança da simulação é separado da regra narrativa.
- Impulsos são limitados por um teto físico configurável para o corpo não ser lançado para fora do mundo numa conta infinita — a regra narrativa "sem teto" continua valendo para dano e propriedades.

## 6. Segurança e preservação de conteúdo

- Escrita **atômica**: arquivo temporário → verificação → backup rotativo (3) → `rename`. Envelope com `schema_version`, `revision` e **SHA-256** do conteúdo. Se o principal estiver corrompido/truncado, carrega o backup mais novo válido e avisa.
- Importação valida tipo, tamanho máximo, IDs e caminhos; nunca executa nada.
- Nenhum serviço de rede, telemetria ou conta.

## 7. Ergonomia do combate

O risco de "seis teclas ao mesmo tempo" é real com 8 verbos. Solução em camadas:
- **Botão direito = verbo ativo** (pressionar / segurar / soltar são eventos distintos do mesmo verbo).
- **Q segurado = menu radial** com o tempo desacelerado (opcional nas configurações) para trocar o verbo ativo.
- **1–5 = aplicações favoritas**, que são macros de verbos existentes (ex.: "Lança" = condensar segurando → moldar em lança → projetar). Não são a única forma de usar o poder.
- **Roda do mouse = intensidade** (10%–100%, ou além se o poder permitir).

## 8. Lições aplicadas de projetos anteriores do criador

- Forja anterior "difícil de editar, campos que não mexem": todo campo da Forja de Poderes altera o JSON real e mostra o resultado da compilação na hora; o botão **Testar agora** leva direto à arena com o poder.
- "Personagem parado dançando": o idle é estável (só respiração sutil), sem oscilação de quadril.
- "Tudo muito complexo": o nível intuitivo esconde o grafo; o grafo continua existindo por baixo e é o mesmo modelo.

## 9. O que NÃO foi possível verificar aqui

- Desempenho na Radeon 680M (não há GPU AMD neste ambiente; testes visuais rodaram em renderização por software).
- Exportação para executável (templates de exportação não baixados nesta etapa; `export_presets.cfg` incluído e não verificado).
- Sensação real de controle com mouse físico — precisa do teste do criador.

## 10. Recomendações de ordem (ajuste leve no roteiro)

1. Fase 1 inclui **IA básica usando os mesmos verbos** (adiantada da Fase 2) porque sem oponente que reage a arena não é divertida — e isso valida cedo o critério 3.
2. Fase 1 inclui **Forja de Personagem e Forja de Poderes mínimas** (nível intuitivo) para cumprir o critério de aceitação principal já na primeira entrega, ainda que de forma simples.
3. Editor de grafo visual completo continua na Fase 2; na Fase 1 o grafo existe como dado, é validado, compilado, executado e rastreado (trace F3).
