# FORJA — Pedido: personagens low poly heroicos

Dec 10, 2026 · @Joao

## Objetivo

Trocar a aparência dos personagens do FORJA por modelos low poly heroicos feitos por artista (pacotes gratuitos do Quaternius), com corpo base, cabelo e roupa em peças trocáveis, no tom sério descrito neste pedido.

Hoje os personagens são corpos de blocos com cor chapada e parecem boneco de teste. O criador considera esse visual muito ruim e quer que ele mude antes de continuar usando o jogo. Não há pressa: o que importa é a qualidade.

Este pedido vale para a apresentação dos personagens. As regras do jogo, a simulação e os dados das criações não mudam.

**Onde entra na ordem:** é a segunda metade da Etapa 2 da Expansão Gráfica (personagens e materiais, §89 a §91 de docs/especificacoes/expansao_grafica_mestre.md), que ficou sem lugar na fila do Pedido de direção v1. Fazer logo depois da etapa em andamento, antes de seguir para as próximas etapas de jogo.

## Os modelos

A base passa a ser um conjunto de pacotes gratuitos, de licença CC0 (uso livre, inclusive comercial), feitos pelo artista Quaternius. O criador viu as imagens desses pacotes e aprovou o nível.

| Pacote                              | O que traz                                                                                                                                                                                                                                                         | Onde baixar                                                                                                                                       |
|-------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| Universal Base Characters           | Na versão gratuita: 2 corpos (homem e mulher na proporção Superhero), com esqueleto de 65 ossos; 4 cabelos, 1 barba e 2 sobrancelhas; 14 a 15 mil triângulos por corpo; FBX e glTF. As proporções Regular e Teen e os outros penteados só vêm na versão paga       | [itch.io](https://quaternius.itch.io/universal-base-characters) · [página do autor](https://quaternius.com/packs/universalbasecharacters.html)    |
| Modular Character Outfits – Fantasy | Na versão gratuita: 2 trajes (Ranger e Peasant), de homem e de mulher, em peças separadas (corpo, braços, pernas, pés, capuz, ombreira, cintos); o Ranger completo tem 27 mil triângulos. Os outros 10 trajes, como a armadura de cavaleiro, só vêm na versão paga | [itch.io](https://quaternius.itch.io/modular-character-outfits-fantasy)                                                                           |
| Universal Animation Library         | Bibliotecas 1 e 2, versão gratuita: 85 animações no mesmo esqueleto dos corpos (andar, correr, pular, rolar, socos, espada com combos e bloqueio, escudo, magia, sentar, nadar, plantar, colher, morrer)                                                           | [Biblioteca 1](https://quaternius.itch.io/universal-animation-library) · [Biblioteca 2](https://quaternius.itch.io/universal-animation-library-2) |

Cada pacote tem uma versão gratuita (Standard) e uma paga (Source, com os arquivos do Blender). A gratuita basta.

**Quem baixa:** o criador já baixou os quatro arquivos gratuitos (Standard) e vai entregá-los junto com este pedido.

**O que foi conferido:** os pacotes foram abertos e testados num projeto Godot 4.7 separado (\`teste_pacotes_quaternius.zip\`, com imagem e vídeo). Ficou sem conferir: o desempenho com muitos personagens e o traje Peasant.

**O que o teste mostrou**

- Corpos, cabelos, roupas e animações carregam direto dos glTF no Godot 4.7 e usam os mesmos 65 ossos, na mesma ordem. Uma peça passa para o esqueleto de outra só trocando de pai.

- As roupas foram feitas para o corpo Regular, que não vem na versão gratuita. Funcionou assim: o esqueleto da roupa manda, e do corpo Superhero fica só a cabeça (triângulos presos aos ossos Head e neck_01). O pescoço encaixou sem emenda visível no traje Ranger.

- As animações foram aplicadas só pelos giros dos ossos, mais a altura da bacia em proporção. Andar, correr, combo de espada e magia ficaram naturais nos dois esqueletos.

- No corpo Superhero os pés afundavam no chão com as animações; foi preciso subir o personagem até o pé mais baixo tocar o chão.

- A textura dos cabelos é cinza, feita para ser tingida: a cor do cabelo é a cor do material.

- A roupa aceita tingimento pelo material. Um tom escuro deixou o traje Ranger verde bem mais sóbrio.

- Dois arquivos de corpo citam texturas com nome errado (T_Eye_Normal_png.png e T_Hair_1_Normal_png.png); os arquivos certos existem sem o \_png no meio.

- O sombreado facetado, aplicado por cima, não ficou bom: as faces são pequenas, a pele parece quadriculada e o metal perde o brilho. O visual liso original ficou melhor.

**Limite da versão gratuita:** só há dois trajes. Para heróis de armadura, as saídas são comprar a versão completa dos trajes, criar peças novas sobre esses corpos, ou tingir e combinar as peças do Ranger e do Peasant.

**A tentativa anterior.** Antes de chegar a estes pacotes, foi feita uma prova de corpo montado só por código (prova_corpo_heroico.zip). O criador achou o resultado feio e ela foi abandonada como caminho. Dela ficam só as regras de estilo abaixo.

## O que construir no FORJA

O FORJA deve passar a mostrar todo personagem humanoide com esses modelos, sem perder o que já funciona.

1.  **Importar e conferir.** Trazer os três pacotes para o projeto, registrar a licença e a origem em docs/, e conferir escala, eixos, ossos e materiais.

2.  **Corpo base.** Cada personagem usa um dos corpos base. Na versão gratuita só existe a proporção Superhero, de homem e de mulher. Diferenças de porte entre personagens saem de escala nos ossos.

3.  **Ligar ao que existe.** As animações, poses, expressões e o voo que hoje funcionam com o BodyBaker (0.7.6) continuam funcionando com o esqueleto novo, por redirecionamento de ossos ou refazendo os clipes.

4.  **Roupa e armadura em peças.** As 62 peças dos trajes viram opções trocáveis por região do corpo (cabeça, ombros, peito, braços, cintura, pernas, pés), presas ao esqueleto. Isso resolve também P-064 e P-069.

5.  **Itens equipados aparecem.** O que o personagem equipa pelo sistema de itens (Etapa B) aparece como a peça correspondente. A armadura do Vilg Bronze é o primeiro caso a conferir.

6.  **Forja de Personagem.** O criador escolhe proporção, penteado, cor de pele, olhos e cabelo, e cada peça de roupa com a sua cor. Ajustes de medida (ombro, altura, grossura) são feitos por escala nos ossos, dentro de limites que não deformem o modelo. A prévia muda na hora.

7.  **Todos os personagens.** Jhon Black, Vilg Bronze, Anomalia, os exemplos e os gerados passam a usar os modelos novos, com traje coerente com a ficha.

8.  **Sombreado facetado.** O teste do sombreado chapado sobre esses modelos não ficou bom. Usar o visual liso original, a menos que o criador peça outra coisa depois de ver a imagem do teste.

9.  **Versão leve para longe.** Um personagem vestido passa de 30 mil triângulos. Personagem distante e multidão precisam de versão simplificada ou do corpo antigo como substituto.

10. **Luz que valoriza.** No mundo, o sol projeta sombra dos personagens no chão. Na Forja de Personagem e no palco do menu, luz principal de um lado, enchimento fraco do outro e contorno por trás.

## Regras de estilo

O criador recusou versões anteriores por parecerem infantis. Estas regras valem para a escolha de proporção, peças, cores e luz, e para qualquer peça nova que for criada.

| Regra          | Fazer                                                                             | Não fazer                                |
|----------------|-----------------------------------------------------------------------------------|------------------------------------------|
| Proporção      | Adulta, cerca de 8 cabeças de altura                                              | Cabeça aumentada, corpo curto            |
| Olhos          | Estreitos, sob sobrancelha baixa e pesada                                         | Olho grande com muito branco             |
| Formas         | Angulosas: placas, losangos, cunhas                                               | Bolas e blocos arredondados              |
| Cores          | Sóbrias e escuras: aço escuro, bronze, couro, tecido quase preto, vermelho escuro | Vermelho vivo, amarelo, lilás, laranja   |
| Luz            | Uma luz forte de lado, sombra funda, contorno por trás                            | Luz chapada e clara por todo lado        |
| Corpo do herói | Ombro largo, cintura fina, pescoço forte                                          | Tronco reto de boneco                    |
| Pernas         | Coxa cheia, joelho fino, panturrilha para trás                                    | Coluna reta de cima a baixo              |
| De lado        | Coluna com curva: lombar à frente, costas atrás, pescoço inclinado                | Perfil de tábua                          |
| Mãos           | Dedos separados e polegar                                                         | Bloco único                              |
| Botas          | Sola, salto, bico e cano dobrado                                                  | Pé em bloco                              |
| Cabelo         | Mechas em lasca, com direção                                                      | Pontas para cima em coroa, ou massa lisa |
| Rosto          | Limpo: nariz forte, boca fina, queixo marcado                                     | Peças soltas na bochecha                 |

Detalhes que deram caráter e devem existir como opções: cicatriz, barba por fazer, capa de barra rasgada, fivelas, tira na coxa, bolsas no cinto, emblema no peito.

## Cuidados e o que fica de fora

Nada do que já funciona pode quebrar, e os dados das criações não mudam de formato sem migração.

- **Fichas antigas abrem.** Personagem salvo antes desta mudança abre com o corpo novo e medidas padrão, sem perder poderes, itens nem história.

- **Só apresentação.** Colisão, alcance de golpe e regras de combate continuam os mesmos, mesmo que a silhueta mude.

- **Desempenho.** Medir antes e depois com 10, 50 e 100 personagens na tela, como em docs/DESEMPENHO.md. Personagem distante usa versão com menos peças.

- **Corpos não humanoides** (monstros, titãs, quadrúpedes) ficam para a Etapa 7 do Pedido de direção. Este pedido cobre só humanoides.

- **Mundo, prédios, céu e efeitos de poder** não entram aqui. São as Etapas 3 e 5 da Expansão Gráfica.

- **Rosto detalhado** além do nível da prova não é exigido agora.

## Critério de aceite

O pedido está cumprido quando as capturas do próprio FORJA mostram os personagens com os modelos novos, andando e lutando, e o criador aprova.

- [ ] Jhon Black e Vilg Bronze aparecem no Meu Universo com o corpo novo, de frente, de costas e de lado, em capturas guardadas em docs/capturas/.

- [ ] Os dois andam, golpeiam, voam e mostram expressão com o corpo novo, sem peça solta nem atravessando o corpo.

- [ ] Um item equipado e depois tirado aparece e some no corpo.

- [ ] Na Forja de Personagem, trocar proporção, penteado e peças de roupa muda a prévia na hora, e o personagem salvo abre igual.

- [ ] Um personagem salvo antes da mudança abre sem erro.

- [ ] A sombra dos personagens aparece no chão do mundo.

- [ ] Nenhuma das proibições da tabela de estilo aparece nas capturas.

- [ ] Os testes existentes continuam passando, e há teste novo para a troca de corpo base e de peças de equipamento.

- [ ] As medições de desempenho com 10, 50 e 100 personagens estão registradas.

- [ ] O criador viu as capturas e disse que o visual deixou de parecer infantil.
