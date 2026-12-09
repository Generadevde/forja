# FORJA — ANEXO DE EXPANSÃO: CIVILIZAÇÕES VIVAS, METRÓPOLES E IMPACTO DOS SUPER-HUMANOS

Este documento complementa o documento mestre A Era dos Universos Vivos.

Não tratar os requisitos abaixo como simples ideias conceituais. Integrá-los ao planejamento, à arquitetura, à implementação e aos testes do FORJA.

O mundo precisa reagir verdadeiramente à existência de seus personagens, poderes, artefatos e acontecimentos.

## 47. METRÓPOLES E GRANDES CENTROS URBANOS

Não limitar as civilizações a pequenas aldeias medievais.

Quero poder criar cidades gigantescas, modernas, futuristas, medievais, alienígenas, mágicas ou híbridas.

Uma cidade moderna deverá poder possuir:

- Arranha-céus.
- Prédios residenciais.
- Condomínios.
- Apartamentos.
- Centros comerciais.
- Grandes avenidas.
- Rodovias.
- Viadutos.
- Pontes.
- Túneis.
- Hospitais.
- Escolas.
- Universidades.
- Estádios.
- Parques.
- Aeroportos.
- Estações de transporte.
- Indústrias.
- Bancos.
- Delegacias.
- Bases militares.
- Prisões.
- Sedes governamentais.
- Monumentos.
- Periferias.
- Bairros ricos e pobres.
- Centros históricos.
- Redes de energia.
- Sistemas de comunicação.
- Infraestrutura de abastecimento.

Permitir cidades com dezenas ou centenas de quilômetros quadrados, dependendo do tamanho do mundo.

Utilizar referências urbanísticas reais, inclusive visualizações do Google Earth, quando acessíveis, para compreender proporções, densidade, distribuição dos bairros, organização das avenidas, verticalização e identidade arquitetônica.

Não depender de copiar ou redistribuir imagens, texturas ou modelos proprietários dessas plataformas.

Criar um gerador urbano próprio, baseado em princípios urbanísticos.

A cidade precisa apresentar uma identidade visual coerente quando vista do chão, do alto de um prédio, durante um voo ou a quilômetros de distância.

## 48. GERAÇÃO URBANA HIERÁRQUICA

Criar as cidades em diferentes escalas:

1. Limites territoriais.
2. Distritos.
3. Bairros.
4. Rede viária.
5. Quadras.
6. Lotes.
7. Edifícios.
8. Pavimentos.
9. Interiores.
10. Objetos e habitantes.

Cada bairro poderá possuir características próprias:

- Riqueza.
- Densidade populacional.
- Criminalidade.
- Segurança.
- Arquitetura.
- Altura média dos prédios.
- Atividade econômica.
- Influência política.
- Presença de organizações.
- Qualidade da infraestrutura.

Os prédios precisam possuir geometria física, colisões e identidade persistente.

Gerar interiores proceduralmente ou utilizar modelos modulares carregados sob demanda.

Não carregar todos os apartamentos de uma metrópole simultaneamente.

Ao entrar em um edifício, carregar seus espaços necessários de forma coerente.

As cidades devem crescer e mudar ao longo dos anos. Novos bairros podem surgir, prédios podem ser construídos, regiões podem prosperar ou entrar em decadência.

Permitir ao criador desenhar cidades manualmente, gerar cidades automaticamente ou combinar os dois métodos.

## 49. DESTRUIÇÃO UNIVERSAL E ESCALÁVEL

Quero que todas as estruturas físicas do mundo possam sofrer alterações ou destruição quando submetidas a poderes de magnitude suficiente, respeitando as leis configuradas.

Não criar cidades compostas exclusivamente por objetos indestrutíveis.

Elementos potencialmente destrutíveis:

- Portas.
- Janelas.
- Móveis.
- Paredes.
- Casas.
- Prédios.
- Arranha-céus.
- Pontes.
- Rodovias.
- Montanhas.
- Florestas.
- Fortalezas.
- Monumentos.
- Veículos.
- Infraestruturas.
- Regiões inteiras.
- Continentes e planetas, quando as regras permitirem essa escala.

Cada elemento deve possuir propriedades configuráveis:

- Material.
- Massa.
- Densidade.
- Integridade.
- Resistência física.
- Resistência térmica.
- Resistência energética.
- Resistências especiais.
- Sustentação estrutural.
- Estado de dano.
- Capacidade de regeneração.

A destruição deve depender do poder aplicado, da área afetada, da duração, das resistências e das regras de interação.

Exemplos conceituais:

- Um personagem comum quebra uma janela.
- Um super-humano atravessa uma parede.
- Um personagem poderoso destrói uma casa.
- Uma entidade superior derruba um arranha-céu.
- Uma entidade colossal devasta uma cidade.
- Uma entidade cósmica altera uma montanha ou uma região inteira.

Não determinar a destruição somente por uma estatística genérica de força. Considerar concentração de energia, tipo de poder, alcance, resistência do material e propriedades especiais.

Permitir materiais e estruturas protegidos por leis sobrenaturais.

## 50. DESTRUIÇÃO SEM COLAPSAR O DESEMPENHO

Não simular individualmente milhões de fragmentos físicos.

Criar níveis de destruição.

### Destruição localizada

Pequenos objetos, paredes, janelas e partes de estruturas próximas.

### Destruição estrutural

Danos em pavimentos, pilares, módulos, fachadas e seções de construções.

### Destruição de grandes estruturas

Colapso visual e físico simplificado de prédios, pontes e fortalezas.

### Destruição regional

Alteração persistente de bairros, cidades, florestas e terrenos mediante operações hierárquicas.

### Destruição continental ou planetária

Alterações de grande escala no estado geográfico, ambiental e populacional, sem precisar carregar todos os chunks envolvidos.

Utilizar:

- Malhas alternativas de dano.
- Fragmentação modular.
- Fragmentos físicos limitados.
- Consolidação de destroços.
- Crateras e alterações de terreno.
- Atualização localizada das colisões.
- Atualização da navegação.
- LOD de destruição.
- Simulação estrutural simplificada.
- Eventos de impacto regional.
- Persistência de ruínas.
- Operações espaciais hierárquicas.

O orçamento computacional limita a quantidade de detalhes físicos simultâneos, não necessariamente a magnitude fictícia do poder.

Se um personagem destruir uma cidade inteira, essa cidade precisa continuar destruída quando eu retornar.

Não quero que o mapa seja restaurado silenciosamente porque descarreguei seus chunks.

## 51. CONSEQUÊNCIAS REAIS DA DESTRUIÇÃO

A destruição não termina quando o efeito visual desaparece.

Uma cidade devastada poderá sofrer:

- Feridos e mortes conforme as regras do universo.
- Deslocamento populacional.
- Perda de moradias.
- Interrupção de serviços.
- Falta de energia.
- Interrupção de transporte.
- Redução da produção.
- Escassez de recursos.
- Aumento dos preços.
- Queda da segurança.
- Crises políticas.
- Migração.
- Mudanças de governo.
- Intervenção de outras civilizações.
- Recrutamento de heróis.
- Investigações.
- Reconstrução.

Não é necessário simular individualmente cada morador, cada fio elétrico ou cada transação financeira.

Utilizar sistemas agregados coerentes.

Porém, suas consequências devem ser observáveis fisicamente.

Se uma cidade está em reconstrução, quero encontrar obras, trabalhadores e estruturas sendo restauradas.

Se foi abandonada, quero encontrar ruas vazias, construções degradadas e vestígios de sua história.

## 52. GOVERNOS E SISTEMAS POLÍTICOS

Criar uma Oficina de Governos.

Permitir diferentes modelos:

- Democracia.
- República.
- Monarquia.
- Monarquia constitucional.
- Império.
- Ditadura.
- Governo militar.
- Teocracia.
- Oligarquia.
- Federação.
- Confederação.
- Conselho de anciãos.
- Governo corporativo.
- Sociedade tribal.
- Governo de inteligência artificial.
- Governo de entidades sobrenaturais.
- Anarquia.
- Sistemas completamente personalizados.

Cada governo poderá possuir:

- Líderes.
- Ministros ou equivalentes.
- Conselhos.
- Instituições.
- Leis.
- Ideologia fictícia.
- Autoridade.
- Legitimidade.
- Popularidade.
- Estabilidade.
- Corrupção.
- Capacidade administrativa.
- Orçamento.
- Tributação.
- Forças militares.
- Segurança pública.
- Política externa.
- Controle territorial.
- Relações com organizações e heróis.

Não obrigar todas as civilizações a possuir eleições ou instituições humanas convencionais.

Criar regras configuráveis de sucessão, eleição, conquista, hereditariedade, nomeação ou outras formas de transferência de poder.

Governos devem poder surgir, evoluir, entrar em crise, ser substituídos e desaparecer.

Personagens importantes poderão tornar-se governantes através dos mecanismos válidos daquela sociedade.

## 53. INTELIGÊNCIA DOS GOVERNOS

Governos precisam possuir objetivos próprios e capacidade de reagir aos acontecimentos.

Possíveis objetivos:

- Proteger a população.
- Manter a estabilidade.
- Expandir territórios.
- Aumentar a riqueza.
- Desenvolver tecnologia.
- Controlar recursos.
- Recrutar heróis.
- Conter ameaças.
- Negociar tratados.
- Investigar artefatos.
- Preservar sua autoridade.

Um governo poderá tomar decisões como:

- Mobilizar suas forças de defesa.
- Solicitar ajuda de organizações.
- Negociar com personagens poderosos.
- Declarar estado de emergência.
- Evacuar bairros.
- Suspender atividades.
- Investir na reconstrução.
- Criar novas leis.
- Oferecer recompensas.
- Reconhecer um herói.
- Restringir poderes considerados perigosos.
- Romper relações diplomáticas.
- Formar alianças internacionais.

Essas decisões precisam produzir consequências reais.

Se um governo enviar uma organização para investigar um vilão, seus integrantes devem receber objetivos, viajar e executar a missão dentro do universo.

Não apenas escrever uma notícia dizendo que a missão foi realizada.

## 54. DIPLOMACIA E RELAÇÕES INTERNACIONAIS

Civilizações e governos poderão estabelecer relações entre si.

Implementar:

- Alianças.
- Rivalidades.
- Tratados.
- Relações comerciais.
- Fronteiras.
- Sanções.
- Acordos de defesa.
- Disputas territoriais.
- Guerras.
- Tréguas.
- Rendição.
- Cooperação científica.
- Compartilhamento de informações.
- Ajuda humanitária.
- Reconhecimento de governos.

As relações devem depender de interesses, história, recursos, ideologias fictícias, ameaças e decisões.

Uma entidade extremamente poderosa poderá alterar o equilíbrio político mundial.

Exemplo: se um reino possuir um personagem capaz de derrotar exércitos inteiros, outras civilizações poderão considerá-lo um aliado estratégico, uma ameaça ou um motivo para buscar novas defesas.

Não reduzir toda diplomacia a uma simples comparação de força militar.

## 55. ECONOMIA FUNCIONAL E SIMPLIFICADA

Não quero uma economia que exista somente como uma barra decorativa de riqueza.

Também não quero simular individualmente cada centavo gasto por milhões de cidadãos.

Criar uma economia intermediária, funcional e escalável.

Cada cidade ou civilização poderá possuir indicadores:

- População.
- Produção.
- Consumo.
- Estoques.
- Oferta.
- Demanda.
- Preços.
- Riqueza.
- Emprego.
- Renda média.
- Arrecadação.
- Despesas públicas.
- Infraestrutura.
- Importações.
- Exportações.
- Dívidas.
- Desenvolvimento econômico.
- Desigualdade.

Categorias de produção configuráveis:

- Alimentação.
- Agricultura.
- Mineração.
- Indústria.
- Construção.
- Tecnologia.
- Energia.
- Serviços.
- Transporte.
- Comércio.
- Pesquisa.
- Produção mágica.
- Recursos especiais.

Criar ciclos econômicos coerentes.

Exemplo:

Produção de alimentos → estoques → distribuição → consumo → alteração dos preços → reação da população.

Se uma região produtora for destruída, a oferta poderá cair.

Se a demanda superar a oferta, os preços poderão aumentar.

Se uma cidade ficar insegura, comerciantes e trabalhadores poderão migrar.

Se uma cidade prosperar, poderá atrair população, investimentos e novas construções.

Permitir moedas diferentes, economia de troca, sociedades sem moeda e recursos energéticos utilizados como riqueza.

Utilizar atualização econômica diária, semanal ou mensal, conforme o nível de simulação.

Evitar criação ilimitada de recursos e dinheiro sem origem, exceto quando uma regra autoral permitir explicitamente.

## 56. POPULAÇÃO E COMPORTAMENTO COLETIVO

Cada população deverá possuir um estado social.

Indicadores possíveis:

- Felicidade.
- Esperança.
- Confiança.
- Medo.
- Pavor.
- Segurança percebida.
- Descontentamento.
- Patriotismo.
- Hostilidade.
- Admiração.
- Moral coletiva.
- Confiança no governo.
- Confiança nos heróis.
- Percepção de ameaças.

Esses indicadores devem surgir dos acontecimentos reais, das condições econômicas, da segurança e das informações disponíveis.

Populações poderão:

- Celebrar.
- Protestar.
- Migrar.
- Fugir.
- Buscar proteção.
- Organizar movimentos.
- Apoiar governos.
- Rejeitar governos.
- Apoiar organizações.
- Temer personagens.
- Admirar personagens.
- Desenvolver tradições.
- Criar monumentos.

Utilizar grupos populacionais agregados com características diferentes.

Uma mesma cidade poderá conter pessoas que admiram determinado herói e outras que o consideram perigoso.

Não tratar todos os habitantes como uma mente coletiva homogênea.

## 57. MEDO, PAVOR E EMOÇÕES INDIVIDUAIS

Expandir o comportamento emocional dos NPCs.

Emoções relevantes:

- Medo.
- Pavor.
- Coragem.
- Admiração.
- Esperança.
- Gratidão.
- Raiva.
- Tristeza.
- Ódio.
- Respeito.
- Confiança.
- Desespero.
- Curiosidade.
- Lealdade.

Essas emoções devem influenciar decisões reais.

Um civil que testemunha um personagem destruir um prédio poderá:

- Fugir.
- Procurar abrigo.
- Avisar outras pessoas.
- Ajudar alguém.
- Pedir socorro.
- Esconder-se.
- Permanecer paralisado temporariamente.
- Tentar registrar ou observar o acontecimento.
- Procurar proteção de um herói.

O comportamento dependerá de personalidade, conhecimento, experiência, coragem, relações e intensidade da ameaça.

Um guerreiro experiente pode reagir de maneira diferente de um civil.

Uma pessoa que perdeu sua casa durante uma batalha poderá desenvolver medo ou ressentimento em relação aos envolvidos.

Não atribuir medo automaticamente a todos os NPCs apenas porque um personagem possui atributos elevados.

O medo precisa depender da percepção da ameaça, das demonstrações observadas, da reputação conhecida e das capacidades daquele indivíduo.

Permitir poderes específicos capazes de causar terror sobrenatural, cuja execução respeitará as regras do universo.

## 58. REPUTAÇÃO, PRESTÍGIO E LEGADO

Criar um sistema profundo de reconhecimento social.

Separar:

- Poder real.
- Poder conhecido.
- Fama.
- Prestígio.
- Respeito.
- Admiração.
- Infâmia.
- Temor.
- Autoridade.
- Influência.
- Legitimidade.
- Legado histórico.

Um personagem pode ser extremamente poderoso e completamente desconhecido.

Outro pode ser famoso sem possuir grande poder.

A reputação deve possuir escopo:

- Individual.
- Bairro.
- Cidade.
- Região.
- Civilização.
- Organização.
- Continente.
- Planeta.
- Universo.

A reputação também poderá variar entre culturas e grupos.

Um personagem pode ser considerado herói em uma civilização e criminoso em outra.

Não criar apenas um número global de karma.

Cada grupo deve formar opiniões conforme seus valores, interesses, conhecimentos e experiências.

Prestígio poderá ser conquistado através de:

- Salvamento de pessoas.
- Proteção de cidades.
- Derrota de ameaças.
- Descobertas.
- Grandes feitos.
- Liderança.
- Pesquisa.
- Sacrifícios.
- Conquistas.
- Ensino.
- Desenvolvimento de técnicas.
- Participação em acontecimentos históricos.

Infâmia poderá surgir de atos considerados condenáveis por determinada sociedade.

O reconhecimento deve depender do conhecimento público.

Se um herói derrotar uma ameaça sem testemunhas, seu feito poderá permanecer desconhecido até que alguém descubra o ocorrido.

## 59. CONSEQUÊNCIAS DO PRESTÍGIO

O prestígio deve modificar o comportamento do mundo.

Um herói reconhecido poderá receber:

- Saudações de civis.
- Pedidos de ajuda.
- Presentes.
- Convites para organizações.
- Propostas de treinamento.
- Aprendizes.
- Reconhecimento governamental.
- Títulos.
- Condecorações.
- Recompensas.
- Acesso a locais especiais.
- Oportunidades políticas.
- Admiradores.
- Seguidores.
- Monumentos.
- Livros sobre sua história.
- Rivalidades.

Um vilão temido poderá provocar:

- Evacuações.
- Alertas.
- Mobilização de organizações.
- Mudanças nas rotas comerciais.
- Aumento da segurança.
- Recompensas por sua captura.
- Investigações.
- Reações diplomáticas.
- Formação de alianças contra ele.
- Surgimento de seguidores.
- Rendição de adversários.
- Abandono de regiões.

Essas reações devem acontecer fisicamente quando observadas.

Se eu estiver andando pela cidade controlando um herói famoso, quero perceber que as pessoas sabem quem ele é.

Se estiver controlando um vilão extremamente temido, quero observar pessoas reconhecendo sua presença, fugindo ou reagindo conforme sua personalidade.

Não limitar a reputação a um painel de estatísticas.

## 60. HERÓIS COMO INSTITUIÇÃO SOCIAL

Permitir que civilizações desenvolvam suas próprias formas de lidar com indivíduos extraordinários.

Exemplos:

- Associações de heróis.
- Academias.
- Agências governamentais.
- Ordens independentes.
- Rankings oficiais.
- Sistemas de licenciamento.
- Equipes de resposta.
- Heróis mercenários.
- Vigilantes independentes.
- Defensores de territórios.
- Guardiões planetários.
- Organizações interdimensionais.

Cada instituição poderá possuir critérios de recrutamento, hierarquia, regras, orçamento, sede, membros e responsabilidades.

Heróis podem discordar entre si, abandonar organizações, recusar missões, competir por reconhecimento ou criar grupos próprios.

Não impor que todos os personagens poderosos desejem ser heróis.

Alguns poderão viver anonimamente.

Outros poderão buscar fama.

Outros poderão rejeitar qualquer autoridade.

## 61. AMEAÇAS E SISTEMAS DE ALERTA

Criar classificações de ameaça configuráveis por civilização.

Exemplo inicial:

- Ameaça individual.
- Ameaça local.
- Ameaça urbana.
- Ameaça regional.
- Ameaça nacional.
- Ameaça continental.
- Ameaça planetária.
- Ameaça cósmica.

A classificação poderá considerar:

- Capacidade destrutiva conhecida.
- Hostilidade.
- Histórico.
- Localização.
- Intenções presumidas.
- Mobilidade.
- Resistência.
- Poderes demonstrados.
- Probabilidade de novos conflitos.

Uma entidade poderosa não precisa ser considerada hostil automaticamente.

Os governos poderão avaliar ameaças incorretamente quando não possuem informações suficientes.

Alertas devem acionar sistemas reais:

- Evacuação.
- Abrigos.
- Mobilização.
- Comunicação.
- Interrupção de serviços.
- Defesa.
- Investigação.
- Convocação de personagens capazes de responder.

Permitir alertas falsos, mudanças de classificação e respostas inadequadas.

## 62. NOTÍCIAS, RUMORES E COMUNICAÇÃO

Criar sistemas de comunicação adequados à tecnologia e cultura de cada civilização.

Possibilidades:

- Conversas.
- Mensageiros.
- Cartas.
- Jornais.
- Rádio.
- Televisão.
- Redes digitais fictícias.
- Comunicação telepática.
- Redes mágicas.
- Comunicação interplanetária.

Notícias devem derivar de acontecimentos registrados.

Separar:

- Fato real.
- Testemunho.
- Rumor.
- Informação oficial.
- Informação desconhecida.
- Interpretação.
- Propaganda.

Cada informação poderá possuir origem, data, alcance e confiabilidade.

Uma batalha pode ser conhecida imediatamente em uma cidade tecnologicamente avançada e demorar dias para chegar a um reino medieval.

A fama de um herói deve se espalhar através dos meios de comunicação e das relações sociais.

Não fazer todos os personagens saberem instantaneamente tudo que acontece no universo.

Criar uma central de notícias acessível ao jogador e ao observador.

## 63. LEIS, CRIMES E RESPONSABILIDADE

Cada governo poderá definir leis próprias.

As leis podem tratar de:

- Propriedade.
- Comércio.
- Uso de poderes.
- Destruição de propriedade.
- Violência.
- Entrada em territórios.
- Artefatos perigosos.
- Organizações.
- Direitos de espécies.
- Responsabilidades de personagens extraordinários.

Implementar um sistema jurídico simplificado:

Acontecimento → evidências → investigação → identificação → decisão institucional → consequência.

Permitir acusações equivocadas, absolvições, disputas e diferenças culturais.

Não transformar toda ação automaticamente em crime global.

Um herói que destrói parte de uma cidade durante uma batalha poderá ser admirado por ter protegido seus habitantes, mas também investigado pelos prejuízos causados.

Essa tensão deve ser possível dentro do sistema, sem depender de uma história previamente escrita.

## 64. MUNDO FISICAMENTE REATIVO

A simulação agregada precisa possuir manifestações físicas.

Exemplos:

- Cidade próspera: ruas movimentadas e novas construções.
- Cidade em crise: lojas fechadas e redução de atividades.
- Cidade ameaçada: alertas, guardas e evacuações.
- Cidade destruída: ruínas e destroços.
- Cidade em reconstrução: trabalhadores e obras.
- Herói admirado: reconhecimento e celebrações.
- Vilão temido: fuga, medo e mobilização.
- Governo instável: protestos e mudanças institucionais.
- Guerra: movimentação de forças e alterações territoriais.

Quando a região estiver carregada, gerar representações físicas vinculadas ao estado verdadeiro da região.

Não gerar uma multidão aleatória celebrando um personagem que ninguém conhece.

Não mostrar uma cidade intacta se sua integridade foi reduzida drasticamente na simulação.

Não apresentar trabalhadores reconstruindo um prédio sem que exista uma operação de reconstrução correspondente.

## 65. SIMULAÇÃO SOCIAL E ECONÔMICA EM GRANDE ESCALA

Utilizar granularidade variável.

### Personagens importantes

Simulação individual com identidade, emoções, objetivos, relações, localização e histórico.

### Civis próximos

Representações físicas com comportamentos individuais, emoções e atividades.

### Populações distantes

Grupos agregados por cidade, bairro, profissão, cultura, condições econômicas e características sociais.

### Instituições

Simulação por decisões, recursos, capacidades e objetivos.

### Civilizações

Simulação macroeconômica, demográfica, política e territorial.

Frequências de atualização independentes:

- Física: conforme necessidade do runtime.
- IA próxima: atualização escalonada.
- IA distante: por intervalos ou eventos.
- População: ciclos apropriados.
- Economia: ciclos econômicos.
- Governos: decisões periódicas e eventos críticos.
- História: registro de acontecimentos relevantes.

Todos os níveis precisam compartilhar informações coerentes.

Um acontecimento não poderá ser aplicado duas vezes por sistemas diferentes.

Não instanciar fisicamente toda a população de uma metrópole.

Uma metrópole com milhões de habitantes poderá possuir população estatística, personagens persistentes relevantes e uma quantidade controlada de civis fisicamente ativos.

## 66. OFICINA DE SOCIEDADES

Criar uma oficina unificada para configurar:

- Espécies.
- Culturas.
- Governos.
- Civilizações.
- Economias.
- Leis.
- Religiões fictícias.
- Instituições.
- Organizações.
- Arquitetura.
- Tecnologia.
- Relações internacionais.
- Valores sociais.
- Reconhecimento de heróis.
- Classificações de ameaças.
- Meios de comunicação.

Oferecer templates editáveis:

- Reino medieval.
- República moderna.
- Império galáctico.
- Civilização mágica.
- Sociedade tribal.
- Metrópole de super-heróis.
- Mundo pós-apocalíptico.
- Civilização alienígena.
- Governo sobrenatural.
- Sociedade personalizada.

O usuário poderá criar uma sociedade em poucos minutos no modo simples e aprofundar suas características no modo avançado.

## 67. TESTE DE ACEITAÇÃO — A QUEDA DE UMA METRÓPOLE

Criar um cenário de validação integrado.

1. Gerar uma metrópole moderna com prédios, arranha-céus, bairros e população.
2. Criar um governo funcional.
3. Criar economia, serviços públicos e organizações.
4. Introduzir heróis com diferentes personalidades e objetivos.
5. Introduzir um antagonista poderoso em uma região distante.
6. Atribuir objetivos autônomos ao antagonista.
7. Permitir que ele viaje até a metrópole.
8. Permitir que sua presença seja descoberta por testemunhas.
9. Fazer informações circularem pela população.
10. Permitir que ele destrua fisicamente estruturas utilizando seus poderes.
11. Fazer civis reagirem emocionalmente.
12. Fazer habitantes fugirem ou procurarem proteção.
13. Fazer o governo reconhecer a ameaça.
14. Fazer organizações receberem objetivos de resposta.
15. Fazer heróis viajarem autonomamente até o local.
16. Executar um confronto físico usando o combate real.
17. Registrar os danos e consequências.
18. Atualizar a economia e a infraestrutura.
19. Atualizar a reputação dos participantes.
20. Permitir que a população reconheça os heróis responsáveis.
21. Permitir investigações e decisões governamentais.
22. Iniciar reconstrução quando houver recursos e decisões apropriadas.
23. Salvar o universo.
24. Fechar e reabrir o programa.
25. Verificar a persistência de toda a cadeia de consequências.
26. Avançar cinquenta anos.
27. Visitar novamente a cidade e consultar sua história.

Não determinar antecipadamente quem vence.

O antagonista pode vencer, fugir, desistir, ser derrotado ou provocar consequências inesperadas.

O importante é comprovar que os sistemas se comunicam e que o mundo realmente reage.

## 68. ORDEM DE IMPLEMENTAÇÃO E RESPONSABILIDADE

Incorporar todos estes requisitos à matriz de rastreabilidade anterior.

Organizar por dependência técnica:

1. Terreno, chunks e coordenadas.
2. Geração urbana e construções.
3. Persistência.
4. Navegação e personagens.
5. Destruição modular.
6. População e economia.
7. Governos e organizações.
8. Conhecimento e emoções.
9. Reputação e prestígio.
10. Reações coletivas.
11. Notícias e comunicação.
12. Integração dos acontecimentos.
13. Refinamento visual e desempenho.

Não implementar todos os sistemas como módulos isolados sem integração.

Não criar funcionalidades decorativas para marcar requisitos como concluídos.

Cada sistema deverá possuir:

- Estado real.
- Regras.
- Operações.
- Integração.
- Persistência.
- Representação visual quando aplicável.
- Testes automatizados.
- Cenários de aceitação.
- Métricas de desempenho.

Revisar novamente o documento mestre completo e este anexo antes da implementação.

Identificar dependências esquecidas, inconsistências e limitações técnicas.

Preservar os sistemas anteriores do FORJA.

Não criar um novo projeto.

Não transformar o FORJA em um simulador puramente textual.

Não exigir simulação microscópica de todos os habitantes.

Construir uma simulação suficientemente profunda para produzir acontecimentos autênticos, coerentes, observáveis e jogáveis.

# VISÃO FINAL

Quero criar um herói e descobrir o que sua existência significa para aquele mundo.

Quero que pessoas tenham medo de vilões não porque escrevi que elas têm medo, mas porque testemunharam ou descobriram suas ações.

Quero que governos reconheçam ameaças, civilizações reajam, heróis conquistem prestígio, cidades sejam destruídas e reconstruídas, economias mudem e acontecimentos se transformem em história.

Quero voar sobre uma metrópole gigantesca, descer entre seus prédios, conversar com seus habitantes, encontrar personagens importantes e utilizar poderes capazes de alterar fisicamente aquele lugar.

Quero que cada criação minha tenha a possibilidade de mudar o universo.

FAÇA ACONTECER.

Não quero apenas a descrição de um mundo vivo.

Quero o mundo vivo.