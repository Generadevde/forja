class_name WorldPoints
extends RefCounted
## Pontos de interesse do mundo (pedido de mundos, seções 6, 9, 10 e 11): o que há para achar
## entre um lugar habitado e outro. Quatro escalas (pequeno, médio, grande, extraordinário), cada
## uma numa malha própria de células; cada célula pode ter UM ponto, sempre o mesmo para a mesma
## seed (nada é guardado, nada aparece "na frente do jogador": já estava lá).
## O que nasce depende do bioma, do caráter da região, da densidade de cada categoria (pontos de
## interesse, recursos, anomalias, decoração) e da ZONA DE INFLUÊNCIA dos lugares habitados:
## fazendas, moinhos, torres e marcos nascem em volta de vilas e cidades e rareiam com a
## distância; ruínas, acampamentos e monólitos nascem longe delas.
## Tipos e números: `content/procgen/pontos.json`; a forma de cada um: `composicoes.json`.

const ESCALAS := ["pequeno", "medio", "grande", "extraordinario"]

var terrain: PlanetTerrain
var spec: PlanetSpec
var places: PlanetPlaces
var _lv := {}
var _area := {}          # escala -> área real da célula ÷ área pedida
var _cells := {}
var _infl := {}
var _coarse := {}         # célula grande -> lugares a até ~11 km
var _types := {}         # escala -> [ids em ordem]
var hidden := {}         # id -> true: pontos escondidos pela análise de qualidade (mundo.json, `pontos_ocultos`)


static func cfg() -> Dictionary:
	return ProcLibrary.shared().section("pontos")


func _init(t: PlanetTerrain, p_places: PlanetPlaces = null) -> void:
	terrain = t
	spec = t.spec
	places = p_places if p_places != null else PlanetPlaces.new(t)
	var arc := spec.radius() * PI * 0.5
	var es: Dictionary = cfg().get("escalas", {})
	for e in ESCALAS:
		var want := float(es.get(e, {}).get("celula_m", 500.0))
		var lv := clampi(roundi(log(arc / want) / log(2.0)), 3, PlanetQuadtree.MAX_NIVEL - 1)
		_lv[e] = lv
		var real := arc / pow(2.0, float(lv))
		_area[e] = (real * real) / (want * want)
		_types[e] = []
	var ts: Dictionary = cfg().get("tipos", {})
	var ids: Array = ts.keys()
	ids.sort()
	for id in ids:
		var e2 := str(ts[id].get("escala", "pequeno"))
		if _types.has(e2):
			(_types[e2] as Array).append(str(id))


func scale_cfg(e: String) -> Dictionary:
	return cfg().get("escalas", {}).get(e, {})


## A zona de influência neste ponto: {forca 0..1, lugar, tipo, dentro (em cima do lugar)}.
## Calculada por célula média (o resultado vale para a célula toda).
func influence_at(d: PackedFloat64Array) -> Dictionary:
	var nd := PlanetQuadtree.node_at(d, int(_lv.medio))
	var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	if _infl.has(k):
		return _infl[k]
	var c := PlanetQuadtree.center_dir(nd)
	var R := spec.radius()
	var ic: Dictionary = cfg().get("influencia", {})
	var best := {"forca": 0.0, "lugar": "", "tipo": "", "dentro": false, "dir": [], "pe": 0.0}
	# Os lugares a até 9,5 km, tirados da lista da célula grande (uma busca por célula grande, não
	# uma por célula média), na mesma ordem de distância que a busca direta daria.
	var cand := []
	for pl0 in _coarse_places(d):
		var dd := PlanetMath.angle(PlanetMath.of(pl0.dir), c) * R
		if dd <= 9500.0:
			cand.append([dd, pl0])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for cp in cand:
		var pl: Dictionary = cp[1]
		var reach := float(ic.get(str(pl.tipo), 700.0))
		var foot := float(CityPlan.PERFIS.get(str(pl.tipo), CityPlan.PERFIS.cidade).raio) * 1.15
		var dist := PlanetMath.angle(PlanetMath.of(pl.dir), c) * R
		if dist < foot:
			best = {"forca": 1.0, "lugar": str(pl.nome), "tipo": str(pl.tipo), "dentro": true, "dir": pl.dir, "pe": foot}
			break
		var f := clampf(1.0 - (dist - foot) / reach, 0.0, 1.0)
		if f > float(best.forca):
			best = {"forca": f, "lugar": str(pl.nome), "tipo": str(pl.tipo), "dentro": false, "dir": pl.dir, "pe": foot}
	if _infl.size() > 40000:
		_infl.clear()
	_infl[k] = best
	return best


## Lugares a até ~11 km do centro da célula grande que contém `d` (memória por célula grande).
func _coarse_places(d: PackedFloat64Array) -> Array:
	var nd := PlanetQuadtree.node_at(d, int(_lv.grande))
	var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	if _coarse.has(k):
		return _coarse[k]
	var reach := 9500.0 + PlanetQuadtree.edge_m(spec, nd) * 0.75
	var list := places.near(PlanetQuadtree.center_dir(nd), reach, 1200)
	if _coarse.size() > 4000:
		_coarse.clear()
	_coarse[k] = list
	return list


## O peso de cada tipo desta escala neste ponto: [[id, peso sem densidade, peso com densidade]].
func _weights(e: String, d: PackedFloat64Array, bioma: String, inf: Dictionary) -> Array:
	var ts: Dictionary = cfg().get("tipos", {})
	var ic: Dictionary = cfg().get("influencia", {})
	var car := str(terrain.hierarchy.region_of(d).carater) if terrain.profile.varied() else ""
	var f := float(inf.forca)
	var out := []
	for id in _types[e]:
		var tp: Dictionary = ts[id]
		var bs: Array = tp.get("biomas", [])
		if not bs.is_empty() and not bioma in bs:
			continue
		var w := float(tp.get("peso", 1.0))
		if not car.is_empty():
			w *= float(tp.get("carater", {}).get(car, 1.0))
		match str(tp.get("influencia", "")):
			"dentro":
				w *= lerpf(float(ic.get("dentro_fora_do_alcance", 0.04)), 1.0, f)
			"fora":
				w *= lerpf(1.0, float(ic.get("fora_no_centro", 0.15)), f)
		if w > 0.0:
			out.append([id, w, w * terrain.density_at(d, str(tp.get("categoria", "pontos_interesse")))])
	return out


## O ponto da célula (ou vazio). Sempre o mesmo para a mesma seed e o mesmo perfil.
func in_cell(nd: Dictionary, e: String) -> Dictionary:
	var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	var ck := "%s%d" % [e[0], k]
	if _cells.has(ck):
		return _cells[ck]
	var out := {}
	var rng := ProcRng.new(terrain.seed_value).sub("ponto:%s:%d" % [e, k])
	var b := PlanetQuadtree.bounds(nd)
	var d := PlanetMath.face_to_dir(int(nd.face), lerpf(b[0], b[2], rng.range_f(0.1, 0.9)), lerpf(b[1], b[3], rng.range_f(0.1, 0.9)))
	var roll := rng.f()
	var pick := rng.f()
	var sd := rng.range_i(1, 2000000000)
	var h := terrain.height_dir(d)
	var under := false
	if h >= 1.5 and terrain.water != null and not terrain.water.is_empty():
		var wl := terrain.water.level_at(d, h)
		under = not is_nan(wl) and wl > h            # dentro de um lago ou rio do criador
	if h >= 1.5 and not under:
		var inf := influence_at(d)
		# Em cima de um lugar habitado não nasce nada (a conta é do ponto, não só da célula).
		var on_place: bool = bool(inf.dentro) or (not (inf.dir as Array).is_empty() and PlanetMath.angle(PlanetMath.of(inf.dir), d) * spec.radius() < float(inf.pe))
		if not on_place and _flat_enough(d, h, e):
			var bioma := terrain.gen.biome(d, h)
			var ws := _weights(e, d, bioma, inf)
			var sum := 0.0
			var sum_d := 0.0
			for w in ws:
				sum += float(w[1])
				sum_d += float(w[2])
			var base := float(scale_cfg(e).get("chance", 0.5)) * float(_area[e])
			if sum > 0.0 and sum_d > 0.0 and roll < base * minf(sum_d / sum, 2.5) * minf(sum / _full_weight(e), 1.0):
				var acc := pick * sum_d
				var tid := str(ws[ws.size() - 1][0])
				for w2 in ws:
					acc -= float(w2[2])
					if acc <= 0.0:
						tid = str(w2[0])
						break
				var tp: Dictionary = cfg().tipos[tid]
				out = {"id": "pt_%s" % ck, "tipo": tid, "rotulo": str(tp.get("rotulo", tid)), "escala": e, "categoria": str(tp.get("categoria", "pontos_interesse")),
					"dir": PlanetMath.to_array(d), "altura": h, "bioma": bioma, "composicao": str(tp.get("composicao", "")), "semente": sd,
					"raio": WorldCompositions.extent(str(tp.get("composicao", ""))), "perto_de": str(inf.lugar) if float(inf.forca) > 0.0 else ""}
	if not out.is_empty() and hidden.has(str(out.id)):
		out = {}
	if _cells.size() > 120000:
		_cells.clear()
	_cells[ck] = out
	return out


## A soma dos pesos de todos os tipos da escala (referência: onde poucos tipos cabem — um bioma
## pobre, o centro de uma região habitada — nasce menos coisa, em vez de sempre a mesma).
func _full_weight(e: String) -> float:
	var ts: Dictionary = cfg().get("tipos", {})
	var s := 0.0
	for id in _types[e]:
		s += float(ts[id].get("peso", 1.0))
	return maxf(s * 0.45, 0.001)


func _flat_enough(d: PackedFloat64Array, h: float, e: String) -> bool:
	if e == "pequeno":
		return true
	var reach := 14.0 if e == "medio" else 30.0
	var limit := 5.0 if e == "medio" else 12.0
	var e1 := PlanetMath.normalized(PlanetMath.cross(d, PlanetMath.perpendicular(d)))
	var e2 := PlanetMath.cross(d, e1)
	var k := reach / spec.radius()
	for o in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
		var q := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, float(o[0]) * k), e2, float(o[1]) * k))
		var hq := terrain.height_dir(q)
		if absf(hq - h) > limit or hq < 0.5:
			return false
	return true


## Pontos a até `r` metros de uma direção, do mais perto ao mais longe. `escalas` vazio = todas.
func near(d: PackedFloat64Array, r: float, escalas: Array = [], max_cells: int = 6000) -> Array:
	var out := []
	var R := spec.radius()
	for e in (escalas if not escalas.is_empty() else ESCALAS):
		var lv := int(_lv[e])
		var start := PlanetQuadtree.node_at(d, lv)
		var seen := {PlanetQuadtree.key(int(start.face), lv, int(start.x), int(start.y)): true}
		var queue := [start]
		var qi := 0
		while qi < queue.size() and seen.size() <= max_cells:
			var nd: Dictionary = queue[qi]
			qi += 1
			if PlanetMath.angle(PlanetQuadtree.center_dir(nd), d) * R > r + PlanetQuadtree.edge_m(spec, nd):
				continue
			var p := in_cell(nd, e)
			if not p.is_empty() and PlanetMath.angle(PlanetMath.of(p.dir), d) * R <= r:
				out.append(p)
			for k in 4:
				var nb := PlanetQuadtree.neighbor(nd, k)
				var key := PlanetQuadtree.key(int(nb.face), int(nb.nivel), int(nb.x), int(nb.y))
				if not seen.has(key):
					seen[key] = true
					queue.append(nb)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return PlanetMath.angle(PlanetMath.of(a.dir), d) < PlanetMath.angle(PlanetMath.of(b.dir), d))
	return out


func by_id(id: String) -> Dictionary:
	for ck in _cells:
		if not (_cells[ck] as Dictionary).is_empty() and str(_cells[ck].id) == id:
			return _cells[ck]
	return {}


## Ritmo de exploração (seção 10): andando em linha reta a partir de `d0`, de quantos em quantos
## segundos algo novo entra na vista. Devolve {pequeno: [s…], medio: [s…], grande: [s…]} (os
## lugares habitados contam como achados grandes) e a mediana de cada um.
func travel_rhythm(d0: PackedFloat64Array, heading: float, dist_m: float, speed: float = 0.0) -> Dictionary:
	var v := speed if speed > 0.0 else float(cfg().get("ritmo", {}).get("velocidade_m_s", 5.0))
	var fr := LocalFrame.at_global(spec, d0)
	var dir := Vector3(sin(heading), 0.0, cos(heading))
	var side := Vector3(dir.z, 0.0, -dir.x)
	var seen := {"pequeno": [], "medio": [], "grande": []}
	var done := {}
	var seg := 1000.0
	var s := 0.0
	while s < dist_m:
		var c := PlanetMath.normalized(fr.to_global(dir * (s + seg * 0.5)))
		var found := []
		for e in ["pequeno", "medio", "grande"]:
			var ver := float(scale_cfg(e).get("ver_m", 100.0))
			for p in near(c, seg * 0.5 + ver, [e]):
				found.append([str(p.id), e, PlanetMath.of(p.dir), ver])
		var ver_g := float(scale_cfg("grande").get("ver_m", 700.0))
		for pl in places.near(c, seg * 0.5 + ver_g, 400):
			found.append([str(pl.id), "grande", PlanetMath.of(pl.dir), ver_g])
		for f in found:
			if done.has(f[0]):
				continue
			var lp := fr.to_local(PlanetMath.scale(f[2], spec.radius()))
			var along := lp.dot(dir)
			var across := absf(lp.dot(side))
			var ver2: float = f[3]
			if across >= ver2:
				continue
			var at := along - sqrt(ver2 * ver2 - across * across)
			if at < 0.0 or at > dist_m:
				continue
			done[f[0]] = true
			(seen[f[1]] as Array).append(at)
		s += seg
	var out := {}
	for e2 in seen:
		var arr: Array = seen[e2]
		arr.sort()
		var gaps := []
		for i in range(1, arr.size()):
			gaps.append((float(arr[i]) - float(arr[i - 1])) / v)
		gaps.sort()
		out[e2] = {"achados": arr.size(), "intervalos_s": gaps, "mediana_s": float(gaps[gaps.size() / 2]) if not gaps.is_empty() else -1.0}
	return out
