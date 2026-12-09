class_name WorldRegions
extends RefCounted
## Liga as regiões do universo vivo a lugares do Mundo Principal (Etapa 2; P-119). Cada região
## ganha um lugar habitado, escolhido pelo tipo (cidade para "cidade", aldeia para "ruínas"…) e pelo
## bioma, entre os mais próximos do centro do mundo; a escolha é gravada e não muda depois.

const PREFERE := {"cidade": ["cidade", "vila"], "ruinas": ["aldeia"], "geleira": ["aldeia", "vila"], "bosque": ["aldeia", "vila"],
	"deserto": ["aldeia", "vila"], "vulcanico": ["aldeia"]}
const BIOMA := {"geleira": ["geleira", "neve"], "bosque": ["floresta"], "deserto": ["deserto"], "ruinas": ["campo", "floresta"]}


static func assign(store: WorldStore, places: SettlementGenerator, regions: Array, center: Vector2 = Vector2.ZERO) -> Dictionary:
	var map: Dictionary = store.meta.get("regioes", {})
	var used := {}
	for rid in map:
		used[str(map[rid])] = true
	var missing := regions.filter(func(r: Dictionary) -> bool: return not map.has(str(r.get("id", ""))))
	if missing.is_empty():
		store.meta.regioes = map
		return map          # já ancoradas: nada a calcular
	var cands := places.near(center.x, center.y, 24000.0)
	var changed := false
	for r in regions:
		var rid := str(r.get("id", ""))
		if rid.is_empty() or map.has(rid):
			continue
		var bio := str(r.get("bioma", ""))
		var best := {}
		var best_score := INF
		for s in cands:
			if used.has(str(s.id)):
				continue
			var dist := Vector2(float(s.x) - center.x, float(s.z) - center.y).length()
			var sc := dist
			if str(s.tipo) in PREFERE.get(bio, []):
				sc *= 0.35
			if str(s.bioma) in BIOMA.get(bio, []):
				sc *= 0.5
			if sc < best_score:
				best_score = sc
				best = s
		if best.is_empty():
			continue
		map[rid] = str(best.id)
		used[str(best.id)] = true
		changed = true
	store.meta.regioes = map
	if changed:
		store.save_meta()
	return map
