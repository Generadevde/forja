# FORJA — Estado do projeto

Atualizado em 07/12/2026 • versão 0.2.9 • Godot 4.7.2

## Repositório e atualização
Código em **github.com/Generadevde/forja** (branch `main`). No menu, **⟳** procura a versão nova (`versao.json`), baixa, guarda cópia de segurança, instala e reinicia. Só acessa a internet quando o botão é apertado.

## Onde estamos
**Fases 1 e 2 entregues** (operações novas, dez arquétipos só em dados, IA genérica por dicas, confrontos ricos, arquétipos gerados, **editor de grafo avançado com bancada** e **troca de teclas**) **+ fundações da Forja de Eventos (cap. 30)**. Erros e pendências ficam em `PROBLEMAS.md`.

### Funciona (com teste automatizado — 119 testes, 2289 verificações, 0 falhas)
- Tudo da Fase 1 (biblioteca, escrita atômica, propriedades, linguagem de fenômenos, combate, snapshot, procedural de confrontos, critérios de aceitação 1–4).
- **24 operações novas** no catálogo (72 tipos de nó): estados do universo, campos (atrair, repelir, direcional, tempo, estado), portais com transformação de coordenadas, telecinese (agarrar/arremessar ao ponto mirado), investida com varredura contínua, teleporte, invocações vinculadas, sacrifício, transformação com preservação de frações, cópia de poder sem recursão, troca de poder, voltar no tempo (escopo restrito), cura, dreno, passivos por intervalo, reações a dano e derrota, memória local do poder.
- **Dez arquétipos do cap. 11 só em dados**, cada um com ≥3 aplicações e efeito real testado; lacunas em `docs/LACUNAS.md`.
- **IA genérica**: lê `papel/alcance/alvo/quando/segurar/peso` dos grafos e joga qualquer arquétipo (cada um usa ≥2 verbos e causa dano em IA×IA). Revide, rivalidades, comportamento civil/protetor/oportunista.
- **Procedural Fase 2**: moldes de arquétipo (variações + enxertos entre arquétipos), estruturas emboscada / torneio / chefe em fases (fases do chefe rodam no motor de eventos), aliados com papel (protetor, apoio, atacante); 10 seeds consecutivas válidas com engajamento simulado.
- **Forja de Eventos — fundações**: tipo `evento` na biblioteca; diretor com gatilhos (manual, tempo, data, chegada, morte, destruição, propriedade/condição, evento consequente), etapas com ramos e paralelas, objetivos, desfechos emergentes ou por tempo, ações (surgir, anunciar, fala, clima, fenômeno, câmera, música, tremor, dano de área, modificar, estado, transformar, curar, variável, reação, relação, equipe, encerrar, disparar evento, partir, lei); estado persistente do universo (cronologia, memórias, mortes, desaparecimentos, transformações, locais com reconstrução, relações, variáveis, leis, agendados); nível resumido para escalas grandes; gerador de eventos (chegada, invasão) e surpresas.
- **Editor de grafo avançado**: modelo que edita o mesmo JSON (ida e volta de todos os grafos base sem mudar a IR), ligações com checagem de tipo, desfazer/refazer, erros e avisos por nó, salvar cópia; bancada de teste roda o grafo num mundo descartável e devolve o trace e o efeito (dano, estados, campos, energia).
- **Teclas configuráveis**: padrão + trocas, conflitos, aplicação no InputMap.
- **Regras do universo editáveis**: leis gerais, propriedades padrão e estados (modificadores, dano por segundo com penetração, impedimentos, cancelamentos, pilhas que viram outro estado), com validação; o universo salvo vale no mundo.
- **Atualizador** (partes que decidem o que é escrito): versões, caminhos seguros (nada fora da pasta, nada em .git/.godot), instalação com cópia de segurança, desfazer, recusa de pacote que não seja a FORJA.
- **Itens — Etapa A** (cap. 32): tipo `item`, exemplares com id único e estado único, corpo físico que compartilha as propriedades do exemplar, pegar (alcance e carga pela força), soltar, arremessar (dano no impacto), consumir (mesmas ações dos acontecimentos), entregar, quebra, história do exemplar, quem sai de cena deixa cair, snapshot. 400 operações aleatórias sem duplicar nem perder itens.
- **Itens — Etapa B** (cap. 32): equipamentos por região do corpo (anatomia da definição ou padrão humanoide; objeto sem anatomia não equipa), bônus com fonte `item:<uid>` (25 ciclos de equipar/tirar = um bônus só), inventário configurável (espaços, peso, volume, dimensional, ilimitado, nenhum; mochila equipada soma), recipientes (sem guardar em si mesmo nem ciclos, massa com conteúdo, destruído derrama, aninhamento sobrevive ao salvar), espada no combate (dano, alcance, tipo de dano, desgaste até quebrar), escudo (bloqueia só pela frente, se gasta, quebra e sai da mão), tela de inventário que só chama o ItemSystem. **Caso A**: a armadura do Vilg é um item (`itens_iniciais`); conta perto dele no chão, carregada, equipada ou guardada; levada para longe ou destruída, ele não volta; o vínculo sobrevive a salvar e carregar sem criar outra armadura.
- **Itens — Etapa C** (cap. 32): poderes concedidos por item (na mão, equipado ou carregado) com a reserva do PRÓPRIO item (ou de quem segura); o poder é do exemplar e acompanha o item ao trocar de mãos, sem duplicar em 30 ciclos e sobrevivendo a salvar/carregar; 17 gatilhos de item sobre as ações dos acontecimentos, com condição E/OU/NÃO, recarga e limite de usos; vínculo (personagem/etiqueta) com recusar/soltar/ferir; indestrutível; retorno ao dono; "ao_portador_cair" roda antes da queda (amuleto salva uma vez). Novas ações (acionar_poder, ajustar, reviver, quebrar_item) e condições (item_estado, item_propriedade, perto, papel_tem). **Oficina de Objetos**: modelo puro (`ObjectModel`) testado — peças, encaixe, grupos, simetria, apoiar no chão, pontos funcionais, propriedades inventadas, uso, poderes, gatilhos, regras, validação em português, desfazer/refazer; todos os itens base fazem ida e volta sem perder dados; item feito só pela oficina funciona no mundo. Corpo por peças (`PieceBuilder`) é o mesmo no jogo e na oficina.
- **Evolução — Etapa D** (cap. 32): `EvolutionSystem` só age em quem tem "evolucao" (nada imposto; universo pode desligar). Progresso → curva → UM modificador rastreável por propriedade (`evolucao:<chave>`), limitado pelo potencial; nove curvas finitas até 10¹²; maestria por poder multiplica só os parâmetros expostos dos aspectos escolhidos (o grafo não muda); regras gatilho→filtro→condição→resultados com intervalo, usos, retorno decrescente e deduplicação por impacto; 19 gatilhos; resultados evoluir, maestria, ganhar/perder poder, mudar potencial, desbloquear aplicação (também usáveis em acontecimentos); resistência por tipo de dano; treino acelerado com fadiga, dificuldade, afinidade, lugar e risco; dias com regressão e envelhecimento; tudo salva e carrega sem duplicar. Casos B (Jhon), C (Lâmina faminta), D (Tavi, até a bancada de 10 e 100 anos) e E (Casca adaptativa) com testes. **Oficina de Evolução** (`EvolutionModel` testado + tela com gráfico e bancada).
- **NPCs autônomos — Etapa E** (cap. 32, parte IV): `NpcLife` só para quem tem "vida" (objetivos, personalidade, percepção). Escolha por utilidade (descansar, treinar, treinar com mestre, buscar item, proteger, explorar) traduzida nas MESMAS intenções do jogador; ameaça perto → a IA de combate assume. Percepção sem onisciência (itens e lugares só quando vistos). Treino visível no lugar (golpes reais no saco), sessões em minutos de vida por segundo (regra do universo). Itens: pega arma vista e empunha, equipa equipáveis, usa cura ferido (também em combate). Mestre e aprendiz: técnica marcial e maestria só de poderes que o aprendiz já tem; técnicas descobertas pelo mestre são ensinadas; recusa por disposição (vale um dia). Aprender observando golpes de quem tem mais técnica. Crônica e versões comparáveis por personagem, salvas no instante.
- **Fundação da usabilidade** (cap. 31): ajuda gerada dos dados (todo nó, ação, condição, gatilho, estado, propriedade, lei e tela), exemplos de ações/condições que passam na validação, busca por nome e finalidade com sinônimos, "como corrigir" para as mensagens dos validadores.
- **Formulário de acontecimentos**: modelo que valida referências (papéis, etapas, desfechos, vocabulário do motor, participantes na biblioteca); evento feito no formulário roda no diretor.
- **Cenário de validação** (cap. 30.11): "A Chegada do Devorador" em Varn — roda do presságio ao desfecho, civis reagem, heróis decidem, Vilg se aproveita, e o resultado fica gravado.

### Funciona (verificado por captura de tela, sem teste automatizado)
- Menu Jogar → **Acontecimentos** (Viver / Assistir / Surpreenda-me / cronologia do universo / passar dias).
- Arena: campos, portais, estados, telecinese e efeitos das operações novas visíveis; letreiros, falas, fenômeno no céu, câmera olhando a chegada; visual refeito ao transformar; G troca de poder; F6 dispara acontecimento surpresa onde você está.
- Bioma **cidade** (prédios e casas com abrigos).
- Criar → **Editor de grafo avançado** (paleta, nós coloridos por tipo, inspetor, bancada com passo a passo que destaca e centraliza o nó executado); Forja de Poderes → verbo → "Abrir no editor de grafo" e "Grafo do verbo".
- Laboratório com espada, poção, cristal, escudo, mochila e baú: **E** pega, **Z** solta, **T** arremessa, **U** usa, **I** abre o inventário (cabe em 1366×768 e 1280×720); armadura de tronco e mochila aparecem no corpo; linha de itens em duas linhas na HUD.
- Criar → **Oficina de Objetos**: palco com vistas, pessoa de 1,8 m, caixa de colisão (com rotação), luz neutra/cinema, escolher peça clicando; abas sem JSON (especialista mostra o JSON); ▶ Testar no Laboratório com volta pela pausa. Capturas em 1366×768 e 1280×720.
- Criar → **Oficina de Evolução**: lista de propriedades fixas/evolutivas, gráfico da curva ao vivo, maestria com controles por aspecto, regras por formulário (modo simples com montador), bancada com rotina, horizonte (30 dias–100 anos), semente e gráfico no tempo. Pausa da arena: Treinar 1 h.
- Laboratório com **companhia de vida própria** (Tavi treina no saco, descansa, procura o Jhon como mestre); **Crônica (K)** com cronologia e versões.
- Configurações → **Teclas** e **Modo de edição** (simples/avançado/especialista).
- **F1 / Ajuda** no menu, no editor de grafo, na Forja de Eventos e nas Regras do universo: central com busca por finalidade, exemplos copiáveis e "abrir exemplo"; busca na paleta de nós; modo simples mostra só nós essenciais e etapas resumidas; especialista mostra o JSON.
- Criar → **Regras do universo** (com "Usar nas partidas") e Criar → **Forja de Eventos** (Geral, Participantes, Etapas, Desfechos; Viver/Assistir sem salvar).

### NÃO verificado aqui (precisa da sua máquina)
- Desempenho na Radeon 680M (renderizador Mobile) → `tools/benchmark.sh`.
- Clima dos eventos usa ajustes de ambiente; no renderizador de compatibilidade (o das capturas daqui) o escurecimento quase não aparece — conferir no Mobile.
- Sensação de controle real, exportação para executável.
- Medição daqui: simulação headless com 40 combatentes IA → passo p50 ≈ 5,8 ms, p99 ≈ 9,4 ms (subiu de 3,4 ms com a camada genérica da IA e os eventos; ainda dentro de 16 ms). Cenário do Devorador: 240 s simulados em ≈ 11 s de CPU.

## Provisório de propósito (cap. 29)
Corpo por peças, animação procedural, VFX de formas simples (anéis, esferas, pilares), letreiros. Tudo atrás da apresentação; trocar não mexe na simulação nem nos dados.

## Bugs e limites conhecidos
Todos em **`PROBLEMAS.md`** (numerados, com gravidade, como reproduzir e ideia de solução).

## Próximo passo
1. **Etapa F** (cap. 32): simulação distante em três níveis, passagem do tempo (horas, dias, anos, até um acontecimento), universo principal persistente com instâncias vivas, descoberta de técnicas, Caso G (guerra pelo artefato); depois tutoriais e otimização (G).
2. Depois do cap. 32: **Anexo mestre de expansão** como referência — matriz em `docs/RASTREABILIDADE_ANEXO.md`; cada parte entra na fase dela (sem antecipar ECO nem refazer combate agora).
2. Atacar os itens médios de `PROBLEMAS.md` (snapshot com efeitos e eventos, desempenho da IA, vazamentos, equilíbrio do Devorador).
3. Formulários por tipo de ação e condição na Forja de Eventos (tira o JSON do caminho).
4. Fase 3: corpo modular com esqueleto (resolve draw calls), animações compartilhadas, VFX/áudio.
