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
const GRID := 32                   # grade do pincel por chunk (a mesma da física: ≈ 8 m)
const PINCEIS := ["levantar", "abaixar", "aplainar", "suavizar", "cavar", "ruido"]
const DELTA_MAX := 3000.0
# Pintura do modo criador (FM-06): camadas de bytes na mesma grade do pincel. 0 = natural.
const CAMADAS := ["bioma", "chao", "arvores", "arbustos", "capim"]
const BIOMAS_PINTAR := ["campo", "floresta", "pantano", "deserto", "praia", "neve", "montanha", "vulcanico"]
const CHAOS := ["grama", "terra", "areia", "pedra", "neve"]
const CHAO_COR := {"grama": Color("#6f9443"), "terra": Color("#7a5c3e"), "areia": Color("#d9c79c"), "pedra": Color("#7e766d"), "neve": Color("#f3f6f9")}
const VEG_PASSO := 50.0
# Árvores e pedras por quadra de 8 m em cada bioma (o desenho do chão e a análise de qualidade usam).
const ARVORES_DENSIDADE := {"floresta": 0.30, "campo": 0.03, "pantano": 0.1, "geleira": 0.015, "montanha": 0.015, "deserto": 0.005, "vulcanico": 0.008}
const ROCHAS_DENSIDADE := {"montanha": 0.05, "vulcanico": 0.05, "deserto": 0.018, "geleira": 0.012, "neve": 0.012, "campo": 0.006, "praia": 0.008, "floresta": 0.004, "pantano": 0.003}
const MARGEM_RIO := 0.6            # byte da vegetação = 1 + densidade × 50 (0 = natural, 1 = nada)

var spec: PlanetSpec
var gen: PlanetGenerator
var noise: PreciseNoise
var seed_value := 1
var edits: Dictionary = {}         # chave do chunk -> [alteração]
var grids: Dictionary = {}         # chave do chunk -> PackedFloat32Array (GRID+1)²: metros somados pelo pincel do modo criador
var paints: Dictionary = {}        # chave do chunk -> {camada: PackedByteArray (GRID+1)²}
var water: PlanetWater             # lagos e rios do criador (FM-05); o mar é o de sempre (altura < 0)
var drawn_roads: Array = []        # estradas desenhadas no modo criador (FM-10); as geradas saem de PlanetRoads
var custom_places: Dictionary = {}  # chave da célula de lugar -> cidade desenhada no modo criador (CN-06)
var climates: Array = []           # FM-07: [{id, dir, raio, tempo, hora}] — clima e luz de um lugar, pelo criador


## O clima do criador que vale em `d` (o de raio menor, se houver mais de um), ou vazio.
func climate_at(d: PackedFloat64Array) -> Dictionary:
	var best := {}
	var br := INF
	for c in climates:
		var r := float(c.get("raio", 0.0))
		if spec.radius() * PlanetMath.angle(d, PlanetMath.of(c.dir)) <= r and r < br:
			br = r
			best = c
	return best
var _gmutex := Mutex.new()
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
	water = PlanetWater.new(self)


## Nível da água num ponto cujo chão está na altura `h` (NAN = seco): o mar (0) onde o chão está
## abaixo de 0, e os lagos e rios do criador.
func water_level_at(d: PackedFloat64Array, h: float) -> float:
	var lv := 0.0 if h < 0.0 else NAN
	if water != null and not water.is_empty():
		var w := water.level_at(d, h)
		if not is_nan(w):
			lv = w if is_nan(lv) else maxf(lv, w)
	return lv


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
	if not grids.is_empty():
		h += grid_delta(f, s, t)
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


# ------------------------------------------------------------------ pincel do modo criador (FM-04)

## Quanto o pincel somou neste ponto (interpolação da grade do chunk).
func grid_delta(f: int, s: float, t: float) -> float:
	var ch := PlanetCoord.chunk_of_st(spec, s, t)
	var key := PlanetCoord.make(f, ch.x, ch.y).chunk_key(spec)
	_gmutex.lock()
	var g: Variant = grids.get(key)
	_gmutex.unlock()
	if g == null:
		return 0.0
	var b := chunk_bounds(ch.x, ch.y)
	var u := clampf((s - b[0]) / (b[2] - b[0]), 0.0, 1.0) * GRID
	var v := clampf((t - b[1]) / (b[3] - b[1]), 0.0, 1.0) * GRID
	var x0 := mini(int(u), GRID - 1)
	var y0 := mini(int(v), GRID - 1)
	var fx := u - float(x0)
	var fy := v - float(y0)
	var arr: PackedFloat32Array = g
	var w := GRID + 1
	return lerpf(lerpf(arr[y0 * w + x0], arr[y0 * w + x0 + 1], fx), lerpf(arr[(y0 + 1) * w + x0], arr[(y0 + 1) * w + x0 + 1], fx), fy)


## Chunks que um círculo de raio `r` em volta de `c` toca.
func chunks_touching(c: PackedFloat64Array, r: float) -> Array:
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
			keys[PlanetCoord.from_global(spec, fr.to_global(off)).chunk_key(spec)] = true
	return keys.keys()


## Uma passada de pincel: `tipo` (PINCEIS), centro, raio em metros, força em metros por passada
## (aplainar e suavizar: 1 a 10 = devagar a de uma vez), `alvo` = altura para onde aplainar.
## Tudo sai da direção de cada vértice, então a borda de dois chunks recebe o mesmo valor.
## Devolve {chaves, antes: {chave: grade ou vazio}} — o que `set_grids` precisa para desfazer.
func brush(tipo: String, centro: PackedFloat64Array, raio: float, forca: float, alvo: float = 0.0, locks: Array = []) -> Dictionary:
	if not tipo in PINCEIS:
		return {"chaves": [], "antes": {}}
	var r := clampf(raio, 2.0, 600.0)
	var keys := chunks_touching(centro, r)
	var R := spec.radius()
	var w := GRID + 1
	var frac := clampf(forca / 10.0, 0.05, 1.0)
	var e1 := PlanetMath.normalized(PlanetMath.cross(centro, PlanetMath.perpendicular(centro)))
	var e2 := PlanetMath.cross(centro, e1)
	var kd := 8.0 / R
	var staged := {}
	var before := {}
	for key in keys:
		var fij := PlanetCoord.key_to_chunk(spec, int(key))
		var f := int(fij[0])
		var b := chunk_bounds(int(fij[1]), int(fij[2]))
		_gmutex.lock()
		var old: Variant = grids.get(int(key))
		_gmutex.unlock()
		var g := PackedFloat32Array()
		if old != null:
			g = (old as PackedFloat32Array).duplicate()
		else:
			g.resize(w * w)
		var changed := false
		for iy in w:
			var t := lerp_edge(b[1], b[3], iy, GRID)
			for ix in w:
				var s := lerp_edge(b[0], b[2], ix, GRID)
				var d := PlanetMath.face_to_dir(f, s, t)
				var dist := R * PlanetMath.angle(d, centro)
				if dist >= r or locked(d, locks):
					continue
				var k := smoothstep(r, r * 0.3, dist)
				var add := 0.0
				match tipo:
					"levantar":
						add = forca * k
					"abaixar":
						add = -forca * k
					"cavar":
						add = -forca * 1.6 * smoothstep(r, r * 0.72, dist)
					"ruido":
						add = forca * k * noise.noise(d[0] * R, d[1] * R, d[2] * R, 26.0)
					"aplainar":
						add = (alvo - height_st(f, s, t)) * k * frac
					"suavizar":
						var sum := 0.0
						for o in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
							sum += height_dir(PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(d, e1, float(o[0]) * kd), e2, float(o[1]) * kd)))
						add = (sum * 0.25 - height_st(f, s, t)) * k * frac
				if add != 0.0:
					g[iy * w + ix] = clampf(g[iy * w + ix] + add, -DELTA_MAX, DELTA_MAX)
					changed = true
		if changed:
			staged[int(key)] = g
			before[int(key)] = (old as PackedFloat32Array).duplicate() if old != null else PackedFloat32Array()
	set_grids(staged)
	return {"chaves": staged.keys(), "antes": before}


## Edição genérica da grade (rios e represas): `fn(d, f, s, t)` devolve quantos metros somar ao
## vértice (0 = nada). Só vértices fora das travas. Devolve {chaves, antes} como o pincel.
func grid_apply(keys: Array, fn: Callable, locks: Array = []) -> Dictionary:
	var before := snapshot(keys)
	var w := GRID + 1
	var changed := []
	for key in keys:
		var fij := PlanetCoord.key_to_chunk(spec, int(key))
		var f := int(fij[0])
		var b := chunk_bounds(int(fij[1]), int(fij[2]))
		_gmutex.lock()
		var old: Variant = grids.get(int(key))
		_gmutex.unlock()
		var g := PackedFloat32Array()
		if old != null:
			g = (old as PackedFloat32Array).duplicate()
		else:
			g.resize(w * w)
		var any := false
		for iy in w:
			var t := lerp_edge(b[1], b[3], iy, GRID)
			for ix in w:
				var s := lerp_edge(b[0], b[2], ix, GRID)
				var d := PlanetMath.face_to_dir(f, s, t)
				if locked(d, locks):
					continue
				var add := float(fn.call(d, f, s, t))
				if add != 0.0:
					g[iy * w + ix] = clampf(g[iy * w + ix] + add, -DELTA_MAX, DELTA_MAX)
					any = true
		if any:
			set_grids({int(key): g})
			changed.append(int(key))
	var ant := {}
	for k in changed:
		ant[k] = before[k]
	return {"chaves": changed, "antes": ant}


## Cava o leito de um rio planejado (`PlanetWater.plan_river`): no meio, `prof` abaixo do nível; até
## a largura, uma calha; logo depois, margens que ficam acima do nível. Só abaixa o chão.
func carve_river(body: Dictionary, locks: Array = []) -> Dictionary:
	var rc := water._river_cache(body)
	var wd := float(body.largura) * 0.5
	var prof := float(body.prof)
	var keys := {}
	for p in body.pontos:
		for k in chunks_touching(PlanetMath.of(p), wd * 2.2):
			keys[k] = true
	var me := self
	return grid_apply(keys.keys(), func(d: PackedFloat64Array, f: int, s: float, t: float) -> float:
		var rc2 := rc.duplicate()
		rc2.largura = wd * 2.0
		var hit := me.water.river_hit(rc2, d)
		if hit.is_empty():
			return 0.0
		var dist := float(hit.dist)
		var lv := float(hit.nivel)
		var target := lv - prof * (1.0 - pow(dist / wd, 2.0)) if dist < wd else lv + MARGEM_RIO + (dist - wd) * 0.7
		var h := me.height_st(f, s, t)
		return minf(0.0, target - h), locks)


## Represa de um lago: onde a borda do círculo ficaria abaixo do nível, o chão sobe até um pouco
## acima dele (a água não termina numa parede). Só sobe o chão.
func dam_lake(body: Dictionary, locks: Array = []) -> Dictionary:
	var c := PlanetMath.of(body.dir)
	var r := float(body.raio)
	var nv := float(body.nivel)
	var R := spec.radius()
	var me := self
	return grid_apply(chunks_touching(c, r * 1.12), func(d: PackedFloat64Array, f: int, s: float, t: float) -> float:
		var dist := R * PlanetMath.angle(d, c)
		if dist < r * 0.9 or dist > r * 1.12:
			return 0.0
		var h := me.height_st(f, s, t)
		var want := nv + PlanetWater.MARGEM
		return maxf(0.0, want - h) * smoothstep(r * 1.12, r * 1.0, dist) if h < want else 0.0, locks)


## Está dentro de uma área travada? `locks` = [[direção, raio em metros]].
func locked(d: PackedFloat64Array, locks: Array) -> bool:
	for lk in locks:
		if spec.radius() * PlanetMath.angle(d, lk[0]) < float(lk[1]):
			return true
	return false


## Byte da vegetação para uma densidade (0 = apagar, 1 = normal, até 5).
static func veg_value(density: float) -> int:
	return clampi(1 + roundi(maxf(density, 0.0) * VEG_PASSO), 1, 255)


## Densidade de um byte da vegetação (−1 = natural, sem pintura).
static func veg_density(v: int) -> float:
	return -1.0 if v <= 0 else float(v - 1) / VEG_PASSO


## As camadas pintadas de um chunk (referência; vazio = nada pintado). Lido pelo desenho do chão.
func paint_layers(key: int) -> Dictionary:
	if paints.is_empty():
		return {}
	_gmutex.lock()
	var got: Variant = paints.get(key)
	_gmutex.unlock()
	return got if got != null else {}


## O que foi pintado no ponto (vértice da grade mais perto): {camada: valor} só das pintadas.
func paint_at(d: PackedFloat64Array) -> Dictionary:
	if paints.is_empty():
		return {}
	var fst := PlanetMath.dir_to_face(d)
	var ch := PlanetCoord.chunk_of_st(spec, float(fst[1]), float(fst[2]))
	var key := PlanetCoord.make(int(fst[0]), ch.x, ch.y).chunk_key(spec)
	var pl := paint_layers(key)
	if pl.is_empty():
		return {}
	var b := chunk_bounds(ch.x, ch.y)
	var gx := clampi(roundi((float(fst[1]) - b[0]) / (b[2] - b[0]) * GRID), 0, GRID)
	var gy := clampi(roundi((float(fst[2]) - b[1]) / (b[3] - b[1]) * GRID), 0, GRID)
	var out := {}
	for layer in pl:
		var v := int((pl[layer] as PackedByteArray)[gy * (GRID + 1) + gx])
		if v > 0:
			out[layer] = v
	return out


## Pinta uma camada (FM-06) num círculo. `valor`: bioma/chão = 1 + índice em BIOMAS_PINTAR/CHAOS;
## vegetação = `veg_value(densidade)`; 0 apaga a pintura (volta ao natural). A borda é salpicada,
## não um círculo de compasso. Devolve {chaves, antes} como o pincel.
func paint(layer: String, valor: int, centro: PackedFloat64Array, raio: float, locks: Array = []) -> Dictionary:
	if not layer in CAMADAS:
		return {"chaves": [], "antes": {}}
	var r := clampf(raio, 2.0, 600.0)
	var keys := chunks_touching(centro, r)
	var before := snapshot(keys)
	var w := GRID + 1
	var R := spec.radius()
	var changed := []
	for key in keys:
		var fij := PlanetCoord.key_to_chunk(spec, int(key))
		var f := int(fij[0])
		var b := chunk_bounds(int(fij[1]), int(fij[2]))
		_gmutex.lock()
		var cur: Dictionary = (paints.get(int(key), {}) as Dictionary).duplicate()
		_gmutex.unlock()
		var arr: PackedByteArray = (cur[layer] as PackedByteArray).duplicate() if cur.has(layer) else PackedByteArray()
		if arr.is_empty():
			arr.resize(w * w)
		var any := false
		for iy in w:
			var t := lerp_edge(b[1], b[3], iy, GRID)
			for ix in w:
				var s := lerp_edge(b[0], b[2], ix, GRID)
				var d := PlanetMath.face_to_dir(f, s, t)
				var dist := R * PlanetMath.angle(d, centro)
				if dist >= r or locked(d, locks) or not _inside_dither(d, dist, r):
					continue
				if arr[iy * w + ix] != valor:
					arr[iy * w + ix] = valor
					any = true
		if not any:
			continue
		if arr.count(0) == arr.size():
			cur.erase(layer)
		else:
			cur[layer] = arr
		_gmutex.lock()
		if cur.is_empty():
			paints.erase(int(key))
		else:
			paints[int(key)] = cur
		_gmutex.unlock()
		changed.append(int(key))
	var ant := {}
	for k in changed:
		ant[k] = before[k]
	return {"chaves": changed, "antes": ant}


## Na borda (últimos 25% do raio) só parte dos pontos entra, salpicado e sempre igual.
static func _inside_dither(d: PackedFloat64Array, dist: float, r: float) -> bool:
	if dist < r * 0.75:
		return true
	var hsh := fposmod(sin(d[0] * 7.31e6 + d[1] * 3.17e6 + d[2] * 5.03e6) * 43758.5453, 1.0)
	return hsh < (r - dist) / (r * 0.25)


## Restaurar (seção 18: regeneração seletiva): o que o pincel e a pintura fizeram dentro do
## círculo volta ao que a semente gera — de uma vez com força 10, aos poucos com força menor.
## Áreas travadas não mudam.
func restore_area(centro: PackedFloat64Array, raio: float, forca: float, locks: Array = []) -> Dictionary:
	var r := clampf(raio, 2.0, 600.0)
	var keys := chunks_touching(centro, r)
	var before := snapshot(keys)
	var w := GRID + 1
	var R := spec.radius()
	var frac := clampf(forca / 10.0, 0.05, 1.0)
	var changed := []
	for key in keys:
		var fij := PlanetCoord.key_to_chunk(spec, int(key))
		var f := int(fij[0])
		var b := chunk_bounds(int(fij[1]), int(fij[2]))
		_gmutex.lock()
		var g0: Variant = grids.get(int(key))
		var p0: Dictionary = (paints.get(int(key), {}) as Dictionary).duplicate()
		_gmutex.unlock()
		if g0 == null and p0.is_empty():
			continue
		var g: PackedFloat32Array = (g0 as PackedFloat32Array).duplicate() if g0 != null else PackedFloat32Array()
		var layers := {}
		for layer in p0:
			layers[layer] = (p0[layer] as PackedByteArray).duplicate()
		var any := false
		for iy in w:
			var t := lerp_edge(b[1], b[3], iy, GRID)
			for ix in w:
				var s := lerp_edge(b[0], b[2], ix, GRID)
				var d := PlanetMath.face_to_dir(f, s, t)
				var dist := R * PlanetMath.angle(d, centro)
				if dist >= r or locked(d, locks):
					continue
				var q := iy * w + ix
				if not g.is_empty() and g[q] != 0.0:
					var k := smoothstep(r, r * 0.3, dist) * frac
					g[q] = 0.0 if absf(g[q]) * (1.0 - k) < 0.01 else g[q] * (1.0 - k)
					any = true
				if _inside_dither(d, dist, r):
					for layer in layers:
						var la: PackedByteArray = layers[layer]
						if la[q] != 0:
							la[q] = 0
							layers[layer] = la          # PackedByteArray é valor: devolve ao dicionário
							any = true
		if not any:
			continue
		var np := {}
		for layer in layers:
			if (layers[layer] as PackedByteArray).count(0) != (layers[layer] as PackedByteArray).size():
				np[layer] = layers[layer]
		var gz := true
		for v in g:
			if v != 0.0:
				gz = false
				break
		restore_snapshot({int(key): {"g": PackedFloat32Array() if gz else g, "p": np}})
		changed.append(int(key))
	var ant := {}
	for k in changed:
		ant[k] = before[k]
	return {"chaves": changed, "antes": ant}


## Cópia de tudo o que o criador fez nestes chunks: {chave: {g: grade ou vazia, p: {camada: bytes}}}.
func snapshot(keys: Array) -> Dictionary:
	var out := {}
	_gmutex.lock()
	for key in keys:
		var p := {}
		for layer in (paints.get(int(key), {}) as Dictionary):
			p[layer] = (paints[int(key)][layer] as PackedByteArray).duplicate()
		out[int(key)] = {"g": (grids[int(key)] as PackedFloat32Array).duplicate() if grids.has(int(key)) else PackedFloat32Array(), "p": p}
	_gmutex.unlock()
	return out


## Repõe um `snapshot` (desfazer e refazer).
func restore_snapshot(map: Dictionary) -> void:
	_gmutex.lock()
	for key in map:
		var it: Dictionary = map[key]
		var g: PackedFloat32Array = it.get("g", PackedFloat32Array())
		if g.is_empty():
			grids.erase(int(key))
		else:
			grids[int(key)] = g.duplicate()
		var p: Dictionary = it.get("p", {})
		if p.is_empty():
			paints.erase(int(key))
		else:
			var cp := {}
			for layer in p:
				cp[layer] = (p[layer] as PackedByteArray).duplicate()
			paints[int(key)] = cp
	_gmutex.unlock()


## Põe as grades dadas (vazia = tira a do chunk). Usado pelo pincel, pelo desfazer e ao abrir.
func set_grids(map: Dictionary) -> void:
	_gmutex.lock()
	for key in map:
		var g: PackedFloat32Array = map[key]
		if g.is_empty():
			grids.erase(int(key))
		else:
			grids[int(key)] = g
	_gmutex.unlock()


## Cópia das grades destes chunks (vazia = chunk sem pincel), para o refazer.
func grids_of(keys: Array) -> Dictionary:
	var out := {}
	_gmutex.lock()
	for key in keys:
		out[int(key)] = (grids[int(key)] as PackedFloat32Array).duplicate() if grids.has(int(key)) else PackedFloat32Array()
	_gmutex.unlock()
	return out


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

func color_at(d: PackedFloat64Array, h: float, slope: float, cl: Dictionary = {}, bioma: String = "") -> Color:
	var b := bioma if not bioma.is_empty() else (gen.biome_from(h, cl) if not cl.is_empty() else gen.biome(d, h))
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
