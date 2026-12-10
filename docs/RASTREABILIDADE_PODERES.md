# Forja de Poderes — auditoria e matriz (Anexo VII, §217–231)

Estados: **F** feito e testado • **P** parcial • **A** ausente • **D** depende de outra expansão.
§217–231 vieram no texto original; §232–286 chegaram em 09/12/2026 numa consolidação do criador (`docs/especificacoes/RESPOSTAS_DO_CRIADOR_E_ANEXO_VII_232_286.txt`). Nível de maturidade (diretriz de qualidade): 0 inexistente, 1 protótipo, 2 funcional, 3 integrado, 4 refinado, 5 validado (só com aprovação humana/hardware-alvo).

## Auditoria (§217) — o que o código já tinha (0.5.3)

| Sistema | No código | Observação |
|---|---|---|
| PowerVM | `runtime/powers/power_vm.gd`: IR compilada, execução por eventos, orçamento de nós e trace, profundidade de reação limitada | Só operações registradas; nada de código arbitrário dos grafos (§220 já cumprido) |
| Catálogo de nós | 79 tipos: Eventos 8, Fontes 14 (contexto), Estado/consulta 10, Matemática 11, Fluxo 1, Seleção 3, Operações 31, Apresentação 1 | Portas tipadas (fluxo, número, booleano, vetor, posição, entidade, conjunto, massa, conjunto de massas, texto) com compatibilidade; editor de grafo avançado com checagem de tipos e mensagens |
| Fontes de poder | `reserva` por poder (padrão "energia"), reserva no portador ou no item; propriedades do universo definem capacidade e regeneração | Recursos personalizados já possíveis por propriedade; faltava reserva compartilhada por grupo |
| Manifestações | `EnergyMass`: na mão, projétil (CCD), ancorada (muralha), formas por dados (raio, perfura, bloqueia, absorção); guiar, moldar, detonar, dissipar | Projétil × projétil não colidia (lacuna registrada desde a Fase 2) |
| Campos, portais, telecinese, invocações, transformação, cópia, troca, retorno no tempo | `world_effects.gd`, ops correspondentes | Telecinese de um alvo por vez; sem órbita estável |
| Estados | `status_system.gd`: estados do universo com modificadores, dano por segundo com penetração, impedimentos, cancelamentos, pilhas, imunidade por etiqueta (`imune:<tag>`) | Imunidade só a estados |
| Resistências | `combat_resolver.gd`: resistência geral + por tipo de dano (`resistencia_<tipo>`), evolução adapta por tipo | Sem imunidade/vulnerabilidade/absorção/conversão por domínio, sem absolutos |
| Evolução e maestria | `evolution_system.gd`: maestria por poder multiplica parâmetros expostos; técnicas descobertas | §219 "possuir × saber usar" já existe em parte (maestria, técnicas pendentes) |
| IA | `combat_ai.gd` lê dicas `ia` dos grafos | Joga qualquer arquétipo de dados |

## Matriz

| § | Requisito | Sistema | Estado | Teste / evidência |
|---|---|---|---|---|
| 217 | Auditoria | este documento | F | — |
| 218 | Poder como regras (origem, fonte, natureza, domínio…), sem mana/cooldown/dano obrigatórios | definição de poder em dados; campos `natureza`, `elemento`, `estabilidade`, `interacoes`, `componentes_dano`, `absoluto` (0.6.0) | P | test_poderes_interacao |
| 219 | Poder fundamental → técnicas derivadas que compartilham parâmetros | verbos/aplicações do mesmo poder com parâmetros expostos e maestria | P (ensinar/roubar/selar técnicas: futuro) | test_evolucao |
| 220 | PowerVM universal, efeito com contrato e causa, sem dupla aplicação | VM + `bus.record`; resolvedor registra motivo e id causal | P | test_poderes_interacao |
| 221 | Nós expandidos com portas tipadas | 89 tipos: na 0.6.0 potência, mínimo, máximo, absoluto, interpolar, aleatório (gerador do mundo), reserva, regra do universo, filtrar conjunto, defesa temporária | P (nós de geometria e de trajetória: 0.6.1) | test_powers, test_poderes_fontes_nos |
| 222 | Tipos de dados universais, ilimitado explícito | número/vetor/entidade/massa; propriedades sem teto | P | test_properties |
| 223 | Fontes personalizáveis, ilimitadas, compartilhadas | `reserva` por poder (qualquer propriedade, com ou sem teto) + `reserva_compartilhada` por grupo, equipe ou mundo, com regeneração e snapshot (0.6.0) | F | test_poderes_fontes_nos |
| 224 | Substâncias e reações configuráveis | estados com cancelamentos; reações entre naturezas/elementos nas regras do universo (`reacoes`) aplicadas no choque (0.6.0) | P | test_poderes_interacao |
| 225–226 | Manipulação física, gravidade, telecinese múltipla, órbitas | campos atrair/repelir/direcional, gravidade por propriedade; `op.orbitar` (órbita estável de várias massas em volta de uma entidade, escudo que bloqueia e bate; "Guiar" relança) e gravidade por projétil (0.6.1) | P (telecinese de muitos objetos, levitação, cidade flutuante: futuro) | test_poderes_projeteis, test_arquetipos |
| 227–228 | Geometria, trajetórias, projéteis que ricocheteiam, dividem, voltam, persistem | perfurar, guiar, detonar; na 0.6.1: ricochete, balística (gravidade), perseguição, retorno ao dono com restituição, divisão em leque/anel (energia conservada), mudança de elemento/natureza/forma/velocidade no caminho, órbita; exemplo do anexo (esfera → vários → anel → converge) feito com dividir + orbitar + guiar | P (formas cone/cilindro/espiral/Bézier e geometria visual × colisão × efeito separadas: futuro) | test_poderes_projeteis |
| 229 | Confronto entre poderes (Interaction Resolver) com motivo | `PowerInteraction` (0.6.0): colisão projétil×projétil e projétil×muralha por magnitude × densidade × estabilidade, regras explícitas e reações do universo, absorção/reflexão/anulação/desvio/fusão/amplificação, registro do motivo | F | test_poderes_interacao |
| 230 | Confronto de feixes prolongado | `BeamSystem` (0.6.1): região de confronto, pressão contínua de cada lado, deslocamento do ponto, carga e instabilidade; fim por superioridade, exaustão, perda de concentração, falha de estabilidade, desvio ou regra (anular, absorver, refletir, desviar, fundir, amplificar, dissipar); aliado soma pressão, terceiro interfere; explosão, onda de choque e cratera configuráveis; visual separado da lógica | F | test_poderes_feixes |
| 231 | Resistências, imunidades e absolutos por domínio | `defesas` da ficha e `op.defesa` temporária (imune, resistir, vulnerável, absorver, converter, inverter, refletir) por tipo de dano, natureza, elemento ou etiqueta; dano composto; absolutos com precedência das regras e resultado indeterminado com diagnóstico (0.6.0) | F | test_poderes_defesas, test_poderes_fontes_nos |

## Validação com poderes fora da base comum (0.6.2)

Pedido da revisão: testar poderes "que não existem", inspirados no tipo de poder que aparece em
quadrinhos, com nomes genéricos (nenhum personagem de franquia). Todos estão na biblioteca
(`base:poder.*`, etiqueta `incomum`) e juntos na personagem de exemplo **Anomalia**; cada um é só
dados (grafos do catálogo) e é testado pelo efeito em `test_poderes_incomuns`.

| Poder (genérico) | Como foi feito | O que o teste comprova | Motor precisou de |
|---|---|---|---|
| Fase (intangibilidade) | `op.modificador` liga a propriedade `fase` + `op.defesa` "atravessar" em tudo | golpe 0; projétil passa e segue; feixe passa e acerta quem está atrás; anda através da parede sem cair pelo chão; acaba no tempo | efeito "atravessar"; `propriedade_fase` no movimento; feixe ignora quem está em fase |
| Escala (gigante/minúsculo) | `op.transformar` com `formas_corpo` | 5,4 m e força ×3+; 45 cm e fraco; volta ao normal | nada (já existia) |
| Sifão (absorver poderes) | `op.copiar_poder` + `op.aplicar_estado` "silenciado" | fica com a cópia; o alvo perde o poder pelo mesmo tempo | nada |
| Multiplicar-se (duplicação) | `op.invocar` com entidade `@conjurador` | duas cópias com metade da integridade, do mesmo lado, sem o poder de copiar (sem recursão); limite de quatro | `@conjurador` e `fracao_integridade` no Invocar |
| Domínio da vontade (controle mental) | `op.converter_lado` (natureza mental) | alvo muda de lado e volta; defesa mental imune protege; recém-libertado resiste | `op.converter_lado`, janela de resistência (`controle_mental_resistencia`) |
| Sorte torta (probabilidade) | `op.defesa` "atravessar" com `chance` 0,5 + `mat.aleatorio` no dano | ~metade de 200 golpes erra; golpe de sorte entre 0 e 90 | condição `chance` (sorteio do mundo, repetível) |
| Espelho de força (reflexão) | `op.defesa` "refletir" 0,8 | fica com 20%, 80% volta para quem atacou | nada (0.6.0) |
| Anulação | seleção de inimigos + `op.aplicar_estado` silenciado + `selecao.massas_esfera` + `op.dissipar` + `op.parar_feixe` nos alvos | perto silenciado, longe e aliado não; manifestação inimiga desfeita, a aliada fica; feixe inimigo cortado | `selecao.massas_esfera`; `alvos` no Parar feixe |
| Densidade | três `op.modificador` (massa ×20, resistência +60, velocidade ×0,5) | empurrão quase não move; volta ao normal | nada |

A IA joga a Anomalia: escolhe verbos de qualquer um dos poderes e troca o poder ativo antes de
usar (`ControlIntent.select_power`).

Ainda não dá só com dados (lacunas registradas, não fingidas): parar o tempo do mundo inteiro
(há campos de tempo locais), reescrever a realidade/regras do universo durante a luta,
transformar-se em objeto ou em outro personagem específico, corpo elástico (membros que
esticam), teletransportar OUTROS para um ponto escolhido (há teleporte próprio e portais),
vínculo de dor entre dois alvos (falta guardar uma entidade na memória do poder) e
invisibilidade (a IA ainda não tem percepção visual).

## §232–286 — situação em 0.7.0

| § | Requisito | O que já existe | Estado | Nível |
|---|---|---|---|---|
| 232 | Corporais e biológicos | formas por `formas_corpo` (tamanho, força, massa, velocidade), densidade, regeneração (fator de cura), supervelocidade; falta esqueleto/animação por forma, órgãos, necessidades | P | 2 |
| 233 | Mentais e psíquicos | controle da vontade (`op.converter_lado`), silêncio de poder; falta telepatia, ilusão, memória, percepção separada da verdade | P | 2 |
| 234 | Sensoriais e conhecimento | NPCs sem onisciência (percepção por distância); falta sentidos ampliados, detecção, precognição | P | 1 |
| 235 | Alma, essência, existência | — | A | 0 |
| 236 | Imortalidade personalizável | política de derrota (incapacitar, retorno, retorno perto de âncora — armadura), sem exceção por personagem | P | 2 |
| 237 | Manipulação temporal | campos de tempo locais, `escala_tempo` por entidade, um relógio só; falta pausa regional/global e autoridade temporal | P | 2 |
| 238 | Retorno temporal e causalidade | `op.voltar_no_tempo` (restauração individual por histórico); falta seletiva, regional, ramos | P | 2 |
| 239 | Espaço, dimensões, portais | portais com transformação, teleporte próprio, origem flutuante; falta teleportar terceiros, bolsões, interplanetário | P | 2 |
| 240 | Manipulação da realidade | regras do universo e reações (`reacoes`); falta regras locais criadas em luta | P | 1 |
| 241 | Conceituais e causais | absolutos com precedência das regras; falta predicados conceituais | P | 1 |
| 242 | Probabilidade | condição `chance` (sorteio do mundo), `mat.aleatorio`, Sorte torta | P | 2 |
| 243 | Cópia, roubo, absorção | `op.copiar_poder` (temporária, sem recursão), Sifão (cópia + silêncio), defesas absorver | P | 2 |
| 244 | Anulação, selamento | silenciado, Anulação (área, desfaz manifestações, corta feixes); falta selamento condicional/permanente | P | 2 |
| 245 | Construtos | massas ancoradas, muralhas, orbes em órbita, invocações; falta construto consciente com memória | P | 2 |
| 246 | Invocações e vínculos | `op.invocar` (inclui cópias de si), limite por tipo; falta ordens além de seguir/atacar | P | 2 |
| 247 | Transferência e conversão | `op.transferir` (transação), defesas converter/absorver/inverter, dreno, reservas compartilhadas | P | 2 |
| 248 | Condições, juramentos, sacrifícios | condições nas defesas e nos grafos (estado, propriedade, chance) | P | 1 |
| 249 | Conectados à sociedade | reserva compartilhada (grupo/equipe); falta medo/reputação como fonte | P | 1 |
| 250 | Magnitude e escala | propriedades sem teto, absoluto separado de número | P | 2 |
| 251 | Planetários e multiescala | crateras pedidas pela simulação (`terrain_impact`) gravadas no planeta; falta operação hierárquica regional | P | 1 |
| 252 | Interação ambiental | crateras, feixes e explosões com o chão; falta registro de materiais | P | 1 |
| 253 | Destruição e consequências | dano composto, defesas por domínio; falta integridade estrutural | P | 2 |
| 254 | Evolução dinâmica | `EvolutionSystem`: maestria por poder, técnicas descobertas | P | 2 |
| 255 | Adaptação e aprendizagem | resistência por tipo que se adapta ao uso | P | 2 |
| 256 | Técnicas criadas por NPCs | propostas de técnica só com verbos e formas existentes (critério final) | P | 1 |
| 257 | IA de combate avançada | utilidade genérica por dicas dos grafos, vários poderes (0.6.2), confrontos de feixes | P | 2 |
| 258 | Uso fora do combate | — | A | 0 |
| 259 | Artefatos | itens que concedem poder com reserva própria, entregar/roubar | P | 2 |
| 260 | Hereditariedade | — | A | 0 |
| 261 | Despertares e transcendência | estágios de evolução | P | 1 |
| 262 | Editor visual (3 níveis) | editor de grafo avançado com bancada; modo simples parcial | P | 2 |
| 263 | Usabilidade dos grafos | desfazer/refazer, checagem de tipos, ajuda por nó; falta subgrafos, minimapa, macros | P | 2 |
| 264 | Assistente de criação | — | A | 0 |
| 265 | Laboratório universal | Laboratório (cópia descartável, F8, trace) | P | 2 |
| 266 | Depurador | trace F3, registro de interações com motivo | P | 2 |
| 267 | Visual dos poderes | VfxRuntime (massas, feixes, confrontos); falta editor | P | 1 |
| 268 | Animações e coreografia | — (depende de esqueleto, EG 2) | D | 0 |
| 269 | Áudio dos poderes | — (Anexo VIII) | D | 0 |
| 270 | Integração com o Cinema | ações de poder reais na timeline | P | 2 |
| 271 | Persistência | snapshot com massas (comportamento, órbita, trocas), reservas; feixes não (P-143) | P | 2 |
| 272 | Limites da PowerVM | orçamento de instruções, profundidade de eventos, falha parcial isolada | P | 3 |
| 273 | Otimização no hardware-alvo | não medido na máquina real | P | 1 |
| 274 | Testes de carga | cenário A/B headless; C–H faltam | P | 1 |
| 275 | Biblioteca de 50 poderes | ~18 dos 50 já montáveis só com dados (voo, regeneração, campo gravitacional, armadura/arma energética, barreira reflexiva, absorção, roubo temporário, anulação seletiva, reserva coletiva, probabilidade, restauração, construtos, invocação, adaptação…); o resto depende das lacunas acima | P | 1 |
| 276 | Personagens complexos | Anomalia, Emissor, Cometa, arquétipos | P | 2 |
| 277 | Teste definitivo de expressividade | — (precisa de memórias, artefato que guarda memória, eventos de impacto→conversão) | A | 0 |
| 278 | Testes e invariantes | 260+ testes; invariantes de energia, sem duplicar entidade/efeito; falta bateria com seeds geradas | P | 2 |
| 279–286 | Ordem, execução, fila, checkpoints, revisões, proibições, relatório | processo seguido (CONTINUIDADE, ROADMAP, matrizes, uma mensagem por versão) | P | — |

