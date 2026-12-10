class_name PowerCompiler
extends RefCounted
## Compila um grafo (JSON) para uma representação intermediária validada.
## A interface nunca é interpretada a cada frame: a VM só vê a IR.
##
## Formato do grafo (um nó):
##   {"id": "n1", "tipo": "op.lancar",
##    "entradas": {"massa": "outro_no.saida", "velocidade": {"param": "velocidade"}},
##    "params":   {"forma": "lanca"} | {"forma": {"param": "forma"}},
##    "proximo": "n2"}                       # nós de fluxo
##   fluxo.se usa "verdadeiro" / "falso" no lugar de "proximo".
## Valores de entrada: "no.porta" (ligação), número/booleano, {"valor": x}, {"param": nome, "padrao": x}.
##
## IR: {"entradas": {evento: [instr]}, "n_regs": int, "erros": [], "avisos": [], "custo": {evento: float}}
##   instr = {"op", "no", "a": {porta: fonte}, "p": {param: fonte}, "o": {porta: reg}, "j": alvo}
##   fonte = [0, constante] | [1, registrador] | [2, nome_param, padrao]

const MAX_NODES := 256
## Entradas de conjunto que podem ficar sem ligação de propósito.
const OPTIONAL_PORTS := {"op.parar_feixe": ["alvos"]}

var _nodes: Dictionary
var _regs: Dictionary
var _errors: Array
var _warnings: Array
var _allowed: Array
var _cost: float


## errors/avisos são [{no, msg}] para mostrar direto no nó.
func compile(graph: Dictionary, allowed_ops: Array = []) -> Dictionary:
	_nodes = {}
	_regs = {}
	_errors = []
	_warnings = []
	_allowed = allowed_ops
	var program := {"entradas": {}, "n_regs": 0, "erros": _errors, "avisos": _warnings, "custo": {}}
	var list: Array = graph.get("nos", [])
	if list.size() > MAX_NODES:
		_err("", "grafo com nós demais (%d > %d)" % [list.size(), MAX_NODES])
		return program
	for n in list:
		if typeof(n) != TYPE_DICTIONARY or str(n.get("id", "")).is_empty():
			_err("", "nó sem id")
			continue
		if _nodes.has(n.id):
			_err(n.id, "id de nó repetido")
			continue
		_nodes[n.id] = n
	for id in _nodes:
		_validate_node(_nodes[id])
	if not _errors.is_empty():
		return program
	var seen_events := {}
	for id in _nodes:
		var n: Dictionary = _nodes[id]
		var t := NodeCatalog.get_node_type(n.tipo)
		if t.evento.is_empty():
			continue
		if seen_events.has(t.evento):
			_err(id, "evento '%s' aparece mais de uma vez" % t.evento)
			continue
		seen_events[t.evento] = true
		var code: Array = []
		_cost = 0.0
		_emit_flow(id, code, {}, {}, [])
		program.entradas[t.evento] = code
		program.custo[t.evento] = _cost
	if seen_events.is_empty():
		_warn("", "grafo sem nenhum evento: o verbo não faz nada")
	program.n_regs = _regs.size()
	if not _errors.is_empty():
		program.entradas = {}
	return program


func _validate_node(n: Dictionary) -> void:
	var t := NodeCatalog.get_node_type(str(n.get("tipo", "")))
	if t.is_empty():
		_err(n.id, "tipo de nó desconhecido: '%s'" % n.get("tipo", ""))
		return
	if t.familia == "Operações" and not _allowed.is_empty() and not n.tipo in _allowed:
		_err(n.id, "operação '%s' não é permitida para este poder" % t.rotulo)
	var entradas: Dictionary = n.get("entradas", {})
	for port in entradas:
		if not t.entradas.has(port):
			_err(n.id, "entrada desconhecida '%s' em %s" % [port, t.rotulo])
			continue
		var v: Variant = entradas[port]
		if typeof(v) == TYPE_STRING and v.contains("."):
			var parts := _split_link(v)
			if not _nodes.has(parts[0]):
				_err(n.id, "ligação para nó inexistente '%s'" % parts[0])
				continue
			var src_t := NodeCatalog.get_node_type(_nodes[parts[0]].tipo)
			if src_t.is_empty():
				continue
			if not src_t.saidas.has(parts[1]):
				_err(n.id, "'%s' não tem saída '%s'" % [parts[0], parts[1]])
				continue
			if not NodeCatalog.can_connect(src_t.saidas[parts[1]], t.entradas[port]):
				_err(n.id, "tipo incompatível em '%s': %s → %s" % [port, src_t.saidas[parts[1]], t.entradas[port]])
	for p in n.get("params", {}):
		if not t.params.has(p):
			_warn(n.id, "parâmetro ignorado '%s'" % p)
	if t.fluxo:
		for key in ["proximo", "verdadeiro", "falso"]:
			var nx := str(n.get(key, ""))
			if not nx.is_empty():
				if not _nodes.has(nx):
					_err(n.id, "fluxo aponta para nó inexistente '%s'" % nx)
				elif not NodeCatalog.get_node_type(_nodes[nx].tipo).get("fluxo", false):
					_err(n.id, "fluxo aponta para nó de dados '%s'" % nx)
				elif not NodeCatalog.get_node_type(_nodes[nx].tipo).evento.is_empty():
					_err(n.id, "fluxo não pode entrar num evento ('%s')" % nx)


func _emit_flow(start: String, code: Array, emitted: Dictionary, defined: Dictionary, path: Array) -> void:
	var id := start
	var visiting := path.duplicate()
	while not id.is_empty():
		if id in visiting:
			_err(id, "ciclo de fluxo sem nó de repetição")
			return
		visiting.append(id)
		var n: Dictionary = _nodes[id]
		var t := NodeCatalog.get_node_type(n.tipo)
		_cost += float(t.custo)
		if n.tipo == "fluxo.se":
			var cond := _arg(n, t, "condicao", code, emitted, defined)
			var idx := code.size()
			code.append({"op": "fluxo.se", "no": id, "a": {"condicao": cond}, "j": -1})
			var v_next := str(n.get("verdadeiro", ""))
			var f_next := str(n.get("falso", ""))
			_emit_flow(v_next, code, emitted.duplicate(), defined.duplicate(), visiting)
			if f_next.is_empty():
				code[idx].j = code.size()
			else:
				var jmp := code.size()
				code.append({"op": "_pular", "no": id, "j": -1})
				code[idx].j = code.size()
				_emit_flow(f_next, code, emitted.duplicate(), defined.duplicate(), visiting)
				code[jmp].j = code.size()
			return
		var ins := {"op": n.tipo, "no": id, "a": {}, "p": _params(n, t), "o": {}}
		for port in t.entradas:
			ins.a[port] = _arg(n, t, port, code, emitted, defined)
		for port in t.saidas:
			ins.o[port] = _reg(id, port)
		code.append(ins)
		defined[id] = true
		id = str(n.get("proximo", ""))


func _emit_pure(id: String, code: Array, emitted: Dictionary, defined: Dictionary, stack: Array) -> void:
	if emitted.has(id):
		return
	if id in stack:
		_err(id, "ciclo de dados")
		return
	stack.append(id)
	var n: Dictionary = _nodes[id]
	var t := NodeCatalog.get_node_type(n.tipo)
	_cost += float(t.custo)
	var ins := {"op": n.tipo, "no": id, "a": {}, "p": _params(n, t), "o": {}}
	for port in t.entradas:
		ins.a[port] = _arg(n, t, port, code, emitted, defined, stack)
	for port in t.saidas:
		ins.o[port] = _reg(id, port)
	code.append(ins)
	emitted[id] = true
	stack.pop_back()


func _arg(n: Dictionary, _t: Dictionary, port: String, code: Array, emitted: Dictionary, defined: Dictionary, stack: Array = []) -> Array:
	var entradas: Dictionary = n.get("entradas", {})
	if not entradas.has(port):
		# Referências sem valor padrão sensato: o nó vai executar sem efeito. Avisa no próprio nó.
		var pt := str(_t.get("entradas", {}).get(port, ""))
		# op.transferir usa massa_de/massa_para só em alguns modos; "alvos" do Parar feixe é
		# opcional (sem ele, para os próprios feixes): não avisa.
		var optional: Array = OPTIONAL_PORTS.get(str(n.get("tipo", "")), [])
		if pt in ["massa", "conjunto_massas", "conjunto"] and str(n.get("tipo", "")) != "op.transferir" and not port in optional:
			_warn(n.id, "entrada '%s' sem ligação: o nó não terá em quem agir" % port)
		return [0, null]
	var v: Variant = entradas[port]
	match typeof(v):
		TYPE_DICTIONARY:
			if v.has("param"):
				return [2, str(v.param), v.get("padrao", null)]
			return [0, v.get("valor", null)]
		TYPE_STRING:
			if not v.contains("."):
				return [0, v]
			var parts := _split_link(v)
			var src: Dictionary = _nodes[parts[0]]
			var st := NodeCatalog.get_node_type(src.tipo)
			if st.fluxo:
				if not defined.has(parts[0]):
					_err(n.id, "usa '%s' antes de ele executar neste caminho" % parts[0])
				return [1, _reg(parts[0], parts[1])]
			_emit_pure(parts[0], code, emitted, defined, stack)
			return [1, _reg(parts[0], parts[1])]
	return [0, v]


func _params(n: Dictionary, t: Dictionary) -> Dictionary:
	var out := {}
	var given: Dictionary = n.get("params", {})
	for p in t.params:
		var spec: Dictionary = t.params[p]
		if given.has(p):
			var v: Variant = given[p]
			if typeof(v) == TYPE_DICTIONARY and v.has("param"):
				out[p] = [2, str(v.param), v.get("padrao", spec.get("padrao"))]
			else:
				out[p] = [0, v]
		else:
			out[p] = [0, spec.get("padrao")]
	return out


func _reg(id: String, port: String) -> int:
	var k := "%s.%s" % [id, port]
	if not _regs.has(k):
		_regs[k] = _regs.size()
	return _regs[k]


static func _split_link(s: String) -> PackedStringArray:
	var i := s.rfind(".")
	return PackedStringArray([s.substr(0, i), s.substr(i + 1)])


func _err(no: String, msg: String) -> void:
	_errors.append({"no": no, "msg": msg})


func _warn(no: String, msg: String) -> void:
	_warnings.append({"no": no, "msg": msg})
