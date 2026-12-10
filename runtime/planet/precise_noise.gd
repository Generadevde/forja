class_name PreciseNoise
extends RefCounted
## Ruído de gradiente 3D (Perlin) em PRECISÃO DUPLA, com a rede em inteiros de 64 bits (Anexo VI,
## §195; decisão 117). O FastNoiseLite recebe coordenadas de 32 bits: a 70 mil km do centro do
## planeta isso erra ~8 m e o relevo vira degraus. Aqui a célula da rede é um inteiro exato e
## só a fração (0..1) vai para a conta — o mesmo detalhe em qualquer ponto do planeta, sem
## costura entre faces nem nos polos.

const GRAD := [[1, 1, 0], [-1, 1, 0], [1, -1, 0], [-1, -1, 0], [1, 0, 1], [-1, 0, 1], [1, 0, -1], [-1, 0, -1],
	[0, 1, 1], [0, -1, 1], [0, 1, -1], [0, -1, -1]]

var seed_value := 1


func _init(p_seed: int = 1) -> void:
	seed_value = p_seed & 0x7FFFFFFF


## Hash de um ponto da rede (sem estouro de 64 bits: produtos mantidos abaixo de 2^62).
func _hash(x: int, y: int, z: int) -> int:
	var h := ((x & 0x3FFFFFFF) * 73856093) ^ ((y & 0x3FFFFFFF) * 19349663) ^ ((z & 0x3FFFFFFF) * 83492791) ^ (seed_value * 2654435)
	h &= 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x45d9f3b) & 0xFFFFFFFF
	h ^= h >> 16
	h = (h * 0x45d9f3b) & 0xFFFFFFFF
	h ^= h >> 16
	return h


func _grad(x: int, y: int, z: int, fx: float, fy: float, fz: float) -> float:
	var g: Array = GRAD[_hash(x, y, z) % 12]
	return float(g[0]) * fx + float(g[1]) * fy + float(g[2]) * fz


static func _fade(t: float) -> float:
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


## Ruído em (x, y, z) em metros com comprimento de onda `wave` (−1..1 aproximadamente).
func noise(x: float, y: float, z: float, wave: float) -> float:
	var sx := x / wave
	var sy := y / wave
	var sz := z / wave
	var ix := int(floor(sx))
	var iy := int(floor(sy))
	var iz := int(floor(sz))
	var fx := sx - ix
	var fy := sy - iy
	var fz := sz - iz
	var u := _fade(fx)
	var v := _fade(fy)
	var w := _fade(fz)
	var n000 := _grad(ix, iy, iz, fx, fy, fz)
	var n100 := _grad(ix + 1, iy, iz, fx - 1.0, fy, fz)
	var n010 := _grad(ix, iy + 1, iz, fx, fy - 1.0, fz)
	var n110 := _grad(ix + 1, iy + 1, iz, fx - 1.0, fy - 1.0, fz)
	var n001 := _grad(ix, iy, iz + 1, fx, fy, fz - 1.0)
	var n101 := _grad(ix + 1, iy, iz + 1, fx - 1.0, fy, fz - 1.0)
	var n011 := _grad(ix, iy + 1, iz + 1, fx, fy - 1.0, fz - 1.0)
	var n111 := _grad(ix + 1, iy + 1, iz + 1, fx - 1.0, fy - 1.0, fz - 1.0)
	var x00 := lerpf(n000, n100, u)
	var x10 := lerpf(n010, n110, u)
	var x01 := lerpf(n001, n101, u)
	var x11 := lerpf(n011, n111, u)
	return lerpf(lerpf(x00, x10, v), lerpf(x01, x11, v), w)


## fBm: `octaves` camadas, cada uma com metade do comprimento de onda e `gain` da amplitude.
func fbm(p: PackedFloat64Array, wave: float, octaves: int, gain: float = 0.5) -> float:
	var total := 0.0
	var amp := 1.0
	var norm := 0.0
	var wl := wave
	for o in octaves:
		# Cada oitava desloca a rede (evita artefatos alinhados na origem).
		total += noise(p[0] + 1013.0 * o, p[1] - 1733.0 * o, p[2] + 977.0 * o, wl) * amp
		norm += amp
		amp *= gain
		wl *= 0.5
	return total / norm


## Cristas (1 − |ruído|)², para cordilheiras.
func ridged(p: PackedFloat64Array, wave: float, octaves: int) -> float:
	var total := 0.0
	var amp := 1.0
	var norm := 0.0
	var wl := wave
	for o in octaves:
		var r := 1.0 - absf(noise(p[0] - 517.0 * o, p[1] + 311.0 * o, p[2] + 2087.0 * o, wl))
		total += r * r * amp
		norm += amp
		amp *= 0.5
		wl *= 0.5
	return total / norm
