class_name GeneratedContent
extends RefCounted
## Converte conteúdo gerado em itens normais da biblioteca (editáveis na Forja,
## reutilizáveis em outros universos). Poderes embutidos viram definições próprias.


static func save_entity(reg: ContentRegistry, gen: Dictionary) -> Dictionary:
	var e := gen.duplicate(true)
	var power_ids := []
	for p in e.get("poderes", []):
		if typeof(p) == TYPE_DICTIONARY:
			var pd: Dictionary = p.duplicate(true)
			pd.id = ForjaUUID.v4()
			pd.tags = _tags(pd, "gerado")
			pd.origem = "gerado"
			var rp := reg.save_def(pd)
			if not rp.ok:
				return {"ok": false, "erro": "poder: %s" % rp.erro}
			power_ids.append(pd.id)
		else:
			power_ids.append(p)
	e.poderes = power_ids
	e.id = ForjaUUID.v4()
	e.canon = "gerado_salvo"
	e.tags = _tags(e, "gerado")
	e.origem = str(gen.get("origem", "gerado")) if str(gen.get("origem", "")) in ["gerado", "populacao"] else "gerado"
	var now := DefTypes.now_iso()
	e.criado_em = now
	e.atualizado_em = now
	var r := reg.save_def(e)
	if not r.ok:
		return {"ok": false, "erro": r.erro}
	return {"ok": true, "entidade_id": e.id, "poderes": power_ids}


static func save_power(reg: ContentRegistry, gen: Dictionary) -> Dictionary:
	var pd := gen.duplicate(true)
	pd.id = ForjaUUID.v4()
	if not pd.has("origem"):
		pd.origem = "gerado"
	var r := reg.save_def(pd)
	return {"ok": r.ok, "erro": r.get("erro", ""), "poder_id": pd.id}


## Encontros salvos (seed + opções) para jogar de novo depois.
static func save_encounter_seed(enc: Dictionary) -> void:
	var path := "user://forja/encontros_salvos.json"
	var r := AtomicFile.read_json(path)
	var list: Array = r.data if r.ok and typeof(r.data) == TYPE_ARRAY else []
	list.append({"seed": enc.seed, "titulo": enc.titulo, "opcoes": enc.get("opcoes", {}), "salvo_em": DefTypes.now_iso()})
	AtomicFile.write_json(path, list)


static func _tags(d: Dictionary, extra: String) -> Array:
	var t: Array = d.get("tags", []).duplicate()
	if not extra in t:
		t.append(extra)
	return t
