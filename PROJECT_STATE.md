# FORJA — Estado do projeto

Atualizado em 07/12/2026 • versão 0.1.0 • Godot 4.7.2

## Onde estamos
**Fase 0 concluída. Fase 1 entregue (fatia vertical jogável) + geração de confrontos da Fase 1 (cap. 28).**

### Funciona (com teste automatizado)
- Biblioteca JSON versionada: salvar, duplicar, herança, dependências, ciclos, exclusão segura (lixeira), pacotes com hash, importação com conflito.
- Escrita atômica com checksum, backups e recuperação de arquivo truncado/corrompido.
- Propriedades tipadas, modificadores (somar/multiplicar/sobrescrever/mínimo/máximo), empilhamento, duração, regen, vínculos, "sem teto" finito.
- Linguagem de fenômenos: 48 tipos de nó, compilador com validação e IR, VM com orçamento e trace.
- Energia Vermelha (exemplo) com 8 verbos e 5 aplicações — tudo em JSON.
- Combate central: golpes com combo, projéteis com CCD, explosões, muralhas, empurrão, hitstop, derrota/retorno por dados (Jhon imortal, Vilg e a armadura).
- IA de combate usando os mesmos verbos.
- Snapshot da arena (salvar/carregar instante).
- Geração procedural: poderes (só verbos existentes), personagens, arenas por bioma com validação de alcance, encontros (duelo, chefe, bando, chefe com artefato, sobrevivência), fonte minhas/gerado/mistura, leis alternativas opcionais, validação por simulação IA×IA, salvar gerado na biblioteca.
- Critério de aceitação 1 (criar personagem + poder novo → salvar → reabrir → jogar) testado pela API das Forjas.

### Funciona (verificado por captura de tela, sem teste automatizado)
- Menu inicial (Início / Jogar / Criar / Testes / Biblioteca / Configurações) no layout das referências.
- Arena com HUD das referências: retrato hexagonal, barras por propriedade, bússola, minimapa, atalhos, favoritos, roda de verbos, trace (F3), pausa, resultado, salvar gerado.
- Modos: Batalha épica, Sobrevivência, Laboratório, Simulação automática (assistir e assumir com Tab).
- Forja de Personagem (abas, proporções, cores, energia, identidade, atributos, poder, derrota, desfazer/refazer).
- Forja de Poderes (grafo núcleo→verbos, parâmetros, formas, aplicações, validação ao vivo, testar em cópia descartável).

### NÃO verificado aqui (precisa da sua máquina)
- Desempenho na Radeon 680M e escolha final do renderizador → `tools/benchmark.sh`.
- Sensação de controle com mouse/teclado reais.
- Exportação para executável (`export_presets.cfg` incluído; templates não baixados).
- Medições feitas aqui: simulação headless com 40 combatentes IA → passo p50 ≈ 3,4 ms, p99 ≈ 7 ms (CPU deste ambiente). Render por software (llvmpipe) não serve como referência de FPS.

## Provisório de propósito (cap. 29)
Corpo procedural por peças, animação procedural, VFX simples, ícones vetoriais, cenário de arena. Tudo atrás da camada de apresentação; troca futura não mexe em simulação nem dados. Observação técnica: ~570 draw calls com 10 combatentes (cada parte do corpo é uma malha). A Fase 3 resolve com malha única + esqueleto por personagem.

## Bugs e limites conhecidos
- Câmera pode entrar na copa de árvores (copa sem colisor).
- Arcos: o lintel não bloqueia projéteis (só os pilares).
- Caixas giradas usam AABB conservadora na simulação de projéteis.
- Choque projétil×projétil não existe ainda (só com muralhas e explosões).
- Remapeamento de teclas: só no código (`core/forja.gd`), interface na Fase 2.
- Áudio: barramentos prontos, sons ainda não (Fase 3).

## Próximo passo (Fase 2)
1. Editor de grafo avançado (GraphEdit) sobre o mesmo JSON, com trace visual nos nós.
2. Operações novas para os arquétipos do cap. 11: atrair/repelir em campo, selecionar/controlar objetos (telecinese), invocar entidade vinculada, portal com transformação de coordenadas, tempo local, troca de forma, cópia de poder com proteção contra recursão.
3. Os 10 arquétipos como exemplos editáveis, cada um com ≥3 aplicações e lacunas registradas.
4. Geração de confrontos ricos (emboscada, torneio, chefe em fases) e arquétipos gerados.
5. Remapeamento de controles, gamepad opcional, regras do universo editáveis na interface.
