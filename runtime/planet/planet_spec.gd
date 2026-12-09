class_name PlanetSpec
extends RefCounted
## Configuração de um planeta (Anexo VI, §192). O Mundo Principal tem por padrão o TAMANHO de
## Júpiter (raio médio 69.911 km), com superfície sólida, oceanos e atmosfera configuráveis —
## não a composição nem a gravidade de Júpiter: a gravidade vem das regras do universo.
##
## Números derivados (circunferência, área, chunks por face) são calculados, não guardados:
## nada aqui cresce com o tamanho do planeta.

const JUPITER_RAIO_M := 69911000.0
const CHUNK_M := 256.0
const PADRAO := {
	"nome": "Mundo Principal", "raio_m": JUPITER_RAIO_M, "chunk_m": CHUNK_M,
	"gravidade": 9.8, "atmosfera": "respiravel", "temperatura_media_c": 15.0,
	"dia_horas": 24.0, "ano_dias": 365.0, "inclinacao_graus": 23.0, "luas": 3,
	"oceanos": 0.62, "continentes": "muitos", "fenomenos": [], "leis": {},
}

var data: Dictionary = {}


func _init(d: Dictionary = {}) -> void:
	data = PADRAO.duplicate(true)
	for k in d:
		data[k] = d[k]


static func jupiter() -> PlanetSpec:
	return PlanetSpec.new()


func radius() -> float:
	return float(data.raio_m)


func chunk_m() -> float:
	return float(data.chunk_m)


func diameter() -> float:
	return radius() * 2.0


func circumference() -> float:
	return TAU * radius()


func area_m2() -> float:
	return 4.0 * PI * radius() * radius()


## Chunks por aresta de face: a área de cada face (1/6 da esfera) dividida em células de
## ~chunk_m de lado EM MÉDIA (equiangular: perto dos cantos são um pouco menores).
func chunks_per_face_edge() -> int:
	return maxi(1, roundi(sqrt(area_m2() / 6.0) / chunk_m()))


## Capacidade teórica em chunks (não é nada alocado).
func chunk_capacity() -> int:
	var n := chunks_per_face_edge()
	return 6 * n * n


## Nível da quadtree em que um nó tem mais ou menos o tamanho de um chunk.
func chunk_level() -> int:
	return int(ceil(log(float(chunks_per_face_edge())) / log(2.0)))


func gravity() -> float:
	return float(data.get("gravidade", 9.8))


func to_dict() -> Dictionary:
	return data.duplicate(true)


## Resumo legível para a interface e para os testes.
func summary() -> String:
	return "%s: raio %s km, circunferência %s km, área %.1f bilhões de km², %s chunks de ~%.0f m (%s por aresta de face)" % [
		data.nome, _thousands(roundi(radius() / 1000.0)), _thousands(roundi(circumference() / 1000.0)),
		area_m2() / 1e15, _thousands(chunk_capacity()), chunk_m(), _thousands(chunks_per_face_edge())]


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
