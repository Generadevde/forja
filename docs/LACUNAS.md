# Lacunas registradas — dez arquétipos do cap. 11 (gate da Fase 2)

Cada arquétipo é **só dados**: uma entidade em `content/base/entidades/` e um poder em `content/base/poderes/`, com verbos que apontam para grafos em `content/base/grafos/`. Nenhum script por personagem. Todos têm ≥3 aplicações e são testados por efeito real em `tests/test_arquetipos.gd`; a IA joga cada um pelas dicas `ia` dos grafos (`test_ia_usa_os_arquetipos`).

| Arquétipo (exemplo) | Aplicações | O que já funciona | Lacuna honesta |
|---|---|---|---|
| Gravitacional (Gravitar) | Poço, Onda, Esmagar, Elevar, Levitar | campos atrair/repelir/direcional/estado; gravidade própria por propriedade | inverter gravidade de uma área inteira (só "para cima" por campo); órbita estável em volta de um ponto |
| Elemental (Brasa-Geada) | Bola de fogo, Lança de gelo, Muralha de gelo, Chão em chamas | estados do universo com dano por segundo, pilhas, 3 pilhas de resfriado → congelado, fogo cancela gelo | gelo não vira terreno escorregadio; fogo não se espalha pelo cenário (depende de materiais da Fase 4) |
| Velocista (Rajada) | Disparada, Investida, Passo relâmpago, Reflexos | investida com varredura contínua (não atravessa ninguém), teleporte até antes do obstáculo, tempo próprio acelerado | correr em paredes/água; rastro que causa dano; a câmera não acompanha bem velocidades muito altas |
| Telecinético (Mente de Ferro) | Agarrar e arremessar, Puxar, Empurrão, Escudo cinético | agarra objetos e pessoas leves (massa máxima por parâmetro), arremessa no ponto mirado, impacto pela massa × velocidade | segurar várias coisas ao mesmo tempo; desviar projéteis com precisão (hoje o escudo só empurra) |
| Invocador (Chamador) | Guerreiros, Torre, Sacrifício, Disparo | invocações vinculadas, limite por tipo, somem quando o conjurador cai ou o tempo acaba, explosão de sacrifício | dar ordens às invocações (hoje lutam pela IA); invocar a partir de criaturas do jogador sem definir id |
| Metamorfo (Muda) | Fera, Colosso, Miúdo | troca de forma preservando identidade, poderes e **frações** de recursos; corpo e colisão refeitos | animação de transição. (0.9.15: Fera e Miúdo são quadrúpedes e Colosso é colosso, com golpes naturais — lacuna das formas não humanoides fechada) |
| Copiador (Espelho) | Copiar, Trocar, Disparo | cópia temporária sem recursão (verbos que copiam são removidos; cópias não se copiam; `copiavel: false` respeitado), troca de poder (G) | copiar só parte de um poder; copiar aparência; cópia permanente com custo |
| Portalista (Limiar) | Atalho, Disparo pelo portal, Fechar | pares de portais transformam posição e velocidade de corpos e projéteis | **a IA não planeja rotas nem tiros por portais** (só abre pares perto do alvo); portais não mostram o outro lado |
| Regenerador (Raiz Viva) | Cura rápida, Regenerar, Drenar (+ fator de cura passivo e último recurso) | passivo por intervalo após segundos sem dano, reação no instante da derrota (uma vez por luta), dreno | regenerar membros (o corpo ainda não tem partes destrutíveis — Fase 3/4) |
| Temporal (Ampulheta) | Pulso cronal, Bolha lenta, Acelerar, Instante parado, Retorno | escala de tempo local num único relógio (entidades e massas), retorno de 3 s com escopo restrito ao próprio corpo | voltar o tempo do mundo inteiro; pausa total de outra entidade sem efeito colateral; replay |

Lacunas transversais: ~~choque projétil×projétil~~ (feito na 0.6.0, `PowerInteraction`); editor de grafo avançado (GraphEdit) ainda não entregue; remapeamento de teclas pela interface; áudio.
