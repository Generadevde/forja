class_name WaterView
extends Node3D
## Lagos e rios do criador desenhados (FM-05). Cada água vira UMA malha no seu próprio referencial
## tangente (como as cidades e os pontos de interesse): o lago é uma grade no nível dele, só nas
## quadras onde o chão está abaixo do nível; o rio é uma fita no nível de cada ponto, com espuma
## branca onde cai (cachoeira). Montada quando chega a 4 km; refeita quando a água muda.

const DESENHAR_M := 4000.0
const PASSO_LAGO := 6.0

var terrain: PlanetTerrain
var frame: LocalFrame
var _nodes := {}          # id -> {node, frame, rev}
var _mat: StandardMaterial3D
var _t := 99.0
var _rev := 0


func setup(t: PlanetTerrain, fr: LocalFrame) -> void:
	terrain = t
	frame = fr
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.08
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


## A água mudou (criou, apagou, desfez): refaz tudo na próxima atualização.
func changed() -> void:
	_rev += 1
	_t = 99.0


func update(focus: Vector3, dt: float) -> void:
	_t += dt
	if _t < 1.0 or terrain == null:
		return
	_t = 0.0
	var want := {}
	var R := terrain.spec.radius()
	var fd := PlanetMath.normalized(frame.to_global(focus))
	for b in terrain.water.bodies:
		var c := PlanetMath.of(b.dir) if str(b.tipo) == "lago" else PlanetMath.of(b.pontos[(b.pontos as Array).size() / 2])
		var reach := float(b.get("raio", 0.0)) if str(b.tipo) == "lago" else float((b.pontos as Array).size()) * PlanetWater.RIO_PASSO
		if R * PlanetMath.angle(c, fd) - reach < DESENHAR_M:
			want[str(b.id)] = b
	for id in _nodes.keys():
		if not want.has(id) or int(_nodes[id].rev) != _rev:
			(_nodes[id].node as Node).queue_free()
			_nodes.erase(id)
	for id2 in want:
		if not _nodes.has(id2):
			_build(want[id2])


func _build(b: Dictionary) -> void:
	var mesh: ArrayMesh
	var cf: LocalFrame
	if str(b.tipo) == "lago":
		cf = LocalFrame.at_global(terrain.spec, PlanetMath.of(b.dir))
		mesh = lake_mesh(terrain, b, cf)
	else:
		cf = LocalFrame.at_global(terrain.spec, PlanetMath.of(b.pontos[(b.pontos as Array).size() / 2]))
		mesh = river_mesh(terrain, b, cf)
	var node := MeshInstance3D.new()
	node.name = str(b.id)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mesh != null:
		node.mesh = mesh
		node.material_override = _mat
	node.transform = cf.rebase_transform(frame)
	add_child(node)
	_nodes[str(b.id)] = {"node": node, "frame": cf, "rev": _rev}


func rebase(nf: LocalFrame) -> void:
	frame = nf
	for id in _nodes:
		(_nodes[id].node as Node3D).transform = (_nodes[id].frame as LocalFrame).rebase_transform(nf)


static func _y(t: PlanetTerrain, cf: LocalFrame, d: PackedFloat64Array, lv: float) -> Vector3:
	return cf.to_local(PlanetMath.scale(d, t.spec.radius() + lv))


## Grade do lago no nível: só as quadras com algum canto abaixo do nível, dentro do círculo.
static func lake_mesh(t: PlanetTerrain, b: Dictionary, cf: LocalFrame) -> ArrayMesh:
	var r := float(b.raio)
	var nv := float(b.nivel)
	var n := int(ceil(r * 2.0 / PASSO_LAGO))
	var step := r * 2.0 / float(n)
	var corner := {}
	var dirs := {}
	for iy in n + 1:
		for ix in n + 1:
			var off := Vector3(-r + ix * step, 0.0, -r + iy * step)
			var d := PlanetMath.normalized(cf.to_global(off))
			dirs[iy * (n + 1) + ix] = d
			corner[iy * (n + 1) + ix] = t.height_dir(d) < nv + 0.2 and off.length() <= r + step
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.28, 0.58, 0.78, 0.78)
	var quads := 0
	for iy in n:
		for ix in n:
			var a := iy * (n + 1) + ix
			var ks := [a, a + 1, a + n + 1, a + n + 2]
			if not ks.any(func(k: int) -> bool: return corner[k]):
				continue
			var v := ks.map(func(k: int) -> Vector3: return _y(t, cf, dirs[k], nv))
			for q in [0, 2, 1, 1, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.add_vertex(v[q])
			quads += 1
	if quads == 0:
		return null
	return st.commit()


## Fita do rio: em cada ponto, esquerda e direita na largura, no nível do ponto. Onde o nível cai
## mais que a cachoeira, a fita fica branca (espuma) e desce.
static func river_mesh(t: PlanetTerrain, b: Dictionary, cf: LocalFrame) -> ArrayMesh:
	var pts: Array = b.pontos
	var lv: Array = b.niveis
	var half := float(b.largura) * 0.55
	var loc := []
	for i in pts.size():
		loc.append(cf.to_local(PlanetMath.scale(PlanetMath.of(pts[i]), t.spec.radius())))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blue := Color(0.3, 0.6, 0.8, 0.8)
	var foam := Color(0.92, 0.96, 1.0, 0.92)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for i in pts.size():
		var a: Vector3 = loc[maxi(i - 1, 0)]
		var c: Vector3 = loc[mini(i + 1, pts.size() - 1)]
		var fwd := Vector3(c.x - a.x, 0.0, c.z - a.z).normalized()
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		var d := PlanetMath.of(pts[i])
		var e1 := PlanetMath.normalized(cf.to_global(Vector3((loc[i] as Vector3).x + side.x * half, 0.0, (loc[i] as Vector3).z + side.z * half)))
		var e2 := PlanetMath.normalized(cf.to_global(Vector3((loc[i] as Vector3).x - side.x * half, 0.0, (loc[i] as Vector3).z - side.z * half)))
		var l := _y(t, cf, e1, float(lv[i]))
		var r := _y(t, cf, e2, float(lv[i]))
		if i > 0:
			var drop := float(lv[i - 1]) - float(lv[i]) > PlanetWater.QUEDA_MIN
			var col := foam if drop else blue
			for v in [prev_l, l, prev_r, prev_r, l, r]:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.add_vertex(v)
		prev_l = l
		prev_r = r
	return st.commit()
