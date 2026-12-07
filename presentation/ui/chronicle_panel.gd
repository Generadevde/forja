class_name ChroniclePanel
extends Control
## Crônica (tecla K, cap. 32, seção 32): a cronologia de cada personagem deste mundo — vitórias,
## derrotas, treinos, técnicas, poderes, itens, mestres, evoluções — e as versões anteriores para
## comparar com agora. Só leitura: tudo vem do que aconteceu de verdade (NpcLife + EvolutionSystem).

signal closed

var world: SimWorld
var selected: EntityState
var _list: ItemList
var _text: RichTextLabel
var _people: Array[EntityState] = []


static func open(parent: Node, p_world: SimWorld, p_focus: EntityState) -> ChroniclePanel:
	var p := ChroniclePanel.new()
	p.world = p_world
	p.selected = p_focus
	parent.add_child(p)
	return p


func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := Style.panel(14)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48
	panel.offset_right = -48
	panel.offset_top = 36
	panel.offset_bottom = -36
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(Style.title("Crônica", 22))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(pad)
	top.add_child(Style.button("Fechar (K / Esc)", close, 34))
	v.add_child(top)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(260, 0)
	_list.allow_search = false
	_list.item_selected.connect(func(i: int) -> void:
		selected = _people[i]
		_show())
	body.add_child(_list)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_text)
	for e in world.entities:
		if e.memory.has("item_uid") or "objeto" in e.tags:
			continue
		_people.append(e)
		_list.add_item("%s%s" % [e.nome, "  ●" if not e.life.is_empty() else ""])
		if e == selected:
			_list.select(_list.item_count - 1)
	if selected == null and not _people.is_empty():
		selected = _people[0]
		_list.select(0)
	_show()


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") or event.is_action_pressed("cronica"):
		get_viewport().set_input_as_handled()
		close()


func _show() -> void:
	var e := selected
	if e == null:
		_text.text = "Ninguém neste mundo."
		return
	var t := "[font_size=20][b]%s[/b][/font_size]\n" % e.nome
	var spec := NpcLife.spec_of(e)
	if not spec.is_empty():
		var goals := []
		for g in spec.get("objetivos", []):
			goals.append(str(g.get("tipo", "")).replace("_", " "))
		t += "[color=#a79fb0]Objetivos: %s[/color]\n" % ", ".join(goals)
		var act: Dictionary = e.life.get("atividade", {})
		if not act.is_empty():
			t += "[color=#a79fb0]Agora: %s%s[/color]\n" % [str(act.get("tipo", "")).replace("_", " "), (" (%s)" % act.atividade) if act.has("atividade") else ""]
		if not str(e.life.get("mestre", "")).is_empty():
			var md := world.registry.get_def(str(e.life.mestre))
			t += "[color=#a79fb0]Mestre: %s[/color]\n" % str(md.get("nome", e.life.mestre))
		t += "[color=#a79fb0]Conhece %d item(ns) e %d lugar(es) de treino[/color]\n" % [e.life.conhecido.itens.size(), e.life.conhecido.lugares.size()]
	t += "\n[b]Agora[/b]\n"
	for k in NpcLife.VERSION_KEYS:
		if e.props.has(k):
			t += "   %s: %s\n" % [k, PropertySet.fmt(e.props.num(k))]
	for pid in e.evo.get("maestria", {}):
		t += "   maestria de %s: %.1f\n" % [str(world.registry.get_def(str(pid)).get("nome", pid)), float(e.evo.maestria[pid])]
	var vs: Array = e.life.get("versoes", [])
	if not vs.is_empty():
		t += "\n[b]Comparado com versões anteriores[/b]\n"
		for i in range(maxi(0, vs.size() - 4), vs.size()):
			var diff := world.life.compare(e, i)
			var parts := []
			for k in diff:
				if absf(float(diff[k][1]) - float(diff[k][0])) >= 0.05:
					parts.append("%s %s→%s" % [k, PropertySet.fmt(float(diff[k][0])), PropertySet.fmt(float(diff[k][1]))])
			t += "   %.0fs (%s): %s\n" % [float(vs[i].t), str(vs[i].motivo), ", ".join(parts) if not parts.is_empty() else "igual"]
	# Crônica + histórico de evolução, juntos por tempo.
	var events: Array = []
	for c in e.life.get("cronica", []):
		events.append({"t": float(c.t), "txt": str(c.texto), "tipo": str(c.tipo)})
	for h in e.evo.get("hist", []):
		var desc := ""
		match str(h.get("tipo", "")):
			"propriedade": desc = "%s %s → %s (%s)" % [h.chave, h.get("de", ""), h.get("para", ""), h.get("motivo", "")]
			"maestria": desc = "maestria %s → %s" % [h.get("de", ""), h.get("para", "")]
			"aplicacao": desc = "descobriu a técnica %s" % h.get("para", h.chave)
			"poder": desc = "%s o poder %s" % [h.get("para", ""), str(world.registry.get_def(str(h.chave)).get("nome", h.chave))]
			"treino": desc = "treino %s: %s" % [h.chave, h.get("resumo", "")]
			"regra": desc = "regra: %s" % h.get("nome", h.chave)
			_: desc = str(h)
		if str(h.get("tipo", "")) == "treino" and str(h.get("resumo", "")).is_empty():
			continue
		events.append({"t": float(h.get("t", 0.0)), "txt": desc, "tipo": str(h.get("tipo", ""))})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t > b.t)
	t += "\n[b]Cronologia[/b] (mais recente primeiro)\n"
	if events.is_empty():
		t += "   [color=#a79fb0]Nada registrado ainda.[/color]\n"
	for ev in events.slice(0, 80):
		t += "   [color=#a79fb0]%.0fs[/color]  %s\n" % [ev.t, ev.txt]
	_text.text = t
	if not e.life.get("versoes", []).is_empty() or not events.is_empty():
		var f: Node = get_tree().root.get_node_or_null("Forja") if is_inside_tree() else null
		if f != null:
			f.call("tutorial_mark", "cronica_vista")
