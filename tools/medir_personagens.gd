extends SceneTree
## Mede o custo dos personagens na tela (pedido "Personagens low poly heroicos": 10, 50 e 100).
## Rodar NA MÁQUINA DE REFERÊNCIA, com a janela aberta (não vale em modo sem tela nem em vídeo por software):
##   godot --path . --script res://tools/medir_personagens.gd -- <quantos> [segundos] [perto|espalhado]
## Para comparar com o corpo antigo (de blocos): FORJA_CORPO_ANTIGO=1 na frente do comando.
## "perto": todos a menos de 40 m (todos com o corpo novo). "espalhado": até 150 m (os de longe usam o corpo leve).
var _t := 0.0
var _made := false
var _n := 10
var _secs := 8.0
var _modo := "perto"
var _frames := 0
var _acc := 0.0
var _worst := 0.0
var _ents: Array = []
var _tris := 0


func _process(delta: float) -> bool:
	if not _made:
		_made = true
		var a := OS.get_cmdline_user_args()
		_n = int(a[0]) if a.size() > 0 else 10
		_secs = float(a[1]) if a.size() > 1 else 8.0
		_modo = a[2] if a.size() > 2 else "perto"
		var reg: ContentRegistry = root.get_node("Forja").registry
		var w := SimWorld.new(reg)
		var world := Node3D.new()
		root.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("#5d7186")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("#8e9ab0")
		env.environment.ambient_light_energy = 0.45
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.75, -0.9, 0)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 120.0
		world.add_child(sun)
		var floor := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(400, 400)
		floor.mesh = pm
		floor.material_override = Style.mat(Color("#3f4636"), 0.95)
		world.add_child(floor)
		var ids := ["base:entidade.jhon_black", "base:entidade.vilg_bronze", "base:entidade.habitante"]
		var cols := int(ceil(sqrt(float(_n))))
		var step := 2.2 if _modo == "perto" else 150.0 / float(maxi(1, cols))
		for i in _n:
			var e := w.spawn(ids[i % ids.size()], Vector3((i % cols - cols * 0.5) * step, 0, -float(i / cols) * step - 4.0), 0)
			e.controller = "nenhum"
			e.velocity = Vector3(0, 0, [0.0, 1.4, 5.0][i % 3])        # parado, andando, correndo (sem sair do lugar)
			_ents.append(e)
			var vis := ActorVisual.new()
			world.add_child(vis)
			vis.build(e)
			if vis.hero != null:
				_tris += vis.hero.triangle_count()
		var cam := Camera3D.new()
		world.add_child(cam)
		cam.position = Vector3(0, 6.0, 8.0)
		cam.look_at(Vector3(0, 1.0, -cols * step * 0.4))
		cam.far = 600.0
		cam.current = true
	_t += delta
	if _t > 2.0:                       # dois segundos para assentar (carregar texturas, compilar materiais)
		_frames += 1
		_acc += delta
		_worst = maxf(_worst, delta)
	if _t > 2.0 + _secs:
		var ms := _acc / float(maxi(1, _frames)) * 1000.0
		print("PERSONAGENS n=%d modo=%s corpo=%s | %.2f ms por quadro (%.0f fps) | pior quadro %.1f ms | triângulos de personagem (todos de perto) %d | vídeo: %s | %s" % [
			_n, _modo, "antigo" if OS.get_environment("FORJA_CORPO_ANTIGO") == "1" else "novo", ms, 1000.0 / maxf(0.001, ms), _worst * 1000.0, _tris,
			RenderingServer.get_video_adapter_name(), "desenhos por quadro %d" % int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))])
		quit()
	return false
