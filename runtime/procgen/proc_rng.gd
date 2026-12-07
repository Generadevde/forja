class_name ProcRng
extends RefCounted
## RNG determinístico e hierárquico: a mesma seed gera sempre o mesmo conteúdo,
## e cada parte (arena, inimigo 3, onda 7…) tem sua sub-seed estável. Isso permite
## gerar por regiões/partes sem que mudar uma parte altere as outras.

var seed_value: int = 0
var _rng := RandomNumberGenerator.new()


func _init(p_seed: int = 0) -> void:
	seed_value = p_seed
	_rng.seed = p_seed


static func from_text(text: String) -> ProcRng:
	return ProcRng.new(hash(text) & 0x7FFFFFFFFFFF)


## Sub-gerador independente identificado por uma chave.
func sub(key: String) -> ProcRng:
	return ProcRng.new(hash("%d/%s" % [seed_value, key]) & 0x7FFFFFFFFFFF)


func f() -> float:
	return _rng.randf()


func range_f(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func range_i(a: int, b: int) -> int:
	return _rng.randi_range(a, b)


func chance(p: float) -> bool:
	return _rng.randf() < p


func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[_rng.randi_range(0, arr.size() - 1)]


## Escolha ponderada: {opção: peso}.
func weighted(weights: Dictionary) -> Variant:
	var total := 0.0
	for k in weights:
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return null
	var r := _rng.randf() * total
	for k in weights:
		r -= maxf(0.0, float(weights[k]))
		if r <= 0.0:
			return k
	return weights.keys().back()


func shuffle(arr: Array) -> Array:
	var out := arr.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func hex_id(prefix: String, rng_seed: int, key: String) -> String:
	return "%s%x" % [prefix, hash("%d|%s" % [rng_seed, key]) & 0xFFFFFFFFFF]
