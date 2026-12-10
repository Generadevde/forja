extends Control
## "Nova história" (Início): ideia → herói e vilão → acontecimento → viver → filmar, usando as
## ferramentas que já existem (biblioteca, Forja de Personagem, Forja de Eventos no modo simples,
## Meu Universo, Cinema). Dá para pular etapas e voltar. O andamento fica no universo (StoryPath).

const SELF := "res://scenes/nova_historia.tscn"
const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"
const FORGE := "res://scenes/forja_personagem.tscn"
const EVENTS := "res://scenes/forja_eventos.tscn"
const CINEMA := "res://scenes/cinema.tscn"
const NOMES := ["1 Ideia", "2 Herói e vilão", "3 Acontecimento", "4 Viver", "5 Filmar"]

var session: UniverseSession
var h: Dictionary = {}
var step := 0
var _box: VBoxContainer
var _steps: HBoxContainer
var _status: Label


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var uid := str(Forja.settings.get("universo_principal", "base:universo.exemplos"))
	if Forja.registry.get_def(uid).is_empty():
		uid = "base:universo.exemplos"
	session = UniverseSession.open(Forja.registry, uid)
	var nav: Dictionary = Forja.nav
	h = StoryPath.find(session, str(nav.get("historia", "")))
	if not h.is_empty():
		# volta de uma ferramenta: o que foi criado lá entra na história
		if nav.has("entidade_criada") and not str(nav.entidade_criada).is_empty():
			h[str(nav.get("papel", "heroi"))] = str(nav.entidade_criada)
		if nav.has("evento_editado") and not str(nav.evento_editado).is_empty():
			h.evento = str(nav.evento_editado)
		step = maxi(0, StoryPath.ETAPAS.find(str(nav.get("etapa", h.get("etapa", "ideia")))))
		session.save()
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_right = -24
	root.offset_top = 12
	root.offset_bottom = -12
	add_child(root)
	var bar := HBoxContainer.new()
	bar.add_child(Style.title("Nova história", 26))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(pad)
	bar.add_child(Style.label("Universo: %s  " % str(session.universe_def().get("nome", uid)), 13, Style.TEXT_DIM))
	bar.add_child(Style.button("Voltar ao menu", func() -> void:
		session.save()
		Forja.goto(MENU), 34))
	root.add_child(bar)
	_steps = HBoxContainer.new()
	root.add_child(_steps)
	_status = Style.label("", 13, Style.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 8)
	sc.add_child(_box)
	var foot := HBoxContainer.new()
	foot.add_child(Style.button("◀ Etapa anterior", func() -> void: _go(step - 1), 38))
	var pad2 := Control.new()
	pad2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(pad2)
	foot.add_child(Style.button("Pular esta etapa ▶", func() -> void: _go(step + 1), 38))
	root.add_child(foot)
	_build()


func _say(t: String, c: Color = Style.GOLD) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


func _go(i: int) -> void:
	if h.is_empty() and i > 0:
		_say("Escreva a ideia primeiro (ou escolha uma história para continuar).", Style.WARN)
		return
	step = clampi(i, 0, NOMES.size() - 1)
	if not h.is_empty():
		h.etapa = StoryPath.ETAPAS[step]
		session.save()
	_build()


func _lbl(t: String, size: int = 14, c: Color = Style.TEXT) -> Label:
	var l := Style.label(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)
	return l


func _build() -> void:
	for c in _steps.get_children():
		c.queue_free()
	for i in NOMES.size():
		var idx := i
		var b := Style.button(NOMES[i] + (" ✓" if _done(i) else ""), func() -> void: _go(idx), 34)
		if i == step:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
		_steps.add_child(b)
	for c in _box.get_children():
		c.queue_free()
	match step:
		0: _idea()
		1: _cast()
		2: _event()
		3: _live()
		4: _film()


func _done(i: int) -> bool:
	if h.is_empty():
		return false
	match i:
		0: return not str(h.get("titulo", "")).is_empty()
		1: return not str(h.get("heroi", "")).is_empty() and not str(h.get("vilao", "")).is_empty()
		2: return not str(h.get("evento", "")).is_empty() and Forja.registry.has(str(h.evento))
		3: return str(h.get("estado", "")) in ["jogado", "filmado"]
		4: return str(h.get("estado", "")) == "filmado"
	return false


# ------------------------------------------------------------------ 1. ideia

func _idea() -> void:
	_lbl("Escreva numa frase o que você quer ver acontecer. Ela vira o título e o resumo do capítulo.", 15)
	var le := LineEdit.new()
	le.placeholder_text = "ex.: Jhon Black enfrenta Vilg Bronze no mercado de Varn para recuperar a armadura roubada"
	le.text = str(h.get("ideia", ""))
	_box.add_child(le)
	var prev := _lbl("", 13, Style.TEXT_DIM)
	var title_le := LineEdit.new()
	title_le.placeholder_text = "título (pode mudar)"
	title_le.text = str(h.get("titulo", ""))
	_box.add_child(Style.label("Título do capítulo:", 13, Style.TEXT_DIM))
	_box.add_child(title_le)
	var upd := func(t: String) -> void:
		var tr := StoryPath.idea_to_title(t)
		prev.text = "Resumo: %s" % tr.resumo if not str(tr.resumo).is_empty() else ""
		if h.is_empty() or str(h.get("titulo", "")) == title_le.text or title_le.text.is_empty():
			title_le.text = str(tr.titulo)
	le.text_changed.connect(upd)
	upd.call(le.text)
	_box.add_child(Style.accent_button("Próximo: herói e vilão ▶", func() -> void:
		if le.text.strip_edges().is_empty():
			_say("Escreva a frase da ideia.", Style.WARN)
			return
		if h.is_empty():
			h = StoryPath.create(session, le.text)
		else:
			var tr := StoryPath.idea_to_title(le.text)
			h.ideia = le.text.strip_edges()
			h.resumo = tr.resumo
		if not title_le.text.strip_edges().is_empty():
			h.titulo = title_le.text.strip_edges()
		session.save()
		_say("Capítulo: %s" % h.titulo)
		_go(1), 44))
	var old := StoryPath.all(session).filter(func(x: Dictionary) -> bool: return str(x.get("estado", "")) != "filmado")
	if not old.is_empty():
		ForgeCommon.section(_box, "Ou continue uma história")
		for x in old:
			var hx: Dictionary = x
			_box.add_child(Style.button("%s — etapa %s (%s)" % [hx.titulo, hx.get("etapa", "?"), hx.get("estado", "")], func() -> void:
				h = hx
				_go(maxi(0, StoryPath.ETAPAS.find(str(hx.get("etapa", "ideia"))))), 32))


# ------------------------------------------------------------------ 2. herói e vilão

func _people(sel: String) -> OptionButton:
	var ob := OptionButton.new()
	var keep := sel if not sel.is_empty() else "base:entidade.jhon_black"
	for d in Forja.listed("entidade", keep):
		var tags: Array = d.get("tags", [])
		if "objeto" in tags or "alvo" in tags or "artefato" in tags:
			continue
		ob.add_item(Forja.registry.label_with_origin(d))
		ob.set_item_metadata(ob.item_count - 1, str(d.id))
		if str(d.id) == sel:
			ob.select(ob.item_count - 1)
	return ob


func _cast() -> void:
	_lbl("Quem é o herói e quem é o vilão deste capítulo? Escolha da biblioteca ou crie na Forja de Personagem (ela volta para cá).", 15)
	for role in [["heroi", "Herói", "base:entidade.jhon_black"], ["vilao", "Vilão", "base:entidade.vilg_bronze"]]:
		var key: String = role[0]
		if str(h.get(key, "")).is_empty():
			h[key] = role[2] if Forja.registry.has(role[2]) else ""
		var row := HBoxContainer.new()
		var l := Style.label(role[1], 15, Style.TEXT)
		l.custom_minimum_size.x = 90
		row.add_child(l)
		var ob := _people(str(h.get(key, "")))
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.item_selected.connect(func(i: int) -> void:
			h[key] = str(ob.get_item_metadata(i))
			session.save())
		if ob.selected >= 0 and str(h.get(key, "")).is_empty():
			h[key] = str(ob.get_item_metadata(ob.selected))
		row.add_child(ob)
		row.add_child(Style.button("Criar novo…", func() -> void:
			session.save()
			Forja.goto(FORGE, {"voltar": {"cena": SELF, "rotulo": "história", "nav": {"historia": str(h.id), "papel": key, "etapa": "elenco"}}}), 34))
		_box.add_child(row)
	session.save()
	_box.add_child(Style.accent_button("Próximo: o acontecimento ▶", func() -> void:
		if str(h.get("heroi", "")) == str(h.get("vilao", "")):
			_say("Herói e vilão precisam ser personagens diferentes.", Style.WARN)
			return
		_go(2), 44))


# ------------------------------------------------------------------ 3. acontecimento

func _event() -> void:
	_lbl("Monte o confronto: como o vilão aparece, onde (uma cidade do seu universo, no planeta) e se há gente por perto. Para mais detalhes, ajuste na Forja de Eventos no modo simples.", 15)
	var tipo := OptionButton.new()
	var tkeys := StoryPath.TIPOS.keys()
	for k in tkeys:
		tipo.add_item(str(StoryPath.TIPOS[k]))
		if str(k) == str(h.get("tipo", "duelo")):
			tipo.select(tipo.item_count - 1)
	tipo.item_selected.connect(func(i: int) -> void: h.tipo = str(tkeys[i]))
	ForgeCommon.row(_box, "Como", tipo, 120)
	var lugar := OptionButton.new()
	var rids := []
	for r in session.regions():
		var pl := session.region_planet(str(r.id))
		lugar.add_item("%s%s" % [r.get("nome", r.id), (" — " + str(pl.get("tipo", ""))) if pl.has("tipo") else ""])
		rids.append(str(r.id))
		if str(r.id) == str(h.get("regiao", "")):
			lugar.select(lugar.item_count - 1)
	if str(h.get("regiao", "")).is_empty() and not rids.is_empty():
		h.regiao = rids[0]
	lugar.item_selected.connect(func(i: int) -> void: h.regiao = str(rids[i]))
	ForgeCommon.row(_box, "Onde (no planeta)", lugar, 120)
	var civ := CheckBox.new()
	civ.text = "Gente comum por perto (foge quando o vilão chega)"
	civ.button_pressed = bool(h.get("civis", true))
	civ.toggled.connect(func(on: bool) -> void: h.civis = on)
	_box.add_child(civ)
	var dur := SpinBox.new()
	dur.min_value = 1
	dur.max_value = 15
	dur.value = float(h.get("duracao", 300.0)) / 60.0
	dur.suffix = "min"
	dur.value_changed.connect(func(v: float) -> void: h.duracao = v * 60.0)
	ForgeCommon.row(_box, "Tempo máximo", dur, 120)
	var make := func() -> bool:
		var hero := Forja.registry.get_def(str(h.get("heroi", "")))
		var vil := Forja.registry.get_def(str(h.get("vilao", "")))
		if hero.is_empty() or vil.is_empty():
			_say("Falta o herói ou o vilão (etapa 2).", Style.WARN)
			return false
		var place := str(session.region(str(h.regiao)).get("nome", h.regiao))
		var d := StoryPath.build_event(h, hero, vil, place)
		var probs := EventModel.from_def(d).validate(Forja.registry)
		if not probs.is_empty():
			_say("O acontecimento ficou com problemas: %s" % "; ".join(probs), Style.WARN)
			return false
		var r := StoryPath.save_event(Forja.registry, h, d)
		session.save()
		if not bool(r.get("ok", false)):
			_say("Não consegui salvar o acontecimento: %s" % str(r.get("erro", "")), Style.WARN)
			return false
		return true
	var hb := HBoxContainer.new()
	hb.add_child(Style.accent_button("Montar e seguir: viver ▶", func() -> void:
		if make.call():
			_say("Acontecimento \"%s\" pronto em %s." % [h.titulo, session.region(str(h.regiao)).get("nome", h.regiao)])
			_go(3), 44))
	hb.add_child(Style.button("Montar e ajustar na Forja de Eventos (modo simples)", func() -> void:
		if make.call():
			Forja.goto(EVENTS, {"evento": str(h.evento), "modo": "simples", "voltar": {"cena": SELF, "rotulo": "história", "nav": {"historia": str(h.id), "etapa": "viver"}}}), 44))
	_box.add_child(hb)
	if not str(h.get("evento", "")).is_empty() and Forja.registry.has(str(h.evento)):
		_lbl("Já montado: %s (montar de novo substitui)." % Forja.registry.get_def(str(h.evento)).get("nome", ""), 12, Style.TEXT_DIM)


# ------------------------------------------------------------------ 4. viver

func _live() -> void:
	var hero := Forja.registry.get_def(str(h.get("heroi", "")))
	var vil := Forja.registry.get_def(str(h.get("vilao", "")))
	_lbl("Você entra no Meu Universo como %s, na cidade de %s. O acontecimento começa logo que você chega, e o Cinema grava tudo (● REC no alto). Quando terminar, o capítulo vai para a crônica e você volta aqui para filmar." % [hero.get("nome", "o herói"), session.region(str(h.get("regiao", ""))).get("nome", "?")], 15)
	_lbl("Vilão: %s • Como: %s • Tempo máximo: %d min" % [vil.get("nome", "?"), StoryPath.TIPOS.get(str(h.get("tipo", "duelo")), ""), int(float(h.get("duracao", 300.0)) / 60.0)], 13, Style.TEXT_DIM)
	if str(h.get("estado", "")) in ["jogado", "filmado"]:
		_lbl("Já jogado: %s" % str(h.get("desfecho_texto", h.get("desfecho", ""))), 14, Style.GOLD)
	_box.add_child(Style.accent_button("▶ Viver o capítulo no Meu Universo" if not str(h.get("estado", "")) in ["jogado", "filmado"] else "▶ Viver de novo", func() -> void:
		var r := StoryPath.prepare_play(session, h)
		if r.has("erro"):
			_say("Não deu: %s" % str(r.erro), Style.WARN)
			return
		Forja.goto(ARENA, {"mundo": r.nav}), 48))


# ------------------------------------------------------------------ 5. filmar

func _film() -> void:
	if str(h.get("replay", "")).is_empty():
		_lbl("Ainda não há gravação: viva o capítulo (etapa 4) — o Cinema grava enquanto você joga.", 15)
		return
	_lbl("A gravação do capítulo vira um filme no Cinema, com os planos escolhidos pela direção automática no estilo que você quiser. Depois dá para trocar ângulos, textos e exportar o vídeo no estúdio.", 15)
	var est := OptionButton.new()
	var ekeys := AutoDirector.ESTILOS.keys()
	for k in ekeys:
		est.add_item(str(AutoDirector.ESTILOS[k].get("rotulo", k)))
	ForgeCommon.row(_box, "Estilo", est, 120)
	var hb := HBoxContainer.new()
	hb.add_child(Style.accent_button("🎬 Filmar e guardar o capítulo", func() -> void:
		_say("Dirigindo…")
		var r := StoryPath.make_film(Forja.registry, h, str(ekeys[est.selected]))
		if not bool(r.ok):
			_say("Não deu: %s" % str(r.erro), Style.WARN)
			return
		StoryPath.filmed(session, h, str(r.id))
		session.save()
		_say("Capítulo %d filmado (%d planos, %.0f s) e guardado na crônica." % [int(h.capitulo), int(r.planos), float(r.duracao)])
		_build(), 44))
	if not str(h.get("producao", "")).is_empty():
		hb.add_child(Style.button("Abrir no Cinema (ver, ajustar, exportar vídeo)", func() -> void:
			Forja.goto(CINEMA, {"cinema": str(h.producao), "voltar": {"cena": SELF, "rotulo": "história", "nav": {"historia": str(h.id), "etapa": "filmar"}}}), 44))
	_box.add_child(hb)
	if str(h.get("estado", "")) == "filmado":
		_lbl("Na crônica do universo: Capítulo %d — %s" % [int(h.get("capitulo", 0)), h.titulo], 14, Style.GOLD)
		_box.add_child(Style.button("Nova história", func() -> void:
			h = {}
			_go(0), 36))
