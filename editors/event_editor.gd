extends Control
## Forja de Eventos — formulário (fundação da oficina das Fases 5–6). Campos para o que é
## simples (nome, escala, lugar, participantes, desfechos) e JSON validado para o que ainda
## não tem formulário próprio (ações, saídas, condições, consequências). A validação aponta
## referências quebradas antes de jogar. "Viver"/"Assistir" testam na hora sem salvar.

const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"

var model: EventModel
var ev_id := ""
var picker: OptionButton
var status: Label
var tabs: TabContainer
var problems: Label
var _ids: Array[String] = []
var _entities: Array[Dictionary] = []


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
	bar.add_child(Style.title("  Forja de Eventos", 22))
	picker = OptionButton.new()
	picker.custom_minimum_size.x = 240
	picker.fit_to_longest_item = false     # nome comprido não empurra a barra para fora de 1366 px
	picker.clip_text = true
	picker.item_selected.connect(func(i: int) -> void: _load(str(picker.get_item_metadata(i))))
	bar.add_child(picker)
	bar.add_child(Style.button("Novo", func() -> void: model = EventModel.blank("Acontecimento novo"); ev_id = str(model.def.id); _build()))
	bar.add_child(Style.accent_button("Salvar", _save))
	bar.add_child(Style.button("▶ Viver", func() -> void: Forja.goto(ARENA, {"evento": model.to_def()})))
	bar.add_child(Style.button("Assistir", func() -> void: Forja.goto(ARENA, {"evento": model.to_def(), "assistir": true})))
	bar.add_child(ForgeCommon.mode_selector(_build))
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "forja_eventos")))
	status = Style.label("", 14, Style.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	bar.add_child(status)
	ForgeCommon.back_button(bar, func() -> Dictionary: return {"evento_editado": ev_id})
	bar.add_child(Style.button("Menu", func() -> void: Forja.goto(MENU)))
	root.add_child(bar)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	problems = Style.label("", 13, Color(1, 0.5, 0.4))
	problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems.custom_minimum_size.y = 64
	root.add_child(problems)
	for e in Forja.registry.list("entidade"):
		_entities.append(e)
	for d in Forja.registry.list_by_origin("evento"):
		picker.add_item(Forja.registry.label_with_origin(d))
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))
	var start := str(Forja.nav.get("evento", ""))
	_load(start if not start.is_empty() else (_ids[0] if not _ids.is_empty() else ""))


func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	model = EventModel.from_def(d) if not d.is_empty() else EventModel.blank("Acontecimento novo")
	ev_id = str(model.def.id)
	picker.select(maxi(0, _ids.find(ev_id)))
	_build()


func _save() -> void:
	var probs := model.validate(Forja.registry)
	if not probs.is_empty():
		_status("Corrija antes de salvar: %s" % probs[0], Color(1, 0.45, 0.4))
		return
	var d := model.to_def()
	if Forja.registry.is_base(str(d.id)):
		d.copiado_de = d.id
		d.id = ForjaUUID.v4()
		d.nome = "%s (meu)" % d.nome
	var r := Forja.registry.save_def(d)
	if not r.ok:
		_status("Não salvou: %s" % r.erro, Color(1, 0.45, 0.4))
		return
	if not str(d.id) in _ids:
		picker.add_item(str(d.nome))
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))
	_load(str(d.id))
	_status("Salvo: %s. Aparece em Jogar → Acontecimentos." % d.nome, Color(0.55, 0.9, 0.6))


func _status(t: String, c: Color) -> void:
	status.text = t
	status.add_theme_color_override("font_color", c)


func _touch() -> void:
	var probs := model.validate(Forja.registry)
	problems.text = "✓ pronto para jogar" if probs.is_empty() else "%d problema(s). %s%s" % [probs.size(), HelpIndex.explain(probs[0]), ("\nOutros: " + " • ".join(probs.slice(1, 5))) if probs.size() > 1 else ""]
	problems.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6) if probs.is_empty() else Color(1, 0.5, 0.4))


# ------------------------------------------------------------------ montagem

func _build() -> void:
	var cur := tabs.current_tab
	for c in tabs.get_children():
		tabs.remove_child(c)
		c.queue_free()
	tabs.add_child(_page("Geral", _general))
	tabs.add_child(_page("Participantes", _participants))
	tabs.add_child(_page("Etapas", _stages))
	tabs.add_child(_page("Desfechos", _outcomes))
	if HelpIndex.mode() == "especialista":
		tabs.add_child(_page("JSON", _raw_json))
	tabs.current_tab = clampi(cur, 0, tabs.get_tab_count() - 1)
	_touch()


func _page(title: String, fill: Callable) -> Control:
	var s := ScrollContainer.new()
	s.name = title
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	fill.call(v)
	return s


func _line(text: String, cb: Callable) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_changed.connect(func(t: String) -> void: cb.call(t); _touch())
	return le


func _options(items: Array, current: String, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(str(it) if not str(it).is_empty() else "(nenhum)")
	ob.select(maxi(0, items.find(current)))
	ob.item_selected.connect(func(i: int) -> void: cb.call(items[i]); _touch())
	return ob


func _json_box(list_key: String, idx: int, field: String, value: Variant, h: float = 90.0) -> TextEdit:
	var te := TextEdit.new()
	te.text = EventModel.pretty(value)
	te.custom_minimum_size.y = h
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	te.focus_exited.connect(func() -> void:
		var err := model.set_json(list_key, idx, field, te.text)
		if not err.is_empty():
			_status("JSON de %s: %s" % [field, err], Color(1, 0.45, 0.4))
		_touch())
	return te


func _general(v: VBoxContainer) -> void:
	ForgeCommon.row(v, "Nome", _line(str(model.def.get("nome", "")), func(t: String) -> void: model.set_field("nome", t)), 200)
	var desc := TextEdit.new()
	desc.text = str(model.def.get("descricao", ""))
	desc.custom_minimum_size.y = 70
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.text_changed.connect(func() -> void: model.set_field("descricao", desc.text))
	ForgeCommon.row(v, "Descrição", desc, 200)
	ForgeCommon.row(v, "Escala", _options(EventModel.SCALES, str(model.def.get("escala", "local")), func(x: Variant) -> void: model.set_field("escala", x)), 200)
	var dur := SpinBox.new()
	dur.min_value = -1
	dur.max_value = 36000
	dur.value = float(model.def.get("duracao", -1))
	dur.value_changed.connect(func(x: float) -> void: model.set_field("duracao", x); _touch())
	ForgeCommon.row(v, "Duração (s, -1 = sem limite)", dur, 200)
	ForgeCommon.row(v, "Quando o tempo acaba", _options(model.outcome_ids(), str(model.def.get("desfecho_tempo", "")), func(x: Variant) -> void: model.set_field("desfecho_tempo", x)), 200)
	ForgeCommon.row(v, "Começa pela etapa", _options(model.stage_ids(), str((model.def.get("inicio", [""]) as Array).front() if not (model.def.get("inicio", []) as Array).is_empty() else ""), func(x: Variant) -> void: model.set_field("inicio", [x])), 200)
	var loc: Dictionary = model.def.get("local", {})
	ForgeCommon.row(v, "Lugar", _line(str(loc.get("nome", "")), func(t: String) -> void: model.set_sub("local", "nome", t)), 200)
	var biomes: Array = ProcLibrary.shared().section("biomas").keys()
	biomes.sort()
	ForgeCommon.row(v, "Cenário (bioma)", _options(biomes, str(loc.get("bioma", "cidade")), func(x: Variant) -> void: model.set_sub("local", "bioma", x)), 200)
	ForgeCommon.row(v, "Gatilho", _options(EventDirector.TRIGGERS, str(model.def.get("gatilho", {}).get("tipo", "manual")), func(x: Variant) -> void: model.set_sub("gatilho", "tipo", x)), 200)
	var hint := Style.label("Gatilhos automáticos (tempo, data, chegada, morte…) são observados durante as partidas; \"manual\" só começa por Jogar → Acontecimentos ou F6.", 12, Style.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)


func _participants(v: VBoxContainer) -> void:
	var ent_ids: Array = _entities.map(func(e: Dictionary) -> String: return str(e.id))
	for i in (model.def.participantes as Array).size():
		var p: Dictionary = model.def.participantes[i]
		var idx := i
		var box := Style.panel(8)
		var col := VBoxContainer.new()
		box.add_child(col)
		var r1 := HBoxContainer.new()
		r1.add_child(Style.label("Papel", 13, Style.TEXT_DIM))
		r1.add_child(_line(str(p.get("papel", "")), func(t: String) -> void: model.set_item("participantes", idx, "papel", t)))
		var ent := OptionButton.new()
		var spec: Variant = p.get("entidade", "")
		if typeof(spec) == TYPE_DICTIONARY:
			ent.add_item("(gerado: %s)" % spec.get("nome", "?"))
			ent.disabled = true
		else:
			for e in _entities:
				ent.add_item(str(e.nome))
			ent.select(maxi(0, ent_ids.find(str(spec))))
			ent.item_selected.connect(func(j: int) -> void: model.set_item("participantes", idx, "entidade", ent_ids[j]); _touch())
		r1.add_child(ent)
		col.add_child(r1)
		var r2 := HBoxContainer.new()
		for f in [["equipe", 0, 9], ["quantidade", 1, 50]]:
			r2.add_child(Style.label(str(f[0]), 13, Style.TEXT_DIM))
			var sp := SpinBox.new()
			sp.min_value = f[1]
			sp.max_value = f[2]
			sp.value = float(p.get(f[0], 1 if f[0] == "quantidade" else 0))
			var key: String = f[0]
			sp.value_changed.connect(func(x: float) -> void: model.set_item("participantes", idx, key, int(x)); _touch())
			r2.add_child(sp)
		r2.add_child(Style.label("surge", 13, Style.TEXT_DIM))
		r2.add_child(_options(["inicio", "depois"], str(p.get("surgir", "inicio")), func(x: Variant) -> void: model.set_item("participantes", idx, "surgir", x)))
		r2.add_child(Style.label("age", 13, Style.TEXT_DIM))
		r2.add_child(_options(EventDirector.BEHAVIORS, str(p.get("comportamento", "")), func(x: Variant) -> void: model.set_item("participantes", idx, "comportamento", x if not str(x).is_empty() else null)))
		r2.add_child(Style.button("×", func() -> void: model.remove_at("participantes", idx); _build(), 30))
		col.add_child(r2)
		var r3 := HBoxContainer.new()
		r3.add_child(Style.label("posição (JSON)", 12, Style.TEXT_DIM))
		var pos := LineEdit.new()
		pos.text = JSON.stringify(p.get("posicao", {"tipo": "aleatorio"}))
		pos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pos.text_submitted.connect(func(t: String) -> void:
			var j: Variant = JSON.parse_string(t)
			if typeof(j) == TYPE_DICTIONARY:
				model.set_item("participantes", idx, "posicao", j)
			_touch())
		r3.add_child(pos)
		col.add_child(r3)
		v.add_child(box)
	v.add_child(Style.button("+ participante", func() -> void: model.add_participant(); _build(), 34))
	var hint := Style.label("Papéis repetidos formam um grupo (ex.: vários \"herois\"). Posições: %s." % ", ".join(PackedStringArray(EventDirector.POSITIONS)), 12, Style.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)


func _stages(v: VBoxContainer) -> void:
	v.add_child(_vocab_row("Ações (passe o mouse; clique copia um exemplo):", "acoes"))
	v.add_child(_vocab_row("Condições:", "condicoes"))
	if HelpIndex.mode() == "simples":
		var note := Style.label("Modo simples: as etapas aparecem resumidas. Para mudar ações e saídas, use o modo avançado (os dados são os mesmos).", 13, Style.TEXT_DIM)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(note)
		for s0 in model.def.etapas:
			var acts := (s0.get("acoes", []) as Array).map(func(a: Dictionary) -> String: return str(a.get("acao", "?")))
			var exits := (s0.get("saidas", []) as Array).map(func(x: Dictionary) -> String: return str(x.get("para", x.get("desfecho", "?"))))
			v.add_child(Style.label("• %s — faz: %s%s" % [s0.get("nome", s0.get("id", "?")), ", ".join(PackedStringArray(acts)) if not acts.is_empty() else "nada", ("; depois vai para: " + ", ".join(PackedStringArray(exits))) if not exits.is_empty() else ""], 14))
		return
	for i in (model.def.etapas as Array).size():
		var s: Dictionary = model.def.etapas[i]
		var idx := i
		var box := Style.panel(8)
		var col := VBoxContainer.new()
		box.add_child(col)
		var h := HBoxContainer.new()
		h.add_child(Style.label("Etapa %s" % s.get("id", "?"), 15))
		h.add_child(_line(str(s.get("nome", "")), func(t: String) -> void: model.set_item("etapas", idx, "nome", t)))
		var sid := str(s.get("id", ""))
		h.add_child(Style.button("Remover", func() -> void: model.remove_stage(sid); _build(), 30))
		col.add_child(h)
		col.add_child(Style.label("Ações ao entrar (JSON)", 12, Style.TEXT_DIM))
		col.add_child(_json_box("etapas", idx, "acoes", s.get("acoes", []), 110))
		col.add_child(Style.label("Saídas: [{\"quando\": condição, \"para\": etapa}] ou {\"desfecho\": id}", 12, Style.TEXT_DIM))
		col.add_child(_json_box("etapas", idx, "saidas", s.get("saidas", []), 80))
		v.add_child(box)
	var add := LineEdit.new()
	add.placeholder_text = "nova etapa (nome) + Enter"
	add.text_submitted.connect(func(t: String) -> void:
		if model.add_stage(t):
			_build())
	v.add_child(add)


func _outcomes(v: VBoxContainer) -> void:
	for i in (model.def.desfechos as Array).size():
		var o: Dictionary = model.def.desfechos[i]
		var idx := i
		var box := Style.panel(8)
		var col := VBoxContainer.new()
		box.add_child(col)
		var h := HBoxContainer.new()
		h.add_child(Style.label("Desfecho %s" % o.get("id", "?"), 15))
		h.add_child(_line(str(o.get("nome", "")), func(t: String) -> void: model.set_item("desfechos", idx, "nome", t)))
		h.add_child(_options(EventModel.RESULTS, str(o.get("resultado_jogador", "concluido")), func(x: Variant) -> void: model.set_item("desfechos", idx, "resultado_jogador", x)))
		h.add_child(Style.button("×", func() -> void: model.remove_at("desfechos", idx); _build(), 30))
		col.add_child(h)
		col.add_child(_line(str(o.get("texto", "")), func(t: String) -> void: model.set_item("desfechos", idx, "texto", t)))
		if HelpIndex.mode() != "simples":
			col.add_child(Style.label("Acontece quando (condição JSON; vazio = só por tempo ou por ação 'encerrar')", 12, Style.TEXT_DIM))
			col.add_child(_json_box("desfechos", idx, "quando", o.get("quando", null), 60))
			col.add_child(Style.label("Consequências permanentes (JSON): destruir_local, variavel, relacao, transformacao, desaparecimento, lei, evento_seguinte, avancar_dias", 12, Style.TEXT_DIM))
			col.add_child(_json_box("desfechos", idx, "consequencias", o.get("consequencias", []), 70))
		v.add_child(box)
	var add := LineEdit.new()
	add.placeholder_text = "novo desfecho (nome) + Enter"
	add.text_submitted.connect(func(t: String) -> void:
		if model.add_outcome(t):
			_build())
	v.add_child(add)


## Vocabulário com explicação ao passar o mouse; clicar copia um exemplo pronto.
func _vocab_row(title: String, kind: String) -> Control:
	var box := VBoxContainer.new()
	box.add_child(Style.label(title, 12, Style.TEXT_DIM))
	var flow := HFlowContainer.new()
	var docs: Dictionary = HelpIndex.data().get(kind, {})
	for k in docs:
		var b := Button.new()
		b.text = str(k)
		b.flat = true
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "%s\n\nExemplo:\n%s" % [docs[k].texto, JSON.stringify(docs[k].exemplo)]
		var ex: Variant = docs[k].exemplo
		b.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(JSON.stringify(ex))
			_status("Exemplo de '%s' copiado — cole dentro da lista de ações/saídas." % k, Color(0.55, 0.9, 0.6)))
		flow.add_child(b)
	box.add_child(flow)
	return box


func _raw_json(v: VBoxContainer) -> void:
	var te := TextEdit.new()
	te.text = JSON.stringify(model.to_def(), "  ")
	te.custom_minimum_size.y = 460
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(te)
	v.add_child(Style.button("Aplicar este JSON", func() -> void:
		var j := JSON.new()
		if j.parse(te.text) != OK or typeof(j.data) != TYPE_DICTIONARY:
			_status("JSON inválido na linha %d: %s" % [j.get_error_line(), j.get_error_message()], Color(1, 0.45, 0.4))
			return
		model = EventModel.from_def(j.data)
		_build(), 34))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F1:
		HelpCenter.open(self, "forja_eventos")
