extends Control
## Editor de grafo avançado (Fase 2): nós e portas sobre o MESMO JSON da Forja de Poderes.
## Paleta por família (duplo clique adiciona) • arrastar liga portas compatíveis • Delete remove
## • inspetor edita parâmetros e valores fixos ("@nome" usa um parâmetro do grafo)
## • erros e avisos do compilador aparecem no próprio nó • bancada roda o grafo num mundo
## de teste e mostra o trace passo a passo, destacando o nó executado.
## Conteúdo base é somente leitura: salvar cria uma cópia sua.

const MENU := "res://scenes/main_menu.tscn"
const TYPES := ["fluxo", "numero", "booleano", "vetor", "posicao", "entidade", "conjunto", "massa", "conjunto_massas", "texto", "qualquer"]
const TYPE_COLORS := {
	"fluxo": Color(1, 1, 1), "numero": Color(0.45, 0.75, 1.0), "booleano": Color(1.0, 0.55, 0.3),
	"vetor": Color(0.7, 0.5, 1.0), "posicao": Color(0.85, 0.6, 1.0), "entidade": Color(0.4, 0.95, 0.55),
	"conjunto": Color(0.3, 0.8, 0.45), "massa": Color(1.0, 0.3, 0.35), "conjunto_massas": Color(0.9, 0.25, 0.5),
	"texto": Color(0.9, 0.9, 0.6), "qualquer": Color(0.7, 0.7, 0.7)}

var model: GraphModel
var graph_id := ""
var dirty := false
var ge: GraphEdit
var palette: Tree
var palette_search: LineEdit
var inspector: VBoxContainer
var picker: OptionButton
var status: Label
var trace_list: ItemList
var bench_report: Label
var hold_spin: SpinBox
var bench: GraphBench
var selected := ""
var trace_node := ""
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
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	root.add_child(_top_bar())
	var mid := HSplitContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	mid.add_child(_palette_panel())
	var center := HSplitContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(center)
	ge = GraphEdit.new()
	ge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ge.right_disconnects = true
	ge.minimap_enabled = true
	ge.show_arrange_button = false
	ge.connection_request.connect(_on_connect)
	ge.disconnection_request.connect(_on_disconnect)
	ge.delete_nodes_request.connect(_on_delete)
	ge.node_selected.connect(func(n: Node) -> void: _select(str(n.name)))
	ge.node_deselected.connect(func(_n: Node) -> void: _select(""))
	ge.end_node_move.connect(_on_moved)
	for a in TYPES:
		for b in TYPES:
			if (a == "fluxo") == (b == "fluxo") and (a == "fluxo" or NodeCatalog.can_connect(a, b)):
				ge.add_valid_connection_type(TYPES.find(a), TYPES.find(b))
	center.add_child(ge)
	var insp_scroll := ScrollContainer.new()
	insp_scroll.custom_minimum_size.x = 320
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspector = VBoxContainer.new()
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_scroll.add_child(inspector)
	center.add_child(insp_scroll)
	root.add_child(_bench_panel())
	bench = GraphBench.new(Forja.registry)
	var start := str(Forja.nav.get("grafo", Forja.session.get("ultimo_grafo", "base:grafo.estado_projetil")))
	_fill_picker()
	_load(start)


func _exit_tree() -> void:
	if bench != null:
		bench.dispose()


# ------------------------------------------------------------------ montagem

func _top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 52
	bar.add_child(Style.title("  Editor de grafo", 22))
	picker = OptionButton.new()
	picker.custom_minimum_size.x = 260
	picker.item_selected.connect(func(i: int) -> void: _load(str(picker.get_item_metadata(i))))
	bar.add_child(picker)
	bar.add_child(Style.button("Novo", _new_graph))
	bar.add_child(Style.button("Desfazer", func() -> void: if model.undo(): _changed()))
	bar.add_child(Style.button("Refazer", func() -> void: if model.redo(): _changed()))
	bar.add_child(Style.button("Organizar", func() -> void: model.auto_layout(true); _rebuild()))
	bar.add_child(Style.accent_button("Salvar", _save))
	bar.add_child(ForgeCommon.mode_selector(func() -> void: _fill_palette(); _rebuild()))
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "editor_grafo", str(model.node(selected).get("tipo", "")) if not selected.is_empty() else "")))
	status = Style.label("", 14, Style.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	bar.add_child(status)
	var back := str(Forja.nav.get("voltar", MENU))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(back, {"poder": Forja.nav.get("poder", "")})))
	return bar


func _palette_panel() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 230
	v.add_child(Style.label("Nós (duplo clique adiciona)", 13, Style.TEXT_DIM))
	palette_search = LineEdit.new()
	palette_search.placeholder_text = "buscar: empurrar, curar, portal…"
	palette_search.tooltip_text = "Busca por nome e por finalidade (sinônimos)."
	palette_search.text_changed.connect(func(_t: String) -> void: _fill_palette())
	v.add_child(palette_search)
	palette = Tree.new()
	palette.hide_root = true
	palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette.item_activated.connect(_on_palette_add)
	v.add_child(palette)
	_fill_palette()
	return v


## Paleta: busca por finalidade; no modo simples, só os nós essenciais (a busca acha todos).
func _fill_palette() -> void:
	palette.clear()
	var root_item := palette.create_item()
	var groups := {}
	var q := palette_search.text.strip_edges() if palette_search != null else ""
	if not q.is_empty():
		var found: Array = []
		for e in HelpIndex.search(q, Forja.registry, 30):
			if e.tipo == "no":
				found.append(str(e.id))
		groups["Resultados"] = found
	elif HelpIndex.mode() == "simples":
		groups["Essenciais"] = HelpIndex.essentials()
	else:
		groups = NodeCatalog.by_family()
	var names: Array = groups.keys()
	names.sort()
	for f in names:
		var fi := palette.create_item(root_item)
		fi.set_text(0, str(f))
		fi.set_selectable(0, false)
		fi.collapsed = f in ["Matemática", "Apresentação"]
		var list: Array = groups[f]
		if f != "Resultados":
			list.sort()
		for t in list:
			var nt := NodeCatalog.get_node_type(str(t))
			if nt.is_empty():
				continue
			var it := palette.create_item(fi)
			it.set_text(0, str(nt.rotulo))
			it.set_tooltip_text(0, "%s\n%s" % [t, nt.doc])
			it.set_metadata(0, str(t))


func _bench_panel() -> Control:
	var p := HBoxContainer.new()
	p.custom_minimum_size.y = 170
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	left.add_child(Style.label("Bancada de teste (mundo descartável)", 14))
	var h := HBoxContainer.new()
	h.add_child(Style.label("Segurar (s)", 13, Style.TEXT_DIM))
	hold_spin = SpinBox.new()
	hold_spin.min_value = 0.0
	hold_spin.max_value = 5.0
	hold_spin.step = 0.1
	hold_spin.value = 0.4
	h.add_child(hold_spin)
	left.add_child(h)
	left.add_child(Style.accent_button("▶ Testar agora", _run_bench, 38))
	var nav := HBoxContainer.new()
	nav.add_child(Style.button("◀ passo", func() -> void: _step(-1), 32))
	nav.add_child(Style.button("passo ▶", func() -> void: _step(1), 32))
	left.add_child(nav)
	p.add_child(left)
	trace_list = ItemList.new()
	trace_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trace_list.item_selected.connect(_on_trace_selected)
	p.add_child(trace_list)
	bench_report = Style.label("Rode a bancada para ver o que o grafo faz: passos, dano, estados, campos.", 13, Style.TEXT_DIM)
	bench_report.custom_minimum_size.x = 300
	bench_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(bench_report)
	return p


# ------------------------------------------------------------------ dados

func _fill_picker() -> void:
	picker.clear()
	_ids.clear()
	for g in Forja.registry.list("grafo"):
		picker.add_item("%s%s" % [g.get("nome", g.id), "  (exemplo)" if Forja.registry.is_base(g.id) else ""])
		picker.set_item_metadata(picker.item_count - 1, g.id)
		_ids.append(str(g.id))


func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:grafo.estado_projetil")
	graph_id = str(d.get("id", ""))
	model = GraphModel.from_def(d)
	dirty = false
	selected = ""
	trace_node = ""
	var idx := _ids.find(graph_id)
	if idx >= 0:
		picker.select(idx)
	Forja.save_session({"ultimo_grafo": graph_id})
	_rebuild()


func _new_graph() -> void:
	model = GraphModel.blank("Verbo novo")
	graph_id = str(model.def.id)
	dirty = true
	_rebuild()


func _save() -> void:
	var d := model.to_def()
	if Forja.registry.is_base(str(d.get("id", ""))):
		d.copiado_de = d.id
		d.id = ForjaUUID.v4()
		d.nome = "%s (minha versão)" % d.get("nome", "Grafo")
	var r := Forja.registry.save_def(d)
	if r.ok:
		dirty = false
		_fill_picker()
		_load(str(d.id))
		_set_status("Salvo: %s. Para usar num poder, escolha este grafo no verbo (Forja de Poderes)." % d.nome, Style.ACCENT_2)
	else:
		_set_status("Não salvou: %s" % r.erro, Color(1, 0.4, 0.4))


func _changed() -> void:
	dirty = true
	_rebuild()


# ------------------------------------------------------------------ desenho do grafo

func _rebuild() -> void:
	var scroll := ge.scroll_offset
	var zoom := ge.zoom
	ge.clear_connections()
	for c in ge.get_children():
		if c is GraphNode:
			ge.remove_child(c)
			c.queue_free()
	model.compile()
	var probs := model.problems_by_node()
	for n in model.nodes():
		ge.add_child(_graph_node(n, probs.get(str(n.id), [])))
	for e in model.edges():
		var fi := model.port_index(e.de, "out", e.porta_de)
		var ti := model.port_index(e.para, "in", e.porta_para)
		if fi >= 0 and ti >= 0:
			ge.connect_node(StringName(e.de), fi, StringName(e.para), ti)
	ge.scroll_offset = scroll
	ge.zoom = zoom
	var errs: Array = model.last_compile.get("erros", [])
	var warns: Array = model.last_compile.get("avisos", [])
	var head := "%s%s — " % [model.def.get("nome", "?"), " •" if dirty else ""]
	if errs.is_empty():
		_set_status(head + "✓ compila (%d nós%s)" % [model.nodes().size(), ", %d avisos" % warns.size() if not warns.is_empty() else ""], Color(0.55, 0.9, 0.6))
	else:
		_set_status(head + "%d erro(s): %s — selecione o nó vermelho para ver como corrigir" % [errs.size(), errs[0].msg], Color(1, 0.45, 0.4))
	_inspect()


func _graph_node(n: Dictionary, problems: Array) -> GraphNode:
	var gn := GraphNode.new()
	gn.name = str(n.id)
	var t := NodeCatalog.get_node_type(str(n.tipo))
	gn.title = "%s  ·  %s" % [t.get("rotulo", n.tipo), n.id]
	gn.position_offset = model.pos_of(str(n.id))
	gn.tooltip_text = "%s\n%s%s" % [n.tipo, t.get("doc", ""), ("\n\n" + "\n".join(PackedStringArray(problems))) if not problems.is_empty() else ""]
	var p := model.ports(str(n.id))
	var rows := maxi(1, maxi((p.in as Array).size(), (p.out as Array).size()))
	for i in rows:
		var row := HBoxContainer.new()
		var l := Label.new()
		var r := Label.new()
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var has_l := i < (p.in as Array).size()
		var has_r := i < (p.out as Array).size()
		var tl := "fluxo"
		var tr := "fluxo"
		if has_l:
			tl = str(p.in[i].tipo)
			l.text = "▶" if tl == "fluxo" else str(p.in[i].nome) + _literal_hint(n, str(p.in[i].nome))
		if has_r:
			tr = str(p.out[i].tipo)
			r.text = ("%s ▶" % p.out[i].nome) if tr == "fluxo" else str(p.out[i].nome)
		row.add_child(l)
		row.add_child(r)
		gn.add_child(row)
		gn.set_slot(i, has_l, TYPES.find(tl), TYPE_COLORS.get(tl, Color.WHITE), has_r, TYPES.find(tr), TYPE_COLORS.get(tr, Color.WHITE))
	var params: Dictionary = n.get("params", {})
	if not params.is_empty():
		var pl := Label.new()
		var parts := PackedStringArray()
		for k in params:
			parts.append("%s=%s" % [k, GraphModel.value_text(params[k])])
		pl.text = ", ".join(parts)
		pl.add_theme_color_override("font_color", Style.TEXT_DIM)
		pl.add_theme_font_size_override("font_size", 12)
		gn.add_child(pl)
	var color := Color(0.25, 0.2, 0.3)
	if str(n.id) == trace_node:
		color = Color(0.85, 0.7, 0.15)
	elif problems.any(func(x: String) -> bool: return x.begins_with("erro")):
		color = Color(0.75, 0.15, 0.18)
	elif not problems.is_empty():
		color = Color(0.75, 0.45, 0.1)
	elif not str(t.get("evento", "")).is_empty():
		color = Color(0.45, 0.12, 0.16)
	gn.add_theme_stylebox_override("titlebar", Style.box(color, color.lightened(0.3), 1, 6, 6))
	gn.add_theme_stylebox_override("titlebar_selected", Style.box(color.lightened(0.15), Color.WHITE, 2, 6, 6))
	return gn


func _literal_hint(n: Dictionary, port: String) -> String:
	var v: Variant = n.get("entradas", {}).get(port, null)
	if v == null or (typeof(v) == TYPE_STRING and str(v).contains(".")):
		return ""
	return " = " + GraphModel.value_text(v)


# ------------------------------------------------------------------ interação

func _on_connect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	var fp: Array = model.ports(str(from)).out
	var tp: Array = model.ports(str(to)).in
	if from_port >= fp.size() or to_port >= tp.size():
		return
	var err := model.link(str(from), str(fp[from_port].nome), str(to), str(tp[to_port].nome))
	if not err.is_empty():
		_set_status("Ligação recusada: " + err, Color(1, 0.45, 0.4))
		return
	_changed()


func _on_disconnect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	var fp: Array = model.ports(str(from)).out
	var tp: Array = model.ports(str(to)).in
	if from_port < fp.size() and to_port < tp.size() and model.unlink(str(from), str(fp[from_port].nome), str(to), str(tp[to_port].nome)):
		_changed()


func _on_delete(nodes: Array) -> void:
	for n in nodes:
		model.remove_node(str(n))
	selected = ""
	_changed()


func _on_moved() -> void:
	for c in ge.get_children():
		if c is GraphNode:
			model.set_pos(str(c.name), (c as GraphNode).position_offset)
	dirty = true


func _on_palette_add() -> void:
	var it := palette.get_selected()
	if it == null or it.get_metadata(0) == null:
		return
	var center := (ge.scroll_offset + ge.size * 0.5) / ge.zoom
	var id := model.add_node(str(it.get_metadata(0)), center + Vector2(randf_range(-40, 40), randf_range(-40, 40)))
	selected = id
	_changed()


func _select(id: String) -> void:
	selected = id
	_inspect()


# ------------------------------------------------------------------ inspetor

func _inspect() -> void:
	for c in inspector.get_children():
		c.queue_free()
	if selected.is_empty() or not model.has_node(selected):
		_inspect_graph()
		return
	var n := model.node(selected)
	var t := NodeCatalog.get_node_type(str(n.tipo))
	inspector.add_child(Style.title(str(t.get("rotulo", n.tipo)), 18))
	var doc := Style.label("%s\n%s" % [n.tipo, t.get("doc", "")], 12, Style.TEXT_DIM)
	doc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector.add_child(doc)
	for pr in model.problems_by_node().get(selected, []):
		var pl := Style.label(HelpIndex.explain(str(pr)), 13, Color(1, 0.5, 0.4))
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inspector.add_child(pl)
	var linked := {}
	for e in model.edges():
		if e.para == selected:
			linked[e.porta_para] = "%s.%s" % [e.de, e.porta_de]
	var ins: Dictionary = t.get("entradas", {})
	if not ins.is_empty():
		inspector.add_child(Style.label("Entradas (valor fixo ou @parâmetro)", 13))
	for k in ins:
		if linked.has(k):
			inspector.add_child(Style.label("  %s ← %s" % [k, linked[k]], 13, Style.TEXT_DIM))
			continue
		var le := LineEdit.new()
		le.placeholder_text = str(ins[k])
		le.text = GraphModel.value_text(n.get("entradas", {}).get(k, null))
		le.text_submitted.connect(func(txt: String) -> void: model.set_literal(selected, str(k), txt); _changed())
		le.focus_exited.connect(func() -> void:
			if le.text != GraphModel.value_text(model.node(selected).get("entradas", {}).get(k, null)):
				model.set_literal(selected, str(k), le.text)
				_changed())
		ForgeCommon.row(inspector, str(k), le, 110)
	var specs: Dictionary = t.get("params", {})
	if not specs.is_empty():
		inspector.add_child(Style.label("Parâmetros do nó", 13))
	for pk in specs:
		var spec: Dictionary = specs[pk]
		var cur: Variant = n.get("params", {}).get(pk, null)
		if str(spec.get("tipo", "")) == "enum" and (cur == null or typeof(cur) != TYPE_DICTIONARY):
			var ob := OptionButton.new()
			var opts: Array = spec.get("opcoes", [])
			for o in opts:
				ob.add_item(str(o) if not str(o).is_empty() else "(nenhum)")
			var sel := opts.find(cur if cur != null else spec.get("padrao", ""))
			ob.select(maxi(0, sel))
			ob.item_selected.connect(func(i: int) -> void: model.set_param(selected, str(pk), opts[i]); _changed())
			ForgeCommon.row(inspector, str(pk), ob, 110)
		elif str(spec.get("tipo", "")) == "booleano" and (cur == null or typeof(cur) == TYPE_BOOL):
			var cb := CheckBox.new()
			cb.button_pressed = bool(cur if cur != null else spec.get("padrao", false))
			cb.toggled.connect(func(on: bool) -> void: model.set_param(selected, str(pk), on); _changed())
			ForgeCommon.row(inspector, str(pk), cb, 110)
		else:
			var le2 := LineEdit.new()
			le2.placeholder_text = "padrão: %s" % str(spec.get("padrao", ""))
			le2.text = GraphModel.value_text(cur)
			le2.text_submitted.connect(func(txt: String) -> void: model.set_param(selected, str(pk), txt); _changed())
			le2.tooltip_text = "%s\nTipo %s, padrão %s. Escreva @nome para usar um parâmetro do grafo." % [pk, spec.get("tipo", "?"), spec.get("padrao", "")]
			ForgeCommon.row(inspector, str(pk), le2, 110)
	if HelpIndex.mode() == "especialista":
		inspector.add_child(Style.label("Dados do nó (JSON)", 13, Style.TEXT_DIM))
		var raw := TextEdit.new()
		raw.text = JSON.stringify(n, "  ")
		raw.editable = false
		raw.custom_minimum_size.y = 140
		inspector.add_child(raw)
	var h := HBoxContainer.new()
	h.add_child(Style.button("Duplicar nó", func() -> void: selected = model.duplicate_node(selected); _changed(), 32))
	h.add_child(Style.button("Remover", func() -> void: model.remove_node(selected); selected = ""; _changed(), 32))
	inspector.add_child(h)


func _inspect_graph() -> void:
	inspector.add_child(Style.title("Grafo", 18))
	var name_le := LineEdit.new()
	name_le.text = str(model.def.get("nome", ""))
	name_le.text_submitted.connect(func(t: String) -> void: model.set_meta_field("nome", t); _changed())
	ForgeCommon.row(inspector, "Nome", name_le, 90)
	var desc := TextEdit.new()
	desc.text = str(model.def.get("descricao", ""))
	desc.custom_minimum_size.y = 70
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.focus_exited.connect(func() -> void:
		if desc.text != str(model.def.get("descricao", "")):
			model.set_meta_field("descricao", desc.text)
			dirty = true)
	inspector.add_child(desc)
	var ia: Dictionary = model.def.get("ia", {})
	var ia_le := LineEdit.new()
	ia_le.text = str(ia.get("papel", ""))
	ia_le.placeholder_text = "ataque_distancia, controle_area, cura…"
	ia_le.tooltip_text = "Papel para a IA usar este verbo (veja runtime/ai/combat_ai.gd)."
	ia_le.text_submitted.connect(func(t: String) -> void:
		var nia: Dictionary = model.def.get("ia", {}).duplicate()
		nia.papel = t
		model.set_meta_field("ia", nia)
		_changed())
	ForgeCommon.row(inspector, "Papel na IA", ia_le, 90)
	inspector.add_child(Style.label("Parâmetros do grafo (use @nome nos nós)", 13))
	var pars: Dictionary = model.def.get("parametros", {})
	for k in pars:
		var spec: Dictionary = pars[k] if typeof(pars[k]) == TYPE_DICTIONARY else {"padrao": pars[k]}
		var le := LineEdit.new()
		le.text = str(spec.get("padrao", ""))
		le.tooltip_text = str(spec.get("rotulo", k))
		le.text_submitted.connect(func(t: String) -> void:
			var ns: Dictionary = spec.duplicate()
			ns.padrao = float(t) if t.is_valid_float() else t
			model.set_graph_param(str(k), ns)
			_changed())
		ForgeCommon.row(inspector, str(k), le, 120)
	var add := LineEdit.new()
	add.placeholder_text = "novo parâmetro (nome) + Enter"
	add.text_submitted.connect(func(t: String) -> void:
		if not t.strip_edges().is_empty():
			model.set_graph_param(t.strip_edges(), {"padrao": 0, "rotulo": t.strip_edges()})
			_changed())
	inspector.add_child(add)
	var help := Style.label("Arraste de uma porta para outra para ligar. Clique com o direito numa ligação para desfazer. Delete remove o nó selecionado.", 12, Style.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector.add_child(help)


# ------------------------------------------------------------------ bancada

func _run_bench() -> void:
	var r := bench.run(model.to_def(), hold_spin.value, 1.2)
	trace_list.clear()
	for s in bench.steps:
		var line := "%.2fs  %-10s %-12s %-22s %s" % [s.t, s.evento, s.no, s.op, ("FALHA: %s" % s.falha) if s.falha != null else str(s.info).left(60)]
		trace_list.add_item(line)
		if s.falha != null:
			trace_list.set_item_custom_fg_color(trace_list.item_count - 1, Color(1, 0.5, 0.4))
	bench_report.text = "Passos %d • dano no alvo %s • energia gasta %s • massas %d • campos %d • invocados %d • alvo deslocado %s m\nEstados no alvo: %s%s%s" % [
		r.passos, r.dano_no_alvo, r.energia_gasta, r.massas_max, r.campos, r.invocados, r.alvo_deslocado,
		", ".join(PackedStringArray(r.estados_no_alvo)) if not (r.estados_no_alvo as Array).is_empty() else "nenhum",
		("\nErros: %s" % r.erros_compilacao) if not (r.erros_compilacao as Array).is_empty() else "",
		("\nFalhas: %s" % ", ".join(PackedStringArray(r.falhas))) if not (r.falhas as Array).is_empty() else ""]
	if trace_list.item_count > 0:
		trace_list.select(0)
		_on_trace_selected(0)


func _step(d: int) -> void:
	if trace_list.item_count == 0:
		return
	var cur := trace_list.get_selected_items()
	var i := clampi((cur[0] if not cur.is_empty() else -1) + d, 0, trace_list.item_count - 1)
	trace_list.select(i)
	trace_list.ensure_current_is_visible()
	_on_trace_selected(i)


func _on_trace_selected(i: int) -> void:
	if i < 0 or i >= bench.steps.size():
		return
	trace_node = str(bench.steps[i].no)
	_rebuild()
	# Leva a vista até o nó executado neste passo.
	if model.has_node(trace_node):
		ge.scroll_offset = (model.pos_of(trace_node) + Vector2(120, 60)) * ge.zoom - ge.size * 0.5


func _set_status(t: String, c: Color) -> void:
	status.text = t
	status.add_theme_color_override("font_color", c)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F1:
		HelpCenter.open(self, "editor_grafo", str(model.node(selected).get("tipo", "")) if not selected.is_empty() else "")
		return
	if event is InputEventKey and event.pressed and event.ctrl_pressed:
		if event.keycode == KEY_Z:
			if model.undo():
				_changed()
		elif event.keycode == KEY_Y:
			if model.redo():
				_changed()
		elif event.keycode == KEY_S:
			_save()
