# Projeto Júpiter (Anexo VI, §192–216) — matriz e plano de migração

Atualizado na versão 0.5.3. Estados: **F** feito e testado • **P** parcial • **A** ausente
(etapa futura).

## Números oficiais (medidos pelo código, `PlanetSpec.jupiter()`)

| Grandeza | Valor |
|---|---|
| Raio médio | 69.911 km |
| Diâmetro | 139.822 km |
| Circunferência | 439.264 km |
| Área | 61,4 bilhões de km² |
| Chunks (capacidade teórica, nada alocado) | 937.174.119.936 — 395.216 por aresta de cada uma das 6 faces |
| Lado do chunk (equiangular) | 256 m em média por área; ao longo das linhas centrais da face, 262 m (canto) a 278 m (centro) |
| Nível da quadtree do chunk | 19 (2¹⁹ nós por aresta de face) |
| Precisão das coordenadas | pior erro global → coordenada → global em 2.000 pontos de −12 km a +60 km de altitude: 3·10⁻⁵ mm |

## Matriz

| § | Requisito | Sistema | Estado | Etapa | Teste / evidência |
|---|---|---|---|---|---|
| 192 | Dimensões de Júpiter, configuráveis por mundo (gravidade, atmosfera, dia, ano, inclinação, luas, oceanos, continentes, leis) | `PlanetSpec` | P (só os números e a configuração; o efeito de cada campo entra nas etapas 2–3) | 1 | test_dimensoes_de_jupiter |
| 193 | Sem grade plana: esfera cúbica + quadtree + streaming local + origem flutuante | `PlanetMath` (equiangular), `PlanetQuadtree` (nós por chave de 64 bits, seleção por distância) | P (streaming e origem flutuante no jogo: etapa 3) | 1–3 | test_esfera_cubica_ida_e_volta, test_quadtree_e_vizinhos_entre_faces |
| 193 | Continuidade entre faces, travessia dos polos | vizinhos atravessam arestas; rotas pelo polo sem salto | F (na matemática) | 1 | test_travessia_dos_polos |
| 194 | Hierarquia geográfica independente da técnica | — | A | 2, 5 | — |
| 195 | Coordenadas de alta precisão (face, chunk em 64 bits, local, altitude), origem flutuante preservando corpos, velocidades e câmeras | `PlanetCoord`, `LocalFrame` (referencial alinhado ao anterior na troca); `SimWorld.rebase` leva corpos, velocidades, olhares, investidas, projéteis de energia, campos, portais, histórico de retorno no tempo e lugares lembrados pela vida própria; a arena leva câmera, visuais e efeitos soltos | P (replays do Cinema: CI 4) | 1, 3 | test_origem_flutuante_preserva_tudo, test_caminhada_longa_com_troca_de_origem |
| 196 | Curvatura, "para cima" local, gravidade radial com valor das regras, regiões de gravidade diferente | `LocalFrame.up_at/gravity_at`; na superfície, o "para cima" da física é o radial do ponto da origem atual (renovado a cada ~1,5 km: desvio máximo 0,0013°), o chão desenhado tem a curvatura de verdade | P (regiões de gravidade especial: etapa 7) | 1, 3 | test_referencial_local_e_gravidade_radial |
| 197 | Gerador planetário determinístico em camadas, sem gerar o local para achar continentes | `PlanetGenerator`: agrupamento planetário → continentes (mar calibrado pela proporção de oceanos) → cordilheiras nas bordas de placas → colinas → vulcões → clima (latitude, altitude, litoral) → biomas; função da direção, sem costura entre faces | P (hidrografia, geologia, recursos, fenômenos, civilizações: etapas 3–7) | 2 | test_planeta_geografia |
| 198 | Diversidade geográfica colossal | 319 massas de terra (114 continentes com mais de ~9 milhões de km²), oceanos maiores que a Terra, relevo de −11 km a +10 km, 10 biomas | P (cavernas, mares subterrâneos, continentes suspensos, regiões especiais: etapa 7) | 2 | test_oceanos_continentes_e_relevo |
| 199–200 | Civilizações, megacidades | 0.8.1: metrópoles no planeta (sorteio próprio entre as cidades boas), cidades de verdade em volta do jogador num referencial tangente fixo no planeta (origem flutuante só move o nó), mato do terreno fora da cidade, silhueta/ladrilhos/colisão por distância | P (governos e economia em 0.8.3, organizações em 0.8.6; Oficina de Governos a seguir) | 5 | test_cidade_plano; capturas planeta_metro |
| 201 | Simulação multiescala (níveis 0–5) | 0.7.5 (`Multiscale`): cada instância em um nível — 0 corpo inteiro, 1 até 5 km (vista de longe com marcador, viagem andando), 2 distante (DistantSim em blocos de dias enquanto se joga, uma região por vez, nunca a de corpo inteiro); 3 população agregada por lugar (comida, segurança, ânimo, a cada 6 h; cerco e violência têm consequência que fica); 4 indicadores do mundo (por dia); intervalos pela regra `escalas` | P (nível 3 sem civilizações/governos, 5 sem outros mundos) | UV 3 | test_multiescala |
| 202 | Streaming adaptativo com orçamentos | `PlanetSurfaceView`: anéis por distância real (físico 32 com colisão, visual 16, intermediário 8), histerese, até 6 tarefas em threads, orçamento de 5 ms por quadro para aplicar, descarregar o que sai, anel físico pronto antes do primeiro corpo; detalhe do terreno por nível (lod) | P (por velocidade/trajetória/altitude e pooling: etapa 4) | 3 | test_streaming_nao_cresce_com_a_viagem (91–94 chunks em 20 km) |
| 203–204 | Altitudes e velocidades extremas | 0.7.0: voo (propriedade `voo`, tecla V; `velocidade_voo`, `voo_turbo`, sem teto), integração com varredura contra o chão em qualquer velocidade (não atravessa morros), origem flutuante que sobe com quem voa alto, anéis de chunks que saem com altitude/velocidade (`min_ring`, `enabled`), horizonte distante em escala real (`HorizonView`: quadtree no referencial local, detalhe lod 2 perto, nós além do horizonte não montados), alcance de câmera e neblina pela altitude | P (órbita/espaço: depois das cidades, resposta 5.5; IA ainda não voa) | 4 | test_planeta_voo |
| 205 | Viagens autônomas planetárias | 0.7.1: lugares habitados na esfera (`PlanetPlaces`, células de ~3 km, determinísticos), regiões ancoradas (`PlanetRegions`: perto do começo ou onde houver o bioma pedido — a geleira cai em outro continente), rotas geodésicas com grafo regional (`PlanetRoute`: A* nas células da quadtree, nível pela distância, "puxar o fio", contorno geométrico de áreas pequenas), meios de viagem configuráveis (`meios_viagem`: a pé, voando; o universo define outros) avaliados pela duração, posição persistente a qualquer momento (`planet_dir`), áreas intransitáveis que fazem mudar o percurso, voltar para casa ou ficar parado (com crônica), tempo grande = tempo picado, viajante de corpo inteiro perto de você (`PlanetPresence`), assumir o controle no meio do caminho e soltar (caminho refeito dali), globo M com regiões, viajantes e rotas | P (falta: meios mistos — andar até o porto e embarcar; custo de recursos; IA decidindo viajar enquanto você joga; consequências de acontecimentos no caminho) | 4 | test_planeta_viagens |
| 206 | Destruição em escala | — | A | 7 | — |
| 207 | Mapa planetário interativo | `GlobeView` (malhas por nó da quadtree em threads, troca sem buracos, normais sem linha entre malhas) + tela "Mapa planetário": zoom planeta → continente → região → território → local, camadas biomas/relevo/temperatura/umidade/oceanos, ponto escolhido (lat/lon, face, chunk, elevação, bioma, clima), medir distância | P (camadas de civilizações, personagens, rotas, chunks ativos; agrupamento de marcadores: etapas 4–6) | 2 | test_malhas_do_globo_sem_frestas, capturas `planeta` |
| 208 | Persistência esparsa | `WorldStore` com formato "planeta": seed + especificação, posição em `PlanetCoord` + eixo do referencial, alterações por chave de chunk de 64 bits (valem em chunks nunca carregados) | P (índice espacial/SQLite quando o volume justificar) | 3 | test_mundo_planeta_salva_e_reabre, test_cratera_em_chunk_nunca_carregado |
| 209–210 | História e Cinema planetários | — | A | 6, 8 | — |
| 211 | Memória não proporcional à área | nada é alocado por chunk; quadtree inteira em 444 nós com detalhe de chunk sob o olho | P | 1+ | test_quadtree (444 folhas) |
| 212 | Painel de depuração planetária | F4 no planeta: face, chunk, lat/lon, altitude, local, distância da origem, trocas, nível da quadtree, chunks possíveis/alterados/carregados por anel, fila, tarefas, tempo de geração, grades do chão, consultas, entidades, RAM, FPS | P (memória gráfica, fronteiras visuais de LOD) | 3 | captura `mundoplaneta` |
| 213 | Testes de aceitação planetária | 1–10 (criar, ver, escolher região, superfície, terreno, personagem, explorar, atravessar chunks, trocar origem), 12–13 (faces, polos — na matemática), 16–18 (alteração, voltar, persistência), 22–23 (reabrir, coordenadas); 11 (voo a 20 km com origem que sobe), 14–15 (voo de 6.000 km a 100 km/s seguindo a curvatura — test_planeta_voo); 19 (viajante seguido no globo, de corpo inteiro perto de você, assumível — test_planeta_viagens), acontecimento regional (20–21), memória medida na máquina (24), Cinema planetário (25) | P | 1–8 | test_planeta_* |
| 197 (detalhe) | Relevo local sem degraus em qualquer ponto | `PreciseNoise` (Perlin em rede de inteiros de 64 bits) + `PlanetTerrain` (macro numa rede fixa por chunk + detalhe + alterações), grades que casam na borda entre chunks e entre faces | F | 3 | test_ruido_preciso_em_qualquer_lugar, test_grades_casam_na_borda |

## Plano de migração (§216)

1. **Nada é apagado.** Os mundos planos existentes (`user://forja/universos/<id>/mundo/`) continuam
   abrindo como estão, marcados como formato **plano** (arenas, dimensões, mapas locais).
2. **Mundos novos nascem planetários** quando a etapa 3 estiver pronta: o `mundo.json` ganha
   `"formato": "planeta"` e `"planeta": PlanetSpec` (raio de Júpiter por padrão).
3. **Regiões ancoradas**: o lugar de cada região vira uma `PlanetCoord`; as posições das
   instâncias continuam relativas ao centro da região (o formato do save do universo não muda).
4. **Converter um mundo plano em planetário** será uma ação explícita (com prévia): o mapa plano
   é colado numa área do planeta (mesma seed, mesmas regiões), sem perder alterações de terreno.
5. **Rotas de viagem** guardadas como pontos planos são recalculadas no planeta (a viagem em
   andamento mantém o progresso proporcional).
