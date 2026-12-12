class_name NodeCatalog
extends RefCounted
## Catálogo extensível de tipos de nó da linguagem de fenômenos.
## Cada nó tem contrato de entradas/saídas tipadas, parâmetros, custo estimado e documentação.
## Um nó só entra aqui quando a PowerVM tem implementação real para ele (ver tests/test_catalog.gd).
##
## Tipos de porta: fluxo, numero, booleano, vetor, posicao, entidade, conjunto, massa,
##                 conjunto_massas, texto, qualquer.

const COMPAT := {
	"numero": ["numero", "booleano"],
	"booleano": ["booleano", "numero"],
	"vetor": ["vetor", "posicao"],
	"posicao": ["posicao", "vetor"],
	"entidade": ["entidade"],
	"conjunto": ["conjunto", "entidade"],
	"massa": ["massa"],
	"conjunto_massas": ["conjunto_massas", "massa"],
	"texto": ["texto"],
}

const EVENTS := ["pressionar", "segurar", "soltar", "acertar", "cancelar", "intervalo", "receber_dano", "derrotado"]

static var _nodes: Dictionary = {}


static func can_connect(from_type: String, to_type: String) -> bool:
	if to_type == "qualquer" or from_type == "qualquer":
		return true
	return from_type in COMPAT.get(to_type, [to_type])


static func get_node_type(t: String) -> Dictionary:
	_ensure()
	return _nodes.get(t, {})


static func has_type(t: String) -> bool:
	_ensure()
	return _nodes.has(t)


static func all_types() -> Array:
	_ensure()
	return _nodes.keys()


static func by_family() -> Dictionary:
	_ensure()
	var out := {}
	for t in _nodes:
		var f: String = _nodes[t].familia
		if not out.has(f):
			out[f] = []
		out[f].append(t)
	return out


static func _reg(t: String, familia: String, rotulo: String, doc: String, entradas: Dictionary, saidas: Dictionary,
		params: Dictionary = {}, fluxo: bool = false, custo: float = 1.0, evento: String = "") -> void:
	_nodes[t] = {
		"tipo": t, "familia": familia, "rotulo": rotulo, "doc": doc,
		"entradas": entradas, "saidas": saidas, "params": params,
		"fluxo": fluxo, "custo": custo, "evento": evento,
	}


static func _ensure() -> void:
	if not _nodes.is_empty():
		return
	# --- Eventos (pontos de entrada) --------------------------------------
	_reg("evento.pressionar", "Eventos", "Ao pressionar", "Dispara uma vez quando o comando do verbo é pressionado.", {}, {}, {}, true, 0.0, "pressionar")
	_reg("evento.segurar", "Eventos", "Enquanto segura", "Dispara a cada tick enquanto o comando está segurado.", {}, {"dt": "numero", "tempo": "numero"}, {}, true, 0.0, "segurar")
	_reg("evento.soltar", "Eventos", "Ao soltar", "Dispara quando o comando é solto.", {}, {"tempo": "numero"}, {}, true, 0.0, "soltar")
	_reg("evento.acertar", "Eventos", "Ao acertar", "Dispara quando uma massa lançada por este verbo toca uma entidade.", {}, {"massa": "massa", "alvo": "entidade", "ponto": "posicao"}, {}, true, 0.0, "acertar")
	_reg("evento.cancelar", "Eventos", "Ao cancelar", "Dispara quando a ação é cancelada (troca de verbo, derrota).", {}, {}, {}, true, 0.0, "cancelar")
	_reg("evento.intervalo", "Eventos", "A cada intervalo", "Verbo passivo: dispara sozinho a cada 'intervalo' segundos (parâmetro do verbo).", {}, {"dt": "numero"}, {}, true, 0.0, "intervalo")
	_reg("evento.receber_dano", "Eventos", "Ao receber dano", "Reação quando o dono do poder sofre dano.", {}, {"quantidade": "numero", "fonte": "entidade"}, {}, true, 0.0, "receber_dano")
	_reg("evento.derrotado", "Eventos", "Ao ser derrotado", "Reação no instante da derrota (pode evitá-la, ex.: cura de emergência).", {}, {"fonte": "entidade"}, {}, true, 0.0, "derrotado")
	# --- Contexto -----------------------------------------------------------
	_reg("ctx.conjurador", "Fontes", "Conjurador", "A entidade que usa o poder.", {}, {"saida": "entidade"})
	_reg("ctx.intensidade", "Fontes", "Intensidade", "Intensidade escolhida (roda do mouse).", {}, {"saida": "numero"})
	_reg("ctx.dt", "Fontes", "Delta de tempo", "Tempo de simulação deste tick (s).", {}, {"saida": "numero"})
	_reg("ctx.tempo_segurando", "Fontes", "Tempo segurando", "Há quanto tempo o comando está segurado (s).", {}, {"saida": "numero"})
	_reg("ctx.mira_direcao", "Fontes", "Direção da mira", "Direção normalizada da mira a partir da mão.", {}, {"saida": "vetor"})
	_reg("ctx.mira_ponto", "Fontes", "Ponto mirado", "Ponto mirado no mundo, limitado pelo alcance.", {}, {"saida": "posicao"},
		{"alcance_max": {"tipo": "numero", "padrao": 30.0, "min": 1.0, "max": 500.0}})
	_reg("ctx.socket", "Fontes", "Ponto do corpo", "Posição de um socket do corpo do conjurador.", {}, {"saida": "posicao"},
		{"socket": {"tipo": "enum", "padrao": "mao_d", "opcoes": ["mao_d", "mao_e", "peito", "cabeca", "pes", "frente"]}})
	_reg("ctx.parametro", "Fontes", "Parâmetro", "Lê um parâmetro (aplicação → verbo → grafo → poder).", {}, {"saida": "qualquer"},
		{"nome": {"tipo": "texto", "padrao": ""}, "padrao": {"tipo": "qualquer", "padrao": 0.0}})
	_reg("ctx.massa_na_mao", "Fontes", "Massa na mão", "A massa que o conjurador segura (ou nada).", {}, {"saida": "massa"})
	_reg("ctx.massas_proprias", "Fontes", "Minhas massas", "Massas deste poder no mundo, filtradas por estado.", {}, {"saida": "conjunto_massas"},
		{"estados": {"tipo": "texto", "padrao": "na_mao,projetil,ancorada"}})
	_reg("ctx.posicao", "Fontes", "Posição", "Posição de uma entidade (centro do corpo).", {"entidade": "entidade"}, {"saida": "posicao"})
	_reg("ctx.alvo_mirado", "Fontes", "Alvo mirado", "Entidade sob a mira (ou nada).", {}, {"saida": "entidade"},
		{"alcance_max": {"tipo": "numero", "padrao": 40.0}, "filtro": {"tipo": "enum", "padrao": "outros", "opcoes": ["outros", "inimigos", "aliados", "todos"]}}, false, 2.0)
	_reg("ctx.invocados", "Fontes", "Minhas invocações", "Entidades invocadas por este conjurador.", {}, {"saida": "conjunto"})
	_reg("ctx.agarrados", "Fontes", "O que estou segurando", "Entidades presas pela telecinese deste conjurador.", {}, {"saida": "conjunto"})
	# --- Consultas ----------------------------------------------------------
	_reg("consulta.propriedade", "Estado", "Ler propriedade", "Valor efetivo de uma propriedade.", {"entidade": "entidade"}, {"saida": "numero"},
		{"chave": {"tipo": "texto", "padrao": ""}})
	_reg("consulta.massa_quantidade", "Estado", "Energia da massa", "Quantidade de energia contida numa massa.", {"massa": "massa"}, {"saida": "numero"})
	_reg("consulta.forma", "Estado", "Atributo da forma", "Atributo numérico da forma atual da massa (ex.: dano_mult, perfura).", {"massa": "massa"}, {"saida": "numero"},
		{"atributo": {"tipo": "texto", "padrao": "dano_mult"}})
	_reg("consulta.existe", "Estado", "Existe?", "Verdadeiro se o valor não é vazio.", {"valor": "qualquer"}, {"saida": "booleano"})
	_reg("consulta.contar", "Estado", "Contar", "Quantos itens há num conjunto.", {"conjunto": "qualquer"}, {"saida": "numero"})
	_reg("consulta.tem_estado", "Estado", "Tem estado?", "Verdadeiro se a entidade está sob o estado.", {"entidade": "entidade"}, {"saida": "booleano"}, {"estado": {"tipo": "texto", "padrao": ""}})
	_reg("consulta.tempo_desde_dano", "Estado", "Tempo desde o último dano", "Segundos desde que a entidade sofreu dano.", {"entidade": "entidade"}, {"saida": "numero"})
	_reg("consulta.fracao", "Estado", "Fração da propriedade", "Valor dividido pelo máximo (0–1).", {"entidade": "entidade"}, {"saida": "numero"}, {"chave": {"tipo": "texto", "padrao": "integridade"}})
	# --- Matemática ---------------------------------------------------------
	_reg("mat.soma", "Matemática", "Soma", "a + b", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.subtracao", "Matemática", "Subtração", "a − b", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.produto", "Matemática", "Produto", "a × b", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.divisao", "Matemática", "Divisão", "a ÷ b (0 se b = 0)", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.limitar", "Matemática", "Limitar", "Prende o valor entre mínimo e máximo.", {"valor": "numero", "min": "numero", "max": "numero"}, {"saida": "numero"})
	_reg("mat.comparar", "Matemática", "Comparar", "Compara a e b.", {"a": "numero", "b": "numero"}, {"saida": "booleano"},
		{"op": {"tipo": "enum", "padrao": ">", "opcoes": [">", "<", ">=", "<=", "==", "!="]}})
	_reg("mat.e", "Matemática", "E", "a E b", {"a": "booleano", "b": "booleano"}, {"saida": "booleano"})
	_reg("mat.ou", "Matemática", "OU", "a OU b", {"a": "booleano", "b": "booleano"}, {"saida": "booleano"})
	_reg("mat.nao", "Matemática", "NÃO", "Inverte.", {"a": "booleano"}, {"saida": "booleano"})
	_reg("mat.direcao", "Matemática", "Direção", "Direção normalizada de A para B.", {"de": "posicao", "para": "posicao"}, {"saida": "vetor"})
	_reg("mat.distancia", "Matemática", "Distância", "Distância entre dois pontos.", {"a": "posicao", "b": "posicao"}, {"saida": "numero"})
	_reg("mat.potencia", "Matemática", "Potência", "a elevado a b (ex.: dano que cresce ao quadrado com a carga).", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.minimo", "Matemática", "Mínimo", "O menor entre a e b.", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.maximo", "Matemática", "Máximo", "O maior entre a e b.", {"a": "numero", "b": "numero"}, {"saida": "numero"})
	_reg("mat.absoluto", "Matemática", "Valor absoluto", "Tira o sinal: |a|.", {"a": "numero"}, {"saida": "numero"})
	_reg("mat.interpolar", "Matemática", "Interpolar", "Mistura de a até b conforme t (0 = a, 1 = b).", {"a": "numero", "b": "numero", "t": "numero"}, {"saida": "numero"})
	_reg("mat.aleatorio", "Matemática", "Aleatório", "Número entre mínimo e máximo, do gerador do mundo (repetível com a mesma semente).",
		{"min": "numero", "max": "numero"}, {"saida": "numero"})
	_reg("consulta.reserva", "Estado", "Reserva do poder", "Quanto há na reserva deste poder (do portador, do item ou a compartilhada do grupo).",
		{}, {"saida": "numero", "maximo": "numero"})
	_reg("consulta.regra", "Estado", "Regra do universo", "Lê um número das regras do universo atual (ex.: gravidade, escala de dano).",
		{}, {"saida": "numero"}, {"chave": {"tipo": "texto", "padrao": ""}, "padrao": {"tipo": "numero", "padrao": 0.0}})
	# --- Seleção ------------------------------------------------------------
	_reg("selecao.esfera", "Seleção", "Seleção em esfera", "Entidades dentro de uma esfera.", {"centro": "posicao", "raio": "numero"}, {"saida": "conjunto"},
		{"filtro": {"tipo": "enum", "padrao": "outros", "opcoes": ["outros", "inimigos", "aliados", "todos"]}}, false, 3.0)
	_reg("selecao.cone", "Seleção", "Seleção em cone", "Entidades dentro de um cone a partir de uma origem.", {"origem": "posicao", "direcao": "vetor", "alcance": "numero"}, {"saida": "conjunto"},
		{"angulo": {"tipo": "numero", "padrao": 35.0}, "filtro": {"tipo": "enum", "padrao": "outros", "opcoes": ["outros", "inimigos", "aliados", "todos"]}}, false, 3.0)
	_reg("selecao.filtrar", "Seleção", "Filtrar conjunto", "Mantém do conjunto só quem passa no teste: propriedade comparada a um valor e/ou etiqueta.",
		{"conjunto": "conjunto", "valor": "numero"}, {"saida": "conjunto"},
		{"chave": {"tipo": "texto", "padrao": ""}, "op": {"tipo": "enum", "padrao": "<", "opcoes": [">", "<", ">=", "<="]},
		 "fracao": {"tipo": "booleano", "padrao": false}, "etiqueta": {"tipo": "texto", "padrao": ""}}, false, 1.5)
	_reg("selecao.massas_esfera", "Seleção", "Manifestações em esfera", "Massas de energia (orbes, projéteis, muralhas, campos de massa) dentro de uma esfera.",
		{"centro": "posicao", "raio": "numero"}, {"saida": "conjunto_massas"},
		{"filtro": {"tipo": "enum", "padrao": "inimigos", "opcoes": ["outros", "inimigos", "todas"]}}, false, 2.0)
	_reg("selecao.mais_proximo", "Seleção", "Mais próximo", "A entidade do conjunto mais perto do ponto.", {"conjunto": "conjunto", "ponto": "posicao"}, {"saida": "entidade"})
	# --- Fluxo --------------------------------------------------------------
	_reg("fluxo.se", "Fluxo", "Se", "Segue por 'verdadeiro' ou 'falso'.", {"condicao": "booleano"}, {}, {}, true, 0.5)
	# --- Operações ----------------------------------------------------------
	_reg("op.criar_massa", "Operações", "Criar massa", "Cria uma massa de energia tirando a quantidade de uma reserva (propriedade).",
		{"posicao": "posicao", "quantidade": "numero"}, {"massa": "massa", "criado": "numero"},
		{"forma": {"tipo": "texto", "padrao": "esfera"}, "fonte_chave": {"tipo": "texto", "padrao": ""},
		 "segurar": {"tipo": "booleano", "padrao": true}, "minimo": {"tipo": "numero", "padrao": 1.0}}, true, 4.0)
	_reg("op.transferir", "Operações", "Transferir", "Move energia entre propriedade e massa (transação: nada se perde no caminho).",
		{"entidade_de": "entidade", "massa_de": "massa", "entidade_para": "entidade", "massa_para": "massa", "quantidade": "numero"}, {"movido": "numero"},
		{"de": {"tipo": "enum", "padrao": "propriedade", "opcoes": ["propriedade", "massa"]}, "chave_de": {"tipo": "texto", "padrao": ""},
		 "para": {"tipo": "enum", "padrao": "massa", "opcoes": ["propriedade", "massa", "vazio"]}, "chave_para": {"tipo": "texto", "padrao": ""}}, true, 2.0)
	_reg("op.moldar", "Operações", "Moldar", "Muda a forma de uma massa. Sem forma definida, alterna entre as formas permitidas.",
		{"massa": "massa"}, {}, {"forma": {"tipo": "texto", "padrao": ""}}, true, 1.0)
	_reg("op.lancar", "Operações", "Lançar", "Solta a massa como projétil numa direção.", {"massa": "massa", "direcao": "vetor", "velocidade": "numero"}, {}, {}, true, 2.0)
	_reg("op.feixe", "Operações", "Feixe contínuo", "Sustenta um feixe que gasta energia por segundo enquanto o nó for chamado (use no 'segurar'). Frente a frente com o feixe de um inimigo, abre um confronto: o ponto de encontro anda para o lado mais fraco.",
		{"direcao": "vetor", "fluxo": "numero", "alcance": "numero", "largura": "numero", "duracao": "numero"},
		{"ponto": "posicao", "atingido": "entidade", "em_confronto": "booleano"},
		{"socket": {"tipo": "enum", "padrao": "mao_d", "opcoes": ["mao_d", "mao_e", "peito", "cabeca", "pes", "frente"]},
		 "tipo_dano": {"tipo": "texto", "padrao": ""}, "dano": {"tipo": "numero", "padrao": 1.0}, "empurrao": {"tipo": "numero", "padrao": 0.0}}, true, 3.0)
	_reg("op.parar_feixe", "Operações", "Parar feixe", "Corta na hora os feixes deste poder — ou, com 'alvos' ligado, os feixes dessas entidades (anulação).", {"alvos": "conjunto"}, {"parados": "numero"}, {}, true, 0.5)
	_reg("op.comportamento_projetil", "Operações", "Comportamento do projétil", "Ricochete, queda pela gravidade, perseguição de um alvo e retorno ao dono — em projéteis já lançados.",
		{"massas": "conjunto_massas", "alvo": "entidade"}, {"afetadas": "numero"},
		{"ricochetes": {"tipo": "numero", "padrao": 0.0}, "perda": {"tipo": "numero", "padrao": 0.15}, "gravidade": {"tipo": "numero", "padrao": 0.0},
		 "retornar_apos": {"tipo": "numero", "padrao": 0.0}, "restituicao": {"tipo": "numero", "padrao": 0.8},
		 "perseguir": {"tipo": "booleano", "padrao": false}, "taxa": {"tipo": "numero", "padrao": 4.0}}, true, 1.5)
	_reg("op.dividir", "Operações", "Dividir", "Divide cada massa em várias (a energia se conserva): em leque ou em anel; projéteis seguem voando, massas paradas formam um anel em volta.",
		{"massas": "conjunto_massas", "quantidade": "numero", "angulo": "numero", "raio": "numero"}, {"saida": "conjunto_massas"},
		{"modo": {"tipo": "enum", "padrao": "leque", "opcoes": ["leque", "anel"]}}, true, 3.0)
	_reg("op.orbitar", "Operações", "Orbitar", "Põe massas girando em volta de uma entidade (escudo de orbes, espadas flutuantes). Batem em quem encostar e bloqueiam projéteis; 'Guiar' lança de novo.",
		{"massas": "conjunto_massas", "centro": "entidade", "raio": "numero", "velocidade": "numero", "duracao": "numero"}, {"afetadas": "numero"},
		{"altura": {"tipo": "numero", "padrao": 1.1}}, true, 2.5)
	_reg("op.alterar_massa", "Operações", "Alterar manifestação", "Muda no caminho o elemento, a natureza, a forma ou a velocidade de massas (ex.: o projétil vira gelo).",
		{"massas": "conjunto_massas", "velocidade": "numero"}, {"afetadas": "numero"},
		{"elemento": {"tipo": "texto", "padrao": ""}, "natureza": {"tipo": "texto", "padrao": ""}, "forma": {"tipo": "texto", "padrao": ""}}, true, 1.5)
	_reg("op.ancorar", "Operações", "Ancorar (sustentar)", "Fixa a massa num ponto por um tempo.", {"massa": "massa", "posicao": "posicao", "duracao": "numero"}, {}, {}, true, 2.0)
	_reg("op.guiar", "Operações", "Guiar (redirecionar)", "Curva projéteis e lança massas ancoradas em direção a um ponto.",
		{"massas": "conjunto_massas", "ponto": "posicao", "forca": "numero", "velocidade": "numero"}, {"afetadas": "numero"}, {}, true, 3.0)
	_reg("op.dissipar", "Operações", "Dissipar", "Desfaz massas devolvendo parte da energia à reserva.", {"massas": "conjunto_massas", "restituicao": "numero"}, {"devolvido": "numero"}, {}, true, 2.0)
	_reg("op.detonar", "Operações", "Detonar", "Explode massas: dano e empurrão em área proporcionais à energia.",
		{"massas": "conjunto_massas", "potencia": "numero", "empurrao": "numero"}, {"atingidos": "numero"},
		{"raio_base": {"tipo": "numero", "padrao": 1.5}, "raio_por_unidade": {"tipo": "numero", "padrao": 0.04}, "incluir_conjurador": {"tipo": "booleano", "padrao": false}}, true, 6.0)
	_reg("op.dano", "Operações", "Causar dano", "Aplica dano pelo resolvedor central de combate.", {"alvos": "conjunto", "quantidade": "numero"}, {"total": "numero"},
		{"tipo_dano": {"tipo": "texto", "padrao": "energia"}}, true, 3.0)
	_reg("op.empurrar", "Operações", "Empurrar", "Impulso para longe de um ponto (negativo = atrair).", {"alvos": "conjunto", "origem": "posicao", "forca": "numero"}, {}, {}, true, 2.0)
	_reg("op.modificador", "Operações", "Modificador", "Adiciona um modificador a uma propriedade (pode ser vinculado a outra propriedade).",
		{"entidade": "entidade", "valor": "numero", "duracao": "numero"}, {},
		{"chave": {"tipo": "texto", "padrao": ""}, "operacao": {"tipo": "enum", "padrao": "somar", "opcoes": PropertySet.OPS},
		 "vinculo_chave": {"tipo": "texto", "padrao": ""}, "vinculo_escala": {"tipo": "numero", "padrao": 1.0},
		 "fonte": {"tipo": "texto", "padrao": ""}, "empilhamento": {"tipo": "enum", "padrao": "substituir", "opcoes": PropertySet.STACKING}}, true, 1.5)
	_reg("op.alterar_propriedade", "Operações", "Alterar propriedade", "Soma um valor à base de uma propriedade (respeita limites).",
		{"entidade": "entidade", "delta": "numero"}, {"aplicado": "numero"}, {"chave": {"tipo": "texto", "padrao": ""}}, true, 1.0)
	_reg("op.defesa", "Operações", "Defesa temporária", "Dá aos alvos uma defesa por domínio por um tempo: imune, resistir, vulnerável, absorver, converter, inverter ou refletir um tipo de dano, natureza, elemento ou etiqueta.",
		{"alvos": "conjunto", "duracao": "numero", "fator": "numero"}, {"aplicados": "numero"},
		{"dominio": {"tipo": "enum", "padrao": "tipo_dano", "opcoes": ["tipo_dano", "natureza", "elemento", "etiqueta", "todos"]},
		 "valor": {"tipo": "texto", "padrao": "fogo"}, "efeito": {"tipo": "enum", "padrao": "resistir", "opcoes": DefenseRules.EFEITOS},
		 "recurso": {"tipo": "texto", "padrao": "energia"}, "para": {"tipo": "texto", "padrao": ""},
		 "absoluto": {"tipo": "booleano", "padrao": false}, "chance": {"tipo": "numero", "padrao": 1.0}, "nome": {"tipo": "texto", "padrao": ""}}, true, 2.5)
	_reg("op.aplicar_estado", "Operações", "Aplicar estado", "Aplica um estado definido no universo (queimando, congelado, lento…).",
		{"alvos": "conjunto", "duracao": "numero", "intensidade": "numero"}, {"aplicados": "numero"},
		{"estado": {"tipo": "texto", "padrao": ""}, "pilhas": {"tipo": "numero", "padrao": 1.0}}, true, 2.0)
	_reg("op.remover_estado", "Operações", "Remover estado", "Remove um estado dos alvos.", {"alvos": "conjunto"}, {}, {"estado": {"tipo": "texto", "padrao": ""}}, true, 1.0)
	_reg("op.curar", "Operações", "Curar", "Recupera integridade pelo resolvedor central.", {"alvos": "conjunto", "quantidade": "numero"}, {"total": "numero"}, {}, true, 2.0)
	_reg("op.consertar", "Operações", "Consertar itens", "Devolve ao normal os itens estragados (amassados, tortos, rachados…) que os alvos carregam ou vestem, e os itens soltos entre os alvos.",
		{"alvos": "conjunto"}, {"consertados": "numero"}, {}, true, 3.0)
	_reg("op.reagir_material", "Operações", "Agir no material", "Faz o material dos itens dos alvos reagir: entorta o aço, queima a madeira, estilhaça o vidro. Só afeta os materiais escolhidos.",
		{"alvos": "conjunto", "intensidade": "numero"}, {"afetados": "numero"},
		{"gatilho": {"tipo": "texto", "padrao": "vibracao"}, "materiais": {"tipo": "texto", "padrao": "familia:metal"}}, true, 3.0)
	_reg("op.drenar", "Operações", "Drenar", "Causa dano e devolve parte ao conjurador como cura.", {"alvos": "conjunto", "quantidade": "numero"}, {"total": "numero"},
		{"fracao": {"tipo": "numero", "padrao": 0.6}}, true, 3.0)
	_reg("op.criar_campo", "Operações", "Criar campo", "Campo persistente: atrair, repelir, direcional (gravidade) ou tempo (lento/rápido).",
		{"posicao": "posicao", "raio": "numero", "forca": "numero", "duracao": "numero"}, {"campo": "numero"},
		{"modo": {"tipo": "enum", "padrao": "atrair", "opcoes": ["atrair", "repelir", "direcional", "tempo", "estado"]}, "estado": {"tipo": "texto", "padrao": ""}, "filtro": {"tipo": "enum", "padrao": "outros", "opcoes": ["outros", "inimigos", "aliados", "todos", "proprio"]},
		 "afeta_massas": {"tipo": "booleano", "padrao": true}, "seguir": {"tipo": "enum", "padrao": "", "opcoes": ["", "conjurador"]},
		 "escala_tempo": {"tipo": "numero", "padrao": 0.35}, "direcao": {"tipo": "enum", "padrao": "baixo", "opcoes": ["baixo", "cima", "frente"]}}, true, 4.0)
	_reg("op.desfazer_campos", "Operações", "Desfazer campos", "Desfaz todos os campos deste conjurador.", {}, {"desfeitos": "numero"}, {}, true, 1.0)
	_reg("op.investida", "Operações", "Investida", "Desloca o corpo em alta velocidade com varredura contínua: acerta tudo no caminho.",
		{"direcao": "vetor", "velocidade": "numero", "distancia": "numero", "dano": "numero"}, {}, {"empurrao": {"tipo": "numero", "padrao": 12.0}}, true, 3.0)
	_reg("op.teleportar", "Operações", "Teleportar", "Leva o conjurador ao ponto (para antes de obstáculos).", {"posicao": "posicao"}, {"ok": "booleano"}, {}, true, 2.0)
	_reg("op.agarrar", "Operações", "Agarrar (telecinese)", "Prende a entidade mais próxima do conjunto num ponto à frente.", {"alvos": "conjunto", "distancia": "numero"}, {"agarrado": "entidade"},
		{"massa_max": {"tipo": "numero", "padrao": 8.0}}, true, 2.0)
	_reg("op.arremessar", "Operações", "Arremessar", "Solta o que está preso na direção dada; o corpo arremessado causa dano ao colidir.",
		{"direcao": "vetor", "velocidade": "numero"}, {"arremessados": "numero"}, {"dano_por_impacto": {"tipo": "numero", "padrao": 0.8}, "ao_ponto_mirado": {"tipo": "booleano", "padrao": true}}, true, 2.0)
	_reg("op.invocar", "Operações", "Invocar", "Traz entidades vinculadas ao conjurador (somem se ele cair ou o tempo acabar). Entidade '@conjurador' = cópias de quem usa (sem o poder que copia).",
		{"posicao": "posicao", "duracao": "numero", "quantidade": "numero"}, {"invocados": "conjunto"},
		{"entidade": {"tipo": "texto", "padrao": ""}, "max_ativas": {"tipo": "numero", "padrao": 3.0},
		 "fracao_integridade": {"tipo": "numero", "padrao": 1.0}}, true, 6.0)
	_reg("op.converter_lado", "Operações", "Converter lado", "Controle da vontade: os alvos lutam do lado de quem usa por um tempo e depois voltam. Defesas do domínio (natureza) protegem. 'resistencia_apos' (× a duração) dá ao alvo um tempo de resistência depois — opcional.",
		{"alvos": "conjunto", "duracao": "numero"}, {"convertidos": "numero"},
		{"natureza": {"tipo": "texto", "padrao": "mental"}, "resistencia_apos": {"tipo": "numero", "padrao": 0.0}}, true, 5.0)
	_reg("op.dispensar", "Operações", "Dispensar invocação", "Desfaz invocações (opcionalmente explodindo).", {"alvos": "conjunto"}, {"dispensados": "numero"},
		{"explodir": {"tipo": "booleano", "padrao": false}, "potencia": {"tipo": "numero", "padrao": 60.0}}, true, 3.0)
	_reg("op.transformar", "Operações", "Transformar", "Assume uma forma de 'formas_corpo' do poder, preservando identidade e proporções de recursos.",
		{"duracao": "numero"}, {"ok": "booleano"}, {"forma": {"tipo": "texto", "padrao": ""}}, true, 5.0)
	_reg("op.reverter_forma", "Operações", "Reverter forma", "Volta à forma original.", {}, {"ok": "booleano"}, {}, true, 3.0)
	_reg("op.copiar_poder", "Operações", "Copiar poder", "Copia temporariamente o poder ativo de um alvo (sem recursão; respeita 'copiavel').",
		{"alvo": "entidade", "duracao": "numero"}, {"ok": "booleano"}, {}, true, 6.0)
	_reg("op.trocar_poder", "Operações", "Trocar poder ativo", "Alterna entre os poderes do conjurador.", {}, {}, {"modo": {"tipo": "enum", "padrao": "proximo", "opcoes": ["proximo", "original"]}}, true, 1.0)
	_reg("op.abrir_portal", "Operações", "Abrir portal", "Abre uma extremidade; a segunda forma o par. Transforma posição e velocidade de quem atravessa.",
		{"posicao": "posicao", "duracao": "numero"}, {"par": "booleano"}, {"raio": {"tipo": "numero", "padrao": 1.3}}, true, 4.0)
	_reg("op.fechar_portais", "Operações", "Fechar portais", "Fecha os portais deste conjurador.", {}, {"fechados": "numero"}, {}, true, 1.0)
	_reg("op.voltar_no_tempo", "Operações", "Voltar no tempo (a si mesmo)", "Restaura posição e recursos do conjurador de alguns segundos atrás (escopo restrito, histórico limitado).",
		{"segundos": "numero"}, {"ok": "booleano"}, {}, true, 5.0)
	# --- Estado local -------------------------------------------------------
	_reg("estado.definir", "Estado", "Guardar valor", "Guarda um número na memória local do poder.", {"valor": "numero"}, {}, {"nome": {"tipo": "texto", "padrao": ""}}, true, 0.5)
	_reg("estado.ler", "Estado", "Ler valor", "Lê um número da memória local do poder.", {}, {"saida": "numero"}, {"nome": {"tipo": "texto", "padrao": ""}, "padrao": {"tipo": "numero", "padrao": 0.0}})
	# --- Apresentação (sem efeito na lógica) --------------------------------
	_reg("apresentacao.efeito", "Apresentação", "Efeito visual", "Dispara um efeito visual/sonoro. Não afeta a simulação.",
		{"posicao": "posicao", "escala": "numero"}, {}, {"efeito": {"tipo": "texto", "padrao": "faisca"}}, true, 0.5)
