extends SceneTree
## Imagens de uma cidade gerada (sem o planeta): vista aérea, do alto de um prédio e da rua.
## Uso: xvfb-run -a godot --path . --rendering-method gl_compatibility --script res://tools/cidade_amostra.gd -- <tipo> <saida> [noite]

var _frames := 0
var _shots: Array = []
var _cam: Camera3D
var _view: CityView
var _out := "tools/_saida/cidade"
var _i := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var kind := str(a[0]) if a.size() > 0 else "metropole"
	_out = str(a[1]) if a.size() > 1 else _out
	var night := a.size() > 2 and str(a[2]) == "noite"
	var pop: int = {"aldeia": 90, "vila": 800, "cidade": 7000, "metropole": 1400000}.get(kind, 1400000)
	var ground := func(x: float, z: float) -> float: return sin(x * 0.0021) * 6.0 + cos(z * 0.0017) * 5.0
	var plan := CityPlan.new({"id": "pl_amostra_" + kind, "nome": "Amostra", "tipo": kind, "populacao": pop}, ground)
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#3b6fb8") if not night else Color("#0a1022")
	sm.sky_horizon_color = Color("#cfd9e3") if not night else Color("#1b2236")
	sm.ground_bottom_color = Color("#3a3a33")
	sm.ground_horizon_color = Color("#8a8f8c")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68) if not night else Color(0.25, 0.3, 0.42)
	env.ambient_light_energy = 0.55 if not night else 0.3
	if OS.get_environment("CIDADE_SEM_REFLEXO") == "1":
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.00011
	env.fog_light_color = Color("#c9d3dd") if not night else Color("#111827")
	env.glow_enabled = night
	var we := WorldEnvironment.new()
	we.environment = env
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 0.95 if not night else 0.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 600.0
	root3.add_child(sun)
	# chão
	var gm := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var R := plan.raio * 1.6
	var n := 80
	for i in n:
		for j in n:
			var x0 := -R + 2.0 * R * i / n
			var x1 := -R + 2.0 * R * (i + 1) / n
			var z0 := -R + 2.0 * R * j / n
			var z1 := -R + 2.0 * R * (j + 1) / n
			for v in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(v.x, float(ground.call(v.x, v.z)) - 0.05, v.z))
	gm.mesh = st.commit()
	var gmat := Style.mat(Color("#6f7d52"), 0.95)
	gmat.metallic_specular = 0.0
	gm.material_override = gmat
	root3.add_child(gm)
	_view = CityView.new()
	root3.add_child(_view)
	_view.setup(plan)
	_view.set_night(1.0 if night else 0.0)
	_cam = Camera3D.new()
	_cam.far = 9000.0
	_cam.fov = 60.0
	root3.add_child(_cam)
	# vistas: aérea, do alto, rua (no centro)
	var g0 := float(ground.call(30.0, -6.0))
	_shots = [
		[Vector3(plan.raio * 0.9, plan.raio * 0.45 + 120.0, plan.raio * 0.9), Vector3(0, 40, 0)],
		[Vector3(-160, g0 + 140.0, 220), Vector3(60, g0 + 40.0, -80)],
		[Vector3(plan.passo * 0.5 - 2.0, g0 + 1.7, plan.passo * 2.0 + 30.0), Vector3(plan.passo * 0.5 - 2.0, g0 + 20.0, -120.0)],
		[Vector3(300.0, g0 + 260.0, 301.0), Vector3(300.0, g0, 300.0)],
	]
	print("cidade %s: raio %.0f m, %s" % [kind, plan.raio, JSON.stringify(plan.summary())])


func _process(_d: float) -> bool:
	_frames += 1
	if _i >= _shots.size():
		return true
	var s: Array = _shots[_i]
	_cam.global_position = s[0]
	_cam.look_at(s[1], Vector3.UP)
	_view.update(_cam.global_position)
	if _frames % 40 == 39:
		var img := root.get_viewport().get_texture().get_image()
		var p := "res://%s_%d.png" % [_out, _i]
		img.save_png(ProjectSettings.globalize_path(p))
		print("captura: %s • desenho: %d chamadas, %d primitivas • ladrilhos %d" % [ProjectSettings.globalize_path(p),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), _view.built_tiles])
		_i += 1
	return false
