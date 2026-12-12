class_name BuildView
extends Node3D
## As construções do criador desenhadas (CN-01): cada obra vira uma malha e, se não for só
## decorativa, um corpo com uma caixa por parte de peça (dá para andar no piso e subir a escada;
## a mira do modo criador acha a peça pela caixa). Obra a até 1,5 km aparece; refeita quando muda.
## Também desenha a "prévia transparente" da peça que vai ser posta.

const DESENHAR_M := 1500.0

var terrain: PlanetTerrain
var frame: LocalFrame
var builds: WorldBuilds
var world: SimWorld                     # CN-07: a simulação recebe as caixas das obras (tiros, desvio da IA)
var _nodes := {}              # id -> {node, frame, rev}
var _rev := {}                # id -> número da versão (mudou = refaz)
var _t := 99.0
var _seen_rev := 0
var _mat: StandardMaterial3D
var ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _ghost_key := ""
var sel_mesh: MeshInstance3D          # destaque das peças escolhidas (CN-02)
var _sel: Array = []
static var _mat_colors := {}


func setup(t: PlanetTerrain, fr: LocalFrame, b: WorldBuilds, w: SimWorld = null) -> void:
	terrain = t
	frame = fr
	builds = b
	world = w
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.9
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.vertex_color_use_as_albedo = true
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(1, 1, 1, 0.45)
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost = MeshInstance3D.new()
	ghost.name = "Previa"
	ghost.material_override = _ghost_mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	add_child(ghost)
	sel_mesh = MeshInstance3D.new()
	sel_mesh.name = "Selecao"
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 0.85, 0.25, 0.4)      # tinta amarela por cima (um pouco maior que a peça)
	sel_mesh.material_override = sm
	sel_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sel_mesh)


## Uma obra mudou (vazio = todas): refaz na próxima atualização.
func changed(id: String = "") -> void:
	if id.is_empty():
		for k in _nodes.keys():
			_rev[k] = int(_rev.get(k, 0)) + 1
	else:
		_rev[id] = int(_rev.get(id, 0)) + 1
	_t = 99.0


func update(focus: Vector3, dt: float) -> void:
	_t += dt
	if builds != null and builds.rev != _seen_rev:
		_seen_rev = builds.rev
		changed()
	if _t < 1.0 or builds == null:
		return
	_t = 0.0
	var fd := PlanetMath.normalized(frame.to_global(focus))
	var R := terrain.spec.radius()
	var want := {}
	for o in builds.obras:
		if R * PlanetMath.angle(PlanetMath.of(o.dir), fd) < DESENHAR_M:
			want[str(o.id)] = o
	for id in _nodes.keys():
		if not want.has(id) or int(_nodes[id].rev) != int(_rev.get(id, 0)):
			(_nodes[id].node as Node).queue_free()
			_nodes.erase(id)
			if world != null:
				world.remove_statics(static_key(id))     # só a obra mexida (CN-07)
	for id2 in want:
		if not _nodes.has(id2):
			_build(want[id2])


## Monta já (testes e capturas).
func flush(focus: Vector3) -> void:
	_t = 99.0
	update(focus, 0.0)


func _build(o: Dictionary) -> void:
	var cf := builds.frame_of(o)
	var holder := Node3D.new()
	holder.name = str(o.id)
	var mesh := obra_mesh(o)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat
		holder.add_child(mi)
	# Modelos importados (CN-08): uma cópia da cena de cada um, no lugar da peça.
	for p in o.get("pecas", []):
		if str(p.get("tipo", "")).begins_with("modelo:"):
			var mi := WorldBuilds.model_instance(str(p.tipo))
			if mi != null:
				mi.transform = WorldBuilds.piece_transform(p)
				holder.add_child(mi)
	if str(o.get("modo", "fisica")) != "decorativa":
		holder.add_child(obra_body(o))
	holder.transform = cf.rebase_transform(frame)
	add_child(holder)
	_nodes[str(o.id)] = {"node": holder, "frame": cf, "rev": int(_rev.get(str(o.id), 0))}
	_add_statics(o, cf)


func rebase(nf: LocalFrame) -> void:
	frame = nf
	for id in _nodes:
		(_nodes[id].node as Node3D).transform = (_nodes[id].frame as LocalFrame).rebase_transform(nf)
		if world != null:
			world.remove_statics(static_key(id))
			var o := builds.get_obra(str(id))
			if not o.is_empty():
				_add_statics(o, _nodes[id].frame)
	set_selection(_sel)


static func static_key(id: String) -> String:
	return "obra:" + id


## As caixas da obra na simulação (no referencial do mundo carregado), com a chave da obra: tiros,
## mira, desvio da IA e o empurrão de quem não tem corpo físico passam a vê-las. Decorativa não tem.
func _add_statics(o: Dictionary, cf: LocalFrame) -> void:
	if world == null or str(o.get("modo", "fisica")) == "decorativa":
		return
	var xo := cf.rebase_transform(frame)
	var key := static_key(str(o.id))
	for p in o.get("pecas", []):
		for bx in WorldBuilds.piece_boxes(p):
			var xf: Transform3D = xo * (bx[0] as Transform3D)
			var half: Vector3 = bx[1]
			world.add_static_box(xf * AABB(-half, half * 2.0), key)


## Tira todas as caixas das obras da simulação (ao sair do planeta).
func clear_statics() -> void:
	if world == null:
		return
	for id in _nodes:
		world.remove_statics(static_key(id))


## Destaca as peças escolhidas [{obra, i}] (amarelo transparente por cima delas).
func set_selection(sel: Array) -> void:
	_sel = sel.duplicate(true)
	if sel_mesh == null:
		return
	if _sel.is_empty() or builds == null:
		sel_mesh.mesh = null
		return
	var first := builds.get_obra(str(_sel[0].obra))
	if first.is_empty():
		sel_mesh.mesh = null
		return
	var cf := builds.frame_of(first)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in _sel:
		var o := builds.get_obra(str(s.obra))
		if o.is_empty() or int(s.i) >= (o.pecas as Array).size():
			continue
		var p: Dictionary = (o.pecas[int(s.i)] as Dictionary).duplicate(true)
		if str(o.id) != str(first.id):
			var lp := cf.to_local(builds.frame_of(o).to_global(WorldBuilds._v3(p.pos)))
			p.pos = [lp.x, lp.y, lp.z]
		p.erase("cor")
		p.erase("material")
		var sc := WorldBuilds._v3(p.get("escala", [1, 1, 1])) * 1.04      # um pouco maior, por cima
		p.escala = [sc.x, sc.y, sc.z]
		append_piece(st, p, true)
	sel_mesh.mesh = st.commit()
	sel_mesh.transform = cf.rebase_transform(frame)


static func piece_color(p: Dictionary, base_hex: String) -> Color:
	var c := Color(base_hex)
	if p.has("cor") and str(p.cor).is_valid_html_color():
		return c.lerp(Color(str(p.cor)), 0.75)
	var mat := str(p.get("material", ""))
	if mat.is_empty():
		return c
	if not _mat_colors.has(mat):
		_mat_colors[mat] = ""
		var loop := Engine.get_main_loop() as SceneTree
		var f: Node = loop.root.get_node_or_null("Forja") if loop != null else null
		if f != null and f.get("registry") != null:
			_mat_colors[mat] = str(Materials.get_def(f.registry, mat).get("aparencia", {}).get("cor", ""))
	var mc := str(_mat_colors[mat])
	return c.lerp(Color(mc), 0.6) if mc.is_valid_html_color() else c


## Soma as primitivas de uma peça (no referencial da obra) a uma malha em construção.
static func append_piece(st: SurfaceTool, p: Dictionary, model_box: bool = false) -> void:
	var def: Dictionary = WorldBuilds.pieces_def().get(str(p.get("tipo", "")), {})
	var xf := WorldBuilds.piece_transform(p)
	if def.has("modelo"):
		# O modelo importado é desenhado pela cena dele; aqui só a caixa (prévia e destaque).
		if model_box:
			var sz := WorldBuilds._v3(def.get("tamanho", [1, 1, 1]))
			PieceMeshes._box(st, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sz.y * 0.5, 0.0)), sz * 0.5, Color(0.85, 0.85, 0.9))
		return
	# Ruína: escura; peça machucada: um pouco escura (dano 0..1).
	var dark := float(WorldBuilds.cfg().get("dano", {}).get("escurece", 0.55)) if bool(p.get("ruina", false)) else 1.0 - 0.25 * float(p.get("dano", 0.0))
	for pr in def.get("prims", []):
		var kind := str(pr[0])
		if kind == "b":
			var local := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(float(pr[8])), deg_to_rad(float(pr[9])))), Vector3(pr[1], pr[2], pr[3]))
			PieceMeshes._box(st, xf * local, Vector3(pr[4], pr[5], pr[6]) * 0.5, piece_color(p, str(pr[7])) * Color(dark, dark, dark))
		elif kind == "bx":
			var local2 := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(float(pr[8]))), Vector3(pr[1], pr[2], pr[3]))
			PieceMeshes._box(st, xf * local2, Vector3(pr[4], pr[5], pr[6]) * 0.5, piece_color(p, str(pr[7])) * Color(dark, dark, dark))
		elif kind == "c":
			PieceMeshes._cone(st, xf, Vector3(pr[1], pr[2], pr[3]), float(pr[4]), float(pr[5]), float(pr[6]), int(pr[7]), piece_color(p, str(pr[8])) * Color(dark, dark, dark))


static func obra_mesh(o: Dictionary) -> ArrayMesh:
	var pcs: Array = o.get("pecas", [])
	if pcs.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in pcs:
		append_piece(st, p)
	st.generate_normals()
	return st.commit()


## Corpo com uma caixa por parte de peça; cada forma sabe de que obra e peça é (meta).
static func obra_body(o: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Corpo"
	var pcs: Array = o.get("pecas", [])
	for i in pcs.size():
		for bx in WorldBuilds.piece_boxes(pcs[i]):
			var xf: Transform3D = bx[0]
			var half: Vector3 = bx[1]
			var sx := xf.basis.x.length()
			var sy := xf.basis.y.length()
			var sz := xf.basis.z.length()
			var nb := Basis(xf.basis.x / maxf(sx, 1e-6), xf.basis.y / maxf(sy, 1e-6), xf.basis.z / maxf(sz, 1e-6))
			if nb.determinant() < 0.0:
				nb.x = -nb.x
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = (half * 2.0 * Vector3(sx, sy, sz)).max(Vector3.ONE * 0.05)
			cs.shape = shape
			cs.transform = Transform3D(nb, xf.origin)
			cs.set_meta("obra", str(o.id))
			cs.set_meta("peca", i)
			body.add_child(cs)
	return body


## Prévia: a peça (ou a planta) que vai ser posta, transparente, em `offset` no referencial `cf`.
## As peças vêm com posição relativa ao ponto da mira; `key` evita refazer a malha a cada quadro.
func set_ghost(visible_now: bool, cf: LocalFrame = null, pieces: Array = [], key: String = "", offset: Vector3 = Vector3.ZERO) -> void:
	ghost.visible = visible_now and cf != null
	if not ghost.visible:
		return
	if key != _ghost_key:
		_ghost_key = key
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in pieces:
			append_piece(st, p, true)
		st.generate_normals()
		ghost.mesh = st.commit()
	ghost.transform = cf.rebase_transform(frame) * Transform3D(Basis.IDENTITY, offset)


## Quantas obras desenhadas têm corpo de colisão (decorativa não tem).
func body_count() -> int:
	var n := 0
	for id in _nodes:
		for ch in (_nodes[id].node as Node).get_children():
			if ch is StaticBody3D:
				n += 1
	return n


func built_count() -> int:
	return _nodes.size()
