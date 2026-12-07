# FORJA | Documento mestre de desenvolvimento (v1.4)

**Prompt integral para Claude Code • Especificação de produto, arquitetura e implementação • v1.1 (v1.0 + adendo de geração procedural e qualidade visual)**

## 00. Mandato
Claude, atue como arquiteto de software, game designer, artista técnico, engenheiro de gameplay, especialista em ferramentas de criação, simulação e QA. Desenvolva comigo um sandbox 3D pessoal, offline, em que eu possa materializar os heróis, poderes, mundos e histórias dos meus livros. Não é um produto comercial, não tem prazo de lançamento, monetização, multiplayer obrigatório ou metas de vendas. O objetivo é conseguir abrir o programa quando surgir uma ideia e transformá-la em algo jogável sem solicitar código novo para cada personagem.

Este documento é uma visão completa, não uma ordem para gerar tudo em uma única execução. Implemente em fatias verticais verificáveis, preservando um jogo funcional a cada etapa. Não entregue somente documentação, menus vazios ou sistemas que simulam funcionamento. Quando tiver acesso ao repositório, inspecione-o antes de alterar. Caso não tenha acesso, declare isso e forneça instruções executáveis. Não invente resultados de testes. Não modifique o Genera ou outro projeto existente sem autorização; a FORJA é independente. Reutilização de componentes só após verificar compatibilidade, licença e dependências, em cópia ou branch própria.

## 01. Visão e princípios
A FORJA é simultaneamente oficina, jogo, simulador e palco. O criador pode construir uma entidade, experimentar sua natureza, colocá-la em um mundo e assumir seu controle ou assistir à sua história. O ciclo é imaginar → criar → testar → ajustar → salvar → viver → observar → registrar → reutilizar. Deve ser possível começar a brincar em menos de um minuto após abrir o programa. O tempo investido criando deve produzir prazer, não parecer preenchimento de planilhas.

A liberdade é mais importante que balanceamento competitivo. Um deus pode ser mais forte que um humano. Não imponha classes, raridades, níveis, mana, cooldown, progressão ou regras de RPG universais; ofereça-os como opções por universo. A estética low poly estilizada é uma escolha deliberada, com silhuetas expressivas, cores autorais e efeitos fortes. Não confundir simplicidade geométrica com visual descuidado.

O programa deve funcionar sem IA de nuvem. IA opcional pode auxiliar a criação, nunca ser requisito para usar um herói salvo. Não exigir programação do usuário para fenômenos comuns. Não prometer expressividade literalmente infinita: operações novas podem exigir extensão do motor; exponha essas fronteiras claramente.

## 02. Modos e navegação
Tela inicial: continuar última sessão, universos, biblioteca, criar, arena rápida, configurações. Dentro de um universo, abas Corpo, Identidade, Poderes, Efeitos, Movimentos, Equipamentos, Mundo, Entidades, História, Regras e Testes. Ofereça busca global, favoritos, recentes, tags, filtros, duplicação, modelos iniciais e navegação de volta ao item anterior. Uma barra persistente mostra universo ativo, alterações não salvas e botão Testar agora.

Modos: Criador (edição pausada), Jogador (controle direto), Espectador (câmera livre e acompanhamento), Diretor (eventos e poses), Simulação (IA autônoma), Laboratório (cenários controlados). Transição entre modos sem recarregar todo o mundo quando possível. Teste em cópia descartável por padrão; opção explícita para aplicar resultados ao mundo canônico. Poder trocar de personagem, controlar antagonistas, pausar, acelerar, reiniciar e observar qualquer entidade.

## 03. Arquitetura técnica
Use Godot 4.x na versão estável compatível com o ambiente instalado, GDScript tipado inicialmente, Linux Mint como alvo primário. Hardware de referência: Ryzen 7 7735HS, Radeon 680M integrada, 24 GB de RAM compartilhada. Não assumir GPU dedicada. Avalie renderizador Compatibility e Mobile/Forward+ com benchmarks reais; escolha um padrão e documente diferenças. Blender é ferramenta opcional de produção, não dependência em runtime.

Separe núcleo de dados, runtime, apresentação e editores. Módulos: ContentRegistry, EntityRuntime, PropertySystem, PowerCompiler, PowerVM, EventBus, SpatialIndex, MotionController, CombatResolver, VFXRuntime, AudioRuntime, WorldStreamer, SimulationScheduler, AIController, SaveService, TimelineService, ForgeUI e TestHarness. Use interfaces claras, sinais tipados e injeção de dependências onde útil; evite autoloads gigantes e buscas globais a cada frame. Não replique relógios, sistemas de dano ou gerenciadores de entidades. Um único relógio de simulação com escalas explícitas; UI e render podem ter relógios independentes sem duplicar lógica.

Estrutura sugerida: core/, content/, runtime/entities/, runtime/powers/, runtime/combat/, runtime/world/, runtime/ai/, presentation/, editors/, tests/, docs/, assets/. Conteúdo do usuário em user://, separado de res://. Recursos internos podem ser .tres; formato de intercâmbio JSON versionado, com assets GLB e imagens referenciados por identificadores. Não executar recursos ou scripts arbitrários importados.

## 04. Modelo de dados e biblioteca
Defina IDs estáveis UUID, schema_version, revision, nome, descrição, tags, autor opcional, dependências, miniatura e datas. Tipos: UniverseDefinition, WorldDefinition, EntityDefinition, BodyDefinition, MaterialDefinition, PowerDefinition, GraphDefinition, VFXDefinition, AnimationDefinition, ItemDefinition, FactionDefinition, ScenarioDefinition, RuleSet e SaveSnapshot. Separe definição reutilizável de estado da instância. Dois clones do mesmo herói não compartilham HP, memória ou cooldown por acidente.

Suporte referências por ID, herança opcional com overrides explícitos, variantes, duplicação profunda ou vinculada, resolução de dependências e detecção de ciclos. Exclusão mostra referências afetadas; não destrua conteúdo dependente silenciosamente. Importação valida esquema, limites de tamanho, caminhos e tipos. Exportação de pacote inclui manifesto, dependências e hashes; conflito de ID oferece manter, substituir ou importar como cópia. Biblioteca global e bibliotecas por universo. Busca por poder, aparência, espécie, mundo e relações.

## 05. Forja corporal e identidade
Editor 3D com órbita, pan, zoom, iluminação neutra e cinematográfica, vistas frontal/lateral/traseira, grade, espelho e undo/redo. Corpo inicial humanoide com rig compartilhado, meshes modulares e parâmetros de proporção: altura, largura, tronco, ombros, braços, pernas, mãos, pés, cabeça, rosto, olhos, nariz, boca, musculatura e postura. Permitir assimetria, cicatrizes, marcas, cabelo, barba, chifres, cauda, asas, armadura, roupas e acessórios. Ajustes devem preservar pesos e limites de articulação quando possível.

Editor de peças por primitivas (cubo, esfera, cápsula, cilindro, cone, plano), transformações, extrusão simples quando implementada, união visual, simetria, encaixe, pivôs e sockets. Diferencie edição de malha de montagem modular; não finja oferecer um Blender completo. Importar GLB validado com escala, rig e materiais; retargeting com mapeamento manual de ossos. Cor por peça, paleta, roughness, metallic, emissão, transparência e padrões simples. LOD e colisores gerados ou ajustáveis. Corpos não humanoides em fase posterior, com rigs próprios e animações compatíveis.

Identidade: nome, título, espécie, origem, idade, biografia, voz, personalidade, valores, medos, desejos, objetivos, alianças, rivalidades, conhecimento e segredos. Atributos não são fixos: criador define propriedades com unidade, tipo, valor inicial, limites, modificadores e visibilidade. Formas alternativas e transformações preservam identidade e regras de transferência de estado. Miniatura automática e ficha de personagem exportável.

## 06. Motor de propriedades e leis
Implemente propriedades tipadas (booleano, inteiro, float, vetor, enum, tag, referência e conjunto), com escopo entidade, região, mundo ou universo. Diferencie massa física de resistência narrativa; velocidade de movimento de velocidade de processamento; força aplicada de dano. Modificadores têm origem, duração, prioridade, operação e política de empilhamento. Pipeline previsível: base → modificadores aditivos → multiplicativos → overrides → limites → regras especiais, documentando exceções.

Não use infinito IEEE como valor físico. Represente ausência de teto como política explícita, mantendo valores numéricos finitos e limites de segurança da simulação. Use escalas logarítmicas ou níveis de magnitude para grandezas cósmicas quando necessário. Regras podem definir mortalidade, regeneração, causalidade, gravidade, resistência, invulnerabilidade condicional, transformação e transferência de energia. Defina precedência entre leis universais, locais e pessoais; em conflito, mostrar explicação e permitir prioridade explícita. Uma entidade imortal pode ser derrotada, aprisionada ou incapacitada conforme sua regra, sem necessariamente morrer.

## 07. Forja de poderes: conceito fundamental
Não faça um catálogo disfarçado de feitiços. Um poder é uma capacidade persistente composta por fontes, propriedades, operações, permissões, condições e manifestações. Uma habilidade é apenas uma aplicação salva desse poder. O mesmo poder deve produzir ações diferentes durante o combate, sem abrir o editor. Exemplo: controlar energia vermelha permite condensar, revestir, moldar, projetar, sustentar, redirecionar e dissipar, se essas operações forem autorizadas pelo criador.

Separe definição lógica, controle, aparência, áudio e regras de custo. Um fenômeno invisível pode ter efeito físico; um efeito visual pode ser puramente cosmético. Não vincule dano à quantidade de partículas. Ofereça três níveis de edição: intuitivo (assistente e blocos), avançado (grafo visual), especialista (expressões e extensões controladas). Todos editam o mesmo modelo subjacente; alterações não devem destruir informações avançadas silenciosamente.

## 08. Linguagem visual de fenômenos
Use GraphEdit/GraphNode ou equivalente validado. Portas tipadas: fluxo, número, booleano, vetor, posição, entidade, conjunto de alvos, propriedade, forma, recurso e evento. Grafo com zoom, minimapa, seleção múltipla, copiar/colar, grupos, comentários, subgrafos reutilizáveis, pesquisa de nós e conexões sugeridas. Mostrar erros diretamente no nó. Conexões inválidas são rejeitadas com motivo. Ciclos só por nós de repetição ou estado explicitamente limitados. Compilar grafo em representação intermediária validada, não interpretar UI a cada frame.

Famílias de nós:
- Eventos: pressionar, segurar, soltar, acertar, receber dano, morrer, entrar em área, intervalo, mudança de propriedade, transformação, comando de IA.
- Fontes: corpo, alvo, ponto, objeto, campo, dimensão, reserva, ambiente, evento anterior.
- Seleção: raio, cone, linha, esfera, caixa, contato, proximidade, facção, tags, visibilidade, alvo manual, exclusões.
- Matemática: soma, produto, curvas, clamp, interpolação, distância, direção, ruído com seed, comparação, conversão de unidade.
- Fluxo: condição, sequência, paralelo controlado, espera, repetição limitada, cancelamento, estado, transição, subgrafo.
- Operações: criar, mover, aplicar força, atrair, repelir, alterar propriedade, absorver, transferir, emitir, destruir entidade fictícia, reparar, transformar, invocar, teletransportar, vincular, dividir, fundir, sustentar, refletir, dissipar.
- Formas: ponto, esfera, raio, cone, onda, disco, lâmina, parede, volume, trajetória, malha procedural simples, conjunto de instâncias.
- Apresentação: aura, partículas, trilha, decalque, som, luz, animação, câmera, vibração opcional.
- Estado: reserva, duração, acumulação, memória local, alvo vinculado, fase, modificador, propriedade derivada.

Cada nó possui contrato de entrada/saída, custo estimado, documentação, exemplos e teste unitário. Registre novos tipos em catálogo extensível. O runtime deve aceitar operações genéricas sobre propriedades e entidades sem hardcode de nomes de heróis. Um nó novo exige implementação real, não apenas entrada de menu.

## 09. Execução, segurança e depuração dos poderes
PowerCompiler valida tipos, dependências, permissões, ciclos, parâmetros e disponibilidade dos nós. PowerVM executa por evento e tick conforme necessidade; não reavaliar grafos inativos. Contexto inclui caster, alvo, origem, direção, intensidade, mundo, tempo, seed e causa. Defina transações para custo e efeito, cancelamento, limpeza de entidades temporárias, falhas parciais e restituição configurável. Efeitos persistentes têm proprietário e ciclo de vida. Evite loops de eventos como dano → reação → dano infinito por profundidade e orçamento de execução.

Trace visual mostra nós executados, valores, alvos, custo, tempo e motivo de falha. Teste passo a passo, breakpoints, pausa e inspeção de propriedades. Limites técnicos configuráveis de instruções, memória, entidades e eventos por tick; nunca confundir esses limites com regras narrativas. Extensões futuras em DSL própria ou Lua isolada, sem acesso a rede, sistema de arquivos, shell ou APIs irrestritas. Não usar eval de código importado. Documentar que sandbox de scripts exige auditoria antes de ativar.

## 10. Controle livre em tempo real
O jogador não deve abrir uma árvore de nós no meio de uma luta. Use camadas de controle: movimentação independente, ação física, canal de poder ativo e modificadores. Exemplo inicial: WASD movimento, mouse mira, clique ação primária, clique direito secundária, tecla de canalização, roda intensidade, menu radial para operações, atalhos para aplicações favoritas. Todos remapeáveis; gamepad opcional. Evite exigir seis teclas simultâneas.

Um poder define verbos disponíveis, parâmetros contínuos e gestos aceitos. Ao segurar condensar, intensidade cresce; arrastar define direção ou trajetória; soltar projeta; alternar para revestir transfere energia para o corpo; cancelar dissipa conforme regra. Permitir controlar posição, escala, orientação, duração, quantidade, dispersão e alvo dentro das permissões. Menu radial pode desacelerar tempo opcionalmente. Favoritos são macros de operações existentes, não a única forma de usar poder. HUD mostra estado, intenção, alvo, custo e feedback de indisponibilidade. Ofereça controles simples e avançados por personagem.

## 11. Casos de validação da expressividade
Crie exemplos editáveis, não personagens hardcoded. Jhon Black: força sem teto narrativo, imortalidade e energia vermelha manipulável; não invente detalhes canônicos além disso sem marcar como exemplo. Vilg Bronze: superforça, armadura encantada e retorno à vida condicionado à proximidade da armadura. Testar distância, destruição ou ausência da armadura conforme regras configuradas pelo usuário.

Outros arquétipos de teste: manipulador gravitacional (campos e direção); elemental (fogo e gelo com estados); velocista (movimento, percepção e colisão contínua); telecinético (seleção e controle de objetos); invocador (entidades vinculadas); metamorfo (troca de forma); copiador (permissões e restrições); portalista (pares de portais e transformação de coordenadas); regenerador (reparo e condições); manipulador temporal (tempo local e snapshot restrito). Para tempo reverso, não prometer reversão arbitrária do universo: implementar escopo, histórico e regras de conflito. Para cópia de poderes, validar dependências e evitar recursão. Para portais, limitar travessias repetidas por tick. Para cada arquétipo, demonstrar pelo menos três aplicações diferentes do mesmo poder, salvar e recarregar sem alterar código específico do herói. Registrar operações genéricas ainda ausentes.

## 12. Forja visual e sonora
Editor VFX com preview em personagem, objeto ou cenário; fundo claro/escuro; escala real; reprodução, pausa, scrub e loop. Camadas: mesh emissiva, partículas CPU/GPU conforme renderizador, trail, ribbon, decalque, luz, distorção opcional, shader procedural, impacto e pós-processamento. Parâmetros: cor, gradiente, emissão, opacidade, tamanho, vida, velocidade, turbulência, direção, densidade, distribuição, forma, ruído, curva temporal, orientação e attachment. Presets editáveis e combinações em timeline. Auras seguem sockets ou volume corporal. Efeitos podem responder a intensidade, velocidade, dano e estado.

Não dependa de bloom para legibilidade. Ofereça fallback para renderizador sem recurso avançado. Limite luzes dinâmicas e transparências sobrepostas, pool de partículas e LOD visual. Opções para reduzir flashes, tremor, motion blur e efeitos. Áudio em camadas: preparação, loop, impacto, cauda, ambiente, distância e variação de pitch; buses separados para música, voz, ambiente, interface e combate. Importar sons locais com metadados de licença; não incluir música comercial sem autorização. Preview e normalização para evitar clipping. Música adaptativa opcional por intensidade, sem exigir composição automática.

## 13. Forja de movimentos e animações
Biblioteca compartilhada de idle, caminhada, corrida, sprint, salto, queda, aterrissagem, cambalhota, esquiva, dash, golpes, bloqueio, agarrão, voo, pouso, natação e reações. AnimationTree com estados e blend spaces, camadas superiores/inferiores, máscaras de ossos e transições. IK de pés e mãos quando necessário; cabeça acompanha direção com limites naturais. Root motion opcional por ação; movimento autoritativo coerente com colisão. Não duplicar deslocamento por animação e controlador.

Editor de poses com ossos selecionáveis, keyframes, interpolação, espelhamento, timeline, velocidade, eventos e sockets. Criador pode montar sequências de ataques, entrada, janela ativa, recuperação, cancelamento e efeito. Retargeting para rigs compatíveis; corpos muito diferentes precisam de animações próprias. Animação procedural para olhar, inclinação, aterrissagem e asas; não prometer animação cinematográfica automática perfeita. Importação GLB e biblioteca de movimentos com licença verificada.

## 14. Movimento, câmera e combate
Combate deve transmitir velocidade e escala sem perder controle. Controlador com aceleração, desaceleração, inércia configurável, sprint, salto variável, salto múltiplo, wall run opcional, dash terrestre/aéreo, cambalhota, voo livre, frenagem, mergulho e pouso. Capacidades são permissões da entidade. Câmera terceira pessoa com colisão, suavização, FOV adaptativo, lock-on opcional, mira livre, troca de alvo, sensibilidade e distância. Não use tremor permanente; impacto breve e proporcional. Modo espectador com câmera livre.

Ataques físicos: soco, chute, arma, agarrão, arremesso, defesa, esquiva, parry opcional, combos e ataques aéreos. Hitboxes e hurtboxes por fase; sweeps ou CCD para alta velocidade; deduplicação de hits por ataque e alvo. CombatResolver central resolve contato, força, dano, resistência, defesa, estados, impulso e eventos. Separar animação, intenção e resultado. Evitar dano dependente de FPS. Hitstop curto configurável, som e feedback de impacto. Combate não exige barra de vida universal: HUD adapta-se às propriedades definidas.

Escala: humano, super-humano, gigante, cósmico como presets, não classes. Ajuste câmera, streaming, distância de interação, LOD e física por escala. Para velocidades extremas, usar subpassos/sweeps e transição de representação; não simplesmente multiplicar velocidade até quebrar colisões. Para distâncias planetárias, representação abstrata ou zonas separadas antes de simular escala astronômica literal. Testar luta no chão, no ar, em cidade e entre entidades de escalas distintas.

## 15. Dano, estados, destruição e física
Modelo básico de integridade, energia, resistência e estados configuráveis; anatomia detalhada opcional, não obrigatória. Tipos de dano definidos pelo criador, resistências por tags e regras. Estados: atordoamento, imobilização, queimadura fictícia, congelamento, silêncio, transformação, vínculo e outros definidos em dados. Duração, intensidade, empilhamento, imunidade e remoção explícitos. Dano não implica morte automática.

Destruição modular: peças com integridade, conexões estruturais simplificadas, troca de mesh intacta por fragmentada, debris pooled, colisão simplificada, poeira e som. Destruição de terreno por chunks editáveis ou voxel localizado em fase posterior; não exigir CSG pesado em runtime. Objetos distantes registram estado abstrato. Limite de fragmentos ativos por região, descarte ou consolidação sem apagar consequências persistentes. Crateras e ruínas devem sobreviver ao save quando habilitadas. Modo laboratório permite reset total. Física de corpos com ragdoll opcional e transição segura de volta à animação.

## 16. Forja de mundos e construção
Criar universo com nome, regras, calendário, unidades, gravidade, estética e dimensões. Criar mapa por seed ou terreno manual; altura, pintura, suavização, erosão opcional, água, vegetação, biomas, clima e iluminação. Mapa pode começar pequeno e crescer por regiões. Terrain chunks com LOD, colisão próxima e streaming. Origem flutuante se escala exigir, testada com física e saves. Dimensões e planetas são mapas conectados, não obrigação de um único espaço contínuo.

Construção por cubos e módulos: selecionar peça, fantasma, encaixe em grade ou livre, rotação, escala, espelho, duplicação, preenchimento, linha, parede, piso, telhado, pincel de repetição, seleção múltipla, grupos e blueprints. Ferramentas de alinhar, distribuir, substituir material, pintar, recortar e desfazer. Colisão e navegação atualizadas por região, não reconstruir mapa inteiro. Modo criativo sem custo; modo com recursos opcional. Biblioteca de casas, cidades e estruturas reutilizáveis. Importar modelos externos e converter em prefab com colisores. Construções podem ser decorativas, físicas ou habitáveis.

## 17. População, IA e vida do mundo
NPCs e criaturas usam mesmas definições de entidade e poderes que o jogador. IA recebe ações disponíveis, não uma lista separada hardcoded. Camadas: percepção, memória, objetivos, seleção de ação, planejamento curto e execução. Utility AI ou máquina de estados inicialmente; comportamento complexo por composição. Considere distância, risco, custo, alianças, personalidade e objetivos. IA pode errar, recuar, proteger, perseguir, conversar ou negociar. Não dar conhecimento onisciente por padrão. Depuração mostra intenção e motivo de decisão.

Facções, relações, reputação, territórios, profissões e rotinas opcionais. Eventos sociais e históricos surgem de ações registradas. Criaturas com habitat, reprodução e mortalidade opcionais; spawns por regras de região e população, sem depender de gerar tudo perto do jogador. Não existe limite narrativo fixo de mobs, mas há orçamento físico real: entidades próximas completas, médias simplificadas, distantes agregadas. Populações enormes são registros ou grupos simulados, não milhões de CharacterBody3D ativos. Preservar identidade de heróis importantes ao mudar LOD. IA de diálogo local opcional, assíncrona, com timeout, memória limitada e fallback por regras; nunca bloquear gameplay esperando modelo.

## 18. História, cânone e direção
Banco de lore com personagens, lugares, eras, acontecimentos, artefatos, relações, conceitos e leis. Linha do tempo com datas fictícias e ligações causais. Marcar cânone, hipótese, universo alternativo e teste. Não alterar cânone automaticamente por batalha experimental. Fork de universo ou cenário com ancestralidade de snapshots. Registro automático de eventos relevantes, filtrável; criador pode editar anotações e aprovar eventos como cânone.

Modo Diretor inspirado em uma oficina de cenas, não em animação manual obrigatória: posicionar personagens, definir objetivos, gatilhos, falas, clima, música, câmera, entrada/saída, pausa e condições de encerramento. Timeline com tracks de câmera, entidade, diálogo, evento, VFX, áudio e propriedades. Ações podem ser controladas pela IA ou dirigidas. Gravar replay por eventos e snapshots, declarar quando física não é determinística; exportação de vídeo opcional via Movie Maker após validar compatibilidade. Não priorizar render cinematográfico sobre a jogabilidade. Gerar resumo textual de uma sessão sem inventar acontecimentos ausentes do log.

## 19. Interface, acessibilidade e experiência de criação
Visual consistente, escuro ou claro, sem poluição. Editor com viewport central, biblioteca esquerda, inspetor direito e timeline/console inferior quando relevante; painéis redimensionáveis e recolhíveis. Modo iniciante esconde complexidade sem perder dados. Tooltips com exemplos, unidades, valores padrão e consequências. Busca por comando, atalhos, favoritos, arrastar/soltar, multiseleção, presets, histórico e comparação antes/depois. Confirmação apenas para ações destrutivas; undo/redo transacional para edição. Autosave com indicador discreto. Mensagens de erro acionáveis, nunca apenas código técnico.

HUD de jogo separado do editor, adaptável ao personagem. Indicadores de poder ativo, alvo, estado e intensidade, minimapa opcional. Escala de UI, contraste, remapeamento, redução de flashes e tremores, legendas, volume independente, opção de segurar/alternar ações e navegação por teclado. Português brasileiro como padrão, strings externas para inglês futuro. Testar resolução 1280×720 e 1920×1080; não presumir monitor ultrawide.

## 20. Persistência, versões e recuperação
Salvar definições e mundo separadamente. Snapshot contém versão do schema, referências de conteúdo, seed, relógio, entidades persistentes, alterações de terreno, construções, estados, relações e eventos necessários. Escrita atômica via temporário e substituição, backup rotativo, checksum e recuperação após falha. Não sobrescrever último save válido em erro. Migrações versionadas com testes e backup; conteúdo desconhecido preservado quando possível. Autosave configurável e manual com nomes. Teste de carregar save antigo, arquivo truncado, dependência ausente, crash durante gravação e export/import entre instalações.

## 21. Performance e escalabilidade
Meta inicial proposta: arena a 30 FPS estáveis em 720p no hardware de referência, buscando 60 FPS conforme medição; não afirmar meta atingida sem benchmark. Medir frame time p50/p95/p99, CPU, GPU, RAM, VRAM compartilhada, draw calls, entidades ativas, física, nós de poder, streaming e tempo de save. Orçamento de frame 33,3 ms para 30 FPS; 16,7 ms para 60 FPS. Medir em build exportada além do editor.

LOD de render e simulação independentes; spatial hash/grid para consultas; MultiMesh para instâncias estáticas compatíveis; pooling de projéteis, VFX e debris; cache de grafos compilados; processamento por eventos; ticks de IA escalonados; streaming assíncrono com aplicação de cenas na thread apropriada; evitar alocação e busca global em loops quentes. Não colocar toda lógica em _process. Threads apenas para tarefas seguras e dados isolados. Evitar texturas gigantes, shaders com dezenas de amostras desnecessárias e luzes excessivas. Perfis baixo/médio/alto com fallback funcional. Stress tests graduais de 10, 50, 100, 500 entidades registradas, distinguindo ativas de agregadas. Aumentar até encontrar gargalo real, não declarar quantidade ilimitada.

## 22. IA como assistente de criação (opcional)
Uma caixa de texto pode traduzir descrição de personagem ou poder em rascunho de dados e grafo usando catálogo de nós existente. Mostrar interpretação, dependências, lacunas e diff; usuário aprova antes de aplicar. Validar schema e compilação. Se a ideia exige operação inexistente, sugerir aproximação ou extensão, nunca fingir que foi criada. IA não deve editar código do projeto automaticamente por comando de personagem. Assistente local opcional com limite de contexto e memória, execução fora da thread principal, cancelamento e fallback manual. Não enviar lore ou arquivos para serviços externos sem consentimento. Não depender de modelo grande para cada NPC ou frame.

## 23. Testes e critérios de qualidade
Testes unitários de propriedades, modificadores, seleção espacial, grafo, custos, eventos, dano, estados, save e migrações. Testes integrados de criação → compilação → combate → save → reload. Testes de interface de undo/redo, duplicação, edição de referências e importação inválida. Testes de regressão de colisão em alta velocidade, cancelamento de canalização, troca de personagem, morte/retorno, portais, transformação e descarregamento de chunk. Testes de estresse e soak de 30 minutos, verificar vazamento de nós, memória e entidades temporárias. Seeds reproduzíveis quando possível; não prometer determinismo físico entre plataformas.

Critério de aceitação principal: usuário cria um personagem novo, define um poder novo por composição de operações existentes, personaliza visual, testa em arena, salva, fecha, reabre e joga com ele sem alterar GDScript. Segundo critério: mesmo poder produz pelo menos três aplicações distintas em tempo real. Terceiro: NPC consegue usar as mesmas operações sob regras coerentes. Quarto: mundo e personagem exportados/importados mantêm dependências. Quinto: nenhuma interface anuncia função ainda não implementada sem sinalização clara.

## 24. Roteiro de implementação e gates
Fase 0: auditoria do ambiente, repositório, renderizador, controle de versão, arquitetura mínima, decisões registradas e benchmark vazio. Gate: projeto abre, exporta e roda; testes básicos executáveis.

Fase 1: fatia vertical de arena, dois humanoides simples, movimentação/câmera, propriedades, combate básico, grafo mínimo, energia manipulável, VFX e save. Gate: criar energia, condensar, revestir e projetar sem script exclusivo; testar e recarregar. Esta é a primeira entrega jogável, antes de mundo aberto.

Fase 2: editor visual de poderes completo o suficiente para os arquétipos iniciais, debugger, biblioteca, controles livres e IA de combate. **Fundações da Forja de Eventos (cap. 30.12).** Gate: pelo menos dez arquétipos com lacunas registradas, sem scripts por personagem; o cenário de validação do cap. 30.11 roda e persiste.

Fase 3: corpo modular, materiais, equipamentos, rig, animações e editor VFX/áudio. **Assistentes, modelos prontos, exemplos por operação e primeiros tutoriais (cap. 31.14). Itens: inventário, equipamentos, oficina de objetos e início da evolução (cap. 32, etapas B–D).** Gate: criar três personagens visualmente distintos, todos jogáveis com animações compartilhadas; exportar e importar.

Fase 4: mapa editável, construção, streaming, destruição localizada, clima e save de alterações. Gate: criar uma vila, lutar nela, salvar ruínas e reabrir sem perda de estado.

Fase 5: população, facções, IA escalonada, simulação distante e eventos históricos. **Oficina completa da Forja de Eventos (cap. 30.12), com editor visual sem JSON (cap. 31.3). Treinamento autônomo, objetivos de NPC e simulação distante (cap. 32, etapas E–F).** Gate: simular região com diferentes LODs e verificar consistência de entidades importantes; um acontecimento criado só no editor roda sem código.

Fase 6: lore, direção, timeline, replays, dimensões e universos alternativos. **Arcos e campanhas de acontecimentos, realidades alternativas (cap. 30.12).** Gate: criar cenário, assistir, assumir controle, registrar resultado e manter cânone separado.

Fase 7: operações avançadas, corpos não humanoides, extensão segura, assistente IA opcional e otimização contínua. Gate: cada extensão tem testes, documentação e fallback. Nenhuma fase precisa esperar acabamento perfeito para o usuário brincar; porém não iniciar cinco sistemas novos deixando a fatia atual quebrada.

## 25. Contrato de trabalho com Claude
Antes de cada etapa, leia PROJECT_STATE.md, ARCHITECTURE.md, DECISIONS.md e TESTS.md, ou crie-os se ausentes. Inspecione git status, branches, versão do Godot e dependências. Não apagar alterações do usuário. Não fazer reset destrutivo, merge indiscriminado ou alterar projeto externo. Trabalhe em commits pequenos, com diffs revisáveis. Se houver branches paralelas, identificar base e conflitos antes de integrar. Não dizer que uma feature existe porque há um botão ou arquivo com seu nome.

Para cada entrega, informe: objetivo, arquivos alterados, decisões, implementação real, como testar, testes executados com resultados, métricas quando disponíveis, bugs conhecidos e próximo passo. Atualize documentação e schema. Se não conseguir executar teste, marque não verificado. Se uma decisão é reversível e de baixo risco, escolha padrão e registre; se envolve perda de dados, dependência paga, mudança irreversível ou escopo externo, peça autorização. Não exija aprovação para cada pequeno detalhe. Não criar serviços de rede, telemetria, contas ou pagamentos por padrão.

## 26. Revisão crítica obrigatória antes de começar
Verifique dependências circulares, duplicação de sistemas, separação entre poder e habilidade, consistência entre IA e jogador, segurança de extensões, recuperação de saves, ergonomia do combate, viabilidade na GPU integrada, limites numéricos, escala de mundo, custo de destruição, licenças, acessibilidade e testes. Identifique contradições e proponha resolução explícita. Se um recurso não for tecnicamente viável na forma descrita, preserve a intenção criativa e proponha alternativa concreta. Não reduzir a Forja a um RPG convencional de slots de magia.

Prioridades em caso de conflito: (1) autonomia criativa do usuário; (2) estabilidade e preservação de conteúdo; (3) diversão imediata; (4) desempenho; (5) amplitude de sistemas; (6) acabamento visual. Segurança de dados e estabilidade são requisitos transversais. O objetivo não é construir tudo rapidamente, mas construir uma base que permita adicionar ideias durante anos sem reescrever o motor inteiro.

## 27. Primeira resposta e primeira execução
Responda inicialmente com diagnóstico do ambiente real, arquitetura proposta, riscos, escolhas técnicas justificadas, lista de arquivos e plano da primeira fatia vertical. Se estiver em Claude Code com acesso ao projeto e autorização para implementar, prossiga com Fase 0 e Fase 1 em incrementos testáveis, sem parar apenas no plano. Se estiver em chat sem acesso, explique o que precisa para iniciar. Não invente versão instalada ou estrutura de repositório. Comece com arena simples e energia manipulável; faça a experiência funcionar de ponta a ponta antes de expandir.

A prova de sucesso não é quantidade de scripts, linhas, menus ou poderes cadastrados. É eu conseguir abrir a FORJA, imaginar algo, construir aquilo, testar e me divertir sem voltar ao código toda vez.

---

# ADENDO v1.1 — acrescentado em 07/12/2026

> Nada dos capítulos 00–27 foi removido ou substituído. Este adendo acrescenta o capítulo 28 (geração procedural), o capítulo 29 (qualidade visual sem amarras), integra os dois ao roteiro do capítulo 24 e acrescenta critérios jogáveis por fase.

## 28. Motor de geração procedural de conteúdo

A FORJA não depende só da criação manual para divertir. Deve ser possível abrir o programa, apertar **Jogar** e encontrar uma experiência inédita sem ter criado nada. O gerador é offline, funciona por regras, composição procedural e simulação. IA local pode complementar nomes, diálogos e narrativas, mas nunca é obrigatória.

**Princípio central:** o gerador não tem um "motor paralelo". Ele produz as **mesmas definições** que as Forjas produzem (universo, entidade, poder, grafo, cenário, encontro). Um poder gerado usa os mesmos verbos, propriedades e operações da Forja de Poderes. Por isso todo conteúdo gerado pode ser editado na Forja, salvo na biblioteca e reutilizado em outros universos.

### 28.1 Escopo do que é gerado
- Mundos, terrenos, biomas, cidades, vilas, construções, ruínas e masmorras.
- Heróis, vilões, criaturas, chefes, civilizações e facções.
- Aparências, personalidades, histórias, objetivos, relações e rivalidades.
- Poderes compostos apenas por verbos e operações existentes; operação inexistente é registrada como lacuna, nunca inventada.
- Equipamentos, artefatos e recompensas.
- Missões, conflitos, campanhas, acontecimentos e aventuras emergentes.
- Arenas e fases independentes.
- Escalas de poder (humano, super-humano, lendário, cósmico) e dificuldade (tranquila, justa, difícil, épica) separadas: escala define o "tamanho" dos números, dificuldade define o orçamento relativo ao jogador.
- Leis alternativas da realidade **somente quando o jogador autoriza**.

### 28.2 Menu Jogar separado do menu Criar
Modos: **Batalha épica**, **Sobrevivência**, **Laboratório**, **Mundo aberto**, **Campanha procedural** e **Universo aleatório**. Modo ainda não implementado aparece desabilitado com a fase em que entra. Fonte dos personagens: **minhas criações**, **gerado** ou **mistura**.

### 28.3 Coerência
- **Geográfica:** bioma decide paleta, obstáculos, decoração e luz; cidades e masmorras respeitam relevo e acesso.
- **Narrativa:** premissa, origem, motivo e rival ligam personagens entre si e ao lugar; nada é narrado sem estar nos dados ou no registro de eventos.
- **Física:** números sempre finitos; leis alternativas são sobreposições explícitas do RuleSet.
- **Funcional:** cada inimigo exigido pelo objetivo pode ser derrotado; artefatos de retorno existem e podem ser destruídos; recompensas existem no mundo.

### 28.4 Validação antes de entregar ao jogador
Terreno e arena (alcance a pé por preenchimento em grade, área livre, pontos de entrada fora de obstáculos), navegação, poderes (compilação real de todos os verbos), dependências (biblioteca), condições de conclusão (vitória alcançável) e, opcionalmente, **simulação IA × IA** curta para confirmar engajamento. Se falhar, tenta outra sub-seed e registra o motivo.

### 28.5 Seeds, regiões, bibliotecas e orçamento
- Seeds reproduzíveis (número ou frase). RNG hierárquico: cada parte (arena, inimigo 3, onda 7, região 12×4) tem sub-seed própria, então gerar uma parte não altera as outras (base da geração regional do mundo aberto).
- Bibliotecas reutilizáveis de regras em JSON (`res://content/procgen` + `user://forja/procgen`): temas, culturas de nomes, biomas, títulos, histórias, leis alternativas. O criador amplia sem código.
- Orçamentos de desempenho: colisores e decoração por arena, inimigos ativos simultâneos, massas ativas, ondas sob demanda, LOD de simulação nas fases de mundo.

### 28.6 Integração com o roteiro (cap. 24)
| Fase | Geração procedural que entra | Critério jogável da fase |
|---|---|---|
| 1 | Confrontos: arenas, oponentes, poderes gerados, Batalha épica e Sobrevivência | Apertar Jogar → seed → encontro validado → lutar → vitória/derrota → salvar oponente gerado na biblioteca e editá-lo na Forja |
| 2 | Confrontos ricos: estruturas (emboscada, torneio, chefe em fases), arquétipos gerados para os 10 casos do cap. 11, aliados com papéis | 10 seeds seguidas sem encontro inválido; cada arquétipo gerado usa ≥3 aplicações; IA usa os mesmos verbos |
| 3 | Personagens completos: corpo modular, equipamentos, artefatos, recompensas, ficha e lenda curta | Gerar 20 personagens visualmente distintos; equipar recompensa e ver o efeito em propriedades |
| 4 | Mundos e cidades: terreno por regiões, biomas, vilas, ruínas, masmorras, construção | Gerar mundo, andar de uma vila até uma masmorra por caminho válido, salvar ruínas e recarregar |
| 5 | Acontecimentos: facções, rivalidades, eventos emergentes e simulação distante (oficina completa: cap. 30) | 30 min de simulação geram eventos coerentes com o registro, sem entidades órfãs |
| 6 | Campanhas procedurais, universos aleatórios, leis próprias e cânone separado | Campanha de 3 capítulos com objetivo, conflito e conclusão; nada vira cânone sem aprovação |

### 28.7 Dependências revisadas
Gerador depende de: biblioteca e esquemas (cap. 4), propriedades (cap. 6), compilador de poderes (cap. 7–9), IA usando ações disponíveis (cap. 17) e registro de eventos (cap. 18). Nenhum sistema depende do gerador: tudo continua jogável só com criações manuais.

## 29. Qualidade visual sem amarras

Os gráficos, personagens, animações e efeitos das primeiras fases são **provisórios**. A arquitetura garante que eles possam ser trocados por algo muito melhor depois — low poly estilizado, anatomia heroica, iluminação trabalhada, animações fluidas e efeitos sobrenaturais espetaculares — **sem reescrever simulação, poderes ou dados**:

- A simulação não conhece malhas, materiais, partículas ou animações. A apresentação só lê o estado.
- Aparência de personagem passa por um registro de construtores (`VisualRegistry`): hoje corpo procedural por peças; depois corpo GLB com esqueleto humanoide compartilhado, AnimationTree, blend spaces, IK e retargeting, escolhido por dado (`corpo.modelo_tipo`).
- Juntas já usam os nomes do futuro esqueleto e expõem sockets (`get_socket`) para auras, armas e efeitos.
- Efeitos são escolhidos pela chave `visual` da forma e pelos eventos de efeito (`impacto`, `explosao`, `revestir`…), que o editor de VFX da Fase 3 vai mapear para receitas em camadas.
- Perfis de qualidade e renderizador são configuração, não código de jogo.

Prioridade imediata: funcionalidade e profundidade dos sistemas.

# ADENDO v1.2 — acrescentado em 07/12/2026

Nada dos capítulos 00–29 foi removido ou substituído. Este adendo acrescenta um pilar.

## 30. Forja de Eventos — motor de acontecimentos narrativos, interativos e emergentes

Não é um sistema de spawn de inimigos nem de missões convencionais. Um **acontecimento** é conteúdo (tipo `evento` na biblioteca, cap. 4) que descreve *o que pode acontecer*; o **diretor de eventos** só interpreta esses dados usando os motores que já existem — poderes, combate, IA, física, mundos, narrativa, efeitos e persistência. Nenhum acontecimento precisa de script próprio.

### 30.1 Editor de eventos (o que um evento contém)
Nome, descrição, **escala** (individual, local, urbana, regional, continental, planetária, interplanetária, dimensional, universal) e **duração** (ou sem limite). **Participantes** por papel — obrigatórios e opcionais, da biblioteca, gerados ou selecionados entre quem já está em cena — com equipe, quantidade, posição (ponto, anel, perto de alguém, vindo do céu) e comportamento inicial. **Local** (lugar nomeado, bioma, centro). **Condições de início e término**. **Objetivos** individuais e coletivos (por papel). **Etapas** com ações de entrada e **saídas condicionais** (ramificações), etapas **paralelas** (acontecimentos simultâneos). **Desfechos** predeterminados (o tempo acaba → desfecho fixo) ou **emergentes** (o primeiro cuja condição se cumpre). Vocabulário de condições comum a tudo: tempo, tempo de etapa, papel derrotado, fração ativa de um papel, propriedade (ex.: integridade abaixo de 50%), chegada a um ponto, entidade derrotada, variável política/social/sobrenatural, evento concluído com tal desfecho, objetivo cumprido, e/ou/não.

### 30.2 Gatilhos
Manual (botão, tecla, API); data do universo; tempo de sessão; chegada de um personagem; morte de uma entidade (por id ou etiqueta); destruição de estrutura; mudança de propriedade; condição política, social ou sobrenatural (variáveis do universo); consequência de outro evento (encadeamento e agendamento). Chance por verificação e "uma vez" ou recorrente.

### 30.3 Apresentação audiovisual
Entradas cinematográficas, clima (céu escuro, tempestade, cinzas, limpo), fenômenos (rasgo no céu, portais, explosões, auras, fenômenos celestes), diálogos e discursos, música adaptativa por tema, câmera personalizada (olhar para um ponto por alguns segundos) e **transição natural para a jogabilidade** — o controle nunca é tirado do jogador por mais tempo que o necessário. A simulação nunca depende da apresentação (cap. 29): tudo sai por um canal de narrativa que a camada visual escuta.

### 30.4 Reação dinâmica do universo
Civis fogem, procuram abrigo (abrigos vêm do cenário) ou pedem ajuda a quem os protege. Heróis **decidem** se enfrentam a ameaça ou protegem civis, pela personalidade. Vilões **exploram** a situação (preferem alvos enfraquecidos). Facções se mobilizam (reforços como participantes que surgem numa etapa). Todos agem por personalidade, relações registradas (rivalidades puxam a atenção), objetivos e capacidades — a IA usa os mesmos verbos do jogador (cap. 17). Conflitos se espalham porque ninguém é roteirizado: quem é ferido revida, quem é fraco vira alvo.

### 30.5 Liberdade do jogador
Controlar qualquer participante, apenas assistir, trocar de personagem durante o evento, intervir como criador (disparar acontecimento, alterar circunstâncias), pausar, acelerar, reiniciar e explorar **realidades alternativas** (recomeçar o mesmo acontecimento, outra seed, outro ramo).

### 30.6 Consequências permanentes
Destruição e reconstrução de lugares (com taxa por dia), mortes, desaparecimentos e transformações permanentes de personagens únicos, mudanças políticas e territoriais (variáveis), alianças e rivalidades entre personagens, mudanças nas leis da realidade de um lugar, **cronologia automática**, **memória dos sobreviventes** (o que viveram, de que lado, o que sentiram) e **eventos seguintes** agendados. Figurantes (civis genéricos) não viram mortes individuais. Tudo é gravado no estado do universo com escrita atômica e backups (cap. 20).

### 30.7 Geração automática
"Quero ser surpreendido enquanto jogo": o gerador monta acontecimentos completos — tipo (chegada, invasão…), lugar habitado, ameaça, defensores (da biblioteca ou gerados), oportunista, etapas, objetivos, desfechos e consequências — com textos da biblioteca de regras. Seeds reproduzíveis; o diretor pode disparar surpresas durante o jogo, sob orçamento e só com permissão do jogador. Tudo gerado é conteúdo comum: valida, joga, salva e edita.

### 30.8 Escalabilidade e níveis de simulação
Do conflito individual ao universal. **Detalhado**: o acontecimento roda no mundo, corpo a corpo. **Resumido**: resolve por força estimada de cada lado + sorte reprodutível — para o que acontece longe da cena ou em escala grande demais (acima de planetária, por padrão). Entre os dois, níveis intermediários (regional por amostragem, cap. 21) entram com a simulação distante da Fase 5.

### 30.9 Biblioteca de eventos
Salvar, duplicar, editar, combinar (um evento dispara outro; etapas reaproveitadas), compartilhar localmente (pacotes, cap. 4) e reutilizar. Eventos usam os mesmos ids, revisões, dependências e lixeira de todo conteúdo.

### 30.10 Integração com os outros motores
Poderes (participantes usam seus poderes; transformações de evento usam a mesma operação dos poderes), combate (dano de área pelo resolvedor central), IA (comportamentos civil/protetor/oportunista, relações), física (quedas do céu, empurrões), mundos (lugares, abrigos, destruição), narrativa (cronologia, memórias, cânone separado na Fase 6), efeitos (canal de narrativa) e persistência (estado do universo).

### 30.11 Cenário de validação
Uma entidade extremamente poderosa chega a um planeta habitado. Os personagens reagem de forma autônoma (civis fogem/abrigam/pedem ajuda, heróis decidem como intervir, um vilão se aproveita). O jogador pode participar ou assistir e trocar de personagem. O resultado produz consequências persistentes (cronologia, memórias, destruição, rivalidades, próximo acontecimento agendado). Este cenário é teste automatizado desde a fundação.

### 30.12 Integração formal ao roteiro (cap. 24 e 28.6)
| Fase | Forja de Eventos | Critério jogável |
|---|---|---|
| 1–2 (fundação) | Tipo `evento` em dados; diretor com gatilhos, etapas, ramos, paralelas, objetivos, desfechos; canal de narrativa; reações (civil, protetor, oportunista, revide, rivalidade); estado persistente do universo; nível resumido; gerador (chegada, invasão); fases do chefe como evento; cenário de validação | O cenário da entidade poderosa roda do início ao fim, sozinho ou com o jogador, e deixa cronologia, memórias e destruição gravadas |
| 3 | Personagens completos em eventos: equipamentos e recompensas como consequência; falas por personalidade | Um evento entrega uma recompensa que aparece na ficha |
| 4 | Eventos em mundos e cidades reais: destruição localizada visível, reconstrução no mapa, abrigos de verdade | Um evento destrói parte de uma vila; reabrir o save mostra ruínas e reconstrução |
| 5 | **Oficina completa**: editor visual de eventos (linha do tempo, etapas como nós, condições por formulário, teste com trace), facções que se mobilizam, simulação distante com níveis intermediários, gatilhos por data e calendário, surpresas sob orçamento | 30 min de simulação geram acontecimentos coerentes com o registro, sem entidades órfãs; um evento criado só no editor roda sem tocar em código |
| 6 | **Oficina completa (narrativa)**: combinação de eventos em arcos e campanhas, realidades alternativas com ramos lado a lado, cânone separado, replays, câmera e música por etapa, escalas planetária a universal | Criar um arco de 3 eventos encadeados, assistir, assumir controle, registrar resultado e manter o cânone separado |

### 30.13 Dependências
Depende de: biblioteca (cap. 4), propriedades (cap. 6), poderes e operações (cap. 7–9), combate (cap. 15), IA (cap. 17), registro de eventos (cap. 18) e persistência (cap. 20). A Forja de Eventos não é pré-requisito de nenhum sistema: tudo continua jogável sem eventos.

# ADENDO v1.3 — acrescentado em 07/12/2026

Nada dos capítulos 00–30 foi removido ou substituído. Este adendo acrescenta a camada de usabilidade.

## 31. Camada de usabilidade e aprendizagem — aprender a FORJA dentro da FORJA

A profundidade continua toda lá. O que muda é **como se chega nela**. Objetivo: o criador aprende a usar a FORJA dentro da própria FORJA, sem depender de documentação externa nem de ajuda de fora.

### 31.1 Princípio: um modelo de dados, várias lentes
O modo simples, o avançado e o especialista editam **o mesmo JSON**, pelos mesmos modelos (`GraphModel`, `EventModel`, `UniverseModel`, modelos de personagem e poder). Não existe motor paralelo nem formato "simplificado". Uma criação feita no modo simples abre no avançado exatamente igual e pode ser aprofundada sem perder nada; uma criação avançada aberta no simples mostra o que for representável e marca o resto como "configurado no modo avançado" (nunca apaga).

### 31.2 Modos de edição
- **Simples**: perguntas e escolhas com nomes do dia a dia ("o que acontece quando acerta?"), poucos campos, valores sugeridos, pré-visualização sempre visível. Gera os dados completos por trás.
- **Avançado**: os editores de hoje (grafo, formulários de eventos, regras do universo) com todos os campos.
- **Especialista**: avançado + dados crus (JSON), IR compilada, trace detalhado, custos de execução, permissões e versões.
A escolha vale por tela e fica salva; trocar de modo nunca altera a criação.

### 31.3 Editor visual de eventos (sem JSON)
Linha do tempo de etapas como blocos ligados por saídas; cada ação, condição e consequência tem **formulário próprio por tipo** (escolher papel em lista, etapa em lista, estado em lista…), com validação em tempo real. O JSON fica disponível só no modo especialista. Substitui as caixas de JSON da fundação (PROBLEMAS P-045).

### 31.4 Assistentes passo a passo
"Criar herói", "Criar poder", "Criar vilão com fases", "Criar acontecimento", "Criar estado novo", "Mudar uma lei da realidade". Cada passo explica o porquê, mostra a pré-visualização e termina numa criação comum da biblioteca, aberta no editor certo para continuar.

### 31.5 Tutoriais interativos e práticos
Missões guiadas dentro do Laboratório e dos editores ("condense, molde em lança e lance no boneco"; "ligue o nó Ao acertar a Aplicar estado"; "faça o Devorador chegar à sua cidade"). O tutorial observa o que você faz (eventos da simulação e dos editores) e avança quando o objetivo é cumprido; pode ser pulado, repetido e retomado.

### 31.6 Explicações ao passar o mouse
Toda propriedade, parâmetro, nó, porta, condição, ação, consequência, estado e regra tem dica curta + "saiba mais". As dicas vêm **dos próprios dados** (catálogo de nós, vocabulário do diretor de eventos, rótulos do universo), então conteúdo novo já nasce explicado.

### 31.7 Exemplos para cada operação
Cada tipo de nó, ação e condição traz pelo menos um exemplo pronto (mini-grafo ou trecho de evento) que pode ser inserido com um clique e testado na bancada.

### 31.8 Biblioteca de modelos prontos e editáveis
Modelos de poderes por arquétipo, personagens, estados, acontecimentos (chegada, invasão, duelo de rivais, resgate, fenômeno), estruturas de chefe e regras de universo. Usar um modelo cria uma cópia sua; modelos são conteúdo comum (podem ser exportados em pacote).

### 31.9 Busca de operações por nome e finalidade
"quero empurrar", "fazer voltar no tempo", "aplicar fogo" → encontra nós, verbos, ações e modelos por nome, sinônimos e finalidade declarada nos dados.

### 31.10 Mensagens de erro compreensíveis
Toda validação diz **o que está errado, onde e como corrigir**, com botão de correção quando possível ("A etapa 'final' não existe — criar etapa 'final'?" / "Esta entrada precisa de uma massa — ligar 'Massa na mão'?"). Linguagem simples no modo simples, detalhes técnicos no especialista.

### 31.11 Central de ajuda integrada e contextual
F1 em qualquer tela abre a ajuda daquela tela e do elemento selecionado: o que é, exemplos, erros comuns, atalhos, links para tutoriais e modelos. Tudo offline, escrito em dados (não há páginas externas).

### 31.12 Pré-visualização e testes imediatos
Toda criação tem "testar agora" sem salvar (já existe na Forja de Poderes, no editor de grafo e na Forja de Eventos) e pré-visualização ao vivo no modo simples.

### 31.13 Critérios de aceitação
- Uma pessoa que nunca usou a FORJA cria, testa e salva um poder novo e um acontecimento usando só assistentes e tutoriais.
- Teste automático: todo nó, ação, condição e propriedade padrão tem dica e exemplo; toda mensagem de validação tem "como corrigir".
- Teste automático de ida e volta: o que o modo simples cria abre no avançado com dados idênticos; o modo simples não apaga campos avançados.
- Nenhum motor novo: assistentes e modo simples só chamam os modelos existentes.

### 31.14 Integração ao roteiro (cap. 24)
| Quando | O que entra |
|---|---|
| Próxima entrega (fundação, entre as Fases 2 e 3) | Dicas ao passar o mouse vindas dos dados; mensagens de erro com "como corrigir" e correção em um clique; busca de operações; F1 contextual; seletor de modo simples/avançado/especialista; formulários por tipo de ação/condição (fim do JSON no modo avançado) |
| Fase 3 | Assistentes passo a passo (herói, poder, estado, acontecimento); biblioteca de modelos; exemplos por operação; primeiros tutoriais interativos no Laboratório; pré-visualização ao vivo no modo simples |
| Fase 4 | Tutoriais e assistentes de mundos e construção |
| Fases 5–6 | Editor visual de eventos completo (linha do tempo, blocos, ramos) como parte da oficina de eventos; tutoriais de acontecimentos, campanhas e cânone |
| Fase 7 | Assistente de IA opcional (cap. 22) como mais uma lente sobre os mesmos modelos |

### 31.15 Dependências
Depende dos modelos de edição puros (já existentes para grafo, eventos e universo) e dos vocabulários declarados nos dados (catálogo de nós, `EventDirector.ACTIONS/CONDITIONS`). Personagem e poder precisam ganhar modelos puros equivalentes antes dos assistentes da Fase 3.

# ADENDO v1.4 — acrescentado em 07/12/2026

Nada dos capítulos 00–31 foi removido ou substituído. O texto integral da especificação do criador está em `docs/especificacoes/itens_inventario_evolucao.md` (partes I–VIII, seções 00–49) e **faz parte deste documento**. Abaixo, como ela se encaixa na FORJA.

## 32. Itens, inventário, evolução e progressão autônoma

### 32.1 Princípios (resumo da seção 00 e 15)
Nada de RPG convencional obrigatório: níveis, classes, raridades, experiência e limites são **regras opcionais do universo**. Itens e evolução usam os motores que já existem — propriedades, poderes, grafos, combate, eventos, IA, mundos, persistência. Nenhum motor, relógio, sistema de propriedades ou de eventos duplicado. A interface não é prova de implementação: cada etapa termina com testes de comportamento.

### 32.2 Reaproveitamento (resultado da auditoria — `docs/AUDITORIA_ITENS_EVOLUCAO.md`)
| Pedido | O que já existe e será usado |
|---|---|
| Propriedades de objetos, personalizadas, modificadores sem duplicar | `PropertySet` (tipos, limites, unidade/rótulo, modificadores com fonte e empilhamento, vínculos, regen, "sem teto" finito) |
| Objeto existindo fisicamente, arremessável, destrutível | Entidades com `preset_propriedades: objeto` (rocha, caixote, armadura do Vilg), telecinese, arremesso com dano por massa × velocidade |
| Poderes em objetos, gatilhos | `PowerInstance`/`PowerVM` (eventos pressionar, acertar, receber_dano, derrotado, intervalo), catálogo de nós extensível |
| Transformações com preservação | `transform_entity` (preserva frações de recursos, modificadores e poderes; formas em dados) |
| Cópia, transferência, supressão de poderes | `copy_power` (sem recursão, `copiavel`), estados que impedem "poder" |
| Combate com objetos | `CombatResolver` único (dano, cura, empurrão, penetração) |
| Gatilhos de mundo e histórico | `EventDirector` (gatilhos, condições E/OU/NÃO, ações), `UniverseState` (cronologia, memórias, mortes, transformações permanentes, relações, variáveis, agendados) |
| NPC igual ao jogador | `ControlIntent` + `CombatAI` (dicas de papel nos grafos, comportamentos, relações) |
| Níveis de simulação | `EventDirector` detalhado/resumido (a base da simulação distante) |
| Biblioteca × instância | `ContentRegistry` (definições) × `UniverseState` (o que aconteceu) — será estendido para instâncias vivas |

### 32.3 Novas peças (sem duplicar motores)
- **Tipo `item`** na biblioteca (definição) + **`ItemInstance`** (existência individual: id único, estado único, propriedades e reservas próprias, dono, história).
- **`ItemSystem`** por mundo: o único lugar que muda onde um item está, com transições **transacionais** e invariantes (um item em um lugar só; recipiente não entra em si; sem ciclos de posse). No mundo, o item usa um corpo físico comum (entidade objeto) que **compartilha o mesmo `PropertySet`** da instância — dano no chão é dano no item.
- Inventários como **regras configuráveis** (espaços, peso, volume, dimensional, ilimitado, nenhum), equipamentos por **sockets da anatomia** (não só humanoides).
- **Evolução** como regras em dados sobre propriedades e maestria (gatilho → condição → resultado, curvas, limites, intervalo mínimo, retornos decrescentes, registro histórico), aplicadas por modificadores permanentes rastreáveis — nunca por código do personagem.
- **Instâncias vivas do universo** (personagens e itens com estado atual) separadas das definições, com opções explícitas para propagar edições.

### 32.4 Roteiro (seção 48 integrada ao cap. 24)
| Etapa | Conteúdo | Quando |
|---|---|---|
| A | Objetos físicos, propriedades, pegar, soltar, arremessar, consumir, persistência | Logo após a fundação de usabilidade (entre Fases 2 e 3) |
| B | Inventário configurável, recipientes, equipamentos por sockets, combate com objetos (armas, escudos, desarme, quebra) | Fase 3 (junto com corpo modular e equipamentos) |
| C | Oficina visual de objetos (viewport, primitivas, materiais, pontos funcionais, GLB), poderes vinculados e artefatos, gatilhos de item | Fase 3 |
| D | Regras de evolução, curvas com gráfico e simulação, maestria, treinamento manual, oficina de evolução (simples/avançado/especialista) | Fases 3–4 |
| E | Treinamento autônomo, objetivos individuais, mestre e aprendiz, inventário e equipamentos de NPCs | Fase 5 |
| F | Simulação distante em três níveis, passagem do tempo, evolução histórica, descoberta de técnicas, histórico individual comparável, universo principal persistente | Fases 5–6 |
| G | Tutoriais da seção 37, otimização com 10/50/100/500 entidades, regressão e polimento | Contínuo; consolidação na Fase 7 |

Casos de validação A–G (seções 38–44) viram testes automáticos na etapa em que se tornam possíveis; o critério final (seção 49) é o gate de conclusão da Etapa F.
