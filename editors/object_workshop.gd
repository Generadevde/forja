extends Control
## Oficina de Objetos (cap. 32, seção 03). Monta o visual com peças num palco 3D (câmera orbital,
## vistas, grade com encaixe, referência humana de 1,8 m, prévia de colisão, iluminação neutra ou
## cinematográfica) e edita o que o item FAZ em abas sem JSON: propriedades, uso, poderes,
## gatilhos e regras. Tudo vai para o mesmo JSON do ItemSystem (ObjectModel). "Testar" leva o
## item ao Laboratório sem salvar, com volta para cá.

const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"
const SELF_SCENE := "res://scenes/oficina_objetos.tscn"
const SNAPS := [0.0, 0.01, 0.05, 0.1, 0.25]
const MOD_KEYS := ["resistencia", "forca", "velocidade", "salto", "integridade_max", "energia_max", "carga_max"]

var model: ObjectModel
var picker: OptionButton
var status: Label
var problems: Label
var tabs: TabContainer
var _ids: Array[String] = []
# palco
var _vp: SubViewport
var _cam: Camera3D
var _item_root: Node3D
var _overlay: MeshInstance3D
var _ref_human: Node3D
var _env: Environment
var _key: DirectionalLight3D
var _yaw := 0.6
var _pitch := -0.35
var _dist := 2.4
var _target := Vector3(0, 0.4, 0)
var _dragging := false
var _snap := 0.05
var _show_ref := true
var _show_col := true
var _cinematic := false
var _piece_list: ItemList
var _refresh_queued := false


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 48
	bar.add_child(Style.title("  Oficina de Objetos", 18))
	picker = OptionButton.new()
	picker.custom_minimum_size.x = 170
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.clip_text = true
	picker.fit_to_longest_item = false
	picker.item_selected.connect(func(i: int) -> void: _open(str(picker.get_item_metadata(i))))
	bar.add_child(picker)
	bar.add_child(Style.button("Novo", func() -> void: _set_model(ObjectModel.blank("Objeto novo")), 34))
	bar.add_child(Style.accent_button("Salvar", _save, 34))
	bar.add_child(Style.button("↶", func() -> void: if model.undo(): _rebuild(), 34))
	bar.add_child(Style.button("↷", func() -> void: if model.redo(): _rebuild(), 34))
	bar.add_child(Style.button("▶ Testar", _test, 34))
	bar.add_child(ForgeCommon.mode_selector(_rebuild))
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "oficina_objetos"), 34))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(MENU), 34))
	status = Style.label("", 13, Style.TEXT_DIM)
	status.clip_text = true
	root.add_child(bar)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_build_stage())
	tabs = TabContainer.new()
	tabs.custom_minimum_size.x = 470
	body.add_child(tabs)
	var foot := HBoxContainer.new()
	problems = Style.label("", 13, Color(1, 0.5, 0.4))
	problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems.custom_minimum_size.y = 40
	problems.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(problems)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_child(status)
	root.add_child(foot)
	_fill_picker()
	var start: Variant = Forja.nav.get("item_def", Forja.nav.get("item", ""))
	if typeof(start) == TYPE_DICTIONARY:
		_set_model(ObjectModel.from_def(start))
	elif not str(start).is_empty():
		_open(str(start))
	else:
		_set_model(ObjectModel.blank("Objeto novo"))


func _fill_picker() -> void:
	picker.clear()
	_ids.clear()
	picker.add_item("Abrir ou usar como modelo…")
	picker.set_item_metadata(0, "")
	_ids.append("")
	for d in Forja.registry.list_by_origin("item"):
		picker.add_item(Forja.registry.label_with_origin(d))
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))


## Exemplos da biblioteca viram modelo (cópia nova); itens do usuário abrem para editar.
func _open(id: String) -> void:
	if id.is_empty():
		return
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		return
	_set_model(ObjectModel.from_template(d) if Forja.registry.is_base(id) else ObjectModel.from_def(d))
	if Forja.registry.is_base(id):
		_status("Modelo aberto como cópia: o exemplo original não muda.", Style.TEXT_DIM)


func _set_model(m: ObjectModel) -> void:
	model = m
	if model.selected < 0 and not model.pieces().is_empty():
		model.selected = 0
	_frame()
	_rebuild()


func _save() -> void:
	var probs := model.validate(Forja.registry)
	if not probs.is_empty():
		_status("Corrija antes de salvar: %s" % probs[0], Color(1, 0.45, 0.4))
		return
	var d := model.to_def()
	d.atualizado_em = DefTypes.now_iso()
	var r := Forja.registry.save_def(d)
	if not r.ok:
		_status("Não salvou: %s" % r.erro, Color(1, 0.45, 0.4))
		return
	model.def = Forja.registry.get_raw(str(d.id))
	_fill_picker()
	_status("Salvo: %s. Ele aparece no Laboratório pela Oficina (▶ Testar) e pode ser usado em acontecimentos." % d.nome, Color(0.55, 0.9, 0.6))


func _test() -> void:
	var probs := model.validate(Forja.registry)
	if not probs.is_empty():
		_status("Corrija antes de testar: %s" % probs[0], Color(1, 0.45, 0.4))
		return
	var d := model.to_def()
	Forja.goto(ARENA, {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.boneco", "base:entidade.vilg_bronze"],
		"teste_item": d, "voltar": {"cena": SELF_SCENE, "nav": {"item_def": d}, "rotulo": "Oficina de Objetos"}})


func _status(t: String, c: Color) -> void:
	status.text = t
	status.add_theme_color_override("font_color", c)


func _touch() -> void:
	var probs := model.validate(Forja.registry)
	problems.text = ("✓ %s" % model.summary()) if probs.is_empty() else "%d problema(s). %s%s" % [probs.size(), HelpIndex.explain(probs[0]), ("\nOutros: " + " • ".join(probs.slice(1, 4))) if probs.size() > 1 else ""]
	problems.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6) if probs.is_empty() else Color(1, 0.5, 0.4))


## Mudança feita: redesenha o palco já e a aba no próximo quadro (sem perder o foco no meio do clique).
func _changed() -> void:
	_draw_item()
	_touch()
	if not _refresh_queued:
		_refresh_queued = true
		_rebuild_tabs.call_deferred()


func _rebuild() -> void:
	_draw_item()
	_rebuild_tabs()
	_touch()


func _rebuild_tabs() -> void:
	_refresh_queued = false
	var cur := tabs.current_tab
	var scroll := {}
	for c in tabs.get_children():
		if c is ScrollContainer:
			scroll[c.name] = (c as ScrollContainer).scroll_vertical
		tabs.remove_child(c)
		c.queue_free()
	tabs.add_child(_page("Peças", _tab_pieces))
	tabs.add_child(_page("Propriedades", _tab_props))
	tabs.add_child(_page("Uso", _tab_use))
	tabs.add_child(_page("Poderes", _tab_powers))
	tabs.add_child(_page("Gatilhos", _tab_triggers))
	tabs.add_child(_page("Regras", _tab_rules))
	if HelpIndex.mode() == "especialista":
		tabs.add_child(_page("JSON", _tab_json))
	tabs.current_tab = clampi(cur, 0, tabs.get_tab_count() - 1)
	for c in tabs.get_children():
		if scroll.has(c.name):
			(c as ScrollContainer).set_deferred("scroll_vertical", scroll[c.name])


func _page(title: String, fill: Callable) -> Control:
	var s := ScrollContainer.new()
	s.name = title
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	s.add_child(v)
	fill.call(v)
	return s


func _simple() -> bool:
	return HelpIndex.mode() == "simples"


func _hint(v: VBoxContainer, text: String) -> void:
	var l := Style.label(text, 12, Style.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


func _spin(value: float, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.value = value
	sb.allow_greater = true
	sb.allow_lesser = true
	sb.custom_minimum_size.x = 56
	sb.value_changed.connect(cb)
	return sb


func _vec_row(v: VBoxContainer, label: String, val: Vector3, step: float, cb: Callable, lim: float = 50.0) -> void:
	var h := HBoxContainer.new()
	var l := Style.label(label, 13, Style.TEXT_DIM)
	l.custom_minimum_size.x = 90
	h.add_child(l)
	for axis in 3:
		var a := axis
		var sb := _spin(val[axis], -lim, lim, step, func(x: float) -> void:
			var nv := val
			nv[a] = x
			cb.call(nv))
		sb.prefix = ["X", "Y", "Z"][axis]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(sb)
	v.add_child(h)


func _options(items: Array, current: String, cb: Callable, labels: Dictionary = {}) -> OptionButton:
	var ob := OptionButton.new()
	var cur_in := false
	for it in items:
		ob.add_item(str(labels.get(it, it)))
		if str(it) == current:
			ob.select(ob.item_count - 1)
			cur_in = true
	if not cur_in and not current.is_empty():
		ob.add_item(current)
		ob.select(ob.item_count - 1)
	ob.item_selected.connect(func(i: int) -> void: cb.call(str(items[i]) if i < items.size() else current))
	return ob


# ------------------------------------------------------------------ palco 3D

func _build_stage() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tools := HBoxContainer.new()
	for view in [["Perspectiva", 0.6, -0.35], ["Frente", 0.0, 0.0], ["Lado", PI * 0.5, 0.0], ["Topo", 0.0, -PI * 0.49]]:
		var vv: Array = view
		tools.add_child(Style.button(str(vv[0]), func() -> void:
			_yaw = float(vv[1])
			_pitch = float(vv[2])
			_place_camera(), 30))
	var cb_ref := CheckBox.new()
	cb_ref.text = "Pessoa 1,8 m"
	cb_ref.button_pressed = _show_ref
	cb_ref.toggled.connect(func(on: bool) -> void:
		_show_ref = on
		_ref_human.visible = on)
	tools.add_child(cb_ref)
	var cb_col := CheckBox.new()
	cb_col.text = "Colisão"
	cb_col.button_pressed = _show_col
	cb_col.toggled.connect(func(on: bool) -> void:
		_show_col = on
		_draw_overlay())
	tools.add_child(cb_col)
	var cb_cin := CheckBox.new()
	cb_cin.text = "Luz de cinema"
	cb_cin.toggled.connect(func(on: bool) -> void:
		_cinematic = on
		_apply_light())
	tools.add_child(cb_cin)
	tools.add_child(Style.label("Encaixe", 13, Style.TEXT_DIM))
	var snap_ob := OptionButton.new()
	for s in SNAPS:
		snap_ob.add_item("livre" if s == 0.0 else "%s m" % str(s))
		if is_equal_approx(s, _snap):
			snap_ob.select(snap_ob.item_count - 1)
	snap_ob.item_selected.connect(func(i: int) -> void: _snap = SNAPS[i])
	tools.add_child(snap_ob)
	box.add_child(tools)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.custom_minimum_size = Vector2(420, 300)
	svc.gui_input.connect(_stage_input)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.focus_mode = Control.FOCUS_ALL
	box.add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(_vp)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_BG   # metal reflete o fundo (não fica preto)
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_key = DirectionalLight3D.new()
	_key.shadow_enabled = true
	_vp.add_child(_key)
	_apply_light()
	_vp.add_child(_grid())
	_ref_human = Node3D.new()
	var av := ActorVisual.new()
	av.preview_mode = true
	av.build(null, {"forma": "humanoide", "altura": 1.8, "cores": {"pele": "#8a7a70", "roupa": "#3a3540", "detalhe": "#55505a"}})
	_ref_human.add_child(av)
	_ref_human.position = Vector3(-0.9, 0, 0)
	_vp.add_child(_ref_human)
	_item_root = Node3D.new()
	_vp.add_child(_item_root)
	_overlay = MeshInstance3D.new()
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.vertex_color_use_as_albedo = true
	om.no_depth_test = true
	_overlay.material_override = om
	_vp.add_child(_overlay)
	_cam = Camera3D.new()
	_cam.fov = 40
	_cam.near = 0.01
	_vp.add_child(_cam)
	_place_camera()
	var help := Style.label("Botão direito: girar • roda: zoom • clique: escolher peça • setas e PgUp/PgDn: mover • Ctrl+D duplica • Ctrl+Z desfaz", 11, Style.TEXT_DIM)
	help.clip_text = true
	box.add_child(help)
	return box


func _apply_light() -> void:
	if _cinematic:
		_env.background_color = Color("#0d0a12")
		_env.ambient_light_color = Color("#3a2f48")
		_env.ambient_light_energy = 0.5
		_env.glow_enabled = true
		_key.rotation_degrees = Vector3(-25, 140, 0)
		_key.light_energy = 1.6
		_key.light_color = Color("#ffd8b0")
	else:
		_env.background_color = Color("#2a2a30")
		_env.ambient_light_color = Color("#c8c8d0")
		_env.ambient_light_energy = 0.9
		_env.glow_enabled = true
		_key.rotation_degrees = Vector3(-50, 30, 0)
		_key.light_energy = 1.0
		_key.light_color = Color.WHITE


func _grid() -> MeshInstance3D:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-20, 21):
		var x := i * 0.1
		var c := Color(0.5, 0.5, 0.55, 0.55) if i % 10 == 0 else Color(0.35, 0.35, 0.4, 0.35)
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(x, 0, -2))
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(x, 0, 2))
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(-2, 0, x))
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(2, 0, x))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	return mi


func _place_camera() -> void:
	if _cam == null:
		return
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.look_at_from_position(_target + dir * _dist, _target, Vector3.UP if absf(_pitch) < 1.45 else Vector3.FORWARD)


## Enquadra o item: alvo no meio, distância pelo tamanho.
func _frame() -> void:
	if model == null or model.pieces().is_empty():
		return
	var b := PieceBuilder.bounds(model.pieces())
	_target = b.position + b.size * 0.5
	_dist = clampf(b.size.length() * 1.8 + 0.6, 0.6, 8.0)
	_place_camera()


func _stage_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(0.3, _dist * 0.9)
			_place_camera()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(12.0, _dist * 1.1)
			_place_camera()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			(get_viewport().gui_get_focus_owner() as Control).release_focus() if get_viewport().gui_get_focus_owner() != null else null
			var hit := _pick(mb.position)
			if hit >= 0:
				model.selected = hit
				tabs.current_tab = 0
				_rebuild()
	elif ev is InputEventMouseMotion and _dragging:
		var mm := ev as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.01
		_pitch = clampf(_pitch - mm.relative.y * 0.01, -1.5, 1.2)
		_place_camera()
	elif ev is InputEventKey and ev.pressed and model.selected >= 0:
		var k := ev as InputEventKey
		var step := _snap if _snap > 0.0 else 0.01
		var moves := {KEY_LEFT: [0, -step], KEY_RIGHT: [0, step], KEY_UP: [2, -step], KEY_DOWN: [2, step], KEY_PAGEUP: [1, step], KEY_PAGEDOWN: [1, -step]}
		if moves.has(k.keycode):
			model.nudge(model.selected, "pos", int(moves[k.keycode][0]), float(moves[k.keycode][1]))
			_changed()
			accept_event()


## Raio da câmera contra a caixa de cada peça (escolhe a mais próxima).
func _pick(screen: Vector2) -> int:
	var from := _cam.project_ray_origin(screen)
	var dir := _cam.project_ray_normal(screen)
	var best := -1
	var best_t := INF
	for i in model.pieces().size():
		var p: Dictionary = model.pieces()[i]
		var box := PieceBuilder.piece_aabb(p).grow(0.01)
		var hit: Variant = box.intersects_ray(from, dir)
		if hit != null:
			var t := from.distance_to(hit as Vector3)
			if t < best_t:
				best_t = t
				best = i
	return best


func _draw_item() -> void:
	for c in _item_root.get_children():
		c.queue_free()
	PieceBuilder.build(_item_root, model.pieces())
	for pt in model.points():
		var mi := MeshInstance3D.new()
		mi.mesh = Style.low_sphere(0.025, 6, 4)
		mi.material_override = Style.glow_mat(_point_color(str(pt.get("tipo", ""))), 2.0)
		mi.position = PieceBuilder.v3(pt.get("pos"), Vector3.ZERO)
		_item_root.add_child(mi)
	_draw_overlay()


func _point_color(kind: String) -> Color:
	return {"empunhadura": Color(0.3, 1, 0.4), "encaixe": Color(0.3, 0.7, 1), "origem_projetil": Color(1, 0.4, 0.2),
		"emissao": Color(1, 0.85, 0.2), "impacto": Color(1, 0.2, 0.3), "articulacao": Color(0.8, 0.4, 1)}.get(kind, Color.WHITE)


## Caixa verde = colisão do corpo físico; amarela = peça escolhida.
func _draw_overlay() -> void:
	var im := ImmediateMesh.new()
	var any := false
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	if _show_col and not model.pieces().is_empty():
		var b := PieceBuilder.bounds(model.pieces())
		var h := maxf(0.02, b.position.y + b.size.y)
		var wd := maxf(b.size.x, b.size.z)
		_box_lines(im, AABB(Vector3(-wd * 0.5, 0, -wd * 0.5), Vector3(wd, h, wd)), Color(0.3, 1, 0.5, 0.9))
		any = true
	if model.selected >= 0 and model.selected < model.pieces().size():
		var p: Dictionary = model.pieces()[model.selected]
		_box_lines(im, PieceBuilder.piece_aabb(p).grow(0.01), Color(1, 0.85, 0.2))
		any = true
	if not any:
		im.surface_set_color(Color.TRANSPARENT)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	_overlay.mesh = im


func _box_lines(im: ImmediateMesh, b: AABB, c: Color) -> void:
	for e in [[0, 1], [1, 3], [3, 2], [2, 0], [4, 5], [5, 7], [7, 6], [6, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		im.surface_set_color(c)
		im.surface_add_vertex(b.get_endpoint(e[0]))
		im.surface_set_color(c)
		im.surface_add_vertex(b.get_endpoint(e[1]))


# ------------------------------------------------------------------ aba Peças

func _tab_pieces(v: VBoxContainer) -> void:
	ForgeCommon.section(v, "Adicionar peça")
	var adds := HFlowContainer.new()
	for f in PieceBuilder.SHAPES:
		var ff: String = f
		adds.add_child(Style.button(ff.capitalize(), func() -> void:
			var at := _target if model.pieces().is_empty() else PieceBuilder.v3(model.pieces()[maxi(0, model.selected)].get("pos"), Vector3.ZERO) + Vector3(0.1, 0, 0)
			model.add_piece(ff, at)
			_changed(), 30))
	v.add_child(adds)
	_piece_list = ItemList.new()
	_piece_list.custom_minimum_size.y = 120
	_piece_list.auto_height = false
	for i in model.pieces().size():
		var p: Dictionary = model.pieces()[i]
		var g := str(p.get("grupo", ""))
		_piece_list.add_item("%d. %s%s%s" % [i + 1, p.get("forma", "cubo"), ("  [%s]" % g) if not g.is_empty() else "", "  ⇋" if bool(p.get("espelhar_x", false)) else ""])
		_piece_list.set_item_custom_fg_color(i, Color.html(str(p.get("cor", "#ffffff"))).lightened(0.3))
	if model.selected >= 0 and model.selected < _piece_list.item_count:
		_piece_list.select(model.selected)
	_piece_list.item_selected.connect(func(i: int) -> void:
		model.selected = i
		_draw_overlay()
		_rebuild_tabs.call_deferred())
	v.add_child(_piece_list)
	var ops := HFlowContainer.new()
	ops.add_child(Style.button("Duplicar", func() -> void:
		model.duplicate_piece(model.selected, Vector3(_snap if _snap > 0 else 0.05, 0, 0))
		_changed(), 30))
	ops.add_child(Style.button("Remover", func() -> void:
		model.remove_piece(model.selected)
		_changed(), 30))
	ops.add_child(Style.button("↑", func() -> void:
		model.move_piece_order(model.selected, -1)
		_changed(), 30))
	ops.add_child(Style.button("↓", func() -> void:
		model.move_piece_order(model.selected, 1)
		_changed(), 30))
	ops.add_child(Style.button("Apoiar no chão", func() -> void:
		model.rest_on_ground()
		_frame()
		_changed(), 30))
	v.add_child(ops)
	var i := model.selected
	if i < 0 or i >= model.pieces().size():
		_hint(v, "Escolha uma peça na lista ou clicando nela no palco.")
		return
	var p: Dictionary = model.pieces()[i]
	ForgeCommon.section(v, "Peça %d" % (i + 1))
	ForgeCommon.row(v, "Forma", _options(PieceBuilder.SHAPES, str(p.get("forma", "cubo")), func(x: String) -> void:
		model.set_piece(i, "forma", x)
		_changed()))
	var st := _snap
	_vec_row(v, "Posição", PieceBuilder.v3(p.get("pos"), Vector3.ZERO), maxf(0.005, st), func(x: Vector3) -> void:
		model.set_piece(i, "pos", x, st)
		_changed())
	_vec_row(v, "Tamanho", PieceBuilder.v3(p.get("escala"), Vector3.ONE * 0.2), maxf(0.005, st), func(x: Vector3) -> void:
		model.set_piece(i, "escala", x, st)
		_changed())
	_vec_row(v, "Rotação (°)", PieceBuilder.v3(p.get("rot"), Vector3.ZERO), 5.0, func(x: Vector3) -> void:
		model.set_piece(i, "rot", x)
		_changed(), 360.0)
	ForgeCommon.row(v, "Cor", ForgeCommon.color_button(Color.html(str(p.get("cor", "#9a9aa2"))), func(c: Color) -> void:
		model.set_piece(i, "cor", "#" + c.to_html(false))
		_draw_item()))
	ForgeCommon.row(v, "Brilho", ForgeCommon.slider(0.0, 4.0, 0.1, float(p.get("emissao", 0.0)), func(x: float) -> void:
		model.set_piece(i, "emissao", x)
		_draw_item()))
	# Material desta peça (Etapa 8, MT-02): decide como ela reage — não a aparência.
	var mats: Array = [""]
	var mlabels := {"": "(o do item)"}
	for md in Materials.all(Forja.registry):
		mats.append(str(md.id))
		mlabels[str(md.id)] = Materials.nome(md)
	ForgeCommon.row(v, "Material", _options(mats, str(p.get("material", "")), func(x: String) -> void:
		model.set_piece(i, "material", x)
		if x.is_empty():
			p.erase("material")
		_changed(), mlabels))
	if not str(p.get("material", "")).is_empty():
		v.add_child(Style.button("Usar a cor e o brilho deste material", func() -> void:
			var md2 := Materials.get_def(Forja.registry, str(p.get("material", "")))
			var ap: Dictionary = Materials.families().get(Materials.family(md2), {}).get("aparencia", {})
			model.set_piece(i, "cor", str(md2.get("aparencia", {}).get("cor", "#9a9aa2")))
			model.set_piece(i, "metal", float(md2.get("aparencia", {}).get("metal", ap.get("metal", 0.0))), 0.0, false)
			model.set_piece(i, "rugosidade", float(md2.get("aparencia", {}).get("rugosidade", ap.get("rugosidade", 0.8))), 0.0, false)
			_changed(), 28))
	var mirror := CheckBox.new()
	mirror.text = "Espelhar no outro lado (simetria em X)"
	mirror.button_pressed = bool(p.get("espelhar_x", false))
	mirror.toggled.connect(func(on: bool) -> void:
		model.set_piece(i, "espelhar_x", on)
		_changed())
	v.add_child(mirror)
	if _simple():
		_hint(v, "Modo avançado mostra metal, rugosidade, transparência, grupos e pontos funcionais.")
		return
	ForgeCommon.row(v, "Metal", ForgeCommon.slider(0.0, 1.0, 0.05, float(p.get("metal", 0.0)), func(x: float) -> void:
		model.set_piece(i, "metal", x)
		_draw_item()))
	ForgeCommon.row(v, "Rugosidade", ForgeCommon.slider(0.0, 1.0, 0.05, float(p.get("rugosidade", 0.8)), func(x: float) -> void:
		model.set_piece(i, "rugosidade", x)
		_draw_item()))
	ForgeCommon.row(v, "Opacidade", ForgeCommon.slider(0.05, 1.0, 0.05, float(p.get("alfa", 1.0)), func(x: float) -> void:
		model.set_piece(i, "alfa", x)
		_draw_item()))
	var grp := LineEdit.new()
	grp.text = str(p.get("grupo", ""))
	grp.placeholder_text = "nome do grupo (peças do mesmo grupo se movem juntas)"
	grp.text_submitted.connect(func(t: String) -> void:
		model.set_piece(i, "grupo", t.strip_edges())
		_changed())
	ForgeCommon.row(v, "Grupo", grp)
	if not str(p.get("grupo", "")).is_empty():
		var g := str(p.grupo)
		_vec_row(v, "Mover grupo", Vector3.ZERO, maxf(0.005, st), func(x: Vector3) -> void:
			model.move_group(g, x)
			_changed())
	ForgeCommon.section(v, "Pontos funcionais")
	_hint(v, "Empunhadura, encaixe no corpo, origem de projétil, emissão de energia, área de impacto, articulação, origem de efeitos.")
	for k in model.points().size():
		var pt: Dictionary = model.points()[k]
		var kk := k
		var h := HBoxContainer.new()
		h.add_child(Style.label(str(pt.get("tipo", "")), 12, _point_color(str(pt.get("tipo", "")))))
		var pv := PieceBuilder.v3(pt.get("pos"), Vector3.ZERO)
		for axis in 3:
			var a := axis
			var sb := _spin(pv[axis], -20, 20, 0.01, func(x: float) -> void:
				model.checkpoint()
				var cur := PieceBuilder.v3(model.points()[kk].get("pos"), Vector3.ZERO)
				cur[a] = x
				model.points()[kk].pos = [cur.x, cur.y, cur.z]
				_draw_item())
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(sb)
		h.add_child(Style.button("✕", func() -> void:
			model.remove_point(kk)
			_changed(), 26))
		v.add_child(h)
	var add_pt := HBoxContainer.new()
	var kinds := OptionButton.new()
	for pk in PieceBuilder.POINT_KINDS:
		kinds.add_item(pk)
	add_pt.add_child(kinds)
	add_pt.add_child(Style.button("+ ponto na peça escolhida", func() -> void:
		model.add_point(PieceBuilder.POINT_KINDS[kinds.selected], PieceBuilder.v3(p.get("pos"), Vector3.ZERO))
		_changed(), 28))
	v.add_child(add_pt)


# ------------------------------------------------------------------ aba Propriedades

func _tab_props(v: VBoxContainer) -> void:
	ForgeCommon.section(v, "Identidade")
	var name_le := LineEdit.new()
	name_le.text = str(model.def.get("nome", ""))
	name_le.text_changed.connect(func(t: String) -> void:
		model.def.nome = t
		_touch())
	ForgeCommon.row(v, "Nome", name_le)
	var desc := TextEdit.new()
	desc.text = str(model.def.get("descricao", ""))
	desc.custom_minimum_size.y = 60
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.text_changed.connect(func() -> void: model.def.descricao = desc.text)
	ForgeCommon.row(v, "Descrição", desc)
	var cats := LineEdit.new()
	cats.text = ", ".join(model.def.get("categorias", []))
	cats.placeholder_text = "arma, joia, ferramenta…"
	cats.text_submitted.connect(func(t: String) -> void:
		model.set_field("categorias", Array(t.split(",", false)).map(func(x: String) -> String: return x.strip_edges()))
		_touch())
	ForgeCommon.row(v, "Categorias", cats)
	_material_section(v)
	ForgeCommon.section(v, "Propriedades")
	_hint(v, "Nenhuma é obrigatória. A aparência (aba Peças) não decide nada disto: parecer madeira não torna inflamável.")
	for k in model.def.propriedades.keys():
		var key: String = k
		var h := HBoxContainer.new()
		var lab := Style.label(str(model.prop_value(key, "rotulo", key)), 13, Style.TEXT)
		lab.custom_minimum_size.x = 150
		lab.clip_text = true
		lab.tooltip_text = key
		h.add_child(lab)
		var tipo := str(model.prop_value(key, "tipo", "float"))
		if tipo == "bool":
			var cb := CheckBox.new()
			cb.button_pressed = bool(model.prop_value(key))
			cb.toggled.connect(func(on: bool) -> void:
				model.set_prop_field(key, "base", on)
				_touch())
			h.add_child(cb)
		elif tipo == "texto":
			var le := LineEdit.new()
			le.text = str(model.prop_value(key, "base", ""))
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text_submitted.connect(func(t: String) -> void: model.set_prop_field(key, "base", t))
			h.add_child(le)
		else:
			var sb := _spin(float(model.prop_value(key)), -1.0e6, 1.0e6, 0.01 if tipo == "float" else 1.0, func(x: float) -> void:
				model.set_prop_field(key, "base", x)
				_touch())
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.tooltip_text = "Valor inicial"
			h.add_child(sb)
			if not _simple():
				for fld in [["min", "mín."], ["max", "máx."], ["regen", "/s"]]:
					var ff: Array = fld
					var cur: Variant = model.prop_value(key, str(ff[0]), null)
					var le2 := LineEdit.new()
					le2.placeholder_text = str(ff[1])
					le2.text = "" if cur == null else str(cur)
					le2.custom_minimum_size.x = 54
					le2.tooltip_text = {"min": "Mínimo", "max": "Máximo", "regen": "Recupera por segundo"}[ff[0]]
					le2.text_submitted.connect(func(t: String) -> void:
						model.set_prop_field(key, str(ff[0]), null if t.strip_edges().is_empty() else float(t))
						_touch())
					h.add_child(le2)
		h.add_child(Style.button("✕", func() -> void:
			model.remove_prop(key)
			_changed(), 26))
		v.add_child(h)
	var quick := HFlowContainer.new()
	for k in ObjectModel.COMMON_PROPS:
		if model.def.propriedades.has(k):
			continue
		var kk: String = k
		quick.add_child(Style.button("+ " + str(ObjectModel.COMMON_PROPS[k].rotulo), func() -> void:
			model.set_prop(kk, (ObjectModel.COMMON_PROPS[kk] as Dictionary).duplicate())
			_changed(), 28))
	v.add_child(quick)
	ForgeCommon.section(v, "Propriedade inventada")
	_hint(v, "Ex.: almas guardadas, corrupção, afinidade com energia vermelha. Gatilhos e condições podem ler e mudar.")
	var h2 := HBoxContainer.new()
	var nl := LineEdit.new()
	nl.placeholder_text = "nome (ex.: Almas guardadas)"
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(nl)
	var tob := OptionButton.new()
	for t in ObjectModel.PROP_TYPES:
		tob.add_item({"float": "número", "int": "inteiro", "bool": "sim/não", "texto": "texto"}[t])
	h2.add_child(tob)
	var base_le := LineEdit.new()
	base_le.placeholder_text = "inicial"
	base_le.custom_minimum_size.x = 60
	h2.add_child(base_le)
	var max_le := LineEdit.new()
	max_le.placeholder_text = "máx."
	max_le.custom_minimum_size.x = 50
	h2.add_child(max_le)
	var unit_le := LineEdit.new()
	unit_le.placeholder_text = "unidade"
	unit_le.custom_minimum_size.x = 60
	h2.add_child(unit_le)
	h2.add_child(Style.button("Criar", func() -> void:
		var t: String = ObjectModel.PROP_TYPES[tob.selected]
		var b: Variant = base_le.text.strip_edges()
		match t:
			"float": b = float(b) if not str(b).is_empty() else 0.0
			"int": b = int(b) if not str(b).is_empty() else 0
			"bool": b = str(b).to_lower() in ["sim", "true", "1", "s"]
		var mx: Variant = null if max_le.text.strip_edges().is_empty() or t in ["bool", "texto"] else float(max_le.text)
		var mn: Variant = 0.0 if t in ["float", "int"] else null
		var made := model.add_custom_prop(nl.text, t, b, mn, mx, unit_le.text.strip_edges())
		if made.is_empty():
			_status("Dê um nome à propriedade.", Color(1, 0.45, 0.4))
		else:
			_status("Propriedade '%s' criada." % made, Color(0.55, 0.9, 0.6))
		_changed(), 30))
	v.add_child(h2)


# ------------------------------------------------------------------ aba Uso

## Material do item (Etapa 8): de que ele é feito decide como reage a pancada, corte, fogo, frio e
## vibração. Cada peça pode ter o seu (aba Peças); aqui fica o material geral.
func _material_section(v: VBoxContainer) -> void:
	ForgeCommon.section(v, "Material")
	var mats: Array = [""]
	var mlabels := {"": "(sem material: não reage)"}
	for md in Materials.all(Forja.registry):
		mats.append(str(md.id))
		mlabels[str(md.id)] = "%s — %s" % [Materials.nome(md), str(Materials.families().get(Materials.family(md), {}).get("rotulo", ""))]
	ForgeCommon.row(v, "Feito de", _options(mats, str(model.def.get("material", "")), func(x: String) -> void:
		model.set_field("material", x if not x.is_empty() else null)
		_changed(), mlabels))
	var cur_def := model.to_def()
	var pcs := Materials.pieces(cur_def)
	if pcs.is_empty():
		_hint(v, "Sem material o item só gasta e quebra, como antes. Com material ele amassa, entorta, racha, queima…")
		return
	var parts := PackedStringArray()
	for pc in pcs:
		parts.append("%d%% %s" % [int(round(float(pc.parte) * 100.0)), Materials.nome(Materials.get_def(Forja.registry, str(pc.material))).to_lower()])
	_hint(v, "Composição (pelo volume das peças): " + ", ".join(parts) + ". Categoria para as reações: " + Materials.category(cur_def) + ".")
	var lit := Materials.liters(cur_def)
	var kg := Materials.mass_for(Forja.registry, cur_def, lit)
	var hb := HBoxContainer.new()
	hb.add_child(Style.label("Pelo material pesaria %.2f kg (%.2f litros). " % [kg, lit], 12, Style.TEXT_DIM))
	hb.add_child(Style.button("Usar esse peso", func() -> void:
		model.set_prop_field("massa", "base", snappedf(maxf(0.01, kg), 0.01))
		_changed(), 26))
	v.add_child(hb)
	var enc := CheckBox.new()
	enc.text = "Encantado: tem material, mas não amassa, não entorta, não queima"
	enc.button_pressed = bool(model.def.get("encantado", false))
	enc.toggled.connect(func(on: bool) -> void:
		model.set_field("encantado", true if on else null)
		_touch())
	v.add_child(enc)
	var reac := PackedStringArray()
	for pc2 in pcs:
		var md3 := Materials.get_def(Forja.registry, str(pc2.material))
		for r in Materials.reactions(md3):
			if r.has("categorias") and not Materials.category(cur_def) in (r.categorias as Array):
				continue
			if r.has("so_se") and not bool(md3.get(str(r.so_se), false)):
				continue
			var line := "%s: %s com %s acima de %d" % [Materials.nome(md3).to_lower(), str(Materials.states().get(str(r.estado), {}).get("rotulo", r.estado)),
				str(Materials.rules().get("gatilhos", {}).get(str(r.gatilho), {}).get("rotulo", r.gatilho)).to_lower(), int(round(float(Materials.threshold(md3, r)[0])))]
			if not line in reac:
				reac.append(line)
	if not reac.is_empty() and not bool(model.def.get("encantado", false)):
		_hint(v, "Como reage: " + "; ".join(reac) + ".")


func _section_toggle(v: VBoxContainer, name: String, label: String, explain: String) -> bool:
	var cb := CheckBox.new()
	cb.text = label
	cb.button_pressed = model.has_section(name)
	cb.toggled.connect(func(on: bool) -> void:
		model.set_section(name, on)
		_changed())
	v.add_child(cb)
	if not explain.is_empty():
		_hint(v, explain)
	return cb.button_pressed


func _num_field(v: VBoxContainer, label: String, path: String, default: float, lo: float, hi: float, step: float) -> void:
	ForgeCommon.row(v, label, _spin(float(model.get_field(path, default)), lo, hi, step, func(x: float) -> void:
		model.set_field(path, x)
		_touch()))


func _tab_use(v: VBoxContainer) -> void:
	if _section_toggle(v, "arma", "Arma (na mão direita soma ao golpe)", "Dano e alcance somam ao golpe de quem segura; cada golpe gasta integridade."):
		ForgeCommon.row(v, "Dano", _spin(float(model.prop_value("dano")), 0, 10000, 1, func(x: float) -> void:
			model.set_prop_field("dano", "base", x)
			_touch()))
		ForgeCommon.row(v, "Alcance extra (m)", _spin(float(model.prop_value("alcance")), 0, 10, 0.05, func(x: float) -> void:
			if not model.def.propriedades.has("alcance"):
				model.set_prop("alcance", (ObjectModel.COMMON_PROPS.alcance as Dictionary).duplicate())
			model.set_prop_field("alcance", "base", x)
			_touch()))
		ForgeCommon.row(v, "Tipo de dano", _options(ObjectModel.DAMAGE_TYPES, str(model.def.get("tipo_dano", "corte")), func(x: String) -> void:
			model.set_field("tipo_dano", x)
			_touch()))
		_num_field(v, "Desgaste por golpe", "desgaste_por_golpe", 1.0, 0, 100, 0.1)
	if _section_toggle(v, "escudo", "Escudo (na mão, bloqueia pela frente)", "Absorve parte do dano que vem de frente e se desgasta até quebrar."):
		_num_field(v, "Absorção (0–1)", "escudo.absorcao", 0.6, 0, 1, 0.05)
		_num_field(v, "Ângulo de defesa (°)", "escudo.angulo", 70, 5, 180, 5)
		_num_field(v, "Desgaste", "escudo.desgaste", 0.5, 0, 5, 0.05)
	if _section_toggle(v, "equipavel", "Equipável no corpo", "Ocupa regiões do corpo; os bônus valem enquanto estiver equipado e somem ao tirar."):
		var regs: Array = model.get_field("equipavel.regioes", [])
		var flow := HFlowContainer.new()
		for r in ItemSystem.DEFAULT_REGIONS:
			var rr: String = r
			var cb := CheckBox.new()
			cb.text = rr
			cb.button_pressed = rr in regs
			cb.toggled.connect(func(on: bool) -> void:
				var l: Array = (model.get_field("equipavel.regioes", []) as Array).duplicate()
				if on and not rr in l:
					l.append(rr)
				elif not on:
					l.erase(rr)
				model.set_field("equipavel.regioes", l)
				_touch())
			flow.add_child(cb)
		v.add_child(flow)
		var mods: Array = model.get_field("equipavel.modificadores", [])
		for k in mods.size():
			var kk := k
			var m: Dictionary = mods[k]
			var h := HBoxContainer.new()
			h.add_child(_options(MOD_KEYS, str(m.get("chave", "resistencia")), func(x: String) -> void:
				model.checkpoint()
				model.def.equipavel.modificadores[kk].chave = x
				_touch()))
			h.add_child(_options(["somar", "multiplicar"], str(m.get("op", "somar")), func(x: String) -> void:
				model.checkpoint()
				model.def.equipavel.modificadores[kk].op = x
				_touch()))
			var sb := _spin(float(m.get("valor", 0.0)), -10000, 10000, 0.05, func(x: float) -> void:
				model.checkpoint()
				model.def.equipavel.modificadores[kk].valor = x
				_touch())
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(sb)
			h.add_child(Style.button("✕", func() -> void:
				model.checkpoint()
				(model.def.equipavel.modificadores as Array).remove_at(kk)
				_changed(), 26))
			v.add_child(h)
		v.add_child(Style.button("+ bônus enquanto equipado", func() -> void:
			model.checkpoint()
			if not model.def.equipavel.has("modificadores"):
				model.def.equipavel.modificadores = []
			model.def.equipavel.modificadores.append({"chave": "resistencia", "op": "somar", "valor": 10})
			_changed(), 30))
	if _section_toggle(v, "recipiente", "Recipiente (guarda outros itens)", "Mochila equipada nas costas soma espaço à bolsa; baú no chão guarda para quem estiver perto."):
		_num_field(v, "Espaços", "recipiente.espacos", 6, 1, 999, 1)
		_num_field(v, "Peso máximo (kg)", "recipiente.peso_max", 25, 0, 100000, 1)
	if _section_toggle(v, "consumivel", "Consumível (U usa e some)", "O que acontece ao consumir. Quem consome é o papel \"portador\"."):
		var acts: Array = model.def.get("ao_consumir", [])
		_action_list(v, acts)
	ForgeCommon.section(v, "Arremesso")
	_num_field(v, "Dano ao acertar (×)", "dano_arremesso", 0.8, 0, 20, 0.1)


func _ctx() -> Dictionary:
	var powers := []
	for d in Forja.registry.list("poder"):
		powers.append(str(d.id))
	var events := []
	for d in Forja.registry.list("evento"):
		events.append(str(d.id))
	var keys := ["integridade", "energia", "velocidade", "forca", "resistencia"]
	for k in model.def.propriedades:
		if not k in keys:
			keys.append(k)
	var states := []
	var uni := Forja.registry.get_def(str(Forja.settings.get("universo_ativo", "base:universo.exemplos")))
	for s in uni.get("estados", {}):
		states.append(str(s))
	var verbs := []
	for p in model.def.get("poderes", []):
		var pd := Forja.registry.get_def(str(p.get("poder", "")))
		for vb in pd.get("verbos", []):
			if not str(vb.id) in verbs:
				verbs.append(str(vb.id))
	return {"poderes": powers, "eventos": events, "chaves": keys, "estados": states if not states.is_empty() else ["queimando"], "verbos": verbs, "modo": HelpIndex.mode()}


func _action_list(v: VBoxContainer, acts: Array) -> void:
	var ctx := _ctx()
	for k in acts.size():
		var kk := k
		var panel := Style.panel(6)
		var ed := ActionForms.action_editor(acts[k], ActionForms.ROLES_ITEM, model.checkpoint, _changed, func() -> void:
			model.checkpoint()
			acts.remove_at(kk)
			_changed(), ctx)
		panel.add_child(ed)
		v.add_child(panel)
	var add := HBoxContainer.new()
	var ob := OptionButton.new()
	var kinds: Array = ActionForms.ACTION_FIELDS.keys()
	for k in kinds:
		ob.add_item(str(k))
	ob.tooltip_text = "Escolha a ação e aperte +"
	add.add_child(ob)
	add.add_child(Style.button("+ ação", func() -> void:
		model.checkpoint()
		acts.append(ActionForms.new_action(str(kinds[ob.selected])))
		_changed(), 28))
	v.add_child(add)


# ------------------------------------------------------------------ aba Poderes

func _tab_powers(v: VBoxContainer) -> void:
	_hint(v, "Poderes da biblioteca que o item concede a quem o leva. O poder é do EXEMPLAR: reserva, verbo escolhido e memória seguem o item quando ele troca de mãos.")
	var ids := []
	var labels := {}
	for d in Forja.registry.list("poder"):
		ids.append(str(d.id))
		labels[str(d.id)] = str(d.nome)
	var list: Array = model.def.get("poderes", [])
	for k in list.size():
		var kk := k
		var spec: Dictionary = list[k]
		var panel := Style.panel(8)
		var pv := VBoxContainer.new()
		panel.add_child(pv)
		ForgeCommon.row(pv, "Poder", _options(ids, str(spec.get("poder", "")), func(x: String) -> void:
			model.checkpoint()
			model.def.poderes[kk].poder = x
			_changed(), labels))
		ForgeCommon.row(pv, "Concede quando", _options(ItemSystem.GRANT_WHEN, str(spec.get("quando", "mao")), func(x: String) -> void:
			model.checkpoint()
			model.def.poderes[kk].quando = x
			_touch(), {"mao": "está na mão", "equipado": "está equipado", "carregado": "é carregado (mão, corpo ou bolsa)"}))
		ForgeCommon.row(pv, "Energia vem", _options(["item", "portador"], str(spec.get("energia", "item")), func(x: String) -> void:
			model.checkpoint()
			model.def.poderes[kk].energia = x
			_changed(), {"item": "do próprio item", "portador": "de quem segura"}))
		pv.add_child(Style.button("Remover este poder", func() -> void:
			model.remove_at("poderes", kk)
			_changed(), 28))
		v.add_child(panel)
	var add := HBoxContainer.new()
	var ob := OptionButton.new()
	for id in ids:
		ob.add_item(str(labels[id]))
	add.add_child(ob)
	add.add_child(Style.button("+ conceder poder", func() -> void:
		if ids.is_empty():
			return
		model.add_power(str(ids[ob.selected]))
		_changed(), 30))
	v.add_child(add)
	var uses_item := false
	for spec in list:
		if str(spec.get("energia", "item")) == "item":
			uses_item = true
	if uses_item:
		ForgeCommon.section(v, "Reserva do item")
		ForgeCommon.row(v, "Energia máxima", _spin(float(model.prop_value("energia_max", "base", 100.0)), 1, 1.0e6, 1, func(x: float) -> void:
			model.set_prop_field("energia_max", "base", x)
			model.set_prop_field("energia", "base", x)
			_touch()))
		ForgeCommon.row(v, "Recarga por segundo", _spin(float(model.prop_value("energia", "regen", 4.0)), 0, 10000, 0.5, func(x: float) -> void:
			model.set_prop_field("energia", "regen", x)
			_touch()))


# ------------------------------------------------------------------ aba Gatilhos

func _tab_triggers(v: VBoxContainer) -> void:
	_hint(v, "Quando algo acontece com o item, ele faz ações. Pode ter condição (E/OU/NÃO), recarga e número de vezes.")
	var labels: Dictionary = HelpIndex.data().get("gatilhos_item", {})
	var list: Array = model.def.get("gatilhos", [])
	var ctx := _ctx()
	for k in list.size():
		var kk := k
		var g: Dictionary = list[k]
		var panel := Style.panel(8)
		var gv := VBoxContainer.new()
		panel.add_child(gv)
		var top := HBoxContainer.new()
		top.add_child(Style.label("Quando", 13, Style.TEXT_DIM))
		var when_ob := _options(ItemSystem.TRIGGERS, str(g.get("quando", "")), func(x: String) -> void:
			model.checkpoint()
			model.def.gatilhos[kk].quando = x
			_changed())
		when_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		when_ob.tooltip_text = str(labels.get(str(g.get("quando", "")), ""))
		top.add_child(when_ob)
		top.add_child(Style.button("✕", func() -> void:
			model.remove_at("gatilhos", kk)
			_changed(), 26))
		gv.add_child(top)
		_hint(gv, str(labels.get(str(g.get("quando", "")), "")))
		match str(g.get("quando", "")):
			"intervalo":
				ForgeCommon.row(gv, "A cada (s)", _spin(float(g.get("segundos", 1.0)), 0.1, 3600, 0.1, func(x: float) -> void:
					model.checkpoint()
					model.def.gatilhos[kk].segundos = x))
			"ao_aproximar":
				var tag_le := LineEdit.new()
				tag_le.text = str(g.get("tag", ""))
				tag_le.placeholder_text = "etiqueta (heroi, vilao, civil…)"
				tag_le.text_submitted.connect(func(t: String) -> void:
					model.checkpoint()
					model.def.gatilhos[kk].tag = t.strip_edges()
					_touch())
				ForgeCommon.row(gv, "De quem", tag_le)
				ForgeCommon.row(gv, "Raio (m)", _spin(float(g.get("raio", 4.0)), 0.5, 200, 0.5, func(x: float) -> void:
					model.checkpoint()
					model.def.gatilhos[kk].raio = x))
		if not _simple():
			var lim := HBoxContainer.new()
			lim.add_child(Style.label("Recarga (s)", 13, Style.TEXT_DIM))
			lim.add_child(_spin(float(g.get("recarga", 0.0)), 0, 3600, 0.5, func(x: float) -> void:
				model.checkpoint()
				if x <= 0.0:
					model.def.gatilhos[kk].erase("recarga")
				else:
					model.def.gatilhos[kk].recarga = x))
			lim.add_child(Style.label("Vezes (0 = sempre)", 13, Style.TEXT_DIM))
			lim.add_child(_spin(float(g.get("vezes", 0)), 0, 9999, 1, func(x: float) -> void:
				model.checkpoint()
				if x <= 0.0:
					model.def.gatilhos[kk].erase("vezes")
				else:
					model.def.gatilhos[kk].vezes = int(x)))
			gv.add_child(lim)
			var has_cond := CheckBox.new()
			has_cond.text = "Só se uma condição for verdadeira"
			has_cond.button_pressed = g.has("condicao")
			has_cond.toggled.connect(func(on: bool) -> void:
				model.checkpoint()
				if on:
					model.def.gatilhos[kk].condicao = ActionForms.new_condition("item_estado")
				else:
					model.def.gatilhos[kk].erase("condicao")
				_changed())
			gv.add_child(has_cond)
			if g.has("condicao"):
				gv.add_child(ActionForms.condition_editor(g.condicao, ActionForms.ROLES_ITEM, model.checkpoint, _changed, ctx))
		ForgeCommon.section(gv, "Ações")
		if not g.has("acoes"):
			g.acoes = []
		_action_list(gv, g.acoes)
		v.add_child(panel)
	var add := HBoxContainer.new()
	var ob := OptionButton.new()
	for t in ItemSystem.TRIGGERS:
		ob.add_item(str(t))
	add.add_child(ob)
	add.add_child(Style.button("+ gatilho", func() -> void:
		model.add_trigger(str(ItemSystem.TRIGGERS[ob.selected]))
		_changed(), 30))
	v.add_child(add)


# ------------------------------------------------------------------ aba Regras

func _tab_rules(v: VBoxContainer) -> void:
	var r: Dictionary = model.def.get("regras", {})
	var ind := CheckBox.new()
	ind.text = "Indestrutível (nada no jogo o quebra)"
	ind.button_pressed = bool(r.get("indestrutivel", false))
	ind.toggled.connect(func(on: bool) -> void:
		model.checkpoint()
		if on:
			model.rules().indestrutivel = true
		else:
			model.rules().erase("indestrutivel")
		_touch())
	v.add_child(ind)
	ForgeCommon.section(v, "Vínculo: quem pode carregar")
	var vk: Dictionary = r.get("vinculo", {})
	var mode := "ninguem" if vk.is_empty() else ("entidade" if vk.has("entidade") else ("especie" if vk.has("especie") else ("linhagem" if vk.has("linhagem") else "tag")))
	ForgeCommon.row(v, "Restrito a", _options(["ninguem", "tag", "entidade", "especie", "linhagem"], mode, func(x: String) -> void:
		model.checkpoint()
		match x:
			"ninguem": model.rules().erase("vinculo")
			"tag": model.rules().vinculo = {"tag": "heroi"}
			"entidade": model.rules().vinculo = {"entidade": "base:entidade.jhon_black"}
			"especie": model.rules().vinculo = {"especie": Species.HUMANO}
			"linhagem": model.rules().vinculo = {"linhagem": ""}
		_changed(), {"ninguem": "qualquer um", "tag": "quem tem uma etiqueta", "entidade": "um personagem", "especie": "uma espécie", "linhagem": "uma linhagem (nome de família)"}))
	if mode == "especie":
		# Etapa 7 (ES-03): só quem é da espécie carrega.
		var sps := []
		var spn := {}
		for d in Forja.registry.list_by_origin("especie"):
			sps.append(str(d.id))
			spn[str(d.id)] = Forja.registry.label_with_origin(d)
		ForgeCommon.row(v, "Espécie", _options(sps, Species.id_of(str(vk.get("especie", ""))), func(x: String) -> void:
			model.checkpoint()
			model.rules().vinculo = {"especie": x}
			_touch(), spn))
	elif mode == "linhagem":
		var ll := LineEdit.new()
		ll.text = str(vk.get("linhagem", ""))
		ll.placeholder_text = "o nome de família (ex.: Vornakoth)"
		ll.text_submitted.connect(func(t: String) -> void:
			model.checkpoint()
			model.rules().vinculo = {"linhagem": t.strip_edges()}
			_touch())
		ForgeCommon.row(v, "Linhagem", ll)
		var ln := Style.label("Vale o sobrenome de quem carrega (quem nasce no universo herda o da família). Enter confirma.", 12, Style.TEXT_DIM)
		ln.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(ln)
	if mode == "tag":
		var tl := LineEdit.new()
		tl.text = str(vk.get("tag", ""))
		tl.text_submitted.connect(func(t: String) -> void:
			model.checkpoint()
			model.rules().vinculo = {"tag": t.strip_edges()}
			_touch())
		ForgeCommon.row(v, "Etiqueta", tl)
	elif mode == "entidade":
		var ents := []
		var names := {}
		for d in Forja.registry.list_by_origin("entidade"):
			ents.append(str(d.id))
			names[str(d.id)] = Forja.registry.label_with_origin(d)
		ForgeCommon.row(v, "Personagem", _options(ents, str(vk.get("entidade", "")), func(x: String) -> void:
			model.checkpoint()
			model.rules().vinculo = {"entidade": x}
			_touch(), names))
	if mode != "ninguem":
		ForgeCommon.row(v, "Com os outros", _options(ObjectModel.REJECT_MODES, str(r.get("rejeicao", "recusar")), func(x: String) -> void:
			model.checkpoint()
			model.rules().rejeicao = x
			_changed(), {"recusar": "não deixa pegar", "soltar": "escorrega da mão", "ferir": "fere quem segura"}))
		if str(r.get("rejeicao", "")) == "ferir":
			ForgeCommon.row(v, "Dano por segundo", _spin(float(r.get("dano_rejeicao", 20.0)), 0, 10000, 1, func(x: float) -> void:
				model.checkpoint()
				model.rules().dano_rejeicao = x))
	ForgeCommon.section(v, "Retorno ao dono")
	var ret := CheckBox.new()
	ret.text = "Volta sozinho para o dono quando fica no chão"
	ret.button_pressed = r.has("retorna_ao_dono")
	ret.toggled.connect(func(on: bool) -> void:
		model.checkpoint()
		if on:
			model.rules().retorna_ao_dono = 1.5
		else:
			model.rules().erase("retorna_ao_dono")
		_changed())
	v.add_child(ret)
	if r.has("retorna_ao_dono"):
		ForgeCommon.row(v, "Depois de (s)", _spin(float(r.retorna_ao_dono), 0.1, 600, 0.1, func(x: float) -> void:
			model.checkpoint()
			model.rules().retorna_ao_dono = x))
		_hint(v, "O dono é quem recebeu o item por entrega, ou o primeiro a pegá-lo.")
	ForgeCommon.section(v, "Ainda não disponível")
	_hint(v, "Objetos conscientes (personalidade, objetivos, fala), múltiplas formas e virar personagem jogável ainda não existem no motor — estão anotados em PROBLEMAS.md. Regeneração: use \"/s\" na integridade (aba Propriedades).")


# ------------------------------------------------------------------ aba JSON (especialista)

func _tab_json(v: VBoxContainer) -> void:
	_hint(v, "Os mesmos dados que as outras abas editam. Aplicar valida antes de trocar.")
	var te := TextEdit.new()
	te.custom_minimum_size.y = 420
	te.text = JSON.stringify(model.to_def(), "\t")
	v.add_child(te)
	v.add_child(Style.accent_button("Aplicar", func() -> void:
		var parsed: Variant = JSON.parse_string(te.text)
		if typeof(parsed) != TYPE_DICTIONARY:
			_status("JSON inválido: confira vírgulas e chaves.", Color(1, 0.45, 0.4))
			return
		model.checkpoint()
		model.def = parsed
		model._normalize()
		_rebuild()
		_status("Aplicado.", Color(0.55, 0.9, 0.6)), 34))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ajuda"):
		HelpCenter.open(self, "oficina_objetos")
	elif event is InputEventKey and event.pressed and (event as InputEventKey).ctrl_pressed:
		var k := event as InputEventKey
		if k.keycode == KEY_Z and model.undo():
			_rebuild()
		elif k.keycode == KEY_Y and model.redo():
			_rebuild()
		elif k.keycode == KEY_S:
			_save()
		elif k.keycode == KEY_D and model.selected >= 0:
			model.duplicate_piece(model.selected)
			_changed()
