class_name WorldProfile
extends RefCounted
## Perfil de um mundo (pedido de mundos, seções 4, 5, 19 e 20): a identidade (relevo, clima, cores,
## gravidade…) e a densidade de cada categoria (vegetação, rochas, construções, habitantes,
## criaturas…). Fica em `mundo.json` (`perfil`); mundo sem perfil usa o padrão, em que tudo vale
## 1 e a geração é exatamente a de antes. Os números vêm de `content/procgen/mundos.json`.

const MAX_FATOR := 3.0

var data: Dictionary = {}


static func cfg() -> Dictionary:
	return ProcLibrary.shared().section("mundos")


static func categories() -> Array:
	var k: Array = cfg().get("categorias", {}).keys()
	return k


static func simple_keys() -> Array:
	return cfg().get("simples", {}).keys()


func _init(d: Dictionary = {}) -> void:
	data = {"id": "padrao", "nome": "Padrão", "densidade": {}, "identidade": {}, "simples": {}, "regioes_variadas": false}
	for k in d:
		data[k] = (d[k] as Variant).duplicate(true) if typeof(d[k]) in [TYPE_DICTIONARY, TYPE_ARRAY] else d[k]
	for k in ["densidade", "identidade", "simples"]:
		if typeof(data.get(k)) != TYPE_DICTIONARY:
			data[k] = {}


static func from_meta(meta: Dictionary) -> WorldProfile:
	var p: Variant = meta.get("perfil", {})
	return WorldProfile.new(p if typeof(p) == TYPE_DICTIONARY else {})


## Um perfil inicial pelo id ("medieval", "selvagem"…); id desconhecido devolve o padrão.
static func preset(id: String) -> WorldProfile:
	var ps: Dictionary = cfg().get("perfis", {})
	if not ps.has(id):
		return WorldProfile.new()
	var d: Dictionary = (ps[id] as Dictionary).duplicate(true)
	d["id"] = id
	return WorldProfile.new(d)


## [{id, nome, descricao}] dos perfis iniciais, o padrão primeiro.
static func presets() -> Array:
	var ps: Dictionary = cfg().get("perfis", {})
	var ids: Array = ps.keys()
	ids.sort()
	ids.erase("padrao")
	ids.push_front("padrao")
	var out := []
	for id in ids:
		if ps.has(id):
			out.append({"id": id, "nome": str(ps[id].get("nome", id)), "descricao": str(ps[id].get("descricao", ""))})
	return out


static func levels() -> Array:
	return cfg().get("niveis", [])


static func level_factor(id: String) -> float:
	for l in levels():
		if str(l.id) == id:
			return float(l.fator)
	return 1.0


## O nível ("raro", "normal"…) mais perto de um fator.
static func level_of(f: float) -> String:
	var best := "normal"
	var bd := INF
	for l in levels():
		var d := absf(float(l.fator) - f)
		if d < bd:
			bd = d
			best = str(l.id)
	return best


func is_default() -> bool:
	if varied():
		return false
	for c in categories():
		if not is_equal_approx(density(c), 1.0):
			return false
	var base: Dictionary = cfg().get("identidade_padrao", {})
	for k in data.identidade:
		if base.has(k) and str(base[k]) != str(data.identidade[k]):
			return false
	return true


## O fator de uma categoria no mundo todo: o do perfil × os ajustes do modo simples.
func density(cat: String) -> float:
	var f := float(data.densidade.get(cat, 1.0))
	var simple: Dictionary = cfg().get("simples", {})
	for k in data.simples:
		if simple.has(k) and cat in (simple[k].get("categorias", []) as Array):
			f *= float(data.simples[k])
	return clampf(f, 0.0, MAX_FATOR)


func set_density(cat: String, f: float) -> void:
	data.densidade[cat] = clampf(f, 0.0, MAX_FATOR)


## Ajuste do modo simples ("civilizacao", "natureza"…): um fator que vale para o grupo todo.
func set_simple(key: String, f: float) -> void:
	if is_equal_approx(f, 1.0):
		data.simples.erase(key)
	else:
		data.simples[key] = clampf(f, 0.0, MAX_FATOR)


func simple(key: String) -> float:
	return float(data.simples.get(key, 1.0))


func ident(key: String) -> Variant:
	if data.identidade.has(key):
		return data.identidade[key]
	return cfg().get("identidade_padrao", {}).get(key, null)


func set_ident(key: String, v: Variant) -> void:
	data.identidade[key] = v


## As regiões do mundo têm caráter próprio (coração povoado, ermo, terra de ruínas…)?
func varied() -> bool:
	return bool(data.get("regioes_variadas", false))


func to_dict() -> Dictionary:
	return data.duplicate(true)


## O que da identidade vai para o planeta (`PlanetSpec.data`): só o que foi mudado, para um mundo
## sem perfil continuar com os números de sempre.
func apply_to_spec(spec: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	for k in ["temperatura_media_c", "oceanos", "gravidade", "atmosfera"]:
		if data.identidade.has(k):
			out[k] = data.identidade[k]
	out["relevo"] = float(ident("relevo"))
	out["umidade_extra"] = float(ident("umidade"))
	return out


## Resumo em uma linha para a interface.
func summary() -> String:
	var parts := []
	var cats: Dictionary = cfg().get("categorias", {})
	for c in categories():
		var f := density(c)
		if not is_equal_approx(f, 1.0) and not c in (cfg().get("sem_efeito", []) as Array):
			parts.append("%s ×%s" % [str(cats[c].rotulo).to_lower(), String.num(f, 2)])
	return "%s%s" % [str(data.get("nome", "Padrão")), (" — " + ", ".join(parts)) if not parts.is_empty() else ""]
