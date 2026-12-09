# Projeto Júpiter (Anexo VI, §192–216) — matriz e plano de migração

Atualizado na versão 0.5.2. Estados: **F** feito e testado • **P** parcial • **A** ausente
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
| 195 | Coordenadas de alta precisão (face, chunk em 64 bits, local, altitude), origem flutuante preservando corpos, velocidades e câmeras | `PlanetCoord`, `LocalFrame.rebase_transform/maybe_rebase` | P (aplicar no `SimWorld`, projéteis, campos, portais, câmera e replays: etapa 3 / Cinema 4) | 1, 3 | test_coordenadas_milimetricas_em_qualquer_lugar, test_origem_flutuante_preserva_tudo |
| 196 | Curvatura, "para cima" local, gravidade radial com valor das regras, regiões de gravidade diferente | `LocalFrame.up_at/gravity_at` | P (o `MotionController` ainda usa −Y; regiões especiais: etapa 7) | 1, 3 | test_referencial_local_e_gravidade_radial |
| 197 | Gerador planetário determinístico em camadas, sem gerar o local para achar continentes | `PlanetGenerator`: agrupamento planetário → continentes (mar calibrado pela proporção de oceanos) → cordilheiras nas bordas de placas → colinas → vulcões → clima (latitude, altitude, litoral) → biomas; função da direção, sem costura entre faces | P (hidrografia, geologia, recursos, fenômenos, civilizações: etapas 3–7) | 2 | test_planeta_geografia |
| 198 | Diversidade geográfica colossal | 319 massas de terra (114 continentes com mais de ~9 milhões de km²), oceanos maiores que a Terra, relevo de −11 km a +10 km, 10 biomas | P (cavernas, mares subterrâneos, continentes suspensos, regiões especiais: etapa 7) | 2 | test_oceanos_continentes_e_relevo |
| 199–200 | Civilizações, megacidades | — | A | 5 | — |
| 201 | Simulação multiescala (níveis 0–5) | níveis A/C atuais (corpo inteiro × dado) | A (no planeta) | UV 3 | — |
| 202 | Streaming adaptativo com orçamentos | `ChunkStreamer` do mundo plano (camadas, histerese, orçamento) | A (no planeta) | 3 | — |
| 203–204 | Altitudes e velocidades extremas | — | A | 4 | — |
| 205 | Viagens autônomas planetárias | viagens a pé com rota e motivo no mundo plano (0.4.3); `PlanetMath.slerp` para rotas geodésicas | P | 4 | test_viagens |
| 206 | Destruição em escala | — | A | 7 | — |
| 207 | Mapa planetário interativo | `GlobeView` (malhas por nó da quadtree em threads, troca sem buracos, normais sem linha entre malhas) + tela "Mapa planetário": zoom planeta → continente → região → território → local, camadas biomas/relevo/temperatura/umidade/oceanos, ponto escolhido (lat/lon, face, chunk, elevação, bioma, clima), medir distância | P (camadas de civilizações, personagens, rotas, chunks ativos; agrupamento de marcadores: etapas 4–6) | 2 | test_malhas_do_globo_sem_frestas, capturas `planeta` |
| 208 | Persistência esparsa | `PlanetCoord.to_dict`, chaves de chunk de 64 bits; `WorldStore` esparso do mundo plano | P | 3 | test_coordenadas (JSON) |
| 209–210 | História e Cinema planetários | — | A | 6, 8 | — |
| 211 | Memória não proporcional à área | nada é alocado por chunk; quadtree inteira em 444 nós com detalhe de chunk sob o olho | P | 1+ | test_quadtree (444 folhas) |
| 212 | Painel de depuração planetária | F4 do mundo plano | A (no planeta) | 3 | — |
| 213 | Testes de aceitação planetária | itens 1, 12, 13, 23 (na matemática) e volta ao planeta em passos de 10 km | P | 1–8 | test_volta_ao_redor_do_planeta |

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
