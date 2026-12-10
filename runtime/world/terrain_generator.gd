class_name TerrainGenerator
extends GroundSource
## Terreno contínuo do Mundo Principal (Era dos Universos Vivos, §05). Determinístico pela seed e
## por camadas, da escala grande para a pequena: continente → elevação (planícies, colinas,
## cordilheiras) → rios → clima (temperatura pela latitude e altitude, umidade) → bioma → cor.
## Tudo é função da posição GLOBAL: dois chunks vizinhos calculam a mesma borda, sem costura.
## Alterações do criador ou da destruição são esparsas (por chunk) e entram no cálculo; nada do
## mundo é gerado antes de ser preciso.

const GRID := 8.0             # espaçamento da malha física (32 células por chunk de 256 m)
const SEA := 0.0              # nível do mar
const BIOMAS := ["oceano", "praia", "campo", "floresta", "pantano", "deserto", "geleira", "neve", "montanha", "vulcanico"]
const COR := {
	"oceano": Color("#3c5a64"), "praia": Color("#d9c79c"), "campo": Color("#6f9443"), "floresta": Color("#3f6a2d"),
	"pantano": Color("#4f5f36"), "deserto": Color("#d7b16c"), "geleira": Color("#dfe9ee"), "neve": Color("#f3f6f9"),
	"montanha": Color("#7e766d"), "vulcanico": Color("#4c3b37"),
}

var seed_value := 0
var chunks_per_axis := 512
var edits := {}            # chave do chunk -> [alterações] (cada uma registrada em todo chunk que toca)
var _cont := FastNoiseLite.new()
var _mask := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _river := FastNoiseLite.new()
var _temp := FastNoiseLite.new()
var _humid := FastNoiseLite.new()
var _volc := FastNoiseLite.new()
var _cache := {}           # vértice da grade física -> altura (consultas repetidas do chão)


func _init(p_seed: int = 1, p_chunks: int = 512) -> void:
	seed_value = p_seed
	chunks_per_axis = maxi(4, p_chunks)
	half = WorldCoords.half_extent(chunks_per_axis)
	var size := half * 2.0
	_setup(_cont, 1, 3.0 / size, 5, FastNoiseLite.FRACTAL_FBM)
	_setup(_mask, 2, 1.0 / 9000.0, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_ridge, 3, 1.0 / 5200.0, 4, FastNoiseLite.FRACTAL_RIDGED)
	_setup(_hills, 4, 1.0 / 900.0, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_detail, 5, 1.0 / 140.0, 1, FastNoiseLite.FRACTAL_NONE)
	_setup(_river, 6, 1.0 / 7000.0, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_temp, 7, 1.0 / 14000.0, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_humid, 8, 1.0 / 8000.0, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_volc, 9, 1.0 / 11000.0, 1, FastNoiseLite.FRACTAL_NONE)


func _setup(n: FastNoiseLite, salt: int, freq: float, octaves: int, fractal: int) -> void:
	n.seed = seed_value * 31 + salt * 7919
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = fractal
	n.fractal_octaves = octaves


func world_size_m() -> float:
	return half * 2.0


# ------------------------------------------------------------------ camadas

## Valor continental: < 0 é mar. As bordas do mundo afundam no oceano (o mundo termina em água).
func continent(gx: float, gz: float) -> float:
	var c := _cont.get_noise_2d(gx, gz) + 0.14
	var e := maxf(absf(gx), absf(gz)) / half
	return c - smoothstep(0.78, 1.0, e) * 1.3


func height_at(gx: float, gz: float) -> float:
	var land := continent(gx, gz)
	var h := land * 160.0 if land < 0.0 else land * 55.0
	var on_land := smoothstep(0.0, 0.12, land)
	# Cordilheiras: máscara larga × crista (ridged); só em terra.
	var mask := smoothstep(0.08, 0.5, _mask.get_noise_2d(gx, gz)) * on_land
	if mask > 0.0:
		var r := 1.0 - absf(_ridge.get_noise_2d(gx, gz))
		h += mask * r * r * 720.0
	h += _hills.get_noise_2d(gx, gz) * 16.0 * on_land
	h += _detail.get_noise_2d(gx, gz) * 2.2
	# Vulcões: raros, onde a máscara própria é alta.
	var v := _volc.get_noise_2d(gx, gz)
	if v > 0.62 and land > 0.05:
		var k := (v - 0.62) / 0.38
		h += k * k * 420.0 - (maxf(k - 0.88, 0.0) / 0.12) * 120.0
	# Rios: vales estreitos ao longo de uma linha de nível do ruído (contínuos entre chunks).
	var rv := absf(_river.get_noise_2d(gx, gz))
	if rv < 0.02 and land > 0.03:
		var t := 1.0 - rv / 0.02
		h = lerpf(h, -1.6, pow(t, 1.6) * smoothstep(0.03, 0.12, land))
	return _apply_edits(gx, gz, h)


func _apply_edits(gx: float, gz: float, h: float) -> float:
	var list: Array = edits.get(WorldCoords.key(WorldCoords.chunk_of(gx, gz)), [])
	for e in list:
		var d := Vector2(gx - float(e.centro[0]), gz - float(e.centro[1])).length()
		var r := float(e.raio)
		if d >= r:
			continue
		var f := smoothstep(r, r * 0.35, d)
		match str(e.tipo):
			"elevar":
				h += float(e.valor) * f
			"rebaixar":
				h -= float(e.valor) * f
			"nivelar":
				h = lerpf(h, float(e.valor), f)
			"cratera":
				h -= float(e.valor) * f * (1.0 - 0.3 * f)
	return h


## Altura no chão andável: a MESMA triangulação da malha próxima (grade de 8 m). O personagem não
## flutua nem afunda entre os vértices.
func surface_at(gx: float, gz: float) -> float:
	var fx := gx / GRID
	var fz := gz / GRID
	var i := floori(fx)
	var j := floori(fz)
	var u := fx - i
	var v := fz - j
	var h00 := _vertex(i, j)
	var h11 := _vertex(i + 1, j + 1)
	if u > v:
		var h10 := _vertex(i + 1, j)
		return h00 + (h10 - h00) * u + (h11 - h10) * v
	var h01 := _vertex(i, j + 1)
	return h00 + (h11 - h01) * u + (h01 - h00) * v


func _vertex(i: int, j: int) -> float:
	var k := Vector2i(i, j)
	if _cache.has(k):
		return _cache[k]
	if _cache.size() > 40000:
		_cache.clear()
	var h := height_at(i * GRID, j * GRID)
	_cache[k] = h
	return h


func climate_at(gx: float, gz: float, h: float) -> Vector2:
	var lat := absf(gz) / half
	var temp := 1.0 - lat * 1.05 + _temp.get_noise_2d(gx, gz) * 0.28 - maxf(h, 0.0) / 900.0 * 0.7
	var humid := 0.5 + _humid.get_noise_2d(gx, gz) * 0.55
	if absf(_river.get_noise_2d(gx, gz)) < 0.05:
		humid += 0.2
	return Vector2(clampf(temp, 0.0, 1.0), clampf(humid, 0.0, 1.0))


## Bioma pelo clima, altitude e inclinação (slope = |gradiente|, 1 = 45°).
func biome_at(gx: float, gz: float, h: float = NAN, slope: float = 0.0) -> String:
	if is_nan(h):
		h = height_at(gx, gz)
	if h < SEA:
		return "oceano"
	var cl := climate_at(gx, gz, h)
	if _volc.get_noise_2d(gx, gz) > 0.66 and h > 40.0:
		return "vulcanico"
	if h > 520.0 and cl.x < 0.45:
		return "neve"
	if slope > 0.85 or h > 360.0:
		return "montanha"
	if h < 2.5 and continent(gx, gz) < 0.06:
		return "praia"
	if cl.x < 0.18:
		return "geleira"
	if cl.x > 0.62 and cl.y < 0.38:
		return "deserto"
	if cl.y > 0.74 and h < 30.0:
		return "pantano"
	if cl.y > 0.5:
		return "floresta"
	return "campo"


func color_at(gx: float, gz: float, h: float, slope: float) -> Color:
	var b := biome_at(gx, gz, h, slope)
	var c: Color = COR[b]
	if b == "oceano":
		c = c.darkened(clampf(-h / 200.0, 0.0, 0.5))
	elif slope > 0.6 and b != "neve":
		c = c.lerp(COR.montanha, clampf((slope - 0.6) * 2.0, 0.0, 0.8))
	# Variação por face: identidade sem textura (estável pela posição).
	var n := fposmod(sin(gx * 12.9898 + gz * 78.233) * 43758.5453, 1.0)
	return c.lightened((n - 0.5) * 0.08) if n > 0.5 else c.darkened((0.5 - n) * 0.08)


# ------------------------------------------------------------------ chunks

## Alturas da grade de um chunk: (res+1)² amostras nas posições GLOBAIS (bordas iguais às do vizinho).
func chunk_heights(c: Vector2i, res: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize((res + 1) * (res + 1))
	var step := WorldCoords.CHUNK / res
	var x0 := c.x * WorldCoords.CHUNK
	var z0 := c.y * WorldCoords.CHUNK
	var exact := is_equal_approx(step, GRID)
	for j in res + 1:
		for i in res + 1:
			out[j * (res + 1) + i] = _vertex(c.x * res + i, c.y * res + j) if exact else height_at(x0 + i * step, z0 + j * step)
	return out


# ------------------------------------------------------------------ alterações

## Alteração persistente do terreno (criador ou destruição). Registrada em todo chunk que toca.
func add_edit(e: Dictionary) -> Array:
	var cx := float(e.centro[0])
	var cz := float(e.centro[1])
	var r := float(e.raio)
	var touched := []
	var a := WorldCoords.chunk_of(cx - r, cz - r)
	var b := WorldCoords.chunk_of(cx + r, cz + r)
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var k := WorldCoords.key(Vector2i(x, z))
			if not edits.has(k):
				edits[k] = []
			(edits[k] as Array).append(e.duplicate(true))
			touched.append(k)
	_cache.clear()
	return touched


# ------------------------------------------------------------------ mundo inteiro

## Ponto de entrada em terra firme e pouco inclinado, perto de `near` (busca em espiral).
func find_spawn(near: Vector2 = Vector2.ZERO) -> Vector3:
	var step := 64.0
	for ring in 160:
		var n := maxi(1, ring * 6)
		for k in n:
			var a := TAU * float(k) / float(n)
			var p := near + Vector2(cos(a), sin(a)) * step * ring
			if not WorldCoords.in_bounds(p.x, p.y, chunks_per_axis):
				continue
			var h := surface_at(p.x, p.y)
			if h < 3.0 or h > 300.0:
				continue
			var s := absf(surface_at(p.x + 6.0, p.y) - h) + absf(surface_at(p.x, p.y + 6.0) - h)
			if s < 1.5:
				return Vector3(p.x, h, p.y)
	return Vector3(near.x, maxf(surface_at(near.x, near.y), SEA), near.y)


## Mapa macro (bioma com relevo sombreado), px × px, do mundo inteiro.
func macro_image(px: int = 256) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var cell := world_size_m() / px
	for y in px:
		for x in px:
			var gx := -half + (x + 0.5) * cell
			var gz := -half + (y + 0.5) * cell
			var h := height_at(gx, gz)
			var hx := height_at(gx + cell * 0.5, gz)
			var b := biome_at(gx, gz, h, absf(hx - h) / (cell * 0.5))
			var c: Color = COR[b]
			if b == "oceano":
				c = c.darkened(clampf(-h / 220.0, 0.0, 0.55))
			else:
				c = c.lightened(clampf((hx - h) / 40.0, -0.25, 0.25)) if hx > h else c.darkened(clampf((h - hx) / 40.0, 0.0, 0.25))
			img.set_pixel(x, y, c)
	return img


func material_at(gx: float, gz: float) -> String:
	var h := surface_at(gx, gz)
	if h < 0.0:
		return "agua"
	return GroundSource.material_of_biome(biome_at(gx, gz, h))


func place_climate(gx: float, gz: float) -> Dictionary:
	var h := surface_at(gx, gz)
	var c := climate_at(gx, gz, h)
	return {"t": -15.0 + c.x * 45.0, "umidade": c.y, "elev": maxf(h, 0.0), "onde": Vector3(gx, 0.0, gz) / 300000.0,
		"lat": clampf(-gz / maxf(half, 1.0), -1.0, 1.0) * 60.0, "fuso_h": 0.0}

