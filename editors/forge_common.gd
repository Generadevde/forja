class_name ForgeCommon
extends RefCounted
## Peças compartilhadas pelas Forjas: palco 3D com pedestal, campos ligados a um
## dicionário (cada mudança vai direto para o JSON real) e barra superior.


static func stage(parent: Node3D, accent: Color) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#110e14")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6a5a70")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	# Luz que valoriza (pedido de personagens): principal forte de um lado, enchimento fraco do outro,
	# contorno por trás. Sombra funda em vez de luz chapada.
	env.ambient_light_energy = 0.32
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 48, 0)
	key.light_energy = 1.45
	key.shadow_enabled = true
	parent.add_child(key)
	var fill2 := DirectionalLight3D.new()
	fill2.rotation_degrees = Vector3(-12, -62, 0)
	fill2.light_energy = 0.22
	fill2.light_color = Color("#8aa0c8")
	parent.add_child(fill2)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-28, 168, 0)
	rim.light_energy = 1.1
	rim.light_color = Color("#ffd8b0")
	parent.add_child(rim)
	var fill := OmniLight3D.new()
	fill.light_color = accent
	fill.light_energy = 0.45
	fill.omni_range = 5.0
	fill.position = Vector3(0, 0.5, 1.2)
	parent.add_child(fill)
	var stone := Style.mat(Color("#2b2630"), 0.85)
	parent.add_child(Style.mesh_node(Style.low_cyl(1.3, 1.45, 0.3, 10), stone, Vector3(0, 0.15, 0)))
	var tor := TorusMesh.new()
	tor.inner_radius = 1.12
	tor.outer_radius = 1.19
	tor.rings = 32
	tor.ring_segments = 4
	var ring := Style.mesh_node(tor, Style.glow_mat(accent, 2.6), Vector3(0, 0.3, 0))
	parent.add_child(ring)
	parent.add_child(Style.mesh_node(Style.low_cyl(12, 12, 0.1, 16), Style.mat(Color("#18141b"), 0.9), Vector3(0, -0.05, 0)))
	var cam := Camera3D.new()
	cam.fov = 40
	parent.add_child(cam)
	cam.position = Vector3(-0.9, 1.5, 5.6)
	cam.look_at(Vector3(-0.9, 1.15, 0))
	return {"camera": cam, "ring": ring, "fill": fill}


static func ui_root(owner: Node) -> Control:
	var layer := CanvasLayer.new()
	owner.add_child(layer)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = Style.theme()
	ui.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(ui)
	return ui


static func side_panel(ui: Control, left: bool, width: float) -> VBoxContainer:
	var p := Style.panel(12)
	if left:
		p.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		p.offset_left = 16
		p.offset_right = 16 + width
	else:
		p.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		p.offset_left = -width - 16
		p.offset_right = -16
	p.offset_top = 70
	p.offset_bottom = -16
	ui.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


static func top_bar(ui: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.position = Vector2(16, 14)
	ui.add_child(h)
	return h


## Botão "voltar para quem chamou" (ex.: a Nova história abre uma Forja e espera a volta).
## Forja.nav.voltar = {cena, nav, rotulo}; `extra` acrescenta à navegação de volta (o que foi criado).
static func back_button(box: Container, extra: Callable = Callable()) -> void:
	var back: Dictionary = Forja.nav.get("voltar", {}) if Forja.nav.get("voltar") is Dictionary else {}
	if back.is_empty():
		return
	box.add_child(Style.accent_button("↩ Voltar à %s" % str(back.get("rotulo", "tela anterior")), func() -> void:
		var nv: Dictionary = (back.get("nav", {}) as Dictionary).duplicate(true)
		if extra.is_valid():
			nv.merge(extra.call(), true)
		Forja.goto(str(back.cena), nv), 40))


static func section(v: VBoxContainer, text: String) -> void:
	var l := Style.label(text.to_upper(), 13, Style.ACCENT_2)
	v.add_child(l)


## Linha "rótulo + controle".
static func row(v: Container, label: String, ctl: Control, label_w: float = 150.0) -> Control:
	var h := HBoxContainer.new()
	var l := Style.label(label, 13, Style.TEXT_DIM)
	l.custom_minimum_size.x = label_w
	l.clip_text = true
	h.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctl)
	v.add_child(h)
	return ctl


static func slider(lo: float, hi: float, step: float, value: float, on_change: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 80
	var val := Style.label(_fmt(value), 12, Style.TEXT_DIM)
	val.custom_minimum_size.x = 42
	s.value_changed.connect(func(x: float) -> void:
		val.text = _fmt(x)
		on_change.call(x)
	)
	h.add_child(s)
	h.add_child(val)
	return h


static func _fmt(x: float) -> String:
	return str(roundi(x)) if absf(x) >= 100.0 or is_equal_approx(x, roundf(x)) else "%.2f" % x


static func color_button(c: Color, on_change: Callable) -> ColorPickerButton:
	var b := ColorPickerButton.new()
	b.color = c
	b.custom_minimum_size = Vector2(48, 28)
	b.edit_alpha = false
	b.color_changed.connect(on_change)
	return b


static func status_label() -> Label:
	var l := Style.label("", 13, Style.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


const MODES := [["simples", "Modo simples"], ["avancado", "Modo avançado"], ["especialista", "Modo especialista"]]


## Seletor de modo de edição (cap. 31.2). Todos os modos editam os mesmos dados.
static func mode_selector(on_change: Callable) -> OptionButton:
	var ob := OptionButton.new()
	var cur := HelpIndex.mode()
	for i in MODES.size():
		ob.add_item(MODES[i][1])
		if MODES[i][0] == cur:
			ob.select(i)
	ob.tooltip_text = "Simples: só o essencial, com explicações. Avançado: todos os campos. Especialista: também os dados crus (JSON).\nTrocar de modo nunca muda a sua criação."
	ob.item_selected.connect(func(i: int) -> void:
		var f: Node = ob.get_tree().root.get_node_or_null("Forja")
		if f != null:
			f.settings["modo_edicao"] = MODES[i][0]
			f.save_settings()
		on_change.call())
	return ob
