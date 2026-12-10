extends Node3D
## Forja de Poderes, nível intuitivo (layout das referências 06 e 11):
## navegação à esquerda, personagem com a aura do poder, grafo núcleo→verbos no centro,
## módulos/propriedades à direita e aplicações (favoritos 1–5) embaixo.
## Edita o MESMO modelo que o compilador lê; "Testar agora" usa uma cópia descartável.

const ARENA := "res://scenes/arena.tscn"
const MENU := "res://scenes/main_menu.tscn"

var cur: Dictionary = {}
var _orig_id := ""
var _dirty := false
var _sel_verb := ""
var _sel_app := -1
var _t := 0.0
var actor: ActorVisual
var ui: Control
var nav_box: VBoxContainer
var right: VBoxContainer
var graph: PowerGraphView
var apps_box: HBoxContainer
var _status: Label
var _dirty_label: Label
var _who: OptionButton
var _validation: Label
var _add_menu: PopupMenu
var _stage: Dictionary
var _aura_light: OmniLight3D


func _ready() -> void:
	_stage = ForgeCommon.stage(self, Style.ACCENT)
	var cam: Camera3D = _stage.camera
	cam.position = Vector3(3.55, 1.55, 8.6)
	cam.look_at(Vector3(3.55, 1.2, 0))
	actor = ActorVisual.new()
	add_child(actor)
	actor.position = Vector3(0, 0.31, 0)
	actor.rotation.y = PI - 0.35
	_aura_light = _stage.fill
	ui = ForgeCommon.ui_root(self)
	_build_top()
	_build_nav()
	right = ForgeCommon.side_panel(ui, false, 340)
	graph = PowerGraphView.new()
	graph.set_anchors_preset(Control.PRESET_FULL_RECT)
	graph.anchor_left = 0.0
	graph.anchor_right = 1.0
	graph.offset_left = 470
	graph.offset_right = -372
	graph.offset_top = 76
	graph.offset_bottom = -196
	graph.verb_selected.connect(_on_verb_selected)
	graph.add_requested.connect(_on_add_requested)
	graph.core_selected.connect(_on_core)
	ui.add_child(graph)
	_build_bottom()
	_add_menu = PopupMenu.new()
	_add_menu.id_pressed.connect(_on_add_chosen)
	ui.add_child(_add_menu)
	var start := str(Forja.nav.get("poder", ""))
	if start.is_empty():
		start = str(Forja.session.get("ultimo_poder", "base:poder.energia_vermelha"))
	_load(start)


# ------------------------------------------------------------------ dados

func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:poder.energia_vermelha")
	cur = d.duplicate(true)
	_orig_id = str(cur.get("id", ""))
	_dirty = false
	_sel_verb = ""
	_sel_app = -1
	_refresh_all()


func _change(rebuild_right: bool = false) -> void:
	_dirty = true
	_dirty_label.text = "● alterações não salvas   "
	_validate()
	graph.power = cur
	_refresh_apps()
	if rebuild_right:
		_refresh_right()
	_update_actor_color()


func _validate() -> void:
	var problems := PowerGenerator.new().validate(cur, Forja.registry)
	var pi := PowerInstance.build(cur, Forja.registry, EntityState.new())
	var per_verb := {}
	var roles := {}
	for r in pi.report:
		for e in r.erros:
			if not per_verb.has(r.verbo):
				per_verb[r.verbo] = []
			per_verb[r.verbo].append(str(e.msg))
	for id in pi.verbs:
		roles[id] = {"carregar": "Carregar", "ataque_distancia": "Ataque à distância", "fortalecer": "Fortalecer o corpo", "moldar": "Forma",
			"defesa_area": "Defesa / área", "controle": "Controle", "recuperar": "Recuperar energia", "explosao": "Explosão"}.get(str(pi.verbs[id].ia.get("papel", "")), str(pi.verbs[id].ia.get("papel", "")))
	graph.problems = per_verb
	graph.roles = roles
	var cost := 0.0
	for id in pi.verbs:
		for ev in pi.verbs[id].programa.get("custo", {}):
			cost += float(pi.verbs[id].programa.custo[ev])
	if problems.is_empty():
		_validation.text = "✓ %d verbos compilam • %d aplicações válidas • custo estimado da VM: %.0f" % [pi.verbs.size(), cur.get("aplicacoes", []).size(), cost]
		_validation.add_theme_color_override("font_color", Style.OK)
	else:
		_validation.text = "⚠ " + " • ".join(problems.slice(0, 3))
		_validation.add_theme_color_override("font_color", Style.WARN)


func _save() -> bool:
	var reg := Forja.registry
	var d := cur.duplicate(true)
	var note := ""
	if reg.is_base(str(d.get("id", ""))) or str(d.get("id", "")).begins_with("gen:"):
		d.id = ForjaUUID.v4()
		d.copiado_de = _orig_id
		d.revision = 1
		if reg.is_base(_orig_id):
			d.nome = "%s (meu)" % str(d.nome).replace(" (exemplo)", "")
		note = "Base é somente leitura: salvo como cópia sua. "
	var r := reg.save_def(d)
	if not r.ok:
		_status.text = "Não salvou: %s" % r.erro
		return false
	cur = r.def.duplicate(true)
	_orig_id = cur.id
	_dirty = false
	_dirty_label.text = ""
	Forja.save_session({"ultimo_poder": cur.id})
	_status.text = note + "Salvo (revisão %d)." % int(cur.revision)
	_refresh_who()
	return true


func _test_now() -> void:
	var hero := str(Forja.nav.get("voltar_entidade", ""))
	if hero.is_empty() or not Forja.registry.has(hero):
		hero = "base:entidade.jhon_black"
	Forja.goto(ARENA, {"modo": "laboratorio", "jogador": hero, "oponentes": ["base:entidade.boneco", "base:entidade.vilg_bronze"], "teste_poder": cur.duplicate(true)})


func _new_blank() -> void:
	var d := DefTypes.new_def("poder", "Novo poder")
	d.merge({
		"cor": "#2a9bff", "reserva": "energia", "intensidade_min": 0.15, "intensidade_max": 1.0, "intensidade_inicial": 0.7,
		"energia_referencia": 25, "massa_max": 400, "vida_projetil": 3.5, "lentidao_canalizando": 0.7,
		"verbo_padrao": "condensar", "verbo_primario": "projetar", "verbo_impacto": "projetar",
		"colisao_cenario": {"acao": "dissipar"},
		"propriedades_concedidas": {
			"energia_max": {"tipo": "float", "base": 250, "min": 1, "teto": "sem_teto", "rotulo": "Energia máxima"},
			"energia": {"tipo": "float", "base": 250, "min": 0, "max_de": "energia_max", "regen": 22, "rotulo": "Energia", "cor": "#2a9bff", "barra": true, "ordem": 1}},
		"formas": {"esfera": PowerGenerator.SHAPES.esfera.duplicate(true)},
		"parametros": {"potencia": 1.0, "velocidade": 32, "duracao": 7},
		"verbos": [
			{"id": "condensar", "nome": "Condensar", "icone": "condensar", "grafo": "base:grafo.condensar"},
			{"id": "projetar", "nome": "Projetar", "icone": "projetar", "grafo": "base:grafo.projetar"}],
		"aplicacoes": [{"id": "carga", "nome": "Carga", "passos": [{"verbo": "condensar", "modo": "segurar"}, {"verbo": "projetar"}]}],
	})
	cur = d
	_orig_id = d.id
	_dirty = true
	_refresh_all()


func _generate() -> void:
	cur = PowerGenerator.new().generate(ProcRng.new(randi()), {"escala": "super"})
	_orig_id = cur.id
	_dirty = true
	_status.text = "Gerado pelas regras procedurais só com verbos existentes. Ajuste e salve."
	_refresh_all()


func _duplicate() -> void:
	cur = cur.duplicate(true)
	cur.id = ForjaUUID.v4()
	cur.nome = "%s (cópia)" % cur.nome
	cur.revision = 1
	_orig_id = cur.id
	_dirty = true
	_refresh_all()


# ------------------------------------------------------------------ interface fixa

func _build_top() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#3a1620"), 1, 0, 0))
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 60
	ui.add_child(bar)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -14
	bar.add_child(h)
	h.add_child(GlyphIcon.make("chama", Style.ACCENT, 40))
	var title := Style.title("FORJA DE PODERES", 28)
	title.add_theme_color_override("font_color", Color("#ff4a5e"))
	h.add_child(title)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	_dirty_label = Style.label("", 13, Style.WARN)
	h.add_child(_dirty_label)
	h.add_child(Style.accent_button("Testar agora ▶", _test_now, 40))
	h.add_child(Style.button("Salvar", _save, 40))
	h.add_child(Style.button("✕", func(): Forja.goto(MENU), 40))


func _build_nav() -> void:
	nav_box = ForgeCommon.side_panel(ui, true, 230)
	for item in [["pessoa", "Forja Corporal", "corpo", ""], ["chama", "Forja de Poderes", "", ""], ["onda", "Efeitos & VFX", "", "Fase 3"], ["play", "Animações", "", "Fase 3"],
			["montanha", "Mundos", "", "Fase 4"], ["engrenagem", "IA & Comportamento", "", "Fase 2"], ["livro", "Biblioteca", "biblioteca", ""]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 44)
		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 8
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(GlyphIcon.make(item[0], Style.ACCENT_2 if item[1] == "Forja de Poderes" else Style.TEXT_DIM, 26))
		var lb := Style.label(item[1] + (("  (%s)" % item[3]) if not str(item[3]).is_empty() else ""), 14, Color.WHITE if str(item[3]).is_empty() else Style.TEXT_DIM)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lb)
		b.add_child(hb)
		if item[1] == "Forja de Poderes":
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 1, 8, 6))
		b.disabled = not str(item[3]).is_empty()
		b.pressed.connect(_nav_to.bind(str(item[2])))
		nav_box.add_child(b)
	ForgeCommon.section(nav_box, "Poder")
	_who = OptionButton.new()
	_who.item_selected.connect(_on_who)
	nav_box.add_child(_who)
	var h := HBoxContainer.new()
	h.add_child(Style.button("Novo", _new_blank, 32))
	h.add_child(Style.button("Gerar 🎲", _generate, 32))
	nav_box.add_child(h)
	nav_box.add_child(Style.button("Duplicar", _duplicate, 32))
	ForgeCommon.back_button(nav_box)       # veio da Nova história (ou de outra tela que espera a volta)
	_status = ForgeCommon.status_label()
	nav_box.add_child(_status)


func _nav_to(where: String) -> void:
	match where:
		"corpo": Forja.goto("res://scenes/forja_personagem.tscn", {"entidade": str(Forja.nav.get("voltar_entidade", ""))})
		"biblioteca": Forja.goto(MENU)


func _build_bottom() -> void:
	var p := Style.panel(10)
	p.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = 470
	p.offset_right = -372
	p.offset_top = -186
	p.offset_bottom = -16
	ui.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_child(Style.label("APLICAÇÕES FAVORITAS (teclas 1–5) — macros dos verbos", 13, Style.ACCENT_2))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(fill)
	head.add_child(Style.button("+ aplicação", _add_app, 28))
	v.add_child(head)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = 92
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	apps_box = HBoxContainer.new()
	apps_box.add_theme_constant_override("separation", 6)
	sc.add_child(apps_box)
	_validation = Style.label("", 12, Style.OK)
	_validation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_validation)


func _refresh_all() -> void:
	graph.power = cur
	graph.selected = _sel_verb
	_refresh_who()
	_refresh_apps()
	_refresh_right()
	_validate()
	_update_actor_color()
	_dirty_label.text = "● alterações não salvas   " if _dirty else ""


func _update_actor_color() -> void:
	var hero_id := str(Forja.nav.get("voltar_entidade", ""))
	var hd := Forja.registry.get_raw(hero_id) if not hero_id.is_empty() else {}
	if hd.is_empty():
		hd = Forja.registry.get_raw("base:entidade.jhon_black")
	var corpo: Dictionary = hd.get("corpo", {}).duplicate(true)
	if not corpo.has("cores"):
		corpo.cores = {}
	corpo.cores.emissao = str(cur.get("cor", "#ff2238"))
	corpo.brilho = 1.6
	actor.preview_def = hd
	actor.build(null, corpo)
	actor.preview_pose = "acao"
	actor.aura.emitting = true
	actor.aura.amount = 24
	_aura_light.light_color = Color.html(str(cur.get("cor", "#ff2238")))


func _refresh_who() -> void:
	_who.clear()
	var sel := -1
	for d in Forja.registry.list_by_origin("poder"):
		_who.add_item(Forja.registry.label_with_origin(d))
		_who.set_item_metadata(_who.item_count - 1, d.id)
		if d.id == _orig_id:
			sel = _who.item_count - 1
	if sel < 0:
		_who.add_item("%s  (não salvo)" % cur.get("nome", "?"))
		_who.set_item_metadata(_who.item_count - 1, "")
		sel = _who.item_count - 1
	_who.select(sel)


func _on_who(i: int) -> void:
	var id := str(_who.get_item_metadata(i))
	if not id.is_empty():
		_load(id)


# ------------------------------------------------------------------ aplicações

func _refresh_apps() -> void:
	for c in apps_box.get_children():
		c.queue_free()
	var apps: Array = cur.get("aplicacoes", [])
	for i in apps.size():
		var a: Dictionary = apps[i]
		var steps := []
		for s in a.get("passos", []):
			var vname := str(s.get("verbo", "?"))
			var extra := ""
			if str(s.get("modo", "")) == "segurar":
				extra = " (segurar)"
			if s.get("params", {}).has("forma"):
				extra += ": " + str(s.params.forma)
			steps.append(vname + extra)
		var b := Button.new()
		b.custom_minimum_size = Vector2(112, 84)
		b.text = "%d • %s\n%s" % [i + 1, a.get("nome", "?"), "\n→ ".join(PackedStringArray(steps.slice(0, 3)))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 12)
		b.clip_text = true
		if i == _sel_app:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 8))
		b.pressed.connect(_select_app.bind(i))
		apps_box.add_child(b)


func _select_app(i: int) -> void:
	_sel_app = i
	_sel_verb = ""
	graph.selected = ""
	_refresh_apps()
	_refresh_right()


func _add_app() -> void:
	var apps: Array = cur.get("aplicacoes", [])
	var first := str(cur.verbos[0].id) if not cur.get("verbos", []).is_empty() else ""
	apps.append({"id": "app_%d" % (apps.size() + 1), "nome": "Nova aplicação", "passos": [{"verbo": first, "modo": "segurar"}]})
	cur.aplicacoes = apps
	_sel_app = apps.size() - 1
	_change(true)


# ------------------------------------------------------------------ painel direito

func _on_verb_selected(id: String) -> void:
	_sel_verb = id
	_sel_app = -1
	_refresh_apps()
	_refresh_right()


func _on_core() -> void:
	_sel_verb = ""
	_sel_app = -1
	_refresh_apps()
	_refresh_right()


func _on_add_requested() -> void:
	_add_menu.clear()
	var have := {}
	for v in cur.get("verbos", []):
		have[str(v.get("grafo", ""))] = true
	var idx := 0
	for g in Forja.registry.list("grafo"):
		if have.has(g.id):
			continue
		_add_menu.add_item("%s — %s" % [g.nome, str(g.get("descricao", "")).substr(0, 60)], idx)
		_add_menu.set_item_metadata(idx, g.id)
		idx += 1
	if idx == 0:
		_add_menu.add_item("Todos os verbos da biblioteca já estão neste poder", 0)
		_add_menu.set_item_disabled(0, true)
	_add_menu.position = Vector2i(get_viewport().get_mouse_position())
	_add_menu.popup()


func _on_add_chosen(idx: int) -> void:
	var gid := str(_add_menu.get_item_metadata(idx))
	var g := Forja.registry.get_raw(gid)
	if g.is_empty():
		return
	var vid := str(g.nome).to_lower().replace(" ", "_").validate_node_name()
	vid = PowerGenerator.VERB_GRAPHS.find_key(gid) if PowerGenerator.VERB_GRAPHS.values().has(gid) else vid
	var verbs: Array = cur.get("verbos", [])
	verbs.append({"id": vid, "nome": g.nome, "icone": vid, "grafo": gid})
	cur.verbos = verbs
	if vid in ["revestir", "detonar"] and not cur.get("propriedades_concedidas", {}).has("revestimento"):
		cur.propriedades_concedidas["revestimento"] = {"tipo": "float", "base": 0, "min": 0, "max": 200, "regen": -7, "rotulo": "Revestimento", "cor": "#ff9a3d", "barra": true, "ordem": 2}
	if vid == "projetar":
		cur.verbo_primario = "projetar"
		cur.verbo_impacto = "projetar"
	_sel_verb = vid
	graph.selected = vid
	_change(true)


func _refresh_right() -> void:
	for c in right.get_children():
		c.queue_free()
	if not _sel_verb.is_empty():
		_right_verb()
	elif _sel_app >= 0:
		_right_app()
	else:
		_right_power()


func _num_row(box: VBoxContainer, label: String, lo: float, hi: float, step: float, value: float, cb: Callable) -> void:
	ForgeCommon.row(box, label, ForgeCommon.slider(lo, hi, step, value, func(x: float) -> void:
		cb.call(x)
		_change()
	), 118)


func _right_power() -> void:
	ForgeCommon.section(right, "Propriedades do poder")
	var le := LineEdit.new()
	le.text = str(cur.get("nome", ""))
	le.text_changed.connect(func(t): cur.nome = t; _change())
	ForgeCommon.row(right, "Nome", le, 100)
	ForgeCommon.row(right, "Cor", ForgeCommon.color_button(Color.html(str(cur.get("cor", "#ff2238"))), _set_power_color), 100)
	var pc: Dictionary = cur.get("propriedades_concedidas", {})
	if pc.has("energia_max"):
		_num_row(right, "Energia máx.", 10, 20000, 10, float(pc.energia_max.get("base", 300)), _set_energy_max)
	if pc.has("energia"):
		_num_row(right, "Regeneração /s", 0, 2000, 1, float(pc.energia.get("regen", 20)), func(x): cur.propriedades_concedidas.energia.regen = x)
	_num_row(right, "Intensidade máx.", 0.2, 10, 0.05, float(cur.get("intensidade_max", 1.0)), func(x): cur.intensidade_max = x)
	var pp: Dictionary = cur.get("parametros", {})
	_num_row(right, "Dano por energia", 0, 50, 0.05, float(pp.get("potencia", 1.0)), _set_param.bind("potencia"))
	_num_row(right, "Velocidade (m/s)", 1, 300, 1, float(pp.get("velocidade", 34)), _set_param.bind("velocidade"))
	_num_row(right, "Duração sustentada", 0.5, 120, 0.5, float(pp.get("duracao", 7)), _set_param.bind("duracao"))
	var col := OptionButton.new()
	col.add_item("Dissipa ao tocar o cenário")
	col.add_item("Explode ao tocar o cenário")
	col.select(1 if str(cur.get("colisao_cenario", {}).get("acao", "dissipar")) == "detonar" else 0)
	col.item_selected.connect(_set_collision)
	right.add_child(col)
	ForgeCommon.section(right, "Formas permitidas")
	var forms: Dictionary = cur.get("formas", {})
	var grid := GridContainer.new()
	grid.columns = 2
	for k in PowerGenerator.SHAPES:
		var cb := CheckBox.new()
		cb.text = str(PowerGenerator.SHAPES[k].rotulo)
		cb.button_pressed = forms.has(k)
		cb.toggled.connect(_toggle_shape.bind(k))
		grid.add_child(cb)
	right.add_child(grid)
	ForgeCommon.section(right, "Módulos (verbos da biblioteca)")
	var have := {}
	for v in cur.get("verbos", []):
		have[str(v.get("grafo", ""))] = true
	for g in Forja.registry.list("grafo"):
		var h := HBoxContainer.new()
		var l := Style.label(("✓ " if have.has(g.id) else "   ") + str(g.nome), 13, Color.WHITE if have.has(g.id) else Style.TEXT_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.tooltip_text = str(g.get("descricao", ""))
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(l)
		right.add_child(h)
	right.add_child(Style.label("Clique no “+” do grafo para adicionar. Verbos novos (operações novas) entram por extensão do motor.", 12, Style.TEXT_DIM))


func _right_verb() -> void:
	var verbs: Array = cur.get("verbos", [])
	var v: Dictionary = {}
	for x in verbs:
		if x.id == _sel_verb:
			v = x
	if v.is_empty():
		_sel_verb = ""
		_right_power()
		return
	var g := Forja.registry.get_raw(str(v.get("grafo", "")))
	ForgeCommon.section(right, "Verbo: %s" % v.get("nome", v.id))
	if not g.is_empty():
		var gid := str(g.id)
		right.add_child(Style.button("Abrir no editor de grafo", func() -> void:
			Forja.goto("res://scenes/editor_grafo.tscn", {"grafo": gid, "voltar": "res://scenes/forja_poderes.tscn", "poder": str(cur.get("id", ""))}), 32))
		# Trocar o grafo deste verbo (ex.: pela sua versão salva no editor de grafo).
		var gp := OptionButton.new()
		var gids: Array[String] = []
		for gg in Forja.registry.list("grafo"):
			gp.add_item("%s%s" % [gg.nome, "" if Forja.registry.is_base(gg.id) else "  (seu)"])
			gids.append(str(gg.id))
		gp.select(maxi(0, gids.find(gid)))
		gp.item_selected.connect(func(i: int) -> void:
			v.grafo = gids[i]
			_change(true))
		ForgeCommon.row(right, "Grafo do verbo", gp, 120)
	var desc := Style.label(str(g.get("descricao", "")), 13, Style.TEXT_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(desc)
	var le := LineEdit.new()
	le.text = str(v.get("nome", ""))
	le.text_changed.connect(func(t): v.nome = t; _change())
	ForgeCommon.row(right, "Nome no jogo", le, 110)
	ForgeCommon.section(right, "Parâmetros")
	if not v.has("params"):
		v.params = {}
	var params: Dictionary = g.get("parametros", {})
	for pn in params:
		var spec: Variant = params[pn]
		if typeof(spec) != TYPE_DICTIONARY:
			continue
		var label := str(spec.get("rotulo", pn))
		var current: Variant = v.params.get(pn, cur.get("parametros", {}).get(pn, spec.get("padrao")))
		if typeof(spec.get("padrao")) in [TYPE_FLOAT, TYPE_INT]:
			_num_row(right, label, float(spec.get("min", 0)), float(spec.get("max", 1000)), 0.05 if float(spec.get("max", 1000)) <= 5.0 else 1.0, float(current), _set_verb_param.bind(v, pn))
		elif pn == "forma":
			var ob := OptionButton.new()
			ob.add_item("(alternar)" if _sel_verb == "moldar" else "(padrão)")
			ob.set_item_metadata(0, "")
			for k in cur.get("formas", {}):
				ob.add_item(str(cur.formas[k].get("rotulo", k)))
				ob.set_item_metadata(ob.item_count - 1, k)
				if str(current) == k:
					ob.select(ob.item_count - 1)
			ob.item_selected.connect(func(i): v.params.forma = ob.get_item_metadata(i); _change())
			ForgeCommon.row(right, label, ob, 132)
		else:
			var te := LineEdit.new()
			te.text = str(current)
			te.text_changed.connect(func(t): v.params[pn] = t; _change())
			ForgeCommon.row(right, label, te, 132)
	ForgeCommon.section(right, "Como usar")
	var tip := "Botão direito usa o verbo ativo: pressionar, segurar e soltar disparam eventos diferentes do grafo."
	if _sel_verb == str(cur.get("verbo_primario", "")):
		tip += " Este é também o verbo do botão esquerdo quando há massa na mão."
	var tl := Style.label(tip, 12, Style.TEXT_DIM)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(tl)
	var pi := PowerInstance.build(cur, Forja.registry, EntityState.new())
	var pv: Dictionary = pi.verbs.get(_sel_verb, {})
	if not pv.is_empty():
		var entries: Dictionary = pv.programa.get("entradas", {})
		var parts := []
		for ev in entries:
			parts.append("%s: %d instruções" % [ev, entries[ev].size()])
		var il := Style.label("IR compilada — " + ", ".join(PackedStringArray(parts)), 12, Style.PURPLE.lightened(0.3))
		il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(il)
	var h := HBoxContainer.new()
	h.add_child(Style.button("Tornar padrão (RMB)", func(): cur.verbo_padrao = _sel_verb; _change(), 34))
	h.add_child(Style.button("Remover", _remove_verb, 34))
	right.add_child(h)
	right.add_child(Style.button("← Propriedades do poder", _on_core, 32))


func _right_app() -> void:
	var apps: Array = cur.get("aplicacoes", [])
	if _sel_app >= apps.size():
		_sel_app = -1
		_right_power()
		return
	var a: Dictionary = apps[_sel_app]
	ForgeCommon.section(right, "Aplicação %d (tecla %d)" % [_sel_app + 1, _sel_app + 1])
	var le := LineEdit.new()
	le.text = str(a.get("nome", ""))
	le.text_changed.connect(func(t): a.nome = t; _refresh_apps())
	ForgeCommon.row(right, "Nome", le, 80)
	right.add_child(Style.label("Passos (um verbo “segurar” fica ativo enquanto a tecla estiver pressionada):", 12, Style.TEXT_DIM))
	var steps: Array = a.get("passos", [])
	for i in steps.size():
		var s: Dictionary = steps[i]
		var row := HBoxContainer.new()
		var ob := OptionButton.new()
		for vv in cur.get("verbos", []):
			ob.add_item(str(vv.nome))
			ob.set_item_metadata(ob.item_count - 1, vv.id)
			if vv.id == s.get("verbo", ""):
				ob.select(ob.item_count - 1)
		ob.item_selected.connect(func(k): s.verbo = ob.get_item_metadata(k); _change(true))
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(ob)
		var hold := CheckBox.new()
		hold.text = "segurar"
		hold.button_pressed = str(s.get("modo", "")) == "segurar"
		hold.toggled.connect(func(on): s.modo = "segurar" if on else "uma_vez"; _change())
		row.add_child(hold)
		row.add_child(Style.button("✕", _remove_step.bind(i), 30))
		right.add_child(row)
		if str(s.get("verbo", "")) == "moldar":
			var fo := OptionButton.new()
			fo.add_item("(alternar)")
			fo.set_item_metadata(0, "")
			for k in cur.get("formas", {}):
				fo.add_item(str(cur.formas[k].get("rotulo", k)))
				fo.set_item_metadata(fo.item_count - 1, k)
				if str(s.get("params", {}).get("forma", "")) == k:
					fo.select(fo.item_count - 1)
			fo.item_selected.connect(func(k): s.params = {"forma": fo.get_item_metadata(k)} if not str(fo.get_item_metadata(k)).is_empty() else {}; _change())
			ForgeCommon.row(right, "   forma", fo, 80)
	var h := HBoxContainer.new()
	h.add_child(Style.button("+ passo", _add_step, 32))
	h.add_child(Style.button("Remover aplicação", _remove_app, 32))
	right.add_child(h)
	right.add_child(Style.button("← Propriedades do poder", _on_core, 32))


# ------------------------------------------------------------------ setters

func _set_power_color(c: Color) -> void:
	cur.cor = "#" + c.to_html(false)
	if cur.get("propriedades_concedidas", {}).has("energia"):
		cur.propriedades_concedidas.energia.cor = cur.cor
	_change()


func _set_energy_max(x: float) -> void:
	cur.propriedades_concedidas.energia_max.base = x
	if cur.propriedades_concedidas.has("energia"):
		cur.propriedades_concedidas.energia.base = x


func _set_param(x: float, key: String) -> void:
	if not cur.has("parametros"):
		cur.parametros = {}
	cur.parametros[key] = x


func _set_collision(i: int) -> void:
	if not cur.has("colisao_cenario"):
		cur.colisao_cenario = {}
	cur.colisao_cenario.acao = "detonar" if i == 1 else "dissipar"
	_change()


func _toggle_shape(on: bool, key: String) -> void:
	if not cur.has("formas"):
		cur.formas = {}
	if on:
		cur.formas[key] = PowerGenerator.SHAPES[key].duplicate(true)
	elif cur.formas.size() > 1:
		cur.formas.erase(key)
	_change(true)


func _set_verb_param(x: float, v: Dictionary, pn: String) -> void:
	v.params[pn] = x


func _remove_verb() -> void:
	var verbs: Array = cur.get("verbos", [])
	if verbs.size() <= 1:
		_status.text = "Um poder precisa de pelo menos um verbo."
		return
	for i in verbs.size():
		if verbs[i].id == _sel_verb:
			verbs.remove_at(i)
			break
	if str(cur.get("verbo_padrao", "")) == _sel_verb:
		cur.verbo_padrao = verbs[0].id
	_sel_verb = ""
	graph.selected = ""
	_change(true)


func _add_step() -> void:
	var a: Dictionary = cur.aplicacoes[_sel_app]
	a.passos.append({"verbo": str(cur.verbos[0].id) if not cur.verbos.is_empty() else ""})
	_change(true)


func _remove_step(i: int) -> void:
	var a: Dictionary = cur.aplicacoes[_sel_app]
	a.passos.remove_at(i)
	_change(true)


func _remove_app() -> void:
	(cur.aplicacoes as Array).remove_at(_sel_app)
	_sel_app = -1
	_change(true)


func _process(delta: float) -> void:
	_t += delta
	actor.rotation.y = PI - 0.35 + sin(_t * 0.4) * 0.12


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode == KEY_S:
		_save()
