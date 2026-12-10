class_name TalkPanel
extends Control
## Conversa (Etapa 4, VS-10/VS-11): falas prontas e escolhas. Fica na parte de baixo da tela; o
## mundo continua atrás, com o tempo 1:1 enquanto você conversa. O resultado de cada escolha sai do
## que a pessoa sente por você e de como ela é — as mesmas regras que valem entre os NPCs.

signal closed

var uw: UniverseWorld
var other := ""
var _opts: Array = []
var _sub := ""                        # opção aberta nas escolhas
var _left: VBoxContainer
var _log: VBoxContainer
var _log_sc: ScrollContainer
var _feel: Label
var _rel_box: Control


static func open(parent: Node, p_uw: UniverseWorld, iid: String) -> TalkPanel:
	var st := p_uw.talk_begin(iid)
	if not bool(st.ok):
		return null
	var p := TalkPanel.new()
	p.uw = p_uw
	p.other = iid
	p._opts = st.opcoes
	parent.add_child(p)
	p._line(str(st.abertura), Style.TEXT_DIM)
	return p


func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := Style.panel(12)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 400
	panel.offset_bottom = -20
	panel.anchor_top = 0.0
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	var sw := uw.session.social()
	top.add_child(Style.title("Conversa com %s" % sw.nome(other), 19))
	_feel = Style.label("", 13, Style.GOLD)
	_feel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feel.clip_text = true
	top.add_child(_feel)
	top.add_child(Style.button("Relações", _toggle_relations, 30))
	top.add_child(Style.button("Despedir-se (%s)" % Forja.key_of("pausar"), close, 30))
	v.add_child(top)
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size.x = 640
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(lsc)
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lsc.add_child(_left)
	_log_sc = ScrollContainer.new()
	_log_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(_log_sc)
	_log = VBoxContainer.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_sc.add_child(_log)
	_build()


func close() -> void:
	uw.talk_end()
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") or event.is_action_pressed("conversar"):
		get_viewport().set_input_as_handled()
		close()


func _process(_dt: float) -> void:
	# A pessoa caiu, foi embora ou a luta chegou: a conversa acaba.
	var e := uw.live_entity(other)
	if e == null or not e.is_active() or uw.player == null or not uw.player.is_active() or e.position.distance_to(uw.player.position) > 14.0:
		close()


func _line(t: String, c: Color = Style.TEXT, size: int = 14) -> void:
	if t.strip_edges().is_empty() or _log == null:
		return
	var l := Style.label(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.add_child(l)
	_scroll_end.call_deferred()


func _scroll_end() -> void:
	await get_tree().process_frame
	if is_instance_valid(_log_sc):
		_log_sc.scroll_vertical = int(_log_sc.get_v_scroll_bar().max_value)


func _build() -> void:
	for c in _left.get_children():
		c.queue_free()
	var sw := uw.session.social()
	var tie := ""
	for t in sw.ties(other, 14):
		if str(t.com) == uw.player_iid:
			tie = str(t.rotulo)
	var bits := []
	if not tie.is_empty():
		bits.append("%s você" % tie)
	if sw.talk.leader_of(other) == uw.player_iid:
		bits.append("segue você")
	var open_p: Array = sw.talk.promises(uw.player_iid).filter(func(p: Dictionary) -> bool: return str(p.para) == other or str(p.de) == other)
	if not open_p.is_empty():
		bits.append("%d promessa(s) em aberto" % open_p.size())
	_feel.text = "   " + " • ".join(bits)
	if not _sub.is_empty():
		var o: Dictionary = {}
		for x in _opts:
			if str(x.id) == _sub:
				o = x
		_left.add_child(Style.label(str(o.get("rotulo", "")) + ":", 13, Style.GOLD))
		for ch in o.get("escolhas", []):
			var cid := str(ch.id)
			var b := Style.button(str(ch.rotulo), func() -> void: _say(_sub, cid), 28)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			_left.add_child(b)
		_left.add_child(Style.button("← Outra coisa", func() -> void:
			_sub = ""
			_build(), 28))
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.add_child(grid)
	for o in _opts:
		var oid := str(o.id)
		var many: bool = not (o.escolhas as Array).is_empty()
		var need: bool = oid in ["perguntar_pessoa", "perguntar_item", "prometer", "contar", "presentear", "trair"]
		var b := Style.button(str(o.rotulo) + ("…" if need else ""), func() -> void:
			if need:
				_sub = oid
				_build()
			else:
				_say(oid, ""), 30)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		var motivo := str(o.get("motivo", ""))
		b.disabled = not motivo.is_empty() or (need and not many)
		if b.disabled:
			b.tooltip_text = motivo if not motivo.is_empty() else "Nada para escolher agora."
		grid.add_child(b)


func _say(opt: String, arg: String) -> void:
	var r := uw.talk_say(opt, arg)
	var sw := uw.session.social()
	if not bool(r.get("ok", false)):
		_line(str(r.get("resposta", "Não deu.")), Style.WARN, 13)
		return
	_line("Você: " + str(r.get("fala", "")), Style.GOLD)
	_line("%s: %s" % [sw.nome(other), str(r.get("resposta", ""))])
	_line(str(r.get("efeito", "")), Style.TEXT_DIM, 12)
	_opts = r.get("opcoes", _opts)
	_sub = ""
	_build()
	if _rel_box != null:
		_toggle_relations()
		_toggle_relations()


## A ficha de Relações da pessoa, por cima do registro da conversa.
func _toggle_relations() -> void:
	if _rel_box != null:
		_rel_box.queue_free()
		_rel_box = null
		_log_sc.visible = true
		return
	_log_sc.visible = false
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)
	_log_sc.get_parent().add_child(sc)
	_rel_box = sc
	RelationsView.fill(vb, uw.session.social(), other, false)
