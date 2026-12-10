extends SceneTree
## Vitrine das anatomias (Etapa 7): um corpo de cada espécie de exemplo, lado a lado.
##   xvfb-run godot --path . --rendering-method gl_compatibility --resolution 1366x768 --script res://tools/capture_corpos.gd -- <saida.png> [acao]
var _t := 0.0
var _done := false
var _out := "tools/_saida/corpos.png"
var _made := false


func _process(delta: float) -> bool:
	if not _made:
		_made = true
		var a := OS.get_cmdline_user_args()
		if a.size() > 0:
			_out = a[0]
		var reg: ContentRegistry = root.get_node("Forja").registry
		var world := Node3D.new()
		root.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("#1c1a22")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("#8a8a9a")
		env.environment.ambient_light_energy = 0.9
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.9, 0.6, 0)
		world.add_child(sun)
		var floor := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(60, 30)
		floor.mesh = pm
		floor.material_override = Style.mat(Color("#3a3642"), 0.95)
		world.add_child(floor)
		var ids := ["base:especie.humano", "base:especie.lobo_cinza", "base:especie.harpia_cume", "base:especie.serpe_brejo", "base:especie.aranha_gruta", "base:especie.limo_fundo", "base:especie.gigante_pedra"]
		var x := -9.0
		for id in ids:
			var sp: Dictionary = reg.get_def(id)
			var av := ActorVisual.new()
			av.bake_body = false
			world.add_child(av)
			var corpo := Species.body_for(sp, ProcRng.new(7)) if id != "base:especie.humano" else {"altura": 1.8, "cores": {"pele": "#c4906c", "roupa": "#3a4a5a", "roupa2": "#2a2a32"}}
			if a.size() > 1:
				av.preview_pose = "acao"
			av.build(null, corpo)
			av.position = Vector3(x, 0, 0)
			av.rotation.y = -0.6
			x += 2.6 + (1.5 if id.ends_with("serpe_brejo") else 0.0)
			var lb := Label3D.new()
			lb.text = "%s\n(%s)" % [sp.nome, Species.anatomy(str(sp.anatomia)).get("rotulo", "")]
			lb.font_size = 40
			lb.position = av.position + Vector3(0, -0.01, 2.4)
			lb.rotation.x = -PI / 2
			world.add_child(lb)
		var cam := Camera3D.new()
		cam.position = Vector3(1.5, 6.5, 19.0)
		world.add_child(cam)
		cam.look_at(Vector3(1.5, 2.6, 0))
		cam.fov = 50
		cam.current = true
	_t += delta
	if _t > 1.3 and not _done:
		_done = true
		root.get_viewport().get_texture().get_image().save_png(_out)
		quit()
	return false
