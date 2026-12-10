# Forja de Poderes — auditoria e matriz (Anexo VII, §217–231)

Estados: **F** feito e testado • **P** parcial • **A** ausente • **D** depende de outra expansão.
A parte recebida do Anexo VII termina na §231; as seções seguintes entram quando chegarem.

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
