class_name GraphModel
extends RefCounted
## Modelo do editor de grafo avançado: edita o MESMO JSON que a Forja de Poderes e o
## compilador usam ({"nos": [...], "parametros": {...}}). Sem interface aqui: tudo testável.
## Posições ficam em "editor": {"pos": [x, y]} de cada nó (o compilador ignora).
## Desfazer/refazer por cópias do grafo (pequeno: no máximo 256 nós).

const HISTORY_MAX := 80
const FLOW := "fluxo"

var def: Dictionary = {}
var _undo: Array[String] = []
var _redo: Array[String] = []
var last_compile: Dictionary = {}


static func from_def(d: Dictionary) -> GraphModel:
	var m := GraphModel.new()
	m.def = d.duplicate(true)
	if not m.def.has("nos"):
		m.def.nos = []
	if not m.def.has("parametros"):
		m.def.parametros = {}
	m.auto_layout(false)
	return m


static func blank(nome: String) -> GraphModel:
	var d := DefTypes.new_def("grafo", nome)
	d.parametros = {}
	d.ia = {}
	d.nos = [{"id": "ini", "tipo": "evento.pressionar", "editor": {"pos": [40, 120]}}]
	return from_def(d)


func to_def() -> Dictionary:
	return def.duplicate(true)


# ------------------------------------------------------------------ consulta

func nodes() -> Array:
	return def.nos


func node(id: String) -> Dictionary:
	for n in def.nos:
		if str(n.get("id", "")) == id:
			return n
	return {}


func has_node(id: String) -> bool:
	return not node(id).is_empty()


## Portas de um nó, na ordem em que aparecem na tela.
## in: [{nome, tipo}] (fluxo primeiro, se houver) • out: [{nome, tipo}] (saídas de fluxo primeiro).
func ports(id: String) -> Dictionary:
	var n := node(id)
	var t := NodeCatalog.get_node_type(str(n.get("tipo", "")))
	var ins: Array = []
	var outs: Array = []
	if t.is_empty():
		return {"in": ins, "out": outs}
	var is_event := not str(t.get("evento", "")).is_empty()
	if bool(t.get("fluxo", false)) and not is_event:
		ins.append({"nome": "fluxo", "tipo": FLOW})
	if bool(t.get("fluxo", false)):
		if str(n.tipo) == "fluxo.se":
			outs.append({"nome": "verdadeiro", "tipo": FLOW})
			outs.append({"nome": "falso", "tipo": FLOW})
		else:
			outs.append({"nome": "proximo", "tipo": FLOW})
	for k in t.get("entradas", {}):
		ins.append({"nome": str(k), "tipo": str(t.entradas[k])})
	for k in t.get("saidas", {}):
		outs.append({"nome": str(k), "tipo": str(t.saidas[k])})
	return {"in": ins, "out": outs}


func port_index(id: String, side: String, name: String) -> int:
	var list: Array = ports(id)[side]
	for i in list.size():
		if str(list[i].nome) == name:
			return i
	return -1


## Todas as ligações: dados ("no.porta" nas entradas) e fluxo (proximo/verdadeiro/falso).
func edges() -> Array:
	var out := []
	for n in def.nos:
		var id := str(n.id)
		for k in n.get("entradas", {}):
			var v: Variant = n.entradas[k]
			if typeof(v) == TYPE_STRING and str(v).contains("."):
				var parts := str(v).split(".", true, 1)
				out.append({"de": parts[0], "porta_de": parts[1], "para": id, "porta_para": str(k), "tipo": "dados"})
		for fk in ["proximo", "verdadeiro", "falso"]:
			if n.has(fk) and not str(n[fk]).is_empty():
				out.append({"de": id, "porta_de": fk, "para": str(n[fk]), "porta_para": FLOW, "tipo": "fluxo"})
	return out


# ------------------------------------------------------------------ edição

func _push() -> void:
	_undo.append(JSON.stringify(def))
	if _undo.size() > HISTORY_MAX:
		_undo.pop_front()
	_redo.clear()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(JSON.stringify(def))
	def = JSON.parse_string(_undo.pop_back())
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(JSON.stringify(def))
	def = JSON.parse_string(_redo.pop_back())
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func new_id(tipo: String) -> String:
	var base := tipo.get_slice(".", 1) if tipo.contains(".") else tipo
	var i := 1
	while has_node("%s%d" % [base, i]):
		i += 1
	return "%s%d" % [base, i]


func add_node(tipo: String, pos: Vector2) -> String:
	if not NodeCatalog.has_type(tipo):
		return ""
	_push()
	var id := new_id(tipo)
	def.nos.append({"id": id, "tipo": tipo, "editor": {"pos": [snappedf(pos.x, 1.0), snappedf(pos.y, 1.0)]}})
	return id


## Remove o nó e tudo que apontava para ele (sem deixar ligações órfãs).
func remove_node(id: String) -> bool:
	if not has_node(id):
		return false
	_push()
	var kept := []
	for n in def.nos:
		if str(n.id) == id:
			continue
		for k in n.get("entradas", {}).keys():
			var v: Variant = n.entradas[k]
			if typeof(v) == TYPE_STRING and str(v).begins_with(id + "."):
				n.entradas.erase(k)
		for fk in ["proximo", "verdadeiro", "falso"]:
			if str(n.get(fk, "")) == id:
				n.erase(fk)
		kept.append(n)
	def.nos = kept
	return true


func duplicate_node(id: String, offset: Vector2 = Vector2(40, 40)) -> String:
	var n := node(id)
	if n.is_empty():
		return ""
	_push()
	var c: Dictionary = n.duplicate(true)
	c.id = new_id(str(n.tipo))
	for fk in ["proximo", "verdadeiro", "falso"]:
		c.erase(fk)
	var p := pos_of(id) + offset
	c.editor = {"pos": [p.x, p.y]}
	def.nos.append(c)
	return c.id


## Liga dados ou fluxo conforme o tipo das portas. Devolve "" ou o motivo da recusa.
func link(from_id: String, from_port: String, to_id: String, to_port: String) -> String:
	var fp := _find_port(from_id, "out", from_port)
	var tp := _find_port(to_id, "in", to_port)
	if fp.is_empty():
		return "o nó '%s' não tem a porta de saída '%s'" % [from_id, from_port]
	if tp.is_empty():
		return "o nó '%s' não tem a porta de entrada '%s'" % [to_id, to_port]
	if from_id == to_id:
		return "um nó não pode ligar em si mesmo"
	if (str(fp.tipo) == FLOW) != (str(tp.tipo) == FLOW):
		return "fluxo só liga em fluxo"
	if str(fp.tipo) == FLOW:
		_push()
		node(from_id)[from_port] = to_id
		return ""
	if not NodeCatalog.can_connect(str(fp.tipo), str(tp.tipo)):
		return "tipos incompatíveis: %s → %s" % [fp.tipo, tp.tipo]
	_push()
	var n := node(to_id)
	if not n.has("entradas"):
		n.entradas = {}
	n.entradas[to_port] = "%s.%s" % [from_id, from_port]
	return ""


func unlink(from_id: String, from_port: String, to_id: String, to_port: String) -> bool:
	var n_from := node(from_id)
	var n_to := node(to_id)
	if n_from.is_empty() or n_to.is_empty():
		return false
	if from_port in ["proximo", "verdadeiro", "falso"]:
		if str(n_from.get(from_port, "")) != to_id:
			return false
		_push()
		n_from.erase(from_port)
		return true
	if str(n_to.get("entradas", {}).get(to_port, "")) != "%s.%s" % [from_id, from_port]:
		return false
	_push()
	n_to.entradas.erase(to_port)
	return true


func _find_port(id: String, side: String, name: String) -> Dictionary:
	if not has_node(id):
		return {}
	for p in ports(id)[side]:
		if str(p.nome) == name:
			return p
	return {}


## Parâmetro do nó. Texto "@nome" vira referência a um parâmetro do grafo; vazio remove.
func set_param(id: String, name: String, value: Variant) -> void:
	var n := node(id)
	if n.is_empty():
		return
	_push()
	if not n.has("params"):
		n.params = {}
	if typeof(value) == TYPE_STRING and str(value).is_empty():
		n.params.erase(name)
	else:
		n.params[name] = _ref_or_value(value)


## Valor fixo numa entrada sem ligação (número, booleano, "@parametro" ou vazio para limpar).
func set_literal(id: String, port: String, value: Variant) -> void:
	var n := node(id)
	if n.is_empty():
		return
	_push()
	if not n.has("entradas"):
		n.entradas = {}
	if typeof(value) == TYPE_STRING and str(value).is_empty():
		n.entradas.erase(port)
		return
	var v: Variant = _ref_or_value(value)
	if typeof(v) == TYPE_STRING:
		v = {"valor": v}
	n.entradas[port] = v


func _ref_or_value(value: Variant) -> Variant:
	if typeof(value) == TYPE_STRING:
		var s := str(value).strip_edges()
		if s.begins_with("@"):
			return {"param": s.substr(1)}
		if s.is_valid_float():
			return float(s)
		if s in ["true", "verdadeiro", "sim"]:
			return true
		if s in ["false", "falso", "nao", "não"]:
			return false
		return s
	return value


## Texto para mostrar um valor de parâmetro/entrada no inspetor.
static func value_text(v: Variant) -> String:
	if typeof(v) == TYPE_DICTIONARY:
		if v.has("param"):
			return "@" + str(v.param)
		if v.has("valor"):
			return str(v.valor)
	if v == null:
		return ""
	return str(v)


func set_graph_param(name: String, spec: Dictionary) -> void:
	_push()
	def.parametros[name] = spec


func remove_graph_param(name: String) -> void:
	_push()
	def.parametros.erase(name)


func set_meta_field(key: String, value: Variant) -> void:
	_push()
	def[key] = value


# ------------------------------------------------------------------ posições

func pos_of(id: String) -> Vector2:
	var p: Array = node(id).get("editor", {}).get("pos", [0, 0])
	return Vector2(float(p[0]), float(p[1]))


func set_pos(id: String, p: Vector2) -> void:
	var n := node(id)
	if n.is_empty():
		return
	n.editor = {"pos": [snappedf(p.x, 1.0), snappedf(p.y, 1.0)]}


## Arranjo em camadas para grafos sem posições (os grafos base foram escritos à mão).
## Fluxo da esquerda para a direita; nós puros ficam uma coluna antes de quem os usa.
func auto_layout(force: bool) -> void:
	var missing := false
	for n in def.nos:
		if not n.has("editor"):
			missing = true
	if not missing and not force:
		return
	var col := {}
	for n in def.nos:
		col[str(n.id)] = 0
	# Relaxa colunas: destino de fluxo fica à direita da origem; fonte de dados à esquerda do consumidor.
	for _pass in 12:
		var changed := false
		for e in edges():
			if not col.has(e.de) or not col.has(e.para):
				continue
			if e.tipo == "fluxo" and int(col[e.para]) <= int(col[e.de]):
				col[e.para] = int(col[e.de]) + 1
				changed = true
		for e in edges():
			if e.tipo == "dados" and col.has(e.de) and col.has(e.para):
				var t := NodeCatalog.get_node_type(str(node(e.de).get("tipo", "")))
				if not bool(t.get("fluxo", false)) and int(col[e.de]) != int(col[e.para]) - 1 and int(col[e.para]) > 0:
					col[e.de] = maxi(0, int(col[e.para]) - 1)
					changed = true
		if not changed:
			break
	var rows := {}
	for n in def.nos:
		var c := int(col[str(n.id)])
		var r := int(rows.get(c, 0))
		rows[c] = r + 1
		if force or not n.has("editor"):
			n.editor = {"pos": [40 + c * 300, 40 + r * 190]}


# ------------------------------------------------------------------ validação

## Compila com o compilador real. Erros e avisos chegam por nó: {no_id: [mensagens]}.
func compile() -> Dictionary:
	last_compile = PowerCompiler.new().compile(def)
	return last_compile


func problems_by_node() -> Dictionary:
	if last_compile.is_empty():
		compile()
	var out := {}
	for e in last_compile.get("erros", []):
		var k := str(e.get("no", ""))
		if not out.has(k):
			out[k] = []
		(out[k] as Array).append("erro: " + str(e.msg))
	for a in last_compile.get("avisos", []):
		var k2 := str(a.get("no", ""))
		if not out.has(k2):
			out[k2] = []
		(out[k2] as Array).append("aviso: " + str(a.msg))
	return out


func is_valid() -> bool:
	if last_compile.is_empty():
		compile()
	return (last_compile.get("erros", []) as Array).is_empty()
