extends SceneTree
## Corpo novo no jogo de verdade (mundo de simulação + ator + itens), três vistas do mesmo personagem.
##   xvfb-run godot --path . --rendering-method gl_compatibility --resolution 1366x768 --script res://tools/capture_jogo.gd -- <saida.png> <def_id> <modo> [tempo]
## modo: parado | andar | correr | golpe | espada | armadura | voo | raiva | zoom_espada | zoom_rosto
var _t := 0.0
var _made := false
var _out := "tools/_saida/jogo.png"
var _wait := 1.6
var _w: SimWorld
var _ents: Array = []
var _modo := "parado"
var _home: Array = []


func _process(delta: float) -> bool:
	if not _made:
		_made = true
		var a := OS.get_cmdline_user_args()
		_out = a[0] if a.size() > 0 else _out
		var id := a[1] if a.size() > 1 else "base:entidade.jhon_black"
		_modo = a[2] if a.size() > 2 else "parado"
		if a.size() > 3:
			_wait = float(a[3])
		var reg: ContentRegistry = root.get_node("Forja").registry
		_w = SimWorld.new(reg)
		var world := Node3D.new()
		root.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("#5d7186")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("#8e9ab0")
		env.environment.ambient_light_energy = 0.45
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.75, -0.9, 0)
		sun.light_energy = 1.5
		sun.shadow_enabled = true
		world.add_child(sun)
		var floor := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(60, 60)
		floor.mesh = pm
		floor.material_override = Style.mat(Color("#3f4636"), 0.95)
		world.add_child(floor)
		var wfx := WorldEffectsView.new()
		world.add_child(wfx)
		wfx.setup(_w)
		var zoom := _modo.begins_with("zoom")
		var n := 1 if zoom else 3
		for view in n:
			var spawn_def: Variant = id
			if not OS.get_environment("FORJA_BASE").is_empty():
				var dd: Dictionary = reg.get_def(id).duplicate(true)
				dd.corpo.base = OS.get_environment("FORJA_BASE")
				if not OS.get_environment("FORJA_CABELO").is_empty():
					dd.corpo.cabelo_modelo = OS.get_environment("FORJA_CABELO")
				spawn_def = dd
			var e := _w.spawn(spawn_def, Vector3((view - 1) * 1.9 if not zoom else 0.0, 0, 0), 0)
			e.controller = "nenhum"
			var yaw: float = [0.0, PI * 0.5, PI][view] if not zoom else 0.5
			e.facing = Vector3(sin(yaw), 0, cos(yaw))      # vista 0 olha para a câmera (+Z)
			_ents.append(e)
			_home.append(e.position)
			var vis := ActorVisual.new()
			world.add_child(vis)
			vis.build(e)
			vis.rotation.y = atan2(-e.facing.x, -e.facing.z)
			if _modo in ["espada", "golpe_espada", "zoom_espada"]:
				var it := _w.items.create("base:item.espada_simples", e.position)
				print("pegar: '", _w.items.pick_up(e, it), "'")
			if _modo == "armadura":
				var ar := _w.items.create("base:item.armadura_vilg", e.position)
				print("pegar: '", _w.items.pick_up(e, ar), "' vestir: '", _w.items.equip(e, ar), "'")
			if _modo in ["raiva", "zoom_rosto"]:
				vis.preview_expression = "raiva" if _modo == "raiva" else ""
			if _modo == "voo":
				e.flying = true
				e.on_ground = false
		var cam := Camera3D.new()
		world.add_child(cam)
		if _modo == "zoom_rosto":
			cam.position = Vector3(0.25, 1.68, 0.95)
			cam.look_at(Vector3(0, 1.62, 0))
			cam.fov = 30
		elif _modo == "zoom_espada":
			cam.position = Vector3(1.0, 1.25, 2.0)
			cam.look_at(Vector3(0, 1.0, 0))
			cam.fov = 36
		else:
			cam.position = Vector3(0, 1.45 + (1.2 if _modo == "voo" else 0.0), 6.2)
			cam.look_at(Vector3(0, 0.95 + (1.6 if _modo == "voo" else 0.0), 0))
			cam.fov = 38
		cam.current = true
	_t += delta
	for i in _ents.size():
		var e: EntityState = _ents[i]
		match _modo:
			"andar":
				e.velocity = e.facing * 1.4
			"correr":
				e.velocity = e.facing * 5.0
			"voo":
				e.flying = true
				e.on_ground = false
				e.position = (_home[i] as Vector3) + Vector3(0, 1.6, 0)
				e.velocity = e.facing * (16.0 if i != 1 else 0.5)
			"golpe", "golpe_espada":
				if e.strike_timer <= 0.0 and _t > _wait - 0.22:
					e.strike_combo = 0
					e.strike_timer = CombatResolver.STRIKE_TIME
				elif e.strike_timer > 0.0:
					e.strike_timer = maxf(0.001, e.strike_timer - delta)
		if _modo != "voo":
			e.position = _home[i]
	if _t > _wait:
		root.get_viewport().get_texture().get_image().save_png(_out)
		quit()
	return false
