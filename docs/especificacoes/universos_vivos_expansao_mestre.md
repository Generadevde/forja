# FORJA — EXPANSÃO MESTRE: A ERA DOS UNIVERSOS VIVOS

## 00. MANDATO PRINCIPAL

Claude, chegamos a uma nova etapa conceitual do FORJA.

Até agora, desenvolvemos ferramentas capazes de criar personagens, poderes, objetos, regras, acontecimentos, sistemas de evolução, combates e experiências individuais. Entretanto, precisamos estabelecer um propósito central que conecte tudo isso.

O FORJA deverá se tornar uma plataforma pessoal, offline, de criação, simulação, exploração e vivência de universos tridimensionais persistentes.

Não quero que o FORJA seja simplesmente um editor, uma coleção de arenas, um simulador textual ou um RPG convencional.

Quero que ele seja um lugar onde minhas criações possam existir de verdade, interagir, evoluir, construir suas próprias histórias e onde eu possa entrar fisicamente para viver essas histórias.

O mundo deve continuar tendo significado mesmo quando não estou controlando um personagem.

O princípio fundamental é:

**Criar → Introduzir no universo → Simular → Observar → Jogar → Intervir → Descobrir → Preservar.**

Este documento complementa as especificações anteriores. Não invalida nem substitui automaticamente os sistemas existentes.

Antes de implementar:

- Leia o repositório inteiro e identifique a versão atual.
- Leia ARCHITECTURE.md, PROJECT_STATE.md, DECISIONS.md, PROBLEMAS.md e TESTS.md.
- Leia docs/FORJA_documento_mestre_v1.4.md.
- Leia docs/especificacoes/anexo_mestre_expansao.md.
- Leia docs/RASTREABILIDADE_ANEXO.md.
- Leia docs/DESEMPENHO.md.
- Identifique sistemas já existentes, parcialmente implementados e ausentes.
- Atualize a matriz de rastreabilidade com base no código real, não apenas na documentação.
- Preserve as criações, saves, oficinas, testes, funcionalidades e compatibilidade existentes.

Não crie outro projeto Godot. Não modifique o Genera ou outros projetos.

Não quero reconstruções desnecessárias, sistemas duplicados, funcionalidades falsas, interfaces sem implementação ou acontecimentos que apenas fingem ter ocorrido.

Implemente por etapas funcionais, integradas e verificáveis.

---

# 01. IDENTIDADE DO FORJA

O FORJA possui seis pilares fundamentais:

1. CRIAR: materializar personagens, poderes, criaturas, objetos, espécies, construções, civilizações e regras.
2. VIVER: controlar diretamente um personagem e experimentar o universo como um RPG.
3. OBSERVAR: acompanhar personagens, acontecimentos, guerras e civilizações.
4. SIMULAR: permitir que o universo evolua autonomamente.
5. INTERVIR: alterar destinos, introduzir acontecimentos e modificar leis.
6. PRESERVAR: guardar a história, as consequências e a identidade das criações.

Não existe obrigação de um protagonista fixo, campanha linear ou objetivo final universal.

Posso criar um universo de super-heróis hoje, um universo medieval amanhã e um universo cósmico posteriormente.

O motor deve permanecer genérico.

Não impor mana, níveis, classes, raridades, mortalidade, fome, economia, moralidade ou progressão a todos os universos.

Essas características devem ser configuráveis pelas regras de cada universo.

---

# 02. O MUNDO PRINCIPAL — MAIN WORLD

Cada universo poderá possuir um Mundo Principal.

O Mundo Principal será o núcleo físico e persistente onde as criações do usuário coexistem.

Não será uma arena ampliada.

Será um mundo aberto contínuo, gigantesco, explorável e dividido em regiões, territórios e chunks.

O Mundo Principal deve permitir:

- Exploração física.
- Viagens de longa distância.
- Cidades e civilizações.
- Personagens autônomos.
- Heróis e vilões.
- Criaturas e espécies.
- Artefatos espalhados pelo território.
- Construções habitáveis.
- Organizações e facções.
- Acontecimentos espontâneos.
- Guerras e disputas.
- Descobertas e transformações.
- História persistente.
- Expansão territorial.
- Conexão com outros mundos e dimensões.

O mundo não deve ser recriado toda vez que o jogador entra.

Ao sair e retornar, encontrar as consequências das ações anteriores.

Cada universo terá seu próprio Mundo Principal, suas próprias regras, relógio, calendário, história, instâncias e arquivos de persistência.

Permitir criar múltiplos universos sem misturar automaticamente seus cânones.

---

# 03. DIMENSÕES E ESCALA DO MUNDO

Quero uma sensação verdadeira de magnitude.

Adote inicialmente os seguintes parâmetros como proposta configurável, sujeita a validação técnica:

- Chunk horizontal padrão: 256 × 256 metros.
- Subdivisões menores para física, navegação e atualização localizada.
- Mundo padrão: 512 × 512 chunks.
- Dimensões equivalentes: 131,072 × 131,072 quilômetros de extensão linear, ou seja, aproximadamente 131 km de lado.
- Área total aproximada: 17.180 km².
- Mundo colossal: 1024 × 1024 chunks.
- Área aproximada do mundo colossal: 68.719 km².

Oferecer presets:

| Preset | Chunks por eixo | Extensão aproximada |
|---|---:|---:|
| Compacto | 32 | 8,2 km |
| Regional | 64 | 16,4 km |
| Grande | 128 | 32,8 km |
| Continental | 256 | 65,5 km |
| Épico | 512 | 131,1 km |
| Colossal | 1024 | 262,1 km |

Permitir valores personalizados.

Esses tamanhos representam o espaço disponível, não a quantidade de chunks carregados simultaneamente.

Não gerar antecipadamente todos os chunks.

Utilizar geração determinística por seed e armazenamento esparso das alterações.

Não obrigar o jogador a percorrer centenas de quilômetros caminhando. Permitir viagens por poderes, montarias, veículos, portais e outros meios configuráveis.

A arquitetura deve suportar expansões futuras, inclusive múltiplos continentes, planetas e dimensões.

Para escalas astronômicas, utilizar mapas e sistemas de coordenadas separados, conectados por transições coerentes.

---

# 04. SISTEMA DE CHUNKS E STREAMING

Este sistema é crítico.

Não implementar chunks apenas para o terreno.

Toda a experiência precisa respeitar regiões de processamento e orçamento computacional.

Criar ou ampliar um gerenciador de streaming responsável por:

- Terreno.
- Vegetação.
- Água.
- Construções.
- Colisões.
- Navegação.
- Personagens.
- Criaturas.
- Itens.
- Física.
- Efeitos de poderes.
- Iluminação.
- Áudio.
- Eventos.
- Objetos destrutíveis.

Separar:

- Chunks conhecidos.
- Chunks gerados.
- Chunks armazenados.
- Chunks carregados.
- Chunks visíveis.
- Chunks fisicamente ativos.
- Chunks com simulação lógica.

Essas categorias não são equivalentes.

Um chunk pode estar visível sem possuir física completa.

Um personagem pode existir e viajar sem possuir uma representação tridimensional carregada.

Configuração inicial experimental:

- Núcleo físico: até 3 × 3 chunks, sujeito ao orçamento real.
- Região visual próxima: até 5 × 5 chunks.
- Região visual intermediária: até 9 × 9 chunks com LOD.
- Horizonte distante: malhas simplificadas de regiões agregadas.
- Restante do universo: dados persistentes e simulação lógica.

Os raios devem ser adaptáveis ao hardware e configuráveis pelo usuário.

Implementar:

- Carregamento progressivo.
- Fila de prioridades.
- Pré-carregamento na direção do movimento.
- Histerese para evitar carregar e descarregar repetidamente.
- Cancelamento de trabalhos desnecessários.
- Cache limitado por memória.
- Orçamento de geração por frame.
- Geração matemática e preparação de dados em threads quando seguro.
- Aplicação de alterações na cena pela thread apropriada.
- Reutilização de objetos.
- Descarregamento efetivo de referências.
- Telemetria de streaming.

Implementar coordenadas globais baseadas em identificadores de chunks e posições locais.

Avaliar floating origin para evitar perda de precisão em grandes distâncias.

A mudança de origem deve preservar projéteis, portais, campos, personagens, construções, câmera, navegação e coordenadas persistentes.

---

# 05. TERRENO E GEOGRAFIA

Criar um gerador procedural determinístico, expansível e editável.

O terreno não pode parecer uma coleção de arenas desconectadas.

A geografia precisa apresentar continuidade e identidade.

Elementos:

- Continentes.
- Ilhas.
- Oceanos.
- Praias.
- Planícies.
- Colinas.
- Montanhas.
- Cordilheiras.
- Vales.
- Desfiladeiros.
- Lagos.
- Rios conectados.
- Cachoeiras.
- Florestas.
- Desertos.
- Regiões congeladas.
- Pântanos.
- Vulcões.
- Cavernas.
- Ilhas flutuantes.
- Regiões sobrenaturais.
- Territórios corrompidos.
- Ruínas antigas.

Utilizar camadas de geração:

1. Geografia continental.
2. Elevação.
3. Temperatura.
4. Umidade.
5. Hidrografia.
6. Biomas.
7. Materiais.
8. Vegetação.
9. Recursos.
10. Estruturas naturais.
11. Civilizações e pontos de interesse.

Evitar costuras entre chunks, rios interrompidos artificialmente e mudanças bruscas de bioma sem justificativa.

Gerar a geografia macro antes dos detalhes locais.

Permitir que as civilizações influenciem a geração de estradas e estruturas, respeitando a geografia.

Manter a estética low poly estilizada, com identidade artística própria, boa iluminação e silhuetas reconhecíveis.

Não confundir low poly com cenário vazio ou visual provisório permanente.

---

# 06. FORJA DE MUNDOS

Criar uma oficina específica para mundos.

Modos de criação:

- Mundo vazio.
- Mundo plano.
- Mundo procedural por seed.
- Mundo criado manualmente.
- Mundo baseado em template.
- Duplicação de mundo.
- Importação compatível.
- Expansão de mundo existente.

Ferramentas:

- Elevar e abaixar terreno.
- Suavizar.
- Nivelar.
- Pintar materiais.
- Definir biomas.
- Inserir rios e lagos.
- Criar montanhas.
- Distribuir vegetação.
- Criar cavernas conforme tecnologia disponível.
- Posicionar cidades e vilas.
- Construir estradas.
- Definir fronteiras.
- Distribuir recursos.
- Inserir ruínas e templos.
- Criar pontos de interesse.
- Configurar gravidade e condições especiais.
- Configurar clima e iluminação.
- Criar locais de surgimento.

Possuir pincéis com tamanho, intensidade, forma e transição configuráveis.

Permitir edição em escala local e continental.

Exibir mapa macro, divisão regional e informações do chunk selecionado.

Implementar desfazer/refazer, histórico e visualização das alterações.

Não apagar modificações do usuário ao regenerar uma região.

---

# 07. POVOAMENTO E CIVILIZAÇÕES

O mundo precisa possuir civilizações verdadeiras, não apenas prédios decorativos e NPCs espalhados aleatoriamente.

Criar definições configuráveis de civilização.

Cada civilização poderá possuir:

- Nome.
- Bandeira.
- Símbolos.
- Espécies predominantes.
- Cultura.
- Idioma fictício.
- Crenças.
- Valores.
- Tecnologia.
- Arquitetura.
- Governo.
- Líderes.
- População.
- Recursos.
- Riqueza.
- Territórios.
- Leis.
- Relações diplomáticas.
- Organização militar.
- Organizações internas.
- Conhecimento de poderes.
- História.
- Tradições.
- Objetivos coletivos.

Permitir civilizações medievais, modernas, futuristas, mágicas, alienígenas e híbridas.

Nenhuma civilização precisa obrigatoriamente seguir um sistema humano convencional.

Cada civilização poderá possuir objetivos:

- Expandir território.
- Proteger sua população.
- Buscar recursos.
- Descobrir tecnologias.
- Desenvolver técnicas.
- Encontrar artefatos.
- Formar alianças.
- Conquistar cidades.
- Sobreviver a crises.
- Investigar ameaças.
- Proteger ou perseguir personagens.
- Construir monumentos.

Implementar decisões coletivas com regras e consequências persistentes.

O criador poderá editar, fundar, dividir, unir ou extinguir civilizações, respeitando as regras configuradas.

---

# 08. CIDADES E ASSENTAMENTOS

Criar um sistema hierárquico de assentamentos:

- Acampamento.
- Aldeia.
- Vila.
- Cidade.
- Fortaleza.
- Capital.
- Metrópole.
- Estação.
- Colônia.
- Estrutura especial.

Cada assentamento possuirá identidade própria:

- Nome.
- Localização.
- População.
- Civilização associada.
- Governo local.
- Construções.
- Serviços.
- Riqueza.
- Segurança.
- Estoques.
- História.
- Relações.
- Personagens importantes.

Geração procedural contextual de:

- Casas.
- Ruas.
- Praças.
- Mercados.
- Hospitais ou equivalentes.
- Templos.
- Escolas.
- Bibliotecas.
- Quartéis.
- Arenas.
- Academias de combate.
- Torres.
- Palácios.
- Oficinas.
- Estalagens.
- Armazéns.
- Fazendas.
- Portos.
- Sistemas defensivos.
- Sedes de organizações.

As cidades devem possuir planejamento espacial coerente.

Edifícios relevantes precisam permitir entrada e interação física.

Utilizar interiores modulares, carregados conforme necessidade.

Não exigir interiores detalhados para cada construção distante.

Permitir que assentamentos cresçam, prosperem, sofram ataques, sejam destruídos, reconstruídos, abandonados ou conquistados.

Essas mudanças precisam aparecer fisicamente quando eu visitar o local.

---

# 09. CONSTRUÇÕES E DESTRUIÇÃO

Criar uma oficina de construções reutilizando as ferramentas modulares existentes quando possível.

Permitir:

- Construção por módulos.
- Posicionamento livre ou em grade.
- Paredes.
- Pisos.
- Tetos.
- Portas.
- Janelas.
- Escadas.
- Estruturas personalizadas.
- Móveis.
- Objetos funcionais.
- Grupos e blueprints.
- Simetria.
- Duplicação.
- Preenchimento de áreas.
- Alteração de materiais.
- Importação de modelos seguros, quando disponível.

Construções podem possuir:

- Proprietários.
- Habitantes.
- Finalidade.
- Integridade.
- Resistência.
- Materiais.
- Acessos.
- Inventários.
- Reservas energéticas.
- Proteções.
- Gatilhos.
- Propriedades personalizadas.

Integrar destruição física modular.

Se um personagem destruir uma torre:

- A torre deve sofrer dano real.
- Sua geometria deve refletir o estado.
- Partes podem desabar dentro do orçamento físico.
- Fragmentos podem ser consolidados em ruínas.
- Colisões e navegação precisam ser atualizadas.
- O acontecimento deve afetar os habitantes e proprietários.
- A destruição deve permanecer ao retornar.

Não simular destruição exclusivamente como porcentagem em um relatório.

A destruição de terreno, crateras e alterações geológicas poderá ser introduzida por etapas, sem exigir um motor voxel completo desde o primeiro momento.

---

# 10. POPULAÇÃO E ESPÉCIES

Separar habitantes comuns, personagens importantes, criaturas e populações agregadas.

Não impor que toda população seja composta por heróis.

Criar ou expandir uma Forja de Espécies.

Uma espécie poderá possuir:

- Aparência.
- Anatomia.
- Proporções.
- Altura.
- Peso.
- Expectativa de vida.
- Desenvolvimento.
- Reprodução.
- Resistências.
- Necessidades.
- Habitat.
- Alimentação.
- Locomoção.
- Sentidos.
- Inteligência.
- Poderes naturais.
- Propriedades hereditárias.
- Comportamentos.
- Afinidades.
- Organização social.

Permitir humanos, alienígenas, animais, monstros, seres artificiais, entidades energéticas, divindades e espécies inventadas.

Necessidades como fome, sono, sede, reprodução e envelhecimento devem ser opcionais por espécie e universo.

A população distante poderá ser representada por grupos e estatísticas.

Entretanto, personagens importantes devem manter identidade individual e persistente independentemente da distância.

Quando um civil se tornar relevante para a história, promover sua representação para uma instância individual persistente, sem duplicações.

---

# 11. PERSONAGENS VIVOS E IDENTIDADE PERSISTENTE

A biblioteca global guarda definições.

O universo guarda instâncias vivas.

Essa separação deve ser absoluta e consistente.

Cada personagem importante deve possuir:

- Identificador único.
- Definição de origem.
- Nome.
- Aparência.
- Espécie.
- Idade.
- Propriedades.
- Poderes.
- Técnicas.
- Transformações.
- Personalidade.
- Objetivos.
- Inventário.
- Equipamentos.
- Relações.
- Reputação.
- Conhecimento.
- Memórias relevantes.
- Localização global.
- Posição local.
- Destino atual.
- Estado de viagem.
- Atividade atual.
- Estado físico.
- Histórico.
- Organização.
- Civilização.
- Estado de evolução.
- Estado de vida, morte ou retorno.

Reutilizar e ampliar EntityState, UniverseSession, NpcLife, EvolutionSystem e demais equivalentes reais.

Um herói não pode existir em dois locais simultaneamente, exceto quando seus poderes e regras permitirem cópias, projeções ou manifestações explicitamente distintas.

Ao descarregar um chunk, não destruir a identidade do personagem.

Ao carregar o chunk novamente, restaurar sua representação a partir de seu estado real.

Editar uma definição na biblioteca não deve apagar a evolução individual do personagem.

Oferecer atualização seletiva, variante, nova instância e realidade alternativa.

---

# 12. HERÓIS, VILÕES E PERSONAGENS IMPORTANTES

Quero que o mundo possua seus próprios protagonistas e antagonistas.

Eles não devem existir somente para servir ao jogador.

Cada herói ou vilão pode possuir:

- Motivações pessoais.
- Ambições.
- Rivalidades.
- Aliados.
- Mentores.
- Aprendizes.
- Traumas fictícios.
- Crenças.
- Limites morais configuráveis.
- Preferências.
- Medos.
- Responsabilidades.
- Objetivos de curto, médio e longo prazo.
- Estilo de combate.
- Potencial.
- Formas de evolução.
- Relacionamento com civilizações.
- Fama.
- Influência.
- Autoridade.

Heróis podem proteger cidades, viajar, treinar, investigar mistérios, procurar artefatos e enfrentar ameaças.

Vilões podem formar organizações, perseguir inimigos, conquistar territórios, buscar conhecimento, roubar artefatos ou perseguir outros objetivos.

Não estabelecer que todo herói é bom e todo vilão é mau.

O comportamento deve decorrer de personalidade, objetivos, relações e regras.

Personagens podem mudar ao longo do tempo.

Permitir inserir personagens manualmente, gerar novos mediante regras ou utilizar combinações de ambos.

Distinguir origem:

- AUTORAL.
- GERADO.
- POPULAÇÃO.
- TESTE.

Personagens gerados não devem invadir automaticamente um universo estritamente autoral quando isso estiver desabilitado.

---

# 13. INTELIGÊNCIA ARTIFICIAL E OBJETIVOS

A inteligência artificial deve possuir uma camada de vida além do combate.

Reutilizar a IA existente e suas intenções de controle.

Não criar uma IA paralela que utilize regras incompatíveis com o jogador.

Arquitetura proposta:

- Percepção.
- Conhecimento.
- Memória.
- Personalidade.
- Necessidades opcionais.
- Objetivos.
- Planejamento.
- Seleção por utilidade.
- Execução.
- Avaliação de resultado.
- Replanejamento.

Exemplo de objetivo:

Encontrar um artefato lendário.

Esse objetivo pode exigir:

1. Descobrir que o artefato existe.
2. Encontrar uma pista.
3. Identificar uma região.
4. Planejar uma rota.
5. Viajar até a região.
6. Investigar locais.
7. Enfrentar obstáculos ou adversários.
8. Recuperar o artefato.
9. Decidir como utilizá-lo.
10. Reagir às consequências.

Outros objetivos:

- Tornar-se mais forte.
- Encontrar um mestre.
- Ensinar um aprendiz.
- Proteger alguém.
- Encontrar um rival.
- Vingar um acontecimento.
- Formar uma organização.
- Construir uma base.
- Conquistar um território.
- Investigar uma ameaça.
- Fugir.
- Recuperar um objeto.
- Obter riqueza.
- Aprender uma técnica.
- Explorar uma dimensão.
- Sobreviver.
- Descansar.
- Buscar aliados.
- Cumprir uma promessa.

Objetivos devem possuir prioridade, progresso, pré-condições, ações possíveis, condições de sucesso, falha, abandono e replanejamento.

Um personagem pode possuir vários objetivos concorrentes.

A IA deve explicar, em uma interface de depuração, o que está fazendo e por quê.

---

# 14. AÇÕES REAIS, NÃO APENAS NARRATIVAS

Este é um dos requisitos mais importantes do projeto.

Se Killast possui o objetivo de encontrar Jhon Black, não quero que o sistema apenas escreva que Killast está procurando Jhon Black.

Quero que:

- Killast exista em uma localização real.
- Utilize seu conhecimento disponível.
- Procure informações.
- Planeje uma viagem.
- Desloque-se.
- Atravesse regiões.
- Procure o personagem.
- Interaja com outros habitantes.
- Use seus poderes quando necessário.
- Enfrente obstáculos.
- Encontre ou não encontre seu alvo.
- Tome decisões diante do resultado.

Quando eu observar Killast, quero vê-lo executando fisicamente essas ações.

O relatório deve ser consequência da ação, não substituto dela.

A simulação distante poderá simplificar a execução, mas não poderá inventar resultados arbitrários.

Deve existir uma cadeia causal verificável contendo:

- Quem agiu.
- Qual era seu objetivo.
- Onde estava.
- O que sabia.
- Quais recursos possuía.
- Qual ação executou.
- Quanto tempo levou.
- Qual foi o resultado.
- Quais consequências ocorreram.

Não permitir conhecimento onisciente por padrão.

Se Black mudou de localização sem Killast descobrir, Killast pode procurar no lugar errado.

Se Killast estiver viajando e eu assumir seu controle, quero continuar exatamente daquela viagem.

---

# 15. NAVEGAÇÃO E VIAGENS AUTÔNOMAS

Resolver as limitações atuais da navegação regional e viagens autônomas.

Implementar navegação hierárquica:

- Grafo global de regiões.
- Rotas continentais.
- Estradas.
- Travessias.
- Portais.
- Caminhos locais.
- Navegação física próxima.
- Desvio de obstáculos.
- Atualização localizada após destruição ou construção.

A navegação não pode depender de uma única NavMesh gigantesca cobrindo o continente inteiro.

Utilizar navegação por regiões e conexões entre elas.

Personagens poderão escolher diferentes formas de viagem:

- Caminhar.
- Correr.
- Voar.
- Nadar.
- Escalar.
- Teletransportar.
- Utilizar portais.
- Utilizar veículos.
- Utilizar montarias.
- Utilizar poderes de movimento personalizados.

As opções dependem das capacidades reais de cada personagem.

Um personagem comum não deve atravessar um oceano como se possuísse voo.

Um personagem extremamente veloz deve possuir representação compatível com sua escala, utilizando transições e varreduras apropriadas para evitar quebrar física e streaming.

Uma viagem distante deve possuir rota, progresso, duração, posição estimada e possíveis interrupções.

Ao aproximar a câmera ou assumir o personagem, converter esse progresso em representação física coerente.

---

# 16. NÍVEIS DE SIMULAÇÃO

Expandir UniverseSession e DistantSim.

Criar níveis distintos de processamento, sem duplicar personagens ou criar fontes concorrentes de verdade.

## Nível A — Simulação física completa

Para personagens próximos ou diretamente observados.

- Corpo tridimensional.
- Colisões.
- Navegação local.
- Animações.
- Combate completo.
- Poderes.
- Projéteis.
- Física.
- Interações.
- Percepção detalhada.

## Nível B — Simulação simplificada

Para personagens próximos o suficiente para serem relevantes, mas fora do núcleo físico.

- Posição e deslocamento.
- Navegação simplificada.
- Objetivos.
- Percepção reduzida.
- Interações relevantes.
- Combate simplificado quando necessário.
- Evolução.
- Inventário.
- Decisões com frequência menor.

## Nível C — Simulação individual distante

Para personagens importantes em regiões não carregadas.

- Identidade completa.
- Localização.
- Rotas.
- Objetivos.
- Treinamento.
- Evolução.
- Conhecimento.
- Relações.
- Disputas.
- Acontecimentos relevantes.
- Consequências persistentes.

## Nível D — Simulação agregada

Para populações comuns e sistemas coletivos.

- População.
- Produção.
- Consumo.
- Migração.
- Crescimento.
- Economia.
- Recursos.
- Segurança.
- Desenvolvimento.
- Conflitos coletivos.

Os quatro níveis compartilham:

- Identidade.
- Relógio.
- Regras.
- Propriedades.
- Posse.
- História.
- Consequências.

Nunca simular a mesma instância simultaneamente em dois níveis.

Implementar transições testáveis entre níveis.

A importância narrativa, a proximidade, a observação e os acontecimentos podem alterar o nível de processamento.

Se uma batalha importante estiver prestes a acontecer, o jogador poderá optar por carregar a região e acompanhá-la fisicamente.

A representação simplificada não precisa reproduzir exatamente o resultado de uma luta física, mas deve respeitar as mesmas capacidades, regras e condições.

Registrar qual nível produziu cada acontecimento relevante.

---

# 17. RELAÇÕES, CONHECIMENTO E MEMÓRIAS

Criar relações individuais e coletivas.

Tipos configuráveis:

- Amizade.
- Rivalidade.
- Inimizade.
- Respeito.
- Confiança.
- Medo.
- Lealdade.
- Parentesco.
- Mentoria.
- Amor.
- Gratidão.
- Dívida.
- Aliança.
- Neutralidade.

Permitir relações unilaterais.

A pode admirar B enquanto B despreza A.

Memórias importantes devem possuir:

- Participantes.
- Local.
- Data.
- Acontecimento.
- Intensidade.
- Consequência.
- Conhecimento associado.

Implementar um sistema de conhecimento limitado.

NPCs podem saber de:

- Pessoas.
- Lugares.
- Artefatos.
- Técnicas.
- Ameaças.
- Organizações.
- Acontecimentos.
- Rotas.

Conhecimento pode ser obtido por observação, diálogo, investigação, documentos, rumores ou poderes específicos.

Rumores podem possuir informações incompletas, desatualizadas ou equivocadas.

Distinguir verdade do universo e aquilo que cada personagem acredita.

Não armazenar cada ação insignificante para sempre.

Consolidar memórias comuns, preservando fatos importantes e relações causais.

---

# 18. DIÁLOGOS E INTERAÇÕES

Permitir interação física e significativa entre personagens.

Sistema inicial de diálogo estruturado:

- Apresentar-se.
- Perguntar por alguém.
- Solicitar informação.
- Pedir ajuda.
- Oferecer ajuda.
- Negociar.
- Comprar.
- Vender.
- Trocar.
- Convidar.
- Recrutar.
- Desafiar.
- Ensinar.
- Aprender.
- Ameaçar dentro da ficção.
- Recusar.
- Fazer promessas.

As opções devem depender do conhecimento, personalidade, relações e circunstâncias.

NPCs também devem utilizar essas interações entre si.

Uma IA de linguagem local poderá enriquecer os diálogos futuramente, mas não deve ser obrigatória nem controlar diretamente a verdade do mundo.

Toda ação decorrente de diálogo deve passar pelos sistemas reais de validação.

Não permitir que uma frase gerada por IA conceda um poder ou altere a posse de um artefato sem uma operação válida do motor.

---

# 19. ORGANIZAÇÕES E FACÇÕES

Criar uma Forja de Organizações.

Tipos possíveis:

- Guildas.
- Ordens.
- Academias.
- Exércitos.
- Clãs.
- Grupos de heróis.
- Organizações criminosas fictícias.
- Impérios.
- Seitas fictícias.
- Conselhos.
- Famílias.
- Equipes.
- Corporações.
- Organizações interdimensionais.

Cada organização pode possuir:

- Nome.
- Símbolo.
- Fundadores.
- Liderança.
- Hierarquia.
- Membros.
- Requisitos de entrada.
- Regras.
- Objetivos.
- Recursos.
- Territórios.
- Sedes.
- Inimigos.
- Aliados.
- Técnicas exclusivas.
- Poderes compartilhados.
- Artefatos.
- História.

NPCs poderão criar, ingressar, abandonar, dividir e disputar a liderança de organizações conforme suas motivações.

Permitir organizações que compartilham energia entre membros.

Permitir vincular propriedades e poderes à hierarquia, associação ou condição definida pelo criador.

Exemplo de validação: Cavaleiros do Mifi com uma reserva energética compartilhada, respeitando posse, alcance, limites e regras configuradas.

---

# 20. OBJETOS, ITENS E ARTEFATOS

Preservar a Oficina de Objetos e ampliar a integração com o mundo.

Distinguir definição de item e exemplar físico.

Um artefato lendário único não pode surgir duplicado aleatoriamente.

Cada exemplar pode possuir:

- Identidade.
- Nome.
- Aparência.
- Localização.
- Proprietário.
- Portador.
- Integridade.
- Energia.
- Propriedades.
- Poderes.
- Gatilhos.
- Regras.
- Vínculos.
- História.
- Evolução.
- Raridade opcional.
- Condições de uso.
- Restrições.
- Origem.

Estados possíveis:

- No chão.
- Equipado.
- Guardado.
- Transportado.
- Perdido.
- Selado.
- Destruído.
- Reconstruído.
- Em trânsito.
- Vinculado a uma entidade.
- Em outra dimensão.

NPCs devem conseguir procurar, encontrar, pegar, equipar, usar, transportar, guardar, negociar, proteger e disputar itens.

Um artefato pode permanecer perdido durante séculos.

Pode passar por vários proprietários.

Pode possuir uma localização desconhecida pelo jogador.

Pode ser recuperado por outro personagem antes de mim.

Pode possuir poderes próprios e modificar acontecimentos históricos.

Implementar eventualmente objetos conscientes, formas alternativas e artefatos capazes de assumir uma manifestação própria, sem obrigar todos os objetos a terem IA.

Exemplos de validação:

- Dashkan: cristal associado a operações temporais.
- Armadura de Vilg: retorno condicionado à existência e proximidade da armadura.
- Arma evolutiva: cresce mediante condições configuráveis.
- Artefato vinculado: só pode ser utilizado por portadores autorizados.

Não hardcodar esses nomes. Devem ser criações construídas sobre regras genéricas.

---

# 21. PODERES E INTERAÇÃO COM O MUNDO

Preservar PowerCompiler, PowerVM, grafos, verbos, aplicações, propriedades e permissões existentes.

O mundo deve reagir aos poderes.

Possibilidades:

- Destruir estruturas.
- Aplicar forças.
- Criar campos.
- Manipular gravidade.
- Criar portais.
- Alterar temperatura.
- Congelar superfícies.
- Produzir áreas perigosas.
- Alterar estados.
- Invocar entidades.
- Transformar objetos.
- Modificar propriedades ambientais.
- Transferir energia.
- Criar barreiras.
- Alterar o movimento.
- Curar.
- Restaurar.
- Distorcer o tempo local.

Implementar cada operação de maneira genérica e testável.

O editor deve indicar claramente quais operações estão disponíveis e quais ainda não são suportadas.

Poderes precisam funcionar para o jogador e para a IA.

Criar interações entre manifestações e materiais através de regras configuráveis.

Exemplos:

- Calor e gelo.
- Energia e barreira.
- Gravidade e projétil.
- Eletricidade e material condutor.
- Força e integridade estrutural.
- Telecinese e objetos físicos.

Não limitar narrativamente os personagens poderosos por conveniência técnica.

Separar limites técnicos, como orçamento de partículas e instruções, de limites das capacidades fictícias.

Um poder cósmico poderá afetar regiões distantes por representações hierárquicas, sem carregar fisicamente todos os chunks envolvidos.

---

# 22. EVOLUÇÃO, TREINAMENTO E PROGRESSÃO

Expandir EvolutionSystem sem criar uma progressão obrigatória.

Permitir diferentes formas de crescimento:

- Treinamento físico.
- Combate.
- Uso de poderes.
- Estudo.
- Meditação.
- Aprendizado com mestres.
- Observação.
- Pesquisa.
- Adaptação.
- Transformações.
- Artefatos.
- Condições especiais.
- Idade.
- Experiências.
- Linhagem.
- Acontecimentos.

Permitir personagens que:

- Possuem potencial limitado.
- Possuem potencial sem teto narrativo.
- Evoluem rapidamente.
- Evoluem lentamente.
- Não evoluem.
- Envelhecem.
- Não envelhecem.
- Regridem.
- Despertam novos poderes.
- Descobrem técnicas.
- Desenvolvem resistências.
- Abandonam habilidades.
- Tornam-se mestres.

NPCs devem evoluir autonomamente.

Um personagem criado hoje e encontrado daqui a cinquenta anos pode possuir novas técnicas, equipamentos, relações e objetivos.

A progressão deve ser rastreável.

Permitir comparar versões de um personagem e descobrir a origem de cada mudança.

Não permitir crescimento acidental causado por duplicação de modificadores ou processamento simultâneo em diferentes níveis de simulação.

---

# 23. HIERARQUIAS DE PODER

Criar um sistema opcional e configurável para representar a magnitude dos personagens.

Não impor um único power scaling universal.

Cada universo pode definir:

- Categorias.
- Títulos.
- Rankings.
- Propriedades avaliadas.
- Faixas.
- Critérios.
- Potencial.
- Especializações.
- Autoridades.
- Condições de reconhecimento.

Permitir hierarquias físicas, mágicas, espirituais, cósmicas e outras.

Separar:

- Poder real.
- Poder conhecido.
- Reputação.
- Potencial.
- Desempenho demonstrado.

Um personagem pode possuir poder absurdo e ser desconhecido pelo mundo.

Outro pode possuir grande reputação, mas estar sendo superestimado.

Permitir que habilidades específicas vençam personagens de magnitude superior por interação de regras, estratégias, fraquezas ou condições.

Não transformar toda batalha em comparação de um único número.

---

# 24. COMBATE NO MUNDO ABERTO

Expandir o combate existente para funcionar organicamente no Mundo Principal.

Permitir:

- Combate corpo a corpo.
- Armas.
- Poderes.
- Combate aéreo.
- Perseguições.
- Confrontos em cidades.
- Batalhas em montanhas.
- Emboscadas.
- Batalhas entre organizações.
- Guerras.
- Defesa de assentamentos.
- Combates entre escalas diferentes.
- Interferência de terceiros.
- Fuga.
- Rendição.
- Proteção de aliados.
- Destruição ambiental.

Não teleportar automaticamente os personagens para arenas quando começam uma luta no mundo principal.

O combate deve ocorrer onde os personagens se encontram.

Arenas continuam existindo como experiência independente e laboratório.

Resolver as limitações conhecidas de mira perfeita, feedback de combate físico, controles pouco claros, navegação, confronto de projéteis e persistência de efeitos conforme a fase correspondente.

Manter CombatResolver como autoridade central para dano e integridade.

---

# 25. ECONOMIA, RECURSOS E PROFISSÕES

Criar sistemas opcionais e configuráveis.

Não transformar obrigatoriamente o FORJA em simulador econômico.

Entretanto, civilizações que utilizam economia devem possuir coerência.

Recursos:

- Alimentos.
- Madeira.
- Pedra.
- Metais.
- Energia.
- Cristais.
- Recursos mágicos.
- Recursos personalizados.

Profissões:

- Agricultor.
- Comerciante.
- Artesão.
- Guerreiro.
- Guarda.
- Pesquisador.
- Mestre.
- Médico.
- Explorador.
- Construtor.
- Profissões inventadas.

Permitir produção, consumo, estoque, comércio, transporte e escassez.

Utilizar simulação agregada para atividades econômicas comuns distantes.

Personagens importantes e transações relevantes devem preservar identidade e histórico.

Uma cidade não precisa simular fisicamente cada grão produzido para possuir uma economia coerente.

Quando observada, deve apresentar atividades físicas representativas, vinculadas ao estado econômico real.

---

# 26. ACONTECIMENTOS EMERGENTES

Expandir EventDirector.

Separar três origens:

1. Acontecimentos autorais.
2. Acontecimentos procedurais.
3. Acontecimentos emergentes das ações dos personagens.

Exemplos:

- Descoberta de artefato.
- Chegada de uma ameaça.
- Formação de uma organização.
- Duelo entre rivais.
- Despertar de um poder.
- Destruição de uma cidade.
- Guerra entre civilizações.
- Traição.
- Aliança.
- Expedição.
- Desaparecimento.
- Retorno de personagem.
- Invasão dimensional.
- Transformação de uma região.

Um acontecimento deve possuir participantes, localização, condições, etapas, resultados e consequências.

O diretor não deve obrigar um personagem a vencer sem que as regras ou a intervenção autoral determinem isso.

Permitir acontecimentos que fracassam, mudam de direção ou são interrompidos.

Permitir que personagens reajam sem conhecimento perfeito de tudo.

O jogador pode:

- Participar.
- Observar.
- Ignorar.
- Intervir.
- Assumir outro participante.
- Criar uma realidade alternativa.
- Registrar o resultado.

Acontecimentos distantes devem operar sobre as instâncias reais.

Não criar cópias desnecessárias dos participantes.

---

# 27. RELÓGIO, CALENDÁRIO E HISTÓRIA

Criar um relógio global consistente por universo.

Permitir:

- Segundos.
- Minutos.
- Horas.
- Dias.
- Semanas.
- Meses.
- Anos.
- Eras.
- Calendários personalizados.

Separar o relógio global da escala temporal local de poderes.

Desacelerar o tempo de um personagem não deve necessariamente desacelerar todo o universo.

Oferecer:

- Tempo normal.
- Pausa.
- Aceleração.
- Avanço de horas.
- Avanço de dias.
- Avanço de anos.
- Avanço até um acontecimento.
- Avanço até um objetivo ser concluído.
- Avanço até encontrar determinado personagem.
- Avanço até uma condição ser satisfeita.

A aceleração extrema deve utilizar simulação apropriada, não simplesmente aumentar a física para milhares de vezes a velocidade normal.

Não avançar o universo enquanto o programa estiver fechado, salvo opção explícita futuramente implementada.

Criar sistema de notificações para acontecimentos importantes durante a passagem do tempo.

Permitir interromper a aceleração diante de condições configuráveis.

---

# 28. CRÔNICA UNIVERSAL

A história precisa ser consequência da simulação.

Criar uma crônica global pesquisável.

Registrar acontecimentos relevantes:

- Nascimentos.
- Mortes.
- Retornos.
- Descobertas.
- Evoluções.
- Batalhas.
- Guerras.
- Mudanças de liderança.
- Formação de organizações.
- Alterações territoriais.
- Transferência de artefatos.
- Construção de cidades.
- Destruição.
- Mudanças de regras.
- Intervenções do criador.

Cada registro deverá possuir data, local, participantes, causa, resultado e referências para as instâncias envolvidas.

Permitir consultar:

- História de um personagem.
- História de uma cidade.
- História de uma organização.
- História de um artefato.
- História de uma civilização.
- História de uma região.
- História de uma guerra.
- História completa do universo.

Não inventar fatos para tornar o relatório mais emocionante.

Caso seja utilizada IA para escrever uma narrativa, ela deverá transformar fatos registrados em texto, sem alterar a verdade do universo.

Distinguir fatos confirmados, rumores, previsões e anotações autorais.

---

# 29. MODOS DE EXPERIÊNCIA

Os modos devem compartilhar o mesmo universo e a mesma infraestrutura.

## Modo Jogador

Criar um personagem ou assumir um existente.

Experiência em terceira pessoa, com:

- Exploração.
- Combate.
- Poderes.
- Evolução.
- Inventário.
- Equipamentos.
- Diálogos.
- Objetivos.
- Viagens.
- Descobertas.
- Relações.
- Participação em acontecimentos.

Permitir viver como herói, vilão, civil, criatura ou outra entidade autorizada.

## Modo Criador

Acessar todas as oficinas.

Inserir ou editar conteúdo.

Configurar leis, personagens, espécies, organizações, cidades, objetos e acontecimentos.

Permitir edição pausada para evitar inconsistências.

## Modo Observador

Câmera livre.

Acompanhar personagens.

Observar cidades.

Assistir a batalhas.

Seguir acontecimentos.

Consultar informações sem necessariamente interferir.

Ao seguir um personagem distante, carregar a região correspondente e materializar suas ações.

## Modo Diretor

Controlar entradas, objetivos, acontecimentos, clima, câmera e fenômenos.

Permitir organizar cenas e confrontos sem obrigar a escrever todos os resultados.

## Modo Simulação

Acompanhar o universo por mapas, estatísticas, crônicas e avanço temporal.

Permitir selecionar condições de parada.

## Modo Laboratório

Testar poderes, objetos, personagens, construções, regras e acontecimentos em ambientes isolados.

Testes não alteram o cânone por padrão.

Transições entre modos devem preservar a sessão quando possível.

---

# 30. O QUE FAZER AO ABRIR O FORJA

Esta seção é especialmente importante para definir o propósito do programa.

Não quero abrir o FORJA e encontrar apenas uma coleção de editores sem saber o que fazer.

A tela inicial deverá apresentar:

- Continuar meu universo.
- Criar um universo.
- Jogar como personagem.
- Observar o universo.
- Acontecimentos recentes.
- Criar algo novo.
- Laboratório rápido.
- Biblioteca.
- Configurações.

Ao abrir um universo:

- Mostrar data atual.
- Mostrar último personagem controlado.
- Mostrar sua localização.
- Mostrar principais acontecimentos.
- Mostrar personagens em atividade.
- Mostrar ameaças conhecidas.
- Mostrar objetivos disponíveis.
- Mostrar descobertas recentes.
- Mostrar alterações importantes.

Possibilitar entrar no mundo em poucos cliques.

Exemplos de experiências:

- Criar um herói e tentar torná-lo poderoso.
- Acompanhar a evolução de um personagem durante dez anos.
- Criar um antagonista e descobrir quem consegue enfrentá-lo.
- Investigar o paradeiro de um artefato.
- Participar de uma guerra.
- Fundar uma organização.
- Proteger uma cidade.
- Explorar regiões desconhecidas.
- Introduzir um novo poder no universo.
- Testar as consequências de uma mudança nas leis.
- Criar uma civilização e acompanhar sua história.

O FORJA não precisa possuir um objetivo final.

Mas precisa oferecer objetivos imediatos, possibilidades claras e acontecimentos que gerem vontade de continuar.

---

# 31. OBJETIVOS DO JOGADOR E EXPERIÊNCIA DE RPG

Permitir que o jogador escolha como deseja viver.

Oferecer objetivos pessoais opcionais:

- Tornar-se mais forte.
- Aprender uma técnica.
- Encontrar um artefato.
- Derrotar um rival.
- Encontrar um personagem.
- Visitar uma cidade.
- Criar uma organização.
- Construir uma residência.
- Explorar uma região.
- Proteger uma civilização.
- Investigar uma ameaça.
- Alcançar uma posição hierárquica.

Objetivos podem ser criados pelo usuário, oferecidos pelo mundo ou surgir de relações e acontecimentos.

Não implementar apenas missões repetitivas e marcadores artificiais.

Sempre que possível, vincular objetivos a entidades, locais, necessidades e acontecimentos reais.

Se outro personagem recuperar um artefato antes do jogador, o objetivo deve reagir a esse fato.

Permitir jogar sem interface de missões, caso o usuário prefira exploração livre.

---

# 32. MAPA UNIVERSAL

Criar um mapa navegável em múltiplas escalas:

- Universo.
- Planeta.
- Continente.
- Civilização.
- Região.
- Cidade.
- Local.

Camadas opcionais:

- Geografia.
- Biomas.
- Fronteiras.
- Estradas.
- Cidades.
- População.
- Recursos.
- Organizações.
- Personagens.
- Artefatos.
- Conflitos.
- Acontecimentos.
- Energia.
- Clima.
- Áreas descobertas.
- Regiões carregadas.
- Regiões em simulação.

Distinguir mapa do criador e mapa do personagem.

O criador poderá visualizar a verdade do universo.

O jogador poderá visualizar apenas aquilo que seu personagem conhece, se essa regra estiver habilitada.

Permitir selecionar um personagem e acompanhar sua trajetória, localização, objetivo e história.

Permitir viajar, observar ou assumir personagens de maneira coerente com o modo utilizado.

---

# 33. CLIMA E AMBIENTE

Implementar ciclos ambientais configuráveis:

- Dia e noite.
- Estações.
- Temperatura.
- Chuva.
- Neve.
- Névoa.
- Vento.
- Tempestades.
- Eventos sobrenaturais.

Clima pode variar regionalmente.

Civilizações, espécies e poderes podem reagir às condições ambientais.

Permitir que acontecimentos modifiquem o clima temporária ou permanentemente.

Um poder ambiental não deve ser apenas uma alteração visual quando sua regra prevê efeitos físicos.

Separar efeitos visuais de efeitos lógicos.

---

# 34. PLANETAS, DIMENSÕES E REALIDADES

Preparar a arquitetura para múltiplos mundos.

Cada mundo poderá possuir:

- Terreno.
- Seed.
- Geografia.
- Gravidade.
- Atmosfera.
- Leis locais.
- Espécies.
- Civilizações.
- Personagens.
- Relógio relacionado ao universo.
- Portais.
- Conexões.

Permitir:

- Planetas distintos.
- Dimensões alternativas.
- Reinos especiais.
- Mundos espirituais.
- Espaços artificiais.
- Arenas dimensionais.
- Regiões cósmicas.

Não exigir simulação astronômica contínua para suportar viagens entre planetas.

Utilizar conexões explícitas e sistemas de referência separados.

Realidades alternativas devem possuir ancestralidade.

Permitir duplicar o estado de um universo em determinado momento e explorar consequências diferentes.

Nunca misturar automaticamente os acontecimentos de realidades alternativas com o cânone principal.

---

# 35. PERSISTÊNCIA E SAVES

Reutilizar os mecanismos existentes de JSON versionado, escrita atômica, backups e validação.

Separar:

- Definições globais.
- Configurações.
- Estado do universo.
- Estado dos mundos.
- Estado das regiões.
- Alterações dos chunks.
- Instâncias de personagens.
- Instâncias de itens.
- Construções.
- Civilizações.
- Organizações.
- Relações.
- Conhecimento.
- Acontecimentos.
- Cronologia.
- Efeitos persistentes.
- Estado de viagem.

Não guardar o mundo gigantesco inteiro em um único arquivo monolítico.

Utilizar dados particionados, carregamento seletivo e salvamento de alterações.

Avaliar armazenamento mais adequado para volumes grandes, preservando exportação e compatibilidade com as definições JSON existentes.

Implementar:

- Autosave.
- Save manual.
- Backups.
- Snapshots.
- Recuperação após falha.
- Migrações.
- Validação.
- Salvamento incremental.
- Rastreamento de dependências.
- Reversibilidade.

Resolver a persistência incompleta de campos, portais, telecinese, invocações e acontecimentos ativos antes de considerar a continuidade do universo confiável.

Um personagem não pode perder suas ações ou duplicar itens apenas porque saiu de uma região carregada.

---

# 36. DIREÇÃO ARTÍSTICA E APRESENTAÇÃO

Manter a proposta low poly estilizada.

Quero que o mundo tenha grandeza, identidade, beleza e impacto.

Priorizar:

- Silhuetas fortes.
- Paletas coerentes.
- Cidades reconhecíveis.
- Biomas distintos.
- Iluminação atmosférica.
- Céu expressivo.
- Arquitetura personalizada.
- Poderes visualmente interessantes.
- Animações de movimento.
- Combate legível.
- Sensação de escala.
- Horizonte distante.
- Efeitos sonoros.
- Música ambiental e de combate.

Evoluir os corpos modulares existentes para representações eficientes, compartilhando malhas, materiais, esqueletos e animações quando apropriado.

Evitar centenas de draw calls desnecessárias por personagem.

Separar apresentação da lógica.

Reduzir detalhes conforme distância.

Um NPC distante não precisa possuir todas as peças corporais renderizadas individualmente.

Não reduzir a qualidade das criações autorais para obter desempenho sem oferecer alternativas de configuração.

---

# 37. INTERFACE E USABILIDADE

O FORJA não pode se tornar impossível de utilizar devido à liberdade oferecida.

Manter três níveis:

- Simples.
- Avançado.
- Especialista.

O modo simples deve permitir criação rápida através de modelos, perguntas, opções e formulários.

O modo avançado oferece controle detalhado.

O especialista oferece acesso aos grafos e dados quando necessário.

Todos devem editar o mesmo conteúdo subjacente.

Criar navegação consistente entre oficinas.

Adicionar:

- Busca global.
- Favoritos.
- Recentes.
- Filtros.
- Tags.
- Templates.
- Ajuda contextual.
- Exemplos funcionais.
- Pré-visualização.
- Botão Testar agora.
- Histórico.
- Duplicação.
- Validação de dependências.
- Indicadores de erros.
- Sugestões de correção.

Evitar que o usuário precise navegar por dez telas para introduzir um personagem no mundo.

Fluxo ideal:

Criar personagem → Salvar → Inserir no universo → Escolher localização → Jogar ou observar.

Manter compatibilidade com 1366 × 768 e resoluções maiores.

---

# 38. OTIMIZAÇÃO E HARDWARE-ALVO

Hardware de referência:

- Ryzen 7 7735HS.
- Radeon 680M integrada.
- 24 GB de RAM.
- Linux Mint.
- Godot 4.7.2, ou versão atual confirmada no projeto.

Preservar compatibilidade com o renderizador escolhido após benchmark.

Não presumir que um sistema é leve porque funciona em headless.

Realizar medições reais com renderização.

Investigar:

- CPU.
- GPU.
- RAM.
- Memória compartilhada.
- Draw calls.
- Física.
- Navegação.
- Streaming.
- Geração procedural.
- Processamento de grafos.
- Busca de alvos.
- Frequência de decisões.
- Alocações.
- Vazamentos.
- Salvamento.
- Tempo de carregamento.

Otimizações prioritárias:

- Índices espaciais.
- MultiMesh para vegetação e objetos repetidos.
- Frustum culling.
- Occlusion culling quando vantajoso.
- LOD.
- Pooling.
- Cache de dados.
- Atualizações escalonadas.
- Processamento por eventos.
- Orçamentos por frame.
- Simulação por relevância.
- Colisões simplificadas.
- Redução de draw calls.
- Compartilhamento de recursos.
- Salvamento de dados alterados.
- Evitar operações O(n²) quando possível.

Não rodar todos os sistemas para todos os personagens a cada frame.

Meta inicial de desempenho:

- 30 FPS estáveis como mínimo desejado no hardware de referência.
- Buscar 60 FPS conforme otimizações e qualidade gráfica.
- Não afirmar que essas metas foram atingidas sem medição.

Testar escalabilidade com 100, 1.000, 10.000 e 100.000 habitantes registrados ou agregados, distinguindo-os dos personagens fisicamente ativos.

Esses números são metas experimentais, não promessas de capacidade.

A quantidade máxima de combatentes ativos deverá ser determinada pelos benchmarks reais.

---

# 39. PAINEL DE DEPURAÇÃO DO UNIVERSO

Criar um painel técnico que permita observar o funcionamento interno.

Exibir:

- FPS.
- Frame time.
- CPU.
- GPU.
- Memória.
- Draw calls.
- Chunks carregados.
- Chunks visíveis.
- Chunks físicos.
- Chunks em fila.
- Entidades registradas.
- Entidades fisicamente ativas.
- Entidades simplificadas.
- Populações agregadas.
- Personagens em viagem.
- Eventos ativos.
- Decisões de IA por segundo.
- Instâncias de poderes.
- Projéteis.
- Campos.
- Portais.
- Itens ativos.
- Tempo de salvamento.
- Gargalos atuais.

Permitir selecionar um personagem e visualizar:

- Objetivo.
- Intenção.
- Conhecimento.
- Destino.
- Rota.
- Ação atual.
- Motivo da decisão.
- Nível de simulação.
- Última atualização.
- Histórico recente.

Criar visualização dos limites dos chunks e áreas de processamento.

O painel deve permitir diagnosticar o sistema sem adivinhar o que está acontecendo.

---

# 40. ARQUITETURA E INTEGRAÇÃO

Preservar as camadas atuais:

- core/
- runtime/
- presentation/
- editors/
- content/
- tests/
- tools/

A lógica não deve depender da apresentação.

Não criar um segundo relógio global, outro inventário independente, outro sistema de dano ou outra identidade de entidade.

Reutilizar e ampliar, conforme estado real:

- UniverseSession.
- UniverseState.
- SimWorld.
- DistantSim.
- NpcLife.
- EntityState.
- ControlIntent.
- MotionController.
- CombatAI.
- CombatResolver.
- PropertySet.
- PowerCompiler.
- PowerVM.
- EvolutionSystem.
- ItemSystem.
- EventDirector.
- ProcRng.
- SpatialHash.
- SimClock.
- VisualRegistry.
- WorldEffects.
- StatusSystem.

Avaliar módulos novos somente quando necessários, por exemplo:

- WorldStreamer.
- ChunkManager.
- TerrainGenerator.
- WorldCoordinates.
- RegionGraph.
- NavigationService.
- SimulationScheduler.
- PopulationSystem.
- CivilizationSystem.
- SettlementSystem.
- OrganizationSystem.
- RelationshipSystem.
- KnowledgeSystem.
- GoalPlanner.
- WorldChronicle.
- PersistentWorldStore.

Esses nomes são propostas, não obrigação de renomear componentes já existentes.

Definir responsabilidades claras e evitar dependências circulares.

Criar fontes únicas de verdade para:

- Identidade.
- Localização.
- Posse.
- Integridade.
- Tempo.
- Conhecimento.
- Estado de acontecimentos.
- Consequências persistentes.

---

# 41. AS 7 ESFERAS — UNIVERSO DE VALIDAÇÃO AUTORAL

Utilizar o universo das 7 Esferas como um dos principais casos de validação da expressividade do FORJA.

Não transformar o motor em um jogo exclusivamente das 7 Esferas.

O universo deve ser criado usando as ferramentas genéricas.

Personagens e artefatos de validação:

- Jhon Black.
- Killast.
- Vilg Bronze.
- Assassino Mascarado.
- Guerreiro Azul.
- Cavaleiros do Mifi.
- Dashkan.
- Hierarquia de poder de Askar.

Não inventar informações canônicas ausentes.

Utilizar somente conteúdo existente ou explicitamente definido pelo proprietário.

Permitir testar:

- Imortalidade.
- Força com crescimento sem teto narrativo.
- Energia manipulável.
- Armadura vinculada.
- Retorno à vida condicionado.
- Transformações.
- Evolução de técnicas.
- Poderes temporais.
- Energia compartilhada.
- Hierarquias de magnitude.
- Rivalidades.
- Organizações.
- Acontecimentos envolvendo personagens importantes.

Esses testes devem provar que o FORJA suporta a criação de um universo autoral complexo sem scripts específicos para cada herói.

---

# 42. CENÁRIO DE ACEITAÇÃO PRINCIPAL

Criar um cenário de ponta a ponta que valide a verdadeira finalidade do projeto.

O criador:

1. Cria um universo.
2. Gera seu Mundo Principal por seed.
3. Define duas cidades e suas respectivas organizações.
4. Introduz personagens autorais.
5. Cria um artefato único.
6. Esconde o artefato em uma região.
7. Introduz Killast em outra região.
8. Configura seu objetivo de procurar o artefato.
9. Introduz Jhon Black em um local distante.
10. Inicia a simulação.
11. Observa Killast obter informações.
12. Acompanha seu deslocamento entre regiões.
13. Assume um personagem próprio.
14. Explora fisicamente uma cidade.
15. Treina e evolui.
16. Descobre rumores sobre o artefato.
17. Viaja até a região correspondente.
18. Encontra personagens que chegaram autonomamente.
19. Participa ou observa um confronto real.
20. Verifica a transferência de posse do artefato.
21. Verifica as consequências ambientais e sociais.
22. Salva o universo durante ou após o acontecimento.
23. Fecha o programa.
24. Reabre o universo.
25. Confirma identidades, posições, inventários, relações, objetivos e consequências.
26. Avança vários anos.
27. Reencontra personagens e verifica sua evolução.
28. Consulta a história do artefato e dos participantes.

O resultado não precisa ser sempre igual.

Pode variar conforme seed, decisões, propriedades, regras e intervenções.

O importante é que exista causalidade, persistência e integração.

Não considerar o teste concluído se a viagem, a descoberta ou a batalha forem apenas descritas textualmente sem os sistemas correspondentes funcionando.

---

# 43. ETAPAS DE IMPLEMENTAÇÃO

Não implementar tudo simultaneamente.

Organizar conforme dependências reais e preservar o roteiro existente.

## Etapa 0 — Auditoria e integração

- Conferir código e documentação.
- Atualizar rastreabilidade.
- Executar testes existentes.
- Identificar duplicações.
- Registrar benchmarks iniciais.
- Definir os contratos de dados.
- Identificar incompatibilidades.

## Etapa 1 — Fundação do Mundo Principal

- Coordenadas globais.
- Chunks.
- Streaming.
- Terreno procedural contínuo.
- Persistência de alterações.
- Mundo explorável.
- Mapa macro.
- Navegação inicial.
- Integração com personagens existentes.

Entrega: controlar um personagem em um mundo contínuo, viajar entre chunks e salvar sua posição.

## Etapa 2 — Universo fisicamente habitável

- Construções.
- Assentamentos iniciais.
- Interiores básicos.
- Objetos físicos.
- Navegação regional.
- NPCs com atividades.
- Identidade persistente.
- Viagens autônomas.

Entrega: personagens se deslocam entre regiões por conta própria e podem ser observados fisicamente.

## Etapa 3 — Simulação hierárquica

- Transições entre níveis.
- Simulação individual distante.
- Rotas persistentes.
- Objetivos contínuos.
- Agregação de populações.
- Controle de relevância.
- Correção de duplicações e vazamentos.

Entrega: afastar-se de um personagem, avançar o tempo e reencontrá-lo em uma localização coerente.

## Etapa 4 — Civilizações e organizações

- População.
- Cidades.
- Civilizações.
- Organizações.
- Relações.
- Conhecimento.
- Diálogo estruturado.
- Objetivos coletivos.
- Economia opcional.

Entrega: civilizações e personagens interagem por meio de sistemas reais.

## Etapa 5 — Universo emergente

- Acontecimentos espontâneos.
- Disputas por artefatos.
- Rumores.
- Reações.
- Desenvolvimento de personagens.
- Destruição persistente.
- Consequências históricas.
- Crônica universal.

Entrega: o universo produz acontecimentos interessantes sem intervenção obrigatória do usuário.

## Etapa 6 — Experiência jogável completa

- Modo Jogador.
- Modo Observador.
- Modo Criador.
- Modo Diretor.
- Modo Simulação.
- Objetivos pessoais.
- Mapa universal.
- Navegação simplificada.
- Tutoriais.

Entrega: abrir o FORJA e encontrar atividades significativas sem precisar programar.

## Etapa 7 — Expansão de escala

- Múltiplos mundos.
- Dimensões.
- Fenômenos cósmicos.
- Espécies complexas.
- Grandes guerras.
- Arquiteturas especiais.
- Sistemas avançados opcionais.

## Etapa 8 — Refinamento contínuo

- Arte.
- Animações.
- VFX.
- Áudio.
- Desempenho.
- Usabilidade.
- Compatibilidade.
- Correção de bugs.
- Expansões futuras.

As etapas devem ser ajustadas conforme o estado real do repositório e as dependências do documento mestre.

Não antecipar funcionalidades dependentes de sistemas ainda instáveis.

---

# 44. TESTES E GARANTIAS

Criar testes automatizados e cenários manuais.

Validar:

- Determinismo da geração por seed.
- Costuras entre chunks.
- Streaming durante movimento rápido.
- Mudança de origem.
- Viagens entre regiões.
- Persistência de posição.
- Unicidade de identidade.
- Unicidade de posse.
- Transferências de itens.
- Navegação.
- Objetivos.
- Conhecimento limitado.
- Relações.
- Evolução.
- Combate.
- Destruição.
- Acontecimentos.
- Transições de simulação.
- Calendário.
- Passagem do tempo.
- Salvamento.
- Recuperação.
- Migrações.
- Realidades alternativas.
- Independência do modo Laboratório.
- Compatibilidade de criações anteriores.

Executar testes prolongados:

- Viagens contínuas.
- Carregar e descarregar centenas de chunks.
- Simular décadas.
- Simular séculos.
- Alternar controle entre personagens.
- Salvar durante acontecimentos.
- Salvar durante viagens.
- Salvar durante combates.
- Reabrir mundos repetidamente.
- Monitorar crescimento indevido da memória.
- Verificar referências vazadas.

Não remover testes antigos apenas porque uma implementação nova falhou.

Não utilizar resultados simulados ou inventados em relatórios de desempenho.

---

# 45. PROIBIÇÕES TÉCNICAS

Não fazer:

- Chunks que dividem apenas o terreno.
- Milhares de NPCs com física completa simultaneamente.
- Um único arquivo gigantesco para todo o universo.
- Geração de todos os chunks na inicialização.
- IA onisciente por padrão.
- Teletransporte de NPCs sem justificativa.
- Duplicação de personagens ao trocar regiões.
- Duplicação de artefatos únicos.
- Alteração silenciosa de personagens vivos ao editar definições.
- Acontecimentos puramente narrativos fingindo ações físicas.
- Destruição que desaparece ao recarregar.
- Progressão obrigatória para todos os universos.
- Poderes hardcoded para personagens específicos.
- Sistemas de dano concorrentes.
- Múltiplos relógios globais incompatíveis.
- Dependência obrigatória de IA em nuvem.
- Funcionalidades falsas.
- Menus vazios apresentados como sistemas concluídos.
- Reescritas sem necessidade.
- Expansões que quebrem funcionalidades existentes.
- Publicações ou alterações irreversíveis sem autorização.

---

# 46. REVISÃO FINAL OBRIGATÓRIA

Após elaborar o plano técnico, releia integralmente este documento.

Compare cada requisito com o documento mestre anterior, o anexo de expansão e o estado atual do código.

Crie uma matriz contendo:

- Requisito.
- Sistema responsável.
- Código existente.
- Estado real.
- Dependências.
- Prioridade.
- Etapa.
- Riscos.
- Teste de aceitação.
- Evidência de conclusão.

Identifique:

- Funcionalidades esquecidas.
- Sistemas duplicados.
- Dependências ausentes.
- Contradições.
- Problemas de persistência.
- Gargalos.
- Limitações de expressividade.
- Problemas de usabilidade.
- Cenários sem cobertura de testes.

Atualize a documentação sem apagar as decisões anteriores.

Registre esta expansão em um documento próprio dentro do repositório.

Não entregue somente um plano conceitual. Após a auditoria, inicie a primeira fatia funcional compatível com as dependências existentes.

Cada etapa deve terminar com uma versão utilizável e testável.

# OBJETIVO FINAL

Quero abrir o FORJA depois de assistir a um filme, criar uma espécie, um poder, um herói, um vilão, um artefato ou uma civilização e introduzir essa criação em um mundo vivo.

Quero conseguir assumir um personagem, viajar fisicamente por esse mundo, descobrir cidades, enfrentar inimigos, aprender poderes e viver uma aventura.

Quero conseguir sair do controle do personagem, observar outros seres e acompanhar suas próprias histórias.

Quero avançar cinquenta anos e descobrir o que aconteceu com minhas criações.

Quero que um personagem possa surpreender seu próprio criador.

Quero que a narrativa seja produzida pelas ações e consequências do universo, e não que o universo seja apenas uma representação de uma narrativa previamente escrita.

O FORJA deve continuar sendo uma ferramenta de liberdade criativa.

Mas agora todas essas ferramentas terão um destino: um universo onde minhas criações possam realmente existir.

**O FORJA não é apenas um lugar para criar personagens. É um lugar para dar a eles um mundo.**