class_name WeatherSystem
extends RefCounted
## Clima básico (resposta 5.8; Anexo VIII §302): o tempo de cada lugar em cada instante, a partir
## do clima do lugar (temperatura, umidade, altitude) e do relógio do universo. Frentes de dias,
## pancadas de horas e rajadas de minutos, como séries suaves no tempo deslocadas no espaço (a frente
## "anda" de um lugar para o outro). Determinístico: o mesmo lugar no mesmo instante tem sempre o
## mesmo tempo — inclusive longe de você, sem simular nada. Não é meteorologia: é uma base crível,
## barata e coerente, que a simulação e a apresentação usam igual.

const DIA := 86400.0
const FRENTE_S := 2.2 * DIA
const PANCADA_S := 3.0 * 3600.0
const RAJADA_S := 9.0 * 60.0

## Climas impostos por acontecimentos (ação "clima"): nome → tempo.
const IMPOSTOS := {
	"limpo": {"nuvens": 0.08, "chuva": 0.0, "vento": 3.0},
	"nublado": {"nuvens": 0.8, "chuva": 0.0, "vento": 5.0},
	"ceu_escuro": {"nuvens": 0.97, "chuva": 0.0, "vento": 6.0},
	"chuva": {"nuvens": 0.9, "chuva": 5.0, "vento": 6.0},
	"tempestade": {"nuvens": 1.0, "chuva": 16.0, "vento": 15.0, "trovoes": true},
	"neve": {"nuvens": 0.9, "chuva": 2.5, "vento": 5.0, "neve": true},
	"cinzas": {"nuvens": 0.85, "chuva": 0.0, "vento": 4.0, "cinzas": true},
	"neblina": {"nuvens": 0.6, "chuva": 0.0, "vento": 1.0, "neblina": 0.9},
}

var seed_value := 1
var _space := FastNoiseLite.new()


func _init(p_seed: int = 1) -> void:
	seed_value = p_seed
	_space.seed = p_seed * 7 + 3
	_space.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_space.frequency = 1.0


## Ruído suave no tempo (−1..1): valores sorteados a cada unidade, interpolados.
func _vn(x: float, salt: int) -> float:
	var i := floori(x)
	var f := x - i
	var a := _h(i, salt)
	var b := _h(i + 1, salt)
	var u := f * f * (3.0 - 2.0 * f)
	return lerpf(a, b, u)


func _h(i: int, salt: int) -> float:
	var x := (i * 374761393 + salt * 668265263 + seed_value * 2246822519) & 0x7FFFFFFF
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(x & 0xFFFF) / 32767.5 - 1.0


## O tempo num lugar. `place`: {t (°C no lugar), umidade (0..1), elev (m)}; `where`: posição para o
## deslocamento das frentes (Vector3 em unidades de ~300 km); `time_s`: relógio do universo.
func at(place: Dictionary, where: Vector3, time_s: float) -> Dictionary:
	var hum := clampf(float(place.get("umidade", 0.5)), 0.0, 1.0)
	var elev := float(place.get("elev", 0.0))
	var shift := _space.get_noise_3dv(where) * 3.0
	var front := _vn(time_s / FRENTE_S + shift, 1)
	var shower := _vn(time_s / PANCADA_S + shift * 4.0, 2)
	var gust := _vn(time_s / RAJADA_S + shift * 9.0, 3)
	var clouds := clampf(0.33 + 0.45 * front + 0.22 * shower + (hum - 0.5) * 0.7, 0.0, 1.0)
	var rain := 0.0
	if clouds > 0.64:
		rain = (clouds - 0.64) / 0.36 * (1.5 + 18.0 * hum)
	var hour := fposmod(time_s + float(place.get("fuso_h", 0.0)) * 3600.0, DIA) / 3600.0
	var temp := float(place.get("t", 15.0)) + 5.5 * sin(TAU * (hour - 9.0) / 24.0) - clouds * 2.5
	var wind := maxf(0.0, (1.5 + 5.5 * absf(front) + 5.0 * clouds * clouds + elev / 1000.0 * 1.8) * (1.0 + 0.35 * gust))
	var w_dir := _vn(time_s / FRENTE_S * 0.7 + shift, 4) * PI
	var fog := 0.0
	if hum > 0.65 and wind < 3.5 and (hour < 9.0 or hour > 21.0):
		fog = clampf((hum - 0.65) * 3.0 * (1.0 - wind / 3.5), 0.0, 1.0)
	return finish({"nuvens": clouds, "chuva": rain, "vento": wind, "vento_dir": w_dir, "temperatura": temp, "neblina": fog,
		"hora": hour, "lat": float(place.get("lat", 35.0)), "neve": temp < 0.5, "trovoes": rain >= 9.0 and clouds > 0.93 and temp > 4.0})


## Direção do sol no lugar, em (leste, norte, cima), pela hora solar e pela latitude (equinócio:
## o sol nasce às 6 h no leste, passa ao norte ou ao sul ao meio-dia e se põe às 18 h no oeste).
static func sun_enu(hour: float, lat_deg: float) -> Vector3:
	var hang := TAU * (hour - 12.0) / 24.0
	var lat := deg_to_rad(lat_deg)
	return Vector3(-sin(hang), -sin(lat) * cos(hang), cos(lat) * cos(hang)).normalized()


## Tempo imposto por um acontecimento, sobre a base do lugar (temperatura e hora continuam).
static func imposed(kind: String, base: Dictionary) -> Dictionary:
	var w := base.duplicate()
	var im: Dictionary = IMPOSTOS.get(kind, IMPOSTOS.limpo)
	w.merge(im, true)
	w.imposto = kind
	w.trovoes = bool(im.get("trovoes", false))
	w.cinzas = bool(im.get("cinzas", false))
	if kind == "neve":
		w.temperatura = minf(float(w.get("temperatura", 0.0)), -2.0)     # neve imposta traz o frio junto
	w.neve = kind == "neve" or (float(w.get("temperatura", 15.0)) < 0.5 and float(w.chuva) > 0.0)
	return finish(w)


## Completa: o que se descreve e o ruído de fundo (dB) que esconde sons mais baixos.
static func finish(w: Dictionary) -> Dictionary:
	var rain := float(w.get("chuva", 0.0))
	var wind := float(w.get("vento", 0.0))
	var noise := 20.0 + wind * 1.6
	if rain > 0.05 and not bool(w.get("neve", false)):
		noise = maxf(noise, 38.0 + 9.0 * log(1.0 + rain) / log(10.0) * 2.0)
	w.ruido_db = noise
	w.descricao = describe(w)
	return w


static func describe(w: Dictionary) -> String:
	var rain := float(w.get("chuva", 0.0))
	var parts := []
	if bool(w.get("cinzas", false)):
		parts.append("chuva de cinzas")
	elif rain > 0.05:
		if bool(w.get("neve", false)):
			parts.append("nevasca" if rain > 6.0 else ("neve" if rain > 1.0 else "neve fraca"))
		elif bool(w.get("trovoes", false)):
			parts.append("tempestade")
		else:
			parts.append("chuva forte" if rain > 7.0 else ("chuva" if rain > 1.5 else "garoa"))
	else:
		var c := float(w.get("nuvens", 0.0))
		parts.append("céu limpo" if c < 0.2 else ("poucas nuvens" if c < 0.45 else ("nublado" if c < 0.8 else "encoberto")))
	if float(w.get("neblina", 0.0)) > 0.3:
		parts.append("neblina")
	var v := float(w.get("vento", 0.0))
	if v > 14.0:
		parts.append("ventania")
	elif v > 8.0:
		parts.append("vento forte")
	return ", ".join(parts)
