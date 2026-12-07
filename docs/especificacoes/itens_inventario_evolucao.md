# FORJA | Expansão dos Sistemas de Itens, Inventário, Evolução e Progressão Autônoma

## 00. Diretrizes fundamentais

Claude, incorpore esta especificação ao documento mestre e ao roadmap da FORJA.

Não trate os sistemas abaixo como funcionalidades isoladas. Eles devem interagir diretamente com os motores existentes de propriedades, poderes, grafos, combate, eventos, construção, inteligência artificial, mundos e persistência.

A FORJA não deve se tornar um RPG convencional com classes, níveis, raridades e atributos obrigatórios. Todas essas regras devem ser opcionais e personalizáveis pelo criador.

Antes de implementar:

- Audite os sistemas existentes.
- Identifique funcionalidades já implementadas.
- Reutilize componentes compatíveis.
- Não duplique motores, relógios, propriedades ou sistemas de eventos.
- Preserve os personagens, poderes, mundos e saves existentes.
- Divida a implementação em etapas verificáveis.
- Não interrompa nem descarte a etapa atual do roadmap.
- Não considere um sistema finalizado apenas porque sua interface existe.

O objetivo é permitir que eu crie, utilize e experimente novos conteúdos dentro da própria FORJA, sem precisar modificar o código-fonte para cada criação.

# PARTE I | FORJA DE ITENS

## 01. Conceito de objeto universal

Um item não deve ser apenas uma imagem dentro do inventário.

Todo objeto deve possuir uma definição reutilizável e, quando instanciado, uma existência individual no universo.

Um objeto poderá:

- Existir fisicamente no cenário.
- Ser transportado.
- Ser equipado.
- Possuir propriedades.
- Possuir poderes.
- Possuir comportamentos.
- Interagir com personagens e outros objetos.
- Participar de acontecimentos.
- Ser destruído, transformado ou reparado.
- Evoluir.
- Possuir memória e identidade, quando configurado.
- Existir independentemente de um proprietário.

Não criar categorias fechadas que limitem a criatividade. Categorias devem servir como modelos iniciais.

## 02. Categorias e modelos iniciais

Disponibilizar modelos editáveis para:

- Espadas, machados, martelos, lanças e adagas.
- Arcos, armas de projéteis e armas sobrenaturais.
- Armaduras, escudos, capacetes, botas e vestimentas.
- Anéis, colares, amuletos e acessórios.
- Poções, alimentos e consumíveis.
- Cristais, núcleos energéticos e materiais.
- Livros, pergaminhos e documentos.
- Ferramentas e dispositivos.
- Mochilas, bolsas, baús e recipientes.
- Artefatos tecnológicos.
- Objetos mágicos.
- Objetos conscientes.
- Relíquias de escala cósmica.
- Objetos personalizados sem categoria predefinida.

Um mesmo objeto poderá pertencer a várias categorias funcionais.

Uma espada poderá ser simultaneamente uma arma, uma entidade consciente, uma fonte energética e uma prisão dimensional.

## 03. Editor visual de objetos

Criar uma oficina 3D própria para modelagem e montagem de itens.

### Viewport

- Câmera orbital.
- Zoom e movimentação.
- Vistas frontal, lateral, superior e perspectiva.
- Grade e encaixe configuráveis.
- Iluminação neutra e cinematográfica.
- Visualização de escala ao lado de um personagem.
- Prévia de colisão.
- Prévia de animações e efeitos.

### Ferramentas de criação

- Cubos, esferas, cilindros, cones, cápsulas e planos.
- Movimentação, rotação e escala.
- Duplicação.
- Agrupamento.
- Simetria.
- Extrusão, quando suportada.
- Montagem por componentes.
- Ajuste de pivôs.
- Pontos de encaixe.
- Importação de modelos GLB.
- Histórico de alterações.
- Desfazer e refazer.

### Materiais

Permitir configurar cor, textura, transparência, emissão luminosa, acabamento metálico, rugosidade e propriedades visuais especiais.

Separar propriedades visuais de propriedades físicas.

Um objeto parecer feito de madeira não significa obrigatoriamente que seja inflamável.

### Pontos funcionais

O criador poderá posicionar:

- Empunhaduras.
- Pontos de encaixe corporal.
- Origens de projéteis.
- Pontos de emissão energética.
- Áreas de impacto.
- Pontos de articulação.
- Origens de efeitos visuais e sonoros.

## 04. Propriedades físicas e sobrenaturais

Utilizar o PropertySystem existente.

Permitir propriedades como:

- Massa.
- Volume.
- Dimensões.
- Integridade.
- Durabilidade.
- Resistência.
- Elasticidade.
- Temperatura.
- Condutividade.
- Inflamabilidade.
- Energia armazenada.
- Capacidade energética.
- Dano.
- Alcance.
- Valor econômico.
- Idade.
- Proprietário.
- Resistências específicas.

Nenhuma dessas propriedades deve ser obrigatória para todos os itens.

Permitir criar propriedades personalizadas, como:

- Quantidade de almas armazenadas.
- Vínculo espiritual.
- Nível de corrupção.
- Temperatura dimensional.
- Afinidade com energia vermelha.
- Número de realidades atravessadas.

As propriedades devem possuir tipo, valor inicial, unidade, limites opcionais, modificadores e regras de interação.

## 05. Poderes vinculados aos objetos

Integrar itens ao motor de poderes existente.

Um objeto poderá:

- Conceder um poder ao portador.
- Modificar um poder existente.
- Bloquear determinada capacidade.
- Armazenar energia.
- Emitir fenômenos.
- Absorver ataques.
- Invocar entidades.
- Transformar seu usuário.
- Teletransportar seu portador.
- Curar.
- Ressuscitar.
- Alterar propriedades.
- Disparar acontecimentos.
- Executar comportamentos independentemente do usuário.

Permitir definir a origem da energia utilizada:

- Reserva própria do objeto.
- Reserva do portador.
- Energia ambiental.
- Fonte externa vinculada.
- Recurso consumível.
- Fonte sem limite narrativo, respeitando os limites técnicos do motor.

A lógica do poder deve pertencer à definição do objeto, mas reservas, recargas e estados devem pertencer à sua instância.

## 06. Gatilhos e comportamentos

Adicionar ao catálogo de eventos, quando ainda não existirem:

- Ao criar.
- Ao encontrar.
- Ao pegar.
- Ao soltar.
- Ao equipar.
- Ao desequipar.
- Ao utilizar.
- Ao consumir.
- Ao acertar.
- Ao receber impacto.
- Ao bloquear.
- Ao matar.
- Ao quebrar.
- Ao reparar.
- Ao trocar de proprietário.
- Ao aproximar-se de entidade específica.
- Ao entrar em determinado mundo.
- Ao receber energia.
- Ao atingir uma condição.
- A cada intervalo de tempo.

Cada gatilho poderá executar grafos existentes ou personalizados.

Permitir condições combinadas com E, OU e NÃO, além de comparações de propriedades, relações, distância, estados e acontecimentos históricos.

Oferecer edição visual. Não exigir escrita de JSON.

## 07. Objetos vinculados, conscientes e especiais

Permitir objetos com regras especiais:

- Vinculados a um único personagem.
- Vinculados a uma linhagem.
- Utilizáveis apenas por determinada espécie.
- Utilizáveis somente sob determinada condição.
- Indestrutíveis.
- Capazes de regenerar-se.
- Capazes de retornar ao proprietário.
- Capazes de escolher seu próprio portador.
- Capazes de rejeitar ou atacar usuários.
- Capazes de evoluir independentemente.
- Capazes de existir em múltiplas formas.
- Capazes de transformar-se em entidades jogáveis.

Objetos conscientes poderão possuir personalidade, memória, objetivos, preferências e capacidade de comunicação.

Utilizar a infraestrutura de entidades e IA existente, sem obrigar objetos comuns a executar inteligência artificial.

# PARTE II | INVENTÁRIO E INTERAÇÃO COM O MUNDO

## 08. Existência física e propriedade

Implementar estados consistentes para cada instância de item:

- No mundo.
- Na mão.
- Equipado.
- No inventário.
- Dentro de um recipiente.
- Armazenado em uma construção.
- Vinculado a uma entidade.
- Em trânsito entre mundos.
- Destruído.
- Consumido.

Um item não pode existir simultaneamente no chão e dentro de um inventário, salvo quando uma regra sobrenatural explícita criar uma projeção ou cópia.

Cada instância deverá possuir um identificador único.

Dois exemplares da mesma espada poderão ter proprietários, integridade, modificações e histórias diferentes.

## 09. Sistema de inventário configurável

Não impor um único modelo de inventário a todos os universos.

Disponibilizar:

### Inventário por espaços

Quantidade configurável de slots, com empilhamento opcional.

### Inventário por peso

Capacidade determinada pela massa transportada.

### Inventário por volume

Capacidade determinada pelas dimensões dos objetos.

### Inventário dimensional

Armazenamento sobrenatural, configurável como poder ou propriedade.

### Inventário ilimitado

Modo criativo, sem restrições narrativas.

### Sem inventário

Personagens que só podem carregar fisicamente objetos.

Permitir combinar regras.

Um humano comum poderá utilizar uma mochila limitada. Uma entidade cósmica poderá guardar objetos em uma dimensão pessoal. Uma criatura sem mãos poderá depender de telecinese.

## 10. Interface do inventário

Criar interface funcional com:

- Visualização 3D do personagem.
- Equipamentos atualmente utilizados.
- Mão esquerda e direita.
- Armazenamento pessoal.
- Recipientes acessíveis.
- Busca por nome.
- Filtros por categoria.
- Ordenação.
- Comparação de propriedades.
- Informações sobre poderes vinculados.
- Pré-visualização de efeitos ao equipar.
- Informações sobre condições de utilização.
- Arrastar e soltar.
- Divisão e junção de pilhas.
- Transferência rápida.
- Atribuição de atalhos.
- Inspeção detalhada.
- Histórico do objeto, quando disponível.

Não fixar slots corporais exclusivamente para humanoides.

A quantidade e o tipo de slots devem depender da anatomia, dos sockets e das regras do personagem.

## 11. Equipamentos corporais

Permitir equipamentos em:

- Cabeça.
- Tronco.
- Braços.
- Mãos.
- Pernas.
- Pés.
- Costas.
- Cintura.
- Pescoço.
- Dedos.
- Asas.
- Cauda.
- Membros adicionais.
- Pontos personalizados.

Permitir equipamentos compostos que ocupem várias regiões.

Uma armadura completa pode ocupar tronco, braços, pernas e cabeça. Um personagem com quatro braços poderá empunhar quatro objetos, caso suas regras permitam.

Equipamentos devem aparecer visualmente no corpo, quando possuírem representação física.

Equipar ou remover itens deve atualizar corretamente:

- Propriedades.
- Poderes disponíveis.
- Resistências.
- Animações.
- Colisões relevantes.
- Aparência.
- Efeitos.
- Peso transportado.

Não acumular modificadores duplicados ao equipar e desequipar repetidamente.

## 12. Interações durante o gameplay

Implementar ações contextuais:

- Pegar.
- Inspecionar.
- Carregar.
- Equipar.
- Desequipar.
- Utilizar.
- Consumir.
- Arremessar.
- Soltar.
- Entregar.
- Roubar, quando permitido.
- Transferir.
- Guardar.
- Retirar.
- Abrir.
- Fechar.
- Ativar.
- Desativar.
- Desmontar.
- Reparar.
- Transformar.
- Destruir.

As ações disponíveis devem depender do objeto, da anatomia, dos poderes e das permissões do personagem.

Um personagem com superforça poderá carregar objetos muito pesados. Um telecinético poderá manipular objetos sem contato físico. Um personagem sem capacidade de voo não deve ganhar essa capacidade apenas por possuir uma interface de equipamento.

## 13. Integração com combate

Objetos equipados devem participar efetivamente do combate.

Permitir:

- Ataques físicos com armas.
- Bloqueio por escudos.
- Arremesso de objetos.
- Desarme.
- Quebra de equipamentos.
- Roubo de artefatos durante combate.
- Absorção de energia.
- Transferência de poderes.
- Interceptação de projéteis.
- Utilização de objetos ambientais como armas.
- Efeitos especiais ao acertar ou defender.

O CombatResolver existente deverá receber as informações relevantes do objeto utilizado.

Não criar um segundo sistema de dano exclusivo para armas.

## 14. Criação, fabricação e transformação

Disponibilizar regras opcionais para obtenção e criação de itens:

- Criação direta pelo modo Criador.
- Fabricação durante gameplay.
- Combinação de materiais.
- Transformação por poderes.
- Invocação.
- Geração procedural.
- Recompensas de eventos.
- Comércio.
- Descoberta no mundo.
- Obtenção de objetos abandonados ou pertencentes a entidades derrotadas.

O criador poderá definir receitas personalizadas com ingredientes, ferramentas, condições, duração, resultados e subprodutos.

Não tornar o crafting obrigatório para jogar.

# PARTE III | FORJA DE EVOLUÇÃO

## 15. Princípio central

A evolução deve ser individual e configurável.

Não impor a todos os personagens:

- Níveis.
- Experiência.
- Classes.
- Árvores de habilidades.
- Raridades.
- Limites universais de poder.
- Crescimento automático.

O criador determina como cada entidade pode mudar ao longo de sua existência.

## 16. Modalidades de evolução

### Fixa

O personagem não possui progressão permanente automática.

Pode ser afetado por eventos e estados temporários, conforme suas regras.

### Tradicional

Progressão por experiência, níveis, pontos e desbloqueios.

### Orgânica

O personagem melhora através da utilização real de suas capacidades, treinamento, vivências e desafios.

### Condicional

O personagem evolui quando condições específicas são satisfeitas.

### Adaptativa

O personagem desenvolve resistência ou novas propriedades em resposta ao ambiente, ameaças ou experiências.

### Narrativa

A evolução depende de acontecimentos, decisões, transformações e marcos históricos.

### Ilimitada

O personagem não possui teto narrativo de crescimento.

Implementar escalas numéricas seguras, sem utilizar infinito diretamente em cálculos físicos.

### Híbrida

Permitir combinar qualquer uma das modalidades anteriores.

Cada atributo ou poder poderá possuir sua própria modalidade de evolução.

## 17. Propriedades evolutivas

O criador poderá definir evolução independente para qualquer propriedade existente.

Exemplos:

- Força.
- Velocidade.
- Resistência.
- Agilidade.
- Capacidade energética.
- Regeneração.
- Inteligência.
- Percepção.
- Precisão.
- Controle.
- Alcance.
- Potência.
- Resistência térmica.
- Resistência mental.
- Afinidade elemental.

Permitir que propriedades personalizadas também evoluam.

Para cada propriedade, configurar:

- Valor inicial.
- Potencial.
- Taxa de crescimento.
- Taxa de regressão.
- Curva de crescimento.
- Limite opcional.
- Condições de evolução.
- Custos.
- Influência da idade.
- Influência de treinamento.
- Influência de acontecimentos.
- Modificadores permanentes e temporários.

Distinguir potencial máximo, capacidade atual e capacidade efetivamente utilizada.

## 18. Curvas de crescimento

Oferecer modelos editáveis:

- Linear.
- Exponencial.
- Logarítmica.
- Crescimento por estágios.
- Crescimento com retornos decrescentes.
- Crescimento acelerado após determinado marco.
- Crescimento seguido de estabilização.
- Crescimento seguido de decadência.
- Curva personalizada por pontos.

Criar editor visual com gráfico, prévia e simulação de resultados.

O usuário deverá conseguir visualizar como determinado atributo poderá se comportar após dias, anos ou séculos simulados, sob condições configuradas.

Evitar crescimento infinito causado involuntariamente por repetição de eventos.

## 19. Treinamento real

Criar atividades de treinamento que possam ocorrer tanto durante gameplay quanto por simulação.

Exemplos:

- Exercícios físicos.
- Combate contra alvos.
- Combate contra outros personagens.
- Meditação.
- Controle energético.
- Voo.
- Movimentação.
- Precisão.
- Resistência.
- Treinamento com equipamentos.
- Estudo de conhecimentos.
- Aprendizado com mentores.

O criador poderá definir locais e objetos destinados ao treinamento.

Uma academia poderá desenvolver atributos físicos. Um templo poderá favorecer concentração energética. Uma dimensão especial poderá alterar a velocidade de crescimento.

Cada atividade deve considerar:

- Duração.
- Intensidade.
- Frequência.
- Dificuldade.
- Custo energético.
- Fadiga.
- Recuperação.
- Potencial.
- Afinidade.
- Risco.
- Retornos decrescentes opcionais.

Não obrigar o jogador a repetir ações cansativas centenas de vezes. Disponibilizar treinamento acelerado, simulação e configuração livre.

## 20. Maestria de poderes

Separar a existência de um poder do domínio que o personagem possui sobre ele.

Um personagem poderá possuir controle de fogo desde o nascimento, mas inicialmente não saber utilizá-lo com eficiência.

A maestria poderá influenciar:

- Precisão.
- Intensidade.
- Controle.
- Estabilidade.
- Consumo energético.
- Velocidade de manifestação.
- Alcance.
- Quantidade de manifestações simultâneas.
- Complexidade das formas.
- Duração.
- Capacidade de redirecionamento.
- Resistência à interrupção.

O criador deve poder escolher quais aspectos evoluem.

Não aumentar automaticamente todas as propriedades de um poder sempre que o personagem treinar.

## 21. Descoberta de técnicas

O personagem poderá descobrir aplicações de poderes existentes.

Exemplo:

Um manipulador de gelo começa sabendo congelar objetos pequenos.

Após treinamento, poderá descobrir:

- Revestimento corporal de gelo.
- Projéteis congelantes.
- Barreiras.
- Congelamento ambiental.
- Plataformas de gelo.
- Armas moldadas.
- Congelamento em área.

Essas técnicas devem utilizar as operações permitidas pelo poder.

Implementar descoberta através de:

- Modelos de aplicações autorizadas.
- Combinações válidas de verbos.
- Exploração de parâmetros.
- Aprendizado com outros personagens.
- Observação de técnicas.
- Condições de evolução.
- Acontecimentos.
- Experimentação simulada.

Não permitir que a IA invente operações inexistentes no motor.

Uma técnica descoberta deve gerar dados ou grafos válidos, compiláveis e reutilizáveis.

A descoberta poderá ser automática ou depender da aprovação do criador.

## 22. Aquisição, transferência e perda de poderes

Permitir personagens adquirirem novos poderes durante sua existência.

Fontes possíveis:

- Herança.
- Treinamento.
- Artefatos.
- Absorção.
- Contratos sobrenaturais.
- Mutações.
- Transformações.
- Concessão por outra entidade.
- Exposição ambiental.
- Acontecimentos históricos.
- Descobertas.
- Fusão com outras entidades.

Também permitir:

- Roubo de poderes.
- Cópia temporária.
- Cópia permanente.
- Supressão.
- Selamento.
- Perda parcial.
- Perda definitiva.
- Recuperação.
- Transferência voluntária.

Todas essas operações devem respeitar permissões, imunidades e leis definidas pelo criador.

## 23. Evolução por transformações

Integrar ao sistema existente de formas alternativas.

Cada transformação poderá possuir:

- Aparência própria.
- Anatomia própria.
- Poderes disponíveis.
- Propriedades modificadas.
- Animações.
- Efeitos visuais.
- Efeitos sonoros.
- Condições de ativação.
- Condições de encerramento.
- Duração.
- Custos.
- Consequências.

Permitir transformações:

- Voluntárias.
- Involuntárias.
- Temporárias.
- Permanentes.
- Progressivas.
- Reversíveis.
- Irreversíveis.

Uma transformação poderá evoluir independentemente da forma original.

Definir explicitamente quais propriedades, equipamentos, memórias e estados são preservados na transição.

## 24. Editor visual de regras evolutivas

Criar uma oficina específica para configurar a evolução.

A interface deve oferecer:

- Lista de propriedades evolutivas.
- Gráfico de crescimento.
- Condições.
- Gatilhos.
- Recompensas.
- Custos.
- Limites.
- Estágios.
- Dependências.
- Histórico de mudanças.
- Simulação antecipada.
- Bancada de testes.

Disponibilizar três modos:

### Simples

Selecionar gatilho, condição e resultado através de campos visuais.

### Avançado

Combinar múltiplas condições, curvas, estágios e efeitos.

### Especialista

Utilizar grafos do motor existente.

Exemplo de configuração:

- Gatilho: receber dano de fogo.
- Condição: sobreviver ao ataque.
- Resultado: aumentar resistência térmica permanente em 0,5%.
- Limite: 90%.
- Intervalo mínimo: 10 segundos.
- Retorno decrescente: ativado.
- Registrar mudança histórica: ativado.

Nenhum código específico do personagem deverá ser necessário.

## 25. Eventos evolutivos

Disponibilizar gatilhos como:

- Ao treinar.
- Ao utilizar um poder.
- Ao vencer.
- Ao perder.
- Ao sobreviver.
- Ao receber dano.
- Ao bloquear.
- Ao descansar.
- Ao meditar.
- Ao estudar.
- Ao envelhecer.
- Ao consumir um item.
- Ao adquirir um artefato.
- Ao entrar em determinada dimensão.
- Ao mudar de forma.
- Ao atingir determinada propriedade.
- Ao estabelecer uma relação.
- Ao concluir um objetivo.
- Ao participar de um acontecimento.

Resultados possíveis:

- Aumentar ou reduzir propriedades.
- Adquirir ou remover poderes.
- Desbloquear aplicações.
- Alterar limites.
- Modificar curvas de crescimento.
- Transformar.
- Alterar aparência.
- Alterar comportamento.
- Alterar resistências.
- Modificar um equipamento.
- Criar um novo estágio evolutivo.
- Disparar outro acontecimento.

# PARTE IV | EVOLUÇÃO AUTÔNOMA DOS NPCs

## 26. Igualdade entre jogador e inteligência artificial

NPCs devem utilizar os mesmos sistemas de propriedades, poderes, itens, inventário, combate e evolução que o jogador.

Não conceder poderes artificialmente à IA apenas para acompanhar o jogador.

Não aumentar automaticamente os atributos de todos os inimigos conforme o jogador evolui.

Escalonamento de dificuldade poderá existir somente como regra opcional do universo.

## 27. Objetivos individuais

Cada entidade autônoma poderá possuir objetivos próprios:

- Tornar-se mais forte.
- Dominar determinado poder.
- Proteger uma pessoa.
- Proteger uma cidade.
- Encontrar um artefato.
- Vingar-se.
- Superar outro personagem.
- Fundar uma organização.
- Conquistar território.
- Estudar fenômenos.
- Sobreviver.
- Desenvolver uma técnica.
- Encontrar um mentor.
- Recuperar capacidades perdidas.

Os objetivos devem influenciar as decisões de treinamento, exploração, combate e aquisição de equipamentos.

Utilizar a IA de objetivos e seleção de ações existente.

## 28. Rotinas autônomas

Um personagem poderá, sem intervenção do jogador:

- Treinar.
- Descansar.
- Explorar.
- Procurar equipamentos.
- Aprender técnicas.
- Lutar.
- Fugir de ameaças.
- Procurar mentores.
- Formar alianças.
- Recrutar companheiros.
- Alterar seus objetivos.
- Viajar entre regiões.
- Participar de acontecimentos.
- Evoluir seus poderes.
- Proteger ou atacar territórios.

As decisões devem considerar personalidade, conhecimento, recursos, condições físicas, objetivos, riscos e relações.

Não permitir que a IA saiba automaticamente onde todos os artefatos estão.

## 29. Aprendizado entre personagens

Permitir relações de mestre e aprendiz.

Um personagem poderá:

- Ensinar uma técnica.
- Demonstrar uma aplicação de poder.
- Compartilhar conhecimentos.
- Treinar outro personagem.
- Aprender observando um combate.
- Desenvolver versões próprias de técnicas compatíveis.
- Recusar ensinamentos.
- Abandonar seu mestre.

O aprendizado de técnicas não significa necessariamente adquirir o poder que as origina.

Um humano comum poderá aprender artes marciais observando Jhon Black, mas não deverá adquirir Energia Vermelha sem uma regra que permita isso.

## 30. Simulação distante

O universo deve continuar evoluindo enquanto o jogador estiver em outras regiões ou mundos, desde que a simulação esteja ativa.

Utilizar níveis de detalhe:

### Simulação completa

Personagens próximos ao jogador, com movimentação, física, combate e ações detalhadas.

### Simulação simplificada

Personagens distantes com decisões periódicas, rotinas e resolução simplificada de ações.

### Simulação abstrata

Entidades muito distantes com registros de atividades, treinamento, viagens, conflitos e progressão.

Heróis importantes devem preservar identidade individual mesmo fora da área renderizada.

Não resolver acontecimentos importantes apenas através de números aleatórios sem contexto.

A simulação distante deve considerar:

- Localização.
- Tempo disponível.
- Recursos.
- Objetivos.
- Condições.
- Relações.
- Riscos.
- Poderes.
- Equipamentos.
- Resultados anteriores.

Não contabilizar o mesmo treinamento simultaneamente na simulação completa e abstrata.

## 31. Passagem do tempo e evolução histórica

Permitir:

- Pausar.
- Jogar em tempo normal.
- Acelerar a simulação.
- Avançar horas.
- Avançar dias.
- Avançar anos.
- Avançar até determinado acontecimento.

O avanço de tempo deverá atualizar atividades, evolução, relações, objetos, acontecimentos e estados persistentes.

O jogo não precisa continuar executando fisicamente enquanto estiver fechado.

Ao reabrir, oferecer a opção de manter o universo exatamente como foi salvo ou simular um período escolhido pelo usuário.

Não avançar automaticamente o cânone sem autorização.

## 32. Histórico individual

Cada personagem deverá possuir uma cronologia consultável.

Registrar acontecimentos relevantes:

- Treinamentos significativos.
- Vitórias.
- Derrotas.
- Técnicas descobertas.
- Poderes adquiridos.
- Poderes perdidos.
- Transformações.
- Artefatos encontrados.
- Alianças.
- Rivalidades.
- Mudanças de objetivo.
- Eventos importantes.
- Evoluções significativas.

Permitir comparar o personagem atual com versões anteriores.

Disponibilizar visualização por período e restauração em cópia alternativa, sem apagar o histórico canônico.

# PARTE V | INTEGRAÇÃO COM OS UNIVERSOS

## 33. Universo principal persistente

Permitir que o usuário marque um universo como principal.

Dentro dele, poderão existir múltiplos mundos, regiões, planetas e dimensões.

Cada universo deve possuir:

- Relógio.
- Calendário.
- Regras.
- População.
- Personagens.
- Objetos.
- Acontecimentos.
- Relações.
- Histórico.
- Configurações de evolução.

Permitir controlar qualquer personagem autorizado, sem apagar sua progressão quando o controle for transferido à IA.

A troca de personagem deve preservar posição, inventário, objetivos, conhecimentos e estado atual.

## 34. Separação entre definição e existência

A biblioteca guarda modelos reutilizáveis.

O universo guarda as instâncias vivas.

Exemplo:

Jhon Black na biblioteca representa sua definição inicial.

Jhon Black no universo principal representa sua existência atual, incluindo acontecimentos, técnicas, equipamentos, relações e modificações.

Editar o modelo original não deve sobrescrever silenciosamente anos de evolução da instância.

Oferecer opções explícitas de:

- Atualizar somente a definição.
- Aplicar alterações selecionadas à instância.
- Criar uma variante.
- Criar um novo personagem.
- Restaurar propriedades específicas.
- Criar uma realidade alternativa.

## 35. Persistência e atualizações

Salvar:

- Inventários.
- Equipamentos.
- Objetos no chão.
- Recipientes.
- Proprietários.
- Integridade.
- Reservas energéticas.
- Poderes adquiridos.
- Técnicas descobertas.
- Propriedades evoluídas.
- Formas desbloqueadas.
- Regras de evolução.
- Treinamentos em andamento.
- Conhecimentos.
- Objetivos.
- Histórico.

Garantir compatibilidade com o sistema de atualização pelo GitHub.

Migrações devem preservar instâncias, referências e alterações individuais.

Não perder dados quando:

- Um mundo for descarregado.
- O jogador trocar de personagem.
- Um objeto mudar de proprietário.
- Uma entidade atravessar dimensões.
- Uma atualização for instalada.
- O jogo for encerrado durante uma gravação.

# PARTE VI | INTERFACE E TUTORIAIS

## 36. Ergonomia obrigatória

Todos os sistemas devem ser acessíveis sem conhecimento de programação.

Implementar:

- Campos com explicações.
- Exemplos editáveis.
- Presets.
- Pesquisa.
- Filtros.
- Tutoriais interativos.
- Validação em tempo real.
- Mensagens de erro compreensíveis.
- Desfazer e refazer.
- Pré-visualização.
- Testar agora.
- Duplicação de criações.
- Painéis redimensionáveis.

Garantir funcionamento adequado em resolução 1366 × 768 e 1280 × 720.

Não exigir edição direta de JSON para operações comuns.

## 37. Tutoriais práticos

Criar tutoriais que ensinem:

1. Criar uma espada.
2. Equipar e utilizar a espada.
3. Criar um artefato que concede poderes.
4. Criar um objeto com energia própria.
5. Criar uma mochila personalizada.
6. Configurar evolução física.
7. Configurar maestria energética.
8. Criar uma transformação desbloqueável.
9. Criar uma regra de adaptação a dano.
10. Configurar um NPC para treinar autonomamente.
11. Simular dez anos de evolução.
12. Inspecionar o histórico e comparar versões.

Cada tutorial deve permitir testar imediatamente o resultado.

# PARTE VII | CASOS OBRIGATÓRIOS DE VALIDAÇÃO

## 38. Caso A: Armadura encantada de Vilg Bronze

Criar a armadura como item independente.

Validar:

- Equipar.
- Desequipar.
- Soltar no chão.
- Transferir para outro personagem.
- Transportar.
- Destruir, se configurado.
- Detectar sua proximidade.
- Ressuscitar Vilg Bronze conforme sua regra.
- Impedir o retorno quando a condição não for satisfeita.
- Preservar o vínculo após salvar e carregar.

Não implementar a ressurreição por código exclusivo de Vilg Bronze.

Utilizar regras genéricas de objetos, eventos, condições e propriedades.

## 39. Caso B: Jhon Black

Preservar suas características estabelecidas: força sem teto narrativo, imortalidade e manipulação da Energia Vermelha.

Validar que:

- Sua força não precisa seguir progressão convencional.
- Sua imortalidade não depende de nível.
- Sua maestria energética pode evoluir independentemente.
- Aplicações novas podem ser descobertas, quando autorizado.
- Equipamentos podem ser utilizados ou ignorados.
- Sua identidade permanece após trocar de personagem.

## 40. Caso C: Espada evolutiva

Criar uma espada que:

- Armazena energia própria.
- Absorve energia de entidades derrotadas.
- Aumenta sua capacidade energética.
- Desbloqueia uma transformação ao alcançar um marco.
- Pode rejeitar portadores incompatíveis.
- Preserva toda sua evolução quando troca de proprietário.

Testar a transferência entre jogador e NPC.

## 41. Caso D: Herói iniciante

Criar um personagem inicialmente fraco, com grande potencial.

Configurar:

- Treinamento físico.
- Maestria de um poder.
- Objetivo de tornar-se mais forte.
- Evolução por experiência real.
- Limite de crescimento opcional.

Colocá-lo em um mundo e simular sua existência durante dez anos.

Verificar se ele toma decisões, treina, evolui, utiliza equipamentos e registra acontecimentos coerentes.

Repetir com sementes diferentes, sem exigir resultados idênticos.

## 42. Caso E: Entidade adaptativa

Criar uma entidade cuja resistência aumenta quando sobrevive a determinados ataques.

Validar evolução contra tipos diferentes de dano.

Permitir crescimento sem teto narrativo ou com limites configurados.

Verificar que um único impacto não seja contabilizado múltiplas vezes.

Validar a persistência das adaptações.

## 43. Caso F: Personagem que congela o ambiente

Criar uma entidade com controle térmico.

Configurar um poder passivo que:

- Detecta sua movimentação.
- Reduz a temperatura ao redor dos pés.
- Aplica congelamento a materiais compatíveis.
- Deixa um rastro visual.
- Pode evoluir em alcance, intensidade e duração.

Validar interação com objetos, personagens e cenário.

## 44. Caso G: A guerra pelo artefato

Criar um artefato único em uma região do mundo.

Configurar dois grupos de NPCs interessados em obtê-lo.

Validar:

- Descoberta.
- Deslocamento.
- Disputa.
- Coleta.
- Transferência.
- Utilização em combate.
- Perda de posse.
- Recuperação.
- Consequências históricas.

O jogador poderá participar ou apenas observar.

O resultado não deverá ser predeterminado.

# PARTE VIII | IMPLEMENTAÇÃO E DESEMPENHO

## 45. Arquitetura

Integrar os novos sistemas à arquitetura existente.

Separar:

- Definições de itens.
- Instâncias.
- Inventários.
- Equipamentos.
- Interações.
- Regras evolutivas.
- Estados de evolução.
- Atividades de treinamento.
- Histórico.

Os nomes de classes e serviços devem respeitar a arquitetura encontrada no repositório.

Evitar autoloads gigantes, dependências circulares e lógica de gameplay dentro das interfaces.

## 46. Otimização

Considerar o hardware de referência do projeto:

- Ryzen 7 7735HS.
- Radeon 680M integrada.
- 24 GB de RAM compartilhada.

Não processar todos os itens ou personagens a cada frame.

Utilizar:

- Eventos.
- Ticks escalonados.
- Cache.
- Índices espaciais.
- Simulação agregada.
- Processamento por lotes.
- Limites de execução de grafos.
- Atualização somente de entidades relevantes.
- Pooling para objetos temporários.
- Streaming de regiões.

Executar testes progressivos com 10, 50, 100 e 500 entidades registradas.

Distinguir entidades registradas, renderizadas, fisicamente ativas e simuladas abstratamente.

Medir desempenho real antes de estabelecer limites.

## 47. Segurança e consistência dos dados

Implementar testes contra:

- Duplicação involuntária de itens.
- Perda de referências.
- Recipientes inseridos dentro de si mesmos.
- Ciclos de propriedade.
- Acúmulo duplicado de modificadores.
- Evolução repetida pelo mesmo evento.
- Loops infinitos de gatilhos.
- Valores inválidos.
- Explosão numérica.
- Referências entre universos incompatíveis.
- Saves corrompidos.
- Falhas durante transferências.

Transferências devem ser transacionais.

Caso uma operação falhe, o objeto deve permanecer em seu estado anterior válido.

## 48. Ordem de implementação

Integrar ao roadmap existente em fatias verticais:

### Etapa A

Objetos físicos, propriedades, coleta, soltura e persistência.

### Etapa B

Inventário, recipientes, equipamentos e interação com combate.

### Etapa C

Oficina visual de objetos, poderes vinculados e artefatos.

### Etapa D

Regras de evolução, curvas, maestria e treinamento manual.

### Etapa E

Treinamento autônomo, objetivos, aprendizado e inventário de NPCs.

### Etapa F

Simulação distante, evolução histórica, descoberta de técnicas e integração com acontecimentos.

### Etapa G

Tutoriais, otimização, testes de regressão e polimento.

Cada etapa deverá produzir funcionalidades realmente utilizáveis.

Não iniciar todas simultaneamente.

## 49. Critério final de aceitação

O sistema somente será considerado completo quando eu conseguir, sem alterar código:

1. Criar um personagem inicialmente fraco.
2. Criar um poder personalizado para ele.
3. Criar uma espada sobrenatural.
4. Colocar a espada em uma região do mundo.
5. Configurar regras de evolução do personagem e da espada.
6. Assumir o controle do personagem.
7. Encontrar, pegar, equipar e utilizar a espada.
8. Treinar e descobrir aplicações do poder.
9. Entregar o personagem ao controle da IA.
10. Assumir o controle de outro personagem.
11. Avançar vários anos de simulação.
12. Reencontrar o personagem original com seu histórico, capacidades e equipamentos atualizados.
13. Participar de um acontecimento envolvendo ambos.
14. Salvar o universo.
15. Fechar e reabrir o jogo.
16. Confirmar que tudo permanece consistente.

Não considere a interface, por si só, evidência de implementação.

Documente funcionalidades reais, testes realizados, limitações encontradas, operações ainda ausentes e próximos passos.

O objetivo final não é criar um inventário tradicional nem um sistema genérico de níveis.

É permitir que personagens e objetos possuam uma existência própria dentro dos universos da FORJA, evoluindo, interagindo e produzindo histórias que eu possa criar, jogar ou simplesmente observar.
