# Plano da Etapa 2 — Gameplay: encarnar, fios e manchetes

Rascunho de projeto (não é especificação; a especificação é `docs/PEDIDO_DIRECAO_v1.md`). Começa só depois da revisão independente da Etapa 1.

## Encarnar (GP-01 a GP-05)
- **Qualquer pessoa viva**: o "Controlar" do painel deixa de depender de `controlavel`; também pelo mapa (pessoas da região escolhida) e de perto (tecla própria, configurável, mirando alguém do universo). Usa `UniverseWorld.switch_to` (salva, troca, recarrega o mundo no corpo novo).
- **HUD**: quem sou, onde estou (região/lugar/Estado) e até 3 ambições.
- **Ambições** (`SocialWeb.ambitions`): da ficha (objetivos da vida), das relações (jura → "vingar-se de X", proteção → "proteger X", amor → "conquistar X"/"casar com X", rival → "vencer X"), dos itens (cobiça → "conseguir Y") — ordenadas por força, mudam com a vida.
- **A IA retoma**: quem você deixa volta a ser NPC com a mesma vida (objetivos, memória, atividade) — teste.
- **Morte de quem você encarna**: definitiva por padrão (regra do universo: "ferido e resgatado"); você volta a ser o **criador**: um olhar sem corpo no mesmo lugar (não é instância, não é alvo, não salva corpo), com o painel J para encarnar outra pessoa. Entrar no Meu Universo sem ninguém encarnado abre como criador.

## Manchetes (GP-06, GP-07)
- Ao entrar: "Enquanto você estava fora" com 3–5 entradas da crônica desde a última visita, pela importância (regras em dados: peso por tipo, mais quem é importante, mais o seu cânone, mais o recente). Cada uma: "ver na crônica", "ir até lá", "encarnar alguém envolvido".

## Fios (GP-08 a GP-11)
- Um fio é uma situação em aberto, derivada do estado (não roteiro): título, envolvidos, lugar, urgência, "o que pode mudar", quem sugerir para encarnar.
- Fontes desta etapa: vingança jurada, rivais na mesma cidade, artefato largado ou cobiçado, viagem/perseguição com motivo, aprendiz sem mestre / mestre sumido, Estados (eleição, golpe, guerra), acontecimentos agendados.
- Ciclo: aberto → resolvido (quando a crônica registra o desfecho entre os envolvidos — por você ou pelos NPCs) ou expirado (sem mudança por muito tempo). Guardados em `state.data.fios` com o desfecho.
- Painel "Fios" com filtros "do meu personagem", "perto de mim", "do meu cânone"; escolher sugere quem encarnar e leva até lá.
- O que acontece no corpo vira social: derrotas ao vivo entre gente do universo viram duelo/vingança na crônica e mexem nos sentimentos (ponte `bus.defeated` → `SocialWeb`).

## Diretor (GP-12, GP-13)
- F7 já grava no planeta desde a 0.8.8: conferir e testar no Meu Universo.
- "Assistir" um fio: ir até lá como criador (sem corpo), com a câmera livre do espectador.

## Aceite
Universo com ≥ 3 regiões; ler as manchetes; escolher um fio; encarnar um envolvido sugerido; chegar ao lugar e resolver (ou piorar); trocar de pessoa; passar 1 mês; ver nas manchetes a consequência. Teste automatizado com seed fixa + capturas 1366×768.
