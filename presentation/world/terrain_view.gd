class_name TerrainView
extends Node3D
## Apresentação do terreno do Mundo Principal: malhas low poly facetadas por chunk (cor por bioma,
## altitude e inclinação), água no nível do mar, árvores por instância (MultiMesh) e colisão só no
## núcleo físico. Segue o plano do ChunkStreamer dentro de um orçamento de tempo por quadro.
## A lógica (alturas, biomas) é do TerrainGenerator: a malha próxima usa a MESMA grade que o chão
## da simulação, então o que se vê é o que se pisa.

const SKIRT := 12.0                 # saia nas bordas: esconde frestas entre LODs diferentes
const BUDGET_USEC := 5000           # orçamento de montagem por quadro
const TREE_DENSITY := {"floresta": 0.34, "campo": 0.035, "pantano": 0.12, "geleira": 0.02, "montanha": 0.02, "praia": 0.0, "deserto": 0.006, "neve": 0.0, "vulcanico": 0.01, "oceano": 0.0}

var terrain: TerrainGenerator
var places: SettlementGenerator
var streamer := ChunkStreamer.new()
var world: SimWorld
var chunks := {}                    # chave -> {"node": Node3D, "anel": int, "corpo": StaticBody3D}
var last_build_ms := 0.0
var built_frame := 0
var _mat: StandardMaterial3D
var _water: StandardMaterial3D
var _trees := {}                    # tipo -> Mesh
var _bmat := {}                     # materiais compartilhados das construções
var _ubox: Mesh = Style.low_box(Vector3.ONE)
var _uprism: Mesh = Style.low_prism(Vector3.ONE, 0.0)
var _ucyl: Mesh = Style.low_cyl(0.45, 0.5, 1.0, 8)     # raio 0,5 na base: escala = diâmetro
var _ucone: Mesh = Style.low_cyl(0.0, 0.5, 1.0, 8)


func setup(t: TerrainGenerator, w: SimWorld) -> void:
	terrain = t
	world = w
	streamer.chunks_por_eixo = t.chunks_per_axis
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true            # cores da paleta são sRGB (sem isso o chão fica lavado)
	_mat.roughness = 0.92
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # saias e copas vistas dos dois lados
	_water = StandardMaterial3D.new()
	_water.albedo_color = Color(0.2, 0.46, 0.6, 0.78)
	_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.roughness = 0.08
	_water.metallic = 0.1
	_water.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trees.pinheiro = _tree_mesh(true)
	_trees.copa = _tree_mesh(false)
	places = SettlementGenerator.new(t)
	_bmat = {"parede": Style.mat(Color("#cdbfa8"), 0.92), "pedra": Style.mat(Color("#8f877c"), 0.9), "telhado": Style.mat(Color("#8a3a2c"), 0.85),
		"madeira": Style.mat(Color("#6a4a30"), 0.9), "janela": Style.mat(Color("#2a3440"), 0.35), "luz": Style.glow_mat(Color("#ffcc88"), 1.4),
		"concreto": Style.mat(Color("#a8a49c"), 0.95), "vidro": Style.mat(Color("#3a5a70"), 0.25, 0.2)}


## Monta na hora o núcleo físico e a camada visual em volta de `local_pos` (antes do primeiro
## passo da física: ninguém nasce caindo no vazio).
func prime(local_pos: Vector3) -> void:
	var p := streamer.plan(_center(local_pos))
	for it in p.carregar:
		if int(it.anel) <= 1:
			_build(it)


func _center(local_pos: Vector3) -> Vector2i:
	var g := world.to_global(local_pos)
	return WorldCoords.chunk_of(g.x, g.z)


func update(local_pos: Vector3, vel: Vector3) -> void:
	var p := streamer.plan(_center(local_pos), Vector2(vel.x, vel.z))
	for k in p.descarregar:
		_free(k)
	var t0 := Time.get_ticks_usec()
	var n := 0
	built_frame = 0
	for it in p.mudar + p.carregar:
		# Núcleo físico sempre entra no mesmo quadro (colisão); o resto respeita o orçamento.
		if int(it.anel) > 0 and n > 0 and Time.get_ticks_usec() - t0 > BUDGET_USEC:
			break
		_build(it)
		n += 1
	built_frame = n
	if n > 0:
		last_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0 / n


func _free(k: String) -> void:
	world.remove_statics(k)
	var ch: Dictionary = chunks.get(k, {})
	if not ch.is_empty():
		(ch.node as Node3D).queue_free()
		chunks.erase(k)
	streamer.mark_unloaded(k)


func _build(it: Dictionary) -> void:
	var k: String = it.chave
	var c: Vector2i = it.c
	var ring := int(it.anel)
	if chunks.has(k):
		(chunks[k].node as Node3D).queue_free()
		chunks.erase(k)
	var res := int(it.res)
	var hs := terrain.chunk_heights(c, res)
	var node := Node3D.new()
	node.name = "chunk_%s" % k
	node.position = Vector3(c.x * WorldCoords.CHUNK - world.origin.x, 0.0, c.y * WorldCoords.CHUNK - world.origin.y)
	add_child(node)
	world.remove_statics(k)
	var built := _mesh(c, res, hs, ring == 0)
	var mi := MeshInstance3D.new()
	mi.mesh = built.mesh
	mi.material_override = _mat
	node.add_child(mi)
	if float(built.min_h) < TerrainGenerator.SEA:
		var wq := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(WorldCoords.CHUNK, WorldCoords.CHUNK)
		wq.mesh = pm
		wq.material_override = _water
		wq.position = Vector3(WorldCoords.CHUNK * 0.5, TerrainGenerator.SEA, WorldCoords.CHUNK * 0.5)
		wq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(wq)
	var body: StaticBody3D = null
	if ring == 0:
		body = StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(built.faces)
		cs.shape = shape
		body.add_child(cs)
		node.add_child(body)
	var bs := places.buildings_in_chunk(c)
	_place_labels(node, c)
	if ring <= 1:
		_plant(node, _clear_trees(built.trees, bs, c))
	if not bs.is_empty():
		_buildings(node, bs, c, ring, k)
	chunks[k] = {"node": node, "anel": ring, "corpo": body}
	streamer.mark_loaded(k, c, ring)


## Nome do lugar sobre a praça, visível de longe (descobrir lugares andando).
func _place_labels(node: Node3D, c: Vector2i) -> void:
	for s in places.near((c.x + 0.5) * WorldCoords.CHUNK, (c.y + 0.5) * WorldCoords.CHUNK, WorldCoords.CHUNK):
		if WorldCoords.chunk_of(float(s.x), float(s.z)) != c:
			continue
		var l := Label3D.new()
		l.text = "%s\n%s" % [s.nome, SettlementGenerator.TIPOS[str(s.tipo)].rotulo]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 96
		l.pixel_size = 0.05
		l.outline_size = 18
		l.modulate = Color("#fff0f5")
		l.outline_modulate = Color(0.06, 0.04, 0.08, 0.85)
		l.position = Vector3(float(s.x) - c.x * WorldCoords.CHUNK, float(s.y) + 26.0, float(s.z) - c.y * WorldCoords.CHUNK)
		node.add_child(l)


## Árvore não nasce dentro de casa nem na praça.
func _clear_trees(trees: Array, bs: Array, c: Vector2i) -> Array:
	var gx0 := c.x * WorldCoords.CHUNK
	var gz0 := c.y * WorldCoords.CHUNK
	var near_places := places.near(gx0 + 128.0, gz0 + 128.0, 200.0)
	return trees.filter(func(t: Dictionary) -> bool:
		var gx := gx0 + float(t.p.x)
		var gz := gz0 + float(t.p.z)
		for s in near_places:
			if Vector2(gx - float(s.x), gz - float(s.z)).length() < float(s.raio) * 0.9:
				return false
		return true)


## Construções do chunk: geometria low poly; no núcleo físico, colisão (corpo e simulação).
func _buildings(node: Node3D, bs: Array, c: Vector2i, ring: int, k: String) -> void:
	var gx0 := c.x * WorldCoords.CHUNK
	var gz0 := c.y * WorldCoords.CHUNK
	for b in bs:
		var w := float(b.tam[0])
		var d := float(b.tam[1])
		var h := float(b.tam[2])
		var base := float(b.base)
		var plinth := float(b.topo_terreno) - base + 0.3
		var bn := Node3D.new()
		bn.position = Vector3(float(b.x) - gx0, base, float(b.z) - gz0)
		bn.rotation.y = -float(b.rot)
		node.add_child(bn)
		var kind := str(b.tipo)
		if ring == 2:
			# Longe: só a silhueta.
			bn.add_child(_unit(_ubox, _bmat.concreto if kind == "predio" else _bmat.parede, Vector3(w, h + plinth, d), Vector3(0, (h + plinth) * 0.5, 0)))
		else:
			_building_mesh(bn, kind, w, d, h, plinth)
		if ring == 0:
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(w, h + plinth, d)
			cs.shape = bx
			cs.position = Vector3(0, (h + plinth) * 0.5, 0)
			sb.add_child(cs)
			bn.add_child(sb)
			# Mesma caixa para projéteis, raios e IA (AABB da caixa girada, em metros locais).
			var lp := world.to_local(Vector3(float(b.x), base, float(b.z)))
			var cr := absf(cos(float(b.rot)))
			var sr := absf(sin(float(b.rot)))
			var ext := Vector2(w * cr + d * sr, w * sr + d * cr)
			world.add_static_box(AABB(Vector3(lp.x - ext.x * 0.5, base, lp.z - ext.y * 0.5), Vector3(ext.x, h + plinth, ext.y)), k)


func _building_mesh(bn: Node3D, kind: String, w: float, d: float, h: float, plinth: float) -> void:
	var m: Dictionary = _bmat
	bn.add_child(_unit(_ubox, m.pedra, Vector3(w + 0.6, plinth, d + 0.6), Vector3(0, plinth * 0.5, 0)))
	var y0 := plinth
	match kind:
		"torre":
			bn.add_child(_unit(_ucyl, m.pedra, Vector3(w, h, w), Vector3(0, y0 + h * 0.5, 0)))
			bn.add_child(_unit(_ucone, m.telhado, Vector3(w * 1.3, 3.0, w * 1.3), Vector3(0, y0 + h + 1.5, 0)))
			bn.add_child(_unit(_ubox, m.luz, Vector3(0.6, 1.2, 0.1), Vector3(0, y0 + h * 0.75, w * 0.48)))
		"templo":
			bn.add_child(_unit(_ubox, m.pedra, Vector3(w, 1.0, d), Vector3(0, y0 + 0.5, 0)))
			for sx in [-1.0, 1.0]:
				for sz in [-0.4, 0.0, 0.4]:
					bn.add_child(_unit(_ucyl, m.parede, Vector3(0.8, h - 2.0, 0.8), Vector3(sx * (w * 0.5 - 0.8), y0 + 1.0 + (h - 2.0) * 0.5, sz * d)))
			bn.add_child(_unit(_ubox, m.parede, Vector3(w * 0.62, h - 2.0, d * 0.7), Vector3(0, y0 + 1.0 + (h - 2.0) * 0.5, 0)))
			bn.add_child(_unit(_uprism, m.telhado, Vector3(w + 0.8, 2.4, d + 0.8), Vector3(0, y0 + h + 0.2, 0)))
		"predio":
			bn.add_child(_unit(_ubox, m.concreto, Vector3(w, h, d), Vector3(0, y0 + h * 0.5, 0)))
			var floors := maxi(1, int(h / 3.2))
			for f in floors:
				for side in [-1.0, 1.0]:
					bn.add_child(_unit(_ubox, m.vidro, Vector3(w * 0.86, 1.3, 0.06), Vector3(0, y0 + 1.8 + f * 3.2, side * (d * 0.5 + 0.02))))
			bn.add_child(_unit(_ubox, m.pedra, Vector3(w * 1.02, 0.5, d * 1.02), Vector3(0, y0 + h + 0.25, 0)))
		_:
			var wall: Material = m.madeira if kind == "armazem" else m.parede
			bn.add_child(_unit(_ubox, wall, Vector3(w, h, d), Vector3(0, y0 + h * 0.5, 0)))
			bn.add_child(_unit(_uprism, m.telhado, Vector3(w + 0.8, 2.2 if kind == "casa" else 1.6, d + 0.8), Vector3(0, y0 + h + 1.0, 0)))
			bn.add_child(_unit(_ubox, m.madeira, Vector3(1.2, 2.1, 0.08), Vector3(0, y0 + 1.05, d * 0.5 + 0.03)))
			for sx in [-0.3, 0.3]:
				bn.add_child(_unit(_ubox, m.janela, Vector3(0.9, 0.8, 0.06), Vector3(sx * w, y0 + h * 0.55, d * 0.5 + 0.03)))


## Malha unitária escalada: tamanhos variados sem criar (nem guardar) uma malha por construção.
func _unit(mesh: Mesh, mat: Material, size: Vector3, pos: Vector3) -> MeshInstance3D:
	return Style.mesh_node(mesh, mat, pos, Vector3.ZERO, size)


## Malha facetada: cada triângulo com a própria normal e a cor da célula (sem textura).
func _mesh(c: Vector2i, res: int, hs: PackedFloat32Array, want_faces: bool) -> Dictionary:
	var step := WorldCoords.CHUNK / res
	var n := res + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var faces := PackedVector3Array()
	var trees := []
	var min_h := INF
	var gx0 := c.x * WorldCoords.CHUNK
	var gz0 := c.y * WorldCoords.CHUNK
	for j in res:
		for i in res:
			var h00 := hs[j * n + i]
			var h10 := hs[j * n + i + 1]
			var h01 := hs[(j + 1) * n + i]
			var h11 := hs[(j + 1) * n + i + 1]
			min_h = minf(min_h, minf(minf(h00, h10), minf(h01, h11)))
			var p00 := Vector3(i * step, h00, j * step)
			var p10 := Vector3((i + 1) * step, h10, j * step)
			var p01 := Vector3(i * step, h01, (j + 1) * step)
			var p11 := Vector3((i + 1) * step, h11, (j + 1) * step)
			var hc := (h00 + h10 + h01 + h11) * 0.25
			var slope := (absf(h10 - h00) + absf(h01 - h00) + absf(h11 - h10) + absf(h11 - h01)) / (2.0 * step)
			var gx := gx0 + (i + 0.5) * step
			var gz := gz0 + (j + 0.5) * step
			var col := terrain.color_at(gx, gz, hc, slope)
			# Mesma diagonal do chão da simulação: (00,10,11) e (00,11,01).
			_tri(verts, norms, cols, p00, p11, p10, col)
			_tri(verts, norms, cols, p00, p01, p11, col.darkened(0.035))
			if want_faces:
				faces.append_array([p00, p11, p10, p00, p01, p11])
			if res >= 32 and hc > TerrainGenerator.SEA + 0.5 and slope < 0.7:
				var b := terrain.biome_at(gx, gz, hc, slope)
				var hh := fposmod(sin(gx * 0.731 + gz * 1.913) * 9157.31, 1.0)
				if hh < float(TREE_DENSITY.get(b, 0.0)):
					var jx := fposmod(hh * 977.0, 1.0) - 0.5
					var jz := fposmod(hh * 631.0, 1.0) - 0.5
					var tp := Vector3((i + 0.5 + jx * 0.8) * step, 0.0, (j + 0.5 + jz * 0.8) * step)
					tp.y = terrain.surface_at(gx0 + tp.x, gz0 + tp.z) - 0.2
					trees.append({"p": tp, "tipo": "pinheiro" if b in ["geleira", "montanha", "neve"] or hh < 0.05 else "copa", "s": 0.8 + fposmod(hh * 331.0, 1.0) * 0.7, "r": hh * TAU * 13.0})
	_skirts(verts, norms, cols, res, step, hs)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return {"mesh": m, "faces": faces, "trees": trees, "min_h": min_h}


func _tri(v: PackedVector3Array, nn: PackedVector3Array, cc: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	# Godot: face da frente no sentido horário, virada para cima qualquer que seja a ordem.
	if nrm.y < 0.0:
		nrm = -nrm
		v.append_array([a, b, c])
	else:
		v.append_array([a, c, b])
	nn.append_array([nrm, nrm, nrm])
	cc.append_array([col, col, col])


func _skirts(v: PackedVector3Array, nn: PackedVector3Array, cc: PackedColorArray, res: int, step: float, hs: PackedFloat32Array) -> void:
	var n := res + 1
	var col := Color("#5a5048")
	for i in res:
		for side in 4:
			var a: Vector3
			var b: Vector3
			match side:
				0:
					a = Vector3(i * step, hs[i], 0)
					b = Vector3((i + 1) * step, hs[i + 1], 0)
				1:
					a = Vector3(i * step, hs[res * n + i], WorldCoords.CHUNK)
					b = Vector3((i + 1) * step, hs[res * n + i + 1], WorldCoords.CHUNK)
				2:
					a = Vector3(0, hs[i * n], i * step)
					b = Vector3(0, hs[(i + 1) * n], (i + 1) * step)
				_:
					a = Vector3(WorldCoords.CHUNK, hs[i * n + res], i * step)
					b = Vector3(WorldCoords.CHUNK, hs[(i + 1) * n + res], (i + 1) * step)
			var a2 := a - Vector3(0, SKIRT, 0)
			var b2 := b - Vector3(0, SKIRT, 0)
			_tri(v, nn, cc, a, b, b2, col)
			_tri(v, nn, cc, a, b2, a2, col)


func _plant(node: Node3D, trees: Array) -> void:
	for kind in ["pinheiro", "copa"]:
		var list := trees.filter(func(t: Dictionary) -> bool: return str(t.tipo) == kind)
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _trees[kind]
		mm.instance_count = list.size()
		for i in list.size():
			var t: Dictionary = list[i]
			var b := Basis(Vector3.UP, float(t.r)).scaled(Vector3.ONE * float(t.s))
			mm.set_instance_transform(i, Transform3D(b, t.p))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat
		node.add_child(mmi)


## Árvore low poly com cores na malha (tronco + copa): uma malha compartilhada por todas.
func _tree_mesh(pine: bool, tint: Variant = null) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color("#5a3f2a")
	var leaf := Color("#2f5a2e") if pine else Color("#4a7a34")
	if tint is Color:
		leaf = leaf.lerp(tint, 0.75)
	_cone(st, Vector3.ZERO, 0.28, 0.2, 2.2 if pine else 2.6, 5, trunk)
	if pine:
		_cone(st, Vector3(0, 1.4, 0), 2.0, 0.0, 3.2, 6, leaf)
		_cone(st, Vector3(0, 3.0, 0), 1.5, 0.0, 2.8, 6, leaf.lightened(0.06))
		_cone(st, Vector3(0, 4.5, 0), 1.0, 0.0, 2.2, 6, leaf.lightened(0.12))
	else:
		_cone(st, Vector3(0, 2.0, 0), 1.4, 2.1, 1.4, 6, leaf)
		_cone(st, Vector3(0, 3.4, 0), 2.1, 0.6, 1.8, 6, leaf.lightened(0.07))
	st.generate_normals()
	return st.commit()


## Uma pedra solta (tronco de cone baixo e torto, com tampa).
func _rock_mesh(col: Color = Color("#77736c")) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, Vector3(0, -0.3, 0), 1.0, 0.72, 0.75, 6, col.darkened(0.08))
	_cone(st, Vector3(0.08, 0.45, 0.05), 0.72, 0.0, 0.42, 6, col.lightened(0.05))
	st.generate_normals()
	return st.commit()


func _cone(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color) -> void:
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for p in [b0, t0, b1, b1, t0, t1]:
			st.set_color(col)
			st.add_vertex(p)


func stats() -> Dictionary:
	return {"fisico": streamer.count_ring(0), "visual": streamer.count_ring(1), "intermediario": streamer.count_ring(2),
		"fila": int(streamer.stats.fila), "ms_por_chunk": last_build_ms, "montados_quadro": built_frame,
		"carregados_total": int(streamer.stats.carregados), "descarregados_total": int(streamer.stats.descarregados)}
