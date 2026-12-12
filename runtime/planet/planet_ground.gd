class_name PlanetGround
extends GroundSource
## Chão do planeta para o SimWorld (Anexo VI, §196, §202): responde a altura do chão andável no
## referencial local da origem flutuante, seguindo a MESMA triangulação da malha física de cada
## chunk (grade de 32 em s, t). As alturas vêm das grades que o streaming já calculou (em
## threads); o que ainda não foi carregado é calculado na hora, vértice a vértice, com cache.

const RES := PlanetTerrain.PHYS_RES

var terrain: PlanetTerrain
var frame: LocalFrame
var _grids: Dictionary = {}        # chave do chunk -> PackedFloat64Array (RES+1)²
var _vcache: Dictionary = {}       # vértices avulsos (chunk ainda não carregado)
var queries := 0


func _init(t: PlanetTerrain, fr: LocalFrame) -> void:
	terrain = t
	frame = fr


func set_frame(fr: LocalFrame) -> void:
	frame = fr


func add_grid(key: int, heights: PackedFloat64Array) -> void:
	_grids[key] = heights


func drop_grid(key: int) -> void:
	_grids.erase(key)


func has_grid(key: int) -> bool:
	return _grids.has(key)


func grid_count() -> int:
	return _grids.size()


## Alteração de terreno: as grades tocadas saem (são recalculadas) e o cache avulso também.
func invalidate(keys: Array) -> void:
	for k in keys:
		_grids.erase(int(k))
	_vcache.clear()


func _height(f: int, i: int, j: int, ix: int, iy: int) -> float:
	var key := PlanetCoord.make(f, i, j).chunk_key(terrain.spec)
	var g: Variant = _grids.get(key)
	if g != null:
		return (g as PackedFloat64Array)[iy * (RES + 1) + ix]
	var vk := "%d:%d:%d" % [key, ix, iy]
	if _vcache.has(vk):
		return float(_vcache[vk])
	var b := terrain.chunk_bounds(i, j)
	var h := terrain.height_st(f, PlanetTerrain.lerp_edge(b[0], b[2], ix, RES), PlanetTerrain.lerp_edge(b[1], b[3], iy, RES))
	if _vcache.size() > 60000:
		_vcache.clear()
	_vcache[vk] = h
	return h


func _vertex_local(f: int, i: int, j: int, ix: int, iy: int) -> Vector3:
	var h := _height(f, i, j, ix, iy)
	return frame.to_local(terrain.vertex_global(f, i, j, RES, ix, iy, h))


## Altura (y local) do chão sob (lx, lz) do referencial local.
func surface_at(lx: float, lz: float) -> float:
	queries += 1
	var d := PlanetMath.normalized(frame.to_global(Vector3(lx, 0.0, lz)))
	var fst := PlanetMath.dir_to_face(d)
	var f := int(fst[0])
	var s := float(fst[1])
	var t := float(fst[2])
	var ch := PlanetCoord.chunk_of_st(terrain.spec, s, t)
	var b := terrain.chunk_bounds(ch.x, ch.y)
	var fu := clampf((s - b[0]) / (b[2] - b[0]) * RES, 0.0, RES - 0.000001)
	var fv := clampf((t - b[1]) / (b[3] - b[1]) * RES, 0.0, RES - 0.000001)
	var cx := int(fu)
	var cy := int(fv)
	var u := fu - cx
	var v := fv - cy
	# Mesmo corte da malha: diagonal de (0,1) a (1,0).
	var a0: Vector3
	var a1: Vector3
	var a2: Vector3
	if u + v <= 1.0:
		a0 = _vertex_local(f, ch.x, ch.y, cx, cy)
		a1 = _vertex_local(f, ch.x, ch.y, cx, cy + 1)
		a2 = _vertex_local(f, ch.x, ch.y, cx + 1, cy)
	else:
		a0 = _vertex_local(f, ch.x, ch.y, cx + 1, cy)
		a1 = _vertex_local(f, ch.x, ch.y, cx, cy + 1)
		a2 = _vertex_local(f, ch.x, ch.y, cx + 1, cy + 1)
	var nrm := (a1 - a0).cross(a2 - a0)
	if absf(nrm.y) < 1e-9:
		return (a0.y + a1.y + a2.y) / 3.0
	return a0.y - (nrm.x * (lx - a0.x) + nrm.z * (lz - a0.z)) / nrm.y


## Altura do terreno (metros acima do raio médio) sob o ponto local — para bioma, água, mapa.
func altitude_at(lx: float, lz: float) -> float:
	var g := frame.to_global(Vector3(lx, surface_at(lx, lz), lz))
	return PlanetMath.length(g) - terrain.spec.radius()


## Superfície da água sob o ponto local (mar, lago ou rio), no referencial local; -INF = seco.
## Usa a altura do chão já montado (barata), não o ruído do terreno.
func water_at(lx: float, lz: float) -> float:
	var sy := surface_at(lx, lz)
	var g := frame.to_global(Vector3(lx, sy, lz))
	var R := terrain.spec.radius()
	var alt := PlanetMath.length(g) - R
	if alt >= 0.0 and (terrain.water == null or terrain.water.is_empty()):
		return -INF
	var d := PlanetMath.normalized(g)
	var lv := terrain.water_level_at(d, alt)
	if is_nan(lv):
		return -INF
	return frame.to_local(PlanetMath.scale(d, R + lv)).y


func material_at(lx: float, lz: float) -> String:
	var d := PlanetMath.normalized(frame.to_global(Vector3(lx, 0.0, lz)))
	var h := terrain.height_dir(d)
	if h < 0.0:
		return "agua"
	return GroundSource.material_of_biome(terrain.gen.biome(d, h))


func place_climate(lx: float, lz: float) -> Dictionary:
	var d := PlanetMath.normalized(frame.to_global(Vector3(lx, 0.0, lz)))
	var e := terrain.gen.elevation(d)
	var k := terrain.spec.radius() / 300000.0
	var ll := PlanetMath.lat_lon(d)
	var out := {"t": terrain.gen.temperature(d, e), "umidade": terrain.gen.humidity(d), "elev": maxf(e, 0.0),
		"onde": Vector3(d[0], d[1], d[2]) * k, "lat": ll[0], "fuso_h": ll[1] / 15.0}
	# FM-07: clima e luz que o criador fixou para o lugar.
	var cl := terrain.climate_at(d)
	if not cl.is_empty():
		if not str(cl.get("tempo", "")).is_empty():
			out["imposto"] = str(cl.tempo)
		if float(cl.get("hora", -1.0)) >= 0.0:
			out["hora_fixa"] = float(cl.hora)
	return out


func north_at(lx: float, lz: float) -> Vector3:
	return frame.north_at(Vector3(lx, 0.0, lz))

