extends Node3D
## Forja de Espécies (Etapa 7, ES-01): cria raças e monstros sem JSON. À esquerda, o que a espécie
## é (modo simples: nome, nível, anatomia, tamanho, cores e tempo de vida; modo avançado: também
## reprodução, dieta, habitat, traços, propriedades, poderes inatos, cultura e ninho). No centro, um
## indivíduo dela no pedestal. À direita, pôr no universo: povoado (civilizada) ou ninho (fera).
## Tudo o que se mexe aqui altera a definição "especie" de verdade; o que vem com a FORJA é só
## leitura e vira cópia sua ao salvar.

const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"

var cur: Dictionary = {}
var _orig_id := ""
var _dirty := false
var _rebuild := true
var _t := 0.0
var _yaw := PI - 0.6
var actor: ActorVisual
var ui: Control
var left: VBoxContainer
var right: VBoxContainer
var _status: Label
var _dirty_label: Label
var _pick: OptionButton
var _pick_ids: Array = []
var _stage: Dictionary
var _pose := "idle"
var _uni_sel := ""
var _place_msg := ""


func _ready() -> void:
	_stage = ForgeCommon.stage(self, Color("#4ad88a"))
	actor = ActorVisual.new()
	actor.bake_body = false
	add_child(actor)
	actor.position = Vector3(0, 0.31, 0)
	ui = ForgeCommon.ui_root(self)
	_build_top()
	left = ForgeCommon.side_panel(ui, true, 400)
	right = ForgeCommon.side_panel(ui, false, 350)
	var start := str(Forja.nav.get("especie", Forja.session.get("ultima_especie", "")))
	if start.is_empty() or not Forja.registry.has(start):
		start = "base:especie.lobo_cinza"
	_load(start)
	if Forja.nav.has("nova"):
		_new(str(Forja.nav.nova))


func advanced() -> bool:
	return HelpIndex.mode() != "simples"


# ------------------------------------------------------------------ dados

func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:especie.lobo_cinza")
	cur = d.duplicate(true)
	_orig_id = str(cur.get("id", ""))
	_ensure()
	_dirty = false
	_rebuild = true
	_refresh()


func _new(nivel: String) -> void:
	cur = Species.blank("Nova espécie", nivel, "humanoide" if nivel == "civilizada" else "quadrupede")
	_orig_id = ""
	_ensure()
	_dirty = true
	_rebuild = true
	_refresh()


func _ensure() -> void:
	for k in [["tamanho", {"altura": [1.0, 1.2], "largura": 1.0}], ["vida", {"maxima": 60, "maturidade": 10}], ["reproducao", {"tipo": "ninhada", "filhotes": [2, 4], "intervalo_dias": 160}],
			["cores", {}], ["propriedades", {}], ["habitat", []], ["tracos", []], ["poderes", []]]:
		if not cur.has(k[0]) or typeof(cur[k[0]]) != typeof(k[1]):
			cur[k[0]] = (k[1] as Variant).duplicate(true) if typeof(k[1]) in [TYPE_DICTIONARY, TYPE_ARRAY] else k[1]
	for k in [["pele", "#7a8a6a"], ["detalhe", "#d8d4c8"], ["olhos", "#e8c84a"]]:
		if not cur.cores.has(k[0]) or (cur.cores[k[0]] as Array).is_empty():
			cur.cores[k[0]] = [k[1]]
	if Species.civilized(cur):
		if not cur.has("cultura") or typeof(cur.cultura) != TYPE_DICTIONARY:
			cur.cultura = {"nomes": "fluida", "arquitetura": "padrao", "valores": []}
	elif not cur.has("ninho") or typeof(cur.ninho) != TYPE_DICTIONARY:
		cur.ninho = {"rotulo": "ninho", "inicial": 5}


func _change(rebuild: bool = true, redraw: bool = false) -> void:
	_dirty = true
	if rebuild:
		_rebuild = true
	if redraw:
		_refresh.call_deferred()
	_update_status()


func _height() -> float:
	var h: Array = cur.tamanho.get("altura", [1.0, 1.2])
	return (float(h[0]) + float(h[h.size() - 1])) * 0.5


func _body() -> Dictionary:
	var c := {"forma": str(cur.get("anatomia", "humanoide")), "altura": _height(), "largura": float(cur.tamanho.get("largura", 1.0)),
		"cores": {"pele": str(cur.cores.pele[0]), "detalhe": str(cur.cores.detalhe[0]), "olhos": str(cur.cores.olhos[0]), "emissao": str(cur.cores.olhos[0]),
			"roupa": Color.html(str(cur.cores.detalhe[0])).darkened(0.45).to_html(false), "roupa2": Color.html(str(cur.cores.detalhe[0])).darkened(0.6).to_html(false), "cabelo": Color.html(str(cur.cores.pele[0])).darkened(0.6).to_html(false)}}
	return c


func _save() -> bool:
	var reg := Forja.registry
	var d := cur.duplicate(true)
	var note := ""
	if str(d.get("nome", "")).strip_edges().is_empty():
		_say("Dê um nome à espécie.", true)
		return false
	if reg.is_base(str(d.get("id", ""))):
		d.id = ForjaUUID.v4()
		d.copiado_de = _orig_id
		d.revision = 1
		d.nome = "%s (minha)" % str(d.nome)
		d.tags = (d.get("tags", []) as Array).filter(func(t): return t != "exemplo")
		d.erase("canon")
		d.origem = "autoral"
		note = "O que vem com a FORJA é só leitura: salvei como cópia sua. "
	if str(d.get("plural", "")).strip_edges().is_empty():
		d.plural = str(d.nome).to_lower() + ("" if str(d.nome).to_lower().ends_with("s") else "s")
	if not d.has("rotulo") and Species.civilized(d):
		d.rotulo = str(d.nome).to_lower()
	var r := reg.save_def(d)
	if not bool(r.ok):
		_say("Não deu para salvar: %s" % str(r.get("erro", "")), true)
		return false
	cur = (r.def as Dictionary).duplicate(true)
	_orig_id = str(cur.id)
	_dirty = false
	Forja.session["ultima_especie"] = _orig_id
	Forja.save_session(Forja.session)
	_say(note + "Espécie salva na sua biblioteca.")
	_refresh()
	return true


func _delete() -> void:
	var reg := Forja.registry
	if reg.is_base(_orig_id) or _orig_id.is_empty():
		_say("O que vem com a FORJA não pode ser apagado.", true)
		return
	Style.confirm(ui, "Apagar a espécie “%s”? Quem já existe dela nos universos continua existindo, mas passa a ser tratado como humano até você recriá-la." % str(cur.nome), "Apagar", func() -> void:
		var r := reg.delete_def(_orig_id)
		if not bool(r.ok):
			_say("Não deu para apagar: %s" % str(r.get("erro", "")), true)
			return
		_load("base:especie.lobo_cinza"))


func _say(text: String, warn: bool = false) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", Style.WARN if warn else Style.TEXT_DIM)


func _update_status() -> void:
	if _dirty_label != null:
		_dirty_label.text = "● não salvo" if _dirty else ""


# ------------------------------------------------------------------ interface

func _build_top() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#1a3a2a"), 1, 0, 0))
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 60
	ui.add_child(bar)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -14
	bar.add_child(h)
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", -6)
	lv.add_child(Style.title("FORJA", 26))
	lv.add_child(Style.label("FORJA DE ESPÉCIES", 12, Style.TEXT_DIM))
	h.add_child(lv)
	var sp := Control.new()
	sp.custom_minimum_size.x = 12
	h.add_child(sp)
	_pick = OptionButton.new()
	_pick.custom_minimum_size.x = 250
	_pick.tooltip_text = "As espécies da biblioteca: as suas e as que vêm com a FORJA."
	_pick.item_selected.connect(func(i: int) -> void: _load(str(_pick_ids[i])))
	h.add_child(_pick)
	h.add_child(Style.button("+ Povo", func() -> void: _new("civilizada"), 40))
	h.add_child(Style.button("+ Monstro", func() -> void: _new("fera"), 40))
	var mode := ForgeCommon.mode_selector(func() -> void: _refresh())
	h.add_child(mode)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	_dirty_label = Style.label("", 13, Style.WARN)
	h.add_child(_dirty_label)
	h.add_child(Style.accent_button("Testar ▶", _test, 40))
	h.add_child(Style.button("Salvar", _save, 40))
	h.add_child(Style.button("Apagar", _delete, 40))
	h.add_child(Style.button("?", func() -> void: HelpCenter.open(self, "forja_especies"), 40))
	ForgeCommon.back_button(h, func() -> Dictionary: return {"especie_criada": _orig_id} if Forja.registry.has(_orig_id) else {})
	h.add_child(Style.button("✕", func(): Forja.goto(MENU), 40))


func _fill_pick() -> void:
	_pick.clear()
	_pick_ids = []
	for d in Forja.registry.list_by_origin("especie"):
		_pick.add_item("%s — %s" % [Forja.registry.label_with_origin(d), str(Species.rules().get("niveis", {}).get(Species.level(d), {}).get("rotulo", ""))])
		_pick_ids.append(str(d.id))
		if str(d.id) == _orig_id:
			_pick.select(_pick.item_count - 1)
	if _orig_id.is_empty() or not _orig_id in _pick_ids:
		_pick.add_item("%s (nova, ainda não salva)" % str(cur.get("nome", "?")))
		_pick_ids.append("")
		_pick.select(_pick.item_count - 1)


func _line(text: String, cb: Callable, placeholder: String = "") -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.placeholder_text = placeholder
	le.text_changed.connect(cb)
	return le


func _option(items: Array, selected: String, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	for i in items.size():
		ob.add_item(str(items[i][1]))
		if str(items[i][0]) == selected:
			ob.select(i)
	ob.item_selected.connect(func(i: int) -> void: cb.call(str(items[i][0])))
	return ob


func _note(v: VBoxContainer, text: String) -> void:
	var l := Style.label(text, 12, Style.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 300
	v.add_child(l)


func _refresh() -> void:
	_fill_pick()
	_update_status()
	for c in left.get_children():
		c.queue_free()
	for c in right.get_children():
		c.queue_free()
	var R := Species.rules()
	var civ := Species.civilized(cur)
	var an := str(cur.get("anatomia", "humanoide"))
	var a := Species.anatomy(an)
	# ---------------- o essencial (modo simples)
	ForgeCommon.section(left, "O que é")
	ForgeCommon.row(left, "Nome", _line(str(cur.get("nome", "")), func(t: String) -> void: cur.nome = t; _change(false)), 110)
	ForgeCommon.row(left, "No plural", _line(str(cur.get("plural", "")), func(t: String) -> void: cur.plural = t; _change(false), "ex.: lobos-cinza"), 110)
	var niveis := []
	for k in Species.NIVEIS:
		niveis.append([k, str(R.get("niveis", {}).get(k, {}).get("rotulo", k))])
	ForgeCommon.row(left, "Nível", _option(niveis, Species.level(cur), func(k: String) -> void:
		cur.nivel = k
		_ensure()
		_change(false, true)), 110)
	_note(left, str(R.get("niveis", {}).get(Species.level(cur), {}).get("ajuda", "")))
	var anats := []
	for k in Species.ANATOMIAS:
		anats.append([k, str(Species.anatomy(k).get("rotulo", k))])
	ForgeCommon.row(left, "Anatomia", _option(anats, an, func(k: String) -> void:
		cur.anatomia = k
		var lim: Array = Species.anatomy(k).get("altura", [0.5, 3.0])
		var hh := clampf(_height(), float(lim[0]), minf(float(lim[1]), 12.0))
		cur.tamanho.altura = [snappedf(hh * 0.93, 0.01), snappedf(hh * 1.07, 0.01)]
		_change(true, true)), 110)
	_note(left, str(a.get("ajuda", "")))
	ForgeCommon.section(left, "Tamanho e aparência")
	var lim2: Array = a.get("altura", [0.5, 3.0])
	ForgeCommon.row(left, "Altura (m)", ForgeCommon.slider(float(lim2[0]), minf(float(lim2[1]), 12.0), 0.05, _height(), func(v: float) -> void:
		cur.tamanho.altura = [snappedf(v * 0.93, 0.01), snappedf(v * 1.07, 0.01)]
		_change()), 110)
	ForgeCommon.row(left, "Corpulência", ForgeCommon.slider(0.6, 1.8, 0.05, float(cur.tamanho.get("largura", 1.0)), func(v: float) -> void: cur.tamanho.largura = v; _change()), 110)
	var ch := HBoxContainer.new()
	for k in [["pele", "Corpo"], ["detalhe", "Detalhe"], ["olhos", "Olhos"]]:
		ch.add_child(Style.label(str(k[1]), 12, Style.TEXT_DIM))
		ch.add_child(ForgeCommon.color_button(Color.html(str(cur.cores[k[0]][0])), func(c: Color) -> void:
			cur.cores[k[0]][0] = "#" + c.to_html(false)
			_change()))
	left.add_child(ch)
	ForgeCommon.section(left, "Vida")
	if not civ:
		left.add_child(Style.label("Bicho de ninho não envelhece: estas idades só valem se a espécie virar povo.", 11, Style.TEXT_DIM))
	ForgeCommon.row(left, "Vive até (anos)", ForgeCommon.slider(40.0 if civ else 2.0, 500.0, 1.0, minf(Species.max_age(cur), 500.0), func(v: float) -> void:
		cur.vida.maxima = int(v)
		cur.vida.maturidade = mini(int(cur.vida.get("maturidade", 10)), int(v * 0.5))
		_change(false)), 130)
	ForgeCommon.row(left, "Adulto aos (anos)", ForgeCommon.slider(0.0, 18.0 if civ else 60.0, 1.0, Species.maturity(cur), func(v: float) -> void: cur.vida.maturidade = int(v); _change(false)), 130)
	if civ:
		_note(left, "Em povos, ninguém namora, casa ou luta antes dos 18 e dos 16 anos, seja qual for a espécie.")
	if not advanced():
		_note(left, "Modo simples: o resto (reprodução, dieta, habitat, traços, propriedades, poderes, cultura, ninho) já tem um padrão que funciona. Troque para o modo avançado, lá em cima, para mexer.")
	else:
		_advanced(R, civ)
	# ---------------- direita: resumo e pôr no universo
	_right(R, civ, a)
	_rebuild = true


func _advanced(R: Dictionary, civ: bool) -> void:
	ForgeCommon.section(left, "Reprodução, dieta e habitat")
	var reps := []
	for k in R.get("reproducoes", {}):
		reps.append([k, str(R.reproducoes[k])])
	ForgeCommon.row(left, "Reprodução", _option(reps, str(cur.reproducao.get("tipo", "ninhada")), func(k: String) -> void: cur.reproducao.tipo = k; _change(false, true)), 110)
	if not civ and str(cur.reproducao.get("tipo", "")) != "nenhuma":
		var lit: Array = cur.reproducao.get("filhotes", [2, 4])
		ForgeCommon.row(left, "Filhotes por vez", ForgeCommon.slider(1.0, 12.0, 1.0, float(lit[lit.size() - 1]), func(v: float) -> void:
			cur.reproducao.filhotes = [maxi(1, int(v) - 2), int(v)]
			_change(false)), 130)
		ForgeCommon.row(left, "A cada (dias)", ForgeCommon.slider(30.0, 720.0, 10.0, float(cur.reproducao.get("intervalo_dias", 160)), func(v: float) -> void: cur.reproducao.intervalo_dias = int(v); _change(false)), 130)
	var diets := []
	for k in R.get("dietas", {}):
		diets.append([k, str(R.dietas[k])])
	ForgeCommon.row(left, "Dieta", _option(diets, str(cur.get("dieta", "onivoro")), func(k: String) -> void: cur.dieta = k; _change(false)), 110)
	left.add_child(Style.label("Habitat (onde vive bem; nenhum marcado = qualquer lugar)", 12, Style.TEXT_DIM))
	var hb := HFlowContainer.new()
	for bio in ProcLibrary.shared().section("biomas").keys():
		var cb := CheckBox.new()
		cb.text = str(ProcLibrary.shared().section("biomas")[bio].get("rotulo", bio))
		cb.button_pressed = str(bio) in cur.habitat
		cb.toggled.connect(func(on: bool) -> void:
			(cur.habitat as Array).erase(str(bio))
			if on:
				(cur.habitat as Array).append(str(bio))
			_change(false))
		hb.add_child(cb)
	left.add_child(hb)
	ForgeCommon.section(left, "Traços e propriedades padrão")
	left.add_child(Style.label("Traços são descrição (aparecem na ficha e no bestiário); não mudam regra.", 11, Style.TEXT_DIM))
	ForgeCommon.row(left, "Traços", _line(", ".join(PackedStringArray(cur.tracos)), func(t: String) -> void:
		cur.tracos = Array(t.split(",", false)).map(func(x: String) -> String: return x.strip_edges()).filter(func(x: String) -> bool: return not x.is_empty())
		_change(false), "ex.: feroz, territorial"), 110)
	var P: Dictionary = cur.propriedades
	if civ:
		_note(left, "Em povos, as propriedades multiplicam o padrão do universo (1 = igual a um humano). A ficha de cada personagem ainda manda.")
		for k in [["forca", "Força ×"], ["resistencia", "Resistência ×"], ["velocidade", "Velocidade ×"], ["integridade_max", "Vida ×"]]:
			ForgeCommon.row(left, str(k[1]), ForgeCommon.slider(0.4, 3.0, 0.05, float(P.get(k[0], {}).get("mult", 1.0)), func(v: float) -> void:
				if is_equal_approx(v, 1.0):
					P.erase(k[0])
					if k[0] == "integridade_max":
						P.erase("integridade")
				else:
					P[k[0]] = {"mult": v}
					if k[0] == "integridade_max":
						P["integridade"] = {"mult": v}
				_change(false)), 130)
	else:
		for k in [["forca", "Força", 4.0, 400.0, 24.0], ["integridade_max", "Vida", 40.0, 6000.0, 240.0], ["resistencia", "Resistência", 0.0, 200.0, 12.0]]:
			ForgeCommon.row(left, str(k[1]), ForgeCommon.slider(float(k[2]), float(k[3]), 1.0, float(P.get(k[0], {}).get("base", k[4])), func(v: float) -> void:
				P[k[0]] = {"base": v}
				if k[0] == "integridade_max":
					P["integridade"] = {"base": v}
				_change(false)), 110)
	ForgeCommon.section(left, "Poderes inatos")
	var pw := OptionButton.new()
	var pids := []
	pw.add_item("acrescentar um poder da biblioteca…")
	for d in Forja.listed("poder", ""):
		pw.add_item(Forja.registry.label_with_origin(d))
		pids.append(str(d.id))
	pw.item_selected.connect(func(i: int) -> void:
		if i > 0 and not str(pids[i - 1]) in cur.poderes:
			(cur.poderes as Array).append(str(pids[i - 1]))
			_change(false, true))
	left.add_child(pw)
	for pid in (cur.poderes as Array).duplicate():
		var ph := HBoxContainer.new()
		var pl := Style.label("• " + str(Forja.registry.get_def(str(pid)).get("nome", pid)), 13)
		pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ph.add_child(pl)
		ph.add_child(Style.button("tirar", func() -> void: (cur.poderes as Array).erase(pid); _change(false, true), 28))
		left.add_child(ph)
	if (cur.poderes as Array).is_empty():
		_note(left, "Nenhum: todo indivíduo da espécie nasce só com o corpo. Poder inato vale para todos dela.")
	if civ:
		ForgeCommon.section(left, "Cultura padrão")
		var cult: Dictionary = cur.cultura
		var own := typeof(cult.get("nomes", "")) == TYPE_DICTIONARY
		var cults := [["", "nomes como os de qualquer cultura"]]
		for k in ProcLibrary.shared().section("culturas").keys():
			cults.append([k, "nomes da cultura “%s”" % k])
		cults.append(["*", "sílabas próprias (escreva abaixo)"])
		ForgeCommon.row(left, "Nomes", _option(cults, "*" if own else str(cult.get("nomes", "")), func(k: String) -> void:
			cult.nomes = {"inicio": ["Ka", "Ro", "Mi"], "meio": ["la", "en"], "fim": ["dor", "is"]} if k == "*" else k
			_change(false, true)), 80)
		if own:
			for part in [["inicio", "Começo"], ["meio", "Meio"], ["fim", "Fim"]]:
				ForgeCommon.row(left, str(part[1]), _line(", ".join(PackedStringArray(cult.nomes.get(part[0], []))), func(t: String) -> void:
					cult.nomes[part[0]] = Array(t.split(",", false)).map(func(x: String) -> String: return x.strip_edges()).filter(func(x: String) -> bool: return not x.is_empty())
					_change(false), "sílabas separadas por vírgula"), 80)
			var ex := PackedStringArray()
			for i in 4:
				ex.append(Species.name_for(cur, ProcRng.new(100 + i)))
			_note(left, "Exemplos de nomes: %s." % ", ".join(ex))
		var arqs := []
		for k in R.get("arquiteturas", {}):
			arqs.append([k, str(R.arquiteturas[k].get("rotulo", k))])
		ForgeCommon.row(left, "Construções", _option(arqs, str(cult.get("arquitetura", "padrao")), func(k: String) -> void: cult.arquitetura = k; _change(false)), 110)
		left.add_child(Style.label("Valores são descrição do povo; ainda não mudam o comportamento.", 11, Style.TEXT_DIM))
		ForgeCommon.row(left, "Valores", _line(", ".join(PackedStringArray(cult.get("valores", []))), func(t: String) -> void:
			cult.valores = Array(t.split(",", false)).map(func(x: String) -> String: return x.strip_edges()).filter(func(x: String) -> bool: return not x.is_empty())
			_change(false), "ex.: honra, família"), 110)
	else:
		ForgeCommon.section(left, "Ninho e perigo")
		ForgeCommon.row(left, "Como se chama", _line(str(cur.ninho.get("rotulo", "ninho")), func(t: String) -> void: cur.ninho.rotulo = t; _change(false), "ninho, covil, toca…"), 130)
		ForgeCommon.row(left, "Bando ao surgir", ForgeCommon.slider(1.0, 12.0, 1.0, float(cur.ninho.get("inicial", 5)), func(v: float) -> void: cur.ninho.inicial = int(v); _change(false)), 130)
		ForgeCommon.row(left, "Perigo", ForgeCommon.slider(0.3, 3.0, 0.1, float(cur.get("perigo", 1.0)), func(v: float) -> void: cur.perigo = v; _change(false)), 130)
	ForgeCommon.section(left, "Descrição")
	var te := TextEdit.new()
	te.text = str(cur.get("descricao", ""))
	te.custom_minimum_size.y = 64
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text_changed.connect(func() -> void: cur.descricao = te.text; _change(false))
	left.add_child(te)


func _right(R: Dictionary, civ: bool, a: Dictionary) -> void:
	ForgeCommon.section(right, "Vitrine")
	var ph := HBoxContainer.new()
	ph.add_child(Style.button("Parado", func() -> void: _pose = "idle"; actor.preview_pose = "idle", 30))
	ph.add_child(Style.button("Andando e atacando", func() -> void: _pose = "acao"; actor.preview_pose = "acao", 30))
	right.add_child(ph)
	_note(right, "Arraste com o botão direito para girar.")
	ForgeCommon.section(right, "Pelo corpo que tem")
	var gs := PackedStringArray()
	for g in a.get("golpes", []):
		gs.append(str(g.get("rotulo", g.get("id", ""))))
	_note(right, "Golpes: %s." % (", ".join(gs) if not gs.is_empty() else "os de gente (soco, chute, arma na mão)"))
	var regs: Variant = Species.regions(str(cur.get("anatomia", "")))
	_note(right, "Onde equipa: %s." % ("como gente (cabeça, tronco, mãos…)" if regs == null else (", ".join(PackedStringArray(regs)).replace("pescoco", "pescoço") if not (regs as Array).is_empty() else "em lugar nenhum")))
	if bool(a.get("voa", false)):
		_note(right, "Voa.")
	ForgeCommon.section(right, "Pôr no universo")
	var reg := Forja.registry
	var mine := reg.list_by_origin("universo").filter(func(u: Dictionary) -> bool: return not reg.is_base(str(u.id)))
	if mine.is_empty():
		_note(right, "Você ainda não tem um universo seu. Crie um no menu (Jogar → Meu Universo → “+ Criar”) e volte aqui.")
	elif _dirty or not reg.has(_orig_id):
		_note(right, "Salve a espécie primeiro: só o que está na biblioteca entra num universo.")
	else:
		if _uni_sel.is_empty() or not reg.has(_uni_sel):
			_uni_sel = str(Forja.settings.get("universo_principal", ""))
			if not mine.any(func(u: Dictionary) -> bool: return str(u.id) == _uni_sel):
				_uni_sel = str(mine[0].id)
		var us := []
		for u in mine:
			us.append([str(u.id), str(u.nome)])
		ForgeCommon.row(right, "Universo", _option(us, _uni_sel, func(k: String) -> void: _uni_sel = k; _refresh.call_deferred()), 80)
		var s := UniverseSession.open(reg, _uni_sel)
		var rs := []
		for r in s.regions():
			rs.append([str(r.id), str(r.get("nome", r.id))])
		if civ:
			var nm := LineEdit.new()
			nm.placeholder_text = "nome do povoado novo"
			nm.text = "%s de %s" % [["Vila", "Forte", "Porto", "Alto"][absi(hash(str(cur.nome))) % 4], Species.name_for(cur, ProcRng.new(absi(hash(str(cur.nome)))))]
			ForgeCommon.row(right, "Povoado", nm, 80)
			var bios := []
			for bio in ProcLibrary.shared().section("biomas").keys():
				bios.append([str(bio), str(ProcLibrary.shared().section("biomas")[bio].get("rotulo", bio))])
			var bsel := [str((cur.habitat as Array)[0]) if not (cur.habitat as Array).is_empty() else "cidade"]
			ForgeCommon.row(right, "Lugar", _option(bios, bsel[0], func(k: String) -> void: bsel[0] = k), 80)
			var qn := [12.0]
			ForgeCommon.row(right, "Moradores", ForgeCommon.slider(4.0, 30.0, 1.0, 12.0, func(v: float) -> void: qn[0] = v), 80)
			right.add_child(Style.accent_button("Fundar povoado desta espécie", func() -> void:
				var s2 := UniverseSession.open(reg, _uni_sel)
				var r := s2.social().hand.found_town(_orig_id, nm.text, bsel[0], int(qn[0]))
				if bool(r.ok):
					s2.save()
					_place_msg = "%s fundado em “%s”, com %d %s. Veja em Meu Universo." % [nm.text, str(reg.get_def(_uni_sel).nome), (r.instancias as Array).size(), Species.plural(cur)]
				else:
					_place_msg = "Não deu: %s" % str(r.get("erro", ""))
				_refresh.call_deferred(), 40))
			_note(right, "Cria um lugar novo no universo, da espécie, com famílias e ofícios. Depois você também pode povoar qualquer lugar com ela em Meu Universo → Espécies.")
		else:
			var rsel := [str(rs[0][0]) if not rs.is_empty() else ""]
			ForgeCommon.row(right, "Perto de", _option(rs, rsel[0], func(k: String) -> void: rsel[0] = k), 80)
			right.add_child(Style.accent_button("Pôr um %s aqui" % str(cur.ninho.get("rotulo", "ninho")), func() -> void:
				var s2 := UniverseSession.open(reg, _uni_sel)
				var r := s2.social().hand.place_nest(_orig_id, rsel[0])
				if bool(r.ok):
					s2.save()
					_place_msg = "%s de %s posto perto de %s. Com o tempo ele cresce, passa fome e ataca." % [str(cur.ninho.get("rotulo", "ninho")).capitalize(), Species.plural(cur), str(s2.region(rsel[0]).get("nome", ""))]
				else:
					_place_msg = "Não deu: %s" % str(r.get("erro", ""))
				_refresh.call_deferred(), 40))
			_note(right, "O bando vive perto do lugar: cresce, caça, migra quando lota e desce sobre a vila com fome. Aparece de corpo inteiro quando você está lá.")
	if not _place_msg.is_empty():
		var pm := Style.label(_place_msg, 13, Style.OK if not _place_msg.begins_with("Não deu") else Style.WARN)
		pm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pm.custom_minimum_size.x = 300
		right.add_child(pm)
	_status = ForgeCommon.status_label()
	_status.custom_minimum_size.x = 300
	right.add_child(_status)
	if Forja.registry.is_base(_orig_id):
		_say("Esta espécie vem com a FORJA (só leitura). Mexa à vontade: ao salvar, vira uma cópia sua.")


## Testar agora: no Laboratório, contra um bicho da espécie (fera) ou jogando com alguém dela (povo).
func _test() -> void:
	var back := {"cena": "res://scenes/forja_especies.tscn", "nav": {"especie": _orig_id}, "rotulo": "Forja de Espécies"}
	var sp := cur.duplicate(true)
	if Species.civilized(sp):
		if _dirty or not Forja.registry.has(_orig_id):
			if not _save():
				return
		var g := HeroSheetGenerator.new(Forja.registry)
		var sheets := g.generate(absi(hash(_orig_id)), {"tipo": "herois", "quantidade": 1, "especie": _orig_id})
		var d := g.to_def(sheets[0], {}, sheets)
		Forja.goto(ARENA, {"modo": "laboratorio", "teste_entidade": d, "oponentes": ["base:especie.lobo_cinza"], "voltar": back})
	else:
		Forja.goto(ARENA, {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": [sp, sp], "voltar": back})


func _process(delta: float) -> void:
	_t += delta
	if _rebuild:
		_rebuild = false
		actor.preview_pose = _pose
		actor.build(null, _body())
		if actor.aura != null:
			actor.aura.emitting = false
		# A câmera se afasta com o tamanho, para o corpo inteiro caber.
		var h := _height()
		var span := maxf(h, 1.2) * (2.2 if str(cur.get("anatomia", "")) == "serpente" else 1.0)
		var cam: Camera3D = _stage.camera
		cam.position = Vector3(0.05, 0.6 + span * 0.55, 3.2 + span * 1.9)
		cam.look_at(Vector3(0.05, 0.31 + h * 0.5, 0))
	actor.rotation.y = lerp_angle(actor.rotation.y, _yaw + sin(_t * 0.25) * 0.15, clampf(delta * 5.0, 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode == KEY_S:
		_save()
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		_yaw += event.relative.x * 0.01
