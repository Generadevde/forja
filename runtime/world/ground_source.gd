class_name GroundSource
extends RefCounted
## Chão contínuo para o SimWorld (terreno do Mundo Principal plano ou superfície do planeta).
## O SimWorld só pergunta a altura do chão andável em coordenadas "globais" do chão
## (para o planeta: o referencial local da origem flutuante).

var half := 1.0e12          # limite do mundo (o plano tem borda; o planeta não)


## Altura do chão andável (a mesma triangulação da malha visível).
func surface_at(_gx: float, _gz: float) -> float:
	return 0.0


## Altura (no mesmo referencial do chão) da superfície da água em (x, z); -INF = seco.
func water_at(_gx: float, _gz: float) -> float:
	return -INF


## Material do chão para o som dos passos e das quedas (Anexo VIII §299): grama, terra, areia,
## neve, pedra, agua. O padrão (arena) é pedra.
func material_at(_gx: float, _gz: float) -> String:
	return "pedra"


## Bioma → material sonoro do chão.
static func material_of_biome(b: String) -> String:
	match b:
		"campo", "floresta", "pantano":
			return "grama"
		"deserto", "praia":
			return "areia"
		"neve", "geleira":
			return "neve"
		"montanha", "vulcanico":
			return "pedra"
		"oceano", "agua", "lago", "rio":
			return "agua"
	return "terra"


## Clima do lugar para o tempo (WeatherSystem): {t: °C no lugar, umidade 0..1, elev: m} e onde
## (unidades de ~300 km, para as frentes andarem pelo mundo). Padrão: temperado, ao nível do mar.
func place_climate(_gx: float, _gz: float) -> Dictionary:
	return {"t": 16.0, "umidade": 0.5, "elev": 0.0, "onde": Vector3.ZERO, "lat": 35.0, "fuso_h": 0.0}


## Norte no lugar (no referencial da simulação): para o caminho do sol no céu.
func north_at(_gx: float, _gz: float) -> Vector3:
	return Vector3(0.0, 0.0, -1.0)

