class_name PropertySet
extends RefCounted
## Propriedades tipadas definidas pelo criador (nada de HP/mana fixos no código).
##
## Pipeline de valor (documentado em ARCHITECTURE.md):
##   base → modificadores "somar" → "multiplicar" → "sobrescrever" (maior prioridade vence)
##        → limites (min/max, "minimo"/"maximo" de modificadores) → limite de segurança
## Teto "sem_teto": sem máximo narrativo; o valor continua finito (SAFETY_LIMIT).
## Pseudo-chave "<chave>@regen": taxa por segundo, também modificável.

const SAFETY_LIMIT := 1.0e15
const NUMERIC := ["float", "int"]
const OPS := ["somar", "multiplicar", "sobrescrever", "minimo", "maximo"]
const STACKING := ["acumular", "renovar", "substituir", "maior"]

var defs: Dictionary = {}
var base: Dictionary = {}
var modifiers: Array[Dictionary] = []
var _eval_stack: PackedStringArray = PackedStringArray()
var _seq := 0
var cycle_warnings := 0


func define(key: String, def: Dictionary) -> void:
	var d := def.duplicate(true)
	d["tipo"] = str(d.get("tipo", "float"))
	defs[key] = d
	base[key] = _coerce(d.tipo, d.get("base", 0.0))
	if d.tipo in NUMERIC:
		base[key] = _clamp_base(key, float(base[key]))


func has(key: String) -> bool:
	return defs.has(key)


func get_def(key: String) -> Dictionary:
	return defs.get(key, {})


func keys() -> Array:
	return defs.keys()


func num(key: String, default: float = 0.0) -> float:
	var v: Variant = value(key)
	if v == null:
		return default
	if typeof(v) == TYPE_BOOL:
		return 1.0 if v else 0.0
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return float(v)
	return default


func value(key: String) -> Variant:
	var is_regen := key.ends_with("@regen")
	var pkey := key.trim_suffix("@regen") if is_regen else key
	if not defs.has(pkey):
		return null
	var def: Dictionary = defs[pkey]
	if key in _eval_stack:
		cycle_warnings += 1
		return float(def.get("regen", 0.0)) if is_regen else base[pkey]
	var tipo: String = "float" if is_regen else def.tipo
	var v: Variant = float(def.get("regen", 0.0)) if is_regen else base[pkey]
	_eval_stack.append(key)
	var mods := _mods_for(key)
	if tipo in NUMERIC:
		var adds := 0.0
		var mul := 1.0
		var ov: Variant = null
		var ov_prio := -INF
		var lo := -INF if is_regen else _min_of(pkey)
		var hi := INF if is_regen else _max_of(pkey)
		for m in mods:
			var mv := _mod_value(m)
			match str(m.op):
				"somar": adds += mv
				"multiplicar": mul *= mv
				"sobrescrever":
					if float(m.get("prioridade", 0)) >= ov_prio:
						ov_prio = float(m.get("prioridade", 0))
						ov = mv
				"minimo": lo = maxf(lo, mv)
				"maximo": hi = minf(hi, mv)
		var f := (float(v) + adds) * mul
		if ov != null:
			f = float(ov)
		f = clampf(f, lo, hi) if lo <= hi else lo
		f = clampf(f, -SAFETY_LIMIT, SAFETY_LIMIT)
		v = roundi(f) if tipo == "int" else f
	else:
		for m in mods:
			if str(m.op) == "sobrescrever":
				v = m.get("valor")
	_eval_stack.remove_at(_eval_stack.size() - 1)
	return v


## Máximo efetivo para barras/limites. "max_de" aponta para outra propriedade.
func _max_of(key: String) -> float:
	var def: Dictionary = defs[key]
	if str(def.get("teto", "")) == "sem_teto":
		return SAFETY_LIMIT
	if def.has("max_de") and defs.has(str(def.max_de)):
		return num(str(def.max_de), SAFETY_LIMIT)
	return float(def.get("max", SAFETY_LIMIT))


func _min_of(key: String) -> float:
	return float(defs[key].get("min", -SAFETY_LIMIT))


func max_value(key: String) -> float:
	return _max_of(key) if defs.has(key) else 0.0


## Referência visual para barras quando não há máximo (usa "max_ref" ou o valor atual).
func display_max(key: String) -> float:
	if not defs.has(key):
		return 1.0
	var m := _max_of(key)
	if m >= SAFETY_LIMIT:
		return maxf(float(defs[key].get("max_ref", 100.0)), num(key))
	return maxf(m, 0.0001)


func set_base(key: String, v: Variant) -> void:
	if not defs.has(key):
		return
	var tipo: String = defs[key].tipo
	if tipo in NUMERIC:
		base[key] = _clamp_base(key, float(v))
	else:
		base[key] = _coerce(tipo, v)


## Soma ao valor base respeitando limites. Retorna quanto realmente mudou.
func add_base(key: String, delta: float) -> float:
	if not defs.has(key) or not defs[key].tipo in NUMERIC:
		return 0.0
	var before := float(base[key])
	base[key] = _clamp_base(key, before + delta)
	return float(base[key]) - before


func _clamp_base(key: String, f: float) -> float:
	# Valor inválido (NaN) nunca entra: fica o que já havia (seção 47 do cap. 32).
	if is_nan(f):
		f = float(base.get(key, 0.0)) if not is_nan(float(base.get(key, 0.0))) else 0.0
	var r := clampf(f, _min_of(key), _max_of(key))
	r = clampf(r, -SAFETY_LIMIT, SAFETY_LIMIT)
	return float(roundi(r)) if defs[key].tipo == "int" else r


## Quanto cabe a mais no valor base (para transferências).
func room(key: String) -> float:
	if not defs.has(key):
		return 0.0
	return maxf(0.0, _max_of(key) - float(base[key]))


# ------------------------------------------------------------ modificadores

## Campos: chave, op, valor | vinculo{chave, escala, deslocamento}, duracao (-1 = infinito),
## prioridade, fonte, empilhamento ("acumular"|"renovar"|"substituir"|"maior").
func add_modifier(m: Dictionary) -> String:
	var mod := m.duplicate(true)
	if not str(mod.get("op", "")) in OPS:
		push_warning("PropertySet: operação inválida '%s'" % mod.get("op"))
		return ""
	mod["fonte"] = str(mod.get("fonte", "anonimo"))
	mod["restante"] = float(mod.get("duracao", -1.0))
	var stacking := str(mod.get("empilhamento", "acumular"))
	for i in modifiers.size():
		var ex: Dictionary = modifiers[i]
		if ex.fonte == mod.fonte and ex.chave == mod.chave and ex.op == mod.op:
			match stacking:
				"renovar":
					ex.restante = mod.restante
					ex.valor = mod.get("valor", ex.get("valor"))
					return ex.id
				"substituir":
					mod.id = ex.id
					modifiers[i] = mod
					return mod.id
				"maior":
					if _mod_value(mod) > _mod_value(ex):
						mod.id = ex.id
						modifiers[i] = mod
					else:
						ex.restante = maxf(ex.restante, mod.restante)
					return ex.id
	_seq += 1
	mod["id"] = "m%d" % _seq
	modifiers.append(mod)
	return mod.id


func remove_modifiers_from(source: String) -> int:
	var before := modifiers.size()
	var kept: Array[Dictionary] = []
	for m in modifiers:
		if m.fonte != source:
			kept.append(m)
	modifiers = kept
	return before - modifiers.size()


func _mods_for(key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in modifiers:
		if m.chave == key:
			out.append(m)
	if out.size() > 1:
		out.sort_custom(func(a, b): return float(a.get("prioridade", 0)) < float(b.get("prioridade", 0)))
	return out


func _mod_value(m: Dictionary) -> float:
	if m.has("vinculo") and typeof(m.vinculo) == TYPE_DICTIONARY:
		var vk := str(m.vinculo.get("chave", ""))
		return num(vk) * float(m.vinculo.get("escala", 1.0)) + float(m.vinculo.get("deslocamento", 0.0))
	return float(m.get("valor", 0.0))


func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	var expired := false
	for m in modifiers:
		if m.restante >= 0.0:
			m.restante -= dt
			if m.restante <= 0.0:
				expired = true
	if expired:
		var kept: Array[Dictionary] = []
		for m in modifiers:
			if float(m.get("duracao", -1.0)) < 0.0 or m.restante > 0.0:
				kept.append(m)
		modifiers = kept
	for key in defs:
		if defs[key].tipo in NUMERIC and (defs[key].has("regen") or _has_mod(key + "@regen")):
			var r := num(key + "@regen")
			if r != 0.0:
				add_base(key, r * dt)


func _has_mod(key: String) -> bool:
	for m in modifiers:
		if m.chave == key:
			return true
	return false


# ------------------------------------------------------------ snapshot

func to_dict() -> Dictionary:
	return {"defs": defs.duplicate(true), "base": base.duplicate(true), "modificadores": modifiers.duplicate(true), "seq": _seq}


func from_dict(d: Dictionary) -> void:
	defs = d.get("defs", {}).duplicate(true)
	base = d.get("base", {}).duplicate(true)
	modifiers.clear()
	for m in d.get("modificadores", []):
		modifiers.append(m)
	_seq = int(d.get("seq", 0))


static func _coerce(tipo: String, v: Variant) -> Variant:
	match tipo:
		"float": return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL] else 0.0
		"int": return float(roundi(float(v))) if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL] else 0.0
		"bool": return bool(v)
		"vetor":
			if typeof(v) == TYPE_ARRAY and v.size() >= 3:
				return Vector3(float(v[0]), float(v[1]), float(v[2]))
			return Vector3.ZERO
		"conjunto", "tags":
			return v if typeof(v) == TYPE_ARRAY else []
	return v


## Exibição em magnitude (k, M, G, T…) para grandezas enormes.
static func fmt(v: float) -> String:
	var a := absf(v)
	if a >= SAFETY_LIMIT * 0.999:
		return "∞*"
	var units := ["", "k", "M", "G", "T", "P"]
	var i := 0
	while a >= 1000.0 and i < units.size() - 1:
		a /= 1000.0
		v /= 1000.0
		i += 1
	if i == 0:
		return str(roundi(v)) if absf(v) >= 10.0 or is_equal_approx(v, roundf(v)) else "%.1f" % v
	return "%.1f%s" % [v, units[i]]
