extends Control
## Regras do universo: leis gerais, propriedades padrão por tipo de corpo e estados
## (queimando, congelado…). Conteúdo base é somente leitura: salvar cria uma cópia sua.
## "Usar nas partidas" escolhe qual universo as arenas e acontecimentos usam.

const MENU := "res://scenes/main_menu.tscn"

var model: UniverseModel
var uni_id := ""
var section := "regras"
var sel_state := ""
var picker: OptionButton
var status: Label
var content: VBoxContainer
var problems: Label
var use_box: CheckBox
var _ids: Array[String] = []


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
	bar.custom_minimum_size.y = 52
	bar.add_child(Style.title("  Regras do universo", 22))
	picker = OptionButton.new()
	picker.custom_minimum_size.x = 240
	picker.item_selected.connect(func(i: int) -> void: _load(str(picker.get_item_metadata(i))))
	bar.add_child(picker)
	use_box = CheckBox.new()
	use_box.text = "Usar nas partidas"
	use_box.toggled.connect(_on_use)
	bar.add_child(use_box)
	bar.add_child(Style.accent_button("Salvar", _save))
	status = Style.label("", 14, Style.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	bar.add_child(status)
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "regras_universo", ("estado:" + sel_state) if section == "estados" and not sel_state.is_empty() else "")))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(MENU)))
	root.add_child(bar)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 220
	for s in [["regras", "Leis gerais"], ["propriedades", "Propriedades padrão"], ["estados", "Estados"]]:
		nav.add_child(Style.button(s[1], func() -> void: section = s[0]; _build()))
	problems = Style.label("", 13, Color(1, 0.5, 0.4))
	problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems.custom_minimum_size.x = 210
	nav.add_child(problems)
	split.add_child(nav)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	split.add_child(scroll)
	for u in Forja.registry.list("universo"):
		picker.add_item("%s%s" % [u.nome, "  (exemplo)" if Forja.registry.is_base(u.id) else ""])
		picker.set_item_metadata(picker.item_count - 1, u.id)
		_ids.append(str(u.id))
	_load(str(Forja.settings.get("universo_ativo", "base:universo.exemplos")))


func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:universo.exemplos")
	uni_id = str(d.id)
	model = UniverseModel.from_def(d)
	picker.select(maxi(0, _ids.find(uni_id)))
	use_box.set_pressed_no_signal(str(Forja.settings.get("universo_ativo", "base:universo.exemplos")) == uni_id)
	_build()


func _on_use(on: bool) -> void:
	Forja.settings["universo_ativo"] = uni_id if on else "base:universo.exemplos"
	Forja.save_settings()
	_status("Partidas usarão: %s" % Forja.registry.get_raw(str(Forja.settings.universo_ativo)).get("nome", "?"), Color(0.55, 0.9, 0.6))


func _save() -> void:
	var d := model.to_def()
	var probs := model.validate()
	if not probs.is_empty():
		_status("Corrija antes de salvar: %s" % probs[0], Color(1, 0.45, 0.4))
		return
	if Forja.registry.is_base(str(d.id)):
		d.copiado_de = d.id
		d.id = ForjaUUID.v4()
		d.nome = "%s (meu)" % d.nome
	var r := Forja.registry.save_def(d)
	if not r.ok:
		_status("Não salvou: %s" % r.erro, Color(1, 0.45, 0.4))
		return
	if picker.get_item_metadata(picker.selected) != d.id:
		picker.add_item(str(d.nome))
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))
	_load(str(d.id))
	_status("Salvo: %s. Marque \"Usar nas partidas\" para jogar com ele." % d.nome, Color(0.55, 0.9, 0.6))


func _status(t: String, c: Color) -> void:
	status.text = t
	status.add_theme_color_override("font_color", c)


func _touch() -> void:
	var probs := model.validate()
	problems.text = "✓ regras consistentes" if probs.is_empty() else "\n".join((probs.slice(0, 6) as Array).map(func(p: String) -> String: return HelpIndex.explain(p)))
	problems.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6) if probs.is_empty() else Color(1, 0.5, 0.4))


func _num(value: float, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.allow_greater = true
	s.allow_lesser = true
	s.value = value
	s.custom_minimum_size.x = 110
	s.value_changed.connect(func(v: float) -> void: cb.call(v); _touch())
	return s


# ------------------------------------------------------------------ seções

func _build() -> void:
	for c in content.get_children():
		c.queue_free()
	match section:
		"regras":
			content.add_child(Style.title("Leis gerais", 20))
			for r in UniverseModel.RULES:
				var path := str(r.caminho)
				ForgeCommon.row(content, str(r.rotulo), _num(float(model.get_rule(path, 0.0)), float(r.min), float(r.max), 0.01,
					func(v: float) -> void: model.set_rule(path, v)), 360)
		"propriedades":
			content.add_child(Style.title("Propriedades padrão", 20))
			var hint := Style.label("Valor inicial, mínimo e máximo de cada propriedade quando um corpo é criado. Poderes e personagens podem sobrescrever.", 13, Style.TEXT_DIM)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(hint)
			for preset in model.presets():
				content.add_child(Style.label("Corpo: %s" % preset, 16))
				for k in model.def.propriedades_padrao[preset]:
					var pd := model.prop(preset, k)
					var h := HBoxContainer.new()
					var l := Style.label(str(pd.get("rotulo", k)), 13, Style.TEXT_DIM)
					l.custom_minimum_size.x = 200
					h.add_child(l)
					for f in ["base", "min", "max"]:
						if f == "max" and pd.has("max_de"):
							h.add_child(Style.label("máx = %s" % pd.max_de, 12, Style.TEXT_DIM))
							continue
						h.add_child(Style.label(f, 12, Style.TEXT_DIM))
						var field := str(f)
						var pre := str(preset)
						var key := str(k)
						h.add_child(_num(float(pd.get(f, 0.0)), -1e6, 1e6, 0.01, func(v: float) -> void: model.set_prop_field(pre, key, field, v)))
					content.add_child(h)
		"estados":
			_build_states()
	_touch()


func _build_states() -> void:
	content.add_child(Style.title("Estados", 20))
	var top := HBoxContainer.new()
	for sid in model.state_ids():
		var s := model.state(sid)
		var b := Style.button(str(s.get("rotulo", sid)), func() -> void: sel_state = sid; _build(), 32)
		b.add_theme_color_override("font_color", Color.html(str(s.get("cor", "#ffffff"))))
		top.add_child(b)
	var flow := HFlowContainer.new()
	for c in top.get_children():
		top.remove_child(c)
		flow.add_child(c)
	content.add_child(flow)
	var add := LineEdit.new()
	add.placeholder_text = "novo estado (nome) + Enter"
	add.text_submitted.connect(func(t: String) -> void:
		var id := model.add_state(t)
		if not id.is_empty():
			sel_state = id
		_build())
	content.add_child(add)
	if sel_state.is_empty() or model.state(sel_state).is_empty():
		var ids := model.state_ids()
		sel_state = str(ids[0]) if not ids.is_empty() else ""
	if sel_state.is_empty():
		return
	var s := model.state(sel_state)
	var id := sel_state
	content.add_child(Style.label("Estado: %s" % id, 17))
	var name := LineEdit.new()
	name.text = str(s.get("rotulo", id))
	name.text_changed.connect(func(t: String) -> void: model.set_state_field(id, "rotulo", t))
	ForgeCommon.row(content, "Nome", name, 200)
	ForgeCommon.row(content, "Cor", ForgeCommon.color_button(Color.html(str(s.get("cor", "#ffffff"))), func(c: Color) -> void: model.set_state_field(id, "cor", "#" + c.to_html(false))), 200)
	ForgeCommon.row(content, "Duração padrão (s)", _num(float(s.get("duracao_padrao", 4.0)), 0.05, 3600, 0.05, func(v: float) -> void: model.set_state_field(id, "duracao_padrao", v)), 200)
	ForgeCommon.row(content, "Pilhas máximas", _num(float(s.get("max_pilhas", 1)), 1, 99, 1, func(v: float) -> void: model.set_state_field(id, "max_pilhas", int(v))), 200)
	var dps: Dictionary = s.get("dano_por_segundo", {})
	var dv := [float(dps.get("valor", 0.0)), str(dps.get("tipo", id)), float(dps.get("penetracao", 0.0))]
	ForgeCommon.row(content, "Dano por segundo", _num(dv[0], 0, 1e6, 0.5, func(v: float) -> void: dv[0] = v; model.set_dps(id, dv[0], dv[1], dv[2])), 200)
	ForgeCommon.row(content, "Ignora resistência (0–1)", _num(dv[2], 0, 1, 0.05, func(v: float) -> void: dv[2] = v; model.set_dps(id, dv[0], dv[1], dv[2])), 200)
	var blocks := HBoxContainer.new()
	for b in UniverseModel.BLOCKS:
		var cb := CheckBox.new()
		cb.text = "impede %s" % b
		cb.button_pressed = b in s.get("impede", [])
		cb.toggled.connect(func(on: bool) -> void: model.toggle_list(id, "impede", b, on); _touch())
		blocks.add_child(cb)
	content.add_child(blocks)
	content.add_child(Style.label("Cancela (ao ser aplicado, remove):", 13, Style.TEXT_DIM))
	var canc := HFlowContainer.new()
	for other in model.state_ids():
		if other == id:
			continue
		var cb2 := CheckBox.new()
		cb2.text = str(other)
		cb2.button_pressed = other in s.get("cancela", [])
		cb2.toggled.connect(func(on: bool) -> void: model.toggle_list(id, "cancela", str(other), on); _touch())
		canc.add_child(cb2)
	content.add_child(canc)
	var stack := HBoxContainer.new()
	stack.add_child(Style.label("Ao atingir", 13, Style.TEXT_DIM))
	var cur_stack: Dictionary = s.get("ao_atingir_pilhas", {})
	var n_val := int(cur_stack.keys()[0]) if not cur_stack.is_empty() else 0
	var target_ob := OptionButton.new()
	target_ob.add_item("(nada)")
	var targets: Array = [""]
	for other in model.state_ids():
		if other != id:
			target_ob.add_item(str(other))
			targets.append(str(other))
	target_ob.select(maxi(0, targets.find(str(cur_stack.values()[0]) if not cur_stack.is_empty() else "")))
	var pil := [maxi(2, n_val)]
	var apply_stack := func() -> void:
		var t: String = targets[target_ob.selected]
		model.set_state_field(id, "ao_atingir_pilhas", {str(pil[0]): t} if not t.is_empty() else {})
		_touch()
	stack.add_child(_num(float(pil[0]), 2, 99, 1, func(v: float) -> void: pil[0] = int(v); apply_stack.call()))
	stack.add_child(Style.label("pilhas, vira", 13, Style.TEXT_DIM))
	target_ob.item_selected.connect(func(_i: int) -> void: apply_stack.call())
	stack.add_child(target_ob)
	content.add_child(stack)
	content.add_child(Style.label("Modificadores enquanto dura:", 13, Style.TEXT_DIM))
	var props: Array = model.known_props().keys()
	props.sort()
	var mods: Array = s.get("modificadores", [])
	for i in mods.size():
		var m: Dictionary = mods[i]
		var h := HBoxContainer.new()
		var kob := OptionButton.new()
		for p in props:
			kob.add_item(str(p))
		kob.select(maxi(0, props.find(str(m.get("chave", "")))))
		kob.item_selected.connect(func(j: int) -> void: m.chave = props[j]; _touch())
		h.add_child(kob)
		var oob := OptionButton.new()
		for o in PropertySet.OPS:
			oob.add_item(o)
		oob.select(maxi(0, PropertySet.OPS.find(str(m.get("op", "multiplicar")))))
		oob.item_selected.connect(func(j: int) -> void: m.op = PropertySet.OPS[j]; _touch())
		h.add_child(oob)
		h.add_child(_num(float(m.get("valor", 1.0)), -1e6, 1e6, 0.01, func(v: float) -> void: m.valor = v))
		var idx := i
		h.add_child(Style.button("×", func() -> void: model.remove_modifier(id, idx); _build(), 30))
		content.add_child(h)
	content.add_child(Style.button("+ modificador", func() -> void: model.add_modifier(id, "velocidade", "multiplicar", 0.8); _build(), 32))
	content.add_child(Style.button("Remover este estado", func() -> void: model.remove_state(id); sel_state = ""; _build(), 32))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F1:
		HelpCenter.open(self, "regras_universo", ("estado:" + sel_state) if section == "estados" and not sel_state.is_empty() else "")
