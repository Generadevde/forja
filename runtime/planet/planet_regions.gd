class_name PlanetRegions
extends RefCounted
## Liga as regiões do universo vivo a lugares do PLANETA (Projeto Júpiter, etapa 4; o mesmo papel
## do WorldRegions no mundo plano). Cada região ganha um lugar habitado perto do começo do mundo,
## escolhido pelo tipo e pelo bioma; quem pede um bioma que não existe por perto (geleira, deserto)
## vai para o lugar mais próximo com aquele bioma, em qualquer ponto do planeta — às vezes em outro
## continente. A escolha é gravada (com o lugar inteiro) e não muda depois.

const NEAR_M := 24000.0


static func assign(store: WorldStore, places: PlanetPlaces, regions: Array, center: PackedFloat64Array) -> Dictionary:
	var map: Dictionary = store.meta.get("regioes_planeta", {})
	var used := {}
	for rid in map:
		used[str(map[rid].get("id", ""))] = true
	var missing := regions.filter(func(r: Dictionary) -> bool: return not map.has(str(r.get("id", ""))))
	if missing.is_empty():
		store.meta.regioes_planeta = map
		return map
	var cands := places.near(center, NEAR_M)
	var R := places.spec.radius()
	var changed := false
	for r in regions:
		var rid := str(r.get("id", ""))
		if rid.is_empty() or map.has(rid):
			continue
		var bio := str(r.get("bioma", ""))
		var want_biome: Array = WorldRegions.BIOMA.get(bio, [])
		var pool := cands.filter(func(s: Dictionary) -> bool: return not used.has(str(s.id)))
		if not want_biome.is_empty():
			pool = pool.filter(func(s: Dictionary) -> bool: return str(s.bioma) in want_biome)
		var best := {}
		var best_score := INF
		for s in pool:
			var sc := PlanetMath.angle(PlanetMath.of(s.dir), center) * R
			if str(s.tipo) in WorldRegions.PREFERE.get(bio, []):
				sc *= 0.35
			if sc < best_score:
				best_score = sc
				best = s
		if best.is_empty() and not want_biome.is_empty():
			var far := places.nearest_with_biome(center, want_biome)
			if not far.is_empty() and not used.has(str(far.id)):
				best = far
		if best.is_empty():
			continue
		var anchored: Dictionary = best.duplicate(true)
		anchored.nome = str(r.get("nome", anchored.nome))
		anchored.nome_lugar = str(best.nome)
		map[rid] = anchored
		used[str(best.id)] = true
		changed = true
	store.meta.regioes_planeta = map
	if changed:
		store.save_meta()
	return map
