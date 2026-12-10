# FORJA — Roteiro consolidado (ordem por dependência)

Atualizado em 09/12/2026 (versão 0.5.0). Junta TODOS os documentos recebidos numa ordem só,
decidida pelo que cada etapa precisa que já exista — não pela ordem em que os documentos
chegaram. Nenhum documento substitui outro, exceto onde o próprio documento diz (o Anexo VI
substitui os TAMANHOS do Mundo Principal).

Documentos (em `docs/especificacoes/`):

| Sigla | Documento | Seções |
|---|---|---|
| UV | A Era dos Universos Vivos | §00–46, Etapas 0–8 |
| A2 | Anexo II — civilizações, metrópoles, destruição, governos, economia, reputação | §47–68 |
| A3 | Anexo III — organizações e geografia | §69–80 |
| EG | Expansão Gráfica | §81–135, Etapas 0–7 |
| CI | Anexo V — FORJA Cinema | §136–191, Etapas 0–8 |
| PJ | Anexo VI — Projeto Júpiter (planeta do tamanho de Júpiter) | §192–216, Etapas 1–8 |
| P7 | Anexo VII — Forja de Poderes | §217–286 (§232–286 consolidadas pelo criador em 09/12) |
| AU | Anexo VIII — FORJA Audio + diretriz global de controle de qualidade | §287–350, fases A0–A9 |

## Já feito

| Versão | Etapa | O que ficou funcionando |
|---|---|---|
| 0.4.0 | UV 1 | Mundo Principal plano: coordenadas por chunk, terreno por seed, streaming, persistência esparsa, mapa |
| 0.4.1 | EG 1 | Identidade visual: paleta, estilo visual como recurso, palco do menu |
| 0.4.2 | UV 2 (parte 1) | Lugares habitados, construções, regiões ancoradas no mapa, corpo inteiro ↔ dado |
| 0.4.3 | UV 2 (parte 2) | Viagens com rota a pé, duração, motivo e viajante no caminho |
| 0.5.0 | CI 0–1 | Cinema: produção, cenas, timeline, câmeras, enquadramentos, ações reais, falas, textos, luz, busca temporal sem repetir lógica, vídeo real exportado |

## Mudança de direção pedida pelo criador (10/12/2026)
Antes de seguir o roteiro: (1) **Meu Universo** — universo vivo e Mundo Principal numa coisa só (feito na 0.8.7); (2) **Nova história** — caminho guiado no Início (feito na 0.8.8); (3) **Vida social e drama** — sentimentos entre pessoas, memória e rumores, desejos sociais (romance, ciúme, traição, vingança), narrador que procura situações e biografia viva (feito na 0.9.0); em seguida surgimento de heróis e vilões e família e gerações (0.9.1), conversa com NPCs por falas prontas e "enquanto você estava fora" (0.9.2), grupos com agenda e mão invisível do criador (0.9.3) — pedidos A–J. Depois o roteiro continua de onde parou (Forja de Organizações, Oficina de Governos…).

## Ordem daqui para a frente

1. **PJ 1 — fundação matemática do planeta.** Coordenadas de alta precisão (inteiros de 64 bits
   por chunk + metros locais), esfera de 6 faces (cube sphere) com quadtree, conversão
   face↔direção↔latitude/longitude, distância geodésica, referencial local (para cima = direção
   radial), gravidade radial configurável, origem flutuante. *Por que primeiro:* o Anexo VI troca
   o chão de tudo o que vem depois (simulação hierárquica, cidades, civilizações, viagens em
   escala). Construir isso no mundo plano e migrar depois seria fazer duas vezes.
2. **PJ 2 — representação planetária.** Malha global com LOD por quadtree, continentes, oceanos e
   clima macro por funções determinísticas na esfera, mapa/globo com zoom.
3. **PJ 3 — superfície jogável na esfera.** Chunks de 256 m sobre a face, terreno, colisão,
   personagens com "para cima" local, streaming e origem flutuante no `SimWorld`; o mundo plano
   atual continua como formato opcional (arenas, dimensões, mapas locais) e os universos
   existentes não são apagados (plano de migração).
4. **PJ 4 + UV 2 (escala) — viagens planetárias.** Rotas geodésicas e grafo regional por cima do
   A* local que já existe, voo e altitudes, velocidades extremas sem carregar todo o caminho,
   viajantes intercontinentais acompanháveis no mapa.
4b. **Áudio A0–A2 (respostas 7.4 e 10.1)** — fundação feita na 0.7.2; clima básico, dia/noite e som de ambiente na 0.7.3 — auditoria, eventos sonoros (que existem sem tocar e que os NPCs ouvem), mixer com buses, áudio espacial com origem flutuante, materiais e passos; clima básico junto (resposta 5.8). Pequenos sons de feedback podem entrar antes.
5. **UV 3 — simulação hierárquica** (parte 1 na 0.7.5: níveis 0–2, população agregada, indicadores). Níveis 0–5 do §201 (física local → região → continente →
   planeta → universo) com uma fonte de verdade por entidade; população agregada.
6. **EG 2 — personagens e materiais.** Esqueleto/anatomia por identificadores, expressões,
   materiais compartilhados (resolve também as draw calls dos corpos por peças, P-062/P-075).
7. **EG 3 — infraestrutura de VFX e áudio base.** Camadas de efeito, curvas, barramentos de áudio.
8. **CI 2 — direção de personagens** (feito na 0.7.7: expressões, poses, objetos, voo, fala com emoção). Poses e expressões (precisa do EG 2), animações com
   quadros-chave, diálogo completo, objetos, troca de controladores por canal.
9. **CI 3 — diretor automático** (feito na 0.7.8). Avaliação de planos, estilos (anime, épico, drama,
   documentário, trailer, técnico), direção de batalhas sem mudar o resultado.
10. **CI 4 — gravação e replay** (feito na 0.8.0, arenas). Estados, ações, checkpoints, câmeras alternativas; precisa das
    coordenadas do PJ (o replay sobrevive à mudança de origem).
11. **UV 4 + A2 + A3 + PJ 5 — civilizações, organizações, metrópoles.** Governos, economia,
    diplomacia, população coletiva, geração urbana hierárquica e megacidades na esfera.
    Feito: cidades e metrópoles (0.8.1), dano e moradores (0.8.2), Estados e governos (0.8.3),
    interiores visitáveis (0.8.5), organizações parte 1 (0.8.6). Falta: Forja de Organizações
    (editor), Oficina de Governos, móveis e gente dentro dos prédios.
12. **EG 4–5 — oficinas visuais e mundo cinematográfico** (precisa das cidades e do planeta).
13. **UV 5 + A2 (reputação, notícias, leis) + PJ 6 — universo emergente.** Acontecimentos
    emergentes, reputação e legado, descobertas, guerras, conhecimento que se espalha com a
    distância.
14. **PJ 7 + A2 §49–51 + EG 6 — destruição em escala e fenômenos extraordinários.** Operações
    espaciais hierárquicas (máscaras, estados de destruição) que valem quando a região é visitada.
15. **CI 5–7 — produção audiovisual, roteiro e integração com universos vivos.** Áudio, vozes,
    legendas em várias línguas, storyboard, roteiro → cena, documentários e reconstituições a
    partir da crônica (precisam do áudio do EG 3 e dos acontecimentos do item 13).
16. **UV 6–7 — modos de jogo completos e expansão de escala** (dimensões, outros mundos).
17. **Refinamento (UV 8, EG 7, CI 8, PJ 8).** Otimização, benchmarks na máquina real,
    usabilidade, biblioteca.
18. **Revisão final pedida.** Reler tudo, caçar bugs, testar poderes "fora da base comum"
    inspirados em quadrinhos (com nomes genéricos: intangibilidade, mudança de tamanho, absorção
    de poder, duplicação, controle mental, probabilidade, etc.), registrar lacunas.

## Regras que valem em todas as etapas
Sem rede, conta ou telemetria por padrão; nada de resultado de teste inventado nem desempenho
afirmado a partir das medições daqui (llvmpipe/headless); não alterar o cânone autoral (Jhon
Black, Vilg Bronze) nem inventar o das 7 Esferas; cada etapa entrega algo usável e testado;
documentação (estado, decisões, problemas, testes, rastreabilidade) atualizada a cada versão.
