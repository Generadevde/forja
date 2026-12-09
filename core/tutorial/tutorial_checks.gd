class_name TutorialChecks
extends RefCounted
## Verificação dos tutoriais (cap. 32, seção 37): pelo que EXISTE na biblioteca do usuário ou pelo
## que ACONTECEU numa partida (marcas que as telas registram). Nunca por "clicou no botão".

const PATH := "res://content/ajuda/tutoriais.json"


static var _cache: Array = []


static func all() -> Array:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				_cache = parsed.get("tutoriais", [])
	return _cache


static func find(id: String) -> Dictionary:
	for t in all():
		if str(t.get("id", "")) == id:
			return t
	return {}


## O passo está cumprido? reg: biblioteca; marks: marcas registradas nas partidas.
static func done(check: Dictionary, reg: ContentRegistry, marks: Dictionary) -> bool:
	if check.is_empty():
		return true
	match str(check.get("tipo", "")):
		"marca":
			return marks.has(str(check.get("marca", "")))
		"item_salvo":
			for d in reg.list("item"):
				if not reg.is_base(str(d.id)) and _item_has(d, check.get("com", [])):
					return true
		"entidade_salva":
			for d in reg.list("entidade"):
				if not reg.is_base(str(d.id)) and _entity_has(d, check.get("com", [])):
					return true
		"universo_seu":
			# Um universo feito por você (o de exemplos não conta).
			for d in reg.list("universo"):
				if not reg.is_base(str(d.id)):
					return true
		"transformacao_salva":
			for d in reg.list("item"):
				if not reg.is_base(str(d.id)):
					for p in d.get("poderes", []):
						if p.has("condicao"):
							return true
			for d in reg.list("entidade"):
				if reg.is_base(str(d.id)):
					continue
				for r in d.get("evolucao", {}).get("regras", []):
					for a in r.get("resultados", []):
						if str(a.get("acao", "")) in ["ganhar_poder", "transformar"]:
							return true
	return false


static func _item_has(d: Dictionary, wants: Array) -> bool:
	for w in wants:
		match str(w):
			"dano":
				if float(d.get("propriedades", {}).get("dano", {}).get("base", 0.0) if typeof(d.get("propriedades", {}).get("dano")) == TYPE_DICTIONARY else 0.0) <= 0.0:
					return false
			"poderes":
				if (d.get("poderes", []) as Array).is_empty():
					return false
			"energia_do_item":
				var ok := false
				for p in d.get("poderes", []):
					if str(p.get("energia", "item")) == "item":
						ok = true
				if not ok or not d.get("propriedades", {}).has("energia"):
					return false
			"recipiente":
				if not d.has("recipiente"):
					return false
			"costas":
				if not "costas" in d.get("equipavel", {}).get("regioes", []):
					return false
	return true


static func _entity_has(d: Dictionary, wants: Array) -> bool:
	var evo: Dictionary = d.get("evolucao", {})
	for w in wants:
		match str(w):
			"forca_evolui":
				var f: Dictionary = evo.get("propriedades", {}).get("forca", {})
				if f.is_empty() or bool(f.get("fixa", false)):
					return false
			"maestria":
				var any := false
				for pid in evo.get("maestria", {}):
					if not (evo.maestria[pid].get("aspectos", {}) as Dictionary).is_empty():
						any = true
				if not any:
					return false
			"adaptacao":
				var ok := false
				for r in evo.get("regras", []):
					if str(r.get("gatilho", "")) in ["ao_sobreviver", "ao_receber_dano"]:
						for a in r.get("resultados", []):
							if str(a.get("acao", "")) == "evoluir" and str(a.get("chave", "")).begins_with("resistencia"):
								ok = true
				if not ok:
					return false
			"vida":
				if (d.get("vida", {}).get("objetivos", []) as Array).is_empty():
					return false
	return true
