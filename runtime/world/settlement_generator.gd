class_name SettlementGenerator
extends RefCounted
## Assentamentos do Mundo Principal (Era dos Universos Vivos §08, Etapa 2). Determinísticos pela
## seed: o mundo é dividido em células de SITE metros; cada célula pode ter UM lugar habitado, num
## ponto plano, em terra, de preferência perto de rio ou costa. Tipo (aldeia, vila, cidade) pela
## qualidade do lugar e pela sorte; nome pela cultura da região; construções em volta de uma praça,
## em anéis, sem cair na água nem em encosta. Nada é guardado: o que muda (destruição, construção)
## vai para o WorldStore quando existir.

const SITE := 3072.0
const TIPOS := {
	"aldeia": {"rotulo": "aldeia", "casas": [6, 11], "raio": 70.0, "pop": [40, 140]},
	"vila": {"rotulo": "vila", "casas": [14, 26], "raio": 120.0, "pop": [300, 1100]},
	"cidade": {"rotulo": "cidade", "casas": [30, 48], "raio": 190.0, "pop": [2500, 9000]},
}
## Construções por tipo de lugar (peso). Medidas em metros: [largura, profundidade, altura].
const PREDIOS := {
	"casa": {"tam": [[6, 9], [6, 9], [3.2, 4.5]], "peso": {"aldeia": 10, "vila": 8, "cidade": 5}},
	"oficina": {"tam": [[8, 12], [7, 10], [4, 5.5]], "peso": {"aldeia": 1, "vila": 2, "cidade": 2}},
	"armazem": {"tam": [[10, 14], [8, 12], [5, 6]], "peso": {"aldeia": 0.5, "vila": 1, "cidade": 1.5}},
	"torre": {"tam": [[4, 5], [4, 5], [12, 18]], "peso": {"aldeia": 0.2, "vila": 0.6, "cidade": 1}},
	"templo": {"tam": [[10, 14], [14, 18], [8, 11]], "peso": {"aldeia": 0.3, "vila": 0.5, "cidade": 0.6}},
	"predio": {"tam": [[10, 16], [10, 16], [14, 30]], "peso": {"aldeia": 0, "vila": 0.3, "cidade": 3}},
}

var terrain: TerrainGenerator
var lib: ProcLibrary
var _cells := {}          # Vector2i -> lugar ({} = célula sem ninguém)
var _layouts := {}        # id do lugar -> [construções]
var names := {}           # id do lugar -> nome dado pelo universo (região ancorada nele)


func _init(t: TerrainGenerator, p_lib: ProcLibrary = null) -> void:
	terrain = t
	lib = p_lib if p_lib != null else ProcLibrary.shared()


func _cell_rng(i: int, j: int) -> ProcRng:
	return ProcRng.new(terrain.seed_value).sub("lugar:%d:%d" % [i, j])


## O lugar habitado da célula (ou vazio). Sempre o mesmo para a mesma seed.
func in_cell(i: int, j: int) -> Dictionary:
	var k := Vector2i(i, j)
	if _cells.has(k):
		return _cells[k]
	var out := {}
	var rng := _cell_rng(i, j)
	var cx := (i + 0.5) * SITE
	var cz := (j + 0.5) * SITE
	if WorldCoords.in_bounds(cx, cz, terrain.chunks_per_axis) and rng.chance(0.62):
		var best := {}
		var best_score := -INF
		for tries in 10:
			var px := cx + rng.range_f(-0.38, 0.38) * SITE
			var pz := cz + rng.range_f(-0.38, 0.38) * SITE
			var sc := site_score(px, pz)
			if sc > best_score:
				best_score = sc
				best = {"x": px, "z": pz}
		if best_score > 0.0:
			var kind := "aldeia"
			var roll := rng.f() + best_score * 0.25
			if roll > 1.05:
				kind = "cidade"
			elif roll > 0.62:
				kind = "vila"
			var t: Dictionary = TIPOS[kind]
			var cultures: Array = lib.section("culturas").keys()
			cultures.sort()
			var cult := str(cultures[absi(int(floor(cx / 20000.0)) * 7 + int(floor(cz / 20000.0)) * 13) % maxi(1, cultures.size())]) if not cultures.is_empty() else ""
			var nm := lib.name_for(rng.sub("nome"), cult)
			out = {"id": "lugar_%d_%d" % [i, j], "nome": nm, "tipo": kind, "cultura": cult,
				"x": float(best.x), "z": float(best.z), "y": terrain.surface_at(float(best.x), float(best.z)),
				"raio": float(t.raio), "populacao": rng.range_i(int(t.pop[0]), int(t.pop[1])),
				"bioma": terrain.biome_at(float(best.x), float(best.z))}
	if not out.is_empty() and names.has(str(out.id)):
		out.nome = str(names[out.id])
	_cells[k] = out
	return out


## O lugar passa a se chamar como a região do universo que mora nele.
func rename(id: String, nome: String) -> void:
	names[id] = nome
	var s := by_id(id)
	if not s.is_empty():
		s.nome = nome


## Bom lugar para morar: terra firme, plano, nem alto demais; rio ou costa por perto ajuda.
func site_score(x: float, z: float) -> float:
	var h := terrain.surface_at(x, z)
	if h < 3.0 or h > 220.0:
		return -1.0
	var worst := 0.0
	for d in [Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40), Vector2(28, 28), Vector2(-28, -28)]:
		worst = maxf(worst, absf(terrain.surface_at(x + d.x, z + d.y) - h))
	if worst > 9.0:
		return -1.0
	var b := terrain.biome_at(x, z, h)
	if b in ["neve", "vulcanico", "montanha", "pantano"]:
		return -1.0
	var water := 0.0
	for d in [Vector2(260, 0), Vector2(-260, 0), Vector2(0, 260), Vector2(0, -260)]:
		if terrain.surface_at(x + d.x, z + d.y) < 0.5:
			water = 0.6
	return 1.0 - worst / 9.0 + water + (0.2 if b in ["campo", "floresta", "praia"] else 0.0)


func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SITE), floori(z / SITE))


## Lugares cujo raio chega a menos de `r` metros de (x, z).
func near(x: float, z: float, r: float) -> Array:
	var out := []
	var c := cell_of(x, z)
	var span := int(ceil((r + 200.0) / SITE))
	for j in range(c.y - span, c.y + span + 1):
		for i in range(c.x - span, c.x + span + 1):
			var s := in_cell(i, j)
			if s.is_empty():
				continue
			if Vector2(float(s.x) - x, float(s.z) - z).length() <= r + float(s.raio):
				out.append(s)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(float(a.x) - x, float(a.z) - z).length() < Vector2(float(b.x) - x, float(b.z) - z).length())
	return out


## Todos os lugares do mundo (para o mapa macro). Barato: uma amostra por célula.
func all() -> Array:
	var out := []
	var n := int(ceil(terrain.world_size_m() / SITE))
	var lo := -n / 2
	for j in range(lo, lo + n):
		for i in range(lo, lo + n):
			var s := in_cell(i, j)
			if not s.is_empty():
				out.append(s)
	return out


func by_id(id: String) -> Dictionary:
	var p := id.split("_")
	if p.size() != 3:
		return {}
	return in_cell(int(p[1]), int(p[2]))


# ------------------------------------------------------------------ construções

## Construções do lugar, em anéis em volta da praça. Determinístico; cada uma com posição global,
## tamanho, rotação e altura da base (o ponto mais baixo do terreno sob ela).
func layout(s: Dictionary) -> Array:
	var id := str(s.id)
	if _layouts.has(id):
		return _layouts[id]
	var rng := ProcRng.new(terrain.seed_value).sub("planta:" + id)
	var t: Dictionary = TIPOS[str(s.tipo)]
	var want := rng.range_i(int(t.casas[0]), int(t.casas[1]))
	var out := []
	var cx := float(s.x)
	var cz := float(s.z)
	var weights := {}
	for k in PREDIOS:
		weights[k] = float(PREDIOS[k].peso.get(str(s.tipo), 0.0))
	var ring := 0
	var tries := 0
	while out.size() < want and tries < want * 12:
		tries += 1
		ring = 1 + out.size() / 7
		var r := 16.0 + ring * 15.0 + rng.range_f(-3.0, 3.0)
		if r > float(s.raio):
			break
		var a := rng.range_f(0.0, TAU)
		var px := cx + cos(a) * r
		var pz := cz + sin(a) * r
		var kind := str(rng.weighted(weights))
		var dims: Array = PREDIOS[kind].tam
		var w := rng.range_f(float(dims[0][0]), float(dims[0][1]))
		var d := rng.range_f(float(dims[1][0]), float(dims[1][1]))
		var h := rng.range_f(float(dims[2][0]), float(dims[2][1]))
		var rot := a + PI * 0.5   # de frente para a praça
		var foot := Vector2(w, d).length() * 0.5
		var clash := false
		for o in out:
			if Vector2(px - float(o.x), pz - float(o.z)).length() < foot + float(o.raio) + 3.0:
				clash = true
				break
		if clash:
			continue
		var lo := INF
		var hi := -INF
		for q: Vector2 in [Vector2(-w, -d), Vector2(w, -d), Vector2(-w, d), Vector2(w, d), Vector2.ZERO]:
			var qq: Vector2 = (q * 0.5).rotated(-rot)
			var hh := terrain.surface_at(px + qq.x, pz + qq.y)
			lo = minf(lo, hh)
			hi = maxf(hi, hh)
		if lo < 0.8 or hi - lo > 4.0:
			continue
		out.append({"id": "%s_p%d" % [id, out.size()], "tipo": kind, "x": px, "z": pz, "base": lo, "topo_terreno": hi,
			"tam": [snappedf(w, 0.1), snappedf(d, 0.1), snappedf(h, 0.1)], "rot": rot, "raio": foot})
	_layouts[id] = out
	return out


## Construções que caem dentro do chunk (pelo centro).
func buildings_in_chunk(c: Vector2i) -> Array:
	var out := []
	var cx := (c.x + 0.5) * WorldCoords.CHUNK
	var cz := (c.y + 0.5) * WorldCoords.CHUNK
	for s in near(cx, cz, WorldCoords.CHUNK * 0.75):
		for b in layout(s):
			if WorldCoords.chunk_of(float(b.x), float(b.z)) == c:
				out.append(b)
	return out
