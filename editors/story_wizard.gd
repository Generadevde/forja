extends Control
## "Nova história" (Início e painel do universo — Etapa 3 do pedido de direção): ideia → herói e
## vilão → lugar → acontecimento → viver → filmar, usando as ferramentas que já existem
## (biblioteca, gerador de fichas, Forja de Personagem, Forja de Poderes, Laboratório, Forja de
## Eventos no modo simples, Meu Universo, Cinema). Cada passo tem "voltar", "pular" e "usar
## sugestão". O andamento é um rascunho salvo no universo (StoryPath): fechou, continua depois.

const SELF := "res://scenes/nova_historia.tscn"
const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"
const FORGE := "res://scenes/forja_personagem.tscn"
const EVENTS := "res://scenes/forja_eventos.tscn"
const CINEMA := "res://scenes/cinema.tscn"
const POWERS := "res://scenes/forja_poderes.tscn"
const NOMES := ["1 Ideia", "2 Herói e vilão", "3 Lugar", "4 Acontecimento", "5 Viver", "6 Filmar"]

var session: UniverseSession
var h: Dictionary = {}
var step := 0
var _box: VBoxContainer
var _steps: HBoxContainer
var _status: Label
var _idea_parts: Dictionary = {}     # a última ideia sugerida (de quem e de onde ela fala)
var _sug_n := {}
var _sug := 0                         # cada "usar sugestão" dá a próxima (mesma ordem sempre)
var _world_nav: Dictionary = {}       # veio do painel do universo: dá para voltar para lá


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
	if nav.get("voltar_mundo") is Dictionary:
		_world_nav = nav.voltar_mundo
	h = StoryPath.find(session, str(nav.get("historia", "")))
	if not h.is_empty():
		# volta de uma ferramenta: o que foi criado lá entra na história
		if nav.has("entidade_criada") and not str(nav.entidade_criada).is_empty():
			h[str(nav.get("papel", "heroi"))] = str(nav.entidade_criada)
		if nav.has("evento_editado") and not str(nav.evento_editado).is_empty():
			h.evento = str(nav.evento_editado)
			h.evento_ajustado = true         # você mexeu nele na Forja de Eventos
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
	bar.add_child(Style.label("Universo: ", 13, Style.TEXT_DIM))
	var uo := OptionButton.new()
	uo.fit_to_longest_item = false
	uo.clip_text = true
	uo.custom_minimum_size.x = 240
	var uids := []
	for ud in Forja.registry.list("universo"):
		uids.append(str(ud.id))
		uo.add_item(Forja.registry.label_with_origin(ud))
		if str(ud.id) == uid:
			uo.select(uo.item_count - 1)
	uo.tooltip_text = "O universo onde a história acontece e onde ficam os rascunhos. Trocar aqui muda o seu universo principal."
	uo.item_selected.connect(func(i: int) -> void:
		session.save()
		Forja.settings["universo_principal"] = str(uids[i])
		Forja.save_settings()
		var nv := {}
		if not _world_nav.is_empty() and str(_world_nav.get("universo", "")) == str(uids[i]):
			nv.voltar_mundo = _world_nav
		Forja.goto(SELF, nv))
	bar.add_child(uo)
	if not _world_nav.is_empty():
		bar.add_child(Style.button("Voltar ao Meu Universo", func() -> void:
			session.save()
			Forja.goto(ARENA, {"mundo": _world_nav}), 34))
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
	foot.add_child(Style.button("◀ Voltar um passo", func() -> void: _go(step - 1), 38))
	var fl := Style.label("   O rascunho fica salvo no universo: pode fechar e continuar depois.", 12, Style.TEXT_DIM)
	foot.add_child(fl)
	var pad2 := Control.new()
	pad2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(pad2)
	foot.add_child(Style.button("Pular este passo ▶", func() -> void: _go(step + 1), 38))
	root.add_child(foot)
	_build()


func _say(t: String, c: Color = Style.GOLD) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


func _go(i: int) -> void:
	if h.is_empty() and i > 0:
		_say("Escreva a ideia primeiro (ou escolha uma história para continuar).", Style.WARN)
		return
	if clampi(i, 0, NOMES.size() - 1) != step:
		_status.text = ""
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
		2: _place()
		3: _event()
		4: _live()
		5: _film()


func _done(i: int) -> bool:
	if h.is_empty():
		return false
	match i:
		0: return not str(h.get("titulo", "")).is_empty()
		1: return Forja.registry.has(str(h.get("heroi", ""))) and Forja.registry.has(str(h.get("vilao", ""))) and str(h.heroi) != str(h.vilao)
		2: return not session.region(str(h.get("regiao", ""))).is_empty()
		3: return not StoryPath.event_stale(Forja.registry, h)
		4: return str(h.get("estado", "")) in ["jogado", "filmado"]
		5: return str(h.get("estado", "")) == "filmado"
	return false


## A navegação de volta para este passo (as ferramentas devolvem o que foi criado nela).
func _back(etapa: String, extra: Dictionary = {}) -> Dictionary:
	var nv := {"historia": str(h.get("id", "")), "etapa": etapa}
	if not _world_nav.is_empty():
		nv.voltar_mundo = _world_nav
	nv.merge(extra, true)
	return nv


func _suggest_button(label: String, cb: Callable) -> Button:
	return Style.button("✦ Usar sugestão%s" % ((" — " + label) if not label.is_empty() else ""), func() -> void:
		var n := int(_sug_n.get(step, 0))  # por passo: a primeira sugestão de cada passo combina com a ideia sugerida
		_sug_n[step] = n + 1
		cb.call(n), 36)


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
	_box.add_child(_suggest_button("uma ideia com gente e lugar deste universo", func(n: int) -> void:
		_idea_parts = StoryPath.suggest_idea_parts(session, n)
		le.text = str(_idea_parts.texto)
		title_le.text = ""
		upd.call(le.text)))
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
		if not _idea_parts.is_empty() and str(_idea_parts.texto) == le.text:
			h.sugerido = {"heroi": _idea_parts.heroi, "vilao": _idea_parts.vilao, "regiao": _idea_parts.regiao}
		session.save()
		_say("Capítulo: %s" % h.titulo)
		_go(1), 44))
	var old := StoryPath.drafts(session)
	if not old.is_empty():
		ForgeCommon.section(_box, "Ou continue uma história (rascunhos salvos neste universo)")
		for x in old:
			var hx: Dictionary = x
			var dr := HBoxContainer.new()
			var cb := Style.button("%s — passo %d de %d%s" % [hx.titulo, maxi(0, StoryPath.ETAPAS.find(str(hx.get("etapa", "ideia")))) + 1, StoryPath.ETAPAS.size(), " (já vivido: falta filmar)" if hx.has("capitulo") else ""], func() -> void:
				h = hx
				_go(maxi(0, StoryPath.ETAPAS.find(str(hx.get("etapa", "ideia"))))), 32)
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.clip_text = true
			dr.add_child(cb)
			if not hx.has("capitulo"):
				dr.add_child(Style.button("Apagar rascunho", func() -> void:
					Style.confirm(self, "Apagar o rascunho \"%s\"? Os personagens e poderes criados por ele continuam na biblioteca." % str(hx.titulo), "Apagar", func() -> void:
						if str(h.get("id", "")) == str(hx.id):
							h = {}
						StoryPath.remove(session, str(hx.id))
						session.save()
						_build()), 32))
			_box.add_child(dr)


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
	_lbl("Quem é o herói e quem é o vilão deste capítulo? Puxe da biblioteca, crie por ficha simples (nome + arquétipo de poder) ou abra a Forja de Personagem. O que nasce aqui é SEU (autoral).", 15)
	_box.add_child(_suggest_button("herói e vilão da biblioteca", func(n: int) -> void:
		var c := StoryPath.suggest_cast(Forja.registry, h, n)
		if not str(c.heroi).is_empty():
			h.heroi = c.heroi
		if not str(c.vilao).is_empty():
			h.vilao = c.vilao
		session.save()
		_say("Sugestão: %s contra %s." % [Forja.registry.get_def(str(h.heroi)).get("nome", "?"), Forja.registry.get_def(str(h.vilao)).get("nome", "?")])
		_build()))
	var arqs := StoryPath.archetypes()
	for role in [["heroi", "Herói", "base:entidade.jhon_black"], ["vilao", "Vilão", "base:entidade.vilg_bronze"]]:
		var key: String = role[0]
		if str(h.get(key, "")).is_empty():
			h[key] = role[2] if Forja.registry.has(role[2]) else ""
		elif not Forja.registry.has(str(h[key])):
			_lbl("O personagem que estava escolhido como %s não está mais na biblioteca. Escolha outro abaixo." % str(role[1]).to_lower(), 13, Style.WARN)
			h[key] = ""
		ForgeCommon.section(_box, str(role[1]))
		var row := HBoxContainer.new()
		var ob := _people(str(h.get(key, "")))
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.fit_to_longest_item = false
		ob.clip_text = true
		ob.item_selected.connect(func(i: int) -> void:
			h[key] = str(ob.get_item_metadata(i))
			session.save()
			_build())
		if str(h.get(key, "")).is_empty():
			ob.select(-1)                    # nada escolhido: a lista não finge que o primeiro nome está valendo
			ob.text = "— escolha o %s —" % str(role[1]).to_lower()
		row.add_child(ob)
		row.add_child(Style.button("Forja de Personagem…", func() -> void:
			session.save()
			# Abre o personagem deste papel (os seus você edita; um exemplo vira cópia sua ao salvar).
			Forja.goto(FORGE, {"entidade": str(h.get(key, "")), "voltar": {"cena": SELF, "rotulo": "história", "nav": _back("elenco", {"papel": key})}}), 32))
		_box.add_child(row)
		var cur := Forja.registry.get_def(str(h.get(key, "")))
		var pws: Array = cur.get("poderes", [])
		var pname := ", ".join(pws.map(func(p: Variant) -> String: return str(Forja.registry.get_def(str(p if typeof(p) == TYPE_STRING else (p as Dictionary).get("poder", ""))).get("nome", "?")))) if not pws.is_empty() else "nenhum"
		_lbl("   %s — %s • poder: %s" % [str(cur.get("nome", "?")), DefTypes.origin_label(Forja.registry.origem_de(str(cur.get("id", "")))), pname], 12, Style.TEXT_DIM)
		# Ficha simples: nome + arquétipo → personagem e poder novos, seus.
		var q := HBoxContainer.new()
		q.add_child(Style.label("   Ficha simples: ", 13, Style.TEXT))
		var nm := LineEdit.new()
		nm.placeholder_text = "nome (vazio: sugerido)"
		nm.custom_minimum_size.x = 200
		q.add_child(nm)
		var ao := OptionButton.new()
		for a2 in arqs:
			ao.add_item(str(a2.rotulo))
			ao.set_item_metadata(ao.item_count - 1, str(a2.id))
		q.add_child(Style.label(" poder a partir de ", 13, Style.TEXT_DIM))
		q.add_child(ao)
		q.add_child(Style.button("Criar", func() -> void:
			if ao.item_count == 0:
				return
			var r := StoryPath.quick_character(session, key, nm.text, str(ao.get_item_metadata(ao.selected)), int(Time.get_ticks_usec() % 1000000))
			if not bool(r.ok):
				_say("Não deu: %s" % str(r.erro), Style.WARN)
				return
			h[key] = str(r.id)
			session.save()
			_say("%s criado(a), com o poder \"%s\" — são seus (autorais). Teste no Laboratório ou ajuste nas Forjas." % [r.nome, Forja.registry.get_def(str(r.poder)).get("nome", "?")])
			_build(), 32))
		_box.add_child(q)
		var t := HBoxContainer.new()
		t.add_child(Style.button("Trocar o poder pelo arquétipo acima", func() -> void:
			if ao.item_count == 0 or str(h.get(key, "")).is_empty():
				return
			var do_it := func() -> void:
				var r2 := StoryPath.give_power(Forja.registry, str(h[key]), str(ao.get_item_metadata(ao.selected)), int(Time.get_ticks_usec() % 1000000))
				if not bool(r2.ok):
					_say("Não deu: %s" % str(r2.erro), Style.WARN)
					return
				h[key] = str(r2.id)
				session.save()
				_build()
				_say("Poder novo: \"%s\"%s." % [Forja.registry.get_def(str(r2.poder)).get("nome", "?"), " — numa cópia sua, \"%s\" (o original não mudou)" % Forja.registry.get_def(str(r2.id)).get("nome", "?") if bool(r2.copia) else " (no lugar do que ele tinha)"])
			var own := not Forja.registry.is_base(str(h[key])) and Forja.registry.origem_de(str(h[key])) == "autoral"
			if own and not pws.is_empty():
				Style.confirm(self, "%s ficará SÓ com o poder novo (%s); o que tem agora (%s) sai da ficha, mas continua na biblioteca. Trocar?" % [str(cur.get("nome", "?")), ao.get_item_text(ao.selected), pname], "Trocar", do_it)
			else:
				do_it.call(), 30))
		t.add_child(Style.button("Ajustar o poder na Forja de Poderes…", func() -> void:
			var pid := ""
			var pl: Array = Forja.registry.get_def(str(h.get(key, ""))).get("poderes", [])
			if not pl.is_empty():
				pid = str(pl[0] if typeof(pl[0]) == TYPE_STRING else (pl[0] as Dictionary).get("poder", ""))
			if pid.is_empty() or Forja.registry.is_base(pid):
				_say("Este poder é da FORJA (exemplo): use \"Dar outro poder\" para ter um seu e depois ajuste.", Style.WARN)
				return
			session.save()
			Forja.goto(POWERS, {"poder": pid, "voltar_entidade": str(h[key]), "voltar": {"cena": SELF, "rotulo": "história", "nav": _back("elenco")}}), 30))
		t.add_child(Style.accent_button("Testar no Laboratório ▶ (volta para cá)", func() -> void:
			if str(h.get(key, "")).is_empty():
				return
			session.save()
			Forja.goto(ARENA, StoryPath.lab_nav(h, key, SELF, _back("elenco"))), 30))
		_box.add_child(t)
	session.save()
	_problems()
	_box.add_child(Style.accent_button("Próximo: o lugar ▶", func() -> void:
		if str(h.get("heroi", "")).is_empty() or str(h.get("vilao", "")).is_empty():
			_say("Falta escolher o herói ou o vilão.", Style.WARN)
			return
		if str(h.get("heroi", "")) == str(h.get("vilao", "")):
			_say("Herói e vilão precisam ser personagens diferentes.", Style.WARN)
			return
		_go(2), 44))


## O que impede o capítulo de ser vivido (elenco apagado, igual, morto neste universo; lugar que falta).
func _problems(only_cast: bool = true) -> bool:
	var probs := StoryPath.cast_problems(session, h)
	var shown := false
	for p in probs:
		if only_cast and str(p).contains("lugar"):
			continue
		_lbl("⚠ " + str(p), 13, Style.WARN)
		shown = true
	return shown


# ------------------------------------------------------------------ 3. lugar

func _place() -> void:
	_lbl("Onde acontece? Escolha um lugar do seu universo (todos têm ponto no planeta) ou crie um novo.", 15)
	_box.add_child(_suggest_button("onde o herói mora", func(_n: int) -> void:
		h.regiao = StoryPath.suggest_place(session, h)
		session.save()
		_say("Sugestão: %s." % session.region(str(h.regiao)).get("nome", h.regiao))
		_build()))
	var rids := []
	if session.region(str(h.get("regiao", ""))).is_empty() and not session.regions().is_empty():
		h.regiao = StoryPath.suggest_place(session, h)
	for r in session.regions():
		var rid := str(r.id)
		var pl := session.region_planet(rid)
		var n := session.instances_in(rid).size()
		rids.append(rid)
		_box.add_child((Style.accent_button if rid == str(h.get("regiao", "")) else Style.button).call("%s%s — %s%s" % [
			"● " if rid == str(h.get("regiao", "")) else "", r.get("nome", rid), str(pl.get("tipo", r.get("bioma", ""))), (" • %d morador(es) do universo" % n) if n > 0 else ""], func() -> void:
				h.regiao = rid
				session.save()
				_build(), 34))
	ForgeCommon.section(_box, "Ou crie um lugar novo")
	var nh := HBoxContainer.new()
	var nm := LineEdit.new()
	nm.placeholder_text = "nome do lugar (ex.: Vila do Lago)"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nm)
	var bio := OptionButton.new()
	for b in StoryPath.BIOMAS:
		bio.add_item(str(b[1]))
		bio.set_item_metadata(bio.item_count - 1, str(b[0]))
	nh.add_child(bio)
	nh.add_child(Style.button("Criar lugar", func() -> void:
		var r := StoryPath.new_place(session, nm.text, str(bio.get_item_metadata(bio.selected)))
		if not bool(r.ok):
			_say("Não deu: %s" % str(r.erro), Style.WARN)
			return
		h.regiao = str(r.id)
		session.save()
		_say("Lugar novo: %s. Ele ganhou um ponto no planeta." % nm.text)
		_build(), 32))
	_box.add_child(nh)
	_box.add_child(Style.accent_button("Próximo: o acontecimento ▶", func() -> void:
		if session.region(str(h.get("regiao", ""))).is_empty():
			_say("Escolha ou crie um lugar.", Style.WARN)
			return
		_go(3), 44))


# ------------------------------------------------------------------ 3. acontecimento

func _event() -> void:
	_lbl("Monte o confronto em %s: quem participa e o que encerra a cena. Para mais detalhes, ajuste na Forja de Eventos no modo simples." % session.region(str(h.get("regiao", ""))).get("nome", "?"), 15)
	_lbl("Participam: %s (herói), %s (vilão)%s. Encerra: um dos dois cair, ou o tempo acabar (impasse)." % [Forja.registry.get_def(str(h.get("heroi", ""))).get("nome", "?"), Forja.registry.get_def(str(h.get("vilao", ""))).get("nome", "?"), " e gente comum por perto" if bool(h.get("civis", true)) else ""], 13, Style.TEXT_DIM)
	_box.add_child(_suggest_button("como o vilão aparece", func(n: int) -> void:
		StoryPath.suggest_event(h, n)
		session.save()
		_say("Sugestão: %s." % StoryPath.TIPOS.get(str(h.tipo), ""))
		_build()))
	var tipo := OptionButton.new()
	var tkeys := StoryPath.TIPOS.keys()
	for k in tkeys:
		tipo.add_item(str(StoryPath.TIPOS[k]))
		if str(k) == str(h.get("tipo", "duelo")):
			tipo.select(tipo.item_count - 1)
	tipo.item_selected.connect(func(i: int) -> void:
		h.tipo = str(tkeys[i])
		session.save())
	ForgeCommon.row(_box, "Como", tipo, 120)
	var civ := CheckBox.new()
	civ.text = "Gente comum por perto (foge quando o vilão chega)"
	civ.button_pressed = bool(h.get("civis", true))
	civ.toggled.connect(func(on: bool) -> void:
		h.civis = on
		session.save())
	_box.add_child(civ)
	var dur := SpinBox.new()
	dur.min_value = 1
	dur.max_value = 15
	dur.value = float(h.get("duracao", 300.0)) / 60.0
	dur.suffix = "min"
	dur.value_changed.connect(func(v: float) -> void:
		h.duracao = v * 60.0
		session.save())
	ForgeCommon.row(_box, "Tempo máximo", dur, 120)
	var make := func() -> bool:
		var hero := Forja.registry.get_def(str(h.get("heroi", "")))
		var vil := Forja.registry.get_def(str(h.get("vilao", "")))
		if hero.is_empty() or vil.is_empty():
			_say("Falta o herói ou o vilão (passo 2).", Style.WARN)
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
			_go(4), 44))
	hb.add_child(Style.button("Montar e ajustar na Forja de Eventos (modo simples)", func() -> void:
		if make.call():
			Forja.goto(EVENTS, {"evento": str(h.evento), "modo": "simples", "voltar": {"cena": SELF, "rotulo": "história", "nav": _back("viver")}}), 44))
	_box.add_child(hb)
	if not str(h.get("evento", "")).is_empty() and Forja.registry.has(str(h.evento)):
		if StoryPath.event_stale(Forja.registry, h):
			_lbl("O acontecimento montado é de outro elenco, lugar ou jeito: ele será remontado ao seguir (o que você ajustou à mão na Forja de Eventos se perde).", 12, Style.WARN)
		else:
			_lbl("Já montado: %s (montar de novo substitui)." % Forja.registry.get_def(str(h.evento)).get("nome", ""), 12, Style.TEXT_DIM)
	_problems(false)


# ------------------------------------------------------------------ 4. viver

func _live() -> void:
	var hero := Forja.registry.get_def(str(h.get("heroi", "")))
	var vil := Forja.registry.get_def(str(h.get("vilao", "")))
	_lbl("Você entra no Meu Universo em %s, encarnando quem quiser. O acontecimento começa logo que você chega, e o Cinema grava tudo (● REC no alto). Quando terminar, o capítulo vai para a crônica e você volta aqui para filmar." % session.region(str(h.get("regiao", ""))).get("nome", "?"), 15)
	var who := HBoxContainer.new()
	who.add_child(Style.label("Você é: ", 14, Style.TEXT))
	for rk in ["heroi", "vilao", "criador"]:
		var role_k: String = rk
		var lab := "Só assistir (sem corpo)" if rk == "criador" else "%s (%s)" % [str(hero.get("nome", "herói")) if rk == "heroi" else str(vil.get("nome", "vilão")), StoryPath.PAPEIS_JOGADOR[rk]]
		who.add_child((Style.accent_button if str(h.get("papel_jogador", "heroi")) == rk else Style.button).call(lab, func() -> void:
			h.papel_jogador = role_k
			session.save()
			_build(), 32))
	_box.add_child(who)
	_box.add_child(_suggest_button("viver como o herói", func(_n: int) -> void:
		h.papel_jogador = "heroi"
		session.save()
		_build()))
	_lbl("Vilão: %s • Como: %s • Tempo máximo: %d min" % [vil.get("nome", "?"), StoryPath.TIPOS.get(str(h.get("tipo", "duelo")), ""), int(float(h.get("duracao", 300.0)) / 60.0)], 13, Style.TEXT_DIM)
	if str(h.get("estado", "")) in ["jogado", "filmado"]:
		_lbl("Já jogado: %s" % str(h.get("desfecho_texto", h.get("desfecho", ""))), 14, Style.GOLD)
	if _problems(false):
		_lbl("Resolva o que está acima antes de viver o capítulo.", 13, Style.TEXT_DIM)
	elif StoryPath.event_stale(Forja.registry, h):
		if bool(h.get("evento_ajustado", false)):
			_lbl("⚠ Você ajustou este acontecimento na Forja de Eventos e depois mudou o elenco, o lugar ou o jeito: ao viver, ele será remontado e o ajuste feito à mão se perde. (Para manter o ajuste, volte o que mudou.)", 13, Style.WARN)
		else:
			_lbl("O acontecimento será montado agora, com o elenco e o lugar escolhidos (você pulou o passo 4 ou mudou algo depois dele).", 12, Style.TEXT_DIM)
	if str(h.get("estado", "")) in ["jogado", "filmado"]:
		_lbl("Viver de novo troca a gravação do capítulo: o filme feito da gravação antiga deixa de ser o do capítulo (continua na biblioteca do Cinema).", 12, Style.TEXT_DIM)
	_box.add_child(Style.accent_button("▶ Viver o capítulo no Meu Universo" if not str(h.get("estado", "")) in ["jogado", "filmado"] else "▶ Viver de novo", func() -> void:
		var r := StoryPath.prepare_play(session, h)
		if r.has("erro"):
			_say("Não deu: %s" % str(r.erro), Style.WARN)
			return
		Forja.goto(ARENA, {"mundo": r.nav}), 48))
	_box.add_child(Style.button("Já vivi: ir para filmar ▶", func() -> void: _go(5), 34))


# ------------------------------------------------------------------ 5. filmar

func _film() -> void:
	if str(h.get("replay", "")).is_empty() or not ReplayStore.has(str(h.get("replay", ""))):
		_lbl("Ainda não há gravação: viva o capítulo (passo 5) — o Cinema grava enquanto você joga.", 15)
		if not str(h.get("replay", "")).is_empty():
			_lbl("A gravação deste capítulo não está mais guardada. Viva o capítulo de novo para gravar outra.", 13, Style.WARN)
		_box.add_child(_suggest_button("voltar ao passo 5 e viver o capítulo", func(_n: int) -> void: _go(4)))
		_box.add_child(Style.accent_button("◀ Ir para Viver (passo 5)", func() -> void: _go(4), 44))
		return
	_lbl("A gravação do capítulo vira um filme no Cinema, com os planos escolhidos pela direção automática no estilo que você quiser. Depois dá para trocar ângulos, textos e exportar o vídeo no estúdio.", 15)
	var est := OptionButton.new()
	var ekeys := AutoDirector.ESTILOS.keys()
	for k in ekeys:
		est.add_item(str(AutoDirector.ESTILOS[k].get("rotulo", k)))
	ForgeCommon.row(_box, "Estilo", est, 120)
	_box.add_child(_suggest_button("um estilo de direção", func(n: int) -> void:
		est.select(n % maxi(est.item_count, 1))
		_say("Sugestão de estilo: %s." % est.get_item_text(est.selected))))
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
			Forja.goto(CINEMA, {"cinema": str(h.producao), "voltar": {"cena": SELF, "rotulo": "história", "nav": _back("filmar")}}), 44))
	_box.add_child(hb)
	if str(h.get("estado", "")) == "filmado":
		_lbl("Na crônica do universo: Capítulo %d — %s" % [int(h.get("capitulo", 0)), h.titulo], 14, Style.GOLD)
		_box.add_child(Style.button("Nova história", func() -> void:
			h = {}
			_go(0), 36))
