class_name UniverseModel
extends RefCounted
## Regras do universo editáveis (cap. 6 e 15): leis gerais, propriedades padrão por tipo de corpo
## e ESTADOS (queimando, congelado…) com modificadores, dano contínuo, impedimentos,
## cancelamentos e transformação por pilhas. Edita o mesmo JSON que o StatusSystem lê.

const RULES := [
	{"caminho": "gravidade", "rotulo": "Gravidade", "min": 0.0, "max": 200.0},
	{"caminho": "dano.k_resistencia", "rotulo": "Peso da resistência (maior = resistência vale menos)", "min": 1.0, "max": 10000.0},
	{"caminho": "impulso_max", "rotulo": "Empurrão máximo", "min": 0.0, "max": 1000.0},
	{"caminho": "impulso_golpe", "rotulo": "Empurrão dos golpes", "min": 0.0, "max": 20.0},
	{"caminho": "hitstop_mult", "rotulo": "Congelamento no impacto (×)", "min": 0.0, "max": 10.0},
	{"caminho": "derrota.limite", "rotulo": "Integridade de derrota", "min": -1.0e6, "max": 1.0e6},
]
const BLOCKS := ["mover", "golpe", "poder"]
const STACKING := ["renovar", "somar", "manter"]

var def: Dictionary = {}


static func from_def(d: Dictionary) -> UniverseModel:
	var m := UniverseModel.new()
	m.def = d.duplicate(true)
	for k in ["regras", "propriedades_padrao", "estados"]:
		if not m.def.has(k):
			m.def[k] = {}
	return m


func to_def() -> Dictionary:
	return def.duplicate(true)


# ------------------------------------------------------------------ regras

func get_rule(path: String, default: Variant = 0.0) -> Variant:
	var cur: Variant = def.regras
	for part in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not (cur as Dictionary).has(part):
			return default
		cur = cur[part]
	return cur


func set_rule(path: String, value: Variant) -> void:
	var parts := path.split(".")
	var cur: Dictionary = def.regras
	for i in parts.size() - 1:
		if not cur.has(parts[i]) or typeof(cur[parts[i]]) != TYPE_DICTIONARY:
			cur[parts[i]] = {}
		cur = cur[parts[i]]
	cur[parts[parts.size() - 1]] = value


# ------------------------------------------------------------------ propriedades padrão

func presets() -> Array:
	return def.propriedades_padrao.keys()


func prop(preset: String, key: String) -> Dictionary:
	return def.propriedades_padrao.get(preset, {}).get(key, {})


func set_prop_field(preset: String, key: String, field: String, value: Variant) -> void:
	if not def.propriedades_padrao.has(preset):
		def.propriedades_padrao[preset] = {}
	var p: Dictionary = def.propriedades_padrao[preset].get(key, {"tipo": "float", "base": 0.0})
	if value == null:
		p.erase(field)
	else:
		p[field] = value
	def.propriedades_padrao[preset][key] = p


func known_props() -> Dictionary:
	var out := {}
	for preset in def.propriedades_padrao:
		for k in def.propriedades_padrao[preset]:
			out[k] = true
	return out


# ------------------------------------------------------------------ estados

func state_ids() -> Array:
	var ids: Array = def.estados.keys()
	ids.sort()
	return ids


func state(id: String) -> Dictionary:
	return def.estados.get(id, {})


func add_state(id: String) -> String:
	var clean := id.strip_edges().to_lower().replace(" ", "_")
	if clean.is_empty() or def.estados.has(clean):
		return ""
	def.estados[clean] = {"rotulo": id.strip_edges().capitalize(), "cor": "#ffffff", "duracao_padrao": 4.0, "max_pilhas": 1}
	return clean


## Remove o estado e as referências a ele (cancelamentos e transformações por pilha).
func remove_state(id: String) -> void:
	def.estados.erase(id)
	for sid in def.estados:
		var s: Dictionary = def.estados[sid]
		if s.has("cancela"):
			s.cancela = (s.cancela as Array).filter(func(x: Variant) -> bool: return str(x) != id)
		if s.has("ao_atingir_pilhas"):
			for k in (s.ao_atingir_pilhas as Dictionary).keys():
				if str(s.ao_atingir_pilhas[k]) == id:
					s.ao_atingir_pilhas.erase(k)


func set_state_field(id: String, field: String, value: Variant) -> void:
	var s := state(id)
	if s.is_empty():
		return
	if value == null or (typeof(value) == TYPE_ARRAY and (value as Array).is_empty()) or (typeof(value) == TYPE_DICTIONARY and (value as Dictionary).is_empty()):
		s.erase(field)
	else:
		s[field] = value


func set_dps(id: String, valor: float, tipo: String, penetracao: float) -> void:
	if valor <= 0.0:
		set_state_field(id, "dano_por_segundo", null)
	else:
		set_state_field(id, "dano_por_segundo", {"tipo": tipo if not tipo.is_empty() else id, "valor": valor, "penetracao": clampf(penetracao, 0.0, 1.0)})


func add_modifier(id: String, chave: String, op: String, valor: float) -> void:
	var s := state(id)
	if s.is_empty():
		return
	if not s.has("modificadores"):
		s.modificadores = []
	(s.modificadores as Array).append({"chave": chave, "op": op, "valor": valor})


func remove_modifier(id: String, idx: int) -> void:
	var mods: Array = state(id).get("modificadores", [])
	if idx >= 0 and idx < mods.size():
		mods.remove_at(idx)


func toggle_list(id: String, field: String, item: String, on: bool) -> void:
	var list: Array = state(id).get(field, []).duplicate()
	if on and not item in list:
		list.append(item)
	elif not on:
		list.erase(item)
	set_state_field(id, field, list)


# ------------------------------------------------------------------ validação

func validate() -> PackedStringArray:
	var p := PackedStringArray()
	for r in RULES:
		var v: Variant = get_rule(str(r.caminho), null)
		if v == null:
			continue
		if not typeof(v) in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)):
			p.append("regra %s não é número" % r.caminho)
		elif float(v) < float(r.min) or float(v) > float(r.max):
			p.append("regra %s fora do intervalo (%s a %s)" % [r.caminho, r.min, r.max])
	for preset in def.propriedades_padrao:
		for k in def.propriedades_padrao[preset]:
			var pd: Dictionary = def.propriedades_padrao[preset][k]
			var b := float(pd.get("base", 0.0))
			if pd.has("min") and b < float(pd.min):
				p.append("%s/%s: base abaixo do mínimo" % [preset, k])
			if pd.has("max") and b > float(pd.max):
				p.append("%s/%s: base acima do máximo" % [preset, k])
	var props := known_props()
	for sid in def.estados:
		var s: Dictionary = def.estados[sid]
		for m in s.get("modificadores", []):
			var ch := str(m.get("chave", "")).trim_suffix("@regen")
			if not props.has(ch):
				p.append("estado %s: propriedade desconhecida '%s'" % [sid, ch])
			if not str(m.get("op", "")) in PropertySet.OPS:
				p.append("estado %s: operação desconhecida '%s'" % [sid, m.get("op", "")])
			if not typeof(m.get("valor", 0)) in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(m.get("valor", 0))):
				p.append("estado %s: valor de modificador inválido" % sid)
		for c in s.get("cancela", []):
			if not def.estados.has(str(c)):
				p.append("estado %s: cancela '%s', que não existe" % [sid, c])
		var maxp := int(s.get("max_pilhas", 1))
		for k in s.get("ao_atingir_pilhas", {}):
			var target := str(s.ao_atingir_pilhas[k])
			if not def.estados.has(target):
				p.append("estado %s: vira '%s', que não existe" % [sid, target])
			if int(k) > maxp:
				p.append("estado %s: pede %s pilhas mas o máximo é %d" % [sid, k, maxp])
		for b in s.get("impede", []):
			if not str(b) in BLOCKS:
				p.append("estado %s: impedimento desconhecido '%s'" % [sid, b])
		var dps: Dictionary = s.get("dano_por_segundo", {})
		if not dps.is_empty() and (float(dps.get("valor", 0)) < 0.0 or float(dps.get("penetracao", 0)) > 1.0):
			p.append("estado %s: dano por segundo inválido" % sid)
	return p
