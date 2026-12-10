# FORJA Cinema — auditoria e matriz de rastreabilidade (Anexo V, §136–191)

Atualizado na versão 0.5.0. Estados: **F** feito e testado • **P** parcial • **A** ausente
(etapa futura) • **D** depende de outra expansão.

## Auditoria (§136) — o que o código tinha antes do Cinema

| Sistema | Achado no código | Como o Cinema usa |
|---|---|---|
| EventDirector / EventPresenter | Ações de câmera, fala, música (só indicação: não há áudio), tremor, fenômeno, letreiro. Disparadas por gatilhos e etapas, não endereçáveis no tempo | Não serve como timeline (não dá para buscar um instante). Integração prevista na CI 7 (acontecimento → reconstituição) |
| CameraRig | Câmera de jogo (terceira pessoa, mira, tremor) | O Cinema tem câmera própria guiada pela timeline; o tremor do VFX continua possível |
| Animação | Procedural no `ActorVisual` (andar, golpe, ar), sem esqueleto, poses nem expressões | Atores animam pelo mesmo visual; poses/expressões dependem da EG 2 |
| Áudio | Não existe ("áudio ainda não existe na Forja") | Vídeos saem com trilha de áudio silenciosa; música/vozes dependem da EG 3 |
| Snapshots | `SimWorld.to_snapshot/from_snapshot` (sem mapeamento estável de ids de ator) | Busca para trás = remontar do começo e simular; amostras de pose para arrastar o cursor |
| ControlIntent / MotionController / PowerVM / CombatResolver / CombatAI | Mesmas intenções para jogador e IA | Ações de ator viram `ControlIntent`; poder e golpe passam pelos sistemas reais; IA de combate de verdade por clipe |
| VisualRegistry / PieceBuilder / VfxRuntime | Visuais do jogo | O palco usa os mesmos (sem números de dano) |
| Biblioteca / persistência | Tipos versionados, escrita atômica, origem | Produção é o tipo `cinematica` (pasta `cinema/`), com elenco congelado |
| Movie Maker (Godot 4.7.2) | Testado aqui: AVI (MJPEG + PCM), OGV (Theora + Vorbis) e PNG + WAV nativos; `--resolution` é ignorado no modo filme | Resolução por sobreposição de projeto que vale SÓ no modo filme (`window_*_override.movie` em `user://forja/cinema/janela_render.cfg`) |

## Matriz

| § | Requisito | Sistema | Estado | Etapa | Teste / evidência |
|---|---|---|---|---|---|
| 137 | Oficina própria; acesso pelo menu Criar e pela Biblioteca | `editors/cinema_studio.gd`, `scenes/cinema.tscn` | P (menu de pausa, universo vivo, Forja de Eventos e Laboratório: CI 4/7) | 1 | captura `cinema` |
| 138 | Diretor manual | trilhas de ator, câmera, fala, texto, luz | F | 1–2 | test_cinema |
| 138 | Diretor automático, gravação de gameplay, documentário, roteiro | — | A | 3, 4, 7, 6 | — |
| 139 | Fluxo simples com assistentes | apresentação, conversa, poder, batalha, cena vazia | P (faltam transformação, vilão, destruição, emocional, trailer, viagem, documentário) | 1–6 | test_cinema |
| 140 | Hierarquia projeto → cenas; reorganizar, duplicar | `CinemaModel` (episódios/sequências ainda não) | P | 1 | test_cinema |
| 141 | Isolamento do cânone; contextos | laboratório isolado (cópias congeladas); outros contextos marcados como futuros | P | 1 / 7 | test_elenco_congelado_e_canone_intocado |
| 142 | Interface: viewport, painéis, timeline, barra; 1366×768; painéis redimensionáveis | estúdio com splits | P (prévia em tela cheia e manipuladores 3D: CI 2) | 1 | captura `cinema` 1366×768 |
| 143 | Timeline: trilhas, clipes, mover, redimensionar, dividir, duplicar, travar, silenciar, isolar, encaixar, marcadores, zoom, desfazer/refazer | `CinemaModel` + `CinemaTimelineView` | P (agrupar, copiar/colar entre cenas, multisseleção: CI 2) | 1 | test_edicao_de_clipes |
| 144 | Reprodução, busca, câmera lenta; avaliável × dependente de estado; nada roda duas vezes | `CinemaTimeline` (avaliável) + `CinemaPlayback` (passo fixo, remontar, amostras) | F | 1 | test_busca_temporal_nao_repete_logica, test_palco |
| 145 | Comandos de alto nível pelo ControlIntent | 0.7.7: + pegar objeto, soltar, entregar (ItemSystem, os mesmos atos do jogador, com falha registrada), voar até (voo de verdade, só quem tem a capacidade); posicionar, caminhar, correr, virar, saltar, aguardar, poder, golpear, IA de combate | P (sentar em objeto, abraçar, transformar: depende de cenário/poder) | 1–2 | test_cinema, test_cinema_direcao |
| 146 | Troca de controlador preservando estado; canais | canais movimento/poder/controle | P | 1–2 | test_poder_e_troca_de_controle |
| 147–149 | Poses, expressões, quadros-chave de ossos, gravação de atuação | 0.7.7: clipes de expressão (11 emoções) e de pose/gesto (sentar, ajoelhar, braços cruzados, apontar, acenar, punho erguido, mãos na cabeça, heroica, reverência, guarda), avaliáveis em qualquer instante (`visual_at`), sobre o corpo com esqueleto do EG 2; sem quadros-chave de ossos nem gravação de atuação | P | 2, 4 | test_cinema_direcao |
| 150 | Várias câmeras, trajetória, FOV | trilhas de câmera com chaves e alvo-ator | P (DOF, vibração, colisão de câmera: CI 3) | 1 | test_interpolacao_e_camera |
| 151 | Enquadramentos pelo tamanho real (sem presumir cabeça humana) | `CinemaModel.frame_key` (10 presets) | F | 1 | test_enquadramento_le_o_tamanho |
| 152 | Diretor automático: lê a cena e escolhe planos | 0.7.8: `AutoDirector` lê a cena GRAVADA (poses amostradas + momentos: abertura, primeiro contato, preparação de poder, golpe, feixe, explosão, teleporte, vantagem, queda, retorno) e, trecho a trecho, dá pontos a ~70 câmeras candidatas (7 planos × 2 lados do eixo × 5 ângulos): clareza para o momento, estilo, composição, regra dos 180°, repetição, obstáculos (colisões, rochas da borda, decoração, barranco), corpos na frente, assunto longe demais ou colado na lente — durante o plano INTEIRO, não só no começo; perdeu o assunto, corta onde ele se perde. Gera trilhas de câmera e cortes comuns (editáveis) + registro com motivo e alternativas | P (câmera lenta, vibração, trajetórias de grua: CI 3+) | 3 | test_cinema_auto (5 testes) |
| 153 | Estilos editáveis e misturáveis | 6 estilos (anime, épico, drama, documentário, trailer, técnico) com duração mínima/máxima, limiar de momento, antecipação do corte, rigor do eixo, aproximação lenta, ritmo crescente e pesos por plano; `mix()` mistura com pesos; painel "Direção automática" no estúdio (estilo + misturar com + %) | F | 3 | test_mistura_de_estilos |
| 154 | Batalhas dirigidas / versões da mesma luta | a luta é de verdade (IA, PowerVM, resolvedor) e a direção não a muda: a mesma cena dirigida em estilos diferentes = versões diferentes da mesma luta; gerar de novo troca a direção anterior (não acumula) | F | 3 | test_a_luta_nao_muda_com_a_direcao; vídeo `demo3` anime × épico |
| 155 | Poder real dentro da cena | clipe "usar poder" (PowerVM, energia real) | P (manifestação só visual: CI 2) | 1 | test_desaparecer_e_poder_que_nao_existe |
| 156–158 | Coreografia, transformações, destruição dirigida | — | A | 2, 7 | — |
| 159 | Diálogos | falas com quem fala/para quem, olhar; 0.7.7: emoção e gesto durante a fala | P (vozes: CI 5) | 1–2 | test_cinema_direcao |
| 160–161 | Vozes, sincronização labial | — | D (EG 3 áudio) | 5 | — |
| 162–164 | Roteiro, storyboard, assistente local | — | A | 6 | — |
| 165 | Gravação estruturada (três níveis) | 0.8.0: `ReplayRecorder` grava ESTADOS (corpo: posição, frente, velocidade, chão, estado, voo, golpe, dor, investida, integridade, segurando, canal; massas; feixes; campos), acontecimentos (efeitos, sons, derrotas, retornos, formas, estados, entradas e saídas), cenário, cópia das definições, relógio e versão. Histórico compacto = Crônica (já existia); gravação audiovisual direta = exportação do Cinema. Batalha distante resolvida em blocos NÃO tem replay (nada é inventado) | P (itens nas mãos, confrontos de feixes, mundo aberto/planeta: P-165) | 4 | test_cinema_replay |
| 166 | Arquitetura do replay | híbrida: instantâneo inicial + periódicos (`to_snapshot`), amostras incrementais com chave a cada 1 s, acontecimentos, interpolação, metadados de versão, ids estáveis; o Cinema NÃO roda a simulação de novo (bonecos); avisos de versão/definição que mudou ou sumiu (toca com a cópia gravada); formato mais novo é recusado; compressão ZSTD; 4 qualidades (econômica 10/s … cinematográfica 60/s) | F | 4 | test_replay_no_cinema_repete_sem_simular, test_avisa_quando_o_conteudo_mudou, test_qualidades |
| 167 | Momentos importantes | buffer circular (opcional, desligado por padrão): derrotas, grandes impactos, transformações, confrontos — 6 s antes e 4 s depois; limite de espaço apaga as mais antigas não protegidas; duração máxima; qualidade nas Configurações | P (regiões/personagens monitorados, abrir pela Crônica: CI 7) | 4 | test_buffer_circular_guarda_antes_e_depois, test_guardar_comprimido_limite_e_protecao |
| 168 | Documentários a partir da crônica | — | A | 7 | — |
| 169 | Multidões | — | A (UV 3 população) | 7 | — |
| 170 | Cenários | arenas geradas por bioma (metrópole, ruínas, floresta…), estilo visual do universo | P (mundo principal; interiores das cidades desde 0.8.5) | 1 | captura |
| 171 | Iluminação animada | trilha de luz (sol, cor, ambiente, exposição) | P (presets de fotografia: CI 3) | 1 | test_interpolacao (luz) |
| 172 | Edição temporal | velocidade da prévia; tempo da timeline separado do universo | P | 1–5 | — |
| 173 | Música e mixagem | — | D (EG 3) | 5 | — |
| 174 | Legendas, títulos, SRT | estilos título/legenda/local/créditos; SRT | P (VTT, idiomas: CI 5) | 1 | test_textos_falas_e_legendas |
| 175–176 | Transições, continuidade | corte seco entre cenas | A | 5 | — |
| 177 | Exportação real, instância separada, linha de comando | `CinemaExport` + `scenes/cinema_render.tscn` + `tools/cinema_cli.gd` | F | 1 | demo 888 quadros conferidos (abaixo) |
| 178 | Formatos e qualidade | AVI/OGV/PNG nativos; MP4/WebM só com FFmpeg (dito assim) | F | 1 | ffprobe |
| 179 | Fila, progresso, cancelar, não sobrescrever | progresso por arquivo, cancelar apaga só o arquivo novo, nomes únicos | P (fila de vários trabalhos: CI 5) | 1 | test_avi_inspecionado |
| 180–181 | Perfil de exportação, prévias rascunho/prévia/final | qualidade por trabalho, sem mudar o jogo | P | 1 | — |
| 182 | Biblioteca, versões, autosave, elenco congelado | tipo `cinematica`, revisão, cópia automática a cada 45 s com mudanças | F | 1 | test_producao_na_biblioteca |
| 183 | Pacotes cinematográficos | pacotes da biblioteca já valem para a definição; recursos de áudio/replay: futuros | P | 5 | — |
| 184 | Arquitetura que coordena sem duplicar | PowerVM, CombatResolver, ItemSystem, UniverseSession continuam autoridades | F | — | revisão de código |
| 185 | Templates | 5 assistentes | P | 1–6 | — |
| 186 | Validação com as 7 Esferas | demo com Jhon e Vilg (apresentação, poder, batalha); sem falas nem cânone inventados | P | 1+ | vídeo demo |
| 187 | Aceitação principal (27 passos) | passos 1–19 e 21–27 possíveis (0.8.0: gravar combate na arena com F7, assistir pelo replay, trocar o ângulo); 20 (música) depende da CI 5 | P | 1–5 | — |
| 190 | Proibições | respeitadas: sem outro projeto Godot, sem duplicar poder/combate/inventário, sem nuvem, sem exportação falsa | — | — | — |

## Medição real da exportação (aqui, sem GPU)
`tools/cinema_cli.gd -- demo` com 3 cenas (8 s + 9 s + 20 s), 854×480 a 24 fps, renderizador de
compatibilidade em llvmpipe (software) sob xvfb: **888 quadros (37,0 s) em 196,6 s**, MJPEG
conferido pelo leitor próprio e pelo ffprobe (888 quadros de vídeo, áudio PCM). Isso mede só que o
caminho funciona; a velocidade na Radeon 680M precisa ser medida na sua máquina.
