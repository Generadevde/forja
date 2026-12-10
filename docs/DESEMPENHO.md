# Desempenho — medições reais (cap. 32, seção 46)

Medido em 07/12/2026, FORJA 0.3.1, **sem renderização** (só a simulação, `godot --headless --script res://tools/benchmark_entidades.gd`), numa máquina de nuvem **Intel Xeon 2,3 GHz** — não é o hardware de referência (Ryzen 7 7735HS + Radeon 680M). Os números servem para comparar versões e achar gargalos; os limites do jogo só serão fixados com a medição na sua máquina (`tools/benchmark_entidades.gd` para a simulação e `tools/benchmark.sh` para os renderizadores).

## Quatro tipos de entidade (seção 46)
| Tipo | O que é | Custo |
|---|---|---|
| Registradas | Instâncias vivas do universo fora da região carregada | Simulação distante em blocos, só quando o tempo avança |
| Fisicamente ativas | No mundo da região/arena, com IA de combate | Por quadro |
| Com vida própria | No mundo, sem ameaça (treinam, buscam itens) | Por quadro, percepção 1×/s, olhar em volta a cada ~0,3 s |
| Objetos/itens | Corpos no chão e exemplares carregados | Em repouso não integram física |

## Resultados (depois das otimizações desta versão)
| Cenário | 10 | 50 | 100 | 500 |
|---|---|---|---|---|
| Registradas: avançar 30 dias | 56 ms | 323 ms | 689 ms | 4,85 s |
| Registradas: avançar 1 ano | 63 ms | 387 ms | 747 ms | 5,35 s |
| Ativas em combate: passo p50 / p99 | 1,4 / 3,6 ms | 10,7 / 20,1 ms | — / 51,9 ms* | não medido |
| Com vida própria: passo p50 / p99 | 0,8 / 2,1 ms | 4,8 / 15,6 ms | 12,1 / 39,2 ms | não medido |
| Itens (metade carregados): passo p50 / p99 | — | — | 3,0 / 5,4 ms | 16,9 / 26,1 ms |

\* com 100 combatentes o relógio entra em "hitstop" (pausa de impacto) em mais da metade dos passos, então o p50 aparece 0; o p99 é o número útil.

## O que mudou para chegar aqui
- **Objetos em repouso** (no chão, parados, sem controle): não integram física nem estados até algo mexer neles. 500 itens: 99,6 → 16,9 ms por passo.
- **Vida própria**: percepção (itens e lugares vistos) uma vez por segundo, quando o NPC pensa; "há ameaça?" a cada ~0,3 s, escalonado. 100 NPCs: 21,7 → 12,1 ms.
- **Simulação distante**: importantes (heróis, vilões) dia a dia em períodos curtos, semanal em médios, mensal em longos; os outros (abstratos) por mês, somando o período nos mesmos sistemas de evolução. 500 registradas, 1 ano: 39,8 → 5,35 s.

## Ainda caro (anotado em PROBLEMAS.md)
- Avançar o tempo tem um custo fixo de montar e salvar cada região (~10 ms por instância).
- 50 combatentes ativos ficam perto de 16 ms em p99 nesta CPU; a IA de combate ainda faz buscas O(n²) por alvo.

## Mundo Principal (0.4.0) — medido aqui, CPU de nuvem, sem render
- Alturas de um chunk na grade física (33×33): ≈ 3 ms (`test_mundo_principal::test_desempenho_de_chunk`).
- Montagem de chunk com malha, cores e árvores: ≈ 0,6–0,7 ms por chunk no painel F4 das capturas (llvmpipe, sem medir a GPU).
- FPS das capturas (1–7) é de renderização por software (llvmpipe) e NÃO vale para a Radeon 680M.

## Cinema (0.5.0) — exportação medida aqui (CPU de nuvem, llvmpipe, xvfb)
- Demo de 3 cenas (37 s), 854×480 a 24 fps, renderizador de compatibilidade em software: 888 quadros em 196,6 s (~4,5 quadros/s), arquivo AVI MJPEG de 36 MB. Não representa a Radeon 680M: medir com `tools/cinema_cli.gd` na sua máquina.
- Prévia: a busca para trás remonta a cena e simula até o instante (custo cresce com a duração da cena; checkpoints ficam para a CI 4).

## Cenário estático em cidade (revisão 0.8.4)
Simulação headless, 6 combatentes com IA, 600 passos de 1/60 s, aqui (CPU do contêiner, sem GPU):
sem estáticos 0,55 ms por passo; **900 caixas espalhadas em 700×700 m (uma cidade por perto): 4,36 ms
antes do índice espacial, 0,71 ms depois**. Mede a simulação, não a tela; no hardware-alvo os números
absolutos serão outros.


## Etapas 6 e 7 (0.9.15) — o que foi e o que NÃO foi medido

Nada disto foi medido na máquina de referência (Ryzen 7 7735HS, Radeon 680M): esta sessão roda numa
nuvem de 2 núcleos, sem placa de vídeo. Os números abaixo são dessa nuvem, com outros processos
disputando os núcleos, e servem só de ordem de grandeza da SIMULAÇÃO (não da tela).

- Vida social (medido pela revisão independente da Etapa 6): ~23 pessoas, 1 ano em 2,9 a 5,7 s e
  30 anos em 123 a 253 s; ~60 pessoas, 1 ano em 12,4 s e 10 anos em 210 s.
- TI-05 ("um titã em cena junto de uma cidade a 30 fps ou mais"): **não medido** (P-323). As capturas
  desta sessão saem a ~7 fps em renderização por software, o que não vale como medida.

A medir aí: Meu Universo → entrar numa cidade com um titã desperto (painel J → Criaturas → pôr um
titã sob o lugar → Despertar) e ler o contador de FPS no canto de baixo.

## Personagens low poly heroicos (0.9.16) — NÃO medido na máquina de referência

O pedido manda medir com 10, 50 e 100 personagens, antes e depois. Aqui só há vídeo por software
(llvmpipe): todas as cenas saem a ~7 fps (133 ms por quadro), com corpo novo ou antigo, com 10 ou com
100 — ou seja, o número não mede nada. O que dá para contar sem placa de vídeo:

| Personagens de perto | Triângulos (corpo novo) | Desenhos por quadro, corpo novo | Desenhos por quadro, corpo antigo |
|---|---|---|---|
| 10 | 240 mil | ~410 (514 antes de tirar a sombra de olhos e sobrancelhas) | 158 |
| 50 | 1,19 milhão | ~1950 (2520 antes) | 672 |
| 100 | 2,38 milhões | 3529 (4569 antes) | 1218 |
| 100 espalhados até 150 m | — | 1088 (os de longe usam o corpo leve) | — |

Os valores "~" de 10 e 50 são estimados pela mesma proporção do de 100 (só o de 100 foi recontado).

A medir aí (janela aberta, fechar outros programas):

    godot --path . --script res://tools/medir_personagens.gd -- 10
    godot --path . --script res://tools/medir_personagens.gd -- 50
    godot --path . --script res://tools/medir_personagens.gd -- 100
    FORJA_CORPO_ANTIGO=1 godot --path . --script res://tools/medir_personagens.gd -- 100
    godot --path . --script res://tools/medir_personagens.gd -- 100 8 espalhado

Cada um imprime uma linha `PERSONAGENS …` com ms por quadro e fps. Se 100 de perto pesar: juntar as
peças numa malha por personagem e baixar o limite de 55 m (`ActorVisual.LOD_LONGE`).
