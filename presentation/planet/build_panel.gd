class_name BuildPanel
extends PanelContainer
## Painel da obra (Etapa 9, CN-10): os três modos de construir editando os MESMOS dados — a obra
## gravada em `construcoes.json` e as regras de construção do mundo.
##   Simples: o que as teclas do Construir fazem (peças, plantas, móveis, modelos) e o resumo da obra.
##   Avançado: nome, modo e função da obra, e as regras de construção do mundo, com campos.
##   Especialista: o JSON da obra e o JSON das regras, conferidos antes de valer.
## Toda mudança passa pelo CreatorMode (desfazer, gravar, redesenhar).

signal closed

var creator: Node                     # CreatorMode
var obra_id := ""
var _tabs: TabContainer
var _summary: Label
var _name: LineEdit
var _modo: OptionButton
var _func: OptionButton
var _rule_spins := {}
var _json: TextEdit
var _rjson: TextEdit
var _msg: Label


func setup(p_creator: Node, p_obra: String) -> void:
	creator = p_creator
	obra_id = p_obra
	add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f2"), Color("#ffd84a"), 1, 8, 12))
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(660, 560)
	position = Vector2(-330, -280)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	var o := obra()
	head.add_child(Style.title(("Obra: %s" % str(o.get("nome", o.get("id", "")))) if not o.is_empty() else "Regras de construção do mundo", 18))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(Style.button("Fechar (Esc)", close, 30))
	v.add_child(head)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	_tabs.add_child(_tab_simple())
	_tabs.add_child(_tab_advanced())
	_tabs.add_child(_tab_expert())
	_tabs.set_tab_title(0, "Simples")
	_tabs.set_tab_title(1, "Avançado")
	_tabs.set_tab_title(2, "Especialista (JSON)")
	_msg = Style.label("", 13, Style.TEXT_DIM)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_msg)
	refresh()


func builds() -> WorldBuilds:
	return (creator.pm.store as WorldStore).builds()


func obra() -> Dictionary:
	return builds().get_obra(obra_id) if not obra_id.is_empty() else {}


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


# ------------------------------------------------------------------ abas

func _tab_simple() -> Control:
	var v := VBoxContainer.new()
	v.name = "Simples"
	_summary = Style.label("", 14, Style.TEXT)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_summary)
	var keys := Style.label("No Construir (Tab no modo criador): 1–0 peças, Shift+1–9 móveis, I modelos importados, P plantas prontas, R gira, roda muda a escala, X espelha, G grade, N material, K tinta. Clique põe; arrastar faz linha; Ctrl+arrastar preenche. Q escolhe; Ctrl+C/X copia e move; Del apaga; Ctrl+G agrupa; Ctrl+L alinha; H e U mudam modo e função; C desenha uma cidade pelo contorno. Ctrl+Z desfaz tudo.", 13, Style.TEXT_DIM)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(keys)
	return v


func _tab_advanced() -> Control:
	var sc := ScrollContainer.new()
	sc.name = "Avancado"
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	var o := obra()
	if not o.is_empty():
		v.add_child(Style.label("Obra", 15, Style.GOLD))
		var g := GridContainer.new()
		g.columns = 2
		v.add_child(g)
		g.add_child(Style.label("Nome", 14))
		_name = LineEdit.new()
		_name.max_length = 60
		_name.custom_minimum_size = Vector2(320, 0)
		_name.text_submitted.connect(func(_t: String) -> void: apply_advanced())
		g.add_child(_name)
		g.add_child(Style.label("Modo", 14))
		_modo = OptionButton.new()
		for m in (WorldBuilds.cfg().get("modos", {}) as Dictionary).keys():
			_modo.add_item({"decorativa": "decorativa (sem colisão)", "fisica": "física", "habitavel": "habitável"}.get(str(m), str(m)))
			_modo.set_item_tooltip(_modo.item_count - 1, str(WorldBuilds.cfg().modos[m]))
		g.add_child(_modo)
		g.add_child(Style.label("Função", 14))
		_func = OptionButton.new()
		_func.add_item("pelos móveis")
		for f in (WorldBuilds.cfg().get("funcoes", {}) as Dictionary).keys():
			_func.add_item(str(WorldBuilds.cfg().funcoes[f]))
		g.add_child(_func)
		v.add_child(Style.button("Aplicar à obra", apply_advanced, 32))
		var rules := Style.label("Funções pelos móveis: " + "; ".join((WorldBuilds.cfg().get("inferir_funcao", []) as Array).map(func(r: Dictionary) -> String:
			return "%s ← %s" % [str(WorldBuilds.cfg().get("funcoes", {}).get(str(r.funcao), r.funcao)), ", ".join((r.precisa as Dictionary).keys().map(func(k: String) -> String: return "%d %s" % [int(r.precisa[k]), k]))])), 12, Style.TEXT_DIM)
		rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(rules)
	v.add_child(Style.label("Regras de construção deste mundo", 15, Style.GOLD))
	var g2 := GridContainer.new()
	g2.columns = 2
	v.add_child(g2)
	var tab: Dictionary = WorldBuilds.cfg().get("regras", {})
	for k in tab:
		if k == "descricao":
			continue
		var lim: Array = tab[k]
		g2.add_child(Style.label(str(lim[3]), 13))
		var spin := SpinBox.new()
		spin.min_value = float(lim[1])
		spin.max_value = float(lim[2])
		var whole := is_equal_approx(float(lim[0]), roundf(float(lim[0]))) and is_equal_approx(float(lim[1]), roundf(float(lim[1])))
		spin.step = 0.25 if float(lim[1]) < 1.0 else (1.0 if whole else 0.5)
		spin.custom_minimum_size = Vector2(140, 0)
		g2.add_child(spin)
		_rule_spins[k] = spin
	v.add_child(Style.button("Aplicar regras", apply_rules_advanced, 32))
	return sc


func _tab_expert() -> Control:
	var v := VBoxContainer.new()
	v.name = "Especialista"
	var o := obra()
	if not o.is_empty():
		v.add_child(Style.label("A obra (id, direção e altura não mudam por aqui):", 13, Style.TEXT_DIM))
		_json = TextEdit.new()
		_json.custom_minimum_size = Vector2(0, 230)
		_json.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(_json)
		v.add_child(Style.button("Conferir e aplicar o JSON da obra", func() -> void: apply_json(_json.text), 32))
	v.add_child(Style.label("Regras do mundo:", 13, Style.TEXT_DIM))
	_rjson = TextEdit.new()
	_rjson.custom_minimum_size = Vector2(0, 90)
	v.add_child(_rjson)
	v.add_child(Style.button("Conferir e aplicar as regras", func() -> void: apply_rules_json(_rjson.text), 32))
	return v


# ------------------------------------------------------------------ mostrar e aplicar

## Põe nos campos o que a obra e as regras são agora (depois de qualquer mudança, de qualquer modo).
func refresh() -> void:
	var o := obra()
	var b := builds()
	if not o.is_empty():
		var count := {}
		for p in o.pecas:
			var t := str(p.get("tipo", ""))
			count[t] = int(count.get(t, 0)) + 1
		var parts := []
		var ks: Array = count.keys()
		ks.sort()
		for t in ks:
			parts.append("%d %s" % [int(count[t]), str(WorldBuilds.pieces_def().get(t, {}).get("rotulo", t)).to_lower()])
		var f := WorldBuilds.function_of(o)
		_summary.text = "%s — %d peças (%s). Modo: %s. Função: %s%s. Ruínas: %d%%." % [str(o.get("nome", o.id)), (o.pecas as Array).size(), ", ".join(parts), str(o.get("modo", "fisica")),
			str(WorldBuilds.cfg().get("funcoes", {}).get(f, "nenhuma")) if not f.is_empty() else "nenhuma", " (pelos móveis)" if str(o.get("funcao", "")).is_empty() and not f.is_empty() else "", int(round(WorldBuilds.ruin_fraction(o) * 100.0))]
		if _name != null:
			_name.text = str(o.get("nome", ""))
			var modos: Array = (WorldBuilds.cfg().get("modos", {}) as Dictionary).keys()
			_modo.select(maxi(modos.find(str(o.get("modo", "fisica"))), 0))
			var funcs: Array = (WorldBuilds.cfg().get("funcoes", {}) as Dictionary).keys()
			_func.select(funcs.find(str(o.get("funcao", ""))) + 1)
		if _json != null:
			_json.text = JSON.stringify(o, "\t", false, true)
	else:
		_summary.text = "Nenhuma obra sob a mira: mire numa obra e aperte O para mexer nela aqui. As regras do mundo valem para todas."
	for k in _rule_spins:
		(_rule_spins[k] as SpinBox).value = b.rule(k)
	_rjson.text = JSON.stringify(b.regras, "\t", true, true) if not b.regras.is_empty() else "{\n}"


func apply_advanced() -> void:
	var o := obra()
	if o.is_empty():
		return
	var modos: Array = (WorldBuilds.cfg().get("modos", {}) as Dictionary).keys()
	var funcs: Array = (WorldBuilds.cfg().get("funcoes", {}) as Dictionary).keys()
	var nome := _name.text.strip_edges().left(60)
	var modo := str(modos[maxi(_modo.selected, 0)])
	var funcao := "" if _func.selected <= 0 else str(funcs[_func.selected - 1])
	creator.panel_change("Obra (avançado)", obra_id, func() -> void:
		o.nome = nome if not nome.is_empty() else str(o.get("nome", ""))
		o.modo = modo
		o.funcao = funcao)
	_msg.text = "Obra mudada (Ctrl+Z desfaz)."
	refresh()


func apply_rules_advanced() -> void:
	var d := {}
	for k in _rule_spins:
		d[k] = (_rule_spins[k] as SpinBox).value
	var r: Dictionary = creator.panel_rules(d)
	_msg.text = "Regras mudadas (Ctrl+Z desfaz)." if bool(r.ok) else "\n".join(r.erros)
	refresh()


## Modo especialista: o JSON da obra, conferido; vale inteiro ou nada. Devolve {ok, erros}.
func apply_json(text: String) -> Dictionary:
	var o := obra()
	if o.is_empty():
		return {"ok": false, "erros": ["Nenhuma obra."]}
	var js := JSON.new()
	if js.parse(text) != OK:
		_msg.text = "JSON com erro na linha %d: %s" % [js.get_error_line(), js.get_error_message()]
		return {"ok": false, "erros": [_msg.text]}
	var r := WorldBuilds.check_obra(js.data, o)
	if not bool(r.ok):
		_msg.text = "Nada mudou:\n" + "\n".join(r.erros)
		return r
	var nw: Dictionary = r.obra
	creator.panel_change("Obra (JSON)", obra_id, func() -> void:
		o.clear()
		o.merge(nw, true))
	_msg.text = "JSON aplicado (Ctrl+Z desfaz)."
	refresh()
	return r


func apply_rules_json(text: String) -> Dictionary:
	var js := JSON.new()
	if js.parse(text) != OK:
		_msg.text = "JSON com erro na linha %d: %s" % [js.get_error_line(), js.get_error_message()]
		return {"ok": false, "erros": [_msg.text]}
	var r: Dictionary = creator.panel_rules(js.data if js.data is Dictionary else {"?": js.data})
	_msg.text = "Regras aplicadas (Ctrl+Z desfaz)." if bool(r.ok) else "Nada mudou:\n" + "\n".join(r.erros)
	refresh()
	return r
