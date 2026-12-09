class_name ArenaBuilder
extends RefCounted
## Monta o cenário 3D de uma arena (gerada ou fixa): céu, sol, chão facetado,
## obstáculos com colisão idêntica à simulação e decoração em MultiMesh.


## Céu, névoa, pós e sol. Também usado pelo Mundo Principal (sem chão de arena).
static func environment(parent: Node3D, arena: Dictionary, open_world: bool = false) -> Dictionary:
	var cores: Dictionary = arena.get("cores", {})
	# --- ambiente
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color.html(str(cores.get("ceu_topo", "#3a78c8")))
	sm.sky_horizon_color = Color.html(str(cores.get("ceu_horizonte", "#e9c9a0")))
	sm.ground_horizon_color = sm.sky_horizon_color.darkened(0.2)
	sm.ground_bottom_color = Color.html(str(cores.get("rocha", "#5d5853"))).darkened(0.5)
	sm.sun_angle_max = 20.0
	sm.sky_curve = 0.12
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color.html(str(cores.get("neblina", "#d8c4a8")))
	env.fog_density = 0.0032
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	var sol: Dictionary = arena.get("sol", {"altura": 45.0, "azimute": 30.0})
	sun.rotation_degrees = Vector3(-float(sol.altura), float(sol.azimute), 0)
	sun.light_color = Color.html(str(cores.get("sol", "#fff0d8")))
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.shadow_blur = 1.5
	parent.add_child(sun)
	if open_world:
		# Mundo aberto: névoa que deixa ver montanhas a quilômetros; sombras até mais longe.
		env.fog_density = 0.00045
		env.fog_sky_affect = 0.15
		env.fog_aerial_perspective = 0.35
		env.ambient_light_energy = 0.38
		sun.directional_shadow_max_distance = 160.0
	var est: Dictionary = arena.get("estilo", {})
	if not est.is_empty():
		apply_style(env, sm, sun, est, open_world)
	return {"ambiente": env, "sol": sun}


## Estilo visual do universo (Expansão Gráfica §83): céu, sol, ambiente, névoa, exposição,
## saturação, contraste e intensidade dos brilhos. Só apresentação: não muda nenhuma regra.
## A névoa é um multiplicador sobre a densidade da cena (arena e mundo aberto têm bases diferentes).
static func apply_style(env: Environment, sm: ProceduralSkyMaterial, sun: DirectionalLight3D, est: Dictionary, open_world: bool = false) -> void:
	var l: Dictionary = est.get("luz", {})
	if l.has("ceu_topo"):
		sm.sky_top_color = Color.html(str(l.ceu_topo))
	if l.has("ceu_horizonte"):
		sm.sky_horizon_color = Color.html(str(l.ceu_horizonte))
		sm.ground_horizon_color = sm.sky_horizon_color.darkened(0.2)
	if l.has("sol"):
		sun.light_color = Color.html(str(l.sol))
	sun.light_energy = float(l.get("sol_energia", sun.light_energy))
	if l.has("sol_altura"):
		sun.rotation_degrees.x = -float(l.sol_altura)
	env.ambient_light_energy = float(l.get("ambiente_energia", env.ambient_light_energy)) * (0.76 if open_world else 1.0)
	if l.has("neblina"):
		env.fog_light_color = Color.html(str(l.neblina))
	env.fog_density *= float(l.get("neblina_densidade", 1.0))
	env.tonemap_exposure = float(l.get("exposicao", 1.0))
	env.adjustment_saturation = float(l.get("saturacao", env.adjustment_saturation))
	env.adjustment_contrast = float(l.get("contraste", env.adjustment_contrast))
	env.glow_intensity = 0.7 * float(l.get("brilho_efeitos", 1.0))


static func build(parent: Node3D, arena: Dictionary) -> Dictionary:
	var cores: Dictionary = arena.get("cores", {})
	var R := float(arena.get("raio", 30.0))
	var envd := environment(parent, arena)
	var env: Environment = envd.ambiente
	var sun: DirectionalLight3D = envd.sol
	# --- chão facetado (triângulos com variação de cor)
	parent.add_child(_ground(R + 7.0, cores, int(arena.get("seed", 1))))
	if str(arena.get("piso", "lajotas")) == "lajotas":
		parent.add_child(_tiles(R * 0.74, cores, int(arena.get("seed", 1))))
	_sky_islands(parent, cores, int(arena.get("seed", 1)), R)
	var floor_body := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(R * 2.0 + 40.0, 2.0, R * 2.0 + 40.0)
	fs.shape = box
	fs.position = Vector3(0, -1.0, 0)
	floor_body.add_child(fs)
	parent.add_child(floor_body)
	# --- obstáculos (colisão = mesma definição usada pela simulação)
	var rock := Style.mat(Color.html(str(cores.get("rocha", "#5d5853"))), 0.9)
	var stone := Style.mat(Color.html(str(cores.get("chao2", "#8d8781"))).lightened(0.05), 0.88)
	var detail_c := Color.html(str(cores.get("detalhe", "#a3322f")))
	var crystal := Style.mat(detail_c, 0.25, 0.0, 2.2)
	var leaf := Style.mat(Color.html(str(cores.get("grama", "#557733"))), 0.85)
	var ice := Style.mat(Color("#bfe8ff"), 0.15, 0.0, 0.2)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.albedo_color.a = 0.85
	for o in arena.get("obstaculos", []):
		var node := Node3D.new()
		node.position = Vector3(o.pos[0], o.pos[1], o.pos[2])
		node.rotation.y = -float(o.get("rot", 0.0))
		parent.add_child(node)
		match str(o.tipo):
			"pilar":
				var h := float(o.altura)
				var r := float(o.raio)
				node.add_child(Style.mesh_node(Style.low_box(Vector3(r * 2.6, 0.4, r * 2.6)), stone, Vector3(0, 0.2, 0)))
				node.add_child(Style.mesh_node(Style.low_cyl(r * 0.9, r, h - 0.8, 8), stone, Vector3(0, h * 0.5, 0)))
				node.add_child(Style.mesh_node(Style.low_box(Vector3(r * 2.4, 0.4, r * 2.4)), stone, Vector3(0, h - 0.2, 0)))
				node.add_child(Style.mesh_node(Style.low_box(Vector3(0.06, h * 0.4, 0.06)), crystal, Vector3(r * 0.92, h * 0.45, 0)))
			"pilar_quebrado":
				var h := float(o.altura)
				var r := float(o.raio)
				node.add_child(Style.mesh_node(Style.low_box(Vector3(r * 2.5, 0.35, r * 2.5)), stone, Vector3(0, 0.17, 0)))
				node.add_child(Style.mesh_node(Style.low_cyl(r * 0.85, r, h, 8), stone, Vector3(0, h * 0.5, 0)))
				node.add_child(Style.mesh_node(Style.low_prism(Vector3(r * 1.6, 0.7, r * 1.6), 0.2), stone, Vector3(0, h + 0.3, 0), Vector3(0, 0.6, 0.15)))
				node.add_child(Style.mesh_node(Style.low_box(Vector3(r * 1.2, 0.5, r * 0.9)), rock, Vector3(r * 1.6, 0.25, 0.4), Vector3(0.2, 0.7, 0.3)))
			"bloco":
				var s := Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
				node.add_child(Style.mesh_node(Style.low_box(s), stone, Vector3(0, s.y * 0.5, 0)))
				node.add_child(Style.mesh_node(Style.low_box(Vector3(s.x * 0.98, 0.08, 0.04)), crystal, Vector3(0, s.y * 0.6, -s.z * 0.5)))
			"predio", "casa":
				var s := Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
				var wall := Style.mat(Color(arena.cores.get("chao2", "#c2bbb0")).lerp(Color("#e8dccb"), 0.5), 0.9)
				var roof := Style.mat(Color(arena.cores.get("detalhe", "#e0213a")).darkened(0.35), 0.8)
				var win := Style.mat(Color("#2a3a4a"), 0.3)
				node.add_child(Style.mesh_node(Style.low_box(s), wall, Vector3(0, s.y * 0.5, 0)))
				if str(o.tipo) == "casa":
					node.add_child(Style.mesh_node(Style.low_prism(Vector3(s.x * 1.1, 1.2, s.z * 1.1), 0.0), roof, Vector3(0, s.y + 0.6, 0)))
				else:
					node.add_child(Style.mesh_node(Style.low_box(Vector3(s.x * 1.04, 0.3, s.z * 1.04)), roof, Vector3(0, s.y + 0.15, 0)))
				var floors := maxi(1, int(s.y / 2.6))
				for f in floors:
					for side2 in [-1.0, 1.0]:
						node.add_child(Style.mesh_node(Style.low_box(Vector3(s.x * 0.7, 0.9, 0.05)), win, Vector3(0, 1.4 + f * 2.6, side2 * (s.z * 0.5 + 0.01))))
			"arco":
				var s := Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
				for side in [-1.0, 1.0]:
					node.add_child(Style.mesh_node(Style.low_box(Vector3(1.0, s.y, 1.0)), stone, Vector3(0, s.y * 0.5, side * (s.x * 0.5 - 0.5))))
				node.add_child(Style.mesh_node(Style.low_box(Vector3(1.2, 0.8, s.x + 0.6)), stone, Vector3(0, s.y + 0.4, 0)))
				var banner := Style.mat(detail_c.darkened(0.25), 0.8)
				banner.cull_mode = BaseMaterial3D.CULL_DISABLED
				node.add_child(Style.mesh_node(Style.low_prism(Vector3(1.4, 2.4, 0.04), 0.5), banner, Vector3(0.62, s.y - 1.2, 0), Vector3(PI, PI / 2, 0)))
			"rocha_grande":
				var r := float(o.raio)
				node.add_child(Style.mesh_node(Style.low_sphere(1.0, 6, 4), rock, Vector3(0, float(o.altura) * 0.45, 0), Vector3(0.3, 0.5, 0.1), Vector3(r * 1.1, float(o.altura) * 0.6, r)))
			"espinho_gelo":
				var r := float(o.raio)
				var h := float(o.altura)
				node.add_child(Style.mesh_node(Style.low_cyl(0.0, r * 1.2, h, 5), ice, Vector3(0, h * 0.5, 0), Vector3(0.08, 0, -0.06)))
				node.add_child(Style.mesh_node(Style.low_cyl(0.0, r * 0.7, h * 0.6, 5), ice, Vector3(r * 0.9, h * 0.3, 0.2), Vector3(0, 0, -0.35)))
			"arvore":
				var h := float(o.altura)
				var bark := Style.mat(Color("#4a3426"), 0.95)
				node.add_child(Style.mesh_node(Style.low_cyl(float(o.raio) * 0.7, float(o.raio), h * 0.6, 6), bark, Vector3(0, h * 0.3, 0)))
				for i in 3:
					node.add_child(Style.mesh_node(Style.low_sphere(1.0, 6, 4), leaf, Vector3((i - 1) * 0.9, h * (0.6 + i * 0.1), (i % 2) * 0.7), Vector3(0, i, 0), Vector3.ONE * (2.2 - i * 0.4)))
		var body := StaticBody3D.new()
		node.add_child(body)
		_collider_for(o, body)
	# --- borda de rochas (MultiMesh) e decoração
	_multimesh(parent, Style.low_sphere(1.0, 5, 3), rock, arena.get("borda", []), Vector3(1.0, 0.75, 1.0))
	var by_type := {}
	for d in arena.get("decoracao", []):
		var t := str(d.tipo)
		if not by_type.has(t):
			by_type[t] = []
		by_type[t].append(d)
	for t in by_type:
		match t:
			"cristal": _multimesh(parent, Style.low_cyl(0.0, 0.22, 1.1, 5), crystal, by_type[t], Vector3(1, 1, 1), 0.4)
			"rocha": _multimesh(parent, Style.low_sphere(0.4, 5, 3), rock, by_type[t], Vector3(1, 0.6, 1))
			"grama": _multimesh(parent, Style.low_cyl(0.0, 0.12, 0.45, 3), leaf, by_type[t], Vector3(1, 1, 1), 0.15)
			"arvore_pequena": _multimesh(parent, Style.low_sphere(0.8, 5, 3), leaf, by_type[t], Vector3(1, 1.3, 1), 0.8)
	return {"ambiente": env, "sol": sun}


static func _collider_for(o: Dictionary, body: StaticBody3D) -> void:
	match str(o.forma):
		"cilindro":
			var cs := CollisionShape3D.new()
			var c := CylinderShape3D.new()
			c.radius = float(o.raio)
			c.height = float(o.altura)
			cs.shape = c
			cs.position = Vector3(0, float(o.altura) * 0.5, 0)
			body.add_child(cs)
		"caixa":
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(o.tamanho[0], o.tamanho[1], o.tamanho[2])
			cs.shape = b
			cs.position = Vector3(0, float(o.tamanho[1]) * 0.5, 0)
			body.add_child(cs)
		"arco":
			for side in [-1.0, 1.0]:
				var cs := CollisionShape3D.new()
				var c := CylinderShape3D.new()
				c.radius = 0.55
				c.height = float(o.tamanho[1])
				cs.shape = c
				cs.position = Vector3(0, float(o.tamanho[1]) * 0.5, side * (float(o.tamanho[0]) * 0.5 - 0.5))
				body.add_child(cs)


static func _multimesh(parent: Node3D, mesh: Mesh, mat: Material, items: Array, base_scale: Vector3, y_off: float = 0.0) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		var d: Dictionary = items[i]
		var s := float(d.get("escala", 1.0))
		var b := Basis(Vector3.UP, float(d.get("rot", 0.0))).scaled(base_scale * s)
		mm.set_instance_transform(i, Transform3D(b, Vector3(d.pos[0], y_off * s, d.pos[2])))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)


## Piso de lajotas de pedra (como nas referências): placas com juntas, alturas e tons variados.
static func _tiles(r: float, cores: Dictionary, seed_value: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c1 := Color.html(str(cores.get("chao", "#a9a39b")))
	var c2 := Color.html(str(cores.get("chao2", "#c2bbb0")))
	var accent := Color.html(str(cores.get("detalhe", "#e0213a")))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 17
	var size := 1.7
	var gap := 0.07
	var n := int(r / size) + 1
	for ix in range(-n, n):
		for iz in range(-n, n):
			var x0 := ix * size + gap * 0.5
			var z0 := iz * size + gap * 0.5
			var cx := x0 + size * 0.5
			var cz := z0 + size * 0.5
			var d := Vector2(cx, cz).length()
			if d > r - rng.randf_range(0.0, 3.0):
				continue
			if rng.randf() < 0.04:
				continue   # lajota faltando: a terra aparece
			var h := 0.03 + rng.randf_range(0.0, 0.05)
			var col := c1.lerp(c2, rng.randf()).darkened(rng.randf_range(0.0, 0.12))
			if absf(d - 7.0) < 0.9:
				col = accent.darkened(0.45).lerp(col, 0.35)
			var s := size - gap
			var tilt := Vector2(rng.randf_range(-0.015, 0.015), rng.randf_range(-0.015, 0.015))
			var a := Vector3(x0, h + tilt.x, z0)
			var b := Vector3(x0 + s, h - tilt.x, z0)
			var c := Vector3(x0 + s, h + tilt.y, z0 + s)
			var e := Vector3(x0, h - tilt.y, z0 + s)
			for tri in [[a, b, c], [a, c, e]]:
				var cr: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
				if cr.y > 0.0:
					tri = [tri[0], tri[2], tri[1]]
				for v in tri:
					st.set_color(col)
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
			# Bordas laterais para dar espessura à lajota.
			for edge in [[a, b], [b, c], [c, e], [e, a]]:
				var p0: Vector3 = edge[0]
				var p1: Vector3 = edge[1]
				var q0 := Vector3(p0.x, 0.0, p0.z)
				var q1 := Vector3(p1.x, 0.0, p1.z)
				var side_col := col.darkened(0.3)
				var nrm := (p1 - p0).cross(Vector3.UP).normalized()
				for tri in [[p0, q0, p1], [p1, q0, q1]]:
					var cr2: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
					if cr2.dot(nrm) > 0.0:
						tri = [tri[0], tri[2], tri[1]]
					for v in tri:
						st.set_color(side_col)
						st.set_normal(-nrm if (Vector3(cx, 0, cz) - p0).dot(nrm) > 0.0 else nrm)
						st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


## Ilhas flutuantes ao fundo (como nas referências), só visuais.
static func _sky_islands(parent: Node3D, cores: Dictionary, seed_value: int, R: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 99
	var rock := Style.mat(Color.html(str(cores.get("rocha", "#8f8a83"))).darkened(0.1), 0.95)
	var grass := Style.mat(Color.html(str(cores.get("grama", "#6f9a3c"))), 0.9)
	for i in 3:
		var a := rng.randf_range(0, TAU)
		var d := R * rng.randf_range(2.6, 3.6)
		var s := rng.randf_range(5.0, 10.0)
		var node := Node3D.new()
		node.position = Vector3(cos(a) * d, rng.randf_range(22.0, 38.0), sin(a) * d)
		parent.add_child(node)
		node.add_child(Style.mesh_node(Style.low_cyl(s, s * 0.15, s * 1.6, 7), rock, Vector3(0, -s * 0.8, 0), Vector3(0, rng.randf() * TAU, 0)))
		node.add_child(Style.mesh_node(Style.low_cyl(s * 1.02, s, s * 0.25, 7), grass, Vector3(0, 0.1, 0)))
		for k in 3:
			node.add_child(Style.mesh_node(Style.low_sphere(s * 0.18, 5, 3), grass, Vector3(rng.randf_range(-s, s) * 0.5, s * 0.25, rng.randf_range(-s, s) * 0.5)))


static func _ground(R: float, cores: Dictionary, seed_value: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c1 := Color.html(str(cores.get("chao", "#7a7470")))
	var c2 := Color.html(str(cores.get("chao2", "#8d8781")))
	var grass := Color.html(str(cores.get("grama", "#5f7a3a")))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var step := 2.4
	var n := int(ceil(R / step)) + 1
	var pts := {}
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var p := Vector3(ix * step + rng.randf_range(-0.6, 0.6), 0.0, iz * step + rng.randf_range(-0.6, 0.6) + (step * 0.5 if ix % 2 == 0 else 0.0))
			var d := Vector2(p.x, p.z).length()
			if d > R - 6.0:
				p.y = (d - (R - 6.0)) * 0.35 + rng.randf_range(0.0, 0.4)
			pts[Vector2i(ix, iz)] = p
	for ix in range(-n, n):
		for iz in range(-n, n):
			var a: Vector3 = pts[Vector2i(ix, iz)]
			var b: Vector3 = pts[Vector2i(ix + 1, iz)]
			var c: Vector3 = pts[Vector2i(ix, iz + 1)]
			var d: Vector3 = pts[Vector2i(ix + 1, iz + 1)]
			if Vector2(a.x, a.z).length() > R + 3.0:
				continue
			for tri in [[a, c, b], [b, c, d]]:
				var center: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				var dist := Vector2(center.x, center.z).length()
				var col := c1.lerp(c2, rng.randf())
				if dist > R * 0.72 and rng.randf() < 0.55:
					col = grass.lerp(c1, rng.randf() * 0.4)
				elif dist < 7.5 and dist > 6.6:
					col = Color.html(str(cores.get("detalhe", "#a3322f"))).darkened(0.35)
				col = col.darkened(rng.randf() * 0.08)
				# Godot: face da frente em sentido horário vista de cima → (v1-v0)×(v2-v0) aponta para baixo.
				var cr: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
				if cr.y > 0.0:
					tri = [tri[0], tri[2], tri[1]]
					cr = -cr
				var nrm: Vector3 = -cr.normalized()
				for v in tri:
					st.set_color(col)
					st.set_normal(nrm)
					st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.92
	mi.material_override = m
	return mi
