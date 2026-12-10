class_name HelpIndex
extends RefCounted
## Ajuda gerada a partir dos DADOS (cap. 31): catálogo de nós, vocabulário dos acontecimentos,
## estados e propriedades do universo, regras e tópicos por tela (content/ajuda/ajuda.json).
## Conteúdo novo já nasce explicado; nada de páginas externas.

const DATA_PATH := "res://content/ajuda/ajuda.json"

static var _data: Dictionary = {}
static var _entries: Array[Dictionary] = []
static var _usage: Dictionary = {}      # tipo de nó -> [ids de grafos que o usam]


static func data() -> Dictionary:
	if _data.is_empty():
		var t := FileAccess.get_file_as_string(DATA_PATH)
		var v: Variant = JSON.parse_string(t)
		_data = v if typeof(v) == TYPE_DICTIONARY else {}
	return _data


static func reset() -> void:
	_entries.clear()
	_usage.clear()


## Índice completo. registry é opcional (exemplos de uso dos nós, estados e propriedades do universo).
static func entries(registry: ContentRegistry = null) -> Array[Dictionary]:
	if not _entries.is_empty():
		return _entries
	var d := data()
	if registry != null:
		for g in registry.list("grafo"):
			for n in g.get("nos", []):
				var t := str(n.get("tipo", ""))
				if not _usage.has(t):
					_usage[t] = []
				if not str(g.id) in _usage[t]:
					(_usage[t] as Array).append(str(g.id))
	for t in NodeCatalog.all_types():
		var nt := NodeCatalog.get_node_type(t)
		var ports := PackedStringArray()
		for k in nt.get("entradas", {}):
			ports.append("%s (%s)" % [k, nt.entradas[k]])
		var outs := PackedStringArray()
		for k in nt.get("saidas", {}):
			outs.append("%s (%s)" % [k, nt.saidas[k]])
		var params := PackedStringArray()
		for k in nt.get("params", {}):
			params.append("%s = %s" % [k, nt.params[k].get("padrao", "")])
		var extra := ""
		if not ports.is_empty():
			extra += "\nEntradas: " + ", ".join(ports)
		if not outs.is_empty():
			extra += "\nSaídas: " + ", ".join(outs)
		if not params.is_empty():
			extra += "\nParâmetros: " + ", ".join(params)
		_entries.append({"id": t, "tipo": "no", "titulo": str(nt.rotulo), "grupo": "Nó • " + str(nt.familia),
			"texto": str(nt.doc) + extra, "exemplos_grafos": _usage.get(t, [])})
	for k in d.get("acoes", {}):
		_entries.append({"id": "acao:" + k, "tipo": "acao", "titulo": "Ação: " + k, "grupo": "Acontecimentos • ação",
			"texto": str(d.acoes[k].texto), "exemplo": d.acoes[k].exemplo})
	for k in d.get("condicoes", {}):
		_entries.append({"id": "condicao:" + k, "tipo": "condicao", "titulo": "Condição: " + k, "grupo": "Acontecimentos • condição",
			"texto": str(d.condicoes[k].texto), "exemplo": d.condicoes[k].exemplo})
	for k in d.get("gatilhos", {}):
		_entries.append({"id": "gatilho:" + k, "tipo": "gatilho", "titulo": "Gatilho: " + k, "grupo": "Acontecimentos • gatilho",
			"texto": str(d.gatilhos[k].texto), "exemplo": d.gatilhos[k].exemplo})
	for k in d.get("gatilhos_evolucao", {}):
		_entries.append({"id": "gatilho_evolucao:" + k, "tipo": "gatilho", "titulo": "Gatilho de evolução: " + k, "grupo": "Evolução • gatilho",
			"texto": str(d.gatilhos_evolucao[k]), "exemplo": {"gatilho": k, "resultados": [{"acao": "evoluir", "papel": "eu", "chave": "forca", "quantidade": 1}]}})
	for k in d.get("gatilhos_item", {}):
		_entries.append({"id": "gatilho_item:" + k, "tipo": "gatilho", "titulo": "Gatilho de item: " + k, "grupo": "Itens • gatilho",
			"texto": str(d.gatilhos_item[k]), "exemplo": {"quando": k, "acoes": [{"acao": "anunciar", "texto": "…"}]}})
	for r in UniverseModel.RULES:
		_entries.append({"id": "regra:" + str(r.caminho), "tipo": "regra", "titulo": "Lei: " + str(r.rotulo), "grupo": "Universo • lei",
			"texto": "Caminho %s, de %s a %s. Edite em Criar → Regras do universo." % [r.caminho, r.min, r.max]})
	if registry != null:
		var u := registry.get_def("base:universo.exemplos")
		for sid in u.get("estados", {}):
			var s: Dictionary = u.estados[sid]
			_entries.append({"id": "estado:" + sid, "tipo": "estado", "titulo": "Estado: " + str(s.get("rotulo", sid)), "grupo": "Universo • estado",
				"texto": _state_text(s), "exemplo": {"acao": "estado", "papel": "herois", "estado": sid, "duracao": 4}})
		for preset in u.get("propriedades_padrao", {}):
			for k in u.propriedades_padrao[preset]:
				var p: Dictionary = u.propriedades_padrao[preset][k]
				_entries.append({"id": "prop:%s.%s" % [preset, k], "tipo": "propriedade", "titulo": "Propriedade: " + str(p.get("rotulo", k)), "grupo": "Universo • " + str(preset),
					"texto": "Chave '%s'. Valor inicial %s%s%s." % [k, p.get("base", 0), (", mín %s" % p.min) if p.has("min") else "", (", máx %s" % p.max) if p.has("max") else ""]})
	for k in d.get("telas", {}):
		_entries.append({"id": "tela:" + k, "tipo": "tela", "titulo": str(d.telas[k].titulo), "grupo": "Telas", "texto": str(d.telas[k].texto)})
	return _entries


static func _state_text(s: Dictionary) -> String:
	var parts := PackedStringArray()
	for m in s.get("modificadores", []):
		parts.append("%s %s %s" % [m.chave, m.op, m.valor])
	if s.has("dano_por_segundo"):
		parts.append("%s de dano por segundo" % s.dano_por_segundo.get("valor", 0))
	if s.has("impede"):
		parts.append("impede " + ", ".join(PackedStringArray(s.impede)))
	if s.has("cancela"):
		parts.append("cancela " + ", ".join(PackedStringArray(s.cancela)))
	return ("; ".join(parts) if not parts.is_empty() else "Sem efeito numérico.") + ". Edite em Regras do universo."


static func normalize(t: String) -> String:
	var s := t.to_lower().strip_edges()
	var from := "áàâãäéèêëíìîïóòôõöúùûüç"
	var to := "aaaaaeeeeiiiiooooouuuuc"
	for i in from.length():
		s = s.replace(from[i], to[i])
	return s


## Busca por nome e por finalidade ("quero empurrar", "voltar no tempo"). Mais relevante primeiro.
static func search(query: String, registry: ContentRegistry = null, limit: int = 40) -> Array[Dictionary]:
	var q := normalize(query)
	var all := entries(registry)
	if q.is_empty():
		return all.slice(0, limit)
	var boost := {}
	var syn: Dictionary = data().get("sinonimos", {})
	for k in syn:
		var nk := normalize(str(k))
		if q.contains(nk) or nk.contains(q):
			for target in syn[k]:
				boost[normalize(str(target))] = true
	var words := q.split(" ", false)
	var scored: Array = []
	for e in all:
		var title := normalize(str(e.titulo))
		var id := normalize(str(e.id))
		var body := normalize(str(e.texto))
		var score := 0.0
		if title.contains(q) or id.contains(q):
			score += 6.0
		for w in words:
			if w.length() < 2:
				continue
			if title.contains(w) or id.contains(w):
				score += 3.0
			elif body.contains(w):
				score += 1.0
		for b in boost:
			if id == b or id.ends_with(":" + b) or title.contains(b):
				score += 5.0
		if score > 0.0:
			scored.append([score, e])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var out: Array[Dictionary] = []
	for s in scored.slice(0, limit):
		out.append(s[1])
	return out


static func find(id: String, registry: ContentRegistry = null) -> Dictionary:
	for e in entries(registry):
		if str(e.id) == id:
			return e
	return {}


## "Como corrigir" para uma mensagem de validação (compilador, eventos, universo, editores).
static func fix_hint(message: String) -> String:
	for f in data().get("como_corrigir", []):
		if message.contains(str(f.contem)):
			return str(f.dica)
	return ""


static func explain(message: String) -> String:
	var h := fix_hint(message)
	return message if h.is_empty() else "%s\n   → Como corrigir: %s" % [message, h]


static func screen(id: String) -> Dictionary:
	return data().get("telas", {}).get(id, {})


static func essentials() -> Array:
	return data().get("essenciais_grafo", [])


static func mode() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var f: Node = tree.root.get_node_or_null("Forja") if tree != null else null
	if f != null and f.get("nav") is Dictionary and str((f.nav as Dictionary).get("modo", "")) in ["simples", "avancado", "especialista"]:
		return str(f.nav.modo)              # quem abriu a tela pediu um modo (ex.: Nova história → modo simples)
	return str(f.settings.get("modo_edicao", "avancado")) if f != null else "avancado"
