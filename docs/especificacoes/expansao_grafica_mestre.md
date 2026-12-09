# FORJA: EXPANSÃO GRÁFICA MESTRE
## LOW POLY CINEMATOGRÁFICO — A ARTE DA CRIAÇÃO

Claude, agora que definimos a identidade, a arquitetura e os objetivos do FORJA como simulador de universos vivos, precisamos estabelecer sua identidade gráfica definitiva.

Quero transformar a apresentação visual do projeto sem abandonar sua natureza low poly, sem comprometer sua liberdade criativa e sem destruir seu desempenho.

Este documento complementa todos os documentos mestres e anexos anteriores.

Não quero uma simples alteração de cores, shaders ou iluminação. Quero uma infraestrutura gráfica completa, integrada, escalável, reutilizável e capaz de produzir experiências visualmente extraordinárias.

A filosofia gráfica será:

**Poucos polígonos. Muita presença. Geometria simples. Efeitos lendários. Mundos monumentais.**

---

# 81. AUDITORIA GRÁFICA INICIAL

Antes de modificar qualquer coisa, realizar uma auditoria completa da infraestrutura gráfica atual.

Investigar:

- Renderizador utilizado.
- Versão real do Godot.
- Shaders existentes.
- Materiais.
- Iluminação.
- WorldEnvironment.
- Câmeras.
- Sistema de partículas.
- Sistema de animações.
- Corpos modulares.
- VisualRegistry.
- Apresentação dos poderes.
- Efeitos de combate.
- Geração de malhas.
- Vegetação.
- Interface.
- Texturas.
- Pós-processamento.
- Sombras.
- Transparências.
- Draw calls.
- Consumo de VRAM.
- Consumo de RAM.
- Vazamentos de recursos.
- Recursos gráficos duplicados.
- Compatibilidade entre oficinas e runtime.

Identificar o que já existe e pode ser aproveitado.

A imagem conceitual fornecida pelo proprietário representa a direção artística desejada, não uma obrigação de reproduzir cada detalhe independentemente do desempenho.

Não recriar sistemas funcionais desnecessariamente.

A imagem anterior do FORJA apresenta llvmpipe como GPU. Investigar se aquele ambiente utiliza renderização por software e distinguir os resultados desse ambiente dos resultados obtidos na Radeon 680M física.

Não realizar conclusões de desempenho gráfico utilizando apenas testes headless.

---

# 82. IDENTIDADE VISUAL DEFINITIVA

O FORJA seguirá um estilo denominado LOW POLY CINEMATOGRÁFICO.

Características:

- Geometria estilizada.
- Formas bem definidas.
- Silhuetas marcantes.
- Proporções intencionais.
- Materiais simples e expressivos.
- Iluminação atmosférica.
- Cores cuidadosamente selecionadas.
- Contraste visual.
- Profundidade de cenário.
- Efeitos visuais extraordinários.
- Animações expressivas.
- Sensação de escala.
- Apresentação cinematográfica.

Não buscar fotorrealismo.

Não transformar o mundo em um cenário genérico de polígonos primitivos.

Não utilizar complexidade geométrica como substituto para direção artística.

O estilo deve combinar:

- A clareza visual dos jogos low poly.
- A intensidade dos confrontos de animes de ação.
- A monumentalidade dos universos de fantasia.
- A atmosfera de mundos cinematográficos.
- A liberdade visual de ferramentas de criação.

Não copiar diretamente personagens, modelos, interfaces ou propriedades intelectuais de outros jogos.

Desenvolver uma identidade reconhecível como FORJA.

---

# 83. IDENTIDADE UNIVERSAL E ESTILOS PERSONALIZÁVEIS

A interface principal poderá possuir uma identidade cósmica, escura, tecnológica e sobrenatural.

Entretanto, essa identidade não deve obrigar todos os universos criados a utilizarem o mesmo estilo.

Cada universo poderá possuir um perfil visual próprio.

Exemplos:

- Fantasia medieval.
- Fantasia sombria.
- Fantasia colorida.
- Anime estilizado.
- Ficção científica.
- Mundo moderno.
- Universo de super-heróis.
- Cyberpunk.
- Mundo pós-apocalíptico.
- Universo cósmico.
- Mundo sobrenatural.
- Mundo minimalista.
- Estilo completamente personalizado.

Criar recursos de configuração visual reutilizáveis contendo:

- Paleta.
- Iluminação.
- Contraste.
- Saturação.
- Exposição.
- Intensidade de efeitos.
- Névoa.
- Atmosfera.
- Materiais.
- Sombras.
- Aparência da água.
- Aparência do céu.
- Estilo dos personagens.
- Estilo das construções.
- Estilo da vegetação.
- Configuração de pós-processamento.

Permitir que cada planeta, dimensão, região e acontecimento aplique variações locais.

Separar identidade artística de qualidade gráfica.

Um preset de estilo não deve necessariamente exigir maior capacidade computacional.

---

# 84. SISTEMA DE CORES E PALETAS

Criar uma infraestrutura de paletas compartilhadas.

A interface principal do FORJA deverá utilizar inicialmente:

- Preto profundo.
- Cinza carvão.
- Roxo escuro.
- Vermelho carmim.
- Magenta.
- Vermelho energético.
- Branco suave.
- Pequenas áreas de dourado, azul ou ciano para contraste.

Paleta inicial sugerida:

- Fundo principal: #100D14.
- Painéis: #211B28.
- Superfícies secundárias: #302633.
- Cor primária: #FF365B.
- Energia intensa: #FF598C.
- Destaques claros: #FFF0F5.
- Roxo dimensional: #7759B8.
- Ciano tecnológico: #54CDE6.
- Dourado cósmico: #E5BB69.

Esses valores são referências editáveis.

Utilizar aproximadamente:

- 70% de cores de base.
- 20% de cores complementares.
- 10% de destaques.

Evitar que tudo seja vermelho, brilhante ou saturado simultaneamente.

Permitir criação de paletas autorais dentro das oficinas.

Uma paleta poderá ser aplicada a personagens, organizações, construções, cidades, poderes e universos.

Criar ferramentas de contraste e visualização para acessibilidade.

---

# 85. REFORMULAÇÃO DO MENU PRINCIPAL

Utilizar a imagem conceitual fornecida como referência principal.

Preservar a organização funcional existente, aprimorando sua apresentação.

O menu deve transmitir que o FORJA é um simulador de universos, e não apenas um editor técnico.

Criar um ambiente tridimensional de apresentação:

- Pedestal monumental.
- Anéis energéticos.
- Runas geométricas.
- Fragmentos flutuantes.
- Monólitos distantes.
- Portais.
- Cristais.
- Névoa atmosférica.
- Planetas distantes.
- Cenários com múltiplas camadas de profundidade.

O personagem selecionado deverá aparecer fisicamente no centro.

Melhorar sua iluminação através de:

- Luz principal.
- Luz de preenchimento.
- Luz de contorno.
- Contraste com o fundo.
- Controle de exposição.

Adicionar animações ambientais discretas.

Exemplos:

- Rotação lenta de anéis.
- Cristais orbitando.
- Partículas em suspensão.
- Pulsação energética.
- Movimentos sutis do pedestal.
- Variações atmosféricas.
- Movimento cinematográfico opcional da câmera.

O ambiente precisa parecer vivo sem prejudicar a leitura dos menus.

Permitir desativar a cena tridimensional e utilizar um fundo estático em computadores de menor desempenho.

Pausar ou reduzir o processamento do cenário quando estiver oculto.

---

# 86. PEDESTAL DE CRIAÇÃO

Transformar o pedestal em um elemento icônico do FORJA.

Ele deverá reagir à criação selecionada.

Exemplos:

- Personagem de fogo: brasas e calor.
- Personagem elétrico: arcos energéticos.
- Personagem temporal: anéis deslocados e partículas suspensas.
- Entidade cósmica: estrelas, fragmentos e distorções.
- Artefato ancestral: símbolos orbitais.
- Personagem sombrio: fumaça estilizada e sombras.
- Personagem comum: apresentação neutra e elegante.

O pedestal não deve modificar as propriedades reais da criação.

Trata-se de uma representação visual.

Permitir diferentes cenários de apresentação, selecionáveis pelo usuário.

Criar:

- Câmara cósmica.
- Laboratório tecnológico.
- Templo ancestral.
- Oficina industrial.
- Espaço neutro.
- Fundo transparente quando apropriado.
- Cenários personalizados.

---

# 87. INTERFACE GRÁFICA COMPLETA

Reformular a apresentação de todas as oficinas e menus sem remover funcionalidades.

Criar um sistema de temas compartilhado pelo projeto.

Padronizar:

- Tipografia.
- Espaçamentos.
- Margens.
- Bordas.
- Botões.
- Ícones.
- Abas.
- Seletores.
- Listas.
- Campos numéricos.
- Painéis.
- Tooltips.
- Mensagens de erro.
- Estados ativos.
- Estados desabilitados.
- Barras de progresso.
- Janelas modais.
- Menus contextuais.
- Árvores hierárquicas.
- Grafos.

Evitar que cada oficina pareça pertencer a um programa diferente.

Na biblioteca, diferenciar visualmente:

- Personagens.
- Poderes.
- Objetos.
- Universos.
- Espécies.
- Civilizações.
- Organizações.
- Construções.
- Materiais.
- Eventos.
- Templates.

Utilizar cores, ícones e rótulos consistentes.

Adicionar miniaturas geradas a partir das próprias criações.

Implementar navegação por categorias, pesquisa, filtros e favoritos.

A interface precisa possuir microanimações rápidas, sem atrasar operações.

Manter compatibilidade com resolução de 1366 × 768.

Oferecer escala de interface configurável.

Não utilizar desfoque de fundo pesado em todos os painéis. Preferir superfícies opacas ou translúcidas simples quando necessário.

---

# 88. OFICINA VISUAL UNIVERSAL

Criar ou ampliar uma oficina responsável pela apresentação visual das criações.

Ela deverá compartilhar componentes com as oficinas existentes.

Permitir configurar:

- Malhas.
- Materiais.
- Cores.
- Emissão.
- Transparência.
- Animações.
- Partículas.
- Luzes.
- Trilhas.
- Auras.
- Distorções.
- Efeitos de impacto.
- Projeções.
- Símbolos.
- Escala.
- Sombras.
- Brilho.
- Transformações visuais.

Permitir visualização em tempo real.

Controles:

- Rotação.
- Zoom.
- Movimento da câmera.
- Perspectiva.
- Ortográfica.
- Vista frontal.
- Vista lateral.
- Vista superior.
- Ambiente claro.
- Ambiente escuro.
- Iluminação de estúdio.
- Iluminação externa.
- Fundo personalizado.
- Exibição de colisões.
- Exibição de geometria.
- Comparação de tamanho.

Permitir testar a criação sob diferentes condições de iluminação.

Não desenvolver um segundo Blender dentro do FORJA.

O objetivo é possibilitar criação rápida e poderosa utilizando módulos, formas, materiais e sistemas autorais.

---

# 89. PERSONAGENS LOW POLY DE ALTA QUALIDADE

Preservar a criação modular de personagens.

Melhorar consideravelmente suas silhuetas e proporções.

Evitar que todos pareçam manequins constituídos pelos mesmos blocos.

Oferecer parâmetros para:

- Altura.
- Largura.
- Comprimento dos membros.
- Musculatura estilizada.
- Proporções corporais.
- Formato do rosto.
- Cabeça.
- Ombros.
- Mãos.
- Pés.
- Postura.
- Cabelos.
- Olhos.
- Expressões.
- Chifres.
- Asas.
- Caudas.
- Armaduras.
- Vestimentas.
- Capas.
- Acessórios.
- Partes não humanas.

Criar formas geométricas adicionais reutilizáveis:

- Prismas.
- Cilindros estilizados.
- Esferas facetadas.
- Formas afuniladas.
- Cunhas.
- Peças angulares.
- Malhas curvas simplificadas.
- Formas orgânicas low poly.

Possibilitar combinar peças para produzir personagens únicos.

Utilizar bevels geométricos moderados quando melhorarem a leitura das formas.

Permitir faces planas ou suavização seletiva das normais.

Não aplicar suavização indiscriminadamente em todos os modelos.

Criar uma biblioteca de exemplos visualmente refinados, separada do conteúdo autoral.

---

# 90. ROSTOS, EXPRESSÕES E IDENTIDADE

Personagens precisam possuir identidade mesmo sem modelos extremamente detalhados.

Criar rostos estilizados com:

- Olhos configuráveis.
- Pupilas.
- Sobrancelhas.
- Boca.
- Nariz simplificado.
- Marcas.
- Cicatrizes fictícias.
- Pinturas.
- Máscaras.
- Capacetes.
- Olhos luminosos.
- Expressões.

Expressões possíveis:

- Neutralidade.
- Alegria.
- Raiva.
- Medo.
- Pavor.
- Determinação.
- Dor.
- Surpresa.
- Confiança.
- Tristeza.
- Concentração.

Integrar expressões ao estado emocional real dos NPCs.

Um civil aterrorizado deve demonstrar medo através de postura, animação e expressão quando fisicamente observado.

Um herói poderá possuir postura confiante.

Um personagem ferido poderá apresentar alterações visuais coerentes.

Não obrigar todas as espécies a utilizarem rostos humanos.

Permitir entidades sem rosto, com múltiplos olhos, cabeças alternativas ou anatomias completamente personalizadas.

---

# 91. ARMADURAS, ROUPAS E EQUIPAMENTOS

Melhorar a oficina de objetos e integração com personagens.

Permitir camadas visuais:

- Corpo.
- Roupa.
- Armadura.
- Acessórios.
- Equipamentos.
- Efeitos.
- Transformações.

Criar pontos de conexão configuráveis para:

- Cabeça.
- Pescoço.
- Ombros.
- Peito.
- Costas.
- Cintura.
- Braços.
- Mãos.
- Pernas.
- Pés.
- Regiões personalizadas.

Permitir que um equipamento possua partes próprias, propriedades visuais, animações e efeitos.

Armaduras podem:

- Brilhar.
- Alterar sua forma.
- Flutuar parcialmente.
- Possuir fragmentos orbitais.
- Apresentar danos.
- Reconstruir-se.
- Transformar a aparência do usuário.
- Manifestar símbolos.
- Alterar sua emissão conforme energia.

Integrar essas mudanças às propriedades reais dos objetos.

Evitar atravessamentos visuais excessivos entre roupas, armaduras e corpos.

Implementar ocultação seletiva de partes corporais quando necessário.

---

# 92. ANIMAÇÃO CORPORAL E LOCOMOÇÃO

Criar uma linguagem de movimento estilizada.

Animações básicas:

- Parado.
- Respiração.
- Caminhada.
- Corrida.
- Corrida acelerada.
- Salto.
- Queda.
- Pouso.
- Agachamento.
- Escalada.
- Natação.
- Voo.
- Esquiva.
- Giro.
- Ataque.
- Defesa.
- Interação.
- Carregamento de poder.
- Recebimento de impacto.
- Desmaio.
- Recuperação.
- Transformação.

Adicionar transições suaves, evitando movimentos excessivamente robóticos.

Utilizar AnimationTree, animações esqueléticas, animações procedurais ou uma combinação adequada à arquitetura atual.

Criar retargeting ou adaptação de animações entre corpos compatíveis.

Permitir criaturas com esqueletos diferentes.

Avaliar IK para:

- Contato dos pés com o terreno.
- Posicionamento das mãos.
- Empunhadura.
- Escalada.
- Ajuste corporal em superfícies inclinadas.

Implementar apenas quando o benefício visual justificar o custo.

NPCs distantes devem utilizar animações simplificadas ou frequências menores de atualização.

---

# 93. OFICINA DE ANIMAÇÕES

Quero poder criar movimentos personalizados sem precisar sair do FORJA.

Criar uma oficina de animações utilizando a infraestrutura existente.

Funcionalidades desejadas:

- Linha do tempo.
- Quadros-chave.
- Manipulação de partes corporais.
- Poses.
- Rotação.
- Translação.
- Escala.
- Interpolação.
- Espelhamento.
- Duplicação de poses.
- Repetição.
- Velocidade.
- Eventos de animação.
- Visualização em câmera lenta.
- Visualização em loop.
- Exportação e importação quando compatível.
- Biblioteca de movimentos.

Permitir criar:

- Golpes.
- Sequências de combate.
- Poses heroicas.
- Movimentos especiais.
- Gestos.
- Transformações.
- Movimentos de voo.
- Animações de armas.
- Animações de objetos.
- Apresentações cinematográficas.

Uma animação poderá disparar efeitos visuais em determinados momentos.

Entretanto, eventos visuais não devem conceder dano automaticamente sem passar pelo sistema de combate autorizado.

Manter separação entre animação, intenção e resultado físico.

---

# 94. MATERIAIS ESTILIZADOS

Criar uma biblioteca de materiais reutilizáveis.

Materiais básicos:

- Madeira.
- Pedra.
- Terra.
- Areia.
- Grama.
- Metal.
- Vidro.
- Tecido.
- Couro.
- Água.
- Gelo.
- Lava.
- Cristal.
- Concreto.
- Asfalto.
- Cerâmica.
- Materiais orgânicos.
- Materiais energéticos.
- Materiais cósmicos.

Cada material visual poderá possuir:

- Cor.
- Rugosidade.
- Metalicidade.
- Emissão.
- Transparência.
- Opacidade.
- Gradientes.
- Variação por altura.
- Variação por face.
- Efeito de borda.
- Resposta à iluminação.
- Textura opcional.
- Animação.
- Parâmetros específicos.

Implementar materiais procedurais leves quando vantajoso.

Utilizar texturas pequenas, atlas e compartilhamento de recursos para elementos repetidos.

Evitar criar uma instância de material exclusiva para cada objeto quando variações por instância forem suficientes.

Separar propriedades físicas dos materiais de sua representação visual.

Um material dourado não precisa possuir necessariamente as propriedades físicas do ouro.

---

# 95. SHADERS E INFRAESTRUTURA GRÁFICA

Criar shaders modulares e reutilizáveis.

Biblioteca desejada:

- Shader low poly básico.
- Shader de energia.
- Shader emissivo.
- Shader de dissolução.
- Shader holográfico.
- Shader de invisibilidade.
- Shader de distorção.
- Shader de cristal.
- Shader de lava.
- Shader de água.
- Shader de gelo.
- Shader de fumaça estilizada.
- Shader de escudo.
- Shader de portal.
- Shader de campo gravitacional.
- Shader temporal.
- Shader de corrupção.
- Shader de vegetação.
- Shader atmosférico.
- Shader de dano.
- Shader de contorno.
- Shader de ondas.

Implementar variantes leves.

Não utilizar um shader gigantesco contendo todos os efeitos possíveis.

Separar recursos conforme necessidade.

Evitar loops pesados, leituras excessivas de textura, ruído procedural desnecessariamente complexo e transparências sobrepostas.

Implementar ferramentas para medir o custo de cada categoria de efeito.

Recursos dependentes de buffer de tela, profundidade ou técnicas específicas do renderizador devem possuir fallback quando necessário.

Confirmar disponibilidade e compatibilidade de cada técnica na versão real do Godot.

---

# 96. ILUMINAÇÃO CINEMATOGRÁFICA

Melhorar significativamente a iluminação global.

O mundo precisa possuir profundidade, contraste e atmosfera.

Utilizar:

- Luz solar direcional.
- Iluminação ambiente.
- Sombras.
- Luzes locais.
- Luz de contorno.
- Emissão.
- Exposição.
- Tone mapping.
- Névoa.
- Reflexos quando viáveis.
- Oclusão ambiental quando viável.

Criar presets:

- Amanhecer.
- Manhã.
- Meio-dia.
- Entardecer.
- Anoitecer.
- Noite estrelada.
- Tempestade.
- Ambiente subterrâneo.
- Ambiente vulcânico.
- Ambiente cósmico.
- Cidade noturna.
- Laboratório.
- Templo.
- Interior residencial.

Não utilizar dezenas de luzes dinâmicas com sombras para representar cada efeito.

Priorizar luzes relevantes.

Utilizar materiais emissivos e aproximações visuais para elementos secundários.

Avaliar iluminação pré-calculada em ambientes estáticos quando compatível com destruição e construção dinâmica.

Quando estruturas forem destruídas, a iluminação não deverá manter artefatos visuais incorretos de sua forma antiga.

---

# 97. CÉUS E ATMOSFERAS

Criar uma oficina de céus e atmosferas.

Permitir:

- Cor do céu.
- Gradientes.
- Nuvens.
- Altura das nuvens.
- Velocidade.
- Sol.
- Luas.
- Estrelas.
- Constelações.
- Planetas visíveis.
- Anéis planetários.
- Nebulosas.
- Auroras.
- Fenômenos energéticos.
- Densidade atmosférica.
- Cor do horizonte.
- Névoa.
- Transições climáticas.

Os mundos precisam possuir identidade quando observados de grandes altitudes.

Permitir céus com múltiplos astros.

Permitir dimensões que não utilizam céu convencional.

Criar representações de baixo custo para objetos astronômicos distantes.

Não carregar planetas completos somente porque aparecem no céu.

Integrar atmosfera, iluminação e relógio do universo.

---

# 98. TERRENO LOW POLY CINEMATOGRÁFICO

O terreno principal deverá combinar magnitude, variedade e eficiência.

Melhorar:

- Silhuetas de montanhas.
- Vales.
- Cordilheiras.
- Penhascos.
- Praias.
- Planícies.
- Florestas.
- Desertos.
- Pântanos.
- Vulcões.
- Cavernas.
- Ilhas flutuantes.
- Regiões sobrenaturais.

Utilizar variação de cores por:

- Altitude.
- Inclinação.
- Bioma.
- Umidade.
- Temperatura.
- Material.
- Proximidade da água.

Criar transições naturais entre materiais.

Permitir terrenos com geometria facetada intencional.

Não deixar toda superfície visualmente plana e sem identidade.

Implementar LOD de terreno, malhas distantes e mecanismos para evitar costuras.

A topologia próxima deve ser suficiente para movimentação e colisões coerentes.

A topologia distante deve priorizar silhueta e aparência.

Evitar gerar detalhes que não podem ser percebidos pelo jogador.

---

# 99. VEGETAÇÃO E FAUNA

Criar vegetação estilizada e variada.

Tipos:

- Árvores.
- Arbustos.
- Gramas.
- Flores.
- Fungos.
- Plantas aquáticas.
- Vegetação desértica.
- Vegetação congelada.
- Plantas luminosas.
- Florestas alienígenas.
- Árvores gigantescas.
- Plantas sobrenaturais.

Permitir variações de tamanho, rotação, cor, forma e densidade.

Utilizar MultiMesh e instanciamento eficiente quando apropriado.

Dividir agrupamentos espacialmente para evitar que grandes conjuntos permaneçam ativos desnecessariamente.

Criar movimento de vento por shader leve.

Vegetação próxima poderá interagir com personagens e poderes conforme orçamento.

Vegetação distante não precisa possuir colisão ou física.

Integrar destruição, queimadas fictícias, congelamento, crescimento e transformação ambiental ao estado real do universo.

Animais e criaturas devem utilizar a mesma filosofia de estilização dos personagens.

---

# 100. ÁGUA, LAVA E ELEMENTOS NATURAIS

Criar representações visualmente marcantes para líquidos e fenômenos naturais.

Água:

- Ondas estilizadas.
- Variação de profundidade.
- Cor contextual.
- Reflexos simplificados.
- Espuma.
- Correntes.
- Cachoeiras.
- Rios.
- Lagos.
- Oceanos.
- Ondas de impacto.

Lava:

- Emissão.
- Superfície animada.
- Crostas.
- Fendas luminosas.
- Distorção térmica.
- Partículas.
- Fumaça.
- Fluxos.

Gelo:

- Reflexos controlados.
- Cristais.
- Transparência opcional.
- Fraturas.
- Congelamento visual.

Vento:

- Trilhas.
- Poeira.
- Movimento da vegetação.
- Partículas.
- Fenômenos atmosféricos.

Todos esses elementos poderão possuir propriedades físicas reais configuráveis.

Não exigir simulação completa de fluidos.

A aparência deverá representar as propriedades lógicas do fenômeno.

---

# 101. ARQUITETURA E METRÓPOLES

Criar uma linguagem visual específica para diferentes tipos de arquitetura.

Estilos:

- Medieval.
- Imperial.
- Clássico.
- Industrial.
- Moderno.
- Futurista.
- Cyberpunk.
- Alienígena.
- Cósmico.
- Mágico.
- Subterrâneo.
- Flutuante.
- Personalizado.

As cidades modernas precisam possuir:

- Arranha-céus.
- Fachadas variadas.
- Janelas.
- Iluminação noturna.
- Avenidas.
- Pontes.
- Viadutos.
- Sinalização.
- Praças.
- Parques.
- Edifícios comerciais.
- Casas.
- Distritos industriais.
- Estações.
- Infraestrutura urbana.

Criar sistemas modulares de fachadas, pavimentos, telhados e interiores.

Utilizar geometria real onde importante.

Janelas distantes podem utilizar atlas, materiais ou representações simplificadas.

Não instanciar cada janela distante como uma entidade independente.

Criar silhuetas urbanas reconhecíveis.

Uma capital precisa parecer diferente de uma cidade industrial, e ambas precisam parecer diferentes de uma cidade flutuante.

Iluminação urbana noturna deverá utilizar principalmente materiais emissivos e iluminação localizada seletiva.

---

# 102. ESCALA E MONUMENTALIDADE

Quero sentir que o mundo é realmente gigantesco.

Trabalhar a escala através de:

- Horizontes extensos.
- Montanhas visíveis à distância.
- Construções monumentais.
- Arranha-céus.
- Pontes gigantescas.
- Ilhas suspensas.
- Estátuas colossais.
- Criaturas gigantes.
- Portais monumentais.
- Nuvens em diferentes altitudes.
- Névoa atmosférica.
- Perspectiva aérea.
- Objetos de referência.

Um personagem voando sobre uma metrópole deve perceber sua dimensão.

Aterrissar próximo a um arranha-céu deve transmitir peso e altura.

Uma entidade de escala colossal deverá possuir representação visual proporcional.

Separar a escala fictícia da precisão física local.

Para fenômenos extremamente grandes, utilizar representações por regiões, malhas distantes e efeitos hierárquicos.

Evitar tentar renderizar detalhes microscópicos de um objeto cósmico inteiro.

---

# 103. SISTEMA UNIVERSAL DE EFEITOS VISUAIS

Esta é uma das prioridades máximas.

Quero que os efeitos do FORJA sejam visualmente extraordinários.

Criar uma infraestrutura de VFX compartilhada.

Categorias:

- Partículas.
- Trilhas.
- Raios.
- Feixes.
- Projéteis.
- Auras.
- Ondas.
- Anéis.
- Campos.
- Explosões.
- Fragmentos.
- Fumaça.
- Distorções.
- Luzes.
- Símbolos.
- Decais.
- Pós-imagens.
- Hologramas.
- Portais.
- Manifestações.
- Efeitos ambientais.
- Transformações.
- Pós-processamento localizado.

Cada efeito poderá possuir:

- Cor.
- Gradiente.
- Intensidade.
- Tamanho.
- Duração.
- Velocidade.
- Aceleração.
- Direção.
- Rotação.
- Frequência.
- Opacidade.
- Emissão.
- Comportamento.
- Textura.
- Malha.
- Forma de surgimento.
- Forma de desaparecimento.
- Curvas temporais.
- Ponto de origem.
- Alvo.
- Área.
- Distância máxima.
- Prioridade visual.
- Custo estimado.

Criar definições reutilizáveis, compartilhadas entre diferentes poderes.

Não hardcodar efeitos exclusivos para cada personagem.

---

# 104. FORJA DE EFEITOS VISUAIS

Criar uma oficina específica de VFX.

Quero desenvolver um efeito complexo sem escrever um shader inteiro ou um script novo.

Oferecer dois modos principais:

## Modo simples

Configuração direta:

- Tipo.
- Cor.
- Forma.
- Tamanho.
- Intensidade.
- Duração.
- Movimento.
- Brilho.
- Quantidade.
- Estilo.

## Modo avançado

Grafo visual e linha do tempo.

Permitir composição de múltiplas camadas:

- Núcleo.
- Aura.
- Anel.
- Fragmentos.
- Faíscas.
- Ondas.
- Distorção.
- Luz.
- Fumaça.
- Trilha.
- Som.
- Eventos visuais.

Permitir criar efeitos compostos arrastando módulos para a linha do tempo ou conectando nós.

Exemplo:

Carregamento energético → expansão da aura → formação de anéis → disparo → trilha → impacto → onda de choque → dissipação.

Oferecer:

- Preview instantâneo.
- Pausa.
- Loop.
- Câmera lenta.
- Reinício.
- Comparação.
- Teste em personagem.
- Teste em cenário.
- Teste de impacto.
- Teste de distância.
- Teste de escala.
- Medição de desempenho.

Permitir salvar efeitos na biblioteca e reutilizá-los em qualquer universo.

---

# 105. GRAFOS VISUAIS E NÓS DE EFEITOS

Criar operações visuais compositivas.

Exemplos de nós:

- Emitir partículas.
- Criar esfera.
- Criar cone.
- Criar cilindro.
- Criar disco.
- Criar anel.
- Criar feixe.
- Criar arco.
- Criar raio.
- Criar fita.
- Criar trilha.
- Criar aura.
- Criar fragmentos.
- Criar malha.
- Instanciar símbolo.
- Gerar luz.
- Gerar onda.
- Alterar escala.
- Alterar cor.
- Alterar opacidade.
- Alterar emissão.
- Alterar rotação.
- Aplicar curva.
- Aplicar gradiente.
- Seguir entidade.
- Seguir projétil.
- Seguir osso.
- Fixar no terreno.
- Orbitar.
- Atrair.
- Repelir.
- Repetir.
- Atrasar.
- Interpolar.
- Encadear.
- Executar em paralelo.
- Reagir ao impacto.
- Reagir à distância.
- Reagir à velocidade.
- Reagir à intensidade.
- Encerrar.
- Dissolver.

Separar grafo lógico de poder e grafo visual.

O PowerVM continua sendo responsável pelos efeitos reais do poder.

O grafo de apresentação responde a eventos e propriedades autorizados.

Um efeito visual que representa uma explosão não deve causar dano adicional por conta própria.

---

# 106. EFEITOS PARAMÉTRICOS E ESCALÁVEIS

Os efeitos devem mudar conforme a intensidade real de um poder.

Exemplo:

Uma mesma manifestação energética pode ser:

- Um pequeno brilho na mão.
- Uma esfera de energia.
- Um projétil de grandes dimensões.
- Um feixe que atravessa uma montanha.
- Uma manifestação visível de outra região.

Não criar cinco poderes hardcoded para representar essas escalas.

Permitir curvas que relacionam propriedades reais a parâmetros visuais:

- Energia → tamanho.
- Força → impacto.
- Velocidade → comprimento de trilha.
- Temperatura → cor.
- Duração → quantidade de pulsos.
- Área → tamanho da onda.
- Estabilidade → deformação.
- Carga → intensidade emissiva.
- Resistência → aparência de barreira.

Esses relacionamentos devem ser configuráveis.

Implementar compressão ou normalização visual para evitar valores extremos causando estouro de precisão, partículas infinitas ou iluminação inutilizável.

A magnitude fictícia não deve determinar diretamente a quantidade de partículas processadas.

Um efeito cem vezes maior não precisa possuir cem vezes mais partículas.

---

# 107. MANIFESTAÇÕES ENERGÉTICAS

Permitir criar energias com identidade visual própria.

Exemplos:

- Energia Vermelha.
- Energia cósmica.
- Energia divina.
- Energia gravitacional.
- Energia temporal.
- Energia elétrica.
- Energia espiritual.
- Energia negativa.
- Energia luminosa.
- Energias completamente autorais.

Cada energia poderá possuir:

- Paleta.
- Núcleo.
- Contorno.
- Forma.
- Movimento.
- Pulsação.
- Ruído.
- Fragmentos.
- Trilhas.
- Comportamento de partículas.
- Assinatura sonora.
- Símbolos.
- Efeito ambiental.

A Energia Vermelha de Jhon Black poderá ser visualmente reconhecível em diferentes poderes sem exigir código específico para cada um.

Permitir que o usuário crie estilos energéticos como recursos compartilhados.

Uma organização poderá possuir uma assinatura energética reconhecível.

Não impor associação fixa entre cor e elemento.

---

# 108. FEIXES, RAIOS E PROJÉTEIS

Criar sistemas de apresentação para:

- Feixes contínuos.
- Raios instantâneos.
- Projéteis energéticos.
- Esferas.
- Discos.
- Lâminas de energia.
- Ondas cortantes.
- Correntes.
- Arcos elétricos.
- Projéteis fragmentados.
- Projéteis orbitais.

Cada manifestação poderá possuir núcleo, camadas externas, partículas, distorção, trilha e impacto.

Implementar representação visual coerente com a trajetória lógica real.

Não deixar projéteis visuais atravessarem obstáculos quando o projétil real foi interrompido.

Permitir confronto visual entre manifestações quando o sistema lógico detectar essa interação.

Exemplo:

Dois feixes se encontram e formam uma região de contato com ondas, faíscas e pressão energética.

A intensidade visual poderá representar a disputa calculada pelo sistema real.

Não criar o resultado da disputa apenas para produzir uma animação bonita.

---

# 109. EXPLOSÕES E ONDAS DE CHOQUE

Desenvolver explosões estilizadas de alta qualidade.

Camadas possíveis:

1. Clarão inicial.
2. Núcleo.
3. Expansão energética.
4. Onda de choque.
5. Fragmentos.
6. Poeira.
7. Fumaça.
8. Distorção.
9. Luz temporária.
10. Efeito residual.

Permitir explosões:

- Físicas.
- Energéticas.
- Elétricas.
- Gravitacionais.
- Térmicas.
- Congelantes.
- Temporais.
- Cósmicas.
- Autorais.

As ondas de choque poderão utilizar malhas animadas e shaders simples.

Permitir propagação visual sobre superfícies, sem exigir cálculos complexos de fluidos.

Integrar explosões à destruição real de estruturas.

Limitar partículas e destroços por orçamento.

Evitar que toda explosão seja apenas uma esfera emissiva crescendo.

Cada tipo deverá possuir movimento, composição e dissipação próprios.

---

# 110. AURAS E PRESENÇA DE PODER

Criar um sistema de auras persistentes e temporárias.

Auras poderão possuir:

- Camada corporal.
- Contorno.
- Chamas.
- Partículas.
- Energia ascendente.
- Símbolos.
- Anéis.
- Fragmentos.
- Distorção.
- Pulsação.
- Descargas.
- Som.
- Interação ambiental.

A aura poderá mudar conforme:

- Energia disponível.
- Estado emocional.
- Transformação.
- Dano.
- Concentração.
- Fúria.
- Intensidade do poder.
- Regras personalizadas.

Permitir auras discretas e manifestações extraordinárias.

A presença visual de um personagem poderá aumentar sem necessariamente revelar seu poder real a todos os NPCs.

Distinguir aparência, percepção e capacidade efetiva.

Não atribuir automaticamente medo ou prestígio apenas porque um shader está brilhando.

---

# 111. TRANSFORMAÇÕES

Criar apresentações de transformação configuráveis.

Possibilidades:

- Alteração corporal.
- Alteração de proporções.
- Crescimento.
- Mudança de material.
- Surgimento de armadura.
- Alteração de olhos.
- Mudança de cabelo.
- Surgimento de asas.
- Manifestação de energia.
- Dissolução.
- Reconstrução.
- Mudança de forma.
- Transformação de espécie.
- Formação de corpo energético.

Permitir transições progressivas ou instantâneas.

Camadas cinematográficas opcionais:

- Pulso de câmera.
- Elevação de partículas.
- Anéis.
- Fragmentos flutuantes.
- Alteração temporária de iluminação.
- Distorção.
- Ondas.
- Som.
- Mudança de postura.
- Animação especial.

Transformações visuais devem acompanhar a transformação lógica.

Não permitir que o personagem permaneça com colisões incompatíveis com sua forma real quando sua anatomia foi modificada.

---

# 112. PODERES TEMPORAIS

Criar uma linguagem visual específica para manipulação temporal.

Possibilidades:

- Dessaturação localizada.
- Partículas suspensas.
- Pós-imagens.
- Trilhas temporais.
- Anéis concêntricos.
- Deslocamento cromático moderado.
- Distorção.
- Movimento invertido visual.
- Ecos de posições anteriores.
- Alteração de frequência de animação.
- Fragmentos congelados.
- Símbolos temporais.

Quando um personagem desacelerar o tempo de uma região, representar a alteração real de velocidade dos elementos afetados.

Não simular paralisação apenas aplicando um filtro cinza na tela.

Preservar a distinção entre tempo global e tempo local.

Não reduzir automaticamente a velocidade de elementos imunes ao efeito.

Permitir que o criador configure a aparência da manipulação temporal.

---

# 113. GRAVIDADE, TELECINESE E PORTAIS

Gravidade:

- Campos.
- Distorção espacial.
- Anéis.
- Fragmentos orbitando.
- Poeira atraída.
- Compressão visual.
- Alterações de direção.
- Ondas gravitacionais estilizadas.

Telecinese:

- Objetos suspensos.
- Contornos opcionais.
- Trilhas.
- Fios energéticos opcionais.
- Pulsação.
- Indicação de força.
- Efeitos de movimento.

Portais:

- Moldura energética.
- Superfície animada.
- Distorção.
- Símbolos.
- Fragmentos.
- Transições.
- Coloração própria.
- Efeitos de entrada e saída.

Permitir visualização do destino através do portal quando viável.

Utilizar renderização adicional somente em portais importantes e próximos, com resolução e frequência limitadas.

Oferecer versão simplificada com superfície animada.

Não renderizar recursivamente quantidades ilimitadas de portais.

---

# 114. VELOCIDADE EXTREMA E VOO

Personagens extremamente rápidos precisam transmitir velocidade.

Utilizar:

- Trilhas.
- Pós-imagens.
- Estiramento visual moderado.
- Linhas de movimento.
- Partículas direcionais.
- Ondas de pressão.
- Poeira.
- Compressão visual.
- Alterações de FOV configuráveis.
- Efeitos sonoros.
- Impactos de pouso.
- Rastros aéreos.

Criar diferentes estilos de voo:

- Voo natural com asas.
- Voo energético.
- Levitação.
- Propulsão.
- Voo gravitacional.
- Voo cósmico.
- Voo personalizado.

Animações devem responder à velocidade e direção.

Não utilizar tremor constante de câmera como substituto para sensação de velocidade.

Manter legibilidade em combates aéreos.

Integrar velocidade extrema ao streaming de chunks e à apresentação de terreno distante.

---

# 115. IMPACTO E COMBATE CINEMATOGRÁFICO

Melhorar o feedback de todos os confrontos.

Cada impacto poderá utilizar:

- Flash localizado.
- Onda.
- Faíscas.
- Fragmentos.
- Poeira.
- Deformação visual.
- Reação corporal.
- Som.
- Animação.
- Trilha.
- Hit-stop visual opcional.
- Pequeno movimento de câmera.
- Efeito no terreno.

Diferenciar:

- Golpe leve.
- Golpe pesado.
- Golpe bloqueado.
- Golpe crítico.
- Ataque energético.
- Ataque defendido.
- Ataque absorvido.
- Ataque refletido.
- Ataque ineficaz.
- Impacto colossal.

Não transformar todo golpe em uma explosão gigante.

Criar contraste entre ataques comuns e manifestações extraordinárias.

Um soco simples deve parecer satisfatório.

Um golpe capaz de destruir uma montanha deve parecer incomparavelmente mais poderoso.

Hit-stop de apresentação não deve paralisar indevidamente a simulação global.

---

# 116. DESTRUIÇÃO VISUAL E ESTRUTURAL

Integrar efeitos à destruição persistente dos documentos anteriores.

Permitir representar:

- Rachaduras.
- Fraturas.
- Vidros quebrados.
- Paredes destruídas.
- Fachadas danificadas.
- Pavimentos colapsados.
- Crateras.
- Árvores derrubadas.
- Pontes destruídas.
- Ruínas.
- Desabamentos.
- Destruição de grandes estruturas.
- Alterações geográficas.

Utilizar estados visuais de dano.

Exemplo:

Intacto → danificado → severamente danificado → parcialmente destruído → ruína.

Permitir fragmentação modular.

Utilizar física detalhada apenas para os fragmentos relevantes e próximos.

Consolidar destroços após estabilização.

Atualizar colisões e navegação.

Persistir o estado visual necessário.

Não deixar milhares de corpos rígidos ativos indefinidamente.

Para destruição em escala urbana, utilizar hierarquias de estruturas e representações agregadas.

Uma cidade destruída precisa continuar visualmente destruída mesmo após descarregar e recarregar seus chunks.

---

# 117. PARTÍCULAS, POOLING E ORÇAMENTOS

Criar gerenciamento central de efeitos ativos.

Avaliar GPUParticles3D, CPUParticles3D, malhas animadas e soluções próprias conforme o caso.

Não utilizar partículas de CPU em grande escala sem medir o custo.

Implementar:

- Pooling quando benéfico.
- Reutilização de emissores.
- Compartilhamento de materiais.
- Limites por efeito.
- Limites globais.
- Priorização.
- LOD.
- Descarregamento.
- Dissipação.
- Cancelamento seguro.
- Controle de transparência.
- Controle de overdraw.

Categorias de prioridade:

1. Poderes do jogador.
2. Ataques importantes próximos.
3. Indicadores de perigo.
4. Personagens observados.
5. Acontecimentos relevantes.
6. Efeitos secundários.
7. Ambiente.
8. Decoração distante.

Quando o orçamento estiver excedido, reduzir primeiro efeitos secundários.

Nunca remover indicadores essenciais de ataques ou perigos apenas para melhorar FPS.

Permitir inspeção de partículas, emissores e efeitos ativos no painel de depuração.

---

# 118. CÂMERA CINEMATOGRÁFICA

Criar um sistema de câmeras reutilizável.

Modos:

- Terceira pessoa.
- Primeira pessoa opcional.
- Câmera livre.
- Câmera orbital.
- Câmera de observação.
- Câmera aérea.
- Câmera de combate.
- Câmera de apresentação.
- Câmera cinematográfica.
- Câmera fixa.
- Câmera personalizada.

Permitir:

- FOV configurável.
- Suavização.
- Limites de rotação.
- Colisão com cenário.
- Controle de zoom.
- Enquadramento automático opcional.
- Acompanhamento de personagens.
- Acompanhamento de projéteis.
- Acompanhamento de acontecimentos.
- Movimentos suaves.
- Transições.
- Vibração controlada.
- Ênfase de impacto.

Durante batalhas entre entidades de escalas muito diferentes, adaptar enquadramento e distância.

Permitir que o usuário desative shake, alterações de FOV, efeitos de lente e movimentos automáticos.

A câmera nunca deverá impedir o controle preciso do personagem.

---

# 119. MODO CINEMA E FOTOGRAFIA

Quero poder registrar visualmente os acontecimentos do meu universo.

Criar ferramentas de apresentação cinematográfica.

Modo fotografia:

- Pausa quando autorizada.
- Câmera livre.
- FOV.
- Enquadramento.
- Profundidade de campo opcional.
- Exposição.
- Ocultar HUD.
- Resolução.
- Filtros.
- Captura de imagem.

Modo cinema:

- Linha do tempo.
- Posições de câmera.
- Alvos.
- Movimento interpolado.
- Cortes.
- Transições.
- Câmera lenta.
- Configuração de iluminação.
- Controle de apresentação.
- Registro de acontecimentos.
- Exportação de vídeo quando tecnicamente viável.

Permitir criar cenas utilizando personagens, objetos e poderes já existentes.

Distinguir edição cinematográfica de alteração do cânone.

Uma cena criada em laboratório não deverá modificar automaticamente o universo principal.

Avaliar replay baseado em snapshots e registros de ações, reconhecendo as limitações de determinismo da física.

Não prometer reprodução perfeitamente idêntica sem validar o sistema.

---

# 120. PÓS-PROCESSAMENTO

Implementar pós-processamento controlado.

Avaliar:

- Bloom.
- Tone mapping.
- Exposição.
- Correção de cores.
- Oclusão ambiental.
- Profundidade de campo.
- Distorção.
- Vinheta.
- Motion blur opcional.
- Efeitos de lente.
- Contornos.
- Deslocamento cromático.
- Antialiasing.

Evitar utilização excessiva.

Bloom deve destacar energia e fontes luminosas, não transformar toda a cena em uma névoa branca.

Não aplicar deslocamento cromático permanentemente.

Não utilizar motion blur obrigatório.

Não tornar profundidade de campo intensa durante combate.

Oferecer perfis independentes para:

- Menu.
- Exploração.
- Combate.
- Oficinas.
- Cinema.

Permitir alterações temporárias e localizadas provocadas por acontecimentos.

Oferecer opções para reduzir flashes, brilhos intensos e efeitos de movimento.

---

# 121. ÁUDIO INTEGRADO À APRESENTAÇÃO

Embora este documento priorize gráficos, o impacto visual depende também do áudio.

Integrar VFX a assinaturas sonoras.

Categorias:

- Carregamento.
- Disparo.
- Impacto.
- Explosão.
- Transformação.
- Voo.
- Movimento.
- Aura.
- Distorção temporal.
- Gravidade.
- Portais.
- Destruição.
- Ambiente.

Utilizar variação de pitch, camadas e intensidade configuráveis.

Evitar repetição constante do mesmo som.

Criar limites para sons simultâneos.

Utilizar áudio espacial quando apropriado.

Permitir que cada energia, personagem ou organização possua identidade sonora própria.

Não utilizar músicas ou efeitos protegidos sem licença adequada.

---

# 122. REPRESENTAÇÃO VISUAL DA SIMULAÇÃO SOCIAL

Integrar apresentação gráfica ao universo vivo.

Cidades precisam refletir seus estados reais.

Cidade próspera:

- Ruas movimentadas.
- Construções novas.
- Iluminação.
- Atividades comerciais.

Cidade ameaçada:

- Alertas.
- Civis fugindo.
- Guardas.
- Veículos.
- Abrigos.

Cidade destruída:

- Ruínas.
- Fumaça.
- Destroços.
- Serviços interrompidos.
- Áreas abandonadas.

Cidade em reconstrução:

- Andaimes.
- Máquinas.
- Trabalhadores.
- Construções em diferentes estágios.

Herói prestigiado:

- Reconhecimento.
- Gestos.
- Celebrações.
- Símbolos.
- Monumentos quando efetivamente construídos.

Vilão temido:

- Expressões.
- Fuga.
- Pavor.
- Reações coerentes com o conhecimento dos habitantes.

Não gerar representações desconectadas do estado verdadeiro da simulação.

O mundo precisa parecer vivo porque está vivendo, não porque existem animações aleatórias.

---

# 123. DISTÂNCIA DE RENDERIZAÇÃO E LOD

O FORJA possuirá mundos gigantescos.

Criar níveis de detalhe independentes para:

- Terreno.
- Construções.
- Personagens.
- Criaturas.
- Vegetação.
- Materiais.
- Sombras.
- Animações.
- Partículas.
- Efeitos.
- Colisões visuais auxiliares.
- Interiores.

Exemplo para personagens:

LOD 0: personagem completo.

LOD 1: malha simplificada, redução de detalhes e acessórios.

LOD 2: representação corporal simplificada, menos atualizações de animação.

LOD 3: silhueta ou representação extremamente simplificada quando útil.

LOD 4: nenhuma representação gráfica, apenas estado lógico persistente.

A distância de LOD deve considerar tamanho aparente na tela, relevância, velocidade e magnitude.

Um personagem gigante pode permanecer visível a grandes distâncias.

Um civil comum pode desaparecer visualmente muito antes.

Não atrelar todos os sistemas ao mesmo raio fixo.

Implementar histerese para evitar troca repetitiva de LOD.

---

# 124. PERFIS GRÁFICOS

Criar pelo menos cinco perfis.

## Econômico

- Sombras limitadas.
- Poucas luzes dinâmicas.
- Partículas reduzidas.
- Vegetação simplificada.
- Distância menor.
- Efeitos alternativos leves.

## Equilibrado

- Sombras moderadas.
- Iluminação atmosférica.
- Partículas controladas.
- Boa distância visual.
- Efeitos estilizados completos dentro do orçamento.

## Alto

- Maior distância.
- Sombras detalhadas.
- Mais partículas.
- Materiais refinados.
- Efeitos adicionais.

## Cinematográfico

- Máxima qualidade artística disponível.
- Maior precisão de efeitos.
- Atmosfera refinada.
- Pós-processamento avançado quando suportado.
- Indicado para fotografias, cenas e hardware adequado.

## Personalizado

Controle independente sobre cada categoria.

Não transformar o modo econômico em um jogo visualmente incompreensível.

Os efeitos essenciais devem possuir versões alternativas.

Permitir resolução interna ajustável e técnicas de escalonamento quando suportadas.

---

# 125. ORÇAMENTO GRÁFICO ADAPTATIVO

Criar gerenciamento de qualidade adaptativa opcional.

Monitorar:

- FPS.
- Frame time.
- Custo de CPU.
- Custo de GPU quando disponível.
- Draw calls.
- Quantidade de objetos.
- Partículas.
- Luzes.
- Sombras.
- Memória.
- Transparências.
- Streaming.

Se o jogo estiver abaixo da meta configurada, reduzir progressivamente:

1. Efeitos ambientais secundários.
2. Partículas distantes.
3. Sombras secundárias.
4. Densidade visual distante.
5. Reflexos.
6. Pós-processamento.
7. Distância de detalhes.
8. Resolução interna, quando habilitada.

Utilizar histerese e períodos de estabilização.

Não alterar a qualidade a cada frame.

Não comprometer a leitura dos combates.

Não reduzir a simulação lógica dos personagens simplesmente porque a GPU está sobrecarregada.

Distinguir gargalos de CPU, GPU e memória.

---

# 126. OTIMIZAÇÃO DE MALHAS E DRAW CALLS

Investigar especialmente o custo dos corpos modulares existentes.

Personagens constituídos por muitas peças individuais podem gerar quantidade excessiva de draw calls.

Avaliar:

- Combinação de malhas.
- Compartilhamento de materiais.
- Atlas.
- Instanciamento.
- MultiMesh.
- Skinning.
- Malhas simplificadas.
- Agrupamento por material.
- Parâmetros por instância.
- LOD.
- Culling.
- Reutilização de recursos.

Manter as peças editáveis dentro das oficinas.

Quando apropriado, gerar uma representação otimizada para o runtime.

Distinguir:

- Modelo editável.
- Modelo de apresentação.
- Modelo de runtime.
- Modelo de baixa resolução.

Uma mudança de armadura, dano ou transformação poderá invalidar apenas as partes necessárias da representação otimizada.

Não reconstruir todas as malhas do personagem a cada frame.

---

# 127. HARDWARE DE REFERÊNCIA

Considerar o computador principal do proprietário:

- Ryzen 7 7735HS.
- Radeon 680M integrada.
- 24 GB de RAM.
- Linux Mint.

Confirmar informações reais durante a execução.

A GPU integrada compartilha memória com o sistema.

Portanto, evitar consumo excessivo de texturas, buffers e recursos gráficos.

Avaliar os renderizadores Forward+, Mobile e Compatibility conforme suporte, qualidade e desempenho real.

Não presumir que um renderizador será sempre melhor.

Criar uma matriz de funcionalidades suportadas por cada opção.

Meta desejada:

- 30 FPS estáveis como mínimo jogável.
- Buscar 60 FPS no perfil equilibrado.
- Priorizar consistência do frame time.

Essas são metas a validar, não resultados já alcançados.

Não sacrificar toda a identidade artística para alcançar um número arbitrário de FPS.

---

# 128. BENCHMARKS GRÁFICOS

Criar cenários de desempenho reproduzíveis.

## Benchmark A: menu

- Interface.
- Personagem.
- Pedestal.
- Partículas.
- Atmosfera.

## Benchmark B: personagens

- 1 personagem.
- 10 personagens.
- 25 personagens.
- 50 personagens.
- 100 personagens.

Distinguir quantidade visualizada de quantidade fisicamente simulada.

## Benchmark C: poderes

- Projéteis.
- Auras.
- Feixes.
- Explosões.
- Campos.
- Portais.
- Efeitos simultâneos.

## Benchmark D: mundo natural

- Florestas.
- Montanhas.
- Rios.
- Vegetação.
- Streaming.

## Benchmark E: metrópole

- Prédios.
- Ruas.
- Civis.
- Iluminação.
- Interiores.
- Voo sobre a cidade.

## Benchmark F: destruição

- Pequenos objetos.
- Casas.
- Grandes estruturas.
- Destroços.
- Poeira.
- Atualização do cenário.

## Benchmark G: sessão prolongada

- Viagens.
- Carregamento e descarregamento.
- Combates.
- Transformações.
- Trocas de universo.
- Entrada e saída das oficinas.

Registrar:

- Hardware.
- Renderizador.
- Resolução.
- Preset.
- FPS médio.
- Frame time mediano.
- Percentis p95 e p99.
- Draw calls.
- RAM.
- VRAM ou memória gráfica estimada.
- Objetos.
- Partículas.
- Tempos de carregamento.
- Crescimento da memória.

Não inventar resultados.

Comparar antes e depois.

---

# 129. PAINEL DE DEPURAÇÃO VISUAL

Criar ferramentas para visualizar:

- Draw calls.
- Malhas.
- Triângulos.
- Materiais.
- Luzes.
- Sombras.
- Partículas.
- Overdraw quando mensurável.
- Colisões.
- LOD.
- Chunks visuais.
- Chunks físicos.
- Limites de visibilidade.
- Ocultação.
- Instâncias.
- Memória.
- Tempo de shader quando mensurável.
- Custo de efeitos.
- Custo de animações.

Permitir selecionar um efeito ou objeto e inspecionar seus recursos.

Criar modos de visualização técnica:

- Wireframe.
- Normais.
- Materiais.
- Profundidade.
- LOD por cores.
- Colisões.
- Luzes.
- Limites espaciais.

Não utilizar permanentemente essas visualizações no runtime normal.

---

# 130. PERSISTÊNCIA E COMPARTILHAMENTO VISUAL

Todas as criações gráficas deverão integrar-se à biblioteca.

Salvar:

- Paletas.
- Materiais.
- Efeitos.
- Animações.
- Formas.
- Personagens.
- Configurações de câmera.
- Atmosferas.
- Cenários.
- Presets.
- Assinaturas energéticas.
- Templates.

Utilizar formatos versionados.

Permitir exportação de pacotes com dependências.

Validar referências ausentes.

Não perder materiais ou efeitos ao importar um personagem.

Não duplicar recursos desnecessariamente.

Permitir atualização seletiva de definições.

Manter compatibilidade com criações anteriores por migrações e valores padrão.

---

# 131. CENÁRIO DE VALIDAÇÃO VISUAL: AS 7 ESFERAS

Utilizar criações autorais já existentes como referência.

Não modificar seu cânone.

Criar uma demonstração gráfica contendo:

- Jhon Black.
- Energia Vermelha.
- Vilg Bronze.
- Armadura encantada.
- Outros personagens disponíveis.
- Uma metrópole moderna.
- Uma região montanhosa.
- Uma cidade flutuante.
- Uma região vulcânica.

Validar:

- Silhuetas.
- Animações.
- Voo.
- Auras.
- Transformações.
- Poderes.
- Feixes.
- Impactos.
- Destruição.
- Atmosfera.
- Distância visual.
- Câmera.
- Combate.
- Persistência.

O objetivo é comprovar que as ferramentas genéricas conseguem produzir apresentações diferentes sem código gráfico exclusivo para cada personagem.

Não inventar poderes ou características canônicas não fornecidas.

---

# 132. BIBLIOTECA DE EFEITOS INICIAIS

Criar uma biblioteca de templates visuais reutilizáveis.

Buscar variedade significativa, não dezenas de duplicatas com cores diferentes.

Categorias iniciais:

## Energia

- Aura suave.
- Aura intensa.
- Esfera.
- Feixe.
- Pulso.
- Onda.
- Lâmina.
- Disco.
- Chuva energética.
- Coluna.

## Elementos

- Chamas.
- Explosão térmica.
- Raio.
- Arco elétrico.
- Gelo.
- Cristalização.
- Vento.
- Tornado estilizado.
- Água.
- Lava.

## Espaço e tempo

- Portal.
- Distorção.
- Teletransporte.
- Campo gravitacional.
- Singularidade estilizada.
- Campo temporal.
- Eco temporal.
- Pós-imagem.
- Fragmentação espacial.
- Manifestação cósmica.

## Combate

- Impacto leve.
- Impacto pesado.
- Bloqueio.
- Defesa perfeita.
- Golpe crítico.
- Onda de choque.
- Quebra de barreira.
- Pouso poderoso.
- Trilha de arma.
- Confronto energético.

## Ambiente

- Poeira.
- Névoa.
- Fumaça.
- Brasas.
- Chuva.
- Neve.
- Folhas.
- Partículas mágicas.
- Fragmentos flutuantes.
- Luz atmosférica.

Todos devem ser editáveis, combináveis e salvos como novas criações.

---

# 133. ORDEM DE IMPLEMENTAÇÃO GRÁFICA

Não implementar tudo simultaneamente.

## Etapa 0: auditoria

- Analisar arquitetura.
- Identificar renderizador.
- Medir desempenho atual.
- Identificar problemas.
- Preservar recursos existentes.

## Etapa 1: identidade visual

- Temas.
- Paletas.
- Menu.
- Pedestal.
- Iluminação.
- Biblioteca.
- Padronização das oficinas.

Entrega: FORJA visualmente coerente com a referência conceitual.

## Etapa 2: personagens e materiais

- Silhuetas.
- Proporções.
- Materiais.
- Roupas.
- Armaduras.
- Animações básicas.
- Otimização de malhas.

Entrega: personagens estilizados e expressivos.

## Etapa 3: infraestrutura de VFX

- Gerenciador.
- Definições.
- Biblioteca.
- Partículas.
- Trilhas.
- Feixes.
- Auras.
- Impactos.
- Orçamentos.

Entrega: poderes visualmente impressionantes e reutilizáveis.

## Etapa 4: oficinas visuais

- Forja de efeitos.
- Grafos.
- Linha do tempo.
- Animações.
- Materiais.
- Presets.
- Testes.

Entrega: criação visual sem necessidade constante de programação.

## Etapa 5: mundo cinematográfico

- Terreno.
- Atmosfera.
- Céu.
- Vegetação.
- Água.
- Lava.
- Cidades.
- Regiões extraordinárias.
- LOD.

Entrega: mundo visualmente grandioso e explorável.

## Etapa 6: combate e destruição

- Feedback.
- Voo.
- Transformações.
- Câmera.
- Destruição.
- Efeitos ambientais.
- Persistência.

Entrega: confrontos espetaculares que realmente alteram o mundo.

## Etapa 7: cinema e refinamento

- Modo fotografia.
- Ferramentas cinematográficas.
- Qualidade adaptativa.
- Benchmarks.
- Correções.
- Otimizações.

A ordem pode ser ajustada de acordo com dependências reais dos documentos anteriores.

---

# 134. PROIBIÇÕES GRÁFICAS E TÉCNICAS

Não fazer:

- Abandonar o low poly em busca de realismo.
- Utilizar shaders excessivamente complexos sem benefício mensurável.
- Criar milhares de luzes dinâmicas.
- Utilizar partículas ilimitadas.
- Manter objetos invisíveis processando desnecessariamente.
- Carregar todos os interiores de uma metrópole.
- Renderizar todos os personagens existentes no universo.
- Criar materiais exclusivos desnecessários para cada entidade.
- Utilizar transparências excessivas.
- Exagerar no bloom.
- Tornar a interface ilegível.
- Sacrificar controles para produzir cenas cinematográficas.
- Confundir efeito visual com efeito lógico.
- Fazer dano exclusivamente visual.
- Criar destruição temporária que desaparece ao recarregar.
- Duplicar sistemas existentes.
- Criar menus sem funcionalidades reais.
- Remover liberdade de configuração.
- Tornar IA em nuvem obrigatória.
- Depender exclusivamente de recursos proprietários externos.
- Declarar metas de desempenho como alcançadas sem testes.
- Modificar o cânone das criações autorais.

---

# 135. REVISÃO FINAL E GARANTIA DE QUALIDADE

Após elaborar o planejamento técnico, releia integralmente este documento.

Cruze os requisitos com os documentos mestres anteriores.

Criar uma matriz contendo:

- Requisito.
- Sistema responsável.
- Código existente.
- Estado atual.
- Dependências.
- Prioridade.
- Implementação proposta.
- Custo estimado.
- Compatibilidade.
- Teste visual.
- Teste automatizado quando aplicável.
- Benchmark.
- Evidência de conclusão.

Identificar funcionalidades esquecidas.

Identificar incompatibilidades entre renderizadores.

Identificar riscos de memória e desempenho.

Verificar acessibilidade.

Verificar compatibilidade com resoluções menores.

Verificar integração entre oficinas e runtime.

Verificar que efeitos visuais respeitam os poderes reais.

Verificar que alterações físicas persistem.

Registrar as decisões gráficas na documentação do projeto.

Não entregar apenas um documento de planejamento.

Após a auditoria, iniciar a primeira etapa funcional respeitando as dependências e preservando a versão existente.

Cada etapa deverá terminar utilizável, testável e integrada.

# VISÃO FINAL

Quero abrir o FORJA e encontrar uma interface que transmita a sensação de estar diante de uma ferramenta capaz de criar universos.

Quero criar personagens com aparência própria, capazes de demonstrar personalidade, emoção e magnitude.

Quero criar poderes com efeitos extraordinários, utilizando partículas, formas, cores, manifestações, animações e comportamentos personalizados.

Quero voar sobre metrópoles gigantescas, atravessar montanhas vulcânicas, visitar civilizações flutuantes e observar fenômenos cósmicos.

Quero assistir a confrontos entre heróis e vilões que pareçam acontecimentos lendários.

Quero que um golpe poderoso tenha presença.

Quero que uma transformação seja memorável.

Quero que uma entidade colossal transmita sua escala.

Quero que a destruição possua consequências visuais e físicas reais.

Não quero fotorrealismo.

Não quero milhões de polígonos desperdiçados.

Quero beleza através de composição, estilização, iluminação, movimento, atmosfera e criatividade.

Quero que o FORJA permita criar o impossível sem obrigar seu criador a programar cada detalhe visual do impossível.

O FORJA não precisa parecer real.

**O FORJA PRECISA PARECER PODEROSO.**

FAÇA ACONTECER.