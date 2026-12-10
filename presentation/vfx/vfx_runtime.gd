class_name VfxRuntime
extends Node3D
## Apresentação de massas e efeitos. Só lê a simulação; nada aqui altera dano.
## Orçamentos: luzes dinâmicas limitadas, efeitos em pool, crateras com teto.
## Não depende de bloom para legibilidade: núcleo claro + casca colorida + partículas.

const MAX_LIGHTS := 6
const MAX_CRATERS := 24
const MAX_NUMBERS := 24

var world: SimWorld
var camera: Camera3D
var reduce_flashes := false
var show_numbers := true                 # números de dano (o Cinema desliga: é filme, não HUD)
var shake_cb: Callable = Callable()
var _mass_nodes: Dictionary = {}     # uid -> {root, core, shell, sparks, light, mass}
var _beam_nodes: Dictionary = {}     # uid do feixe -> {root, segs: [{core, shell}], tip, color}
var _clash_nodes: Dictionary = {}    # id do confronto -> {root, core, shell, light, sparks}
var _lights: Array[OmniLight3D] = []
var _fx: Array[Dictionary] = []      # efeitos temporários {node, t, dur, kind, ...}
var _craters: Array[Node3D] = []
var _numbers: Array[Label3D] = []
var _spark_mesh: QuadMesh
var _ring_mesh: Mesh


func setup(w: SimWorld, cam: Camera3D) -> void:
	world = w
	camera = cam
	w.mass_added.connect(_on_mass_added)
	w.mass_removed.connect(_on_mass_removed)
	w.bus.fx.connect(_on_fx)
	for i in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.visible = false
		l.omni_range = 4.0
		l.light_energy = 1.6
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2.ONE
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 16
	tm.ring_segments = 4
	_ring_mesh = tm


# ------------------------------------------------------------------ massas

func _on_mass_added(m: EnergyMass) -> void:
	var root := Node3D.new()
	add_child(root)
	var c := m.color
	var core := MeshInstance3D.new()
	core.material_override = Style.glow_mat(c.lerp(Color.WHITE, 0.35), 3.6)
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.material_override = Style.glow_mat(c, 2.4, 0.35)
	root.add_child(shell)
	var sparks := _particles(c, 26, 0.5, false)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.3
	sparks.initial_velocity_min = 0.3
	sparks.initial_velocity_max = 1.6
	sparks.spread = 180.0
	sparks.gravity = Vector3.ZERO
	sparks.emitting = true
	root.add_child(sparks)
	_mass_nodes[m.uid] = {"root": root, "core": core, "shell": shell, "sparks": sparks, "mass": m, "shape": ""}
	_apply_shape(_mass_nodes[m.uid])


func _apply_shape(rec: Dictionary) -> void:
	var m: EnergyMass = rec.mass
	var visual := str(m.shape_attr("visual", m.shape))
	if rec.shape == visual:
		return
	rec.shape = visual
	match visual:
		"lanca":
			rec.core.mesh = Style.low_cyl(0.0, 0.35, 2.6, 5)
			rec.shell.mesh = Style.low_cyl(0.0, 0.6, 3.2, 5)
			rec.core.rotation = Vector3(-PI / 2, 0, 0)
			rec.shell.rotation = Vector3(-PI / 2, 0, 0)
		"lamina":
			rec.core.mesh = Style.low_cyl(1.0, 1.0, 0.08, 9)
			rec.shell.mesh = Style.low_cyl(1.3, 1.3, 0.05, 9)
			rec.core.rotation = Vector3.ZERO
			rec.shell.rotation = Vector3.ZERO
		"muralha":
			rec.core.mesh = Style.low_box(Vector3(2.0, 2.0, 0.25))
			rec.shell.mesh = Style.low_box(Vector3(2.15, 2.15, 0.5))
			rec.core.rotation = Vector3.ZERO
			rec.shell.rotation = Vector3.ZERO
			rec.core.material_override = Style.glow_mat(m.color, 1.6, 0.55)
			rec.shell.material_override = Style.glow_mat(m.color.lightened(0.2), 1.2, 0.25)
		_:
			rec.core.mesh = Style.low_sphere(0.75, 7, 4)
			rec.shell.mesh = Style.low_sphere(1.0, 8, 5)
			rec.core.rotation = Vector3.ZERO
			rec.shell.rotation = Vector3.ZERO


func _on_mass_removed(m: EnergyMass, _reason: String) -> void:
	var rec: Dictionary = _mass_nodes.get(m.uid, {})
	if rec.is_empty():
		return
	_mass_nodes.erase(m.uid)
	var sp: CPUParticles3D = rec.sparks
	sp.emitting = false
	rec.core.visible = false
	rec.shell.visible = false
	_fx.append({"node": rec.root, "t": 0.0, "dur": 0.6, "kind": "remover"})


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# Atualiza massas e distribui as poucas luzes para as mais próximas da câmera.
	var ranked := []
	for uid in _mass_nodes:
		var rec: Dictionary = _mass_nodes[uid]
		var m: EnergyMass = rec.mass
		_apply_shape(rec)
		var root: Node3D = rec.root
		root.global_position = m.position
		var r := m.radius()
		var pulse := 1.0 + sin(t * 9.0 + uid) * 0.06
		match str(rec.shape):
			"muralha":
				var half := world.wall_half(m)
				var k_hand := 0.35 if m.state == "na_mao" else 1.0
				root.scale = Vector3(half.x, half.y, 1.0) * k_hand
				var ori := Vector3(m.orient.x, 0, m.orient.z)
				if ori.length_squared() > 0.01:
					root.look_at(m.position + ori, Vector3.UP)
			"lanca":
				root.scale = Vector3.ONE * r * pulse
				var dir := m.velocity.normalized() if m.velocity.length_squared() > 0.01 else m.orient
				if dir.length_squared() > 0.01 and absf(dir.dot(Vector3.UP)) < 0.99:
					root.look_at(m.position + dir, Vector3.UP)
			"lamina":
				root.scale = Vector3(r, r, r) * pulse
				root.rotation.y += delta * 18.0
				var d2 := m.velocity.normalized() if m.velocity.length_squared() > 0.01 else m.orient
				root.rotation.x = 0.0 if absf(d2.y) < 0.5 else PI / 2
			_:
				root.scale = Vector3.ONE * r * pulse
				rec.shell.rotation.y += delta * 3.0
		var sp: CPUParticles3D = rec.sparks
		sp.emission_sphere_radius = r
		sp.local_coords = m.state != "projetil"
		if camera:
			ranked.append([camera.global_position.distance_squared_to(m.position), m])
	ranked.sort_custom(func(a, b): return a[0] < b[0])
	for i in _lights.size():
		var l := _lights[i]
		if i < ranked.size():
			var m: EnergyMass = ranked[i][1]
			l.visible = true
			l.global_position = m.position
			l.light_color = m.color
			l.omni_range = clampf(2.0 + m.radius() * 6.0, 2.0, 12.0)
			l.light_energy = 1.2 if not reduce_flashes else 0.6
		else:
			l.visible = false
	_sync_beams(t)
	# Efeitos temporários.
	var keep: Array[Dictionary] = []
	for f in _fx:
		f.t += delta
		var k: float = f.t / f.dur
		var node: Node3D = f.node
		match str(f.kind):
			"anel":
				node.scale = Vector3.ONE * lerpf(f.r0, f.r1, ease(k, 0.35))
				var fm: StandardMaterial3D = f.mat
				fm.albedo_color.a = (1.0 - k) * float(f.a)
			"onda":
				node.scale = Vector3.ONE * lerpf(f.r0, f.r1, ease(k, 0.3))
				var fm2: StandardMaterial3D = f.mat
				fm2.albedo_color.a = (1.0 - k) * 0.55
			"flash":
				var fl: OmniLight3D = node
				fl.light_energy = (1.0 - k) * float(f.e)
			"numero":
				node.position.y += delta * 1.2
				var lb: Label3D = node
				lb.modulate.a = 1.0 - k * k
			"coluna":
				node.scale = Vector3(1.0 - k * 0.6, 1.0, 1.0 - k * 0.6)
				var fm3: StandardMaterial3D = f.mat
				fm3.albedo_color.a = (1.0 - k) * 0.6
		if f.t >= f.dur:
			if f.kind == "numero":
				_numbers.erase(node)
			node.queue_free()
		else:
			keep.append(f)
	_fx = keep


# ------------------------------------------------------------------ eventos de efeito

func _on_fx(kind: String, pos: Vector3, scale_v: float, color: Color, extra: Dictionary) -> void:
	match kind:
		"impacto":
			_burst(pos, color, 22, 5.0, 0.35)
			_ring(pos, color, 0.2, maxf(1.2, scale_v * 1.6), 0.3, 0.9)
			_flash(pos, color, 2.5, 0.18)
			if extra.get("chao", false):
				_crater(pos, scale_v * 0.6, color)
			_shake(0.15 * clampf(scale_v, 0.3, 2.0))
		"explosao":
			var R := scale_v
			_burst(pos, color, 60, 9.0 + R, 0.7)
			_burst(pos, color.lerp(Color.WHITE, 0.6), 24, 5.0, 0.4)
			_shockwave(pos, color, R)
			_ring(pos + Vector3.UP * 0.1, color, 0.5, R * 1.2, 0.5, 1.0, true)
			_flash(pos, color, 5.0, 0.3)
			_debris(pos, R)
			if extra.get("chao", false):
				_crater(Vector3(pos.x, world.ground_at(pos.x, pos.z) if world else 0.0, pos.z), R * 0.5, color)
			_shake(clampf(0.25 + R * 0.08, 0.25, 1.0))
		"golpe":
			_burst(pos, color, 16, 4.0 + scale_v, 0.25)
			_ring(pos, color.lerp(Color.WHITE, 0.4), 0.15, 0.6 + scale_v * 0.4, 0.18, 1.0)
			_shake(0.08 * scale_v)
		"golpe_vazio":
			_burst(pos, Color(1, 1, 1, 0.6), 6, 2.0, 0.15)
		"lancar":
			_burst(pos, color, 10, 3.0, 0.2)
		"carga_inicio":
			_ring(pos, color, 0.8, 0.1, 0.25, 0.8)
		"revestir":
			_ring(pos, color, 0.3, 1.4 * scale_v, 0.35, 0.9)
			_burst(pos, color, 18, 3.0, 0.4)
		"moldar":
			_ring(pos, color, 0.2, 0.9 + scale_v, 0.2, 1.0)
		"ancorar":
			_ring(pos, color, 1.4, 0.2, 0.3, 0.8)
		"dissipar":
			_burst(pos, color.darkened(0.2), 14, 1.5, 0.6)
		"choque":
			_burst(pos, color, 30, 6.0, 0.4)
			_ring(pos, Color.WHITE, 0.2, scale_v, 0.25, 1.0)
			_flash(pos, color, 3.0, 0.2)
			_shake(0.2)
		"dash":
			_burst(pos, Color(1, 1, 1, 0.5), 12, 2.5, 0.25)
		"salto", "salto_ar":
			_burst(pos + Vector3.UP * 0.05, Color(0.85, 0.8, 0.72, 0.7), 8, 2.0, 0.3)
		"retorno":
			_column(pos, color)
		"falha":
			_burst(pos, Color(0.5, 0.5, 0.5, 0.7), 6, 1.0, 0.3)
		"numero_dano":
			_number(pos, scale_v, extra)
		"feixe_inicio":
			_burst(pos, color, 12, 3.0, 0.25)
			_ring(pos, color, 0.1, 0.8 + scale_v, 0.2, 0.9)
		"confronto_inicio":
			_burst(pos, color.lerp(Color.WHITE, 0.4), 40, 7.0, 0.45)
			_ring(pos, Color.WHITE, 0.2, 2.2, 0.35, 1.0)
			_flash(pos, color, 4.0, 0.3)
			_shake(0.25)
		"confronto_fim":
			_ring(pos, color, 0.4, 2.0 + scale_v, 0.4, 0.8)
		"recolher":
			_ring(pos, color, 1.0, 0.1, 0.25, 0.9)


func _particles(c: Color, amount: int, life: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	var m := Style.particle_mat(c, 2.2)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = m
	p.mesh = q
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.22
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = grad
	return p


func _burst(pos: Vector3, c: Color, n: int, speed: float, life: float) -> void:
	var p := _particles(c, n, life, true)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_fx.append({"node": p, "t": 0.0, "dur": life + 0.2, "kind": "particulas"})


func _ring(pos: Vector3, c: Color, r0: float, r1: float, dur: float, a: float, flat_on_ground: bool = false) -> void:
	var mat := Style.glow_mat(c, 3.0, a)
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos
	if not flat_on_ground and camera:
		mi.look_at(camera.global_position, Vector3.UP)
		mi.rotate_object_local(Vector3.RIGHT, PI / 2)
	_fx.append({"node": mi, "t": 0.0, "dur": dur, "kind": "anel", "r0": r0, "r1": r1, "mat": mat, "a": a})


func _shockwave(pos: Vector3, c: Color, R: float) -> void:
	var mat := Style.glow_mat(c, 2.0, 0.55)
	var mi := MeshInstance3D.new()
	mi.mesh = Style.low_sphere(1.0, 10, 6)
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos
	_fx.append({"node": mi, "t": 0.0, "dur": 0.45, "kind": "onda", "r0": 0.3, "r1": R, "mat": mat})


func _flash(pos: Vector3, c: Color, energy: float, dur: float) -> void:
	if reduce_flashes:
		energy *= 0.35
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = 7.0
	add_child(l)
	l.global_position = pos
	_fx.append({"node": l, "t": 0.0, "dur": dur, "kind": "flash", "e": energy})


func _debris(pos: Vector3, R: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = int(clampf(10 + R * 4.0, 10, 40))
	p.lifetime = 1.2
	p.one_shot = true
	p.explosiveness = 1.0
	p.mesh = Style.low_box(Vector3(0.16, 0.12, 0.14))
	var m := Style.mat(Color("#4a4440"), 0.9)
	p.material_override = m
	p.spread = 70.0
	p.direction = Vector3.UP
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0 + R
	p.gravity = Vector3(0, -18, 0)
	p.angular_velocity_min = -400
	p.angular_velocity_max = 400
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_fx.append({"node": p, "t": 0.0, "dur": 1.4, "kind": "particulas"})


func _crater(pos: Vector3, r: float, c: Color) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(pos.x, 0.02, pos.z)
	var dark := Style.mat(Color(0.08, 0.07, 0.07), 1.0)
	root.add_child(Style.mesh_node(Style.low_cyl(1.0, 1.0, 0.02, 9), dark, Vector3.ZERO, Vector3(0, randf() * TAU, 0), Vector3(clampf(r, 0.4, 5.0), 1, clampf(r, 0.4, 5.0) * 0.9)))
	var glow := Style.mat(c, 0.6, 0.0, 1.6)
	for i in 5:
		var a := randf() * TAU
		root.add_child(Style.mesh_node(Style.low_box(Vector3(0.05, 0.02, clampf(r, 0.4, 5.0) * randf_range(0.6, 1.4))), glow, Vector3(cos(a), 0.015, sin(a)) * clampf(r, 0.4, 5.0) * 0.6, Vector3(0, -a + PI / 2, 0)))
	_craters.append(root)
	while _craters.size() > MAX_CRATERS:
		_craters.pop_front().queue_free()


func _column(pos: Vector3, c: Color) -> void:
	var mat := Style.glow_mat(c, 3.0, 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = Style.low_cyl(0.8, 0.8, 8.0, 8)
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos + Vector3.UP * 3.0
	_fx.append({"node": mi, "t": 0.0, "dur": 1.0, "kind": "coluna", "mat": mat})


func _number(pos: Vector3, amount: float, _extra: Dictionary) -> void:
	if not show_numbers:
		return
	if amount < 0.5:
		return
	var l := Label3D.new()
	l.text = PropertySet.fmt(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0022
	l.font_size = 26 + int(clampf(amount / 20.0, 0, 18))
	l.outline_size = 8
	l.modulate = Color(1, 0.95, 0.85) if amount < 80 else Color(1, 0.6, 0.35)
	l.outline_modulate = Color(0, 0, 0, 0.8)
	add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	_numbers.append(l)
	while _numbers.size() > MAX_NUMBERS:
		var old: Label3D = _numbers.pop_front()
		old.visible = false
	_fx.append({"node": l, "t": 0.0, "dur": 0.9, "kind": "numero"})


func _shake(amount: float) -> void:
	if shake_cb.is_valid():
		shake_cb.call(amount)


func clear_all() -> void:
	for uid in _mass_nodes.keys():
		_mass_nodes[uid].root.queue_free()
	_mass_nodes.clear()
	for uid in _beam_nodes.keys():
		_beam_nodes[uid].root.queue_free()
	_beam_nodes.clear()
	for k in _clash_nodes.keys():
		_clash_nodes[k].root.queue_free()
	_clash_nodes.clear()
	for f in _fx:
		f.node.queue_free()
	_fx.clear()


# ------------------------------------------------------------------ feixes (§230)

## Feixes lidos do mundo a cada quadro: um cilindro brilhante por segmento da polilinha, faíscas
## na ponta e um núcleo pulsante no ponto de confronto (tamanho pela carga, tremor pela
## instabilidade). A lógica não sabe que isto existe.
func _sync_beams(t: float) -> void:
	if world == null:
		return
	var seen := {}
	for b in world.beams.list:
		if not b.alive or b.path.size() < 2:
			continue
		seen[b.uid] = true
		var rec: Dictionary = _beam_nodes.get(b.uid, {})
		if rec.is_empty():
			rec = _new_beam(b)
			_beam_nodes[b.uid] = rec
		var segs: Array = rec.segs
		var need := b.path.size() - 1
		while segs.size() < need:
			segs.append(_beam_segment(rec.root, b.color))
		for i in segs.size():
			var sg: Dictionary = segs[i]
			var on := i < need
			sg.core.visible = on
			sg.shell.visible = on
			if on:
				var wob := 1.0 + sin(t * 31.0 + i * 1.7 + b.uid) * 0.12
				_place_segment(sg, b.path[i], b.path[i + 1], b.width * wob)
		var tip: CPUParticles3D = rec.tip
		tip.global_position = b.path[-1]
		tip.emitting = b.hit_kind != "nada"
	for uid in _beam_nodes.keys():
		if not seen.has(uid):
			var rec2: Dictionary = _beam_nodes[uid]
			_beam_nodes.erase(uid)
			(rec2.tip as CPUParticles3D).emitting = false
			_fx.append({"node": rec2.root, "t": 0.0, "dur": 0.4, "kind": "remover"})
			for sg in rec2.segs:
				sg.core.visible = false
				sg.shell.visible = false
	var cseen := {}
	for c in world.beams.clashes:
		if c.mode != "empurrar":
			continue
		var key := c.get_instance_id()
		cseen[key] = true
		var cr: Dictionary = _clash_nodes.get(key, {})
		if cr.is_empty():
			cr = _new_clash(c.a.color.lerp(c.b.color, 0.5))
			_clash_nodes[key] = cr
		var root: Node3D = cr.root
		var size := clampf(0.35 + sqrt(maxf(c.carga, 0.0)) * 0.03, 0.35, 2.2)
		var shake := clampf(c.instab, 0.0, 3.0) * 0.08
		root.global_position = c.point + Vector3(sin(t * 47.0), cos(t * 53.0), sin(t * 41.0)) * shake
		root.scale = Vector3.ONE * size * (1.0 + sin(t * 22.0) * (0.08 + shake))
		var l: OmniLight3D = cr.light
		l.light_energy = (0.9 + size * 0.6) * (0.5 if reduce_flashes else 1.0)
		l.omni_range = 2.5 + size * 2.5
	for key in _clash_nodes.keys():
		if not cseen.has(key):
			var cr2: Dictionary = _clash_nodes[key]
			_clash_nodes.erase(key)
			(cr2.sparks as CPUParticles3D).emitting = false
			(cr2.light as OmniLight3D).visible = false
			cr2.core.visible = false
			cr2.shell.visible = false
			_fx.append({"node": cr2.root, "t": 0.0, "dur": 0.5, "kind": "remover"})


func _new_beam(b: PowerBeam) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var tip := _particles(b.color, 16, 0.25, false)
	tip.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	tip.emission_sphere_radius = 0.2
	tip.initial_velocity_min = 1.0
	tip.initial_velocity_max = 3.0
	tip.spread = 180.0
	tip.gravity = Vector3.ZERO
	tip.local_coords = false
	root.add_child(tip)
	return {"root": root, "segs": [], "tip": tip}


func _beam_segment(root: Node3D, c: Color) -> Dictionary:
	var core := MeshInstance3D.new()
	core.mesh = Style.low_cyl(0.5, 0.5, 1.0, 7)
	core.material_override = Style.glow_mat(c.lerp(Color.WHITE, 0.2), 2.4)
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.mesh = Style.low_cyl(0.5, 0.5, 1.0, 9)
	shell.material_override = Style.glow_mat(c, 1.4, 0.3)
	root.add_child(shell)
	for mi in [core, shell]:
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"core": core, "shell": shell}


func _place_segment(sg: Dictionary, a: Vector3, b: Vector3, width: float) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.01:
		sg.core.visible = false
		sg.shell.visible = false
		return
	var y := d / L
	var x := y.cross(Vector3.UP) if absf(y.dot(Vector3.UP)) < 0.98 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var mid := (a + b) * 0.5
	var core: MeshInstance3D = sg.core
	var shell: MeshInstance3D = sg.shell
	core.global_transform = Transform3D(Basis(x * width * 0.45, y * L, z * width * 0.45), mid)
	shell.global_transform = Transform3D(Basis(x * width * 1.1, y * L, z * width * 1.1), mid)


func _new_clash(c: Color) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var core := MeshInstance3D.new()
	core.mesh = Style.low_sphere(0.55, 8, 5)
	core.material_override = Style.glow_mat(c.lerp(Color.WHITE, 0.3), 2.6)
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.mesh = Style.low_sphere(1.0, 9, 6)
	shell.material_override = Style.glow_mat(c, 1.5, 0.28)
	root.add_child(shell)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sparks := _particles(c, 28, 0.3, false)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.35
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 3.5
	sparks.scale_amount_max = 0.14
	sparks.spread = 180.0
	sparks.gravity = Vector3.ZERO
	sparks.local_coords = false
	sparks.emitting = true
	root.add_child(sparks)
	var l := OmniLight3D.new()
	l.light_color = c
	l.shadow_enabled = false
	root.add_child(l)
	return {"root": root, "core": core, "shell": shell, "light": l, "sparks": sparks}

