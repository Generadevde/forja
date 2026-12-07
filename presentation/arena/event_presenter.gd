class_name EventPresenter
extends Node
## Apresentação dos acontecimentos: escuta bus.narrative e traduz em letreiros, falas,
## tremores, clima (tom do ambiente), fenômenos no céu, câmera cinematográfica e música.
## Nada aqui decide a história — o EventDirector decide, isto só mostra (cap. 29/30).
## Áudio ainda não existe na Forja: o tema musical aparece como indicação discreta.

var w: SimWorld
var hud: ForjaHUD
var rig: CameraRig
var env: Environment
var fx_parent: Node3D
var _layer: CanvasLayer
var _title: Label
var _sub: Label
var _cine := {}
var _auras: Array = []          # {node, uid, ate}
var _base := {}


func setup(world: SimWorld, p_hud: ForjaHUD, p_rig: CameraRig, environment: Environment, parent3d: Node3D) -> void:
	w = world
	hud = p_hud
	rig = p_rig
	env = environment
	fx_parent = parent3d
	w.bus.narrative.connect(_on_narrative)
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_title = _mk_label(40)
	_title.anchor_top = 0.2
	_sub = _mk_label(20)
	_sub.anchor_top = 0.76
	if env != null:
		_base = {"brilho": 1.0, "saturacao": 1.0, "neblina": env.fog_light_color, "densidade": env.fog_density}


func _mk_label(size_px: int) -> Label:
	var l := Label.new()
	l.anchor_left = 0.1
	l.anchor_right = 0.9
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color(1, 0.96, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.modulate.a = 0.0
	_layer.add_child(l)
	return l


func _show(l: Label, text: String, dur: float) -> void:
	l.text = text
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.4)
	tw.tween_interval(maxf(0.5, dur))
	tw.tween_property(l, "modulate:a", 0.0, 0.8)


func _on_narrative(kind: String, d: Dictionary) -> void:
	match kind:
		"evento_inicio":
			_show(_title, str(d.get("nome", "")), 3.0)
		"anuncio":
			_show(_title if str(d.get("estilo", "")) == "titulo" else _sub, str(d.get("texto", "")), float(d.get("duracao", 3.5)))
		"fala":
			_show(_sub, "%s: “%s”" % [d.get("quem", "?"), d.get("texto", "")], 3.5)
		"etapa":
			hud.toast("● %s" % d.get("nome", d.get("id", "")), Color(1, 0.85, 0.5), 2.5)
		"objetivo":
			hud.toast("✓ %s" % d.get("texto", ""), Style.ACCENT_2, 3.5)
		"reacao":
			pass
		"tremor":
			rig.add_shake(float(d.get("intensidade", 0.5)) * 0.8)
		"musica":
			hud.toast("♪ %s" % str(d.get("tema", "")).replace("_", " "), Color(0.8, 0.8, 1.0), 2.0)
		"clima":
			_weather(str(d.get("clima", "limpo")), float(d.get("transicao", 3.0)))
		"camera":
			_cine = {"ponto": d.get("centro", Vector3.ZERO), "ate": Time.get_ticks_msec() / 1000.0 + float(d.get("duracao", 3.0))}
		"fenomeno":
			_phenomenon(str(d.get("fenomeno", "")), d)
		"lei":
			_show(_sub, str(d.get("texto", "A realidade mudou.")), 3.0)
		"evento_fim":
			_show(_title, str(d.get("texto", "")), 5.0)


func _weather(kind: String, dur: float) -> void:
	if env == null:
		return
	env.adjustment_enabled = true
	var target: Array = {"limpo": [1.0, 1.0, _base.get("neblina", Color(0.8, 0.85, 0.9)), float(_base.get("densidade", 0.003))],
		"ceu_escuro": [0.62, 0.7, Color(0.32, 0.22, 0.45), 0.009],
		"tempestade": [0.7, 0.6, Color(0.35, 0.38, 0.45), 0.012],
		"cinzas": [0.75, 0.25, Color(0.45, 0.42, 0.4), 0.014]}.get(kind, [1.0, 1.0, _base.get("neblina", Color.WHITE), 0.003])
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(env, "adjustment_brightness", float(target[0]), dur)
	tw.tween_property(env, "adjustment_saturation", float(target[1]), dur)
	tw.tween_property(env, "fog_light_color", target[2], dur)
	tw.tween_property(env, "fog_density", float(target[3]), dur)


func _glow(c: Color, a: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 3.0
	return m


func _phenomenon(kind: String, d: Dictionary) -> void:
	var c := Color.html(str(d.get("cor", "#b04dff")))
	var pos: Vector3 = d.get("centro", Vector3.ZERO)
	var r := float(d.get("raio", 6.0))
	match kind:
		"rasgo_ceu", "portal":
			var ring := MeshInstance3D.new()
			var t := TorusMesh.new()
			t.inner_radius = r * 0.82
			t.outer_radius = r
			ring.mesh = t
			ring.material_override = _glow(c, 0.95)
			fx_parent.add_child(ring)
			ring.global_position = pos
			if kind == "portal":
				ring.rotation.x = PI * 0.5
			var core := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r * 0.8
			cm.bottom_radius = r * 0.8
			cm.height = 0.05
			core.mesh = cm
			core.material_override = _glow(c.darkened(0.6), 0.75)
			ring.add_child(core)
			ring.scale = Vector3.ONE * 0.05
			var tw := create_tween()
			tw.tween_property(ring, "scale", Vector3.ONE, 1.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_interval(14.0)
			tw.tween_property(ring, "scale", Vector3.ONE * 0.01, 2.0)
			tw.tween_callback(ring.queue_free)
			rig.add_shake(0.6)
		"aura":
			var uid := 0
			for e in w.entities:
				if e.center().distance_to(pos) < 0.1:
					uid = e.uid
			var aura := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = r * 0.9
			tm.outer_radius = r
			aura.mesh = tm
			aura.material_override = _glow(c, 0.7)
			fx_parent.add_child(aura)
			_auras.append({"node": aura, "uid": uid, "ate": Time.get_ticks_msec() / 1000.0 + 60.0})


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not _cine.is_empty():
		if now > float(_cine.ate) or rig.target == null:
			_cine = {}
		else:
			var to: Vector3 = (_cine.ponto as Vector3) - rig.global_position
			rig.yaw = lerp_angle(rig.yaw, atan2(-to.x, -to.z), 0.06)
			rig.pitch = lerpf(rig.pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.9), 0.05)
	for a in _auras.duplicate():
		var e := w.find(int(a.uid))
		if e == null or now > float(a.ate):
			(a.node as Node).queue_free()
			_auras.erase(a)
			continue
		(a.node as Node3D).global_position = e.position + Vector3.UP * (0.2 + 0.1 * sin(now * 5.0))
		(a.node as Node3D).rotation.y = now
