extends SceneTree
## Verificação física dos interiores (0.8.5): um corpo de jogador (cápsula 0,35 × 1,8 m, o mesmo
## CharacterBody3D do jogo, com o ângulo de chão padrão de 45°) entra pela porta da rua de um
## prédio de vários andares, vai até a escada e sobe dois lances por move_and_slide — e de casas.
## Uso: <godot> --headless --path . --script res://tools/escada_fisica.gd

var _cases: Array = []
var _ci := -1
var _view: InteriorView
var _body: CharacterBody3D
var _ip: Dictionary
var _path: Array = []
var _pi := 0
var _t := 0.0
var _fails := 0
var _label := ""


func _initialize() -> void:
	var cp := CityPlan.new({"id": "pl_esc", "nome": "E", "tipo": "metropole", "populacao": 600000})
	var want := {"torre": 0, "medio": 0, "casa": 0}
	var r := cp.tile_range()
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			for b in cp.tile(Vector2i(x, y)).edificios:
				var ip := InteriorPlan.make(b, cp.seed_value)
				if ip.is_empty() or int(ip.andares) < 2:
					continue
				var k := "casa" if bool(ip.casa) else ("torre" if int(ip.andares) > 8 else "medio")
				if want[k] < 2:
					want[k] += 1
					_cases.append([b, ip, cp.seed_value])
	_next()


func _next() -> void:
	if _view != null:
		_view.queue_free()
		_body.queue_free()
	_ci += 1
	if _ci >= _cases.size():
		print("escada_fisica: %d casos, %d falhas" % [_cases.size(), _fails])
		quit(1 if _fails > 0 else 0)
		return
	var b: Dictionary = _cases[_ci][0]
	_ip = _cases[_ci][1]
	b = b.duplicate()
	b.x = 0.0
	b.z = 0.0
	b.chao_alto = 0.0
	_view = InteriorView.new()
	var mat := StandardMaterial3D.new()
	_view.setup(b, _ip, mat, null, Transform3D.IDENTITY, -0.6)
	root.add_child(_view)
	_view.show_floor(0)
	# chão da rua
	var street := StaticBody3D.new()
	var cs0 := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(400, 1, 400)
	cs0.shape = bx
	cs0.position = Vector3(0, -1.1, 0)
	street.add_child(cs0)
	_view.add_child(street)
	_body = CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	_body.add_child(cs)
	_body.floor_snap_length = 0.3
	root.add_child(_body)
	var d := float(_ip.d)
	var fh := float(_ip.andar_m)
	var core := Rect2(float(_ip.nucleo[0]), float(_ip.nucleo[1]), float(_ip.nucleo[2]), float(_ip.nucleo[3]))
	var P := InteriorPlan.PATAMAR
	var y0 := _view.base_y
	_body.position = Vector3(0.0, y0 - 0.5, -d * 0.5 - 4.0)
	var xa := core.position.x + 0.7
	var xb := core.end.x - 0.7
	var door_z := -d * 0.5 + 0.8
	_path = [Vector3(0.0, 0, -d * 0.5 - 2.0), Vector3(0.0, 0, door_z)]
	if bool(_ip.casa):
		_path.append(Vector3(xa, 0, door_z))               # hall da casa
	else:
		_path.append(Vector3(0.0, 0, core.position.y - 0.6))   # espinha + corredor até o núcleo
	_path += [Vector3(xa, 0, core.position.y + 0.6), Vector3(xa, 0, core.end.y - 0.6), Vector3(xb, 0, core.end.y - 0.6),
		Vector3(xb, 0, core.position.y + 0.6)]
	_pi = 0
	_t = 0.0
	_label = "%s %s (%d andares, pé-direito %.1f m)" % [b.tipo, "casa" if bool(_ip.casa) else "prédio", int(_ip.andares), fh]


func _physics_process(delta: float) -> bool:
	if _body == null or _ci >= _cases.size():
		return false
	_t += delta
	var target: Vector3 = _path[mini(_pi, _path.size() - 1)]
	var flat := Vector3(target.x - _body.global_position.x, 0, target.z - _body.global_position.z)
	if flat.length() < 0.35 and _pi < _path.size() - 1:
		_pi += 1
		target = _path[_pi]
		flat = Vector3(target.x - _body.global_position.x, 0, target.z - _body.global_position.z)
	var v := flat.normalized() * 3.5 if flat.length() > 0.1 else Vector3.ZERO
	_body.velocity = Vector3(v.x, _body.velocity.y - 22.0 * delta, v.z)
	if _body.is_on_floor():
		_body.velocity.y = minf(_body.velocity.y, 0.0)
	_body.move_and_slide()
	if OS.get_environment("ESC_DEBUG") != "" and int(_t * 10.0) % 5 == 0 and int((_t - delta) * 10.0) % 5 != 0:
		print("  t=%.1f pos=%s alvo=%d %s chao=%s" % [_t, _body.global_position, _pi, target, _body.is_on_floor()])
	var fh := float(_ip.andar_m)
	var want_y := _view.base_y + fh
	var done := _pi == _path.size() - 1 and flat.length() < 0.5
	if done or _t > 45.0:
		var ok := absf(_body.global_position.y - want_y) < 0.4
		print("%s  %s: chegou a y=%.2f (andar de cima em %.2f), passo %d/%d" % ["ok   " if ok else "FALHA", _label, _body.global_position.y, want_y, _pi + 1, _path.size()])
		if not ok:
			_fails += 1
		_next()
	return false
