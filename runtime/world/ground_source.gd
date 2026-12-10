class_name GroundSource
extends RefCounted
## Chão contínuo para o SimWorld (terreno do Mundo Principal plano ou superfície do planeta).
## O SimWorld só pergunta a altura do chão andável em coordenadas "globais" do chão
## (para o planeta: o referencial local da origem flutuante).

var half := 1.0e12          # limite do mundo (o plano tem borda; o planeta não)


## Altura do chão andável (a mesma triangulação da malha visível).
func surface_at(_gx: float, _gz: float) -> float:
	return 0.0
