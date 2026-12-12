class_name PlanetTerrain
extends RefCounted
## Superfície do planeta em metros (Anexo VI, §197, §202, §206; etapa 3 do Projeto Júpiter).
##
## Altura = geografia macro do `PlanetGenerator` (interpolada numa rede fixa de 4×4 por chunk:
## os chunks vizinhos usam os MESMOS pontos na borda) + detalhe local em precisão dupla
## (`PreciseNoise`: colinas, pedras, cristas nas montanhas) + alterações persistentes
## (crateras, aterros) guardadas por chave de chunk.
##
## As grades de chunk são uniformes em (s, t) da face: o ponto da borda é o mesmo para os dois
## chunks que a dividem — inclusive entre faces (o parâmetro equiangular coincide na aresta).

const SUB := 4                     # pontos da rede macro por aresta de chunk
const PHYS_RES := 32               # grade física (≈ 8 m)
const MACRO_CACHE_MAX := 400000

var spec: PlanetSpec
var gen: PlanetGenerator
var noise: PreciseNoise
var seed_value := 1
var edits: Dictionary = {}         # chave do chunk -> [alteração]
var profile: WorldProfile          # identidade e densidades do mundo (padrão = geração de sempre)
var hierarchy: WorldHierarchy      # continente → região → sub-região
var tint_veg: Variant = null       # Color quando o mundo tem cor própria de vegetação
var tint_ground: Variant = null    # idem para o chão nu
var _macro: Dictionary = {}
var _mutex := Mutex.new()


func _init(p_spec: PlanetSpec, p_seed: int = 1) -> void:
	spec = p_spec
	seed_value = p_seed
	gen = PlanetGenerator.new(spec, p_seed)
	noise = PreciseNoise.new(p_seed * 7 + 3)
	profile = WorldProfile.new()
	hierarchy = WorldHierarchy.new(self)


## Troca o perfil (identidade e densidades). A geografia (relevo, clima) vem do `spec`, que o
## `WorldStore` monta com o mesmo perfil.
func set_profile(p: WorldProfile) -> void:
	profile = p
	var cv := str(p.ident("cor_vegetacao"))
	var cg := str(p.ident("cor_chao"))
	tint_veg = Color(cv) if cv.is_valid_html_color() else null
	tint_ground = Color(cg) if cg.is_valid_html_color() else null


## Quanto de uma categoria (vegetação, construções, criaturas…) existe NESTE ponto: o fator do
## mundo × o da região e da sub-região. 1 = como sempre foi; 0 = vazio de propósito.
func density_at(d: PackedFloat64Array, cat: String) -> float:
	var f := profile.density(cat)
	if f <= 0.0:
		return 0.0
	return clampf(f * hierarchy.modifier(d, cat), 0.0, WorldProfile.MAX_FATOR * 2.0)


func n() -> int:
	return spec.chunks_per_face_edge()


## Limites do chunk em (s, t): [s0, t0, s1, t1] (as bordas são a mesma conta para os vizinhos).
func chunk_bounds(i: int, j: int) -> PackedFloat64Array:
	var nn := float(n())
	return PackedFloat64Array([-1.0 + 2.0 * i / nn, -1.0 + 2.0 * j / nn, -1.0 + 2.0 * (i + 1) / nn, -1.0 + 2.0 * (j + 1) / nn])


## Coordenada do vértice k de `res` entre a e b — exatamente a ou b nas bordas.
static func lerp_edge(a: float, b: float, k: int, res: int) -> float:
	if k == 0:
		return a
	if k == res:
		return b
	return a + (b - a) * float(k) / float(res)


# ------------------------------------------------------------------ macro (rede fixa)

func _lattice(f: int, a: int, b: int) -> float:
	var m := n() * SUB
	var key := (f * (m + 1) + b) * (m + 1) + a
	_mutex.lock()
	var hit: Variant = _macro.get(key)
	_mutex.unlock()
	if hit != null:
		return float(hit)
	var v := gen.elevation(PlanetMath.face_to_dir(f, -1.0 + 2.0 * a / m, -1.0 + 2.0 * b / m))
	_mutex.lock()
	if _macro.size() > MACRO_CACHE_MAX:
		_macro.clear()
	_macro[key] = v
	_mutex.unlock()
	return v


## Elevação macro em (s, t), bilinear na rede fixa.
func macro_at(f: int, s: float, t: float) -> float:
	var m := n() * SUB
	var fa := (s + 1.0) * 0.5 * m
	var fb := (t + 1.0) * 0.5 * m
	var a := clampi(int(floor(fa)), 0, m - 1)
	var b := clampi(int(floor(fb)), 0, m - 1)
	var u := clampf(fa - a, 0.0, 1.0)
	var v := clampf(fb - b, 0.0, 1.0)
	var h00 := _lattice(f, a, b)
	var h10 := _lattice(f, a + 1, b)
	var h01 := _lattice(f, a, b + 1)
	var h11 := _lattice(f, a + 1, b + 1)
	return lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)


# ------------------------------------------------------------------ altura

## Detalhe local (metros) num ponto do planeta (posição no raio médio, precisão dupla).
## lod 0 = completo (física e anel perto), 1 = sem a oitava mais fina, 2 = só as colinas.
func detail(p: PackedFloat64Array, macro: float, lod: int = 0) -> float:
	var land := smoothstep(-30.0, 25.0, macro)
	var h := noise.fbm(p, 900.0, 3 if lod == 0 else 2) * (34.0 * land + 6.0)
	if lod <= 1:
		h += noise.noise(p[0], p[1], p[2], 140.0) * 2.0 * (0.4 + 0.6 * land)
	var mountain := smoothstep(1200.0, 3600.0, macro)
	if mountain > 0.0:
		h += noise.ridged(p, 2600.0, 2 if lod < 2 else 1) * 620.0 * mountain
	return h


func height_st(f: int, s: float, t: float, lod: int = 0) -> float:
	var d := PlanetMath.face_to_dir(f, s, t)
	var macro := macro_at(f, s, t)
	var h := macro + detail(PlanetMath.scale(d, spec.radius()), macro, lod)
	return _apply_edits(f, s, t, d, h)


static func lod_for(res: int) -> int:
	return 0 if res >= 32 else (1 if res >= 16 else 2)


func height_dir(d: PackedFloat64Array) -> float:
	var fst := PlanetMath.dir_to_face(d)
	return height_st(int(fst[0]), float(fst[1]), float(fst[2]))


## Alturas da grade (res+1)² do chunk (face, i, j). Pode rodar numa thread.
func chunk_heights(f: int, i: int, j: int, res: int) -> PackedFloat64Array:
	var b := chunk_bounds(i, j)
	var lod := lod_for(res)
	var out := PackedFloat64Array()
	out.resize((res + 1) * (res + 1))
	for iy in res + 1:
		var t := lerp_edge(b[1], b[3], iy, res)
		for ix in res + 1:
			out[iy * (res + 1) + ix] = height_st(f, lerp_edge(b[0], b[2], ix, res), t, lod)
	return out


## Posição global (precisão dupla) do vértice (ix, iy) da grade do chunk, com altura h.
func vertex_global(f: int, i: int, j: int, res: int, ix: int, iy: int, h: float) -> PackedFloat64Array:
	var b := chunk_bounds(i, j)
	var d := PlanetMath.face_to_dir(f, lerp_edge(b[0], b[2], ix, res), lerp_edge(b[1], b[3], iy, res))
	return PlanetMath.scale(d, spec.radius() + h)


# ------------------------------------------------------------------ alterações (§206)

func _apply_edits(f: int, s: float, t: float, d: PackedFloat64Array, h: float) -> float:
	if edits.is_empty():
		return h
	var ch := PlanetCoord.chunk_of_st(spec, s, t)
	var list: Array = edits.get(PlanetCoord.make(f, ch.x, ch.y).chunk_key(spec), [])
	for e in list:
		var c := PlanetMath.of(e.centro)
		var dist := spec.radius() * PlanetMath.angle(d, c)
		var r := float(e.raio)
		if dist >= r:
			continue
		var k := smoothstep(r, r * 0.35, dist)
		match str(e.tipo):
			"elevar":
				h += float(e.valor) * k
			"rebaixar":
				h -= float(e.valor) * k
			"nivelar":
				h = lerpf(h, float(e.valor), k)
			"cratera":
				h -= float(e.valor) * k * (1.0 - 0.3 * k)
	return h


## Registra uma alteração em todo chunk que ela toca. `e.centro` é a direção (precisão dupla).
## Devolve as chaves tocadas (o que precisa ser gravado e remontado).
func add_edit(e: Dictionary) -> Array:
	var c := PlanetMath.of(e.centro)
	var r := minf(float(e.raio), 20000.0)
	var fr := LocalFrame.at_global(spec, c)
	var keys := {}
	var step := 64.0
	var reach := r + step * 1.1
	var k := int(ceil(reach / step))
	for a in range(-k, k + 1):
		for b in range(-k, k + 1):
			var off := Vector3(a * step, 0.0, b * step)
			if Vector2(off.x, off.z).length() > reach:
				continue
			var pc := PlanetCoord.from_global(spec, fr.to_global(off))
			keys[pc.chunk_key(spec)] = true
	for key in keys:
		if not edits.has(key):
			edits[key] = []
		(edits[key] as Array).append(e.duplicate(true))
	return keys.keys()


# ------------------------------------------------------------------ biomas e cor locais

func color_at(d: PackedFloat64Array, h: float, slope: float, cl: Dictionary = {}) -> Color:
	var b := gen.biome_from(h, cl) if not cl.is_empty() else gen.biome(d, h)
	var c: Color = TerrainGenerator.COR[b]
	if b == "oceano":
		c = c.darkened(clampf(-h / 200.0, 0.0, 0.5))
	elif b == "floresta":
		c = c.lightened(0.12)          # chão da mata (as copas já dão o verde escuro)
	if b != "oceano" and slope > 0.6 and b != "neve":
		c = c.lerp(TerrainGenerator.COR.montanha, clampf((slope - 0.6) * 2.0, 0.0, 0.8))
	if tint_veg is Color and b in ["floresta", "campo", "pantano"]:
		c = c.lerp(tint_veg, 0.5)
	elif tint_ground is Color and b in ["deserto", "montanha", "praia", "vulcanico", "campo"]:
		c = c.lerp(tint_ground, 0.4)
	var nh := fposmod(sin(d[0] * 9.1e6 + d[2] * 3.7e6) * 43758.5453, 1.0)
	return c.lightened((nh - 0.5) * 0.08) if nh > 0.5 else c.darkened((0.5 - nh) * 0.08)


## Ponto de entrada em terra firme, temperada e plana perto de uma direção (busca em espiral
## no plano tangente). Determinístico.
func find_spawn(near: PackedFloat64Array) -> PlanetCoord:
	var fr := LocalFrame.at_global(spec, near)
	for ring in 200:
		var cnt := maxi(1, ring * 6)
		for q in cnt:
			var a := TAU * float(q) / float(cnt)
			var off := Vector3(cos(a), 0.0, sin(a)) * 160.0 * ring
			var d := PlanetMath.normalized(fr.to_global(off))
			var h := height_dir(d)
			if h < 4.0 or h > 1500.0:
				continue
			var east := fr.to_global(off + Vector3(6, 0, 0))
			var south := fr.to_global(off + Vector3(0, 0, 6))
			var s := absf(height_dir(PlanetMath.normalized(east)) - h) + absf(height_dir(PlanetMath.normalized(south)) - h)
			if s < 1.6:
				return PlanetCoord.from_global(spec, PlanetMath.scale(d, spec.radius() + h))
	return PlanetCoord.from_global(spec, PlanetMath.scale(near, spec.radius() + maxf(height_dir(near), 0.0)))


## Um bom começo para um mundo novo: terra temperada em latitude média (pontos de Fibonacci).
func start_direction() -> PackedFloat64Array:
	var best := PlanetGenerator.fibonacci_dir(0, 1)
	var tries := 4000
	for k in tries:
		var d := PlanetGenerator.fibonacci_dir((k * 7919 + seed_value) % tries, tries)
		if absf(d[1]) > 0.7:
			continue
		var e := gen.elevation(d)
		if e < 80.0 or e > 900.0:
			continue
		var b := gen.biome(d, e)
		if b in ["campo", "floresta"]:
			return d
		best = d
	return best
