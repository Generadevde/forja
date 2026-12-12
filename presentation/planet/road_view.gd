class_name RoadView
extends Node3D
## Estradas e caminhos desenhados no chão (seção 13, FM-10): uma fita de terra ou de pedra seguindo
## o terreno, e ponte (tabuleiro com guarda-corpo e pilares, com colisão) onde a estrada passa sobre
## água. A busca das estradas perto (lugares, ligações, traçado) e as alturas correm numa thread
## de trabalho, com cópias próprias dos lugares e da rede, para não travar quem joga; o desenho só
## monta as malhas prontas. Refaz quando você anda mais de 1 km ou quando as estradas mudam.

const RAIO_M := 3500.0
const PASSO_M := 6.0
const COR := {"estrada": Color("#655d52"), "caminho": Color("#6b5238")}
const PONTE_MAX_M := 400.0

var terrain: PlanetTerrain
var frame: LocalFrame
var anchors: Dictionary = {}           # lugares ancorados do universo (para a thread)
var segments: Array = []               # [[dir a, dir b, meia largura]] para tirar árvores do caminho
var stats := {"estradas": 0, "pontes": 0, "ms_busca": 0.0}
var segments_changed := false
var _nodes := {}                        # id -> {node, frame}
var _task := -1
var _job: Dictionary = {}
var _center := PackedFloat64Array()
var _t := 99.0
var _rev := 0
var _job_rev := 0
var _mat: StandardMaterial3D
var _bridge_mat: StandardMaterial3D


func setup(t: PlanetTerrain, fr: LocalFrame, p_anchors: Dictionary = {}) -> void:
	terrain = t
	frame = fr
	anchors = p_anchors
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.95
	_bridge_mat = StandardMaterial3D.new()
	_bridge_mat.vertex_color_use_as_albedo = true
	_bridge_mat.roughness = 0.8
	_bridge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


## As estradas mudaram (desenhou, apagou, desfez): refaz já.
func changed() -> void:
	_rev += 1
	_center = PackedFloat64Array()
	_t = 99.0


func update(focus: Vector3, dt: float) -> void:
	if terrain == null:
		return
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_apply(_job)
	_t += dt
	if _t < 2.0 or _task >= 0:
		return
	_t = 0.0
	var fd := PlanetMath.normalized(frame.to_global(focus))
	if not _center.is_empty() and terrain.spec.radius() * PlanetMath.angle(fd, _center) < 1000.0:
		return
	_center = fd
	_job = {"centro": fd, "rev": _rev, "terreno": terrain, "ancoras": anchors.duplicate(true), "out": {}}
	_task = WorkerThreadPool.add_task(_work.bind(_job), false, "estradas")


## Faz tudo de uma vez (testes e capturas).
func flush(focus: Vector3) -> void:
	var fd := PlanetMath.normalized(frame.to_global(focus))
	_center = fd
	_job = {"centro": fd, "rev": _rev, "terreno": terrain, "ancoras": anchors.duplicate(true), "out": {}}
	_work(_job)
	_apply(_job)


## Na thread: acha as estradas perto e prepara as malhas (vértices no referencial de cada estrada).
static func _work(job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var t: PlanetTerrain = job.terreno
	var pl := PlanetPlaces.new(t)
	if not (job.ancoras as Dictionary).is_empty():
		pl.set_fixed(job.ancoras)
	var net := PlanetRoads.new(t, pl)
	var c: PackedFloat64Array = job.centro
	var roads := net.near(c, RAIO_M)
	var built := {}
	var segs := []
	for rd in roads:
		var data := build_road(t, rd, c, RAIO_M)
		if data.is_empty():
			continue
		built[str(rd.id)] = data
		var pts: Array = data.pontos_dir
		for i in pts.size() - 1:
			segs.append([pts[i], pts[i + 1], float(rd.largura) * 0.5 + 1.5])
	job.out = {"estradas": built, "segmentos": segs, "ms": (Time.get_ticks_usec() - t0) / 1000.0}


## Pontos da estrada a até `raio` de `c`, de PASSO_M em PASSO_M, com a altura do chão; trechos
## sobre água viram ponte. Devolve {frame, fita: PackedVector3Array, cores, ponte: PackedVector3Array,
## ponte_colisao: PackedVector3Array, pontos_dir, pontes} ou vazio.
static func build_road(t: PlanetTerrain, rd: Dictionary, c: PackedFloat64Array, raio: float) -> Dictionary:
	var R := t.spec.radius()
	var src: Array = rd.pontos
	var dense := []
	for i in src.size() - 1:
		var a := PlanetMath.of(src[i])
		var b := PlanetMath.of(src[i + 1])
		var seg := R * PlanetMath.angle(a, b)
		var n := maxi(1, int(ceil(seg / PASSO_M)))
		for k in n:
			var d := PlanetMath.slerp(a, b, float(k) / float(n))
			if R * PlanetMath.angle(d, c) <= raio:
				dense.append(d)
			elif not dense.is_empty() and dense[dense.size() - 1] != null:
				dense.append(null)               # corta: saiu da janela
	var last := PlanetMath.of(src[src.size() - 1])
	if R * PlanetMath.angle(last, c) <= raio:
		dense.append(last)
	var runs := []
	var cur := []
	for d2 in dense:
		if d2 == null:
			if cur.size() >= 2:
				runs.append(cur)
			cur = []
		else:
			cur.append(d2)
	if cur.size() >= 2:
		runs.append(cur)
	if runs.is_empty():
		return {}
	var mid: PackedFloat64Array = runs[0][runs[0].size() / 2]
	var cf := LocalFrame.at_global(t.spec, mid)
	# Os lugares das pontas: dentro da cidade a estrada não é desenhada (as ruas são as da cidade).
	var ends := []
	if rd.has("de"):
		var pe: Array = rd.get("pe", [160.0, 160.0])
		ends = [[PlanetMath.of(src[0]), float(pe[0]) * 0.9], [PlanetMath.of(src[src.size() - 1]), float(pe[1]) * 0.9]]
	var half := float(rd.largura) * 0.5
	var col: Color = COR.get(str(rd.tipo), COR.caminho)
	var fita := PackedVector3Array()
	var cores := PackedColorArray()
	var ponte := PackedVector3Array()
	var ponte_cores := PackedColorArray()
	var colis := PackedVector3Array()
	var pdirs := []
	var pontes := 0
	for run in runs:
		var hs := []
		var top := []                    # altura da fita: o mais alto entre o meio e as duas bordas
		var wet := []
		for q in run.size():
			var d3: PackedFloat64Array = run[q]
			var h := t.height_dir(d3)
			hs.append(h)
			var s3 := _side(t, cf, run[maxi(q - 1, 0)], run[mini(q + 1, run.size() - 1)]) * half
			var p3 := cf.to_local(PlanetMath.scale(d3, R))
			var hl := t.height_dir(PlanetMath.normalized(cf.to_global(p3 + s3)))
			var hr := t.height_dir(PlanetMath.normalized(cf.to_global(p3 - s3)))
			top.append(maxf(h, maxf(hl, hr)))
			var wl := t.water_level_at(d3, h)
			wet.append(not is_nan(wl) and wl > h + 0.2)
			pdirs.append(d3)
		var i := 0
		while i < run.size() - 1:
			var d0: PackedFloat64Array = run[i]
			var d1: PackedFloat64Array = run[i + 1]
			var inside := false
			for e in ends:
				if R * PlanetMath.angle(d0, e[0]) < float(e[1]):
					inside = true
			if bool(wet[i]) or bool(wet[i + 1]):
				# Ponte: do último seco antes ao primeiro seco depois.
				var j := i + 1
				while j < run.size() - 1 and bool(wet[j]):
					j += 1
				var a0 := maxi(i - 1, 0) if bool(wet[i]) else i
				var span := R * PlanetMath.angle(run[a0], run[j])
				if span <= PONTE_MAX_M:
					var deck := maxf(float(hs[a0]), float(hs[j]))
					for k2 in range(a0, j + 1):
						var wl2 := t.water_level_at(run[k2], float(hs[k2]))
						if not is_nan(wl2):
							deck = maxf(deck, wl2 + 1.6)
					_bridge(t, cf, run[a0], run[j], float(hs[a0]), float(hs[j]), deck, half + 0.6, ponte, ponte_cores, colis)
					pontes += 1
				i = j
				continue
			if not inside:
				_quad(t, cf, d0, d1, float(top[i]) + 0.3, float(top[i + 1]) + 0.3, half, col, fita, cores)
			i += 1
	if fita.is_empty() and ponte.is_empty():
		return {}
	return {"frame": cf, "fita": fita, "cores": cores, "ponte": ponte, "ponte_cores": ponte_cores, "ponte_colisao": colis, "pontos_dir": pdirs, "pontes": pontes, "tipo": str(rd.tipo)}


static func _side(t: PlanetTerrain, cf: LocalFrame, d0: PackedFloat64Array, d1: PackedFloat64Array) -> Vector3:
	var R := t.spec.radius()
	var p0 := cf.to_local(PlanetMath.scale(d0, R))
	var p1 := cf.to_local(PlanetMath.scale(d1, R))
	var fwd := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
	return Vector3(-fwd.z, 0.0, fwd.x)


static func _at(t: PlanetTerrain, cf: LocalFrame, d: PackedFloat64Array, h: float, off: Vector3) -> Vector3:
	var p := cf.to_local(PlanetMath.scale(d, t.spec.radius() + h))
	return p + off


static func _quad(t: PlanetTerrain, cf: LocalFrame, d0: PackedFloat64Array, d1: PackedFloat64Array, h0: float, h1: float, half: float, col: Color, v: PackedVector3Array, c: PackedColorArray) -> void:
	var s := _side(t, cf, d0, d1) * half
	var a := _at(t, cf, d0, h0, s)
	var b := _at(t, cf, d0, h0, -s)
	var e := _at(t, cf, d1, h1, s)
	var f := _at(t, cf, d1, h1, -s)
	var nz := fposmod(sin(d0[0] * 4.1e6 + d0[2] * 2.3e6) * 43758.5, 1.0)
	var cc := col.lightened((nz - 0.5) * 0.08)
	_tri_up(v, c, a, e, b, cc)
	_tri_up(v, c, b, e, f, cc)


## Triângulo com a face da frente para cima (mesma regra do chão: sentido horário visto de cima).
static func _tri_up(v: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, d: Vector3, col: Color) -> void:
	if (b - a).cross(d - a).y < 0.0:
		v.append_array([a, b, d])
	else:
		v.append_array([a, d, b])
	c.append_array([col, col, col])


## Tabuleiro reto entre as duas margens, com guarda-corpo e dois pilares.
static func _bridge(t: PlanetTerrain, cf: LocalFrame, d0: PackedFloat64Array, d1: PackedFloat64Array, h0: float, h1: float, deck: float, half: float,
		v: PackedVector3Array, c: PackedColorArray, colis: PackedVector3Array) -> void:
	var s := _side(t, cf, d0, d1)
	var wood := Color("#7a5a3a")
	var stone := Color("#7e766d")
	var top0 := _at(t, cf, d0, deck, Vector3.ZERO)
	var top1 := _at(t, cf, d1, deck, Vector3.ZERO)
	var ramp0 := _at(t, cf, d0, h0 + 0.2, Vector3.ZERO)
	var ramp1 := _at(t, cf, d1, h1 + 0.2, Vector3.ZERO)
	var along := (top1 - top0)
	var L := along.length()
	var fwd := along / maxf(L, 0.01)
	# Rampas de acesso (3 m) e tabuleiro.
	var a0 := ramp0 - fwd * 3.0
	var a1 := ramp1 + fwd * 3.0
	for seg in [[a0, top0], [top0, top1], [top1, a1]]:
		var p: Vector3 = seg[0]
		var q: Vector3 = seg[1]
		var quad := [p + s * half, q + s * half, p - s * half, p - s * half, q + s * half, q - s * half]
		_tri_up(v, c, quad[0], quad[1], quad[2], wood)
		_tri_up(v, c, quad[3], quad[4], quad[5], wood)
		for k in quad:
			colis.append(k)
		# espessura (lado de baixo)
		for k2 in [quad[0] - Vector3(0, 0.35, 0), quad[2] - Vector3(0, 0.35, 0), quad[1] - Vector3(0, 0.35, 0), quad[3] - Vector3(0, 0.35, 0), quad[5] - Vector3(0, 0.35, 0), quad[4] - Vector3(0, 0.35, 0)]:
			v.append(k2)
			c.append(wood.darkened(0.3))
	# Guarda-corpos.
	for sd in [-1.0, 1.0]:
		var o: Vector3 = s * half * float(sd)
		var r0: Vector3 = top0 + o
		var r1: Vector3 = top1 + o
		for k3 in [r0, r1, r0 + Vector3(0, 1.0, 0), r0 + Vector3(0, 1.0, 0), r1, r1 + Vector3(0, 1.0, 0)]:
			v.append(k3)
			c.append(wood.darkened(0.15))
	# Pilares de pedra a cada 12 m.
	var n := int(floor(L / 12.0))
	for q2 in range(1, n + 1):
		var at := top0 + fwd * (L * float(q2) / float(n + 1))
		var base := at - Vector3(0, deck - minf(h0, h1) + 6.0, 0)
		for sd2 in [-1.0, 1.0]:
			var o2: Vector3 = s * (half - 0.4) * float(sd2)
			var w := fwd * 0.5
			for k4 in [at + o2 - w, at + o2 + w, base + o2 - w, base + o2 - w, at + o2 + w, base + o2 + w]:
				v.append(k4)
				c.append(stone)


func _apply(job: Dictionary) -> void:
	var out: Dictionary = job.get("out", {})
	if out.is_empty() or int(job.rev) != _rev:
		if int(job.get("rev", -1)) != _rev:
			_center = PackedFloat64Array()       # mudou no meio: busca de novo
		return
	stats.ms_busca = float(out.ms)
	var built: Dictionary = out.estradas
	for id in _nodes.keys():
		(_nodes[id].node as Node).queue_free()
	_nodes.clear()
	var pontes := 0
	for id2 in built:
		var data: Dictionary = built[id2]
		var holder := Node3D.new()
		holder.name = str(id2)
		var cf: LocalFrame = data.frame
		if not (data.fita as PackedVector3Array).is_empty():
			holder.add_child(_mesh(data.fita, data.cores, _mat))
		if not (data.ponte as PackedVector3Array).is_empty():
			holder.add_child(_mesh(data.ponte, data.ponte_cores, _bridge_mat))
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(data.ponte_colisao)
			cs.shape = shape
			body.add_child(cs)
			holder.add_child(body)
			pontes += int(data.pontes)
		holder.transform = cf.rebase_transform(frame)
		add_child(holder)
		_nodes[str(id2)] = {"node": holder, "frame": cf}
	segments = out.segmentos
	segments_changed = true
	stats.estradas = _nodes.size()
	stats.pontes = pontes


static func _mesh(v: PackedVector3Array, c: PackedColorArray, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in v.size():
		st.set_color(c[i])
		st.add_vertex(v[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func rebase(nf: LocalFrame) -> void:
	frame = nf
	for id in _nodes:
		(_nodes[id].node as Node3D).transform = (_nodes[id].frame as LocalFrame).rebase_transform(nf)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
