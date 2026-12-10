class_name LocalFrame
extends RefCounted
## Referencial local + origem flutuante (Anexo VI, §195–196).
##
## A física do Godot roda em Vector3 de 32 bits perto da origem. Um LocalFrame liga essa origem
## a um ponto do planeta (precisão dupla) com eixos próprios: y = para cima naquele ponto
## (radial), x = eixo U da face projetado no plano tangente, z = x × y. Longe da origem, o
## "para cima" de verdade se inclina com a curvatura — `up_at` e `gravity_at` dão o vetor certo
## em cada lugar (não existe vertical global fixa).
##
## Mudar a origem (`rebase_transform`) é uma transformação rígida: posições, velocidades,
## direções e câmeras passam pelo mesmo Transform3D, e a posição verdadeira no planeta não muda.

var spec: PlanetSpec
var origin := PackedFloat64Array([0.0, 0.0, 0.0])
var ex := PackedFloat64Array([1.0, 0.0, 0.0])
var ey := PackedFloat64Array([0.0, 1.0, 0.0])
var ez := PackedFloat64Array([0.0, 0.0, 1.0])
var face := 0


## Referencial com origem no ponto do planeta (na altitude dada; padrão: no raio médio).
static func at_global(p_spec: PlanetSpec, p: PackedFloat64Array, alt: float = 0.0) -> LocalFrame:
	var fr := LocalFrame.new()
	fr.spec = p_spec
	var up := PlanetMath.normalized(p)
	fr.face = PlanetMath.face_of(up)
	fr.origin = PlanetMath.scale(up, p_spec.radius() + alt)
	fr.ey = up
	var u := PlanetMath.face_u(fr.face)
	fr.ex = PlanetMath.normalized(PlanetMath.mad(u, up, -PlanetMath.dot(u, up)))
	fr.ez = PlanetMath.cross(fr.ex, up)
	return fr


## Referencial com o eixo x o mais parecido possível com `ref_ex` (transporte paralelo): ao
## trocar a origem andando, os eixos quase não giram — a câmera e as direções não dão saltos,
## nem ao cruzar a aresta entre duas faces.
static func at_global_aligned(p_spec: PlanetSpec, p: PackedFloat64Array, ref_ex: PackedFloat64Array, alt: float = 0.0) -> LocalFrame:
	var fr := at_global(p_spec, p, alt)
	var ex := PlanetMath.mad(ref_ex, fr.ey, -PlanetMath.dot(ref_ex, fr.ey))
	if PlanetMath.length(ex) > 1e-6:
		fr.ex = PlanetMath.normalized(ex)
		fr.ez = PlanetMath.cross(fr.ex, fr.ey)
	return fr


static func at_coord(p_spec: PlanetSpec, c: PlanetCoord, alt: float = 0.0) -> LocalFrame:
	return at_global(p_spec, c.to_global(p_spec), alt)


func to_local(p: PackedFloat64Array) -> Vector3:
	var d := PlanetMath.sub(p, origin)
	return Vector3(PlanetMath.dot(d, ex), PlanetMath.dot(d, ey), PlanetMath.dot(d, ez))


func to_global(l: Vector3) -> PackedFloat64Array:
	return PackedFloat64Array([
		origin[0] + ex[0] * l.x + ey[0] * l.y + ez[0] * l.z,
		origin[1] + ex[1] * l.x + ey[1] * l.y + ez[1] * l.z,
		origin[2] + ex[2] * l.x + ey[2] * l.y + ez[2] * l.z])


## Direção global (precisão dupla) → direção nos eixos deste referencial.
func dir_to_local(d: PackedFloat64Array) -> Vector3:
	return Vector3(PlanetMath.dot(d, ex), PlanetMath.dot(d, ey), PlanetMath.dot(d, ez))


func dir_to_global(l: Vector3) -> PackedFloat64Array:
	return PackedFloat64Array([ex[0] * l.x + ey[0] * l.y + ez[0] * l.z, ex[1] * l.x + ey[1] * l.y + ez[1] * l.z, ex[2] * l.x + ey[2] * l.y + ez[2] * l.z])


## "Para cima" verdadeiro (radial) num ponto local.
func up_at(l: Vector3) -> Vector3:
	return dir_to_local(PlanetMath.normalized(to_global(l))).normalized()


## Gravidade radial em direção ao centro do planeta, com a intensidade das regras do universo.
func gravity_at(l: Vector3, g: float = -1.0) -> Vector3:
	return -up_at(l) * (spec.gravity() if g < 0.0 else g)


func altitude_at(l: Vector3) -> float:
	return PlanetMath.length(to_global(l)) - spec.radius()


func coord_at(l: Vector3) -> PlanetCoord:
	return PlanetCoord.from_global(spec, to_global(l))


## Norte geográfico nos eixos locais (para bússola e mapa); zero exatamente nos polos.
func north_at(l: Vector3) -> Vector3:
	var g := PlanetMath.normalized(to_global(l))
	return dir_to_local(PlanetMath.north_at(g))


## Transformação rígida que leva coordenadas deste referencial para `other` (nova origem):
## novo = T * antigo, e vetores (velocidade, direção) = T.basis * antigo.
func rebase_transform(other: LocalFrame) -> Transform3D:
	var b := Basis(other.dir_to_local(ex), other.dir_to_local(ey), other.dir_to_local(ez))
	return Transform3D(b, other.to_local(origin))


## Quando o foco (jogador, câmera) se afasta mais que `limite` metros da origem, devolve o novo
## referencial (no chão sob o foco); senão, null.
func maybe_rebase(focus: Vector3, limite: float = 2048.0) -> LocalFrame:
	# Voando alto (§203), a origem sobe junto com o foco: longe do chão, a física continua
	# perto do zero (precisão de 32 bits) e o chão fica lá embaixo, em y negativo. Perto do
	# chão, a origem volta ao nível médio.
	var g := to_global(focus)
	var alt := PlanetMath.length(g) - spec.radius()
	var want_alt := 0.0 if alt < limite * 2.0 else alt
	var origin_alt := PlanetMath.length(origin) - spec.radius()
	var far := Vector2(focus.x, focus.z).length() >= limite or absf(focus.y) >= limite * 4.0
	if not far and absf(want_alt - origin_alt) <= limite * 2.0:
		return null
	return LocalFrame.at_global_aligned(spec, g, ex, want_alt)


func to_dict() -> Dictionary:
	return {"origem": PlanetMath.to_array(origin), "face": face, "ex": PlanetMath.to_array(ex)}


static func from_dict(p_spec: PlanetSpec, d: Dictionary) -> LocalFrame:
	var o := PlanetMath.of(d.get("origem", [0.0, p_spec.radius(), 0.0]))
	if d.has("ex"):
		return at_global_aligned(p_spec, o, PlanetMath.of(d.ex), PlanetMath.length(o) - p_spec.radius())
	return at_global(p_spec, o, PlanetMath.length(o) - p_spec.radius())
