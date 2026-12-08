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
| P-013 | média | equilíbrio | conteúdo do Devorador | **Melhorou** (07/12): sem a cura total do "Devorar" e com resistência 80, a etapa Fúria acontece; mas só com a IA os heróis ainda não o derrubam em 240 s (desfecho "Saciado") | `test_cenario_validacao_chegada_do_devorador` | Ajuste fino depois de jogar de verdade; talvez etapa em que civis ajudam |
| P-015 | baixa | equilíbrio | Limiar | Limiar causa pouco dano (19 em 25 s de IA × IA) | `test_ia_usa_os_arquetipos` (linha impressa) | Disparo mais forte ou tiro pelo portal (P-005) |
| P-016 | baixa | ux | HUD | Aplicações dos arquétipos aparecem com ícone genérico (losango) na barra | Laboratório com qualquer arquétipo | Ícone por papel de IA do verbo, ou campo `icone` na aplicação |
| P-017 | média | risco | apresentação | ~570 draw calls com 10 combatentes (corpo feito de peças) | Medido na Fase 1 | Fase 3: malha única + esqueleto |
| P-019 | baixa | equilíbrio | evento do Devorador | "Varn devastada" dispara se todos os heróis estiverem caídos ao mesmo tempo, mesmo que sejam imortais e fossem voltar | Raro; heróis incapacitados juntos | Condição "derrotados por mais de N s" |
| P-021 | baixa | ux | menu Acontecimentos | "Salvar um gerado na biblioteca" salva um evento aleatório sem mostrar qual | Clicar o botão | Prévia do evento gerado antes de salvar |
| P-024 | média | limite | mundos | Destruição gravada (Varn 35–85%) não aparece no cenário | Viver o evento de novo | Fase 4: prédios destrutíveis e ruínas a partir de `locais` |
| P-025 | baixa | limite | persistência | Transformações permanentes do universo só valem para participantes de eventos, não no Laboratório/Batalha | — | Aplicar `transformados` em todo `spawn` com estado do universo carregado |
| P-029 | média | bug | snapshot (F5/F9) | Salvar instante não guarda campos, portais, telecinese, invocações vinculadas nem o andamento de um acontecimento: carregar no meio de um evento perde o evento | F5 durante a Chegada do Devorador, F9 | Snapshot de `effects` e do `EventDirector` (instâncias, etapas, papéis por uid) |
| P-031 | baixa | ux | F6 no Laboratório | Acontecimento surpresa no Laboratório não tem abrigos (cenário sem casas): civis só pedem ajuda | F6 no Laboratório | Abrigos por obstáculos grandes de qualquer bioma |
| P-032 | baixa | risco | IA genérica | Verbos sem campo `ia` no grafo nunca são usados pela IA (ex.: fechar portais) | — | Aviso na Forja de Poderes: "a IA não sabe quando usar este verbo" |
| P-034 | baixa | ux | editor de grafo | "Organizar" deixa ligações longas cruzando a tela (grafos base não tinham posições) | Abrir Projétil com estado | Layout por camadas com redução de cruzamentos; salvar posições dos exemplos |
| P-035 | baixa | ux | editor de grafo | Ligar numa entrada que já tem ligação troca a antiga sem avisar | Arrastar duas saídas para a mesma entrada | Aviso no status ou destacar a ligação removida |
| P-036 | média | limite | editor de grafo | Grafos embutidos em poderes gerados (`grafo_embutido`) não abrem no editor | Poder gerado salvo na biblioteca | Abrir verbo embutido e salvar de volta no poder |
| P-037 | baixa | limite | editor de grafo | Parâmetros do grafo: não dá para renomear nem remover pela interface (só criar e mudar o padrão) | Inspetor do grafo | Botão remover/renomear que atualiza as referências @nome |
| P-038 | baixa | limite | editor de grafo | Sem copiar/colar entre grafos, comentários ou grupos de nós | — | Área de transferência em JSON; nós de comentário |
| P-039 | baixa | ux | bancada de teste | Bancada usa sempre Jhon Black como conjurador e um alvo a 6 m; não dá para escolher alvo, objetos ou cenário | Testar telecinese sem rocha por perto | Opções de cenário da bancada (alvo, distância, objetos, equipe) |
| P-040 | baixa | ux | Configurações | Valores dos controles deslizantes ficam cortados na borda direita do painel | Configurações | Limitar largura do slider |
| P-041 | baixa | limite | controles | Botões do mouse não são remapeáveis; não há suporte a controle (gamepad) | Configurações → Teclas | Estender `KeyBindings` para mouse e joypad |
| P-042 | baixa | ux | Configurações → Teclas | Cada ação aceita só uma tecla ao trocar (Esquivar tinha Ctrl e C; trocar perde a segunda) | Trocar Esquivar | Botão "+ tecla alternativa" |
| P-043 | baixa | risco | editor de grafo | A tela refaz todos os nós a cada mudança: bem até ~100 nós, pode ficar lenta perto do limite de 256 | Grafo grande | Atualizar só o nó alterado |
| P-044 | baixa | limite | editor de grafo | "Papel na IA" edita só o papel; alcance, alvo, quando, segurar e peso só pelo JSON | Inspetor do grafo | Formulário completo das dicas de IA |
| P-045 | média | limite | Forja de Eventos | Ações, saídas, condições e consequências ainda são editadas em JSON (com validação), sem formulário próprio; o JSON exibido reordena as chaves em ordem alfabética | Etapas do Devorador | Formulário por tipo de ação/condição (oficina das Fases 5–6) |
| P-046 | baixa | limite | Forja de Eventos | Participante gerado (definição embutida) não pode ser trocado no formulário | Evento gerado salvo | Escolher da biblioteca ou gerar de novo |
| P-047 | baixa | limite | Forja de Eventos | Objetivos e relações entre equipes não aparecem no formulário (só no arquivo) | — | Aba "Objetivos e equipes" |
| P-048 | média | risco | Regras do universo | Remover um estado limpa as referências dentro do universo, mas não avisa se poderes ou eventos usam esse estado (eles param de aplicá-lo sem erro) | Remover "queimando" e usar Brasa-Geada | Consultar `referrers` no registro antes de remover |
| P-049 | baixa | limite | universo ativo | O universo escolhido em "Usar nas partidas" vale para arenas e acontecimentos, mas não para a bancada do editor de grafo nem para a validação por simulação do gerador | — | Passar o universo ativo também a esses mundos |
| P-050 | baixa | limite | Regras do universo | Não dá para criar uma propriedade padrão nova pela interface (só editar as que existem) | Propriedades padrão | Linha "+ propriedade" com tipo e rótulo |
| P-051 | média | limite | atualizador | Arquivos apagados no repositório continuam na sua pasta depois de atualizar (o atualizador só escreve e troca) | Remover um script no GitHub e atualizar | Manifesto de arquivos do projeto em `versao.json` para apagar os que saíram |
| P-052 | baixa | ux | atualizador | "Reiniciar agora" trava a tela enquanto reimporta (pode levar um minuto) | Depois de instalar | Mostrar janela de progresso e reimportar em processo separado |
| P-053 | baixa | risco | atualizador | O pacote baixado inclui as imagens de referência (~21 MB); cada atualização baixa tudo de novo | Atualizar | Baixar só o que mudou (comparar hashes) ou mover referências para fora do repositório |
| P-054 | média | risco | atualizador | Se o editor do Godot estiver aberto com o projeto durante a atualização, ele pode regravar arquivos antigos por cima | Atualizar com o editor aberto | Avisar para fechar o editor; ou atualizar só fora do editor |
| P-055 | baixa | risco | atualizador | Daqui só deu para conferir parte: o pacote real do GitHub (21 MB) instala certinho numa pasta vazia e fica idêntico ao projeto (`tools/teste_pacote_real.gd`), mas o download feito pelo próprio Godot só roda no seu computador | — | Primeiro uso: procurar → baixar → instalar → reiniciar; se falhar, a mensagem aparece na tela |
| P-056 | baixa | ux | central de ajuda | "Abrir exemplo no editor de grafo" abre o primeiro grafo que usa o nó, mas não seleciona nem centraliza o nó nele | Ajuda → Empurrar → Abrir exemplo | Passar o id do nó e focar ao abrir |
| P-057 | média | limite | modo simples | O modo simples por enquanto esconde campos e resume etapas; ainda não tem assistentes nem formulários próprios (cap. 31.4, Fase 3) | Forja de Eventos no modo simples | Assistentes passo a passo sobre os mesmos modelos |
| P-058 | baixa | limite | ajuda | 21 de 79 nós não aparecem em nenhum grafo da biblioteca, então ficam sem exemplo de uso (cap. 31.7) | Ajuda → um nó de matemática | Mini-grafos de exemplo por nó |
| P-059 | baixa | limite | Forjas de Personagem e Poderes | Ainda sem F1 da central de ajuda e sem seletor de modo | Abrir as Forjas | Mesma integração dos outros editores |
| P-060 | baixa | ux | arena | F1 na arena mostra o painel antigo de controles, não a central de ajuda | F1 numa partida | Abrir a central com a tela "arena" (pausando) |
| P-062 | baixa | ux | HUD | Itens no chão mostram nome e barra de vida como personagens (poluem a tela com muitos itens) | Laboratório: poção, cristal e escudo | Rótulo só ao mirar/aproximar; barra só se danificado |
| P-064 | baixa | ux | visual de item na mão | O item na mão é uma cópia reduzida presa ao ponto da mão, não ao osso; a animação de prévia pode balançá-lo | Pegar a espada e andar | Esqueleto da Fase 3 com ponto de encaixe real |
| P-065 | média | limite | IA × itens | NPCs usam as mesmas intenções, mas a IA ainda não decide pegar, usar ou disputar itens (Etapa E) | — | Opções de utilidade para itens ao alcance |
| P-067 | baixa | limite | itens no jogo | Itens de exemplo só aparecem no Laboratório; batalhas e acontecimentos ainda não colocam itens nem dão recompensas | Batalha épica | Recompensas e itens no gerador (Etapas C/F) |
| P-068 | baixa | ferramenta | testes | Um SCRIPT ERROR no meio de um teste interrompe a função mas o executor GDScript não conta como falha (o teste parece passar com menos verificações) | Erro de tipo dentro de um teste | Mitigado: `tools/testar.sh` falha se aparecer SCRIPT ERROR; ideal: contar verificações esperadas por teste |
| P-069 | baixa | ux | visual de equipamento | Equipado no corpo é uma cópia da forma do item posta por região (armadura vestindo o corpo inteiro, mochila nas costas); não segue animação nem ossos | Equipar armadura e andar | Encaixe por osso no esqueleto da Fase 3 |
| P-070 | baixa | limite | equipamentos | Equipar ainda não liga/desliga poderes nem muda colisão e animações (seção 11 pede); só propriedades, resistências, peso e aparência | Equipar a armadura | Poderes de item na Etapa C; colisão/animação com o esqueleto |
| P-071 | baixa | limite | bolsa por volume | Volume do item, sem propriedade "volume", é estimado pela caixa do corpo (altura × largura²) | Universo com bolsa por volume | Propriedade volume nos itens base ou calculada pelo visual |
| P-072 | baixa | limite | escudo | Escudo bloqueia por ângulo em relação a quem causou o dano; dano de área ou sem autor (queda, estado) passa direto, e projétil vale pela posição do atirador, não pela direção do projétil | Detonar perto de quem segura o escudo | Passar a direção do impacto ao `damage` |
| P-073 | baixa | ux | inventário | Arrastar e soltar entre grupos ainda não existe (só botões); roubar e "abrir/fechar" recipiente não têm ação própria | Abrir inventário | Arrastar na lista; roubar com regra do universo |
| P-074 | média | limite | itens especiais | Objetos conscientes (personalidade, objetivos, fala), múltiplas formas e item que vira personagem jogável não existem | Aba Regras da oficina | IA de objetos sobre a IA existente, sem obrigar objetos comuns |
| P-075 | baixa | limite | oficina | Importar modelo GLB ainda não existe (precisa de carregador que só aceite malhas e materiais, sem scripts) | Oficina de Objetos | GLTFDocument com validação e cópia para user:// |
| P-076 | baixa | ux | oficina | Sem alça 3D de arrastar no palco (só números e teclado) e sem miniatura do item na biblioteca | Mover uma peça | Gizmo de eixos; miniatura gerada por SubViewport |
| P-077 | baixa | limite | gatilhos de item | Faltam "ao reparar" (não há reparo), "ao entrar em mundo" (não há mundos), "ao receber energia" e "ao mudar propriedade" | Aba Gatilhos | Entram com reparo, mundos e observadores de propriedade |
| P-078 | baixa | limite | poderes de item | Energia só do item ou do portador; "ambiente", "fonte vinculada" e "recurso consumível" ainda não | Aba Poderes | Fontes de reserva extras no PowerInstance |
| P-079 | baixa | limite | vínculo | Vínculo por espécie e linhagem não existe (não há espécies); só personagem, etiqueta ou condição | Aba Regras | Depois da Forja de espécies |
| P-080 | baixa | limite | itens salvos | Itens salvos na oficina não aparecem sozinhos no Laboratório comum nem nos geradores (só pelo ▶ Testar e por acontecimentos) | Salvar um item e abrir o Laboratório | Escolher itens no Laboratório; recompensas no gerador (P-067) |
| P-081 | baixa | ux | oficina | Mudar campos de número grava um passo de desfazer por mudança da caixa (desfazer pode exigir vários cliques) | Arrastar o valor de uma caixa | Agrupar mudanças contínuas num passo |
| P-082 | alta | relato | combate | Relato do proprietário: combate travado; "frequentemente um poder prende o personagem e não há o que fazer" | Partida real (anexo 09) | Reproduzir com cada verbo (segurar/soltar/cancelar/dano/esquiva/troca); instrumentar estados (anexo 09.1–09.2) |
| P-083 | média | relato | controles | Relato: difícil entender o que usar e a diferença entre os dois botões | Partida real | Documentar o significado atual, rótulos semânticos dinâmicos na HUD (anexo 09.3) |
| P-084 | média | relato | Energia Vermelha | Relato: "moldar uma lança" sem resultado aparente | Energia Vermelha → Moldar | Reproduzir passo a passo (reserva, forma, verbo, spawn, visual) e mostrar qual etapa falha; não "consertar" só o visual (anexo 09.1.3) |
| P-085 | média | relato | combate físico | Relato: combate físico não percebido | Golpear com LMB | Reações de impacto, feedback, chutes/agarrões (anexo 09.4) |
| P-086 | média | relato | IA | Relato: bots parecem nunca errar | Lutar contra a IA | Auditoria de percepção/mira/reação (anexo 09.5) |
| P-087 | baixa | relato | cenários | Relato: cenários pequenos, parecem arenas | Jogar | São arenas/laboratório de propósito nesta fase; mundo-vitrine é Fase 4 (anexo 10) |
| P-088 | média | equilíbrio | maestria em luta | Maestria cresce com cada verbo usado, também durante lutas da IA: lutas longas mudam o equilíbrio (o teste da IA × arquétipos desliga a evolução para isolar) | Batalha longa contra o Jhon | Calibrar "por_uso"; opção do universo para crescer só em treino |
| P-089 | baixa | limite | maestria | Aspectos "precisão", "estabilidade" e "resistência à interrupção" ainda não existem (a mira da IA é perfeita: P-086) | Oficina de Evolução → Maestria | Entram com mira falível e estados de canal (anexo 09) |
| P-090 | baixa | limite | evolução | Gatilhos "ao entrar em dimensão" e "ao estabelecer relação" não existem (não há dimensões nem relações individuais) | — | Com mundos (Fase 4) e relações (Etapa E) |
| P-091 | baixa | limite | evolução | Descoberta de técnicas só por aplicações bloqueadas na definição do poder (não há exploração de parâmetros nem observação) | Lança dupla do Jhon | Etapa F: descoberta por combinação de verbos e observação |
| P-092 | baixa | ux | oficina de evolução | A lista de propriedades mostra todas as numéricas do preset (aceleração, frenagem…), pouco úteis para a maioria | Abrir a oficina | Mostrar as comuns primeiro e "mais…" |
| P-093 | baixa | limite | evolução | Transformações que evoluem independentemente da forma original e escolha do que se preserva na transição ainda são as regras atuais do transformar | — | Etapa F com formas persistentes |
| P-094 | média | limite | vida própria | NPCs ainda não formam alianças, recrutam companheiros, viajam entre regiões nem mudam de objetivo sozinhos (seção 28) | Laboratório com companhia | Etapa F (regiões, simulação distante) e organizações (anexo 12) |
| P-095 | baixa | limite | vida própria | Sem malha de navegação: o NPC anda em linha reta com desvio local; em cenários fechados pode prender em paredes | Mapa com obstáculos grandes | Navegação regional (anexo 03) |
| P-096 | baixa | ux | crônica | Crônica só no mundo aberto agora (Laboratório/partida); não há crônica do universo inteiro por personagem nem restauração de versão em cópia | Tecla K | Etapa F com instâncias vivas |
| P-097 | baixa | limite | percepção | Percepção é por distância (sem linha de visão) | NPC "vê" através de pilares | Raio de visão com oclusão simples |
| P-099 | média | limite | universo vivo | Viagens entre regiões são só pelo botão (NPCs não decidem viajar sozinhos; sem rumores entre regiões) | Tela do Universo | Rotas e conhecimento por região na simulação distante |
| P-100 | média | limite | universo vivo | Só um universo principal por vez na tela; realidades alternativas são criadas mas ainda não há lista para abrir outra | Criar realidade | Seletor de realidade no menu |
| P-101 | baixa | limite | simulação distante | Disputas distantes não ferem de verdade (incapacita e recupera); mortes, alianças e recrutamento fora da tela ainda não existem | Avançar anos com rivais | Regras de mortalidade do universo |
| P-102 | baixa | limite | universo vivo | Nível "abstrato" é o mesmo mecanismo do simplificado com blocos maiores (sem agregação de populações grandes) | Universo com muitos personagens | Agregar não-importantes por grupo na Etapa G |
| P-103 | baixa | física | arena | Dois corpos criados exatamente no mesmo ponto se empurram para cima indefinidamente (Godot); ao carregar região já separamos, mas outros caminhos de criação podem repetir | Criar duas entidades no mesmo ponto | Separação genérica no spawn |
| P-104 | baixa | ux | universo vivo | Aprovar técnica e aplicar definição só na tela do Universo (não dentro da partida) | — | Avisos na Crônica (K) |
| P-106 | média | desempenho | universo vivo | Avançar o tempo tem custo fixo de montar e salvar cada região (~10 ms por instância: 500 registradas ≈ 5 s por avanço) | Universo com 500 personagens | Manter regiões distantes montadas em cache; salvar só o que mudou |
| P-107 | média | desempenho | IA de combate | 50 combatentes ativos ≈ 20 ms em p99 numa CPU de nuvem; busca de alvo O(n²) | Batalha grande | Índice espacial na escolha de alvo; medir na máquina de referência |
| P-108 | baixa | limite | tutoriais | Tutoriais não usam sandbox própria: o que você cria vai para a sua biblioteca (é seu); não há tutorial do controle básico nem do anexo (seção 15) | Aprender | Trilha do anexo 15 com laboratório dedicado |
| P-033 | baixa | ux | registro de combate | Linhas "(contínuo)" de estados só aparecem a cada 2 s; a última fração de um estado que termina pode não aparecer no registro | Queimando curto | Fechar a soma quando o estado acaba |

## Resolvidos

| # | Data | Problema | Como foi resolvido |
|---|---|---|---|
| P-006 | 07/12/2026 | Dano de estados e regeneração enchiam o registro (1.200+ linhas de "recuperou 1,6" numa luta) e números flutuantes de 0,5 | `CombatResolver._log_amount`: ticks pequenos viram uma linha a cada 2 s por alvo/causa; números só ≥ 5 |
| P-018 | 07/12/2026 | Em acontecimentos, Vilg surgia sem a armadura (acompanhante) e o retorno dele nunca acontecia | `EventDirector._spawn_role` traz os acompanhantes da definição |
| P-020 | 07/12/2026 | Resumo da luta contava dano pelo registro limitado a 400 linhas: lutas longas subcontavam | `EncounterRunner` soma pelo sinal `damaged` |
| P-022 | 07/12/2026 | Acontecimentos agendados "daqui a N dias" nunca começavam | Diretor processa agendados vencidos (só com surpresas permitidas); menu mostra "Chegou o dia: … Viver" |
| P-023 | 07/12/2026 | Leis da realidade alteradas por um evento (ex.: gravidade de Varn) eram gravadas mas não aplicadas ao voltar | Modo evento aplica `leis[lugar]` do estado do universo |
| P-026 | 07/12/2026 | Troca de teclas só no código | Configurações → Teclas: trocar por clique, conflitos em vermelho, restaurar padrão (`core/key_bindings.gd`) |
| P-027 | 07/12/2026 | Editor de grafo avançado não existia | `scenes/editor_grafo.tscn`: GraphEdit sobre o mesmo JSON, paleta, inspetor, erros no nó, desfazer/refazer, salvar cópia, bancada com trace passo a passo; Forja de Poderes abre o verbo no editor e troca o grafo de um verbo |
| P-030 | 07/12/2026 | Entrada de massa/conjunto sem ligação compilava calada (o nó simplesmente não fazia nada) | Compilador avisa no próprio nó |
| P-014 | 07/12/2026 | Dano contínuo de estados sumia contra resistência alta (queimando 9/s → 0,5 no Devorador) | Estados têm "ignora resistência" (penetração 0–1) no dano por segundo; queimando 0,6, esmagado 0,5; editável em Regras do universo |
| P-061 | 07/12/2026 | Rocha, caixote e torre não tinham visual próprio e eram desenhados como humanoides | Formas de objeto em tamanho real (rocha, caixote, torre, espada, poção, cristal, escudo, baú) |
| P-063 | 07/12/2026 | Espada na mão não mudava os golpes e escudo não bloqueava | Arma soma dano/alcance/tipo ao golpe no `CombatResolver` e se desgasta; escudo absorve dano frontal e quebra |
| P-066 | 07/12/2026 | Com as mãos ocupadas o item ia para uma bolsa sem limite e sem tela | Bolsa com regra (espaços/peso/volume/dimensional/ilimitado/nenhum), mochila soma, tela de inventário (I) |
| P-098 | 07/12/2026 | Poder condicional de item (espada que desperta) só era concedido no passo seguinte ao gatilho; podia "perder" a concessão se o teste olhasse logo depois | Sincronizar poderes condicionais DEPOIS dos gatilhos no mesmo passo |
| P-105 | 07/12/2026 | Entrando numa região do universo, personagem e espada no mesmo ponto subiam sem parar (a 160 m de altura em 3 s) | `UniverseSession._unstick` separa corpos sobrepostos ao carregar; a disputa distante solta o item à frente, não no mesmo ponto |
| P-028 | 07/12/2026 | Aviso "ciclo de herança" na saída dos testes parecia erro | É esperado: o teste cria um ciclo de propósito. Documentado aqui |
