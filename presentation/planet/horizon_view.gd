class_name HorizonView
extends Node3D
## Horizonte distante e transição de escalas (Anexo VI, §203): o planeta inteiro em malhas por
## nó da quadtree, no referencial LOCAL e em escala real. Perto do chão mostra montanhas a
## centenas de quilômetros e a curva do horizonte; voando alto, regiões inteiras; muito alto,
## o globo. Os chunks detalhados (PlanetSurfaceView) ficam por cima onde existem: o horizonte é
## afundado alguns metros e usa a mesma rede macro do terreno, então não aparece degrau.
##
## Os nós além do horizonte geométrico (mais a altura das montanhas) não são montados. As malhas
## são feitas em threads e trocadas quando a seleção nova inteira está pronta (sem buracos).
## Na troca de origem só as transformações mudam (vértices relativos ao centro de cada nó).

const RES := 16
const SINK := 60.0              # nós grossos (só a rede macro): abaixo do relevo detalhado
const SINK_FINE := 3.0          # nós finos (perto): mesma altura dos chunks grossos (lod 2)
const DETAIL_LEVEL := 14        # a partir deste nível (~7 km) o nó leva o detalhe do terreno
const MOUNTAIN_M := 12000.0     # folga para ver picos além do horizonte da esfera lisa
var terrain: PlanetTerrain
var frame: LocalFrame
var max_level := 16
var factor := 2.4
var budget := 900
var stats := {"nos": 0, "nivel_max": 0, "pendentes": 0, "ms_ultimo": 0.0, "montados": 0, "descartados_horizonte": 0}
var _patches: Dictionary = {}   # chave -> {node: MeshInstance3D, c0: PackedFloat64Array}
var _tasks: Dictionary = {}
var _queue: Array = []          # [nível, chave, nó]: os mais finos (perto do olho) primeiro
var _wanted: Array = []
const MAX_TASKS := 3            # divide as threads com os chunks (que têm a física)
var _last_eye := PackedFloat64Array()
var _mat: ShaderMaterial
var _gen_id := 0


func setup(t: PlanetTerrain, fr: LocalFrame) -> void:
	terrain = t
	frame = fr
	_mat = PlanetShading.material("back", true)


## Centro e raio dos anéis de chunks (no referencial local): ali o horizonte some.
func set_focus(focus: Vector3, inner: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("focus", focus)
		_mat.set_shader_parameter("inner", inner)


## O olho (câmera) em coordenadas locais. Refaz a seleção quando o olho andou o bastante
## para a escala em que está (perto do chão, dezenas de metros; em órbita, centenas de km).
func update(eye_local: Vector3) -> void:
	var eye := frame.to_global(eye_local)
	var alt := maxf(PlanetMath.length(eye) - terrain.spec.radius(), 0.0)
	if _last_eye.is_empty() or PlanetMath.distance(eye, _last_eye) > maxf(80.0, alt * 0.2):
		_last_eye = eye
		_select(eye, alt)
	_collect()


## Nós a mostrar para um olho (global, metros): quadtree pela distância, sem o que está além
## do horizonte. Separado para os testes.
func selection(eye: PackedFloat64Array, alt: float) -> Array:
	var spec := terrain.spec
	var R := spec.radius()
	var leaves := PlanetQuadtree.select(spec, eye, max_level, factor, budget, 1)
	var up := PlanetMath.normalized(eye)
	var horizon := acos(clampf(R / (R + alt + MOUNTAIN_M), -1.0, 1.0)) + acos(clampf(R / (R + MOUNTAIN_M), -1.0, 1.0))
	var out := []
	var culled := 0
	for nd in leaves:
		var ang := PlanetMath.angle(up, PlanetQuadtree.center_dir(nd))
		var half := PlanetQuadtree.edge_m(spec, nd) / R * 0.75
		if ang - half > horizon:
			culled += 1
			continue
		out.append(nd)
	stats.descartados_horizonte = culled
	return out


func _select(eye: PackedFloat64Array, alt: float) -> void:
	var keys := []
	var deepest := 0
	for nd in selection(eye, alt):
		var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
		keys.append(k)
		deepest = maxi(deepest, int(nd.nivel))
		if not _patches.has(k) and not _tasks.has(k):
			_queue.append([int(nd.nivel), k, nd])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	_wanted = keys
	stats.nos = keys.size()
	stats.nivel_max = deepest


## Roda numa thread: só matemática e a rede macro (com trava própria).
func _build(job: Dictionary) -> void:
	var nd: Dictionary = job.nd
	var spec := terrain.spec
	var R := spec.radius()
	var b := PlanetQuadtree.bounds(nd)
	var f := int(nd.face)
	var center := PlanetQuadtree.center_dir(nd)
	var c0 := PlanetMath.scale(center, R)
	var n := RES + 1
	var m := n + 2
	var ds := (b[2] - b[0]) / RES
	var dt := (b[3] - b[1]) / RES
	var full := PackedVector3Array()
	full.resize(m * m)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	verts.resize(n * n)
	cols.resize(n * n)
	norms.resize(n * n)
	# Perto do olho, o mesmo relevo dos chunks grossos (detalhe lod 2, com as crateras); longe,
	# só a rede macro.
	var fine := int(nd.nivel) >= DETAIL_LEVEL
	var sink := SINK_FINE if fine else SINK
	var hs := PackedFloat64Array()
	hs.resize(m * m)
	var dirs := []
	dirs.resize(m * m)
	for jy in m:
		for ix in m:
			var s := clampf(b[0] + (ix - 1) * ds, -1.0, 1.0)
			var t := clampf(b[1] + (jy - 1) * dt, -1.0, 1.0)
			var d := PlanetMath.face_to_dir(f, s, t)
			var h := terrain.height_st(f, s, t, 2) if fine else terrain.macro_at(f, s, t)
			hs[jy * m + ix] = h
			dirs[jy * m + ix] = d
			var p := PlanetMath.sub(PlanetMath.scale(d, R + maxf(h, 0.0) - sink), c0)
			full[jy * m + ix] = Vector3(p[0], p[1], p[2])
	var cv := Vector3(c0[0], c0[1], c0[2]).normalized()
	var cl := terrain.gen.climate(center)
	for jy in n:
		for ix in n:
			var q := (jy + 1) * m + ix + 1
			var c := full[q]
			var gx := full[q + 1] - full[q - 1]
			var gy := full[q + m] - full[q - m]
			verts[jy * n + ix] = c
			var nn := gy.cross(gx).normalized()
			if nn.dot(cv) < 0.0:
				nn = -nn
			norms[jy * n + ix] = nn
			# Mesma cor dos chunks (bioma pelo clima do lugar, altura e inclinação).
			var up := (c + Vector3(c0[0], c0[1], c0[2])).normalized()
			var cosv := clampf(nn.dot(up), 0.05, 1.0)
			var slope := sqrt(1.0 - cosv * cosv) / cosv
			cols[jy * n + ix] = terrain.color_at(dirs[q], hs[q], slope, cl)
	var idx := PackedInt32Array()
	for jy in RES:
		for ix in RES:
			var a := jy * n + ix
			idx.append_array([a, a + n, a + 1, a + 1, a + n, a + n + 1])
	# Saias contra frestas entre níveis diferentes.
	var skirt := PlanetQuadtree.edge_m(spec, nd) * 0.04 + 30.0
	var down := cv * -skirt
	var border := []
	for ix in n:
		border.append(ix)
	for jy in range(1, n):
		border.append(jy * n + RES)
	for ix in range(RES - 1, -1, -1):
		border.append(RES * n + ix)
	for jy in range(RES - 1, 0, -1):
		border.append(jy * n)
	var base := verts.size()
	for q in border.size():
		verts.append(verts[int(border[q])] + down)
		cols.append(cols[int(border[q])])
		norms.append(norms[int(border[q])])
	for q in border.size():
		var a2 := int(border[q])
		var b2 := int(border[(q + 1) % border.size()])
		var sa := base + q
		var sb := base + (q + 1) % border.size()
		idx.append_array([a2, b2, sa, b2, sb, sa])
	job.out = {"v": verts, "c": cols, "n": norms, "i": idx, "c0": c0}


func _collect() -> void:
	var want := {}
	for k in _wanted:
		want[k] = true
	while _tasks.size() < MAX_TASKS and not _queue.is_empty():
		var item: Array = _queue.pop_front()
		var k0 := int(item[1])
		if not want.has(k0) or _patches.has(k0) or _tasks.has(k0):
			continue
		var job := {"nd": item[2], "out": {}, "gid": _gen_id}
		var id := WorkerThreadPool.add_task(_build.bind(job), false, "horizonte")
		_tasks[k0] = {"id": id, "job": job, "t0": Time.get_ticks_usec()}
	var t_budget := Time.get_ticks_usec() + 3000
	for k in _tasks.keys():
		var tk: Dictionary = _tasks[k]
		if not WorkerThreadPool.is_task_completed(int(tk.id)):
			continue
		WorkerThreadPool.wait_for_task_completion(int(tk.id))
		_tasks.erase(k)
		var job: Dictionary = tk.job
		if int(job.gid) != _gen_id or (job.out as Dictionary).is_empty():
			continue
		var mi := _make_mesh(job.out)
		mi.visible = false
		_patches[k] = {"node": mi, "c0": job.out.c0}
		_place(k)
		stats.ms_ultimo = (Time.get_ticks_usec() - int(tk.t0)) / 1000.0
		stats.montados = int(stats.montados) + 1
		if Time.get_ticks_usec() > t_budget:
			break
	stats.pendentes = _tasks.size() + _queue.size()
	var ready := true
	for k in _wanted:
		if not _patches.has(k):
			ready = false
			break
	if ready and not _wanted.is_empty():
		for k in _patches.keys():
			var show := want.has(k)
			(_patches[k].node as MeshInstance3D).visible = show
			if not show and _patches.size() > _wanted.size() * 2:
				(_patches[k].node as Node).queue_free()
				_patches.erase(k)


func _axes() -> Basis:
	var ex := frame.ex
	var ey := frame.ey
	var ez := frame.ez
	return Basis(Vector3(ex[0], ey[0], ez[0]), Vector3(ex[1], ey[1], ez[1]), Vector3(ex[2], ey[2], ez[2]))


func _place(k: int) -> void:
	var rec: Dictionary = _patches[k]
	(rec.node as MeshInstance3D).transform = Transform3D(_axes(), frame.to_local(rec.c0))


func _make_mesh(o: Dictionary) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = o.v
	arr[Mesh.ARRAY_COLOR] = o.c
	arr[Mesh.ARRAY_NORMAL] = o.n
	arr[Mesh.ARRAY_INDEX] = o.i
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Nova origem flutuante: só as transformações mudam.
func rebase(new_frame: LocalFrame) -> void:
	frame = new_frame
	for k in _patches:
		_place(k)


func visible_count() -> int:
	var n := 0
	for k in _patches:
		if (_patches[k].node as MeshInstance3D).visible:
			n += 1
	return n


func _exit_tree() -> void:
	for k in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[k].id))
	_tasks.clear()
