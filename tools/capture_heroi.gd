extends SceneTree
## Vitrine do corpo novo (pedido de personagens): frente, lado e costas, com a luz de três pontos.
##   xvfb-run godot --path . --rendering-method gl_compatibility --resolution 1366x768 --script res://tools/capture_heroi.gd -- <saida.png> [anim] [def_id] [tempo]
var _t := 0.0
var _made := false
var _out := "tools/_saida/heroi.png"
var _wait := 1.2


func _process(delta: float) -> bool:
	if not _made:
		_made = true
		var a := OS.get_cmdline_user_args()
		if a.size() > 0:
			_out = a[0]
		var anim := a[1] if a.size() > 1 else "Idle"
		var ids: Array = (a[2].split(",") if a.size() > 2 else PackedStringArray(["base:entidade.jhon_black", "base:entidade.vilg_bronze", "base:entidade.habitante"]))
		if a.size() > 3:
			_wait = float(a[3])
		var reg: ContentRegistry = root.get_node("Forja").registry
		var world := Node3D.new()
		root.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("#15141a")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("#6a6e80")
		env.environment.ambient_light_energy = 0.35
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		world.add_child(env)
		var key := DirectionalLight3D.new()
		key.rotation = Vector3(-0.6, -0.9, 0)
		key.light_energy = 1.5
		key.shadow_enabled = true
		world.add_child(key)
		var fill := DirectionalLight3D.new()
		fill.rotation = Vector3(-0.2, 1.1, 0)
		fill.light_energy = 0.25
		fill.light_color = Color("#8aa0c8")
		world.add_child(fill)
		var rim := DirectionalLight3D.new()
		rim.rotation = Vector3(-0.5, PI - 0.3, 0)
		rim.light_energy = 1.1
		rim.light_color = Color("#ffd8b0")
		world.add_child(rim)
		var floor := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 20)
		floor.mesh = pm
		floor.material_override = Style.mat(Color("#2a2830"), 0.95)
		world.add_child(floor)
		var x := -float(ids.size() - 1) * 2.1
		for id in ids:
			var def := reg.get_def(str(id))
			for view in 3:
				var hb := HeroBody.new()
				world.add_child(hb)
				print(id, " montou: ", hb.build(def.get("corpo", {}), def), " triângulos ", hb.triangle_count(), " anims ", hb.player.get_animation_list().size() if hb.player != null else 0)
				hb.position = Vector3(x + view * 1.25, 0, 0)
				hb.rotation.y = [PI, PI + PI / 2.0, 0.0][view]
				hb.play(anim)
			x += 4.2
		var cam := Camera3D.new()
		cam.position = Vector3(1.25, 1.2, 2.6 + ids.size() * 2.2)
		world.add_child(cam)
		cam.look_at(Vector3(1.25, 0.95, 0))
		cam.fov = 40
		cam.current = true
	_t += delta
	if _t > _wait:
		root.get_viewport().get_texture().get_image().save_png(_out)
		quit()
	return false
