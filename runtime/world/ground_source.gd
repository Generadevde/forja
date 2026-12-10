class_name GroundSource
extends RefCounted
## Chão contínuo para o SimWorld (terreno do Mundo Principal plano ou superfície do planeta).
## O SimWorld só pergunta a altura do chão andável em coordenadas "globais" do chão
## (para o planeta: o referencial local da origem flutuante).

var half := 1.0e12          # limite do mundo (o plano tem borda; o planeta não)


## Altura do chão andável (a mesma triangulação da malha visível).
func surface_at(_gx: float, _gz: float) -> float:
	return 0.0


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

