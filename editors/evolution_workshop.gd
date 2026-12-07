extends Control
## Oficina de Evolução (cap. 32, seção 24). Escolha um personagem e configure como ELE muda:
## propriedades fixas ou com curva e potencial (gráfico ao vivo), maestria por poder e aspecto,
## regras (gatilho → filtro → condição → resultados, sem JSON) e a bancada que simula uma rotina
## por dias, anos ou séculos numa cópia descartável. Salva no mesmo JSON que o jogo lê.

const MENU := "res://scenes/main_menu.tscn"
const SERIES_COLORS := [Color("#ff4a5e"), Color("#5fd38a"), Color("#8fd3ff"), Color("#ffb347"), Color("#c98aff"), Color("#f2f2a0")]

var model: EvolutionModel
var picker: OptionButton
var tabs: TabContainer
var chart: LineChart
var problems: Label
var status: Label
var _ids: Array[String] = []
var _sel_prop := ""
var _routine: Array = [{"atividade": "musculacao", "horas": 2.0, "intensidade": 1.0}, {"atividade": "descanso", "horas": 8.0, "intensidade": 1.0}]
var _horizon := "1 ano"
var _seed := 1337
var _last_sim: Dictionary = {}
var _queued := false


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
	bar.add_child(Style.title("  Oficina de Evolução", 18))
	picker = OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.clip_text = true
	picker.item_selected.connect(func(i: int) -> void: _open(str(picker.get_item_metadata(i))))
	bar.add_child(picker)
	bar.add_child(Style.accent_button("Salvar", _save, 34))
	bar.add_child(Style.button("↶", func() -> void: if model.undo(): _rebuild(), 34))
	bar.add_child(Style.button("↷", func() -> void: if model.redo(): _rebuild(), 34))
	bar.add_child(ForgeCommon.mode_selector(_rebuild))
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "oficina_evolucao"), 34))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(MENU), 34))
	root.add_child(bar)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	tabs = TabContainer.new()
	tabs.custom_minimum_size.x = 560
	tabs.tab_changed.connect(func(_i: int) -> void: _update_chart())
	body.add_child(tabs)
	chart = LineChart.new()
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(chart)
	var foot := HBoxContainer.new()
	problems = Style.label("", 13, Color(1, 0.5, 0.4))
	problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	problems.custom_minimum_size.y = 36
	foot.add_child(problems)
	status = Style.label("", 13, Style.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.clip_text = true
	foot.add_child(status)
	root.add_child(foot)
	for d in Forja.registry.list("entidade"):
		if "objeto" in d.get("tags", []):
			continue
		picker.add_item("%s%s" % [d.nome, "  (exemplo)" if Forja.registry.is_base(d.id) else ""])
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))
	var start := str(Forja.nav.get("entidade", "base:entidade.aprendiz"))
	_open(start if start in _ids else (_ids[0] if not _ids.is_empty() else ""))


func _open(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		return
	model = EvolutionModel.from_def(d)
	picker.select(maxi(0, _ids.find(id)))
	_sel_prop = ""
	for k in model.evo().propriedades:
		if model.is_evolving(str(k)):
			_sel_prop = str(k)
			break
	_last_sim = {}
	_rebuild()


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
		var tags: Array = d.get("tags", [])
		tags.erase("exemplo")
		d.tags = tags
	d.atualizado_em = DefTypes.now_iso()
	var r := Forja.registry.save_def(d)
	if not r.ok:
		_status("Não salvou: %s" % r.erro, Color(1, 0.45, 0.4))
		return
	if not str(d.id) in _ids:
		picker.add_item(str(d.nome))
		picker.set_item_metadata(picker.item_count - 1, d.id)
		_ids.append(str(d.id))
	_open(str(d.id))
	_status("Salvo: %s. Exemplos viram uma cópia sua; o original não muda." % d.nome, Color(0.55, 0.9, 0.6))


func _status(t: String, c: Color) -> void:
	status.text = t
	status.add_theme_color_override("font_color", c)


func _touch() -> void:
	var probs := model.validate(Forja.registry)
	var mode := str(model.evo().get("modalidade", "fixa"))
	problems.text = ("✓ Modalidade %s; %d propriedade(s) evoluem; %d regra(s)." % [mode, _evolving().size(), model.rules().size()]) if probs.is_empty() else "%d problema(s). %s" % [probs.size(), HelpIndex.explain(probs[0])]
	problems.add_theme_color_override("font_color", Color(0.55, 0.9, 0.6) if probs.is_empty() else Color(1, 0.5, 0.4))


func _changed() -> void:
	_touch()
	_update_chart()
	if not _queued:
		_queued = true
		_rebuild_tabs.call_deferred()


func _rebuild() -> void:
	_rebuild_tabs()
	_touch()
	_update_chart()


func _rebuild_tabs() -> void:
	_queued = false
	var cur := tabs.current_tab
	var scroll := {}
	for c in tabs.get_children():
		if c is ScrollContainer:
			scroll[c.name] = (c as ScrollContainer).scroll_vertical
		tabs.remove_child(c)
		c.queue_free()
	tabs.add_child(_page("Propriedades", _tab_props))
	tabs.add_child(_page("Maestria", _tab_mastery))
	tabs.add_child(_page("Regras", _tab_rules))
	tabs.add_child(_page("Vida", _tab_life))
	tabs.add_child(_page("Bancada", _tab_bench))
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


func _hint(v: Container, text: String) -> void:
	var l := Style.label(text, 12, Style.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


func _spin(value: float, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.allow_greater = true
	sb.allow_lesser = true
	sb.value = value
	sb.custom_minimum_size.x = 64
	sb.value_changed.connect(cb)
	return sb


func _options(items: Array, current: String, cb: Callable, labels: Dictionary = {}) -> OptionButton:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(str(labels.get(it, it)))
		if str(it) == current:
			ob.select(ob.item_count - 1)
	ob.item_selected.connect(func(i: int) -> void: cb.call(str(items[i])))
	return ob


## Propriedades numéricas que o personagem tem (preset do universo + definição + evolutivas).
func _numeric_props() -> Array:
	var out := []
	var uni := Forja.registry.get_def(str(Forja.settings.get("universo_ativo", "base:universo.exemplos")))
	var preset := str(model.def.get("preset_propriedades", "humanoide"))
	for k in uni.get("propriedades_padrao", {}).get(preset, {}):
		var spec: Dictionary = uni.propriedades_padrao[preset][k]
		if str(spec.get("tipo", "float")) in ["float", "int"] and not str(k) in out:
			out.append(str(k))
	for k in model.def.get("propriedades", {}):
		if not str(k) in out:
			out.append(str(k))
	for k in model.evo().propriedades:
		if not str(k) in out:
			out.append(str(k))
	for pid in model.def.get("poderes", []):
		for k in Forja.registry.get_def(str(pid)).get("propriedades_concedidas", {}):
			if not str(k) in out:
				out.append(str(k))
	return out


func _initial(key: String) -> float:
	var p: Variant = model.def.get("propriedades", {}).get(key)
	if typeof(p) == TYPE_DICTIONARY and (p as Dictionary).has("base"):
		return float(p.base)
	if p != null and typeof(p) != TYPE_DICTIONARY:
		return float(p)
	var uni := Forja.registry.get_def(str(Forja.settings.get("universo_ativo", "base:universo.exemplos")))
	var preset := str(model.def.get("preset_propriedades", "humanoide"))
	var spec: Dictionary = uni.get("propriedades_padrao", {}).get(preset, {}).get(key, {})
	if spec.has("base"):
		return float(spec.base)
	for pid in model.def.get("poderes", []):
		var pc: Dictionary = Forja.registry.get_def(str(pid)).get("propriedades_concedidas", {}).get(key, {})
		if pc.has("base"):
			return float(pc.base)
	return 0.0


func _evolving() -> Array:
	return _numeric_props().filter(func(k: String) -> bool: return model.is_evolving(k))


# ------------------------------------------------------------------ Propriedades

func _tab_props(v: VBoxContainer) -> void:
	ForgeCommon.section(v, "Como %s muda" % str(model.def.get("nome", "")))
	ForgeCommon.row(v, "Modalidade", _options(EvolutionSystem.MODALITIES, str(model.evo().get("modalidade", "fixa")), func(x: String) -> void:
		model.set_mode(x)
		_changed(), {"fixa": "fixa (não muda sozinho)", "tradicional": "tradicional (pontos e marcos)", "organica": "orgânica (uso e treino)",
			"condicional": "condicional", "adaptativa": "adaptativa (ao que sofre)", "narrativa": "narrativa (acontecimentos)", "ilimitada": "ilimitada (sem teto narrativo)", "hibrida": "híbrida"}))
	_hint(v, "Nada é imposto: cada propriedade é fixa até você ligar a evolução dela. O potencial é o máximo que ela pode chegar.")
	for k in _numeric_props():
		var key: String = k
		var h := HBoxContainer.new()
		var cb := CheckBox.new()
		cb.text = key
		cb.button_pressed = model.is_evolving(key)
		cb.custom_minimum_size.x = 170
		cb.toggled.connect(func(on: bool) -> void:
			model.set_evolving(key, on)
			if on:
				_sel_prop = key
			_changed())
		h.add_child(cb)
		h.add_child(Style.label("início %s" % LineChart._fmt(_initial(key)), 12, Style.TEXT_DIM))
		if model.is_evolving(key):
			var ps: Dictionary = model.evo().propriedades[key]
			h.add_child(Style.label("→ potencial %s" % (LineChart._fmt(float(ps.potencial)) if ps.has("potencial") else "sem teto"), 12, Style.TEXT_DIM))
			var pad := Control.new()
			pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(pad)
			h.add_child(Style.button("editar" if key != _sel_prop else "● editando", func() -> void:
				_sel_prop = key
				_rebuild(), 26))
		v.add_child(h)
	if _sel_prop.is_empty() or not model.is_evolving(_sel_prop):
		return
	var key2 := _sel_prop
	var ps2: Dictionary = model.evo().propriedades[key2]
	var c: Dictionary = ps2.get("curva", {})
	ForgeCommon.section(v, "Curva de %s" % key2)
	ForgeCommon.row(v, "Tipo", _options(EvolutionCurves.TYPES, str(c.get("tipo", "linear")), func(x: String) -> void:
		model.set_curve_type(key2, x)
		_changed(), {"retornos_decrescentes": "retornos decrescentes", "marco_acelerado": "acelera após marco", "estabilizacao": "cresce e estabiliza",
			"decadencia": "cresce e decai", "pontos": "pontos personalizados", "estagios": "estágios", "logaritmica": "logarítmica"}))
	for pr in EvolutionModel.CURVE_PARAMS.get(str(c.get("tipo", "linear")), []):
		var pn: String = pr[0]
		ForgeCommon.row(v, pn.capitalize(), _spin(float(c.get(pn, pr[1])), 0, 1.0e7, 0.01, func(x: float) -> void:
			model.set_curve_param(key2, pn, x)
			_changed()))
	if str(c.get("tipo", "")) == "pontos" and HelpIndex.mode() != "simples":
		_hint(v, "Pontos: progresso → ganho, em ordem de progresso.")
		var pts: Array = c.get("pontos", [])
		for i in pts.size():
			var ii := i
			var h2 := HBoxContainer.new()
			h2.add_child(_spin(float(pts[i][0]), 0, 1.0e7, 1, func(x: float) -> void:
				model.checkpoint()
				model.evo().propriedades[key2].curva.pontos[ii][0] = x
				_changed()))
			h2.add_child(_spin(float(pts[i][1]), -1.0e7, 1.0e7, 0.1, func(x: float) -> void:
				model.checkpoint()
				model.evo().propriedades[key2].curva.pontos[ii][1] = x
				_changed()))
			v.add_child(h2)
		v.add_child(Style.button("+ ponto", func() -> void:
			model.checkpoint()
			var last: Array = pts[-1] if not pts.is_empty() else [0, 0]
			pts.append([float(last[0]) + 100.0, float(last[1]) + 10.0])
			_changed(), 28))
	var cap_row := HBoxContainer.new()
	var has_cap := CheckBox.new()
	has_cap.text = "Potencial (teto)"
	has_cap.button_pressed = ps2.has("potencial")
	has_cap.toggled.connect(func(on: bool) -> void:
		model.set_prop_field(key2, "potencial", _initial(key2) * 3.0 + 10.0 if on else null)
		_changed())
	cap_row.add_child(has_cap)
	if ps2.has("potencial"):
		var sb := _spin(float(ps2.potencial), 0, 1.0e9, 1, func(x: float) -> void:
			model.set_prop_field(key2, "potencial", x)
			_changed())
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cap_row.add_child(sb)
	else:
		cap_row.add_child(Style.label("sem teto narrativo (números ainda finitos)", 12, Style.TEXT_DIM))
	v.add_child(cap_row)
	if HelpIndex.mode() != "simples":
		ForgeCommon.row(v, "Regressão por dia sem treino", _spin(float(ps2.get("regressao_dia", 0.0)), 0, 1000, 0.01, func(x: float) -> void:
			model.set_prop_field(key2, "regressao_dia", x if x > 0.0 else null)
			_changed()))


# ------------------------------------------------------------------ Maestria

func _tab_mastery(v: VBoxContainer) -> void:
	_hint(v, "Ter um poder não é dominá-lo. A maestria (0–100) cresce com o uso e o treino e melhora SÓ os aspectos escolhidos. Ex.: custo −0,4 = gasta 40% menos no domínio total.")
	var pids: Array = model.def.get("poderes", []).duplicate()
	for pid in model.evo().maestria:
		if pid != "todos" and not pid in pids:
			pids.append(pid)
	if pids.is_empty():
		_hint(v, "Este personagem não tem poderes.")
	for p in pids:
		var pid := str(p)
		var pd := Forja.registry.get_def(pid)
		var on: bool = (model.evo().maestria as Dictionary).has(pid)
		var cb := CheckBox.new()
		cb.text = "Maestria de %s" % str(pd.get("nome", pid))
		cb.button_pressed = on
		cb.toggled.connect(func(x: bool) -> void:
			model.set_mastery(pid, x)
			_changed())
		v.add_child(cb)
		if not on:
			continue
		var ms: Dictionary = model.evo().maestria[pid]
		ForgeCommon.row(v, "Ganho por uso", _spin(float(ms.get("por_uso", 0.2)), 0, 100, 0.01, func(x: float) -> void:
			model.checkpoint()
			model.evo().maestria[pid].por_uso = x
			_touch()))
		for aspect in EvolutionSystem.ASPECT_PARAMS:
			var a: String = aspect
			var lo := -0.9 if a == "custo" else 0.0
			ForgeCommon.row(v, a.capitalize(), ForgeCommon.slider(lo, 0.0 if a == "custo" else 3.0, 0.05, float(ms.get("aspectos", {}).get(a, 0.0)), func(x: float) -> void:
				model.set_aspect(pid, a, x)
				_touch()))
		v.add_child(HSeparator.new())


# ------------------------------------------------------------------ Regras

func _tab_rules(v: VBoxContainer) -> void:
	_hint(v, "Quando algo acontece com o personagem, ele muda. Ex.: receber dano de fogo → sobreviver → +0,5% de resistência ao fogo, até 90, no máximo a cada 10 s, rendendo menos a cada vez.")
	if HelpIndex.mode() == "simples" or model.rules().is_empty():
		_simple_rule_builder(v)
	var labels: Dictionary = HelpIndex.data().get("gatilhos_evolucao", {})
	var ctx := {"poderes": Forja.registry.list("poder").map(func(d: Dictionary) -> String: return str(d.id)), "chaves": _numeric_props(), "modo": HelpIndex.mode()}
	var roles := ["eu", "fonte", "alvo"]
	for i in model.rules().size():
		var ii := i
		var r: Dictionary = model.rules()[i]
		var panel := Style.panel(8)
		var rv := VBoxContainer.new()
		panel.add_child(rv)
		var top := HBoxContainer.new()
		var name_le := LineEdit.new()
		name_le.text = str(r.get("nome", ""))
		name_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_le.text_submitted.connect(func(t: String) -> void:
			model.checkpoint()
			model.rules()[ii].nome = t
			_touch())
		top.add_child(name_le)
		top.add_child(Style.button("✕", func() -> void:
			model.remove_rule(ii)
			_changed(), 26))
		rv.add_child(top)
		var trig := _options(EvolutionSystem.TRIGGERS, str(r.get("gatilho", "")), func(x: String) -> void:
			model.checkpoint()
			model.rules()[ii].gatilho = x
			if x == "ao_atingir_propriedade" and not model.rules()[ii].has("propriedade"):
				model.rules()[ii].propriedade = {"chave": "forca", "acima": 100}
			_changed())
		trig.tooltip_text = str(labels.get(str(r.get("gatilho", "")), ""))
		ForgeCommon.row(rv, "Quando", trig)
		_hint(rv, str(labels.get(str(r.get("gatilho", "")), "")))
		if str(r.get("gatilho", "")) == "ao_atingir_propriedade":
			var pc: Dictionary = r.get("propriedade", {})
			ForgeCommon.row(rv, "Propriedade", _options(_numeric_props(), str(pc.get("chave", "forca")), func(x: String) -> void:
				model.checkpoint()
				model.rules()[ii].propriedade.chave = x
				_touch()))
			ForgeCommon.row(rv, "Passar de", _spin(float(pc.get("acima", 100.0)), -1.0e9, 1.0e9, 1, func(x: float) -> void:
				model.checkpoint()
				model.rules()[ii].propriedade.acima = x))
		if str(r.get("gatilho", "")) in ["ao_receber_dano", "ao_sobreviver", "ao_causar_dano"]:
			var tl := LineEdit.new()
			tl.text = str(r.get("filtro", {}).get("tipo_dano", ""))
			tl.placeholder_text = "qualquer tipo (fogo, gelo, impacto, corte…)"
			tl.text_submitted.connect(func(t: String) -> void:
				model.checkpoint()
				var f: Dictionary = model.rules()[ii].get("filtro", {})
				if t.strip_edges().is_empty():
					f.erase("tipo_dano")
				else:
					f.tipo_dano = t.strip_edges()
				model.rules()[ii].filtro = f
				_touch())
			ForgeCommon.row(rv, "Tipo de dano", tl)
			ForgeCommon.row(rv, "Dano mínimo", _spin(float(r.get("filtro", {}).get("minimo", 0.0)), 0, 1.0e6, 1, func(x: float) -> void:
				model.checkpoint()
				var f2: Dictionary = model.rules()[ii].get("filtro", {})
				f2.minimo = x
				model.rules()[ii].filtro = f2))
		var lim := HBoxContainer.new()
		lim.add_child(Style.label("A cada (s)", 12, Style.TEXT_DIM))
		lim.add_child(_spin(float(r.get("intervalo_min", 0.0)), 0, 1.0e6, 0.5, func(x: float) -> void:
			model.checkpoint()
			model.rules()[ii].intervalo_min = x))
		lim.add_child(Style.label("Vezes", 12, Style.TEXT_DIM))
		lim.add_child(_spin(float(r.get("vezes", 0)), 0, 1.0e6, 1, func(x: float) -> void:
			model.checkpoint()
			if x <= 0.0:
				model.rules()[ii].erase("vezes")
			else:
				model.rules()[ii].vezes = int(x)))
		var dim := CheckBox.new()
		dim.text = "rende menos a cada vez"
		dim.button_pressed = bool(r.get("retorno_decrescente", false))
		dim.toggled.connect(func(x: bool) -> void:
			model.checkpoint()
			model.rules()[ii].retorno_decrescente = x)
		lim.add_child(dim)
		rv.add_child(lim)
		if HelpIndex.mode() != "simples":
			var hc := CheckBox.new()
			hc.text = "Só se uma condição for verdadeira"
			hc.button_pressed = r.has("condicao")
			hc.toggled.connect(func(x: bool) -> void:
				model.checkpoint()
				if x:
					model.rules()[ii].condicao = ActionForms.new_condition("propriedade")
					model.rules()[ii].condicao.papel = "eu"
				else:
					model.rules()[ii].erase("condicao")
				_changed())
			rv.add_child(hc)
			if r.has("condicao"):
				rv.add_child(ActionForms.condition_editor(r.condicao, roles, model.checkpoint, _changed, ctx))
		ForgeCommon.section(rv, "Resultados")
		var res: Array = r.get("resultados", [])
		for k in res.size():
			var kk := k
			rv.add_child(ActionForms.action_editor(res[k], roles, model.checkpoint, _changed, func() -> void:
				model.checkpoint()
				res.remove_at(kk)
				_changed(), ctx))
		var add := HBoxContainer.new()
		var kinds := ["evoluir", "maestria", "ganhar_poder", "perder_poder", "mudar_potencial", "anunciar", "curar", "estado", "transformar"]
		var ob := OptionButton.new()
		for kd in kinds:
			ob.add_item(kd)
		add.add_child(ob)
		add.add_child(Style.button("+ resultado", func() -> void:
			model.checkpoint()
			var na := ActionForms.new_action(str(kinds[ob.selected]))
			if na.has("papel"):
				na.papel = "eu"
			res.append(na)
			model.rules()[ii].resultados = res
			_changed(), 28))
		rv.add_child(add)
		v.add_child(panel)
	if HelpIndex.mode() != "simples" and not model.rules().is_empty():
		var h := HBoxContainer.new()
		var ob2 := OptionButton.new()
		for t in EvolutionSystem.TRIGGERS:
			ob2.add_item(str(t))
		h.add_child(ob2)
		h.add_child(Style.button("+ regra", func() -> void:
			model.add_rule(str(EvolutionSystem.TRIGGERS[ob2.selected]))
			_changed(), 30))
		v.add_child(h)


## Montador do modo simples: gatilho, tipo de dano, propriedade, quanto, limite, intervalo.
func _simple_rule_builder(v: VBoxContainer) -> void:
	var panel := Style.panel(8)
	var b := VBoxContainer.new()
	panel.add_child(b)
	ForgeCommon.section(b, "Nova regra (simples)")
	var trig := OptionButton.new()
	for t in EvolutionSystem.TRIGGERS:
		trig.add_item(str(t))
	trig.select(EvolutionSystem.TRIGGERS.find("ao_sobreviver"))
	ForgeCommon.row(b, "Quando", trig)
	var dmg := LineEdit.new()
	dmg.placeholder_text = "tipo de dano (opcional): fogo, gelo, corte…"
	ForgeCommon.row(b, "Filtro", dmg)
	var props := _numeric_props()
	var key := OptionButton.new()
	for k in props:
		key.add_item(str(k))
	ForgeCommon.row(b, "Melhora", key)
	var amt := _spin(1.0, -1.0e6, 1.0e6, 0.1, func(_x: float) -> void: pass)
	ForgeCommon.row(b, "Quanto", amt)
	var pct := CheckBox.new()
	pct.text = "em % do valor inicial"
	b.add_child(pct)
	var lim := _spin(0.0, 0, 1.0e9, 1, func(_x: float) -> void: pass)
	ForgeCommon.row(b, "Limite (0 = nenhum)", lim)
	var itv := _spin(0.0, 0, 1.0e6, 0.5, func(_x: float) -> void: pass)
	ForgeCommon.row(b, "No máximo a cada (s)", itv)
	var dim := CheckBox.new()
	dim.text = "Retorno decrescente"
	b.add_child(dim)
	b.add_child(Style.accent_button("Criar regra", func() -> void:
		if props.is_empty():
			return
		var k: String = props[key.selected]
		if not model.is_evolving(k):
			model.set_evolving(k, true)
			model.set_curve_type(k, "linear")
		model.simple_rule(str(EvolutionSystem.TRIGGERS[trig.selected]), dmg.text.strip_edges(), k, amt.value, pct.button_pressed, lim.value, itv.value, dim.button_pressed)
		_status("Regra criada.", Color(0.55, 0.9, 0.6))
		_changed(), 32))
	v.add_child(panel)


# ------------------------------------------------------------------ Vida (cap. 32, partes IV)

const LIFE_GOALS := {"ficar_mais_forte": "ficar mais forte", "dominar_poder": "dominar um poder", "encontrar_artefato": "encontrar artefatos",
	"encontrar_mentor": "encontrar um mestre", "proteger": "proteger alguém", "explorar": "explorar", "sobreviver": "sobreviver"}
const TRAITS := {"disciplina": "Disciplina (treina mais)", "curiosidade": "Curiosidade (explora, acha coisas)", "ambicao": "Ambição",
	"independencia": "Independência", "disposicao_ensinar": "Disposição para ensinar"}


func _tab_life(v: VBoxContainer) -> void:
	_hint(v, "Com objetivos, o personagem tem vida própria quando a IA o controla: treina, descansa, busca itens que viu, procura mestre, protege — sem saber onde está o que nunca viu. Sem objetivos, só luta quando há ameaça.")
	if not model.def.has("vida"):
		v.add_child(Style.accent_button("Dar vida própria a este personagem", func() -> void:
			model.checkpoint()
			model.def.vida = {"objetivos": [{"tipo": "ficar_mais_forte", "prioridade": 1.0}], "personalidade": {"disciplina": 0.6, "curiosidade": 0.5}, "percepcao": 30}
			_changed(), 34))
		return
	var vida: Dictionary = model.def.vida
	ForgeCommon.section(v, "Objetivos")
	var goals: Array = vida.get("objetivos", [])
	for i in goals.size():
		var ii := i
		var g: Dictionary = goals[i]
		var h := HBoxContainer.new()
		var ob := _options(LIFE_GOALS.keys(), str(g.get("tipo", "")), func(x: String) -> void:
			model.checkpoint()
			model.def.vida.objetivos[ii].tipo = x
			if x == "dominar_poder" and not model.def.vida.objetivos[ii].has("poder"):
				var pw: Array = model.def.get("poderes", [])
				model.def.vida.objetivos[ii].poder = str(pw[0]) if not pw.is_empty() else ""
				model.def.vida.objetivos[ii].maestria = 60
			_changed(), LIFE_GOALS)
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ob)
		var pr := _spin(float(g.get("prioridade", 1.0)), 0, 1, 0.05, func(x: float) -> void:
			model.checkpoint()
			model.def.vida.objetivos[ii].prioridade = x)
		pr.prefix = "prioridade"
		pr.custom_minimum_size.x = 140
		h.add_child(pr)
		h.add_child(Style.button("✕", func() -> void:
			model.checkpoint()
			(model.def.vida.objetivos as Array).remove_at(ii)
			_changed(), 26))
		v.add_child(h)
		if str(g.get("tipo", "")) == "proteger":
			var tl := LineEdit.new()
			tl.text = str(g.get("tag", ""))
			tl.placeholder_text = "proteger quem tem a etiqueta… (civil, heroi)"
			tl.text_submitted.connect(func(t: String) -> void:
				model.checkpoint()
				model.def.vida.objetivos[ii].tag = t.strip_edges())
			ForgeCommon.row(v, "   quem", tl)
	v.add_child(Style.button("+ objetivo", func() -> void:
		model.checkpoint()
		goals.append({"tipo": "explorar", "prioridade": 0.5})
		model.def.vida.objetivos = goals
		_changed(), 28))
	ForgeCommon.section(v, "Personalidade")
	var pers: Dictionary = vida.get("personalidade", {})
	for k in TRAITS:
		var kk: String = k
		ForgeCommon.row(v, str(TRAITS[k]), ForgeCommon.slider(0.0, 1.0, 0.05, float(pers.get(kk, 0.5)), func(x: float) -> void:
			model.checkpoint()
			var p2: Dictionary = model.def.vida.get("personalidade", {})
			p2[kk] = x
			model.def.vida.personalidade = p2), 220.0)
	ForgeCommon.row(v, "Alcance de percepção (m)", _spin(float(vida.get("percepcao", 30.0)), 5, 200, 1, func(x: float) -> void:
		model.checkpoint()
		model.def.vida.percepcao = x))
	v.add_child(Style.button("Tirar a vida própria", func() -> void:
		model.checkpoint()
		model.def.erase("vida")
		_changed(), 28))


# ------------------------------------------------------------------ Bancada

func _tab_bench(v: VBoxContainer) -> void:
	_hint(v, "Simula a rotina abaixo numa cópia descartável do personagem. Mostra como as propriedades e a maestria ficariam depois de dias, anos ou séculos. Nada do universo muda.")
	var acts: Dictionary = Forja.registry.get_def(str(Forja.settings.get("universo_ativo", "base:universo.exemplos"))).get("atividades_treino", {})
	var ids := acts.keys()
	var names := {}
	for a in ids:
		names[a] = str(acts[a].get("nome", a))
	for i in _routine.size():
		var ii := i
		var step: Dictionary = _routine[i]
		var h := HBoxContainer.new()
		var ob := _options(ids, str(step.get("atividade", "")), func(x: String) -> void: _routine[ii].atividade = x, names)
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ob)
		var hs := _spin(float(step.get("horas", 1.0)), 0.25, 24, 0.25, func(x: float) -> void: _routine[ii].horas = x)
		hs.suffix = "h/dia"
		hs.custom_minimum_size.x = 100
		h.add_child(hs)
		var ins := _spin(float(step.get("intensidade", 1.0)), 0.1, 3, 0.1, func(x: float) -> void: _routine[ii].intensidade = x)
		ins.prefix = "×"
		h.add_child(ins)
		h.add_child(Style.button("✕", func() -> void:
			_routine.remove_at(ii)
			_rebuild_tabs.call_deferred(), 26))
		v.add_child(h)
	v.add_child(Style.button("+ atividade na rotina", func() -> void:
		_routine.append({"atividade": str(ids[0]) if not ids.is_empty() else "", "horas": 1.0, "intensidade": 1.0})
		_rebuild_tabs.call_deferred(), 28))
	var h2 := HBoxContainer.new()
	h2.add_child(Style.label("Simular", 13, Style.TEXT_DIM))
	h2.add_child(_options(EvolutionModel.HORIZONS.keys(), _horizon, func(x: String) -> void: _horizon = x))
	h2.add_child(Style.label("semente", 13, Style.TEXT_DIM))
	h2.add_child(_spin(_seed, 0, 999999, 1, func(x: float) -> void: _seed = int(x)))
	h2.add_child(Style.accent_button("▶ Simular", _simulate, 32))
	v.add_child(h2)
	if _last_sim.is_empty():
		return
	ForgeCommon.section(v, "Resultado em %d dias" % int(_last_sim.dias[-1]))
	for k in _last_sim.series:
		var s: Array = _last_sim.series[k]
		v.add_child(Style.label("%s: %s → %s" % [k, LineChart._fmt(float(s[0])), LineChart._fmt(float(s[-1]))], 13, Style.TEXT))
	for pid in _last_sim.maestria:
		var ms: Array = _last_sim.maestria[pid]
		v.add_child(Style.label("maestria %s: %.1f → %.1f" % [str(Forja.registry.get_def(str(pid)).get("nome", pid)), float(ms[0]), float(ms[-1])], 13, Style.TEXT))
	ForgeCommon.section(v, "Últimos registros")
	for hh in _last_sim.hist:
		_hint(v, "• %s %s %s" % [hh.get("tipo", ""), hh.get("chave", ""), hh.get("resumo", hh.get("para", ""))])


func _simulate() -> void:
	var probs := model.validate(Forja.registry)
	if not probs.is_empty():
		_status("Corrija antes de simular: %s" % probs[0], Color(1, 0.45, 0.4))
		return
	var t0 := Time.get_ticks_msec()
	_last_sim = model.simulate(Forja.registry, int(EvolutionModel.HORIZONS[_horizon]), _routine, _seed)
	if int(EvolutionModel.HORIZONS[_horizon]) >= 3650:
		Forja.tutorial_mark("dez_anos")
	_status("Simulado em %d ms (cópia descartável)." % (Time.get_ticks_msec() - t0), Style.TEXT_DIM)
	_rebuild_tabs()
	_update_chart()


# ------------------------------------------------------------------ gráfico

func _update_chart() -> void:
	if model == null:
		return
	var tab_name: String = str(tabs.get_current_tab_control().name) if tabs.get_current_tab_control() != null else ""
	if tab_name == "Bancada" and not _last_sim.is_empty():
		var series := []
		var i := 0
		for k in _last_sim.series:
			var pts := PackedVector2Array()
			for j in _last_sim.dias.size():
				pts.append(Vector2(float(_last_sim.dias[j]), float(_last_sim.series[k][j])))
			series.append({"nome": k, "pontos": pts, "cor": SERIES_COLORS[i % SERIES_COLORS.size()]})
			i += 1
		for pid in _last_sim.maestria:
			var pts2 := PackedVector2Array()
			for j in _last_sim.dias.size():
				pts2.append(Vector2(float(_last_sim.dias[j]), float(_last_sim.maestria[pid][j])))
			series.append({"nome": "maestria", "pontos": pts2, "cor": SERIES_COLORS[i % SERIES_COLORS.size()]})
			i += 1
		chart.set_series(series, "Bancada: %s ao longo do tempo" % str(model.def.get("nome", "")), "dias simulados", "")
		return
	if _sel_prop.is_empty() or not model.is_evolving(_sel_prop):
		chart.set_series([], "Escolha uma propriedade que evolui para ver a curva", "", "")
		return
	chart.set_series([{"nome": _sel_prop, "pontos": model.curve_preview(_sel_prop, _initial(_sel_prop)), "cor": SERIES_COLORS[0]}],
		"%s: valor conforme o progresso (treino, uso, acontecimentos)" % _sel_prop, "progresso acumulado", "")


# ------------------------------------------------------------------ JSON

func _tab_json(v: VBoxContainer) -> void:
	_hint(v, "O campo \"evolucao\" da definição. Aplicar valida antes de trocar.")
	var te := TextEdit.new()
	te.custom_minimum_size.y = 420
	te.text = JSON.stringify(model.evo(), "\t")
	v.add_child(te)
	v.add_child(Style.accent_button("Aplicar", func() -> void:
		var parsed: Variant = JSON.parse_string(te.text)
		if typeof(parsed) != TYPE_DICTIONARY:
			_status("JSON inválido.", Color(1, 0.45, 0.4))
			return
		model.checkpoint()
		model.def.evolucao = parsed
		model = EvolutionModel.from_def(model.def)
		_rebuild(), 34))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ajuda"):
		HelpCenter.open(self, "oficina_evolucao")
	elif event is InputEventKey and event.pressed and (event as InputEventKey).ctrl_pressed:
		var k := event as InputEventKey
		if k.keycode == KEY_Z and model.undo():
			_rebuild()
		elif k.keycode == KEY_Y and model.redo():
			_rebuild()
		elif k.keycode == KEY_S:
			_save()
