class_name EventModel
extends RefCounted
## Formulário de acontecimentos (fundação da oficina das Fases 5–6). Edita o mesmo JSON que o
## EventDirector interpreta e valida as REFERÊNCIAS antes de jogar: papéis usados nas ações e
## condições existem, saídas apontam para etapas que existem, desfechos citados existem,
## ações/condições/gatilhos pertencem ao vocabulário do motor e participantes existem na biblioteca.

const SCALES := EventDirector.SCALES
const RESULTS := ["vitoria", "derrota", "concluido"]

var def: Dictionary = {}


static func from_def(d: Dictionary) -> EventModel:
	var m := EventModel.new()
	m.def = d.duplicate(true)
	for k in ["participantes", "etapas", "desfechos", "objetivos"]:
		if not m.def.has(k):
			m.def[k] = []
	for k in ["local", "gatilho"]:
		if not m.def.has(k):
			m.def[k] = {}
	return m


static func blank(nome: String) -> EventModel:
	var d := DefTypes.new_def("evento", nome)
	d.merge({"descricao": "", "escala": "local", "duracao": 120.0, "desfecho_tempo": "fim", "nivel_simulacao": "detalhado",
		"local": {"nome": "Lugar", "bioma": "cidade", "centro": [0, 0, 0]}, "gatilho": {"tipo": "manual"},
		"equipes": {"herois": 0, "ameaca": 1, "civis": 3}, "relacoes": [["herois", "civis", "aliado"]],
		"participantes": [
			{"papel": "herois", "entidade": "base:entidade.jhon_black", "equipe": 0, "tags_extra": ["heroi"], "posicao": {"tipo": "ponto", "valor": [0, 0, 10]}},
			{"papel": "ameaca", "entidade": "base:entidade.vilg_bronze", "equipe": 1, "surgir": "depois", "posicao": {"tipo": "ponto", "valor": [0, 0, -10]}}],
		"inicio": ["comeco"],
		"etapas": [
			{"id": "comeco", "nome": "Começo", "acoes": [{"acao": "anunciar", "texto": "Algo vai acontecer.", "estilo": "titulo"}],
				"saidas": [{"quando": {"tipo": "etapa_tempo", "etapa": "comeco", "apos": 3}, "para": "confronto"}]},
			{"id": "confronto", "nome": "Confronto", "acoes": [{"acao": "surgir", "papel": "ameaca"}]}],
		"desfechos": [
			{"id": "vitoria", "nome": "Vitória", "quando": {"tipo": "papel_derrotado", "papel": "ameaca"}, "texto": "A ameaça caiu.", "resultado_jogador": "vitoria"},
			{"id": "fim", "nome": "Fim", "texto": "O tempo acabou.", "resultado_jogador": "concluido"}]}, true)
	return from_def(d)


func to_def() -> Dictionary:
	return def.duplicate(true)


func roles() -> Array:
	var out := []
	for p in def.participantes:
		var r := str(p.get("papel", ""))
		if not r.is_empty() and not r in out:
			out.append(r)
	return out


func stage_ids() -> Array:
	return (def.etapas as Array).map(func(s: Dictionary) -> String: return str(s.get("id", "")))


func outcome_ids() -> Array:
	return (def.desfechos as Array).map(func(o: Dictionary) -> String: return str(o.get("id", "")))


# ------------------------------------------------------------------ edição

func set_field(key: String, value: Variant) -> void:
	def[key] = value


func set_sub(key: String, sub: String, value: Variant) -> void:
	if typeof(def.get(key)) != TYPE_DICTIONARY:
		def[key] = {}
	def[key][sub] = value


func add_participant() -> int:
	(def.participantes as Array).append({"papel": "novo_papel", "entidade": "base:entidade.boneco", "equipe": 1, "quantidade": 1,
		"posicao": {"tipo": "aleatorio", "raio": 10}})
	return (def.participantes as Array).size() - 1


func remove_at(list_key: String, idx: int) -> void:
	var list: Array = def.get(list_key, [])
	if idx >= 0 and idx < list.size():
		list.remove_at(idx)


func set_item(list_key: String, idx: int, field: String, value: Variant) -> void:
	var list: Array = def.get(list_key, [])
	if idx < 0 or idx >= list.size():
		return
	if value == null:
		(list[idx] as Dictionary).erase(field)
	else:
		list[idx][field] = value


func add_stage(id: String) -> bool:
	var clean := id.strip_edges().to_lower().replace(" ", "_")
	if clean.is_empty() or clean in stage_ids():
		return false
	(def.etapas as Array).append({"id": clean, "nome": id.strip_edges(), "acoes": [], "saidas": []})
	if (def.get("inicio", []) as Array).is_empty():
		def.inicio = [clean]
	return true


## Remove a etapa e as saídas que apontavam para ela.
func remove_stage(id: String) -> void:
	def.etapas = (def.etapas as Array).filter(func(s: Dictionary) -> bool: return str(s.get("id", "")) != id)
	for s in def.etapas:
		s.saidas = (s.get("saidas", []) as Array).filter(func(x: Dictionary) -> bool: return not _points_to(x.get("para", ""), id))
	def.inicio = (def.get("inicio", []) as Array).filter(func(x: Variant) -> bool: return str(x) != id)


static func _points_to(to: Variant, id: String) -> bool:
	if typeof(to) == TYPE_ARRAY:
		return id in (to as Array).map(func(x: Variant) -> String: return str(x))
	return str(to) == id


func add_outcome(id: String) -> bool:
	var clean := id.strip_edges().to_lower().replace(" ", "_")
	if clean.is_empty() or clean in outcome_ids():
		return false
	(def.desfechos as Array).append({"id": clean, "nome": id.strip_edges(), "texto": "", "resultado_jogador": "concluido"})
	return true


## Campos em JSON (ações, saídas, condições, consequências): devolve "" ou o erro de leitura.
func set_json(list_key: String, idx: int, field: String, text: String) -> String:
	var t := text.strip_edges()
	if t.is_empty():
		set_item(list_key, idx, field, null)
		return ""
	var j := JSON.new()
	if j.parse(t) != OK:
		return "JSON inválido na linha %d: %s" % [j.get_error_line(), j.get_error_message()]
	set_item(list_key, idx, field, j.data)
	return ""


static func pretty(v: Variant) -> String:
	return JSON.stringify(v, "  ") if v != null else ""


# ------------------------------------------------------------------ validação

func validate(registry: ContentRegistry) -> PackedStringArray:
	var p := DefTypes.validate(def)
	var rs := roles()
	var st := stage_ids()
	var oc := outcome_ids()
	if not str(def.get("escala", "local")) in SCALES:
		p.append("escala desconhecida: %s" % def.get("escala"))
	if not str(def.get("gatilho", {}).get("tipo", "manual")) in EventDirector.TRIGGERS:
		p.append("gatilho desconhecido: %s" % def.gatilho.get("tipo"))
	if (def.participantes as Array).is_empty():
		p.append("nenhum participante")
	for i in (def.participantes as Array).size():
		var part: Dictionary = def.participantes[i]
		if str(part.get("papel", "")).is_empty():
			p.append("participante %d sem papel" % (i + 1))
		var spec: Variant = part.get("entidade", "")
		if typeof(spec) == TYPE_STRING and registry != null and registry.get_def(str(spec)).is_empty() and (part.get("selecionar", {}) as Dictionary).is_empty():
			p.append("participante '%s': entidade '%s' não está na biblioteca" % [part.get("papel", "?"), spec])
		if not str(part.get("posicao", {}).get("tipo", "aleatorio")) in EventDirector.POSITIONS:
			p.append("participante '%s': posição desconhecida" % part.get("papel", "?"))
		if not str(part.get("comportamento", "")) in EventDirector.BEHAVIORS:
			p.append("participante '%s': comportamento desconhecido '%s'" % [part.get("papel", "?"), part.get("comportamento")])
	if (def.etapas as Array).is_empty():
		p.append("nenhuma etapa")
	for sid in def.get("inicio", []):
		if not str(sid) in st:
			p.append("começa pela etapa '%s', que não existe" % sid)
	var seen := {}
	for s in def.etapas:
		var sid := str(s.get("id", ""))
		if seen.has(sid):
			p.append("etapa repetida: %s" % sid)
		seen[sid] = true
		for a in s.get("acoes", []):
			_check_action(a, "etapa %s" % sid, rs, st, oc, p)
		for x in s.get("saidas", []):
			_check_cond(x.get("quando", {"tipo": "sempre"}), "saída de %s" % sid, rs, st, p)
			if x.has("desfecho") and not str(x.desfecho) in oc:
				p.append("saída de %s leva ao desfecho '%s', que não existe" % [sid, x.desfecho])
			var to: Variant = x.get("para", "")
			for t in (to if typeof(to) == TYPE_ARRAY else ([to] if not str(to).is_empty() else [])):
				if not str(t) in st:
					p.append("saída de %s vai para a etapa '%s', que não existe" % [sid, t])
		for par in s.get("paralelas", []):
			if not str(par) in st:
				p.append("etapa %s abre a paralela '%s', que não existe" % [sid, par])
	if oc.is_empty():
		p.append("nenhum desfecho")
	for o in def.desfechos:
		if o.has("quando"):
			_check_cond(o.quando, "desfecho %s" % o.get("id", "?"), rs, st, p)
		for a in o.get("acoes", []):
			_check_action(a, "desfecho %s" % o.get("id", "?"), rs, st, oc, p)
		if not str(o.get("resultado_jogador", "concluido")) in RESULTS:
			p.append("desfecho %s: resultado para o jogador desconhecido" % o.get("id", "?"))
	var dt := str(def.get("desfecho_tempo", ""))
	if float(def.get("duracao", -1)) > 0.0 and not dt.is_empty() and not dt in oc:
		p.append("quando o tempo acaba vai para '%s', que não existe" % dt)
	for ob in def.objetivos:
		_check_cond(ob.get("cumprido", {"tipo": "nunca"}), "objetivo %s" % ob.get("id", "?"), rs, st, p)
	return p


func _check_action(a: Variant, where: String, rs: Array, st: Array, oc: Array, p: PackedStringArray) -> void:
	if typeof(a) != TYPE_DICTIONARY:
		p.append("%s: ação não é um objeto" % where)
		return
	var kind := str(a.get("acao", ""))
	if not kind in EventDirector.ACTIONS:
		p.append("%s: ação desconhecida '%s'" % [where, kind])
	for key in ["papel", "quem", "poupar_papel"]:
		if a.has(key) and not str(a[key]) in rs:
			p.append("%s: ação '%s' usa o papel '%s', que não tem participante" % [where, kind, a[key]])
	if kind == "etapa" and not str(a.get("ir", "")) in st:
		p.append("%s: vai para a etapa '%s', que não existe" % [where, a.get("ir", "")])
	if kind == "encerrar" and not str(a.get("desfecho", "")) in oc:
		p.append("%s: encerra com '%s', que não existe" % [where, a.get("desfecho", "")])


func _check_cond(c: Variant, where: String, rs: Array, st: Array, p: PackedStringArray) -> void:
	if typeof(c) != TYPE_DICTIONARY:
		p.append("%s: condição não é um objeto" % where)
		return
	var kind := str(c.get("tipo", "sempre"))
	if not kind in EventDirector.CONDITIONS:
		p.append("%s: condição desconhecida '%s'" % [where, kind])
	for key in ["papel", "perto_de"]:
		if c.has(key) and not str(c[key]) in rs:
			p.append("%s: condição usa o papel '%s', que não tem participante" % [where, c[key]])
	if kind in ["etapa_tempo", "etapa_ativa"] and not str(c.get("etapa", "")) in st:
		p.append("%s: condição olha a etapa '%s', que não existe" % [where, c.get("etapa", "")])
	for sub in c.get("condicoes", []):
		_check_cond(sub, where, rs, st, p)
	if c.has("condicao"):
		_check_cond(c.condicao, where, rs, st, p)
