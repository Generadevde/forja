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

const EVENTS := ["pressionar", "segurar", "soltar", "acertar", "cancelar"]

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
	# --- Consultas ----------------------------------------------------------
	_reg("consulta.propriedade", "Estado", "Ler propriedade", "Valor efetivo de uma propriedade.", {"entidade": "entidade"}, {"saida": "numero"},
		{"chave": {"tipo": "texto", "padrao": ""}})
	_reg("consulta.massa_quantidade", "Estado", "Energia da massa", "Quantidade de energia contida numa massa.", {"massa": "massa"}, {"saida": "numero"})
	_reg("consulta.forma", "Estado", "Atributo da forma", "Atributo numérico da forma atual da massa (ex.: dano_mult, perfura).", {"massa": "massa"}, {"saida": "numero"},
		{"atributo": {"tipo": "texto", "padrao": "dano_mult"}})
	_reg("consulta.existe", "Estado", "Existe?", "Verdadeiro se o valor não é vazio.", {"valor": "qualquer"}, {"saida": "booleano"})
	_reg("consulta.contar", "Estado", "Contar", "Quantos itens há num conjunto.", {"conjunto": "qualquer"}, {"saida": "numero"})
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
	# --- Seleção ------------------------------------------------------------
	_reg("selecao.esfera", "Seleção", "Seleção em esfera", "Entidades dentro de uma esfera.", {"centro": "posicao", "raio": "numero"}, {"saida": "conjunto"},
		{"filtro": {"tipo": "enum", "padrao": "outros", "opcoes": ["outros", "inimigos", "aliados", "todos"]}}, false, 3.0)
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
	# --- Estado local -------------------------------------------------------
	_reg("estado.definir", "Estado", "Guardar valor", "Guarda um número na memória local do poder.", {"valor": "numero"}, {}, {"nome": {"tipo": "texto", "padrao": ""}}, true, 0.5)
	_reg("estado.ler", "Estado", "Ler valor", "Lê um número da memória local do poder.", {}, {"saida": "numero"}, {"nome": {"tipo": "texto", "padrao": ""}, "padrao": {"tipo": "numero", "padrao": 0.0}})
	# --- Apresentação (sem efeito na lógica) --------------------------------
	_reg("apresentacao.efeito", "Apresentação", "Efeito visual", "Dispara um efeito visual/sonoro. Não afeta a simulação.",
		{"posicao": "posicao", "escala": "numero"}, {}, {"efeito": {"tipo": "texto", "padrao": "faisca"}}, true, 0.5)
