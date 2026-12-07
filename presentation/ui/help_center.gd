class_name HelpCenter
extends Control
## Central de ajuda (F1): busca por nome e finalidade em tudo que a FORJA sabe fazer,
## abre já no assunto da tela e do elemento selecionado. Exemplos podem ser copiados
## ou abertos no editor. Tudo vem dos dados (HelpIndex) — offline.

var screen_id := ""
var focus_id := ""
var _search: LineEdit
var _list: ItemList
var _detail: RichTextLabel
var _results: Array[Dictionary] = []
var _current: Dictionary = {}
var _open_btn: Button
var _copy_btn: Button


## Abre a ajuda por cima da tela atual. Fecha com Esc, F1 ou o botão.
static func open(parent: Node, p_screen: String, p_focus: String = "") -> HelpCenter:
	for c in parent.get_children():
		if c is HelpCenter:
			c.queue_free()
	var h := HelpCenter.new()
	h.screen_id = p_screen
	h.focus_id = p_focus
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	layer.add_child(h)
	return h


func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := Style.panel(14)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 40
	panel.offset_bottom = -40
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(Style.title("Ajuda da FORJA", 22))
	_search = LineEdit.new()
	_search.placeholder_text = "busque por nome ou finalidade: \"empurrar\", \"voltar no tempo\", \"congelar\", \"chefe\"…"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t: String) -> void: _run())
	top.add_child(_search)
	top.add_child(Style.button("Fechar (Esc)", _close, 36))
	v.add_child(top)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size.x = 380
	_list.item_selected.connect(func(i: int) -> void: _show(_results[i]))
	body.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.selection_enabled = true
	right.add_child(_detail)
	var actions := HBoxContainer.new()
	_copy_btn = Style.button("Copiar exemplo", _copy, 34)
	_open_btn = Style.button("Abrir exemplo no editor de grafo", _open_example, 34)
	actions.add_child(_copy_btn)
	actions.add_child(_open_btn)
	right.add_child(actions)
	body.add_child(right)
	_run()
	var scr := HelpIndex.screen(screen_id)
	if not focus_id.is_empty() and not HelpIndex.find(focus_id, _reg()).is_empty():
		_show(HelpIndex.find(focus_id, _reg()))
	elif not scr.is_empty():
		_show({"id": "tela:" + screen_id, "titulo": scr.titulo, "grupo": "Esta tela", "texto": scr.texto})
	_search.grab_focus()


func _reg() -> ContentRegistry:
	var f: Node = get_tree().root.get_node_or_null("Forja")
	return f.registry if f != null else null


func _run() -> void:
	_results = HelpIndex.search(_search.text, _reg(), 60)
	_list.clear()
	for e in _results:
		_list.add_item("%s   ·  %s" % [e.titulo, e.grupo])


func _show(e: Dictionary) -> void:
	_current = e
	var t := "[font_size=22][b]%s[/b][/font_size]\n[color=#a99]%s[/color]\n\n%s" % [e.get("titulo", ""), e.get("grupo", ""), str(e.get("texto", "")).replace("[", "[lb]")]
	if e.has("exemplo"):
		t += "\n\n[b]Exemplo[/b] (copie e cole no campo da etapa/desfecho):\n[code]%s[/code]" % JSON.stringify(e.exemplo, "  ").replace("[", "[lb]")
	var used: Array = e.get("exemplos_grafos", [])
	if not used.is_empty():
		var reg := _reg()
		var names := PackedStringArray()
		for gid in used.slice(0, 6):
			names.append(str(reg.get_def(str(gid)).get("nome", gid)) if reg != null else str(gid))
		t += "\n\n[b]Usado em[/b]: %s" % ", ".join(names)
	_detail.text = t
	_copy_btn.disabled = not e.has("exemplo")
	_open_btn.disabled = used.is_empty()


func _copy() -> void:
	if _current.has("exemplo"):
		DisplayServer.clipboard_set(JSON.stringify(_current.exemplo))


func _open_example() -> void:
	var used: Array = _current.get("exemplos_grafos", [])
	if not used.is_empty():
		var f: Node = get_tree().root.get_node_or_null("Forja")
		if f != null:
			f.goto("res://scenes/editor_grafo.tscn", {"grafo": str(used[0])})


func _close() -> void:
	get_parent().queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.keycode == KEY_F1):
		get_viewport().set_input_as_handled()
		_close()
