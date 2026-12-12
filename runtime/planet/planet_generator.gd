class_name PlanetGenerator
extends RefCounted
## Geografia MACRO do planeta (Anexo VI, §197–198), determinística pela seed: cada ponto é uma
## função da direção (precisão dupla → coordenadas de ruído em milhares de km), então a mesma
## coordenada dá a mesma geografia em qualquer ordem de visita e não há costura entre faces.
## Nada de gerar o local para descobrir onde ficam os continentes.
##
## Camadas: continentes (com o mar calibrado para a proporção de oceanos do planeta) →
## cordilheiras nas bordas de placas → colinas → vulcões → clima (latitude, altitude, umidade
## pela distância do litoral) → biomas. O detalhe de metros (rios, encostas, construções) é da
## superfície jogável (etapa 3), que parte destes valores.

const UNIT_M := 1000000.0          # 1 unidade de ruído = 1.000 km
const BIOMAS := TerrainGenerator.BIOMAS
const COR := TerrainGenerator.COR

var spec: PlanetSpec
var seed_value := 1
var sea_threshold := 0.0
var _cont := FastNoiseLite.new()
var _macro := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _plates := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _volc := FastNoiseLite.new()
var _temp := FastNoiseLite.new()
var _humid := FastNoiseLite.new()
var _scale := 1.0


func _init(p_spec: PlanetSpec, p_seed: int = 1) -> void:
	spec = p_spec
	seed_value = p_seed
	_scale = spec.radius() / UNIT_M
	# Frequências em "por 1.000 km": continentes de alguns milhares de km (num planeta de Júpiter
	# isso dá dezenas a centenas deles), placas maiores que continentes, colinas de ~100 km.
	_setup(_cont, 1, 0.12, 4, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_warp, 2, 0.07, 2, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	# Agrupamento planetário: blocos de dezenas de milhares de km com muitos continentes, e
	# oceanos maiores que a Terra entre eles.
	_setup(_macro, 10, 0.022, 3, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_plates, 3, 0.07, 1, FastNoiseLite.FRACTAL_NONE, FastNoiseLite.TYPE_CELLULAR)
	_plates.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_plates.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	_setup(_ridge, 4, 0.7, 3, FastNoiseLite.FRACTAL_RIDGED, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_hills, 5, 9.0, 3, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_volc, 6, 2.2, 1, FastNoiseLite.FRACTAL_NONE, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_temp, 7, 0.6, 2, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_setup(_humid, 8, 0.8, 3, FastNoiseLite.FRACTAL_FBM, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	sea_threshold = _calibrate_sea(float(spec.data.get("oceanos", 0.62)))


func _setup(n: FastNoiseLite, salt: int, freq: float, octaves: int, fractal: int, kind: int) -> void:
	n.seed = seed_value * 31 + salt * 7919
	n.noise_type = kind
	n.frequency = freq
	n.fractal_type = fractal
	n.fractal_octaves = octaves


## Pontos bem espalhados na esfera (espiral de Fibonacci), sempre os mesmos.
static func fibonacci_dir(k: int, n: int) -> PackedFloat64Array:
	var golden := PI * (3.0 - sqrt(5.0))
	var y := 1.0 - (k + 0.5) * 2.0 / n
	var r := sqrt(maxf(0.0, 1.0 - y * y))
	var th := golden * k
	return PlanetMath.v(cos(th) * r, y, sin(th) * r)


## Nível do mar para a proporção de oceanos pedida: o percentil do valor continental.
func _calibrate_sea(ocean_ratio: float) -> float:
	var n := 6000
	var vals := PackedFloat64Array()
	vals.resize(n)
	for k in n:
		vals[k] = _continental_raw(fibonacci_dir(k, n))
	vals.sort()
	return vals[clampi(roundi(clampf(ocean_ratio, 0.0, 1.0) * (n - 1)), 0, n - 1)]


func _p(d: PackedFloat64Array) -> Vector3:
	return Vector3(d[0] * _scale, d[1] * _scale, d[2] * _scale)


func _continental_raw(d: PackedFloat64Array) -> float:
	var p := _p(d)
	var w := Vector3(_warp.get_noise_3dv(p), _warp.get_noise_3dv(p + Vector3(31.4, 7.1, -12.9)), _warp.get_noise_3dv(p + Vector3(-5.3, 19.7, 3.3)))
	return _cont.get_noise_3dv(p + w * 3.0) * 0.6 + _macro.get_noise_3dv(p) * 0.75


## Continentalidade: > 0 terra, < 0 mar (já com o nível do mar calibrado).
func continental(d: PackedFloat64Array) -> float:
	return _continental_raw(d) - sea_threshold


## Proximidade de borda de placa (0..1): onde nascem as grandes cordilheiras.
func plate_edge(d: PackedFloat64Array) -> float:
	var v := _plates.get_noise_3dv(_p(d))
	return clampf(1.0 - (v + 1.0) * 2.4, 0.0, 1.0)


## Elevação macro em metros (0 = nível do mar).
func elevation(d: PackedFloat64Array) -> float:
	var c := continental(d)
	if c < 0.0:
		# Plataforma continental rasa perto da costa, abismos longe dela.
		var depth := smoothstep(0.0, 0.05, -c) * 2600.0 + maxf(-c - 0.05, 0.0) * 14000.0
		return -minf(depth, 11000.0) - 40.0 * smoothstep(0.0, 0.02, -c)
	var p := _p(d)
	var land := smoothstep(0.0, 0.08, c)
	var h := 30.0 + c * 1800.0
	var edge := plate_edge(d)
	if edge > 0.0:
		var r := 1.0 - absf(_ridge.get_noise_3dv(p))
		h += edge * edge * r * r * 7200.0 * land
	h += _hills.get_noise_3dv(p) * 260.0 * land
	var v := _volc.get_noise_3dv(p)
	if v > 0.7 and c > 0.03:
		var k := (v - 0.7) / 0.3
		h += k * k * 4200.0
	var rel := float(spec.data.get("relevo", 1.0))
	if rel != 1.0:
		h = 30.0 + (h - 30.0) * rel if h > 30.0 else h
	return h


## Temperatura em °C: latitude, altitude (−6,5 °C/km) e variação regional.
func temperature(d: PackedFloat64Array, elev: float = NAN) -> float:
	if is_nan(elev):
		elev = elevation(d)
	var lat := absf(asin(clampf(d[1], -1.0, 1.0))) / (PI * 0.5)
	var mean := float(spec.data.get("temperatura_media_c", 15.0))
	var t := mean + 22.0 - 58.0 * pow(lat, 1.35) + _temp.get_noise_3dv(_p(d)) * 7.0
	return t - maxf(elev, 0.0) * 0.0065


## Umidade 0..1: mais perto do litoral e com variação regional.
func humidity(d: PackedFloat64Array) -> float:
	var c := continental(d)
	var coast := 1.0 - smoothstep(0.0, 0.18, absf(c))
	return clampf(0.42 + coast * 0.35 + _humid.get_noise_3dv(_p(d)) * 0.45 + float(spec.data.get("umidade_extra", 0.0)), 0.0, 1.0)


## Bioma macro (mesmos nomes e cores do terreno local: o que se vê de cima é o que se pisa).
func biome(d: PackedFloat64Array, elev: float = NAN) -> String:
	if is_nan(elev):
		elev = elevation(d)
	if elev < 0.0:
		return "oceano"
	return biome_from(elev, climate(d))


## Clima de um lugar, sem a altitude: {t0: temperatura ao nível do mar, umidade, costa, vulcao}.
## Varia em centenas de km — um chunk inteiro usa o mesmo (a altura de cada ponto faz o resto).
func climate(d: PackedFloat64Array) -> Dictionary:
	return {"t0": temperature(d, 0.0), "umidade": humidity(d), "costa": continental(d), "vulcao": _volc.get_noise_3dv(_p(d))}


## Bioma pela altura do ponto e pelo clima do lugar.
func biome_from(elev: float, cl: Dictionary) -> String:
	if elev < 0.0:
		return "oceano"
	var t := float(cl.t0) - maxf(elev, 0.0) * 0.0065
	var hum := float(cl.umidade)
	if float(cl.vulcao) > 0.78 and elev > 600.0:
		return "vulcanico"
	if elev > 4200.0:
		return "neve" if t < 2.0 else "montanha"
	if elev > 2400.0:
		return "montanha"
	if elev < 60.0 and float(cl.costa) < 0.012:
		return "praia"
	if t < -8.0:
		return "geleira"
	if t < 0.0:
		return "neve"
	if t > 22.0 and hum < 0.35:
		return "deserto"
	if hum > 0.78 and elev < 300.0 and t > 8.0:
		return "pantano"
	if hum > 0.5:
		return "floresta"
	return "campo"


## Tudo de um ponto, para o mapa e para a interface.
func sample(d: PackedFloat64Array) -> Dictionary:
	var e := elevation(d)
	return {"elevacao": e, "bioma": biome(d, e), "temperatura": temperature(d, e), "umidade": humidity(d), "terra": e >= 0.0}


## Cor de uma camada do mapa (§207).
func layer_color(d: PackedFloat64Array, layer: String) -> Color:
	var e := elevation(d)
	match layer:
		"relevo":
			if e < 0.0:
				return Color("#1c3550").lerp(Color("#4f8fb5"), clampf(1.0 + e / 6000.0, 0.0, 1.0))
			return Color("#3d6b35").lerp(Color("#c9b78a"), clampf(e / 3000.0, 0.0, 1.0)).lerp(Color.WHITE, clampf((e - 4500.0) / 3000.0, 0.0, 1.0))
		"temperatura":
			var t := temperature(d, e)
			return Color("#3b4cc0").lerp(Color("#f7f7f7"), clampf((t + 30.0) / 40.0, 0.0, 1.0)).lerp(Color("#b40426"), clampf((t - 10.0) / 30.0, 0.0, 1.0))
		"umidade":
			return Color("#c8a464").lerp(Color("#1f6f9f"), humidity(d))
		"oceanos":
			return Color("#24486b") if e < 0.0 else Color("#e8dcc0")
		_:
			var b := biome(d, e)
			var c: Color = COR[b]
			if b == "oceano":
				# No mapa o mar é mais claro e mais azul (leitura de costa); escurece com a fundura.
				c = Color("#3f7fa3").darkened(clampf(-e / 9000.0, 0.0, 0.4))
			elif e > 1500.0 and b != "neve":
				c = c.lerp(COR.montanha, clampf((e - 1500.0) / 3000.0, 0.0, 0.7))
			return c
