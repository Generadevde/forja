class_name WorldCoords
extends RefCounted
## Coordenadas do Mundo Principal (Era dos Universos Vivos, §03–04). O mundo é dividido em chunks
## de CHUNK metros; uma posição persistente é (chunk, local), nunca um float gigante. Na execução,
## o SimWorld trabalha em metros LOCAIS relativos a uma origem (o centro do chunk onde a sessão
## começou): assim a precisão do float continua boa longe do centro do mundo.

const CHUNK := 256.0
## Presets do documento (chunks por eixo). Tamanho é espaço disponível, não o que fica carregado.
const PRESETS := {"compacto": 32, "regional": 64, "grande": 128, "continental": 256, "epico": 512, "colossal": 1024}
const PRESET_ROTULO := {"compacto": "Compacto (8,2 km)", "regional": "Regional (16,4 km)", "grande": "Grande (32,8 km)",
	"continental": "Continental (65,5 km)", "epico": "Épico (131,1 km)", "colossal": "Colossal (262,1 km)"}


static func chunk_of(gx: float, gz: float) -> Vector2i:
	return Vector2i(floori(gx / CHUNK), floori(gz / CHUNK))


static func key(c: Vector2i) -> String:
	return "%d_%d" % [c.x, c.y]


static func from_key(k: String) -> Vector2i:
	var p := k.split("_")
	return Vector2i(int(p[0]), int(p[1]))


## Posição global (metros, centro do mundo = 0) → forma persistente.
static func to_persistent(g: Vector3) -> Dictionary:
	var c := chunk_of(g.x, g.z)
	return {"chunk": [c.x, c.y], "local": [g.x - c.x * CHUNK, g.y, g.z - c.y * CHUNK]}


static func from_persistent(d: Dictionary) -> Vector3:
	var c: Array = d.get("chunk", [0, 0])
	var l: Array = d.get("local", [0.0, 0.0, 0.0])
	return Vector3(float(c[0]) * CHUNK + float(l[0]), float(l[1]), float(c[1]) * CHUNK + float(l[2]))


## Metade do lado do mundo em metros (o mundo vai de -half a +half nos dois eixos).
static func half_extent(chunks_per_axis: int) -> float:
	return chunks_per_axis * CHUNK * 0.5


static func in_bounds(gx: float, gz: float, chunks_per_axis: int) -> bool:
	var h := half_extent(chunks_per_axis)
	return gx >= -h and gx < h and gz >= -h and gz < h
