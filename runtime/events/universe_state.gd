class_name UniverseState
extends RefCounted
## Estado persistente de um universo: o que os acontecimentos deixaram para trás.
## Cronologia automática, memórias dos sobreviventes, mortes e desaparecimentos,
## transformações permanentes, locais destruídos (e reconstrução), relações,
## variáveis políticas/sociais/sobrenaturais, leis da realidade alteradas e eventos agendados.
## Gravado com escrita atômica + backups (mesmo formato dos saves da Forja).

const VERSION := 1

var path := ""
var data: Dictionary = {}


static func dir_for(universe_id: String, root: String = "user://forja/universos") -> String:
	var safe := universe_id.replace(":", "_").replace("/", "_").replace(".", "_")
	return root.path_join(safe)


func _init(p_path: String = "") -> void:
	path = p_path
	data = _empty()


static func _empty() -> Dictionary:
	return {"forja_estado_universo": VERSION, "relogio": 0.0, "dia": 1, "cronologia": [], "memorias": {}, "mortos": {},
		"desaparecidos": {}, "transformados": {}, "locais": {}, "relacoes": {}, "variaveis": {}, "leis": {},
		"agendados": [], "concluidos": {}}


func load_or_new() -> UniverseState:
	if path.is_empty():
		return self
	var r := AtomicFile.read_json(path)
	if r.ok and typeof(r.data) == TYPE_DICTIONARY:
		data = _empty()
		data.merge(r.data, true)
	return self


func save() -> Error:
	if path.is_empty():
		return OK
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return AtomicFile.write_json(path, data)


# ------------------------------------------------------------------ consultas

func is_dead(def_id: String) -> bool:
	return data.mortos.has(def_id) or data.desaparecidos.has(def_id)


func variable(name: String, default: Variant = 0.0) -> Variant:
	return data.variaveis.get(name, default)


func set_variable(name: String, v: Variant) -> void:
	data.variaveis[name] = v


func add_variable(name: String, delta: float) -> void:
	data.variaveis[name] = float(data.variaveis.get(name, 0.0)) + delta


func memories_of(def_id: String) -> Array:
	return data.memorias.get(def_id, [])


func relation(a: String, b: String) -> String:
	return str(data.relacoes.get(_pair(a, b), ""))


func set_relation(a: String, b: String, kind: String) -> void:
	if a.is_empty() or b.is_empty() or a == b:
		return
	data.relacoes[_pair(a, b)] = kind


static func _pair(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


func concluded(event_id: String) -> String:
	return str(data.concluidos.get(event_id, ""))


func transformation_of(def_id: String) -> Dictionary:
	return data.transformados.get(def_id, {})


# ------------------------------------------------------------------ escrita

func add_chronicle(entry: Dictionary) -> void:
	var e := entry.duplicate(true)
	e.dia = data.dia
	e.relogio = data.relogio
	data.cronologia.append(e)


func add_memory(def_id: String, mem: Dictionary) -> void:
	if def_id.is_empty():
		return
	if not data.memorias.has(def_id):
		data.memorias[def_id] = []
	(data.memorias[def_id] as Array).append(mem)
	while (data.memorias[def_id] as Array).size() > 40:
		(data.memorias[def_id] as Array).pop_front()


func mark_dead(def_id: String, info: Dictionary) -> void:
	if not def_id.is_empty():
		data.mortos[def_id] = info


func mark_missing(def_id: String, info: Dictionary) -> void:
	if not def_id.is_empty():
		data.desaparecidos[def_id] = info


func set_transformation(def_id: String, overlay: Dictionary) -> void:
	if not def_id.is_empty():
		data.transformados[def_id] = overlay


func damage_place(place: String, fraction: float, cause: String) -> void:
	var p: Dictionary = data.locais.get(place, {"destruicao": 0.0, "historico": []})
	p.destruicao = clampf(float(p.destruicao) + fraction, 0.0, 1.0)
	p.reconstrucao = "aguardando" if p.destruicao > 0.0 else "intacto"
	(p.historico as Array).append({"dia": data.dia, "causa": cause, "dano": fraction})
	data.locais[place] = p


## O tempo passa: locais se reconstroem aos poucos (taxa por dia, editável por local).
func advance_days(n: int) -> void:
	for i in maxi(0, n):
		data.dia = int(data.dia) + 1
		for place in data.locais:
			var p: Dictionary = data.locais[place]
			if float(p.get("destruicao", 0.0)) > 0.0:
				p.destruicao = maxf(0.0, float(p.destruicao) - float(p.get("reconstrucao_por_dia", 0.05)))
				p.reconstrucao = "em_andamento" if p.destruicao > 0.0 else "concluida"


func schedule(event_id: String, after_days: int, after_seconds: float, origin: String) -> void:
	data.agendados.append({"evento": event_id, "dia": int(data.dia) + after_days, "segundos": after_seconds, "origem": origin})


## Agendamentos vencidos (por dia do universo) saem da fila e voltam para quem chamou.
func due(day: int) -> Array:
	var out := []
	var keep := []
	for s in data.agendados:
		if int(s.get("dia", 0)) <= day and float(s.get("segundos", 0.0)) <= 0.0:
			out.append(s)
		else:
			keep.append(s)
	data.agendados = keep
	return out
