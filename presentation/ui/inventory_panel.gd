class_name InventoryPanel
extends Control
## Inventário (tecla I): o que o personagem carrega — mãos, corpo, bolsa — e os recipientes ao
## alcance. Toda ação chama o ItemSystem (o mesmo que a IA usa): se for recusada, aparece o
## motivo em português e nada muda. Cabe em 1280×720 e 1366×768.

signal closed

var world: SimWorld
var actor: EntityState
var _list: ItemList
var _detail: RichTextLabel
var _actions: HFlowContainer
var _header: Label
var _msg: Label
var _rows: Array = []        # [{item: ItemInstance, cab: bool}]
var _sel: ItemInstance = null


static func open(parent: Node, p_world: SimWorld, p_actor: EntityState) -> InventoryPanel:
	var p := InventoryPanel.new()
	p.world = p_world
	p.actor = p_actor
	parent.add_child(p)
	return p


func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel := Style.panel(14)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48
	panel.offset_right = -48
	panel.offset_top = 36
	panel.offset_bottom = -36
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(Style.title("Inventário — %s" % actor.nome, 22))
	_header = Style.label("", 14, Style.TEXT_DIM)
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_header)
	top.add_child(Style.button("Fechar (I / Esc)", close, 34))
	v.add_child(top)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.split_offset = 40
	v.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(380, 0)
	_list.allow_search = false
	_list.item_selected.connect(_on_select)
	body.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.scroll_following = false
	right.add_child(_detail)
	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override("h_separation", 6)
	_actions.add_theme_constant_override("v_separation", 6)
	right.add_child(_actions)
	_msg = Style.label("", 14, Style.WARN)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_msg)
	refresh()


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") or event.is_action_pressed("inventario"):
		get_viewport().set_input_as_handled()
		close()


## Reconstrói a lista a partir do estado real (nunca de uma cópia).
func refresh() -> void:
	var items := world.items
	_rows.clear()
	_list.clear()
	var groups := [
		["Nas mãos", items.carried_by(actor).filter(func(x: ItemInstance) -> bool: return x.estado == "mao")],
		["No corpo", items.equipped(actor)],
		["Na bolsa", items.bag_items(actor)],
	]
	for c in items.containers_for(actor):
		var inside := items.contents(c)
		groups.append(["Dentro de %s%s" % [c.nome(), "" if c.portador == actor else " (no chão)"], inside])
	for g in groups:
		_add_header(str(g[0]), (g[1] as Array).size())
		for it in g[1]:
			var label := "   " + (it as ItemInstance).nome()
			if it.estado == "mao":
				label += "  — %s" % ("mão direita" if it.mao == "mao_d" else "mão esquerda")
			elif it.estado == "equipado":
				label += "  — " + ", ".join(it.regioes)
			_list.add_item(label)
			_rows.append({"item": it, "cab": false})
	var r := items.bag_rules(actor)
	var bag := items.bag_items(actor)
	var cap := ""
	match str(r.get("modo", "espacos")):
		"espacos", "dimensional": cap = "bolsa %d/%d espaços" % [bag.size(), int(r.get("espacos", 10))]
		"peso": cap = "bolsa por peso (máx. %.0f kg)" % float(r.get("peso_max", 20.0))
		"volume": cap = "bolsa por volume"
		"ilimitado": cap = "bolsa ilimitada"
		"nenhum": cap = "sem bolsa: só as mãos"
	_header.text = "carga %.1f / %.1f kg   •   %s" % [items.carried_mass(actor), ItemSystem.carry_limit(actor), cap]
	if _sel != null and _sel.estado in ["destruido", "consumido", "mundo"] and _sel.portador == null and not _visible(_sel):
		_sel = null
	_show(_sel)


func _visible(it: ItemInstance) -> bool:
	for row in _rows:
		if row.item == it:
			return true
	return false


func _add_header(text: String, n: int) -> void:
	var i := _list.add_item("%s (%d)" % [text, n])
	_list.set_item_selectable(i, false)
	_list.set_item_custom_fg_color(i, Style.ACCENT_2)
	_rows.append({"item": null, "cab": true})


func _on_select(i: int) -> void:
	if i < 0 or i >= _rows.size() or _rows[i].cab:
		return
	_sel = _rows[i].item
	_show(_sel)


func _show(it: ItemInstance) -> void:
	for c in _actions.get_children():
		c.queue_free()
	if it == null:
		_detail.text = "[color=#a79fb0]Escolha um item à esquerda.\n\nTeclas no jogo: [b]E[/b] pegar • [b]Z[/b] soltar • [b]T[/b] arremessar • [b]U[/b] usar • [b]I[/b] inventário.[/color]"
		return
	var t := "[font_size=20][b]%s[/b][/font_size]\n" % it.nome()
	t += "[color=#a79fb0]%s[/color]\n\n" % str(it.def.get("descricao", ""))
	t += "[b]Estado:[/b] %s   [b]Massa:[/b] %.2f kg" % [it.estado, world.items.total_mass(it)]
	if world.items.contents(it).size() > 0:
		t += " (com conteúdo)"
	t += "\n"
	if it.props.has("integridade"):
		t += "[b]Integridade:[/b] %s / %s\n" % [PropertySet.fmt(it.props.num("integridade")), PropertySet.fmt(it.props.max_value("integridade"))]
	for k in ["dano", "alcance", "resistencia"]:
		if it.props.has(k):
			t += "[b]%s:[/b] %s\n" % [k.capitalize(), PropertySet.fmt(it.props.num(k))]
	# Material e estado (Etapa 8): amassado, torto, rachado… e o que isso custa.
	var ml := world.items.sheet_lines(it)
	for li in ml.size():
		t += ("[b]%s[/b]\n" if li == 0 else "[color=#ffb86b]%s[/color]\n") % ml[li]
	var eq: Dictionary = it.def.get("equipavel", {})
	if not eq.is_empty():
		t += "[b]Equipa em:[/b] %s\n" % ", ".join(eq.get("regioes", []))
		for m in eq.get("modificadores", []):
			t += "   • %s %s %s\n" % [m.get("chave", ""), "×" if str(m.get("op", "")) == "multiplicar" else "+", PropertySet.fmt(float(m.get("valor", 0.0)))]
	if it.def.has("recipiente"):
		var rc: Dictionary = it.def.recipiente
		t += "[b]Recipiente:[/b] %d/%s espaços\n" % [world.items.contents(it).size(), str(rc.get("espacos", "∞"))]
	if not it.dono_def.is_empty():
		var od := world.registry.get_def(it.dono_def)
		t += "[b]Dono:[/b] %s\n" % str(od.get("nome", it.dono_def))
	if not it.historia.is_empty():
		t += "\n[b]História[/b]\n"
		for h in it.historia.slice(maxi(0, it.historia.size() - 8)):
			t += "   %.0fs — %s %s\n" % [float(h.get("t", 0.0)), str(h.get("evento", "")), str(h.get("quem", ""))]
	_detail.text = t
	var mine := it.portador == actor
	if mine:
		if not eq.is_empty():
			if it.estado == "equipado":
				_act("Desequipar", func() -> String: return world.items.unequip(actor, it))
			else:
				_act("Equipar", func() -> String: return world.items.equip(actor, it))
		if it.estado != "mao":
			_act("Para a mão", func() -> String: return world.items.hold(actor, it))
		if it.estado != "inventario":
			_act("Para a bolsa", func() -> String: return world.items.stow(actor, it))
		if it.def.has("ao_consumir"):
			_act("Usar", func() -> String: return world.items.consume(actor, it))
		for c in world.items.containers_for(actor):
			if c != it:
				var cc: ItemInstance = c
				_act("Guardar em %s" % cc.nome(), func() -> String: return world.items.store(actor, it, cc))
		var other := _nearest_person()
		if other != null:
			_act("Entregar a %s" % other.nome, func() -> String: return world.items.give(actor, it, other))
		_act("Soltar", func() -> String: return world.items.drop(actor, it))
	elif it.estado == "recipiente":
		_act("Retirar", func() -> String: return world.items.retrieve(actor, it))


func _nearest_person() -> EntityState:
	var best: EntityState = null
	var bd := 3.0
	for e in world.entities:
		if e == actor or not e.is_active() or "objeto" in e.tags:
			continue
		var d := e.position.distance_to(actor.position)
		if d < bd:
			bd = d
			best = e
	return best


func _act(text: String, f: Callable) -> void:
	var b := Style.button(text, func() -> void:
		var err: String = f.call()
		_msg.text = err if not err.is_empty() else ""
		_msg.add_theme_color_override("font_color", Style.WARN)
		refresh(), 34)
	_actions.add_child(b)
