class_name PlanetCoord
extends RefCounted
## Localização planetária de alta precisão (Anexo VI, §195): face da esfera cúbica, chunk na
## face (inteiros de 64 bits), posição local em metros no plano tangente do centro do chunk e
## altitude. Converte para a posição global em precisão dupla e volta, sem perder milímetros.
##
## Eixos locais do chunk (iguais em toda a face, contínuos entre chunks vizinhos da mesma face):
##   x = ao longo de U da face, y = para cima (radial), z = contra V da face (U × N = −V).

var face := 0
var i := 0
var j := 0
var x := 0.0          # metros no plano tangente do centro do chunk
var z := 0.0
var h := 0.0          # altitude sobre o raio médio (metros)


static func make(f: int, ci: int, cj: int, lx: float = 0.0, lz: float = 0.0, alt: float = 0.0) -> PlanetCoord:
	var c := PlanetCoord.new()
	c.face = f
	c.i = ci
	c.j = cj
	c.x = lx
	c.z = lz
	c.h = alt
	return c


# ------------------------------------------------------------------ chunks

static func chunk_center_dir(spec: PlanetSpec, f: int, ci: int, cj: int) -> PackedFloat64Array:
	var n := float(spec.chunks_per_face_edge())
	return PlanetMath.face_to_dir(f, -1.0 + (2.0 * ci + 1.0) / n, -1.0 + (2.0 * cj + 1.0) / n)


## Referencial do chunk: centro (direção), eixo x e eixo z no plano tangente.
static func chunk_frame(spec: PlanetSpec, f: int, ci: int, cj: int) -> Dictionary:
	var c := chunk_center_dir(spec, f, ci, cj)
	var u := PlanetMath.face_u(f)
	var ex := PlanetMath.normalized(PlanetMath.mad(u, c, -PlanetMath.dot(u, c)))
	var ez := PlanetMath.cross(ex, c)
	return {"c": c, "ex": ex, "ez": ez}


## Chunk (i, j) da face que contém (s, t).
static func chunk_of_st(spec: PlanetSpec, s: float, t: float) -> Vector2i:
	var n := spec.chunks_per_face_edge()
	return Vector2i(clampi(int(floor((s + 1.0) * 0.5 * n)), 0, n - 1), clampi(int(floor((t + 1.0) * 0.5 * n)), 0, n - 1))


## Chave única do chunk num inteiro de 64 bits: face·N² + j·N + i.
func chunk_key(spec: PlanetSpec) -> int:
	var n := spec.chunks_per_face_edge()
	return face * n * n + j * n + i


static func key_to_chunk(spec: PlanetSpec, key: int) -> Array:
	var n := spec.chunks_per_face_edge()
	var f := key / (n * n)
	var r := key % (n * n)
	return [f, r % n, r / n]


# ------------------------------------------------------------------ conversões

static func from_global(spec: PlanetSpec, p: PackedFloat64Array) -> PlanetCoord:
	var r := PlanetMath.length(p)
	var d := PlanetMath.normalized(p)
	var fst := PlanetMath.dir_to_face(d)
	var ch := chunk_of_st(spec, float(fst[1]), float(fst[2]))
	var c := make(int(fst[0]), ch.x, ch.y, 0.0, 0.0, r - spec.radius())
	c._set_local_from_dir(spec, d)
	return c


func _set_local_from_dir(spec: PlanetSpec, d: PackedFloat64Array) -> void:
	var fr := chunk_frame(spec, face, i, j)
	var cdir: PackedFloat64Array = fr.c
	var R := spec.radius()
	var k := PlanetMath.dot(d, cdir)
	# Gnomônica no plano tangente do centro do chunk: exata e inversível.
	var q := PlanetMath.scale(d, R / maxf(k, 1e-9))
	var off := PlanetMath.mad(q, cdir, -R)
	x = PlanetMath.dot(off, fr.ex)
	z = PlanetMath.dot(off, fr.ez)


## Direção unitária (do centro do planeta) deste ponto.
func direction(spec: PlanetSpec) -> PackedFloat64Array:
	var fr := chunk_frame(spec, face, i, j)
	var R := spec.radius()
	var q := PlanetMath.add(PlanetMath.scale(fr.c, R), PlanetMath.add(PlanetMath.scale(fr.ex, x), PlanetMath.scale(fr.ez, z)))
	return PlanetMath.normalized(q)


func to_global(spec: PlanetSpec) -> PackedFloat64Array:
	return PlanetMath.scale(direction(spec), spec.radius() + h)


static func from_lat_lon(spec: PlanetSpec, lat: float, lon: float, alt: float = 0.0) -> PlanetCoord:
	return from_global(spec, PlanetMath.scale(PlanetMath.dir_from_lat_lon(lat, lon), spec.radius() + alt))


func lat_lon(spec: PlanetSpec) -> PackedFloat64Array:
	return PlanetMath.lat_lon(direction(spec))


## Reancora no chunk certo depois de x/z passarem da borda (andar muito pelo plano tangente).
func normalize_chunk(spec: PlanetSpec) -> PlanetCoord:
	return from_global(spec, to_global(spec))


## Anda dx, dz metros no plano tangente do chunk e reancora (pode trocar de chunk e de face).
func moved(spec: PlanetSpec, dx: float, dz: float) -> PlanetCoord:
	var c := make(face, i, j, x + dx, z + dz, h)
	return c.normalize_chunk(spec)


# ------------------------------------------------------------------ distâncias (§213)

## Distância pela superfície (grande círculo no raio médio).
func surface_distance(spec: PlanetSpec, other: PlanetCoord) -> float:
	return spec.radius() * PlanetMath.angle(direction(spec), other.direction(spec))


## Distância em linha reta (atravessando o planeta), em precisão dupla.
func straight_distance(spec: PlanetSpec, other: PlanetCoord) -> float:
	return PlanetMath.distance(to_global(spec), other.to_global(spec))


# ------------------------------------------------------------------ persistência

func to_dict() -> Dictionary:
	return {"f": face, "i": i, "j": j, "x": x, "z": z, "h": h}


static func from_dict(d: Dictionary) -> PlanetCoord:
	return make(int(d.get("f", 0)), int(d.get("i", 0)), int(d.get("j", 0)), float(d.get("x", 0.0)), float(d.get("z", 0.0)), float(d.get("h", 0.0)))


func describe(spec: PlanetSpec) -> String:
	var ll := lat_lon(spec)
	return "face %s, chunk %d,%d (+%.1f m, %.1f m), %.5f°%s %.5f°%s, altitude %.1f m" % [
		PlanetMath.FACE_ROTULO[face], i, j, x, z, absf(ll[0]), "N" if ll[0] >= 0.0 else "S", absf(ll[1]), "L" if ll[1] >= 0.0 else "O", h]
