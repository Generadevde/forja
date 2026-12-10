# Rastreabilidade — Parte 3: vida social, drama e surgimento de heróis e vilões

> **Substituído** pelo pedido de direção v1: veja `docs/RASTREABILIDADE_DIRECAO.md` (códigos VS, NR, SH, MI, FG, BV). Este arquivo fica como histórico.

Pedido do criador em 10/12/2026 (itens A–J e dois critérios de aceite). Estado de cada item.

| Item | Pedido | Onde | Estado | Teste |
|---|---|---|---|---|
| A | Sentimentos que sobem e descem (afeto, atração, confiança, ressentimento, admiração), por acontecimentos (salvar, trair, matar parente, treinar junto, perder duelo, morar na mesma cidade); memória de quem fez o quê; rumores entre pessoas e regiões | `runtime/social/social_web.gd` (`change`, `_apply_event`, `_live_together`, `remember`, `rumor`/`hear`/`_spread_rumors`), `content/procgen/drama.json` | feito (0.9.0) | test_vida_social: sentimentos, rumores |
| B | Desejos sociais na utilidade: aproximar-se, cortejar, casar, proteger quem ama, vingar-se, conspirar, trair por ambição, reconciliar | `SocialWeb.desires`/`act` (aproximar-se = `_pick_company`) | feito em dados (0.9.0); ao vivo no corpo: P-186 | test_um_ano_de_drama |
| C | Narrador: triângulo, aprendiz que descobre segredo do mestre, rivais na mesma cidade, ressentimento + chance de poder; ritmo calmo/normal/novela | `SocialWeb._narrator`/`_situation`, regra `frequencia` (aba Drama) | feito (0.9.0) menos "ressentimento + chance de poder" (vem com D) | test_ritmo_calmo_e_novela |
| D | Gente comum ganha poder sozinha; herói ou vilão pela história; origem GERADO; promover/apagar/proibir; aparece no Meu Universo com corpo, casa e objetivos | — | 0.9.1 | — |
| E | Conversa com qualquer NPC por falas prontas com escolhas (perguntar, pedir ajuda, prometer, ameaçar, cortejar, recrutar, trair) | — | 0.9.2 | — |
| F | Família e gerações: filhos herdam traços, às vezes poder, e as relações (rancores); morte com herdeiro, legado e artefatos | herdeiro e herança feitos (`kill`, `heir_of`, `_legacy`, 0.9.0); filhos 0.9.1 | parcial | — |
| G | Biografia viva: feitos se preenchem sozinhos | `SocialWeb.deed`/`deeds`, aba Personagens | feito (0.9.0) | test_um_ano_de_drama |
| H | "Enquanto você estava fora": 3–5 histórias mais importantes com "ver na crônica" e "ir até lá" | peso nas entradas da crônica (0.9.0); tela 0.9.2 | parcial | — |
| I | Grupos com agenda: ordens, cultos, gangues, guildas com líder, membros, objetivo, rivais e segredos; recrutam, racham, conspiram | — | 0.9.3 | — |
| J | Mão invisível: deixar artefato, espalhar rumor, revelar segredo, provocar encontro, despertar dom; o poder muda quem o recebe; rumores de artefatos atraem gente de longe; filtro "minhas intervenções" | revelar segredo (`reveal`) e rumores existem (0.9.0) | 0.9.1–0.9.3 | — |

Critérios de aceite:
1. Universo com uma cidade de gente comum e heróis, 1 ano: romance ✔, rivalidade que virou vingança ✔ (0.9.0), herói ou vilão novo com origem explicada que se encontra andando no planeta (0.9.1).
2. Em 1 ano, uma história em que você participou por conversa (recrutou, prometeu ou traiu) aparece na crônica com consequência (0.9.2).
3. Arma com poder largada numa vila: quem achou, quem disputou, como o portador mudou, quem veio de longe (0.9.1).
