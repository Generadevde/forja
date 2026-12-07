# FORJA — Registro de erros e problemas

Tudo o que está errado, faltando ou arriscado fica aqui, **mesmo que pequeno**, para resolver depois.
Cada item tem um número que não muda. Quando for resolvido, vai para "Resolvidos" com a data e como foi.

Gravidade: **alta** (quebra o jogo ou perde dados) · **média** (atrapalha jogar/criar ou distorce resultados) · **baixa** (incômodo, visual, raro).
Tipo: **bug** (comportamento errado) · **limite** (falta algo prometido) · **risco** (pode virar problema) · **equilíbrio** · **ux**.

## Abertos

| # | Gravidade | Tipo | Onde | Problema | Como ver / reproduzir | Ideia de solução |
|---|---|---|---|---|---|---|
| P-001 | baixa | bug | câmera / cenário | Câmera entra na copa das árvores | Laboratório, encostar numa árvore e girar a câmera | Colisor simples na copa só para a mola da câmera |
| P-002 | baixa | bug | arena_builder / colisores | Lintel do arco não bloqueia projéteis (só os pilares) | Atirar por cima do arco | Caixa extra no colisor do arco |
| P-003 | baixa | bug | sim_world (projéteis) | Caixas giradas usam AABB conservadora: projétil bate "antes" da parede | Atirar rente a um bloco girado | Teste contra caixa orientada (OBB) |
| P-004 | média | limite | combate | Projétil × projétil não colidem (só com muralhas e explosões) | Dois disparos de frente se atravessam | Varredura entre massas em voo com regra de choque por dados |
| P-005 | média | limite | IA | IA não usa portais de propósito (abre pares perto do alvo, só) | Limiar × qualquer um, assistir | Avaliar "tiro pelo portal" e "atalho" como opções de utilidade |
| P-007 | baixa | ux | world_effects_view | Anéis de estado empilham em altura sem limite; com muitos estados poluem | Alvo com 4+ estados | Um anel por cor no chão + ícones na barra de vida |
| P-008 | média | risco | event_presenter (clima) | Clima dos eventos usa ajustes do ambiente; no renderizador de compatibilidade quase não aparece. **Não verificado no Mobile** | Capturas daqui: céu continua claro | Conferir no Mobile; se fraco, tingir céu/neblina/sol diretamente |
| P-009 | média | limite | áudio | Música e sons não existem; eventos mostram só "♪ tema" | Qualquer evento | Fase 3: barramentos já existem |
| P-010 | média | risco | IA / simulação | Passo com 40 combatentes IA subiu de 3,4 ms para ~5,8 ms (p99 9–11 ms) com a IA genérica e os eventos | `test_acceptance::test_desempenho_simulacao_headless` | Perfilar `_generic_options`, `_pick_target` (relações) e `select_*`; cache por pensamento |
| P-011 | baixa | risco | relógio | Hitstop desacelera o relógio da simulação: "240 s" de evento demoram mais que 240 s reais em lutas intensas | Cenário do Devorador | Documentado; testes medem por `clock.time`. Decidir se eventos contam tempo real |
| P-012 | média | risco | memória | Ao sair, Godot acusa instâncias vazadas (38 a 800+) e recursos em uso nos testes | Rodar a suíte e ver o fim da saída | Ciclos de referência (entidade ↔ poder, closures ligadas ao bus); `dispose` completo e sinais desconectados |
| P-013 | média | equilíbrio | conteúdo do Devorador | Na simulação de teste o Devorador nunca cai abaixo de 50%: a etapa Fúria não acontece e o desfecho é sempre "Saciado" | `test_cenario_validacao_chegada_do_devorador` | Ajustar resistência/integridade ou dar aos heróis uma forma de "romper" a resistência |
| P-014 | média | equilíbrio | fórmula de dano | Dano por segundo pequeno some contra resistência alta (queimando 9/s → 0,5 no Devorador) | Brasa-Geada × Devorador | Estados com dano que ignora parte da resistência (campo por estado) |
| P-015 | baixa | equilíbrio | Limiar | Limiar causa pouco dano (19 em 25 s de IA × IA) | `test_ia_usa_os_arquetipos` (linha impressa) | Disparo mais forte ou tiro pelo portal (P-005) |
| P-016 | baixa | ux | HUD | Aplicações dos arquétipos aparecem com ícone genérico (losango) na barra | Laboratório com qualquer arquétipo | Ícone por papel de IA do verbo, ou campo `icone` na aplicação |
| P-017 | média | risco | apresentação | ~570 draw calls com 10 combatentes (corpo feito de peças) | Medido na Fase 1 | Fase 3: malha única + esqueleto |
| P-019 | baixa | equilíbrio | evento do Devorador | "Varn devastada" dispara se todos os heróis estiverem caídos ao mesmo tempo, mesmo que sejam imortais e fossem voltar | Raro; heróis incapacitados juntos | Condição "derrotados por mais de N s" |
| P-021 | baixa | ux | menu Acontecimentos | "Salvar um gerado na biblioteca" salva um evento aleatório sem mostrar qual | Clicar o botão | Prévia do evento gerado antes de salvar |
| P-024 | média | limite | mundos | Destruição gravada (Varn 35–85%) não aparece no cenário | Viver o evento de novo | Fase 4: prédios destrutíveis e ruínas a partir de `locais` |
| P-025 | baixa | limite | persistência | Transformações permanentes do universo só valem para participantes de eventos, não no Laboratório/Batalha | — | Aplicar `transformados` em todo `spawn` com estado do universo carregado |
| P-027 | média | limite | Forja de Poderes | Editor de grafo avançado (GraphEdit) ainda não existe | Criar → Editor de grafo avançado (desabilitado) | **Em andamento** |
| P-026 | média | limite | configurações | Troca de teclas só no código | Configurações | **Em andamento** |
| P-029 | média | bug | snapshot (F5/F9) | Salvar instante não guarda campos, portais, telecinese, invocações vinculadas nem o andamento de um acontecimento: carregar no meio de um evento perde o evento | F5 durante a Chegada do Devorador, F9 | Snapshot de `effects` e do `EventDirector` (instâncias, etapas, papéis por uid) |
| P-031 | baixa | ux | F6 no Laboratório | Acontecimento surpresa no Laboratório não tem abrigos (cenário sem casas): civis só pedem ajuda | F6 no Laboratório | Abrigos por obstáculos grandes de qualquer bioma |
| P-032 | baixa | risco | IA genérica | Verbos sem campo `ia` no grafo nunca são usados pela IA (ex.: fechar portais) | — | Aviso na Forja de Poderes: "a IA não sabe quando usar este verbo" |
| P-033 | baixa | ux | registro de combate | Linhas "(contínuo)" de estados só aparecem a cada 2 s; a última fração de um estado que termina pode não aparecer no registro | Queimando curto | Fechar a soma quando o estado acaba |

## Resolvidos

| # | Data | Problema | Como foi resolvido |
|---|---|---|---|
| P-006 | 07/12/2026 | Dano de estados e regeneração enchiam o registro (1.200+ linhas de "recuperou 1,6" numa luta) e números flutuantes de 0,5 | `CombatResolver._log_amount`: ticks pequenos viram uma linha a cada 2 s por alvo/causa; números só ≥ 5 |
| P-018 | 07/12/2026 | Em acontecimentos, Vilg surgia sem a armadura (acompanhante) e o retorno dele nunca acontecia | `EventDirector._spawn_role` traz os acompanhantes da definição |
| P-020 | 07/12/2026 | Resumo da luta contava dano pelo registro limitado a 400 linhas: lutas longas subcontavam | `EncounterRunner` soma pelo sinal `damaged` |
| P-022 | 07/12/2026 | Acontecimentos agendados "daqui a N dias" nunca começavam | Diretor processa agendados vencidos (só com surpresas permitidas); menu mostra "Chegou o dia: … Viver" |
| P-023 | 07/12/2026 | Leis da realidade alteradas por um evento (ex.: gravidade de Varn) eram gravadas mas não aplicadas ao voltar | Modo evento aplica `leis[lugar]` do estado do universo |
| P-028 | 07/12/2026 | Aviso "ciclo de herança" na saída dos testes parecia erro | É esperado: o teste cria um ciclo de propósito. Documentado aqui |
