class_name PlanetSurfaceView
extends Node3D
## Superfície do planeta em volta do jogador (Anexo VI, §202): anéis de chunks por distância
## (físico com colisão a 32 de resolução, visual a 16, intermediário a 8), montados em threads
## (WorkerThreadPool) e postos no referencial da origem flutuante. Na troca de origem, só as
## transformações dos nós mudam (a malha de cada chunk é relativa ao centro dele).
##
## Os anéis dependem da distância real, não da grade: perto da aresta de uma face os chunks do
## outro lado entram do mesmo jeito.

const RINGS := [[420.0, 32], [820.0, 16], [1500.0, 8]]     # [raio em m, resolução]
const HYST := 220.0
const MAX_TASKS := 6
const TREE_DENSITY := {"floresta": 0.30, "campo": 0.03, "pantano": 0.1, "geleira": 0.015, "montanha": 0.015, "deserto": 0.005, "vulcanico": 0.008}

var terrain: PlanetTerrain
var ground: PlanetGround
var frame: LocalFrame
var chunks: Dictionary = {}          # chave -> {node, anel, res, f, i, j}
var stats := {"fisico": 0, "visual": 0, "intermediario": 0, "fila": 0, "montados": 0, "descarregados": 0, "ms_ultimo": 0.0, "plano_ms": 0.0}
var _tasks: Dictionary = {}          # chave -> {id, job}
var _want: Dictionary = {}           # chave -> {anel, res, f, i, j, d}
var _last_plan := Vector3(INF, 0, INF)
var _mat: ShaderMaterial
var _water: StandardMaterial3D
var _trees := {}
const ROCK_DENSITY := {"montanha": 0.05, "vulcanico": 0.05, "deserto": 0.018, "geleira": 0.012, "neve": 0.012, "campo": 0.006, "praia": 0.008, "floresta": 0.004, "pantano": 0.003}
## Lugares sem árvore do mato (cidades): [[direção, cosseno do raio angular]].
var no_trees: Array = []
var _city_zones: Array = []
var _point_zones: Array = []
var _road_segs: Array = []             # [[dir a, dir b, meia largura]]: sem árvore no caminho
## Transição de escala (§203–204): voando alto ou rápido, sem anel físico (min_ring) e, bem
## alto, sem chunks nenhum (o horizonte cobre). Quem decide é o PlanetMode.
var min_ring := 0
var enabled := true


func setup(t: PlanetTerrain, g: PlanetGround, fr: LocalFrame) -> void:
	terrain = t
	ground = g
	frame = fr
	# Mesmo material do horizonte (PlanetShading): mesma cor na emenda. Dois lados por causa
	# das árvores e das saias.
	_mat = PlanetShading.material("disabled", false)
	_water = StandardMaterial3D.new()
	_water.albedo_color = Color(0.2, 0.46, 0.6, 0.78)
	_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.roughness = 0.08
	_water.metallic = 0.1
	_water.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tv := TerrainView.new()
	_trees.pinheiro = tv._tree_mesh(true, t.tint_veg)
	_trees.copa = tv._tree_mesh(false, t.tint_veg)
	_trees.arbusto = PieceMeshes.mesh_of("arbusto")
	_trees.capim = PieceMeshes.mesh_of("capim")
	_trees.rocha = tv._rock_mesh(Color("#77736c").lerp(t.tint_ground, 0.5) if t.tint_ground is Color else Color("#77736c"))
	tv.free()


# ------------------------------------------------------------------ plano dos anéis

## Chunks a manter em volta do foco (local), com o anel de cada um.
func plan(focus: Vector3) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var out := {}
	var spec := terrain.spec
	var fg := frame.to_global(Vector3(focus.x, 0.0, focus.z))
	var reach := float(RINGS[-1][0]) + HYST
	var step := 120.0
	var k := int(ceil(reach / step))
	for a in range(-k, k + 1):
		for b in range(-k, k + 1):
			var off := Vector3(focus.x + a * step, 0.0, focus.z + b * step)
			if Vector2(a * step, b * step).length() > reach:
				continue
			var c := PlanetCoord.from_global(spec, frame.to_global(off))
			var key := c.chunk_key(spec)
			if out.has(key):
				continue
			var cd := PlanetCoord.chunk_center_dir(spec, c.face, c.i, c.j)
			var dist := spec.radius() * PlanetMath.angle(PlanetMath.normalized(fg), cd)
			out[key] = {"f": c.face, "i": c.i, "j": c.j, "d": dist}
	stats.plano_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return out


static func ring_for(dist: float, current: int = -1) -> int:
	for r in RINGS.size():
		var lim := float(RINGS[r][0])
		# Histerese: quem já está num anel mais detalhado só sai dele um pouco depois.
		if current >= 0 and current <= r:
			lim += HYST * 0.5
		if dist <= lim:
			return r
	return -1


## Carrega na hora o anel físico (antes da primeira física: ninguém nasce no vazio).
func prime(focus: Vector3) -> void:
	var p := plan(focus)
	for key in p:
		var it: Dictionary = p[key]
		if ring_for(float(it.d)) == 0:
			var job := _job(int(key), it, 0)
			_build(job)
			_apply(job)


func update(focus: Vector3) -> void:
	if not enabled:
		_want.clear()
		for key in chunks.keys():
			_free(int(key))
		_last_plan = Vector3(INF, 0, INF)
		_collect()
		_count()
		return
	if Vector2(focus.x - _last_plan.x, focus.z - _last_plan.z).length() > 40.0 or int(_last_plan.y) != min_ring:
		_last_plan.y = min_ring
		_last_plan = focus
		var p := plan(focus)
		_want.clear()
		for key in p:
			var it: Dictionary = p[key]
			var cur := int(chunks[key].anel) if chunks.has(key) else -1
			var r := ring_for(float(it.d), cur)
			if r >= 0:
				r = maxi(r, min_ring)
				it.anel = r
				_want[key] = it
		for key in chunks.keys():
			if not _want.has(key):
				_free(int(key))
	# Pede o que falta (mais perto primeiro), sem passar do limite de tarefas.
	var pending := []
	for key in _want:
		var it2: Dictionary = _want[key]
		var have: Dictionary = chunks.get(key, {})
		if (have.is_empty() or int(have.anel) != int(it2.anel)) and not _tasks.has(key):
			pending.append([float(it2.d), int(key)])
	pending.sort()
	for pr in pending:
		if _tasks.size() >= MAX_TASKS:
			break
		var key2 := int(pr[1])
		var it3: Dictionary = _want[key2]
		var job := _job(key2, it3, int(it3.anel))
		var id := WorkerThreadPool.add_task(_build.bind(job), false, "chunk do planeta")
		_tasks[key2] = {"id": id, "job": job, "t0": Time.get_ticks_usec()}
	stats.fila = pending.size()
	_collect()


func _job(key: int, it: Dictionary, ring: int) -> Dictionary:
	return {"key": key, "f": int(it.f), "i": int(it.i), "j": int(it.j), "anel": ring, "res": int(RINGS[ring][1]), "out": {}}


func _collect() -> void:
	var budget := Time.get_ticks_usec() + 5000
	for key in _tasks.keys():
		var tk: Dictionary = _tasks[key]
		if not WorkerThreadPool.is_task_completed(int(tk.id)):
			continue
		WorkerThreadPool.wait_for_task_completion(int(tk.id))
		_tasks.erase(key)
		var job: Dictionary = tk.job
		if not _want.has(key) or int(_want[key].anel) != int(job.anel):
			continue
		stats.ms_ultimo = (Time.get_ticks_usec() - int(tk.t0)) / 1000.0
		_apply(job)
		if Time.get_ticks_usec() > budget:
			break


func _free(key: int) -> void:
	var ch: Dictionary = chunks.get(key, {})
	if ch.is_empty():
		return
	(ch.node as Node).queue_free()
	chunks.erase(key)
	ground.drop_grid(key)
	stats.descarregados = int(stats.descarregados) + 1


# ------------------------------------------------------------------ montagem

## Roda numa thread: alturas, triângulos (no referencial do chunk), cores, árvores, colisão.
func _build(job: Dictionary) -> void:
	var f := int(job.f)
	var i := int(job.i)
	var j := int(job.j)
	var res := int(job.res)
	var spec := terrain.spec
	var hs := terrain.chunk_heights(f, i, j, res)
	var fr := PlanetCoord.chunk_frame(spec, f, i, j)
	var c: PackedFloat64Array = fr.c
	var ex: PackedFloat64Array = fr.ex
	var ez: PackedFloat64Array = fr.ez
	var C := PlanetMath.scale(c, spec.radius())
	# Quanto mato e quanta pedra este pedaço do mundo tem (perfil × região × sub-região).
	var vegf := terrain.density_at(c, "vegetacao")
	var rockf := terrain.density_at(c, "rochas")
	var n := res + 1
	var loc := PackedVector3Array()
	loc.resize(n * n)
	var dirs := []
	dirs.resize(n * n)
	var min_h := INF
	for iy in n:
		for ix in n:
			var q := iy * n + ix
			var g := terrain.vertex_global(f, i, j, res, ix, iy, hs[q])
			var dlt := PlanetMath.sub(g, C)
			loc[q] = Vector3(PlanetMath.dot(dlt, ex), PlanetMath.dot(dlt, c), PlanetMath.dot(dlt, ez))
			dirs[q] = g
			min_h = minf(min_h, hs[q])
	# Clima do lugar uma vez por chunk (varia em centenas de km); a altura de cada ponto faz o resto.
	var cl := terrain.gen.climate(c)
	# Pintura do modo criador (FM-06) deste chunk: bioma, chão, árvores, arbustos, capim.
	var paint := terrain.paint_layers(PlanetCoord.make(f, i, j).chunk_key(spec))
	var has_water := terrain.water != null and not terrain.water.is_empty()
	var gw := PlanetTerrain.GRID + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var faces := PackedVector3Array()
	var trees := []
	for iy in res:
		for ix in res:
			var a := iy * n + ix
			var p00 := loc[a]
			var p10 := loc[a + 1]
			var p01 := loc[a + n]
			var p11 := loc[a + n + 1]
			var hc := (hs[a] + hs[a + 1] + hs[a + n] + hs[a + n + 1]) * 0.25
			var span := maxf(p00.distance_to(p10), 0.5)
			var slope := (absf(p10.y - p00.y) + absf(p01.y - p00.y) + absf(p11.y - p10.y) + absf(p11.y - p01.y)) / (2.0 * span)
			var pb := ""
			var pc := ""
			var pv := [-1.0, -1.0, -1.0]
			if not paint.is_empty():
				var gq := clampi(((iy * 2 + 1) * PlanetTerrain.GRID) / (res * 2), 0, PlanetTerrain.GRID) * gw + clampi(((ix * 2 + 1) * PlanetTerrain.GRID) / (res * 2), 0, PlanetTerrain.GRID)
				if paint.has("bioma") and int(paint.bioma[gq]) > 0:
					pb = str(PlanetTerrain.BIOMAS_PINTAR[mini(int(paint.bioma[gq]) - 1, PlanetTerrain.BIOMAS_PINTAR.size() - 1)])
				if paint.has("chao") and int(paint.chao[gq]) > 0:
					pc = str(PlanetTerrain.CHAOS[mini(int(paint.chao[gq]) - 1, PlanetTerrain.CHAOS.size() - 1)])
				for vk in 3:
					var vl := str(["arvores", "arbustos", "capim"][vk])
					if paint.has(vl):
						pv[vk] = PlanetTerrain.veg_density(int(paint[vl][gq]))
			var col := terrain.color_at(PlanetMath.normalized(dirs[a]), hc, slope, cl, pb)
			if not pc.is_empty():
				var nz := fposmod(sin(float(a) * 12.9898 + float(job.key % 9973) * 78.233) * 43758.5453, 1.0)
				col = (PlanetTerrain.CHAO_COR[pc] as Color).lerp(col, 0.12).lightened((nz - 0.5) * 0.08)
			# Mesma diagonal do chão da simulação: (00, 01, 10) e (10, 01, 11).
			_tri(verts, norms, cols, p00, p01, p10, col)
			_tri(verts, norms, cols, p10, p01, p11, col.darkened(0.035))
			if int(job.anel) == 0:
				faces.append_array([p00, p10, p01, p10, p11, p01])
			var wet := false
			if has_water and hc > 0.5:
				var wl := terrain.water.level_at(PlanetMath.normalized(dirs[a]), hc)
				wet = not is_nan(wl) and wl > hc - 0.3        # nada nasce dentro da água do criador
			if res >= 16 and hc > 0.5 and slope < 0.7 and not wet:
				var b := pb if not pb.is_empty() else terrain.gen.biome_from(hc, cl)
				var hh := fposmod(sin(float(job.key % 1000003) * 0.731 + a * 1.913) * 9157.31, 1.0)
				var hr := fposmod(sin(float(job.key % 999983) * 1.371 + a * 2.617) * 7919.13, 1.0)
				if hr < float(ROCK_DENSITY.get(b, 0.0)) * rockf * (1.0 if res >= 32 else 4.0):
					var rp := (p00 + p11) * 0.5 + (p01 - p00) * (fposmod(hr * 613.0, 1.0) - 0.5) * 0.7
					trees.append({"p": rp, "tipo": "rocha", "s": 0.5 + fposmod(hr * 4513.0, 1.0) * fposmod(hr * 771.0, 1.0) * 2.6, "r": hr * TAU * 7.0})
				elif hh < (clampf(float(pv[0]) * 0.3, 0.0, 0.95) if float(pv[0]) >= 0.0 else float(TREE_DENSITY.get(b, 0.0)) * vegf) * (1.0 if res >= 32 else 4.0):
					var tp := (p00 + p11) * 0.5 + (p10 - p00) * (fposmod(hh * 977.0, 1.0) - 0.5) * 0.7
					tp.y -= 0.2
					trees.append({"p": tp, "tipo": "pinheiro" if b in ["geleira", "montanha", "neve"] or hh < 0.05 else "copa", "s": 0.8 + fposmod(hh * 331.0, 1.0) * 0.7, "r": hh * TAU * 13.0})
				# Arbustos e capim só existem onde foram pintados, e só perto (anel de 32).
				if res >= 32 and float(pv[1]) > 0.0:
					var hb := fposmod(sin(float(job.key % 999979) * 0.917 + a * 3.137) * 6143.77, 1.0)
					if hb < clampf(float(pv[1]) * 0.35, 0.0, 1.0):
						var bp := (p00 + p11) * 0.5 + (p01 - p10) * (fposmod(hb * 811.0, 1.0) - 0.5) * 0.6
						trees.append({"p": bp - Vector3(0, 0.1, 0), "tipo": "arbusto", "s": 0.7 + fposmod(hb * 517.0, 1.0) * 0.8, "r": hb * TAU * 11.0})
				if res >= 32 and float(pv[2]) > 0.0:
					var nt := int(floor(float(pv[2]) * 3.0 + fposmod(sin(float(a) * 4.17 + float(job.key % 7919)) * 911.3, 1.0)))
					for tq in mini(nt, 16):
						var u := fposmod(sin(float(a * 31 + tq) * 1.733 + float(job.key % 6007)) * 4519.1, 1.0)
						var vv := fposmod(sin(float(a * 17 + tq) * 2.911 + float(job.key % 5003)) * 3727.3, 1.0)
						var gp := p00.lerp(p10, u).lerp(p01.lerp(p11, u), vv)
						trees.append({"p": gp - Vector3(0, 0.05, 0), "tipo": "capim", "s": 0.7 + u * 0.7, "r": vv * TAU * 5.0})
	# Saias nas bordas: escondem frestas entre resoluções diferentes.
	var skirt := 10.0
	var border := []
	for ix in n:
		border.append(ix)
	for iy in range(1, n):
		border.append(iy * n + res)
	for ix in range(res - 1, -1, -1):
		border.append(res * n + ix)
	for iy in range(res - 1, 0, -1):
		border.append(iy * n)
	for q in border.size():
		var a2: Vector3 = loc[int(border[q])]
		var b2: Vector3 = loc[int(border[(q + 1) % border.size()])]
		var a3 := a2 - Vector3(0, skirt, 0)
		var b3 := b2 - Vector3(0, skirt, 0)
		_tri(verts, norms, cols, a2, b2, b3, Color("#5a5048"))
		_tri(verts, norms, cols, a2, b3, a3, Color("#5a5048"))
	job.out = {"v": verts, "n": norms, "c": cols, "faces": faces, "trees": trees, "hs": hs, "min_h": min_h}


## Triângulo com a normal para cima e a face da frente (sentido horário no Godot) virada para
## cima, qualquer que seja a ordem de entrada. Antes a ordem saía invertida nas faces do planeta
## em que o eixo t aponta para −z: via-se o verso, com a luz invertida (chão escuro).
static func _tri(v: PackedVector3Array, nn: PackedVector3Array, cc: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
		v.append_array([a, b, c])
	else:
		v.append_array([a, c, b])
	nn.append_array([nrm, nrm, nrm])
	cc.append_array([col, col, col])


## No thread principal: nó, malha, água, árvores, colisão; grade física para o chão.
func _apply(job: Dictionary) -> void:
	var key := int(job.key)
	var o: Dictionary = job.out
	if o.is_empty():
		return
	if chunks.has(key):
		(chunks[key].node as Node).queue_free()
	var node := Node3D.new()
	node.name = "chunk_%d" % key
	add_child(node)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = o.v
	arr[Mesh.ARRAY_NORMAL] = o.n
	arr[Mesh.ARRAY_COLOR] = o.c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat
	node.add_child(mi)
	if float(o.min_h) < 0.0:
		var wq := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(300, 300)
		wq.mesh = pm
		wq.material_override = _water
		wq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(wq)
	if int(job.anel) == 0:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(o.faces)
		cs.shape = shape
		body.add_child(cs)
		node.add_child(body)
		ground.add_grid(key, o.hs)
	chunks[key] = {"node": node, "anel": int(job.anel), "res": int(job.res), "f": int(job.f), "i": int(job.i), "j": int(job.j), "trees": o.trees}
	if not (o.trees as Array).is_empty():
		_plant(node, o.trees, int(job.f), int(job.i), int(job.j))
	_place(key)
	stats.montados = int(stats.montados) + 1
	_count()


func _plant(node: Node3D, trees: Array, f: int, i: int, j: int) -> void:
	if not _road_segs.is_empty():
		var frr := PlanetCoord.chunk_frame(terrain.spec, f, i, j)
		var Rr := terrain.spec.radius()
		var Cr := PlanetMath.scale(frr.c, Rr)
		var local := []
		for sg in _road_segs:
			if Rr * PlanetMath.angle(sg[0], frr.c) > 500.0:
				continue
			var ga := PlanetMath.sub(PlanetMath.scale(sg[0], Rr), Cr)
			var gb := PlanetMath.sub(PlanetMath.scale(sg[1], Rr), Cr)
			local.append([Vector2(PlanetMath.dot(ga, frr.ex), PlanetMath.dot(ga, frr.ez)), Vector2(PlanetMath.dot(gb, frr.ex), PlanetMath.dot(gb, frr.ez)), float(sg[2])])
		if not local.is_empty():
			trees = trees.filter(func(t: Dictionary) -> bool:
				var q := Vector2((t.p as Vector3).x, (t.p as Vector3).z)
				for sg2 in local:
					var a: Vector2 = sg2[0]
					var ab: Vector2 = (sg2[1] as Vector2) - a
					var u := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
					if (a + ab * u).distance_to(q) < float(sg2[2]):
						return false
				return true)
	if not no_trees.is_empty():
		var fr := PlanetCoord.chunk_frame(terrain.spec, f, i, j)
		var R := terrain.spec.radius()
		trees = trees.filter(func(t: Dictionary) -> bool:
			var p: Vector3 = t.p
			var g := PlanetMath.mad(PlanetMath.mad(PlanetMath.mad(PlanetMath.scale(fr.c, R), fr.ex, p.x), fr.c, p.y), fr.ez, p.z)
			var d := PlanetMath.normalized(g)
			for z in no_trees:
				if PlanetMath.dot(d, z[0]) > float(z[1]):
					return false
			return true)
	for kind in ["pinheiro", "copa", "rocha", "arbusto", "capim"]:
		var list := trees.filter(func(t: Dictionary) -> bool: return str(t.tipo) == kind)
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _trees[kind]
		mm.instance_count = list.size()
		for q in list.size():
			var t: Dictionary = list[q]
			mm.set_instance_transform(q, Transform3D(Basis(Vector3.UP, float(t.r)).scaled(Vector3.ONE * float(t.s)), t.p))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Arvores_" + kind
		mmi.multimesh = mm
		mmi.material_override = _mat
		node.add_child(mmi)


## As zonas sem mato mudaram (uma cidade entrou ou saiu): replanta os chunks já montados.
func set_tree_exclusions(zones: Array) -> void:
	_city_zones = zones
	_replant()


## Idem para os pontos de interesse médios e maiores (uma fazenda não nasce dentro do mato).
func set_point_exclusions(zones: Array) -> void:
	_point_zones = zones
	_replant()


## Idem para as estradas perto (RoadView): nenhuma árvore, pedra ou mato em cima delas.
func set_road_exclusions(segs: Array) -> void:
	_road_segs = segs
	_replant()


func _replant() -> void:
	no_trees = _city_zones + _point_zones
	for key in chunks:
		var ch: Dictionary = chunks[key]
		for c in (ch.node as Node).get_children():
			if str(c.name).begins_with("Arvores_"):
				c.queue_free()
		if not (ch.get("trees", []) as Array).is_empty():
			_plant(ch.node, ch.trees, int(ch.f), int(ch.i), int(ch.j))


## Transformação do chunk no referencial atual (centro no raio médio, eixos do chunk).
func _place(key: int) -> void:
	var ch: Dictionary = chunks[key]
	var fr := PlanetCoord.chunk_frame(terrain.spec, int(ch.f), int(ch.i), int(ch.j))
	var C := PlanetMath.scale(fr.c, terrain.spec.radius())
	var b := Basis(frame.dir_to_local(fr.ex), frame.dir_to_local(fr.c), frame.dir_to_local(fr.ez))
	(ch.node as Node3D).transform = Transform3D(b, frame.to_local(C))


## Troca de origem: só as transformações dos nós (as malhas não mudam).
func rebase(new_frame: LocalFrame) -> void:
	frame = new_frame
	for key in chunks:
		_place(int(key))
	_last_plan = Vector3(INF, 0, INF)


## Alteração de terreno: remonta os chunks tocados que estão carregados.
func refresh(keys: Array) -> void:
	for k in keys:
		if chunks.has(int(k)):
			var ch: Dictionary = chunks[int(k)]
			var job := _job(int(k), ch, int(ch.anel))
			_build(job)
			_apply(job)


func _count() -> void:
	var c := [0, 0, 0]
	for key in chunks:
		c[int(chunks[key].anel)] += 1
	stats.fisico = c[0]
	stats.visual = c[1]
	stats.intermediario = c[2]


func _exit_tree() -> void:
	for key in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[key].id))
	_tasks.clear()
