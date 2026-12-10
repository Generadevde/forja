extends Control
## Gerador de personagens (anexo 04.1, T02). Fluxo: universo e quantidade → tema, escala,
## restrições e aleatoriedade → fichas candidatas → refazer só o que quiser ou travar o aprovado
## → validar (e corrigir) → aprovar uma por uma ou em lote → lugar de entrada e se será
## controlável → instância persistente no universo. Gerar, refazer, travar, guardar rascunho ou
## descartar NÃO mudam o mundo; só "Aprovar" grava.

const MENU := "res://scenes/main_menu.tscn"
const SELF := "res://scenes/gerador_personagens.tscn"
const UNIVERSE := "res://scenes/universo.tscn"
const ARENA := "res://scenes/arena.tscn"
## Campos que dá para refazer/travar na ficha, com rótulo.
const ROWS := [["perfil", "Perfil"], ["genero", "Gênero"], ["especie", "Espécie"], ["idade", "Idade"], ["lugar", "Lugar"],
	["valores", "Valores"], ["desejo", "Desejo"], ["conflito", "Conflito"], ["limitacao", "Limitação"], ["origem_poder", "Origem do poder"],
	["experiencias", "Passado"], ["poder", "Poder"], ["aparencia", "Aparência"], ["equipamento", "Equipamento"]]

var gen: HeroSheetGenerator
var session: UniverseSession
var universe_id := ""
var sheets: Array = []
var opts := {"tipo": "herois", "quantidade": 3, "perfil": "", "tema": "", "escala": "super", "aleatoriedade": 0.5, "tragedia": true, "limitacoes": true}
var seed_value := 0
var _cards: VBoxContainer
var _status: Label
var _region := ""
var _controlavel := true
var _marked := {}


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	universe_id = str(Forja.nav.get("universo", Forja.settings.get("universo_principal", "base:universo.exemplos")))
	if Forja.registry.get_def(universe_id).is_empty():
		universe_id = "base:universo.exemplos"
	session = UniverseSession.open(Forja.registry, universe_id, "user://forja/universos")
	gen = HeroSheetGenerator.new(Forja.registry)
	# Voltando do Laboratório: as fichas vêm junto (nada foi gravado).
	if Forja.nav.get("fichas") is Array:
		sheets = Forja.nav.fichas
		opts.merge(Forja.nav.get("opcoes", {}), true)
		seed_value = int(Forja.nav.get("seed", 0))
		_marked = Forja.nav.get("marcadas", {})
	if seed_value == 0:
		seed_value = randi() % 100000
	_region = str(session.regions()[0].get("id", ""))
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 46
	bar.add_child(Style.title("  Gerador de personagens — %s" % str(session.universe_def().get("nome", universe_id)), 18))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(pad)
	ForgeCommon.back_button(bar)
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "gerador_personagens"), 34))
	bar.add_child(Style.button("Universo", func() -> void: Forja.goto(UNIVERSE, {}), 34))
	bar.add_child(Style.button("Menu", func() -> void: Forja.goto(MENU), 34))
	root.add_child(bar)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var ls := ScrollContainer.new()
	ls.custom_minimum_size.x = 330
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.add_child(left)
	body.add_child(ls)
	_options(left)
	var rs := ScrollContainer.new()
	rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards = VBoxContainer.new()
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 10)
	rs.add_child(_cards)
	body.add_child(rs)
	_status = Style.label("", 13, Style.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	if sheets.is_empty():
		_say("Escolha o que gerar e aperte Gerar. Nada entra no universo até você aprovar.", Style.TEXT_DIM)
	_build_cards()


func _say(t: String, c: Color) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


# ------------------------------------------------------------------ opções

func _options(v: VBoxContainer) -> void:
	ForgeCommon.section(v, "O que gerar")
	var tipo := OptionButton.new()
	var tipos: Array = HeroSheetGenerator.TIPOS.keys()
	for k in tipos:
		tipo.add_item(str(HeroSheetGenerator.TIPOS[k]))
		if str(k) == str(opts.tipo):
			tipo.select(tipo.item_count - 1)
	tipo.item_selected.connect(func(i: int) -> void: opts.tipo = str(tipos[i]))
	ForgeCommon.row(v, "Tipo", tipo, 110)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 12
	qty.value = int(opts.quantidade)
	qty.value_changed.connect(func(x: float) -> void: opts.quantidade = int(x))
	ForgeCommon.row(v, "Quantidade", qty, 110)
	var perfil := OptionButton.new()
	var pks: Array = [""] + gen.bio.get("perfis", {}).keys()
	for k in pks:
		perfil.add_item("qualquer" if str(k).is_empty() else str(gen.bio.perfis[k].rotulo))
		if str(k) == str(opts.perfil):
			perfil.select(perfil.item_count - 1)
	perfil.item_selected.connect(func(i: int) -> void: opts.perfil = str(pks[i]))
	ForgeCommon.row(v, "Perfil", perfil, 110)
	var tema := OptionButton.new()
	var tks: Array = [""] + gen.lib.section("temas").keys()
	for k in tks:
		tema.add_item("qualquer" if str(k).is_empty() else str(gen.lib.section("temas")[k].get("rotulo", k)))
		if str(k) == str(opts.tema):
			tema.select(tema.item_count - 1)
	tema.item_selected.connect(func(i: int) -> void: opts.tema = str(tks[i]))
	ForgeCommon.row(v, "Tema do poder", tema, 110)
	var esc := OptionButton.new()
	var eks: Array = gen.lib.section("escalas").keys()
	for k in eks:
		esc.add_item(str(gen.lib.section("escalas")[k].get("rotulo", k)))
		if str(k) == str(opts.escala):
			esc.select(esc.item_count - 1)
	esc.item_selected.connect(func(i: int) -> void: opts.escala = str(eks[i]))
	ForgeCommon.row(v, "Escala (potencial)", esc, 110)
	v.add_child(Style.label("Aleatoriedade", 12, Style.TEXT_DIM))
	v.add_child(ForgeCommon.slider(0.0, 1.0, 0.05, float(opts.aleatoriedade), func(x: float) -> void: opts.aleatoriedade = x))
	for pair in [["tragedia", "Permitir passado trágico"], ["limitacoes", "Limitações e pontos fracos"]]:
		var cb := CheckBox.new()
		cb.text = str(pair[1])
		cb.button_pressed = bool(opts[pair[0]])
		cb.toggled.connect(func(on: bool) -> void: opts[pair[0]] = on)
		v.add_child(cb)
	var sh := HBoxContainer.new()
	var se := LineEdit.new()
	se.text = str(seed_value)
	se.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	se.text_submitted.connect(func(t: String) -> void: seed_value = int(t))
	se.focus_exited.connect(func() -> void: seed_value = int(se.text))
	sh.add_child(Style.label("semente ", 12, Style.TEXT_DIM))
	sh.add_child(se)
	sh.add_child(Style.button("🎲", func() -> void:
		seed_value = randi() % 100000
		se.text = str(seed_value), 30))
	v.add_child(sh)
	v.add_child(Style.accent_button("GERAR FICHAS", func() -> void: _generate()))
	ForgeCommon.section(v, "Entrar no universo")
	var reg := OptionButton.new()
	var rids := []
	for r in session.regions():
		reg.add_item(str(r.get("nome", r.id)))
		rids.append(str(r.id))
		if str(r.id) == _region:
			reg.select(reg.item_count - 1)
	reg.item_selected.connect(func(i: int) -> void: _region = str(rids[i]))
	ForgeCommon.row(v, "Lugar", reg, 110)
	var ctl := CheckBox.new()
	ctl.text = "Controlável (aparece em \"Entrar controlando\")"
	ctl.button_pressed = _controlavel
	ctl.toggled.connect(func(on: bool) -> void: _controlavel = on)
	v.add_child(ctl)
	v.add_child(Style.accent_button("Aprovar marcados", func() -> void: _approve(_marked.keys())))
	v.add_child(Style.button("Guardar rascunho", func() -> void:
		var err := HeroSheetGenerator.save_draft(sheets)
		_say("Rascunho guardado (fora do mundo)." if err == OK else "Falha: %s" % error_string(err), Style.OK if err == OK else Style.WARN), 32))
	v.add_child(Style.button("Abrir rascunho", func() -> void:
		var back := HeroSheetGenerator.load_draft()
		if back.is_empty():
			_say("Nenhum rascunho guardado.", Style.TEXT_DIM)
			return
		sheets = back
		_marked = {}
		_build_cards()
		_say("Rascunho aberto: %d ficha(s)." % sheets.size(), Style.TEXT_DIM), 32))
	v.add_child(Style.button("Descartar tudo", func() -> void:
		sheets = []
		_marked = {}
		_build_cards()
		_say("Fichas descartadas. Nada mudou no universo.", Style.TEXT_DIM), 32))


func _generate() -> void:
	var o := opts.duplicate(true)
	o.universo = universe_id
	sheets = gen.generate(seed_value, o)
	_marked = {}
	_say("%d ficha(s) geradas (semente %d). Refaça o que quiser, trave o que gostou e aprove." % [sheets.size(), seed_value], Style.TEXT)
	_build_cards()


# ------------------------------------------------------------------ fichas

func _build_cards() -> void:
	for c in _cards.get_children():
		c.queue_free()
	if sheets.is_empty():
		var hint := Style.label("Nenhuma ficha. Os perfis (sobrevivente, aprendiz, guardião, renegado, entidade antiga, pessoa comum) são sementes, não classes: tudo na ficha pode ser refeito, travado ou escrito à mão.", 13, Style.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cards.add_child(hint)
		return
	for sh in sheets:
		_cards.add_child(_card(sh))


func _card(sh: Dictionary) -> Control:
	var c: Dictionary = sh.campos
	var p := Style.panel(12)
	var v := VBoxContainer.new()
	p.add_child(v)
	var head := HBoxContainer.new()
	var mark := CheckBox.new()
	mark.button_pressed = _marked.has(int(sh.indice))
	mark.disabled = bool(sh.get("aprovada", false))
	mark.toggled.connect(func(on: bool) -> void:
		if on:
			_marked[int(sh.indice)] = true
		else:
			_marked.erase(int(sh.indice)))
	head.add_child(mark)
	var nm := LineEdit.new()
	nm.text = str(c.nome)
	nm.custom_minimum_size.x = 190
	nm.text_submitted.connect(func(t: String) -> void:
		gen.set_text(sh, "nome", t, sheets)
		_build_cards())
	head.add_child(nm)
	head.add_child(_lock_btn(sh, "nome"))
	head.add_child(_redo_btn(sh, "nome"))
	var papel: Dictionary = gen.bio.get("papeis", {}).get(str(c.papel), {})
	var tag := Style.label("  %s • %s • %d anos%s" % [papel.get("rotulo", c.papel), gen.render(str(gen.bio.perfis.get(str(c.perfil), {}).get("rotulo", c.perfil)), c), int(c.idade),
		"  • APROVADO(A)" if bool(sh.get("aprovada", false)) else ""], 13, Style.OK if bool(sh.get("aprovada", false)) else Style.TEXT_DIM)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.clip_text = true
	tag.custom_minimum_size.x = 60
	head.add_child(tag)
	head.add_child(Style.button("Testar", func() -> void: _test(sh), 28))
	if not bool(sh.get("aprovada", false)):
		head.add_child(Style.accent_button("Aprovar", func() -> void: _approve([int(sh.indice)]), 28))
	v.add_child(head)
	var past := Style.label("Passado proposto (antes da simulação): " + gen.summary(sh), 13, Style.TEXT)
	past.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(past)
	var rel := gen.relations_text(sh, sheets)
	if not rel.is_empty():
		v.add_child(Style.label("Vínculos: " + ", ".join(rel), 12, Style.ACCENT_2.lightened(0.3)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	v.add_child(grid)
	for row in ROWS:
		grid.add_child(_field_row(sh, str(row[0]), str(row[1])))
	var probs: Array = sh.get("problemas", [])
	if not probs.is_empty():
		var pr := HBoxContainer.new()
		var texts := PackedStringArray()
		for x in probs:
			texts.append(str(x.texto))
		var l := Style.label("⚠ " + " ".join(texts), 12, Style.WARN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pr.add_child(l)
		pr.add_child(Style.button("Corrigir", func() -> void:
			gen.fix(sh, sheets)
			_say("Ficha de %s corrigida." % sh.campos.nome if (sh.problemas as Array).is_empty() else "Sobrou: %s" % sh.problemas[0].texto, Style.TEXT_DIM)
			_build_cards(), 26))
		v.add_child(pr)
	return p


func _field_row(sh: Dictionary, f: String, label: String) -> Control:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_lock_btn(sh, f))
	h.add_child(_redo_btn(sh, f))
	var l := Style.label("%s: %s" % [label, _value_text(sh, f)], 12, Style.TEXT_DIM if not f in sh.travados else Style.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if f == "aparencia":
		# Cores de verdade, não códigos.
		var co: Dictionary = sh.campos.aparencia.get("cores", {})
		for k in ["pele", "cabelo", "roupa", "detalhe"]:
			var sw := ColorRect.new()
			sw.color = Color.html(str(co.get(k, "#808080")))
			sw.custom_minimum_size = Vector2(14, 14)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sw.tooltip_text = k
			h.add_child(sw)
	return h


func _value_text(sh: Dictionary, f: String) -> String:
	var c: Dictionary = sh.campos
	match f:
		"perfil":
			return gen.render(str(gen.bio.perfis.get(str(c.perfil), {}).get("rotulo", c.perfil)), c)
		"genero":
			return "feminino" if str(c.get("genero", "m")) == "f" else "masculino"
		"especie":
			return gen.render(str(gen._especie(c).get("rotulo", c.especie)), c)
		"idade":
			return "%d anos" % int(c.idade)
		"lugar":
			return "%s (%s)" % [c.lugar, c.era]
		"valores":
			return ", ".join(PackedStringArray(c.valores))
		"desejo":
			return gen.render(str(c.desejo.texto), c)
		"conflito":
			return gen.render(gen._conflict_text(c), c)
		"limitacao":
			return str(c.limitacao.get("texto", "nenhuma")) if not c.limitacao.is_empty() else "nenhuma"
		"origem_poder":
			return str(gen.bio.origens_poder.get(str(c.origem_poder), {}).get("rotulo", c.origem_poder))
		"experiencias":
			return gen.render("%d marcos, %d anos de prática" % [(c.experiencias as Array).size(), gen._years(c)], c)
		"poder":
			if c.poder.is_empty():
				return "nenhum"
			var apps := PackedStringArray()
			for a in c.poder.get("aplicacoes", []):
				apps.append(str(a.get("nome", "")))
			return "%s — %s" % [c.poder.nome, ", ".join(apps)]
		"aparencia":
			return "%.2f m, cabelo %s%s" % [float(c.aparencia.altura), c.aparencia.get("cabelo", ""), ", capa" if bool(c.aparencia.get("capa", false)) else ""]
		"equipamento":
			var names := PackedStringArray()
			for e in c.equipamento:
				names.append(str(e.def.nome))
			return ", ".join(names) if not names.is_empty() else "nada"
	return str(c.get(f, ""))


func _lock_btn(sh: Dictionary, f: String) -> Button:
	var locked: bool = f in sh.travados
	var b := Style.button("🔒", func() -> void:
		gen.lock(sh, f, not (f in sh.travados))
		_build_cards(), 26)
	b.modulate = Color(1, 1, 1, 1.0 if locked else 0.3)   # apagado = livre; aceso = travado
	b.tooltip_text = "Travado: refazer não muda este campo" if locked else "Travar este campo"
	return b


func _redo_btn(sh: Dictionary, f: String) -> Button:
	var b := Style.button("⟳", func() -> void:
		gen.reroll(sh, f, sheets)
		_build_cards(), 26)
	b.tooltip_text = "Refazer (e o que depende dele, menos o travado)"
	b.disabled = f in sh.travados or bool(sh.get("aprovada", false))
	return b


# ------------------------------------------------------------------ ações

func _approve(indices: Array) -> void:
	if indices.is_empty():
		_say("Marque as fichas que vão entrar (caixa ao lado do nome).", Style.WARN)
		return
	var r := gen.approve(sheets, indices, session, _region, _controlavel)
	if not r.ok:
		_say("Nada foi gravado: %s" % r.erro, Style.WARN)
		return
	var err := session.save()
	for i in indices:
		_marked.erase(int(i))
	var notes: PackedStringArray = r.get("notas", PackedStringArray())
	_say("Entraram no universo (%s): %d personagem(ns). %s%s" % [session.region(_region).get("nome", _region), (r.instancias as Array).size(),
		" ".join(notes), "" if err == OK else " Falha ao salvar: %s" % error_string(err)], Style.OK if err == OK else Style.WARN)
	_build_cards()


## Testa a ficha no Laboratório numa cópia descartável; as fichas voltam junto.
func _test(sh: Dictionary) -> void:
	var d := gen.to_def(sh, {}, sheets)
	# Poderes ainda não gravados vão embutidos (o personagem e o artefato aceitam a definição inteira).
	if not sh.campos.poder.is_empty():
		for spec in d.get("itens_iniciais", []):
			for g in spec.item_def.get("poderes", []):
				if str(g.get("poder", "")) == str(sh.campos.poder.id):
					g.poder = sh.campos.poder.duplicate(true)
	Forja.goto(ARENA, {"modo": "laboratorio", "teste_entidade": d, "oponentes": ["base:entidade.boneco"],
		"voltar": {"cena": SELF, "rotulo": "gerador", "nav": {"universo": universe_id, "fichas": sheets, "opcoes": opts, "seed": seed_value, "marcadas": _marked}}})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ajuda"):
		HelpCenter.open(self, "gerador_personagens")
