class_name GlobeView
extends Node3D
## Globo do planeta (Anexo VI, §193, §203, §207): malhas por nó da quadtree, com mais detalhe
## onde o olho está perto. O planeta é desenhado com raio VIEW_R (unidades do Godot), o relevo
## exagerado (configurável) e o mar plano. As malhas são montadas em threads (WorkerThreadPool) e
## trocadas de uma vez quando a seleção nova está pronta: sem buracos e sem travar a tela.

const VIEW_R := 1000.0
const RES := 24

var gen: PlanetGenerator
var layer := "biomas"
var exaggeration := 30.0
var max_level := 13
var factor := 2.2
var min_level := 2
var stats := {"nos": 0, "nivel_max": 0, "pendentes": 0, "ms_ultimo": 0.0, "montados": 0}
var _patches: Dictionary = {}       # chave -> MeshInstance3D
var _tasks: Dictionary = {}         # chave -> {id, dados, nd, t0}
var _wanted: Array = []             # chaves da seleção atual
var _mat: StandardMaterial3D
var _water_mat: StandardMaterial3D
var _gen_id := 0


func setup(p_gen: PlanetGenerator) -> void:
	gen = p_gen
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.92
	clear()


func clear() -> void:
	for k in _patches:
		(_patches[k] as Node).queue_free()
	_patches.clear()
	_wanted.clear()
	_gen_id += 1


func set_layer(l: String) -> void:
	if l != layer:
		layer = l
		clear()


func set_exaggeration(x: float) -> void:
	if absf(x - exaggeration) > 0.001:
		exaggeration = x
		clear()


## Olho em metros do planeta → quais nós mostrar; pede os que faltam.
func update_view(eye_dir: PackedFloat64Array, alt_m: float) -> void:
	var eye := PlanetMath.scale(eye_dir, gen.spec.radius() + alt_m)
	var leaves := PlanetQuadtree.select(gen.spec, eye, max_level, factor, 1600, min_level)
	var keys := []
	var deepest := 0
	for nd in leaves:
		var k := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
		keys.append(k)
		deepest = maxi(deepest, int(nd.nivel))
		if not _patches.has(k) and not _tasks.has(k):
			_request(k, nd)
	_wanted = keys
	stats.nos = keys.size()
	stats.nivel_max = deepest


func _request(k: int, nd: Dictionary) -> void:
	var job := {"nd": nd, "out": {}, "gid": _gen_id}
	var id := WorkerThreadPool.add_task(_build.bind(job), false, "patch do globo")
	_tasks[k] = {"id": id, "job": job, "t0": Time.get_ticks_usec()}


## Roda numa thread: só matemática e ruído (nada da árvore de cena).
func _build(job: Dictionary) -> void:
	var nd: Dictionary = job.nd
	var b := PlanetQuadtree.bounds(nd)
	var f := int(nd.face)
	var center := PlanetQuadtree.center_dir(nd)
	var R := gen.spec.radius()
	var k := VIEW_R / R
	var c0 := PlanetMath.scale(center, VIEW_R)
	var n := RES + 1
	# Grade com uma volta a mais (fora do nó) só para as normais: vizinhos calculam a mesma
	# normal na aresta, então não aparece linha de luz entre malhas.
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
	for jy in m:
		for ix in m:
			var d := PlanetMath.face_to_dir(f, b[0] + (ix - 1) * ds, b[1] + (jy - 1) * dt)
			var e := gen.elevation(d)
			var r := VIEW_R + maxf(e, 0.0) * exaggeration * k
			var p := PlanetMath.sub(PlanetMath.scale(d, r), c0)
			full[jy * m + ix] = Vector3(p[0], p[1], p[2])
			if ix >= 1 and ix <= n and jy >= 1 and jy <= n:
				cols[(jy - 1) * n + (ix - 1)] = gen.layer_color(d, layer)
	for jy in n:
		for ix in n:
			var c := full[(jy + 1) * m + ix + 1]
			var gx := full[(jy + 1) * m + ix + 2] - full[(jy + 1) * m + ix]
			var gy := full[(jy + 2) * m + ix + 1] - full[jy * m + ix + 1]
			verts[jy * n + ix] = c
			var nn := gy.cross(gx).normalized()
			var radial := (c + Vector3(c0[0], c0[1], c0[2])).normalized()
			norms[jy * n + ix] = nn if nn.dot(radial) > 0.0 else -nn
	var idx := PackedInt32Array()
	for jy in RES:
		for ix in RES:
			var a := jy * n + ix
			idx.append_array([a, a + n, a + 1, a + 1, a + n, a + n + 1])     # horário visto de fora (frente no Godot)
	# Saias: as bordas descem um pouco para esconder frestas entre níveis de detalhe.
	var skirt := PlanetQuadtree.edge_m(gen.spec, nd) * k * 0.06
	var down := Vector3(center[0], center[1], center[2]) * -skirt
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
	job.out = {"v": verts, "c": cols, "n": norms, "i": idx, "pos": Vector3(c0[0], c0[1], c0[2])}


func _process(_delta: float) -> void:
	var t_budget := Time.get_ticks_usec() + 4000
	for k in _tasks.keys():
		var tk: Dictionary = _tasks[k]
		if not WorkerThreadPool.is_task_completed(int(tk.id)):
			continue
		WorkerThreadPool.wait_for_task_completion(int(tk.id))
		_tasks.erase(k)
		var job: Dictionary = tk.job
		if int(job.gid) != _gen_id or (job.out as Dictionary).is_empty():
			continue
		_patches[k] = _make_mesh(job.out)
		_patches[k].visible = false
		stats.ms_ultimo = (Time.get_ticks_usec() - int(tk.t0)) / 1000.0
		stats.montados = int(stats.montados) + 1
		if Time.get_ticks_usec() > t_budget:
			break
	stats.pendentes = _tasks.size()
	# Troca quando a seleção inteira está pronta (sem buracos no meio da troca).
	var ready := true
	for k in _wanted:
		if not _patches.has(k):
			ready = false
			break
	if ready and not _wanted.is_empty():
		var want := {}
		for k in _wanted:
			want[k] = true
		for k in _patches.keys():
			var show := want.has(k)
			(_patches[k] as MeshInstance3D).visible = show
			if not show and _patches.size() > _wanted.size() * 3:
				(_patches[k] as Node).queue_free()
				_patches.erase(k)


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
	mi.position = o.pos
	add_child(mi)
	return mi


## Raio da câmera → ponto do planeta (direção) onde encosta na esfera (sem relevo), ou vazio.
func pick(from: Vector3, dir: Vector3) -> PackedFloat64Array:
	var o := from - global_position
	var b := o.dot(dir)
	var c := o.dot(o) - VIEW_R * VIEW_R
	var disc := b * b - c
	if disc < 0.0:
		return PackedFloat64Array()
	var t := -b - sqrt(disc)
	if t < 0.0:
		return PackedFloat64Array()
	var p := o + dir * t
	return PlanetMath.normalized(PlanetMath.v(p.x, p.y, p.z))


func _exit_tree() -> void:
	for k in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[k].id))
	_tasks.clear()
