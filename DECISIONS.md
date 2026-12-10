# FORJA — Registro de decisões

Formato: decisão • motivo • reversível? (custo de reverter)

1. **Godot 4.7.2 estável, GDScript tipado.** Mesma versão que o criador já usa nos outros projetos. Reversível dentro do 4.x.
2. **Renderizador padrão: Mobile** (Vulkan, passe único, glow). Melhor relação custo/visual provável na Radeon 680M; Forward+ e Compatibility disponíveis por linha de comando. *Não medido no hardware real* — rodar `tools/benchmark.sh` e trocar se necessário (uma linha em `project.godot`).
3. **Sem recursos exclusivos do Forward+** na base (SDFGI, névoa volumétrica, SSR). Mantém os três renderizadores funcionando.
4. **Resolução base 1366×768** (tela real do criador), `canvas_items/expand`; 1280×720 e 1920×1080 seguem suportados.
5. **JSON é a fonte de verdade do conteúdo do usuário**; `.tres` só para recursos internos. Nunca carregar `.tres/.res` importado (pode conter script).
6. **IDs:** UUID v4 para conteúdo do usuário; `base:` legível para conteúdo base (estável entre versões).
7. **Envelope com SHA-256 do texto exato**, escrita em `.tmp` → verificação → backup por cópia → `rename`. O principal nunca fica ausente no Linux.
8. **Hash de pacote canônico** (passa por um ciclo JSON) para não acusar diferença entre `1` e `1.0`.
9. **"Sem teto" ≠ infinito:** limite de segurança 1e15 e exibição em magnitude. Impulso físico tem teto próprio (regra física, não narrativa).
10. **Um único relógio de simulação**; hitstop e câmera lenta do menu radial são escalas dele.
11. **Projéteis não são corpos físicos**: massas com varredura analítica (CCD) no tick da simulação — determinístico na mesma máquina e sem atravessar alvos. Física de corpos rígidos fica para destroços (cosméticos).
12. **Personagens usam CharacterBody3D só para colisão com o cenário**; posição/estado vivem em `EntityState`. Headless integra num plano (testes).
13. **Verbos da Energia Vermelha são grafos JSON**, não código: condensar, projetar, revestir, moldar, sustentar, redirecionar, dissipar, detonar.
14. **Controle em camadas:** botão direito = verbo ativo (pressionar/segurar/soltar); esquerdo = golpe ou verbo primário com massa na mão; Q = roda de verbos (câmera lenta opcional); 1–5 = aplicações; roda = intensidade.
15. **IA por utilidade lendo `ia.papel` dos grafos** (carregar, ataque_distancia, fortalecer, defesa_area, explosao…), emitindo o mesmo `ControlIntent`. Adiantada da Fase 2 para a Fase 1 porque sem oponente a arena não diverte.
16. **Partículas CPU** (`CPUParticles3D`) na Fase 1: idênticas nos três renderizadores, contagens baixas. GPU quando o editor de VFX exigir.
17. **Teto de 6 luzes dinâmicas de efeito** (respeita o limite por malha do Mobile); o resto brilha por emissão/HDR.
18. **Geração procedural produz as mesmas definições das Forjas** (sem motor paralelo). Seeds hierárquicas; regras em JSON ampliável.
19. **Fonte "minhas criações" inclui os exemplos base** enquanto a biblioteca do usuário está vazia — assim o modo funciona desde o primeiro minuto.
20. **Objetivos com inimigos imortais** contam "derrubados ao mesmo tempo"; retorno condicionado a artefato exige artefato destrutível (validado).
21. **Derrota do jogador** só quando não há volta (fora de combate permanente ou retorno sem condição por >10 s). Herói imortal não perde — a dificuldade vira tempo.
22. **Conteúdo base é somente leitura**; editar e salvar cria cópia sua com `copiado_de`.
23. **"Testar agora" da Forja de Poderes usa cópia descartável** (o poder vai embutido no herói de teste, nada é salvo).
24. **Visuais provisórios atrás de `VisualRegistry`** (cap. 29): troca futura por GLB+esqueleto, receitas de VFX e shaders sem mexer na simulação.
25. **Lua/scripts de usuário adiados** (Fase 7, após auditoria). Primeiro uma linguagem de expressões própria compilada para a mesma IR.
26. **Arquétipos só em dados** (Fase 2): cada operação nova entra no catálogo com implementação real na VM e teste de efeito; os dez arquétipos são JSON. Lacunas ficam registradas, não escondidas.
27. **IA lê dicas dos grafos** (`ia.papel/alcance/alvo/quando/segurar/peso`, sobrescritas pelo verbo). Personagem novo feito na Forja é jogável pela IA sem código.
28. **Transformação preserva frações apenas de recursos** (`max_de`), não de atributos com teto; modificadores ativos sobrevivem.
29. **Cópia de poder sem recursão**: verbos com `op.copiar_poder` são removidos da cópia, cópias não são copiáveis, `copiavel: false` respeitado.
30. **Voltar no tempo com escopo restrito** ao próprio corpo e histórico limitado (`historico_s`), para não exigir replay do mundo.
31. **Equipes com relações** (hostil/aliado/neutro) definidas por eventos; filtros "inimigos/aliados" usam relações, não igualdade de equipe.
32. **Eventos são conteúdo** (`tipo: evento`), interpretados por um diretor; apresentação só por `bus.narrative`. Mesmos motores do jogo (sem regras paralelas).
33. **Figurantes não viram mortes individuais**; personagens únicos mortos não voltam na mesma cronologia (estado do universo, escrita atômica).
34. **Dois níveis de simulação de eventos agora** (detalhado e resumido); intermediários com a simulação distante da Fase 5.
35. **Fases do chefe são um evento** embutido no encontro (mesmo motor), não lógica especial no gerador.
36. **Oficina completa de eventos nas Fases 5–6**; agora só a fundação jogável e testada (cap. 30.12).
37. **Editor de grafo = modelo puro + tela fina.** `GraphModel` edita o JSON e é testado sem interface; a tela GraphEdit só desenha e repassa ações. Posições ficam em `editor.pos` (o compilador ignora).
38. **Bancada usa o jogo de verdade**: poder descartável com o grafo embutido, num SimWorld de teste; nada é salvo.
39. **Registro único de problemas** (`PROBLEMAS.md`): todo erro, limite e risco encontrado é anotado com número fixo, mesmo pequeno; resolvidos ficam com data e solução.
40. **Teclas configuráveis por ação física** (`physical_keycode`), mouse fixo por enquanto.
41. **Formulário de eventos com JSON validado onde ainda não há campos** (ações, saídas, condições, consequências). A validação usa o vocabulário declarado no próprio diretor (`ACTIONS`, `CONDITIONS`, `TRIGGERS`…), conferido por teste.
42. **Universo ativo** é uma escolha do jogador (`settings.universo_ativo`); conteúdo base continua somente leitura.
43. **Dano de estados pode ignorar parte da resistência** (`penetracao`), em vez de mudar a fórmula geral.
44. **Atualização só por botão**, a partir do repositório público do projeto (pedido do usuário). Confere que o pacote é a FORJA, escreve só dentro da pasta do projeto, guarda cópia de segurança e permite desfazer. `versao.json` acompanha `Forja.VERSION` (teste).
45. **Usabilidade = lentes sobre os mesmos modelos** (cap. 31): modo simples, assistentes e tutoriais só chamam os modelos existentes e geram o mesmo JSON; dicas, exemplos e ajuda vêm dos dados; nada de motor paralelo.
46. **Ajuda em dados** (`content/ajuda/ajuda.json` + catálogo + universo): explicações, exemplos, sinônimos de finalidade, dicas de correção e tópicos por tela. Testes garantem cobertura e que os exemplos são válidos.
47. **Item = definição + exemplar**; o corpo físico no mundo é uma entidade objeto comum que compartilha o `PropertySet` do exemplar (sem cópia, sem física paralela). O `ItemSystem` é o único que muda onde um item está, sempre validando tudo antes de mudar.
48. **Consumo usa as ações dos acontecimentos** (papel "portador"), não um sistema de efeitos próprio; poderes de itens (Etapa C) usarão o motor de poderes.
49. **Carga pela força** quando não houver propriedade `carga_max`: superforça carrega muito sem regra especial.
50. **Equipar = modificadores com fonte `item:<uid>`** no PropertySet do portador (remove tudo da fonte antes de aplicar): não há "slots" com estado próprio que possam divergir. Regiões vêm de `anatomia.regioes` da definição (qualquer corpo) ou do padrão humanoide.
51. **Arma e escudo entram no CombatResolver existente** (dano/alcance/tipo da arma no golpe, absorção do escudo no `damage`), sem sistema de combate paralelo. Desgaste usa a integridade do próprio exemplar.
52. **Regras de bolsa são dados** (`inventario` da entidade > `inventario_padrao` do universo > 10 espaços); mãos primeiro, bolsa depois.
53. **Condição de proximidade conta itens onde quer que estejam** (`ItemSystem.tag_near` + `world_position`): no chão, carregado, equipado, dentro de recipiente. Itens iniciais (`itens_iniciais`) nascem só na criação, nunca ao carregar um instante.
54. **Tela de inventário pausa o mundo** e só chama o ItemSystem (mesma regra da IA); recusa aparece como texto e nada muda.
55. **Poder de item é do exemplar**: um PowerInstance por item, guardado no ItemSystem, entra e sai da lista de poderes do portador conforme o estado (mão/equipado/carregado). A reserva pode morar no item (`PowerInstance.reserve_owner`), o resto do motor de poderes não muda.
56. **Gatilhos de item = ações dos acontecimentos** (mesmo `EventDirector.act/eval`), com papéis portador/alvo/dono/corpo e o item no contexto. Novas ações e condições entraram no vocabulário do diretor e valem também para eventos.
57. **Corpo por peças** (`corpo.forma = "pecas"`) é dado, desenhado pelo `PieceBuilder` no jogo e na oficina; formas antigas desenhadas em código continuam funcionando e viram uma peça editável ao abrir na oficina.
58. **Oficina = ObjectModel puro + tela fina**, como o editor de grafo. Exemplos da biblioteca abrem como cópia nova (o exemplo nunca muda).
59. **Formulários de ação/condição por esquema** (`ActionForms`): cada tipo tem campos; tipos sem formulário caem em dados crus só fora do modo simples. Reutilizável pela Forja de Eventos (P-045).
60. **Anexo mestre de expansão é referência**, não ordem de reordenar: matriz de rastreabilidade registrada; relato de teste do proprietário anotado como problemas a reproduzir.
61. **Evolução = progresso + curva + um modificador** por propriedade (fonte `evolucao:<chave>`), refeito a partir do progresso ao carregar: nunca acumula bônus. Valor inicial é a base da definição; potencial é o teto do valor total.
62. **Maestria multiplica parâmetros expostos** dos grafos por aspecto (custo, potência, alcance, velocidade, duração, quantidade) e o teto de intensidade. O grafo e o poder não mudam; aspectos não escolhidos não mudam.
63. **Regras de evolução usam as ações dos acontecimentos** com papéis eu/fonte/alvo; as ações de evolução entraram no vocabulário do diretor (evolução narrativa por acontecimentos sai de graça). Deduplicação por id de evento + intervalo mínimo.
64. **Treino acelerado** calcula horas de uma vez (não exige repetir ações). Atividades são dados do universo; lugares são entidades/itens com "treino".
65. **Resistência por tipo** = propriedade `resistencia_<tipo>` somada à geral só contra aquele tipo (genérico; serve à adaptação).
66. **Vida própria é uma camada acima da IA de combate** (`NpcLife`): decide a atividade e traduz em `ControlIntent`; com ameaça ou reação de acontecimento, quem decide é a `CombatAI`. Nenhum sistema paralelo de itens, treino ou combate.
67. **Conhecimento do NPC = o que ele viu** (`life.conhecido`): itens e lugares percebidos no alcance; sumiram se alguém pegou à vista. Sem onisciência.
68. **Tempo de vida em minutos por segundo** (regra do universo `vida.minutos_por_segundo`): sessões de treino na simulação completa calculadas em blocos de 10 min, silenciosas, resumidas na crônica quando a atividade termina.
69. **Técnica marcial** é uma propriedade comum (`tecnica`, 0–100) aprendida com mestre ou observando; nunca transfere poderes.
70. **Simulações longas agrupam dias** (`advance_days(…, chunk)`): fadiga de um dia, ganhos × dias; para prévias de séculos.
71. **Instância viva = registro de entidade com a própria definição** (`SimWorld.entity_record(e, true)`), o mesmo formato do instante salvo. Carregar e salvar a região passam pelos mesmos `restore_entity`/`entity_record`; itens pelo mesmo formato do ItemSystem (`add_from_list` acrescenta sem apagar).
72. **Simulação distante usa os sistemas reais** num SimWorld sem física (evolução, itens, vida). Nada de motor paralelo de números; achados e disputas dependem de objetivos, percepção e capacidade, com margem de acaso.
73. **Uma instância, um lugar**: região carregada = simulação completa; as outras = distante. `sim_ate` por instância evita contar o mesmo tempo duas vezes.
74. **O tempo só avança quando o jogador manda** (tela do Universo); entrar numa região não muda o cânone até salvar.
75. **Técnica descoberta = aplicação nova feita do que o poder tem** (outra forma declarada, encadeamento de aplicações que funcionam, rajada), validada contra verbos e formas; automática ou pendente de aprovação.
76. **Acontecimento no universo usa a instância presente** do participante (por definição), em vez de criar outra cópia.
77. **Tutorial conferido por dados reais**: criação salva pelo usuário (exemplos base não contam) ou marca de algo que aconteceu numa partida; nunca "clicou no botão". Painel do tutorial vive no autoload e atravessa as telas.
78. **Objeto em repouso não integra física** até algo mexer nele (força, arremesso, dano com empurrão); campos de força continuam valendo.
79. **Granularidade da simulação distante por importância e horizonte** (dia, semana, mês), sempre pelos mesmos sistemas.
80. **Origem ≠ situação na história.** `origem` diz quem fez (autoral, gerado, população, teste, exemplo); `canon` continua dizendo a situação (cânone, hipótese, alternativo). "Exemplo" só existe no que vem com a FORJA: gravar como exemplo vira autoral. Uma marcação antiga "canon: teste" NÃO vira fixture — era o padrão da Forja de Personagem, e tratar como teste poderia apagar criação do dono.
81. **Exemplos escondidos por padrão, não apagados.** Vêm com o programa (o ⟳ os traria de volta); o Laboratório é a demonstração e mostra tudo. Nos editores aparecem depois dos seus, como modelos (abrem como cópia).
82. **Universo vazio copia as regras, não os lugares nem as pessoas.** Sem propriedades padrão e estados a simulação não funciona igual; lugares e personagens são do dono.
83. **Remover fixtures pergunta aos dados, não ao nome.** Só TESTE do usuário; fica o que uma criação não-teste usa, o que um save usa (varredura de ids nos JSON dos saves) e o que essas usam (fecho). Vai para a lixeira, com o motivo de quem ficou.
84. **Tirar exemplos de um universo nunca leva o que é seu.** Item seu com um exemplo cai no chão onde ele estava; item de exemplo com alguém seu continua com ele (agora é dele).
85. **Ficha é rascunho; aprovar é o único ponto que muda o mundo.** Gerar, refazer, travar, corrigir, testar no Laboratório e guardar rascunho não gravam nada. Aprovar valida tudo antes e, se uma gravação falha, desfaz as anteriores.
86. **Perfis são sementes, não classes**: só mudam pesos e faixas (idade, origens do poder, experiências, potencial, equipamento). Nada obriga tragédia, poder ou papel de herói; pessoas comuns quase nunca têm poder.
87. **Coerência por dados, não por texto**: experiências têm idade e anos; desejos, conflitos, limitações e experiências declaram se pressupõem poder; a validação lê esses campos. O gênero é só de concordância no texto ({o}, {e}, "pescador|pescadora").
88. **Itens iniciais nascem com a instância do universo** (antes se perdiam com o mundo temporário de `add_instance`) e o poder de item inicial é concedido na hora.
89. **Mundo Principal = o mesmo SimWorld da arena com um terreno.** O modo "mundo" reaproveita combate, poderes, itens, HUD e câmera; só troca o chão (terreno contínuo) e o cenário (streaming de chunks). Nenhum segundo motor.
90. **O terreno é função da posição global**, sem estado além das alterações esparsas: chunks vizinhos calculam a mesma borda; nada é gerado antes de ser visto; o disco guarda só o que mudou.
91. **Origem local por sessão**: a simulação roda em metros relativos ao centro do chunk onde a sessão começou; o persistente é (chunk, local). Até ~65 km do centro o float 32 dá precisão de milímetros; o recentramento ("floating origin") fica para quando houver viagem longa contínua (P-117).
92. **Chão da física = mesma triangulação da malha próxima (grade de 8 m)**; malhas distantes são mais grossas e usam saias nas bordas para esconder frestas entre LODs.
93. **Camadas de streaming separadas** (física, visual, intermediária) com histerese de 1 chunk para descer de camada ou sair; carregar em ordem de distância com preferência para a direção do movimento; orçamento de tempo por quadro (o núcleo físico nunca espera).
94. **Paleta da interface em constantes** (`Style`), com os valores do documento gráfico; paletas e estilos **das criações e universos** são recursos da biblioteca (`estilo_visual`), editáveis e compartilháveis. A interface não muda com o estilo do universo (identidade da FORJA × estilo do mundo, §83).
95. **Estilo visual é só apresentação**: céu, luz, névoa e pós; nenhuma regra, propriedade ou dano depende dele. A névoa do estilo é um multiplicador sobre a base da cena (arena e mundo aberto têm bases diferentes).
96. **Reação do pedestal lida dos dados** (nome, etiquetas, tema e arquétipo do primeiro poder; perfil "entidade antiga"); nada é escrito na criação. Partículas do palco têm o tamanho na malha porque o material de partícula é billboard sem escala.
97. **Lugares habitados são função da seed** (uma célula de 3 km, no máximo um lugar), como o terreno: nada é gravado até alguém mudar algo. A planta é gerada quando o lugar aparece e fica em cache.
98. **Região do universo = um lugar do mapa**, escolhido uma vez e gravado no mundo; o lugar passa a ter o nome da região. As posições das instâncias continuam relativas ao centro da região (o formato da arena da região não muda: as duas telas abrem o mesmo save).
99. **Corpo inteiro (nível A) ↔ dado (nível C) por distância com histerese** (entra a 650 m, sai a 1 km), sempre pelos mesmos `entity_record`/`restore_entity`; item no chão pertence à região de onde veio; o que alguém de fora levou não volta para ela.
100. **Construções usam malhas unitárias escaladas e materiais compartilhados** (sem malha nem material novo por casa); colisão de caixa no corpo e AABB na simulação, retiradas junto com o chunk.
101. **Viagem é um estado da instância, não um lugar.** Quem viaja sai da região (`regiao` vazia) e leva os itens que carrega; tem rota, progresso, velocidade, início e motivo. Sempre num lugar só: na estrada, numa região ou de corpo inteiro no mundo — nunca em dois.
102. **Rotas a pé pelo terreno do Mundo Principal** (A* numa grade de 160 m com heap, custo pela subida, sem água nem penhasco), calculadas uma vez e guardadas no meta do mundo; sem mundo, distância estimada de 8 km (marcada como estimada).
103. **O corpo anda no passo do dado**: o viajante de corpo inteiro segue a rota pela intenção de andar (como o jogador), com a velocidade da viagem; perto (600 m) vira corpo, longe (950 m) volta a dado no ponto onde estava; o progresso nunca volta.
104. **Partir tem causa registrada e sem onisciência**: o aprendiz que procura mestre só parte se ninguém na região dele ensina e ouviu falar de alguém melhor noutra região (motivo na crônica); explorar é raro. Só quando o tempo passa (`advance`).
105. **No Mundo Principal o universo vive em tempo real (1 s = 1 s)**: o relógio anda e as viagens progridem enquanto você está lá; o resto da simulação distante continua sendo pela tela do Universo.
106. **Produção do Cinema é uma definição da biblioteca** (tipo `cinematica`, pasta `cinema/`): versão, origem, duplicar, pacotes e lixeira vêm de graça. O elenco fica CONGELADO dentro dela; atualizar a versão de um personagem é um botão explícito. Só o universo das regras é referência dura.
107. **Timeline com duas naturezas** (§144): câmera, cortes, luz, textos e falas são funções do tempo (buscar em qualquer ordem dá o mesmo resultado); ações de ator só andam para a frente pelo diretor. Buscar para trás = descartar o mundo e remontar do começo; arrastar o cursor num trecho já visto mostra poses gravadas (nenhum golpe ou poder roda).
108. **Ações de ator são intenções** (ControlIntent) com canais movimento/poder/controle; poder é o PowerVM de verdade (gasta energia, pode falhar, e o registro diz por quê); IA de combate por clipe, com o diretor reassumindo o estado como ficou.
109. **Passo fixo de 1/60 s na timeline** independente da taxa de quadros: prévia, reprodução e exportação veem a mesma simulação; na exportação, o quadro i mostra o instante i/fps.
110. **Exportação por instância separada com o Movie Maker do Godot** (`--write-movie`, `--fixed-fps`, cena `cinema_render.tscn`), trabalho = cópia da produção no momento de exportar. A resolução vem de `config/project_settings_override` com chaves `.movie` (só o modo filme lê); o jogo normal não muda. MP4/WebM só pelo FFmpeg, apresentados como conversão.
111. **Nada de diálogo inventado**: assistentes criam falas vazias marcadas como provisórias; a prévia mostra "(escreva a fala)", o vídeo e as legendas não.
112. **Ordem do roteiro por dependência** (`docs/ROADMAP_CONSOLIDADO.md`): depois do Cinema 1, a fundação do planeta (Anexo VI) vem antes da simulação hierárquica, cidades e civilizações, para não construir no mundo plano e migrar duas vezes.
113. **Posições planetárias em precisão dupla fora do Vector3.** O `float` do GDScript é de 64 bits, o `Vector3` é de 32: o planeta usa `PackedFloat64Array` [x, y, z] (centro do planeta na origem, Y = polo norte) e `PlanetCoord` (face, chunk em inteiros de 64 bits, metros locais, altitude). Vector3 só no referencial local, perto da origem física. Builds de dupla precisão do Godot não são necessários por enquanto.
114. **Esfera cúbica equiangular** (direção = normalizar(N + tan(s·π/4)U + tan(t·π/4)V)): os chunks variam ~6% ao longo das linhas centrais da face, contra muito mais na gnomônica simples. Chunks por aresta = √(área/6)/256 m, para a capacidade bater com a área (937 bilhões).
115. **Quadtree sem nós alocados**: nó = (face, nível, x, y) numa chave de 64 bits; vizinho do outro lado da aresta é achado localizando um ponto logo além do meio da aresta (o parâmetro equiangular coincide nos dois lados).
116. **Referencial local por face** (x = U da face projetado, y = radial, z = x × y): definido em todo lugar, inclusive nos polos; norte geográfico é calculado à parte (zero exatamente no polo, sem inventar direção). Trocar a origem é uma transformação rígida única para posições, velocidades e câmeras.
117. **Geografia macro como função da direção**: o ruído é amostrado em milhares de km (coordenadas pequenas, sem perda no float de 32 bits do FastNoiseLite); o nível do mar é calibrado por percentil em 6.000 pontos de Fibonacci para bater a proporção de oceanos do planeta. O detalhe de metros da superfície NÃO pode vir desse mesmo ruído em coordenadas globais (o float de 32 bits erra metros a 70 mil km): a etapa 3 usa coordenadas locais por região.
118. **Agrupamento planetário + continentes**: uma camada de dezenas de milhares de km reúne continentes em blocos e abre oceanos maiores que a Terra; sem ela, um planeta de Júpiter com continentes do tamanho dos da Terra vira poeira de ilhas.
119. **Globo em malhas por nó da quadtree montadas em threads**, com uma volta de amostras fora do nó para as normais (vizinhos dão a mesma normal na aresta), saias contra frestas entre níveis, triângulos no sentido horário (frente no Godot), e troca da seleção só quando ela inteira está pronta.
120. **Física da superfície num plano tangente renovado** (origem flutuante a cada ~1,5 km): dentro desse raio a vertical verdadeira difere do eixo y local em no máximo 0,0013°, então o `MotionController`, o combate e os poderes continuam com "para cima" = y; o chão desenhado e consultado tem a curvatura real (vértices em precisão dupla convertidos para o referencial). Ao trocar, o novo referencial mantém o eixo x do anterior projetado (transporte paralelo): nada gira, nem ao cruzar arestas de face.
121. **Ruído de detalhe próprio (`PreciseNoise`)**: Perlin 3D com a rede em inteiros de 64 bits e só a fração em ponto flutuante — o mesmo relevo fino em qualquer ponto do planeta. Mais caro que o FastNoiseLite (GDScript): por isso a macro vem numa rede fixa de 4×4 por chunk (bilinear, igual dos dois lados da borda) e os anéis distantes usam menos oitavas.
122. **`GroundSource`**: o `SimWorld` conversa com "um chão" (o terreno plano ou `PlanetGround`), que responde a altura pela MESMA triangulação da malha física; grades físicas vêm do streaming, o resto é calculado vértice a vértice com cache.
123. **Formato do mundo no `mundo.json`** ("planeta" ou, sem o campo, "plano"): mundos antigos continuam planos; mundos novos escolhem (planeta por padrão). Nenhuma conversão automática.
