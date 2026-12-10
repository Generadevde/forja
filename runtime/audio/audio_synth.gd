class_name AudioSynth
extends RefCounted
## Síntese procedural dos sons de referência (Anexo VIII §292; resposta 7.2: síntese primeiro, sem
## baixar nada). Cada preset é uma receita pequena de ruído filtrado, senoides com varredura de
## altura e envelopes; a semente muda só detalhes (altura, duração, grão), então cada golpe soa um
## pouco diferente do outro sem deixar de ser reconhecível. Tudo determinístico e sem dependências.
## A escuta humana ainda vai calibrar (resposta 7.1): estes são pontos de partida editáveis.

const RATE := 22050
const PRESETS := ["golpe", "impacto", "explosao", "choque", "sopro", "deslocamento", "energia", "sino", "queda",
	"passo_grama", "passo_terra", "passo_pedra", "passo_areia", "passo_neve", "passo_agua", "trovao", "passaro"]
const LOOPS := ["vento", "chuva"]
const VARIANTES := 3

static var _cache := {}
static var _mutex := Mutex.new()


## Amostras (−1..1) do preset com a semente dada.
static func render(preset: String, seed_value: int = 0) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(preset) ^ (seed_value * 2654435761)
	var p := preset if preset in PRESETS else ("passo_terra" if preset.begins_with("passo") else "golpe")
	var pitch := rng.randf_range(0.94, 1.06)
	var out: PackedFloat32Array
	match p:
		"golpe":
			out = _thump(rng, 0.25, 160.0 * pitch, 55.0 * pitch, 0.06, 0.025, 0.35)
		"impacto":
			out = _thump(rng, 0.45, 190.0 * pitch, 60.0 * pitch, 0.11, 0.04, 0.5)
			_mix(out, _crack(rng, 0.06, 0.6), 0.0, 0.5)
		"queda":
			out = _thump(rng, 0.4, 90.0 * pitch, 38.0 * pitch, 0.1, 0.05, 0.2)
		"explosao":
			out = _explosion(rng, rng.randf_range(1.7, 2.0) * (2.0 - pitch))
		"choque":
			out = _crack(rng, 0.2, 1.0)
			_mix(out, _tone(0.2, 1100.0 * pitch, 1100.0 * pitch, 0.03, 0.002), 0.0, 0.4)
		"sopro":
			out = _whoosh(rng, rng.randf_range(0.26, 0.34), 0.08 * pitch, 0.35 * pitch)
		"deslocamento":
			out = _tone(0.5, 300.0 * pitch, 1600.0 * pitch, 0.25, 0.03)
			_mix(out, _whoosh(rng, 0.5, 0.25, 0.6), 0.0, 0.35)
		"energia":
			out = _energy(rng, rng.randf_range(0.55, 0.7), 110.0 * pitch)
		"sino":
			out = _bell(0.9, 880.0 * pitch)
		"passo_grama":
			out = _step(rng, 0.09, 0.25, 0.025, 0.0, 0.25)
		"passo_terra":
			out = _step(rng, 0.08, 0.18, 0.02, 90.0 * pitch, 0.0)
		"passo_pedra":
			out = _step(rng, 0.06, 0.7, 0.008, 180.0 * pitch, 0.0)
		"passo_areia":
			out = _step(rng, 0.12, 0.12, 0.04, 0.0, 0.5)
		"passo_neve":
			out = _step(rng, 0.11, 0.35, 0.05, 0.0, 0.9)
		"passo_agua":
			out = _whoosh(rng, 0.2, 0.15, 0.4)
			_mix(out, _tone(0.12, 600.0 * pitch, 950.0 * pitch, 0.03, 0.003), 0.02, 0.4)
		"trovao":
			out = _thunder(rng, rng.randf_range(3.0, 4.0))
		"passaro":
			out = _chirps(rng, pitch)
		_:
			out = _thump(rng, 0.25, 160.0, 55.0, 0.06, 0.025, 0.35)
	_normalize(out, 0.9)
	return out


## O som pronto para tocar (com cache; a variante muda o grão).
static func stream(preset: String, variant: int = 0) -> AudioStreamWAV:
	var key := "%s#%d" % [preset, variant % VARIANTES]
	_mutex.lock()
	var s: AudioStreamWAV = _cache.get(key)
	_mutex.unlock()
	if s != null:
		return s
	s = to_wav(render(preset, variant % VARIANTES))
	_mutex.lock()
	_cache[key] = s
	_mutex.unlock()
	return s


## Prepara tudo de uma vez (numa thread, no começo da partida).
static func warm_up() -> void:
	for p in PRESETS:
		for v in VARIANTES:
			stream(p, v)
	for l in LOOPS:
		loop(l)


## Fundo em laço (vento, chuva): sem emenda audível (o fim se funde no começo).
static func loop(preset: String) -> AudioStreamWAV:
	var key := "laco:" + preset
	_mutex.lock()
	var s: AudioStreamWAV = _cache.get(key)
	_mutex.unlock()
	if s != null:
		return s
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var body: PackedFloat32Array = _wind(rng, 4.5) if preset == "vento" else _rain(rng, 3.5)
	var fade := int(0.5 * RATE)
	var n := body.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = body[i]
	for i in fade:
		var u := float(i) / fade
		out[i] = body[i] * u + body[n + i] * (1.0 - u)
	_normalize(out, 0.8)
	s = to_wav(out)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = n
	_mutex.lock()
	_cache[key] = s
	_mutex.unlock()
	return s


static func to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


# ------------------------------------------------------------------ receitas

static func _n(dur: float) -> int:
	return maxi(int(dur * RATE), 1)


## Pancada: senoide que desce de altura + estalo de ruído no começo.
static func _thump(rng: RandomNumberGenerator, dur: float, f0: float, f1: float, tau: float, noise_tau: float, noise_amt: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f1 + (f0 - f1) * exp(-t / (tau * 0.8))
		ph += TAU * f / RATE
		var body := sin(ph) * exp(-t / tau)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.3
		out[i] = body + lp * noise_amt * exp(-t / noise_tau) * minf(t / 0.001, 1.0)
	return out


## Estalo: ruído claro muito curto.
static func _crack(rng: RandomNumberGenerator, dur: float, amt: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		out[i] = (x - prev) * 0.5 * amt * exp(-t / 0.012)
		prev = x
	return out


## Explosão: ruído grave que escurece, sub-grave e estilhaços.
static func _explosion(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var cut := 0.04 + 0.5 * exp(-t / 0.12)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cut
		lp2 += (lp - lp2) * cut
		var env := minf(t / 0.004, 1.0) * exp(-t / (dur * 0.28))
		ph += TAU * (45.0 + 30.0 * exp(-t / 0.2)) / RATE
		var sub := sin(ph) * exp(-t / 0.35)
		var crackle := 0.0
		if t < dur * 0.4 and rng.randf() < 0.0025:
			crackle = rng.randf_range(-0.8, 0.8)
		out[i] = lp2 * 2.2 * env + sub * 0.7 + crackle * exp(-t / 0.4)
	return out


## Sopro (golpe no ar, disparo): ruído em faixa que passa (sobe e desce).
static func _whoosh(rng: RandomNumberGenerator, dur: float, a_low: float, a_high: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var l1 := 0.0
	var l2 := 0.0
	for i in n:
		var u := float(i) / n
		var cut := lerpf(a_low, a_high, sin(PI * u))
		var x := rng.randf_range(-1.0, 1.0)
		l1 += (x - l1) * cut
		l2 += (x - l2) * cut * 0.25
		out[i] = (l1 - l2) * pow(sin(PI * u), 2.0)
	return out


## Tom com varredura exponencial de altura.
static func _tone(dur: float, f0: float, f1: float, tau: float, attack: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		ph += TAU * f0 * pow(f1 / f0, u) / RATE
		out[i] = sin(ph) * minf(t / maxf(attack, 1e-4), 1.0) * exp(-t / tau)
	return out


## Energia: zumbido rico (harmônicos) com tremolo, e chiado.
static func _energy(rng: RandomNumberGenerator, dur: float, f: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var hiss := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * f * (1.0 + 0.01 * sin(TAU * 5.0 * t)) / RATE
		var s := 0.0
		for k in range(1, 7):
			s += sin(ph * k) / k
		hiss += (rng.randf_range(-1.0, 1.0) - hiss) * 0.6
		var env := minf(t / 0.02, 1.0) * exp(-t / (dur * 0.45))
		out[i] = (s * (0.75 + 0.25 * sin(TAU * 12.0 * t)) + hiss * 0.15) * env
	return out


## Sino: parciais inarmônicos que decaem em tempos diferentes.
static func _bell(dur: float, f: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var parts := [[1.0, 1.0, 0.5], [2.76, 0.5, 0.25], [5.4, 0.3, 0.12], [8.93, 0.15, 0.06]]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for p in parts:
			s += sin(TAU * f * float(p[0]) * t) * float(p[1]) * exp(-t / float(p[2]))
		out[i] = s * minf(t / 0.003, 1.0)
	return out


## Passo: ruído abafado (corte), batida grave opcional e "grão" (areia, neve).
static func _step(rng: RandomNumberGenerator, dur: float, cut: float, tau: float, knock_f: float, grain: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	var gate := 1.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cut
		if grain > 0.0 and i % 90 == 0:
			gate = 1.0 - grain * rng.randf()
		var s := lp * gate * minf(t / 0.003, 1.0) * exp(-t / tau)
		if knock_f > 0.0:
			ph += TAU * knock_f / RATE
			s += sin(ph) * exp(-t / (tau * 0.8)) * 0.6
		out[i] = s
	return out


## Trovão: estalo (perto) e ronco grave que rola, com repiques.
static func _thunder(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var roll := 0.0
	var roll_t := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.06
		lp2 += (lp - lp2) * 0.06
		if t >= roll_t:
			roll = rng.randf_range(0.4, 1.0)
			roll_t = t + rng.randf_range(0.15, 0.5)
		var env := minf(t / 0.02, 1.0) * exp(-t / (dur * 0.35)) * lerpf(0.6, 1.0, roll)
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t / 0.05) * 0.5
		out[i] = lp2 * 3.0 * env + crack
	return out


## Pássaros: dois ou três piados (varreduras agudas).
static func _chirps(rng: RandomNumberGenerator, pitch: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(0.7))
	var at := 0.0
	for k in rng.randi_range(2, 4):
		var f0 := rng.randf_range(2600.0, 3800.0) * pitch
		_mix(out, _tone(rng.randf_range(0.05, 0.1), f0, f0 * rng.randf_range(1.2, 1.6), 0.04, 0.004), at, 0.8)
		at += rng.randf_range(0.09, 0.17)
	return out


## Vento: ruído grave cujo corte sobe e desce devagar (lufadas).
static func _wind(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var l1 := 0.0
	var l2 := 0.0
	var ph := rng.randf() * TAU
	for i in n:
		var t := float(i) / RATE
		var cut := 0.02 + 0.05 * (0.5 + 0.5 * sin(TAU * t / dur * 2.0 + ph))
		var x := rng.randf_range(-1.0, 1.0)
		l1 += (x - l1) * cut
		l2 += (l1 - l2) * cut
		out[i] = l2 * (0.7 + 0.3 * sin(TAU * t / dur * 3.0 + ph * 2.0))
	return out


## Chuva: chiado claro e gotas.
static func _rain(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := _n(dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var hp := 0.0
	var prev := 0.0
	for i in n:
		var x := rng.randf_range(-1.0, 1.0)
		hp += ((x - prev) - hp) * 0.5
		prev = x
		var drop := 0.0
		if rng.randf() < 0.004:
			drop = rng.randf_range(-1.0, 1.0)
		out[i] = hp * 0.5 + drop
	return out


static func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: float, gain: float) -> void:
	var o := int(at * RATE)
	for i in src.size():
		if o + i >= dst.size():
			break
		dst[o + i] += src[i] * gain


static func _normalize(a: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for x in a:
		m = maxf(m, absf(x))
	if m <= 1e-9:
		return
	var k := peak / m
	for i in a.size():
		a[i] *= k


## Envelope RMS em janelas (para testes e para o painel de áudio).
static func rms_windows(a: PackedFloat32Array, windows: int) -> Array:
	var out := []
	var w := maxi(a.size() / windows, 1)
	for k in windows:
		var s := 0.0
		var c := 0
		for i in range(k * w, mini((k + 1) * w, a.size())):
			s += a[i] * a[i]
			c += 1
		out.append(sqrt(s / maxf(c, 1)))
	return out
