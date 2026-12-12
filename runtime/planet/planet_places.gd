class_name PlanetPlaces
extends RefCounted
## Lugares habitados no PLANETA (Projeto Júpiter, etapa 4; mesma ideia do SettlementGenerator do
## mundo plano). O planeta é dividido nas células de um nível da quadtree (~3 km de lado); cada
## célula pode ter UM lugar, num ponto plano em terra firme, de preferência perto da água. Tudo é
## determinístico pela seed: nada é guardado, a não ser o lugar onde o universo ancora uma região
## (`PlanetRegions`).

const SITE_M := 3000.0
## Os do mundo plano e, só no planeta, a metrópole (anexo II §47, Júpiter §200): uma cidade
## grande em lugar bom vira metrópole por um sorteio próprio (os outros lugares não mudam).
const TIPOS := {
	"aldeia": SettlementGenerator.TIPOS.aldeia, "vila": SettlementGenerator.TIPOS.vila, "cidade": SettlementGenerator.TIPOS.cidade,
	"metropole": {"rotulo": "metrópole", "casas": [0, 0], "raio": 3000.0, "pop": [250000, 3200000]},
}
const SEM_LUGAR := ["neve", "vulcanico", "montanha", "pantano", "oceano"]   # ninguém mora aí

var terrain: PlanetTerrain
var spec: PlanetSpec
var lib: ProcLibrary
const NIVEL := 15
var level := NIVEL
var _cells := {}          # chave da célula -> lugar ({} = célula sem ninguém)
var _fixed := {}          # chave da célula -> lugar ancorado por uma região do universo (nunca some)


func _init(t: PlanetTerrain, p_lib: ProcLibrary = null) -> void:
	terrain = t
	spec = t.spec
	lib = p_lib if p_lib != null else ProcLibrary.shared()
	var face_arc := spec.radius() * PI * 0.5
	level = clampi(roundi(log(face_arc / SITE_M) / log(2.0)), 4, PlanetQuadtree.MAX_NIVEL - 2)


## Lugares que o universo ancorou (`regioes_planeta`): continuam existindo, com o tipo e a gente
## que tinham, mesmo que o perfil do mundo mude e a geração não os criasse mais.
func set_fixed(anchored: Dictionary) -> void:
	_fixed = {}
	for rid in anchored:
		var pl: Dictionary = anchored[rid]
		var id := str(pl.get("id", ""))
		if not id.begins_with("pl_") or not pl.has("dir"):
			continue
		var d: Dictionary = pl.duplicate(true)
		if d.has("nome_lugar"):
			d.nome = str(d.nome_lugar)
			d.erase("nome_lugar")
		_fixed[int(id.substr(3))] = d
	_cells.clear()


## Esquece o que já foi gerado (uma cidade nova do criador muda as células).
func clear_cache() -> void:
	_cells.clear()


## A chave da célula de lugar que contém a direção.
static func cell_key(d: PackedFloat64Array) -> int:
	var nd := PlanetQuadtree.node_at(d, NIVEL)
	return PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))


## O lugar da célula (ou vazio). Sempre o mesmo para a mesma seed.
func in_cell(nd: Dictionary) -> Dictionary:
	var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
	if _cells.has(k):
		return _cells[k]
	# Cidade desenhada pelo criador (CN-06) vale mais que a geração e que o lugar ancorado.
	if terrain.custom_places.has(k):
		_cells[k] = terrain.custom_places[k]
		return _cells[k]
	var made := _generate(nd, k)
	# Lugar ancorado: vale o que a geração dá enquanto for o mesmo lugar; senão, o que foi gravado.
	if _fixed.has(k) and (made.is_empty() or str(made.tipo) != str(_fixed[k].get("tipo", "")) or bool(_fixed[k].get("movido", false))):
		made = _fixed[k]
	_cells[k] = made
	return made


func _generate(nd: Dictionary, k: int) -> Dictionary:
	var out := {}
	var rng := ProcRng.new(terrain.seed_value).sub("plugar:%d" % k)
	# Densidade de construções e de habitantes deste ponto (perfil do mundo × região); 1 = de sempre.
	var c0 := PlanetQuadtree.center_dir(nd)
	var dens := terrain.density_at(c0, "construcoes")
	var hab := terrain.density_at(c0, "habitantes")
	if dens > 0.0 and rng.chance(clampf(0.62 * dens, 0.0, 0.97)):
		var b := PlanetQuadtree.bounds(nd)
		var best := PackedFloat64Array()
		var best_score := -INF
		var best_h := 0.0
		for tries in 6:
			var s := lerpf(b[0], b[2], rng.range_f(0.12, 0.88))
			var t := lerpf(b[1], b[3], rng.range_f(0.12, 0.88))
			var d := PlanetMath.face_to_dir(int(nd.face), s, t)
			var r := site_score(d)
			if float(r.score) > best_score:
				best_score = float(r.score)
				best = d
				best_h = float(r.h)
		if best_score > 0.0:
			var kind := "aldeia"
			var roll := rng.f() + best_score * 0.25 + clampf((dens - 1.0) * 0.18, -0.4, 0.3)
			if roll > 1.05:
				kind = "cidade"
			elif roll > 0.62:
				kind = "vila"
			if kind == "cidade" and rng.sub("metropole").chance(0.06 + (0.06 if best_score > 1.2 else 0.0)):
				kind = "metropole"
			var tp: Dictionary = TIPOS[kind]
			var cultures: Array = lib.section("culturas").keys()
			cultures.sort()
			var coarse := PlanetQuadtree.node_at(best, maxi(level - 3, 1))
			var cult := str(cultures[absi(int(coarse.x) * 7 + int(coarse.y) * 13 + int(coarse.face) * 31) % cultures.size()]) if not cultures.is_empty() else ""
			var coord := PlanetCoord.from_global(spec, PlanetMath.scale(best, spec.radius() + best_h))
			out = {"id": "pl_%d" % k, "nome": lib.name_for(rng.sub("nome"), cult), "tipo": kind, "cultura": cult,
				"dir": PlanetMath.to_array(best), "planeta": coord.to_dict(), "altura": best_h,
				"raio": float(tp.raio), "populacao": maxi(int(round(float(rng.range_i(int(tp.pop[0]), int(tp.pop[1]))) * hab)), 1),
				"bioma": terrain.gen.biome(best, best_h)}
	return out


## Bom lugar para morar: terra firme, plano, nem alto demais; água por perto ajuda.
func site_score(d: PackedFloat64Array) -> Dictionary:
	var h := terrain.height_dir(d)
	if h < 3.0 or h > 2600.0:
		return {"score": -1.0, "h": h}
	var e1 := PlanetMath.normalized(PlanetMath.cross(d, PlanetMath.perpendicular(d)))
	var e2 := PlanetMath.cross(d, e1)
	var k := 40.0 / spec.radius()
	var worst := 0.0
	for o in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
		var q := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, float(o[0]) * k), e2, float(o[1]) * k))
		worst = maxf(worst, absf(terrain.height_dir(q) - h))
	if worst > 9.0:
		return {"score": -1.0, "h": h}
	var b := terrain.gen.biome(d, h)
	if b in SEM_LUGAR:
		return {"score": -1.0, "h": h}
	var water := 0.0
	var kw := 260.0 / spec.radius()
	for o2 in [[1.0, 0.0], [0.0, 1.0]]:
		var w := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, float(o2[0]) * kw), e2, float(o2[1]) * kw))
		if terrain.gen.elevation(w) < 0.5:
			water = 0.6
	return {"score": 1.0 - worst / 9.0 + water + (0.2 if b in ["campo", "floresta", "praia"] else 0.0), "h": h}


## Lugares a até `r` metros de uma direção (busca pelas células vizinhas), do mais perto ao mais longe.
func near(d: PackedFloat64Array, r: float, max_cells: int = 900) -> Array:
	var out := []
	var start := PlanetQuadtree.node_at(d, level)
	var seen := {}
	var queue := [start]
	seen[PlanetQuadtree.key(int(start.face), level, int(start.x), int(start.y))] = true
	var R := spec.radius()
	while not queue.is_empty() and seen.size() <= max_cells:
		var nd: Dictionary = queue.pop_front()
		var c := PlanetQuadtree.center_dir(nd)
		var edge := PlanetQuadtree.edge_m(spec, nd)
		if PlanetMath.angle(c, d) * R > r + edge:
			continue
		var s := in_cell(nd)
		if not s.is_empty() and PlanetMath.angle(PlanetMath.of(s.dir), d) * R <= r:
			out.append(s)
		for k in 4:
			var nb := PlanetQuadtree.neighbor(nd, k)
			var key := PlanetQuadtree.key(int(nb.face), int(nb.nivel), int(nb.x), int(nb.y))
			if not seen.has(key):
				seen[key] = true
				queue.append(nb)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return PlanetMath.angle(PlanetMath.of(a.dir), d) < PlanetMath.angle(PlanetMath.of(b.dir), d))
	return out


## O lugar mais perto de `d` cujo bioma está em `biomas`, procurando no planeta inteiro (primeiro
## pela geografia macro, que é barata; depois o lugar de verdade em volta do ponto achado).
func nearest_with_biome(d: PackedFloat64Array, biomas: Array, samples: int = 6000) -> Dictionary:
	biomas = biomas.filter(func(b: String) -> bool: return not b in SEM_LUGAR)
	if biomas.is_empty():
		return {}
	var cands := []
	for k in samples:
		var q := PlanetGenerator.fibonacci_dir(k, samples)
		var e := terrain.gen.elevation(q)
		if e < 3.0:
			continue
		if terrain.gen.biome(q, e) in biomas:
			cands.append([PlanetMath.angle(q, d), q])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for c in cands.slice(0, 16):
		for s in near(c[1], 40000.0, 400):
			if str(s.bioma) in biomas:
				return s
	return {}


func by_id(id: String) -> Dictionary:
	if not id.begins_with("pl_"):
		return {}
	var nd := PlanetQuadtree.unkey(int(id.substr(3)))
	return in_cell(nd)
