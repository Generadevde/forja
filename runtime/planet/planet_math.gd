class_name PlanetMath
extends RefCounted
## Matemática do planeta (Anexo VI, §193 e §195) em PRECISÃO DUPLA.
##
## No GDScript, `float` é de 64 bits, mas `Vector3` é de 32 bits: num planeta de 70 mil km de
## raio, um Vector3 erra metros. Por isso as posições planetárias usam PackedFloat64Array [x, y, z]
## (metros, centro do planeta na origem, Y para o polo norte). Vector3 só aparece depois de
## converter para o referencial local (LocalFrame), perto da origem física do Godot.
##
## Esfera cúbica equiangular: 6 faces, coordenadas (s, t) em [-1, 1] por face, e
## direção = normalizar(N + tan(s·π/4)·U + tan(t·π/4)·V). A tangente iguala os ângulos ao longo
## da face (bem menos distorção de área do que a projeção gnomônica simples).

const FACES := 6
const FACE_ROTULO := ["+X", "−X", "+Y (polo norte)", "−Y (polo sul)", "+Z", "−Z"]
## Normal, eixo U e eixo V de cada face (U × V = N).
const FACE_N := [[1.0, 0.0, 0.0], [-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, -1.0, 0.0], [0.0, 0.0, 1.0], [0.0, 0.0, -1.0]]
const FACE_U := [[0.0, 0.0, -1.0], [0.0, 0.0, 1.0], [1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [-1.0, 0.0, 0.0]]
const FACE_V := [[0.0, 1.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0], [0.0, 1.0, 0.0]]


# ------------------------------------------------------------------ vetores em precisão dupla

static func v(x: float, y: float, z: float) -> PackedFloat64Array:
	return PackedFloat64Array([x, y, z])


static func of(a: Array) -> PackedFloat64Array:
	return PackedFloat64Array([float(a[0]), float(a[1]), float(a[2])])


static func add(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] + b[0], a[1] + b[1], a[2] + b[2]])


static func sub(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] - b[0], a[1] - b[1], a[2] - b[2]])


static func scale(a: PackedFloat64Array, k: float) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] * k, a[1] * k, a[2] * k])


## a + b·k (sem vetor temporário para b·k).
static func mad(a: PackedFloat64Array, b: PackedFloat64Array, k: float) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k])


static func dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


static func cross(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]])


static func length(a: PackedFloat64Array) -> float:
	return sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


static func normalized(a: PackedFloat64Array) -> PackedFloat64Array:
	var l := length(a)
	if l <= 0.0:
		return PackedFloat64Array([0.0, 1.0, 0.0])
	return PackedFloat64Array([a[0] / l, a[1] / l, a[2] / l])


static func distance(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return length(sub(a, b))


## Ângulo entre direções, estável para ângulos minúsculos e para antípodas (atan2, não acos).
static func angle(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return atan2(length(cross(a, b)), dot(a, b))


## Interpolação esférica entre direções unitárias (rotas geodésicas).
static func slerp(a: PackedFloat64Array, b: PackedFloat64Array, u: float) -> PackedFloat64Array:
	var th := angle(a, b)
	if th < 1e-12:
		return a
	var s := sin(th)
	if s < 1e-12:
		# Antípodas: qualquer grande círculo serve; escolhe um perpendicular estável.
		var ax := perpendicular(a)
		var ang := PI * u
		return normalized(add(scale(a, cos(ang)), scale(ax, sin(ang))))
	return normalized(add(scale(a, sin((1.0 - u) * th) / s), scale(b, sin(u * th) / s)))


static func perpendicular(a: PackedFloat64Array) -> PackedFloat64Array:
	var ref := v(0, 1, 0) if absf(a[1]) < 0.9 else v(1, 0, 0)
	return normalized(cross(a, ref))


static func to_vec3(a: PackedFloat64Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func to_array(a: PackedFloat64Array) -> Array:
	return [a[0], a[1], a[2]]


# ------------------------------------------------------------------ esfera cúbica

static func face_n(f: int) -> PackedFloat64Array:
	return of(FACE_N[f])


static func face_u(f: int) -> PackedFloat64Array:
	return of(FACE_U[f])


static func face_v(f: int) -> PackedFloat64Array:
	return of(FACE_V[f])


## Direção unitária do ponto (s, t) da face f. Aceita |s|, |t| um pouco além de 1 (cai na face
## vizinha) — é assim que se acha vizinho do outro lado da aresta.
static func face_to_dir(f: int, s: float, t: float) -> PackedFloat64Array:
	var a := tan(clampf(s, -1.99, 1.99) * PI * 0.25)
	var b := tan(clampf(t, -1.99, 1.99) * PI * 0.25)
	var n := face_n(f)
	var u := face_u(f)
	var w := face_v(f)
	return normalized(PackedFloat64Array([n[0] + a * u[0] + b * w[0], n[1] + a * u[1] + b * w[1], n[2] + a * u[2] + b * w[2]]))


## Face cuja normal é a maior componente da direção (empate decidido sempre do mesmo jeito).
static func face_of(d: PackedFloat64Array) -> int:
	var ax := absf(d[0])
	var ay := absf(d[1])
	var az := absf(d[2])
	if ax >= ay and ax >= az:
		return 0 if d[0] >= 0.0 else 1
	if ay >= az:
		return 2 if d[1] >= 0.0 else 3
	return 4 if d[2] >= 0.0 else 5


## Direção → [face, s, t] com s, t em [-1, 1].
static func dir_to_face(d: PackedFloat64Array) -> Array:
	var f := face_of(d)
	var major := dot(d, face_n(f))
	var a := dot(d, face_u(f)) / major
	var b := dot(d, face_v(f)) / major
	return [f, clampf(atan(a) * 4.0 / PI, -1.0, 1.0), clampf(atan(b) * 4.0 / PI, -1.0, 1.0)]


# ------------------------------------------------------------------ geografia

## Latitude e longitude (graus, precisão dupla) de uma direção: [lat, lon].
## Polo norte = +Y; longitude 0 = +Z; longitude positiva para +X.
static func lat_lon(d: PackedFloat64Array) -> PackedFloat64Array:
	var n := normalized(d)
	return PackedFloat64Array([rad_to_deg(asin(clampf(n[1], -1.0, 1.0))), rad_to_deg(atan2(n[0], n[2]))])


## Latitude/longitude em graus (precisão dupla, sem Vector2) → direção unitária.
static func dir_from_lat_lon(lat_deg: float, lon_deg: float) -> PackedFloat64Array:
	var la := deg_to_rad(lat_deg)
	var lo := deg_to_rad(lon_deg)
	return v(cos(la) * sin(lo), sin(la), cos(la) * cos(lo))


## Norte geográfico no plano tangente de `up` (zero perto dos polos, onde não há "norte").
static func north_at(up: PackedFloat64Array) -> PackedFloat64Array:
	var pole := v(0, 1, 0)
	var t := sub(pole, scale(up, dot(pole, up)))
	var l := length(t)
	return scale(t, 1.0 / l) if l > 1e-12 else v(0, 0, 0)
