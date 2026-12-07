# FORJA — Estado do projeto

Atualizado em 07/12/2026 • versão 0.2.0 • Godot 4.7.2

## Onde estamos
**Fase 1 entregue. Fase 2 entregue em boa parte** (operações novas, dez arquétipos só em dados, IA genérica por dicas, confrontos ricos e arquétipos gerados) **+ fundações da Forja de Eventos (cap. 30)**. Ficam para a próxima entrega da Fase 2: editor de grafo avançado (GraphEdit) e remapeamento de teclas pela interface.

### Funciona (com teste automatizado — 59 testes, 1073 verificações)
- Tudo da Fase 1 (biblioteca, escrita atômica, propriedades, linguagem de fenômenos, combate, snapshot, procedural de confrontos, critérios de aceitação 1–4).
- **24 operações novas** no catálogo (72 tipos de nó): estados do universo, campos (atrair, repelir, direcional, tempo, estado), portais com transformação de coordenadas, telecinese (agarrar/arremessar ao ponto mirado), investida com varredura contínua, teleporte, invocações vinculadas, sacrifício, transformação com preservação de frações, cópia de poder sem recursão, troca de poder, voltar no tempo (escopo restrito), cura, dreno, passivos por intervalo, reações a dano e derrota, memória local do poder.
- **Dez arquétipos do cap. 11 só em dados**, cada um com ≥3 aplicações e efeito real testado; lacunas em `docs/LACUNAS.md`.
- **IA genérica**: lê `papel/alcance/alvo/quando/segurar/peso` dos grafos e joga qualquer arquétipo (cada um usa ≥2 verbos e causa dano em IA×IA). Revide, rivalidades, comportamento civil/protetor/oportunista.
- **Procedural Fase 2**: moldes de arquétipo (variações + enxertos entre arquétipos), estruturas emboscada / torneio / chefe em fases (fases do chefe rodam no motor de eventos), aliados com papel (protetor, apoio, atacante); 10 seeds consecutivas válidas com engajamento simulado.
- **Forja de Eventos — fundações**: tipo `evento` na biblioteca; diretor com gatilhos (manual, tempo, data, chegada, morte, destruição, propriedade/condição, evento consequente), etapas com ramos e paralelas, objetivos, desfechos emergentes ou por tempo, ações (surgir, anunciar, fala, clima, fenômeno, câmera, música, tremor, dano de área, modificar, estado, transformar, curar, variável, reação, relação, equipe, encerrar, disparar evento, partir, lei); estado persistente do universo (cronologia, memórias, mortes, desaparecimentos, transformações, locais com reconstrução, relações, variáveis, leis, agendados); nível resumido para escalas grandes; gerador de eventos (chegada, invasão) e surpresas.
- **Cenário de validação** (cap. 30.11): "A Chegada do Devorador" em Varn — roda do presságio ao desfecho, civis reagem, heróis decidem, Vilg se aproveita, e o resultado fica gravado.

### Funciona (verificado por captura de tela, sem teste automatizado)
- Menu Jogar → **Acontecimentos** (Viver / Assistir / Surpreenda-me / cronologia do universo / passar dias).
- Arena: campos, portais, estados, telecinese e efeitos das operações novas visíveis; letreiros, falas, fenômeno no céu, câmera olhando a chegada; visual refeito ao transformar; G troca de poder; F6 dispara acontecimento surpresa onde você está.
- Bioma **cidade** (prédios e casas com abrigos).

### NÃO verificado aqui (precisa da sua máquina)
- Desempenho na Radeon 680M (renderizador Mobile) → `tools/benchmark.sh`.
- Clima dos eventos usa ajustes de ambiente; no renderizador de compatibilidade (o das capturas daqui) o escurecimento quase não aparece — conferir no Mobile.
- Sensação de controle real, exportação para executável.
- Medição daqui: simulação headless com 40 combatentes IA → passo p50 ≈ 5,8 ms, p99 ≈ 9,4 ms (subiu de 3,4 ms com a camada genérica da IA e os eventos; ainda dentro de 16 ms). Cenário do Devorador: 240 s simulados em ≈ 11 s de CPU.

## Provisório de propósito (cap. 29)
Corpo por peças, animação procedural, VFX de formas simples (anéis, esferas, pilares), letreiros. Tudo atrás da apresentação; trocar não mexe na simulação nem nos dados.

## Bugs e limites conhecidos
- A IA não usa portais de propósito (abre pares perto do alvo, só).
- Projétil×projétil não colidem; câmera pode entrar em copas; lintel do arco não bloqueia; caixas giradas usam AABB conservadora.
- Música dos eventos aparece só como indicação "♪ tema" (áudio na Fase 3).
- Ataque de esmagamento sem limite de pilhas visuais (anéis empilham).
- Editor de eventos ainda é por dados (JSON / biblioteca); a oficina visual entra nas Fases 5–6 (cap. 30.12).

## Próximo passo
1. Editor de grafo avançado (GraphEdit) sobre o mesmo JSON, com erros nos nós e trace visual — fecha a Fase 2.
2. Remapeamento de teclas pela interface; regras do universo e estados editáveis na interface.
3. Primeiro formulário de eventos (participantes, etapas, desfechos) sobre os mesmos dados.
4. Fase 3: corpo modular com esqueleto (resolve draw calls), animações compartilhadas, VFX/áudio.
