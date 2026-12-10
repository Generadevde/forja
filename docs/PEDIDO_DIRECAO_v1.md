# FORJA — Pedido de direção: Meu Universo, histórias vivas e gameplay

Dec 10, 2026 · @Joao

## Como usar este documento

Este documento é a especificação da próxima fase do FORJA, escrita para a sessão do Claude que desenvolve o repositório Generadevde/forja. Se os pedidos das "partes 1 a 3" já foram colados antes, este documento os substitui.

Regras de trabalho:

1.  Leia este documento inteiro, PROJECT_STATE.md, ARCHITECTURE.md, DECISIONS.md e PROBLEMAS.md antes de mexer em código.

2.  Copie este documento para docs/PEDIDO_DIRECAO_v1.md e trate-o como especificação. Ele só muda quando eu pedir.

3.  Siga as etapas na ordem. Uma etapa só começa quando a anterior passou no critério de aceite e nos testes.

4.  Cada requisito tem um código (ex.: MU-03). Crie docs/RASTREABILIDADE_DIRECAO.md com uma linha por código: status (feito, parcial, não feito), arquivos e o teste que prova.

5.  Nada é "feito" sem teste automatizado ou captura de tela que mostre o critério. Não invente resultado de teste.

6.  Se algo for inviável ou precisar mudar, não troque em silêncio: registre o motivo em DECISIONS.md e PROBLEMAS.md e cite no relatório.

7.  No fim de cada etapa, um relatório curto em português para mim: o que ficou pronto, o que testar em 5 minutos (passo a passo), o que ficou de fora e por quê. Publique a versão pelo ⟳.

8.  Mantenha as regras atuais: a simulação nunca referencia presentation/ nem editors/; saves e universos antigos continuam abrindo; todos os testes passando; toda tela cabendo em 1366×768.

9.  Máquina de referência: notebook Ryzen 7 7735HS, Radeon 680M integrada, 24 GB de RAM, Linux Mint. Meça o desempenho nela (docs/DESEMPENHO.md).

10. Sem IA de linguagem no jogo: falas e textos da crônica saem de modelos de frase, determinísticos pela seed. IA local fica só como opção futura.

11. Não deixe sistemas pela metade escondidos atrás de menus: cada etapa entrega algo que eu consigo jogar.

## Visão

O FORJA é onde eu chego inspirado por um filme ou uma música e, em meia hora, estou jogando a ideia dentro de um universo que vive sozinho. Não existe "zerar": o objetivo vem das histórias que nascem no universo e das que eu crio.

**Teste do cinema (critério final do projeto):** chego com a ideia de um herói ou vilão e, em até 30 minutos, sem abrir JSON nem pedir código, ele existe, está no universo e eu jogo uma cena com ele.

### Três papéis no mesmo universo

| Papel     | O que eu faço                                                                                                        | Onde                                       |
|-----------|----------------------------------------------------------------------------------------------------------------------|--------------------------------------------|
| Criador   | Crio heróis, vilões, criaturas e artefatos; mexo de forma indireta (mão invisível); passo o tempo; leio as manchetes | Painel do Universo, dentro do Meu Universo |
| Encarnado | Escolho qualquer pessoa viva do universo e vivo a vida dela: ando, converso, recruto, treino, luto, sigo fios        | No planeta, em 3ª pessoa                   |
| Diretor   | Assisto e gravo o que ficou épico                                                                                    | Cinema e modo espectador                   |

Posso trocar de papel a qualquer momento, sem sair do universo.

### Ciclo de uma sessão

Mexer → passar o tempo → ver as manchetes → escolher um fio → encarnar alguém → viver → ver a consequência na crônica → filmar, se ficou épico → mexer de novo.

<img src="./media/image1.png" style="width:6in;height:2.71428in" alt="ciclo da sessão · 6 passos, 3 papéis" />

ciclo da sessão · 6 passos, 3 papéis

O ciclo sempre volta ao criador: cada consequência vira matéria para mexer de novo.

### Exemplo de uma noite

1.  Abro o FORJA e a primeira tela mostra: *"Kael, ferreiro de Varn, achou a Lâmina Faminta e matou o prefeito."*

2.  Escolho entre encarnar o Jhon Black e caçar o Kael, encarnar o próprio Kael e ver como é ser o vilão, ou ficar de criador e espalhar o rumor para ver quem aparece.

3.  Jogo uns 30 minutos; a luta acontece e o resultado vai para a crônica.

4.  Gravo o confronto, passo 6 meses e leio a próxima manchete.

### Princípios

- **Um universo só, contínuo.** Tudo o que acontece nele vale; só o Laboratório e os testes são descartáveis.

- **Nada de "andar, achar bando, bater".** Todo conflito nasce da vida das pessoas: desejos, relações, artefatos, espécies.

- **Meu cânone é protegido.** O que o sistema gera nasce com origem GERADO e só vira AUTORAL se eu promover.

- **Simples primeiro.** Toda tela nova tem modo simples; o especialista mostra o JSON.

## Etapa 1 — Meu Universo

Universo vivo e Mundo Principal viram uma coisa só: **Meu Universo**, que sempre abre no planeta. Os dois já compartilham dados (regiões ancoradas em lugares pelo WorldRegions, moradores que aparecem quando chego perto, viajantes na rota), mas a interface e parte da simulação continuam separadas.

O que está separado hoje, segundo o PROBLEMAS.md:

- Treinos, decisões de partir, disputas e descobertas só correm na tela do Universo (P-126, P-153).

- O personagem que controlo no Mundo Principal é a definição, não a instância do universo (P-119).

- Entrar numa região pelo Universo vivo abre uma arena à parte, e não o lugar no planeta.

- Aprovar técnicas só funciona na tela do Universo (P-104).

### Requisitos

- **MU-01** Uma porta só no menu: "Meu Universo". Escolho o universo no seletor que já existe e entro sempre no planeta. "Universo vivo" e "Mundo Principal" deixam de ser entradas separadas.

- **MU-02** O painel do Universo abre dentro do mundo (tecla livre, configurável, e pela pausa), com tudo o que a tela atual faz: quem está onde, passar o tempo, viajar, pôr personagens e itens, aprovar técnicas, definições que mudaram, variante, realidade alternativa e estilo visual. O mapa (M) e a crônica (K) continuam e ganham atalho no painel.

- **MU-03** Clicar numa região ou lugar, no painel ou no mapa, me leva até ele no planeta: viajando (o tempo passa, pela rota que já existe) ou indo direto, como criador.

- **MU-04** A arena por região deixa de ser o jeito de entrar numa região. Ela continua só no Laboratório, nos testes e como opção "lutar numa arena" para duelos.

- **MU-05** A vida do universo corre enquanto ando no planeta: NpcLife na região carregada e DistantSim nas outras, em blocos. Treinos, partidas, disputas e descobertas acontecem sem abrir o painel (resolve P-126 e P-153).

- **MU-06** Escala de tempo ajustável no Meu Universo: 1:1 em combate e perto de ação, acelerada fora disso (padrão em "Decisões em aberto"). "Passar o tempo" fica no painel e também ao descansar (dormir, acampar).

- **MU-07** O personagem que controlo é sempre uma instância do universo, nunca a definição. O que ele pega, aprende, perde ou sofre vale na história e na crônica (resolve P-119).

- **MU-08** Aprovar técnicas e ver avisos (definição mudou, técnica descoberta) por notificação dentro da partida (resolve P-104).

- **MU-09** Save contínuo: um save por universo com posição, tempo e estado. F5 continua valendo, e ao sair o jogo salva sozinho.

- **MU-10** Migração: universos e mundos que já existem abrem no Meu Universo sem perder personagens, itens, crônica ou posição.

### Critério de aceite

Entro em "Meu Universo", vou pelo mapa até a cidade de uma região, encontro um morador, pego um item dele, passo 1 dia pelo painel, vejo na crônica o que os outros fizeram nesse tempo, salvo, reabro e está tudo igual, sem passar por nenhuma tela separada. Prova: teste automatizado de ponta a ponta e capturas em 1366×768.

## Etapa 2 — Gameplay: encarnar, fios e manchetes

O jogo ganha forma quando eu posso viver a vida de qualquer pessoa do universo, guiado por fios de história que nascem do que está acontecendo. Esta etapa usa só as fontes de conflito que já existem; as etapas 4 e 5 acrescentam as sociais.

### Encarnar

- **GP-01** Posso encarnar qualquer pessoa viva do universo (minha, gerada ou da população com corpo) pelo painel, pelo mapa ou chegando perto e escolhendo "encarnar". Aproveita o viajante "assumível" que já existe.

- **GP-02** Ao encarnar, assumo a instância com inventário, poderes, evolução, relações e memória dela. A HUD mostra quem sou, onde estou e as ambições da pessoa.

- **GP-03** Ao sair do corpo (trocando de pessoa ou voltando a criador), a IA retoma os objetivos dela a partir de onde parei.

- **GP-04** Ambições: cada pessoa mostra até 3 objetivos dela mesma, vindos de NpcLife, da ficha e das relações (ex.: "vingar o pai", "virar o mais forte de Varn", "proteger a irmã"). São opcionais e mudam com a vida.

- **GP-05** A morte é de verdade para a pessoa (uma regra do universo pode mudar isso). Se a pessoa que encarno morre, volto ao papel de criador, a história segue e a crônica registra.

### Manchetes

- **GP-06** Ao entrar no universo, a tela "Enquanto você estava fora" mostra as 3 a 5 histórias mais importantes desde a última visita. Cada uma tem "ver na crônica", "ir até lá" e "encarnar alguém envolvido".

- **GP-07** A importância sai de regras configuráveis: morte de alguém importante, poder ganho, guerra, golpe, artefato achado, depois romance e traição (etapa 4).

### Fios

- **GP-08** Um fio é uma situação em aberto, gerada a partir do estado do universo, e não um roteiro: título, envolvidos, lugar, urgência e o que pode mudar. Ex.: "O mestre de Tavi sumiu perto de Varn".

- **GP-09** Um painel lista os fios ativos, com filtros "do meu personagem", "perto de mim" e "do meu cânone". Escolher um fio sugere quem encarnar e me leva até lá.

- **GP-10** Fios não têm desfecho fixo: se resolvem pelo que eu e os NPCs fazemos, usando os desfechos emergentes do EventDirector. Se ninguém agir, o fio evolui sozinho ou expira.

- **GP-11** Fontes de fio nesta etapa: acontecimentos gerados (chegada, invasão), disputas por artefato, viagens, rivalidades, mestre e aprendiz, civilizações (eleição, golpe, guerra).

### Diretor

- **GP-12** No Meu Universo, F7 grava como já grava na arena, e o replay vai para o Cinema.

- **GP-13** Posso "assistir" um fio sem encarnar ninguém, com a câmera do espectador.

### Critério de aceite

Abro um universo com pelo menos 3 regiões, leio as manchetes, escolho um fio, encarno um envolvido sugerido, chego ao lugar e resolvo (ou pioro) a situação. Depois troco para outra pessoa, passo 1 mês e vejo nas manchetes a consequência do que fiz. Prova: teste automatizado e capturas em 1366×768.

## Etapa 3 — Nova história

Um caminho guiado no Início leva da ideia a um capítulo jogado e filmado, usando só ferramentas que já existem. É a porta de entrada que falta hoje e a forma de cumprir o teste do cinema.

### O caminho

1.  **Ideia:** escrevo uma frase, que vira o título e o resumo do capítulo.

2.  **Herói e vilão:** crio (Gerador de personagens ou ficha simples) ou puxo da biblioteca. O poder sai da Forja de Poderes no modo simples, partindo de um arquétipo.

3.  **Lugar:** escolho no planeta um lugar que já existe ou crio um novo.

4.  **Acontecimento:** monto o confronto na Forja de Eventos, no modo simples: quem participa e o que encerra a cena.

5.  **Viver:** jogo a cena dentro do Meu Universo, encarnando quem eu quiser.

6.  **Filmar:** o Cinema grava, e o capítulo fica salvo na crônica do universo com o título da ideia.

### Requisitos

- **NH-01** Botão "Nova história" no Início e no painel do Universo.

- **NH-02** Cada passo é uma tela curta com "voltar", "pular" e "usar sugestão" (os geradores preenchem).

- **NH-03** No passo 2 posso testar o poder no Laboratório e voltar ao mesmo ponto do caminho.

- **NH-04** O que nasce aqui é AUTORAL e entra no universo escolhido. Nada de sistema novo grande: a etapa só liga as ferramentas.

- **NH-05** Rascunho salvo: se eu fechar no meio, continuo de onde parei.

- **NH-06** A crônica ganha o filtro "capítulos", e cada capítulo guarda o seu replay ou vídeo.

### Critério de aceite

Do Início até um capítulo jogado e filmado em até 15 minutos com personagens da biblioteca, e em até 30 minutos criando herói e poder do zero, sem abrir JSON nem o editor de grafo.

## Etapa 4 — Vida social e conversa

As pessoas do universo passam a sentir, desejar e conversar, e eu participo disso. Hoje existem as relações rival, inimigo, aliado, mestre/aprendiz, família, medo e lealdade, mas não há romance, ciúme, traição, intriga nem fofoca. A escolha do NPC só tem descansar, treinar, treinar com mestre, buscar item, proteger e explorar.

### Sentimentos

- **VS-01** Entre cada par que se conhece existem valores de afeto, atração, confiança, ressentimento, admiração e medo, além das relações nomeadas que já existem.

- **VS-02** Esses valores mudam pelo que acontece, com regras em dados, editáveis nas Regras do universo: salvar uma vida, trair, matar um parente, treinar junto, perder um duelo, morar na mesma cidade, dar um presente, quebrar uma promessa. O tempo apaga devagar, menos o ressentimento grave.

- **VS-03** Memória social: cada pessoa guarda quem fez o quê a quem, com data e fonte (viu ou ouviu falar).

- **VS-04** Atração segue a personalidade e as regras do universo. Romance só entre adultos.

### Desejos sociais

- **VS-05** Objetivos novos na escolha por utilidade: aproximar-se, cortejar, casar, proteger quem ama, vingar-se, conspirar, trair por ambição, reconciliar e recrutar aliados. Os pesos vêm da personalidade e dos sentimentos.

- **VS-06** Romance, ciúme, traição e intriga surgem desses objetivos. Nenhum deles é roteiro fixo.

- **VS-07** Relações formais novas (namoro, casamento, juramento) que começam e podem terminar.

### Rumores

- **VS-08** Fatos se espalham por conversa entre pessoas e por viajantes entre regiões, com chance de distorcer no caminho (resolve P-099).

- **VS-09** As pessoas agem pelo que acreditam, e não pelo que é verdade, como já acontece com a percepção de itens.

### Conversa: eu dentro do drama

- **VS-10** Converso com qualquer pessoa por falas prontas (frases por modelo, sem IA de linguagem), com escolhas: perguntar sobre alguém ou algo, pedir ajuda, prometer, ameaçar, elogiar, cortejar, recrutar, contar um segredo ou rumor, trair.

- **VS-11** O resultado depende dos sentimentos e da personalidade de quem ouve. O que eu faço muda o que sentem por mim, pelas mesmas regras que valem entre NPCs.

- **VS-12** Quem eu recruto me segue e luta comigo, mas mantém objetivos próprios: pode me abandonar ou me trair.

- **VS-13** Promessas viram compromissos registrados; quebrar uma conta como traição.

- **VS-14** Na ficha de cada pessoa, uma aba "Relações" mostra o que ela sente e sabe. Como criador, vejo também a verdade.

### Critério de aceite

Num universo com uma cidade de 30 pessoas comuns e os meus heróis, passo 1 ano. A crônica mostra, sem eu escrever nada, pelo menos um romance, um rompimento ou traição e um rumor que chegou a outra região. Depois converso com alguém, recruto, prometo algo e vejo a consequência. Prova: teste automatizado com seed fixa e capturas.

## Etapa 5 — Narrador, novos heróis e vilões, mão invisível

O universo passa a produzir protagonistas e reviravoltas sozinho, e eu posso empurrar a história sem aparecer.

### Narrador

- **NR-01** O EventDirector ganha um narrador que lê a rede de relações, sentimentos, rumores e poder, e procura situações com potencial: triângulo amoroso, aprendiz que descobre um segredo do mestre, dois rivais na mesma cidade, alguém com muito ressentimento e uma chance de ganhar poder, um artefato perto de alguém ambicioso.

- **NR-02** Cada situação vira um fio (GP-08) e, quando amadurece, um acontecimento, com os gatilhos e as ações que já existem.

- **NR-03** Intensidade ajustável nas Regras do universo (calmo, normal, novela) e limite de fios ao mesmo tempo por região.

- **NR-04** Os padrões de situação ficam em dados na biblioteca (nome, condições, acontecimentos possíveis), para eu poder criar os meus.

### Surgimento de heróis e vilões

- **SH-01** Pessoas comuns podem ganhar poder sozinhas: acidente, artefato achado, dom que desperta, treino extremo ou pacto. Usa o ganhar_poder, o gerador de poderes e a origem do poder que já existem.

- **SH-02** Virar herói ou vilão depende da história da pessoa, e não de sorteio. Vingança, ambição e ressentimento puxam para vilão; proteger alguém, dever e gratidão puxam para herói. A pessoa pode mudar de lado ao longo da vida.

- **SH-03** O poder muda quem o recebe: ambição, medo, orgulho ou senso de dever crescem conforme a personalidade e a origem. Um artefato amaldiçoado puxa para o lado sombrio.

- **SH-04** Quem surge nasce com origem GERADO, separado do meu cânone. Posso promover para AUTORAL, apagar ou ajustar o surgimento nas Regras do universo (nunca, raro, normal, comum).

- **SH-05** Os novos aparecem de verdade no Meu Universo, com corpo, casa, objetivos e ficha com a origem explicada ("como ganhou o poder"), e entram nas manchetes.

- **SH-06** Vilões fazem planos (dominar a cidade, achar outro artefato, se vingar de alguém) que viram fios, e os heróis reagem.

### Mão invisível

- **MI-01** Como criador, posso intervir de forma indireta: deixar um artefato num lugar, espalhar um rumor verdadeiro ou falso, revelar um segredo a alguém, provocar um encontro, despertar o dom de uma pessoa comum.

- **MI-02** As intervenções seguem as regras da simulação: o rumor se espalha como rumor, e o artefato é achado e disputado pela percepção e pela disputa que já existem.

- **MI-03** A crônica registra as consequências, mas não a minha mão. Só eu vejo o filtro "minhas intervenções".

- **MI-04** Rumores sobre artefatos e pessoas poderosas atraem interessados de outras regiões.

### Critério de aceite

Num universo com uma cidade de gente comum e os meus heróis, largo uma arma com poder numa vila e passo 1 ano. A crônica mostra quem achou, quem disputou, como o portador mudou e quem veio de longe por causa dela. Também mostra pelo menos um herói ou vilão novo com origem explicada, que eu encontro andando no planeta e posso encarnar.

## Etapa 6 — Família, gerações, biografia e grupos

O universo ganha continuidade entre gerações e organizações com agenda própria. O envelhecimento já existe; filhos, herdeiros e grupos menores ainda não.

### Família e gerações

- **FG-01** Casais (VS-07) podem ter filhos, com frequência definida pelas Regras do universo e, depois, pela espécie (etapa 7).

- **FG-02** Filhos herdam traços de aparência, parte da personalidade, às vezes o potencial ou o dom, e também as relações dos pais, inclusive rancores ("o filho do inimigo").

- **FG-03** Crianças crescem com o tempo do universo e viram adultas com ficha completa e objetivos. Crianças não lutam e nunca são alvo de combate nem de romance.

- **FG-04** Morte com herança: itens e artefatos passam para os herdeiros ou são disputados, títulos e lideranças passam adiante, e o legado fica registrado.

- **FG-05** Árvore genealógica na ficha.

### Biografia viva

- **BV-01** O campo feitos (hoje criado vazio pelo HeroSheetGenerator e nunca preenchido) se preenche sozinho com o que a pessoa viveu: amou, perdeu, venceu, traiu, ganhou poder, fundou um grupo, morreu.

- **BV-02** A ficha mostra a biografia em ordem, com links para a crônica. O "Passado proposto" do gerador fica separado do que foi vivido.

- **BV-03** Para personagens AUTORAIS, o vivido não altera a definição: aparece como "vida neste universo", respeitando a separação definição × instância que já existe.

### Grupos com agenda

- **GR-01** Tipo grupo na biblioteca (ordem de heróis, culto, gangue, guilda, família nobre, escola de luta), com líder, membros, objetivo, rivais, território e segredos.

- **GR-02** Grupos recrutam, expulsam, racham, conspiram e entram em guerra entre si e com os Estados das civilizações que já existem.

- **GR-03** Pertencer a um grupo muda os objetivos e os sentimentos dos membros. Segredos de grupo viram fios quando vazam.

- **GR-04** Posso entrar, fundar ou trair um grupo pela conversa (VS-10).

### Critério de aceite

Passo 30 anos num universo com duas cidades e vejo: pelo menos uma família cujos filhos cresceram, herdaram um rancor e agiram por ele; um artefato passado por herança; um grupo que surgiu, recrutou e rachou; e a biografia de três pessoas contando isso.

## Etapa 7 — Forja de Espécies: raças, monstros e titãs

O universo ganha outros povos e criaturas além de humanos. Hoje não há espécies (P-079), todo corpo é humanoide, e as formas Fera e Colosso do metamorfo usam corpo de gente (docs/LACUNAS.md).

### Espécies

- **ES-01** Tipo especie na biblioteca, criado na Forja de Espécies (modo simples e avançado): nome, anatomia, tamanho, tempo de vida e maturidade, reprodução, dieta e habitat, nível (fera, social ou civilizada), traços e propriedades padrão, poderes inatos e cultura padrão (se civilizada).

- **ES-02** Toda definição de personagem ganha especie (padrão: humano). O gerador de personagens e o de população usam a espécie para idade, aparência, nomes e cultura.

- **ES-03** Vínculo por espécie e linhagem em itens e regras (resolve P-079).

- **ES-04** Relações entre espécies nas Regras do universo (aliança, desconfiança, ódio antigo, comércio) alimentam os sentimentos (VS-01) e o narrador.

- **ES-05** Cidades e Estados podem ser de uma espécie ou mistos, com arquitetura e cultura conforme a espécie.

### Corpos não humanoides

- **CO-01** Anatomias com esqueleto, colisão e movimento próprios: quadrúpede, alado (voa), serpente, multipéde (aranha, inseto), colosso (bípede gigante) e amorfo. Usa o PieceBuilder e o BodyBaker que já existem.

- **CO-02** A IA de combate e de vida funciona com qualquer anatomia, com golpes por parte do corpo: mordida, garra, cauda, investida.

- **CO-03** As formas do metamorfo (Fera, Colosso, Miúdo) passam a usar essas anatomias, fechando a lacuna anotada em LACUNAS.md.

- **CO-04** Equipar respeita a anatomia: sela no quadrúpede, e nada de capacete em quem não tem onde encaixar.

### Monstros

- **MO-01** Monstros são espécies de nível fera, com ninho ou covil, território, caça, reprodução e migração.

- **MO-02** Populações de monstros por região e bioma, com perigo variando. Elas podem ameaçar cidades e virar fios.

- **MO-03** Bestiário que se preenche quando eu ou um NPC encontramos a criatura.

- **MO-04** Monstros podem ser domados ou servir a vilões, usando as invocações e o vínculo que já existem.

### Titãs

- **TI-01** Titã é uma entidade colossal (dezenas a centenas de metros), única ou rara, com nome e história.

- **TI-02** Age como evento ambulante: segue uma rota pelo planeta, as cidades evacuam (os moradores já fogem do perigo hoje), os Estados reagem e os heróis decidem se enfrentam.

- **TI-03** Combate em partes, com pontos fracos e fases (usa o chefe em fases do gerador de confrontos) e a destruição de prédios que já existe.

- **TI-04** Um titã pode ser despertado por mim (mão invisível), por um vilão ou por uma regra do universo, e o despertar entra nas manchetes.

- **TI-05** Desempenho: um titã em cena junto de uma cidade roda a 30 fps ou mais na máquina de referência.

### Critério de aceite

Na Forja de Espécies, sem JSON, crio uma espécie civilizada não humana e um monstro quadrúpede e coloco os dois no universo. Passo 1 ano e vejo uma cidade da espécie nova, um ninho de monstros que atacou uma vila e um titã que despertou, andou até uma cidade e foi enfrentado. Depois encarno alguém da espécie nova e luto com o monstro.

## Etapa 8 — Materiais que reagem

Cada material passa a reagir ao que acontece com ele, e essa reação muda como o item funciona. Hoje o FORJA só tem desgaste (o item gasta e quebra) e o material do chão para o som dos passos; itens e corpos não têm material.

- **MT-01** Tipo `material` na biblioteca (aço, ferro, bronze, ouro, madeira, couro, tecido, pedra, vidro, cristal, osso, gelo), com dureza, elasticidade, resistência ao calor, ao frio e ao corte, condutividade e peso por volume.

- **MT-02** Itens e peças de corpo (armas, escudos, armaduras, construções) têm material por peça. A Oficina de Objetos escolhe o material de cada peça.

- **MT-03** Reações por material, em dados e editáveis: metal entorta e amassa com impacto ou vibração forte; madeira racha e queima; pedra trinca e esfarela; vidro e cristal estilhaçam; gelo derrete; tecido rasga e queima; metal enferruja com água e tempo (ligável por universo).

- **MT-04** Cada reação vira um estado do item, com efeito: espada entortada bate menos e erra mais; armadura amassada defende menos e pesa no movimento; escudo trincado bloqueia menos e pode partir.

- **MT-05** O estado aparece no visual (peça dobrada, amassado, rachaduras, chamuscado), no som e na ficha do item.

- **MT-06** Conserto: ferreiro, carpinteiro ou poder de reparo devolvem o item ao normal, com custo e tempo. NPCs também consertam os próprios itens.

- **MT-07** Poderes e efeitos podem mirar materiais: uma onda que entorta o aço, um fogo que só queima madeira. O ataque absoluto continua cortando tudo.

- **MT-08** Forja de Materiais: eu crio materiais novos para o meu universo (um metal de falso deus, o cristal das esferas, uma madeira que não queima). No modo simples, parto de um material que já existe e ajusto propriedades, reações, cor, aparência e som; no avançado, edito as regras de reação; no especialista, vejo o JSON. Testo o material no Laboratório (bater, queimar, congelar, cortar) antes de usar, e os materiais criados aparecem na Oficina de Objetos e nos corpos.

### Critério de aceite

Um material criado por mim na Forja de Materiais, usado numa armadura, reage na luta como eu configurei.

## Etapa 9 — Forja de Mundos e Construção

Eu crio e mudo o mundo à mão, de dentro dele, andando como jogador: terreno, água, vegetação, lugares, construções e cidades. Hoje o planeta, os biomas e as cidades são gerados pela semente e não dá para mexer; "Novo lugar" só tem nome e bioma (P-112). O capítulo 16 do documento mestre ("Forja de mundos e construção") prevê isto e ainda não foi feito.

### Modo criador

- **FM-01** Modo criador dentro do Meu Universo (tecla configurável e pela pausa): voo livre, sem dano e barra de ferramentas. Eu escolho se o tempo do universo pausa ou segue. Nada de tela separada.

- **FM-02** Desfazer e refazer de tudo o que fiz no modo criador.

- **FM-03** Tudo o que mudo fica salvo por cima da semente, sobrevive a salvar e reabrir e não quebra o carregamento do mundo por partes.

### Terreno e natureza

- **FM-04** Pincéis de terreno: levantar, abaixar, aplainar, suavizar, cavar e dar textura natural, com tamanho e força ajustáveis.

- **FM-05** Água: lagos (encher uma área até um nível), rios (desenho o caminho e a água desce do alto para o baixo), cachoeiras e mar. Nadar e afundar seguem as regras do universo.

- **FM-06** Pintar biomas, chão (grama, terra, areia, pedra, neve) e vegetação (árvores, arbustos, capim) com densidade ajustável, e apagar.

- **FM-07** Clima e luz por lugar: chuva, neblina, neve, hora do dia fixa ou com ciclo.

- **FM-08** Cavernas e túneis escavados nos morros. Se o terreno atual não permitir, registrar o motivo e o plano em DECISIONS.md.

### Lugares e caminhos

- **FM-09** Editor de lugares: nome, descrição, área no mapa, ligações entre lugares, renomear e mover (resolve P-112).

- **FM-10** Estradas e pontes desenhadas no chão ou no mapa. NPCs e viajantes passam a usá-las.

### Construção

- **CN-01** Peças de construção: paredes, pisos, telhados, portas, janelas, escadas, colunas, cercas, cubos e rampas. Prévia transparente antes de colocar, encaixe em grade ou livre, girar, escalar, espelhar, repetir em linha e preencher área.

- **CN-02** Selecionar várias peças, agrupar, copiar, mover, alinhar, trocar o material (com os materiais da Etapa 8, quando existirem) e pintar.

- **CN-03** Plantas prontas: salvo uma construção na biblioteca ("Casa de pedra", "Torre de vigia") e coloco inteira onde quiser. Vem uma biblioteca inicial com casas, torres, muralhas, pontes, templos e tavernas.

- **CN-04** Cada construção é decorativa, física ou habitável. Física: destrutível, com ruínas que continuam depois de recarregar (resolve P-024). Habitável: cômodos com função (casa, ferraria, taverna, templo, quartel), onde NPCs moram e trabalham.

- **CN-05** Móveis e objetos dentro dos prédios (cama, mesa, bigorna, baú, altar) que dão função aos cômodos.

- **CN-06** Cidades: desenho o contorno, escolho tamanho, estilo e cultura, e o gerador de cidades que já existe preenche ruas e prédios. Depois ajusto à mão: troco, apago ou coloco plantas prontas.

- **CN-07** Colisão e caminhos dos NPCs se atualizam na hora, só na área mexida.

- **CN-08** Importar modelos externos (glTF/GLB) como peça ou planta pronta, com colisor.

- **CN-09** O que eu construo vale para a simulação: NPCs moram nas casas, o ferreiro usa a ferraria (conserto da Etapa 8), exércitos atacam muralhas, e a crônica registra construções e destruições.

- **CN-10** Modo simples (peças e pincéis prontos), avançado (regras de construção e funções dos cômodos) e especialista (JSON), todos editando os mesmos dados.

Desempenho: uma vila com 40 construções feitas à mão roda a 30 fps ou mais na máquina de referência.

Ordem: depende só da Etapa 1. Se eu pedir, pode vir antes das Etapas 7 e 8; sem a Etapa 8, usa materiais simples e troca depois.

### Critério de aceite

No Meu Universo, entro no modo criador e, sem JSON, em até 30 minutos: levanto um morro, cavo um vale com um rio que desce até um lago, pinto floresta em volta, construo uma casa habitável e uma ferraria com peças, salvo a casa como planta pronta e coloco mais três iguais, desenho uma estrada entre elas e chamo o lugar de "Vila do Lago". Saio do modo criador e passo 1 mês: NPCs moram nas casas, o ferreiro trabalha na ferraria e a crônica registra a fundação da vila. Salvo, reabro e está tudo lá. Um ataque destrói parte de uma casa, e as ruínas continuam depois de recarregar.

## Revisão final

O FORJA é grande demais para eu testar tudo jogando. Por isso, cada etapa termina numa revisão em três camadas, e nada é dado como pronto antes de a última aprovar.

1.  **Testes automáticos de aceite.** Cada critério de aceite deste documento vira um teste automatizado com seed fixa (em tests/test_acceptance.gd ou num arquivo da etapa), que roda sem tela pelo tools/testar.sh. O resultado lista o código do critério e se passou.

2.  **Roteiro curto para mim.** No fim de cada etapa, um roteiro de até 10 minutos com o que olhar jogando. No fim do projeto, um roteiro de 30 minutos que passa pelo teste do cinema e por um ano de universo.

3.  **Revisão independente.** Outra conversa do Claude, que não construiu o código, clona o repositório, roda todos os testes e as capturas, confere cada código (todos os códigos, de MU-01 a CN-10) contra o código e os testes, procura telas de fachada e testes que não verificam nada, mede o desempenho e devolve uma lista de feito, parcial, faltando e quebrado.

Regras da revisão:

- Nenhuma etapa é declarada pronta antes da revisão independente dela.

- O que a revisão apontar entra no PROBLEMAS.md com o código do requisito e é corrigido antes da próxima etapa.

- A revisão final do projeto repete a independente em tudo, inclusive nas etapas anteriores, para garantir que nada quebrou depois.

## Decisões em aberto

Onde eu ainda não decidi, use o padrão abaixo, deixe ajustável e me pergunte no relatório da etapa indicada.

| Decisão                                           | Padrão                                                                                    | Revisar no fim da |
|---------------------------------------------------|-------------------------------------------------------------------------------------------|-------------------|
| Escala de tempo no Meu Universo fora de ação      | 1 s = 1 min; 1:1 em combate e em conversa                                                 | Etapa 1           |
| Tecla do painel do Universo                       | A primeira tecla livre, configurável                                                      | Etapa 1           |
| Morte de quem eu encarno                          | Definitiva; regra do universo pode trocar por "ferido e resgatado"                        | Etapa 2           |
| Quantas manchetes ao entrar                       | 3 a 5                                                                                     | Etapa 2           |
| Romances e relações dos meus personagens AUTORAIS | Permitidos como "vida neste universo", sem mudar a definição; posso travar por personagem | Etapa 4           |
| Pessoas com vida social completa por região       | Até 200; o resto da população fica agregado                                               | Etapa 4           |
| Intensidade do narrador                           | Normal                                                                                    | Etapa 5           |
| Frequência de novos heróis e vilões               | Raro                                                                                      | Etapa 5           |
| Frequência de titãs                               | Um despertar a cada poucos anos do universo                                               | Etapa 7           |

## Fora do escopo agora

Não comece nada disto durante as etapas 1 a 7:

- **Visual ASCII.** É uma ideia futura (um modo de visual em caracteres). Por enquanto, só mantenha a apresentação substituível (VisualRegistry) intacta para que ele seja possível depois.

- **IA de linguagem** para diálogos ou textos.

- **Multiplayer.**

- **Exportar jogos independentes** feitos no FORJA.

- **Sistemas grandes novos** de combate, poder ou mundo que as etapas não pedem. Ideias boas vão para PROBLEMAS.md como sugestão.

- **Mudanças no Genera** ou em qualquer outro projeto.
