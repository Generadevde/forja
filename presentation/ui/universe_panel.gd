class_name UniversePanel
extends Control
## Painel do universo dentro do mundo (tecla J — Meu Universo): o que era a tela do Universo vivo,
## sem sair do planeta. Passar o tempo, quem está onde, ir até uma região (viajando ou direto,
## como criador), mandar alguém viajar, aprovar técnicas, aplicar fichas que mudaram, a crônica do
## universo e o que aconteceu enquanto o tempo passou. O mundo fica parado enquanto está aberto.
## Tudo passa pelo UniverseWorld / UniverseSession (nada de regra aqui).

signal closed
signal shortcut(kind: String)          # "mapa" | "cronica" | "descansar": a arena abre depois de fechar

const ARENA := "res://scenes/arena.tscn"
const MANAGE := "res://scenes/universo.tscn"

var pm: PlanetMode
var uw: UniverseWorld
var _box: VBoxContainer
var _status: Label
var _last: Array = []                 # o que foi para a crônica no último "passar o tempo"
var _tab := "geral"


static func open(parent: Node, p_mode: PlanetMode, tab: String = "") -> UniversePanel:
	var p := UniversePanel.new()
	p.pm = p_mode
	p.uw = p_mode.uw
	if not tab.is_empty():
		p._tab = tab
		p._arrived = tab == "manchetes"
	parent.add_child(p)
	return p


var _saw_headlines := false
var _arrived := false                 # aberto sozinho ao entrar: "Enquanto você estava fora"
var _fio_filter := "todos"


func _ready() -> void:
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := Style.panel(14)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 30
	panel.offset_bottom = -30
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(Style.title("Meu Universo", 22))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(pad)
	top.add_child(Style.button("✎ Nova história", func() -> void:
		if pm.save_position(pm.focus_entity()) != OK:
			_say("Não salvou; a Nova história fica para depois.", Style.WARN)
			return
		Forja.settings["universo_principal"] = uw.session.universe_id   # a história é deste universo
		Forja.save_settings()
		Forja.goto("res://scenes/nova_historia.tscn", {"voltar_mundo": pm.nav}), 32))
	top.add_child(Style.button("Mapa (%s)" % Forja.key_of("mapa"), func() -> void: _short("mapa"), 32))
	top.add_child(Style.button("Crônica daqui (%s)" % Forja.key_of("cronica"), func() -> void: _short("cronica"), 32))
	top.add_child(Style.button("Fechar (%s)" % Forja.key_of("painel_universo"), close, 32))
	v.add_child(top)
	var tabs := HBoxContainer.new()
	for t in [["geral", "Agora"], ["manchetes", "Manchetes"], ["fios", "Fios"], ["regioes", "Regiões"], ["gente", "Personagens"], ["criar", "Pôr e criar"], ["drama", "Drama"], ["criaturas", "Criaturas"], ["mao", "Mão invisível"], ["avisos", "Avisos"], ["cronica", "Crônica"]]:
		var tid: String = t[0]
		var b := Style.button(t[1], func() -> void:
			_tab = tid
			_build(), 32)
		tabs.add_child(b)
	v.add_child(tabs)
	_status = Style.label("", 13, Style.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_box)
	_build()


func close() -> void:
	if _saw_headlines:
		Headlines.mark_read(uw.session)   # viu e fechou: está lido (as próximas contam daqui)
	closed.emit()
	queue_free()


func _short(kind: String) -> void:
	close()
	shortcut.emit(kind)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pausar") or event.is_action_pressed("painel_universo"):
		get_viewport().set_input_as_handled()
		close()


func _say(t: String, c: Color = Style.GOLD) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


func _lbl(t: String, size: int = 13, c: Color = Style.TEXT) -> Label:
	var l := Style.label(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(l)
	return l


func _focus() -> Vector3:
	return pm.focus_pos()


func _build() -> void:
	for c in _box.get_children():
		c.queue_free()
	var s := uw.session
	_lbl("%s — dia %d, %s • você: %s, %s" % [str(s.universe_def().get("nome", s.universe_id)), s.day(), _clock(), uw.player.nome if uw.player != null else "o criador (sem corpo)", _here_text()], 15, Style.TEXT)
	match _tab:
		"geral": _general()
		"manchetes": _headlines()
		"fios": _threads()
		"regioes": _regions()
		"gente": _people()
		"drama": _drama()
		"criar": _create()
		"mao": _hand()
		"criaturas": _creatures()
		"avisos": _notices()
		"cronica": _chronicle_tab()
	_fit(_box)


## Cabe em 1366×768: listas não alargam o painel (texto longo cortado; inteiro ao abrir a lista).
func _fit(n: Node) -> void:
	for c in n.get_children():
		if c is OptionButton:
			(c as OptionButton).fit_to_longest_item = false
			(c as OptionButton).clip_text = true
			(c as OptionButton).custom_minimum_size.x = maxf((c as OptionButton).custom_minimum_size.x, 180.0)
			(c as OptionButton).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fit(c)


func _clock() -> String:
	var secs := fmod(uw.session.now(), 86400.0)
	return "%02d:%02d" % [int(secs / 3600.0), int(fmod(secs, 3600.0) / 60.0)]


func _here_text() -> String:
	var rows := uw.region_rows(_focus())
	if not rows.is_empty() and float(rows[0].km) >= 0.0 and float(rows[0].km) < 1.5:
		return "em %s" % rows[0].nome
	var st := ""
	if uw.session.civs != null:
		st = str(uw.session.civs.at(uw.dir_of(_focus())).get("nome", ""))
	return ("em %s" % st) if not st.is_empty() else "no mundo"


# ------------------------------------------------------------------ Agora

func _general() -> void:
	_who_block()
	ForgeCommon.section(_box, "Passar o tempo (todos vivem: treinos, viagens, disputas, descobertas)")
	var h := HBoxContainer.new()
	for t in [["1 hora", 1.0], ["6 horas", 6.0], ["1 dia", 24.0], ["1 semana", 168.0], ["1 mês", 720.0]]:
		var hours: float = t[1]
		h.add_child(Style.button(t[0], func() -> void: _advance(hours), 34))
	h.add_child(Style.button("1 ano", func() -> void: _advance(8760.0), 34))
	h.add_child(Style.button("10 anos…", func() -> void:
		Style.confirm(self, "Passar 10 anos de uma vez? Gerações mudam: gente nasce, cresce, morre, grupos surgem e racham. Pode levar alguns minutos, e a tela fica parada enquanto isso.", "Passar 10 anos", func() -> void:
			_advance(87600.0)), 34))
	h.add_child(Style.button("Até o próximo acontecimento", func() -> void:
		var r0 := uw.advance_until_event()
		_last = r0.get("novos", [])
		_say("Passaram %d dia(s) até o próximo acontecimento agendado. Agora é dia %d." % [int(r0.get("dias", 0)), uw.session.day()] if int(r0.get("dias", 0)) > 0 else "Nenhum acontecimento agendado (passou nada).")
		_build(), 34))
	_box.add_child(h)
	var hs := HBoxContainer.new()
	hs.add_child(Style.label("Enquanto você anda, fora de ação: ", 13, Style.TEXT))
	for x in [1.0, 20.0, 60.0, 120.0]:
		var xx: float = x
		var lab := "1:1" if xx == 1.0 else "×%d" % int(xx)
		hs.add_child((Style.accent_button if is_equal_approx(uw.time_scale, xx) else Style.button).call(lab, func() -> void:
			uw.set_base_scale(xx)
			_say("Fora de ação o tempo corre %s (um dia em %s de jogo). Em combate e com alguém hostil por perto, sempre 1:1." % [lab, UniverseSession.duration_text(24.0 / xx)])
			_build(), 30))
	if not uw.is_creator():
		hs.add_child(Style.button("Descansar (%s)…" % Forja.key_of("descansar"), func() -> void: _short("descansar"), 30))
	_box.add_child(hs)
	if not _last.is_empty():
		ForgeCommon.section(_box, "Enquanto isso")
		for c in _last.slice(maxi(0, _last.size() - 25)):
			_lbl("dia %d — %s" % [int(c.get("dia", 0)), c.get("texto", "")], 12, Style.TEXT)
	var pend := uw.pending_all()
	var outd := uw.session.outdated()
	if pend.size() + outd.size() > 0:
		ForgeCommon.section(_box, "Avisos")
		_lbl("%d técnica(s) esperando aprovação, %d personagem(ns) com a ficha mudada — aba Avisos." % [pend.size(), outd.size()], 13, Style.GOLD)
	ForgeCommon.section(_box, "Regiões mais perto")
	for r in uw.region_rows(_focus()).slice(0, 4):
		_region_row(r, true)
	ForgeCommon.section(_box, "Últimos acontecimentos")
	_chronicle(8)
	_lbl("Pôr personagens e itens, lugares, organizações, realidades e a tela de gerenciar: aba \"Pôr e criar\".", 12, Style.TEXT_DIM)


func _advance(hours: float) -> void:
	var rep := uw.advance_hours(hours)
	_last = rep.get("novos", [])
	var hl := Headlines.since(uw.session).size()
	_say("Passou %s. Agora é dia %d, %s. %d acontecimento(s) na crônica%s." % [UniverseSession.duration_text(hours), uw.session.day(), _clock(), _last.size(),
		(" — %d manchete(s) na aba Manchetes" % hl) if hl > 0 else ""])
	if hours >= 24.0 and hl > 0:
		_tab = "manchetes"               # passou um dia ou mais: o que importa primeiro
	_build()


# ------------------------------------------------------------------ quem você é (Etapa 2)

func _who_block() -> void:
	var s := uw.session
	if uw.is_creator():
		ForgeCommon.section(_box, "Você é o criador (sem corpo)")
		_lbl("Você olha e voa, mas ninguém vê você. Para viver uma vida: aba Personagens ou Fios → Encarnar; ou chegue perto de alguém e aperte %s." % Forja.key_of("encarnar"), 13, Style.TEXT)
		var last := str(s.state.data.get("ultimo_encarnado", ""))
		if s.instances().has(last):
			var lr: Dictionary = s.instances()[last]
			var dead := str(lr.get("estado", "ativo")) == "morto"
			_lbl("Antes você era %s%s." % [str(lr.get("def", {}).get("nome", "?")), " (morreu no dia %d)" % int(lr.get("morte", {}).get("dia", 0)) if dead else " — %s" % uw.where_text(last)], 12, Style.TEXT_DIM)
			if not dead:
				_box.add_child(Style.button("Voltar a ser %s" % str(lr.get("def", {}).get("nome", "?")), func() -> void: _incarnate(last), 30))
		return
	ForgeCommon.section(_box, "Você é %s" % uw.player.nome)
	var amb := Ambitions.of(s, uw.player_iid)
	if amb.is_empty():
		_lbl("Sem ambição forte agora. (As ambições saem da vida da pessoa e mudam com ela.)", 12, Style.TEXT_DIM)
	for a in amb:
		_lbl("• " + str(a.texto), 13, Style.TEXT)
	_lbl("As ambições são dela, e são opcionais para você.", 12, Style.TEXT_DIM)
	_box.add_child(Style.button("Sair do corpo (voltar a criador) — %s segue a vida por conta própria" % uw.player.nome, func() -> void:
		var r := pm.leave_body()
		if not bool(r.get("ok", false)):
			_say("Não deu: %s" % str(r.get("erro", "")), Style.WARN), 30))


## Botão de viajar com o seu corpo: mostra quanto tempo leva e pede confirmação acima de 7 dias.
func _travel_button(rid: String, nome: String, extra: String = "") -> Button:
	var tr := uw.trip(rid, _focus())
	var okt := bool(tr.get("ok", false))
	var b := Style.button(("Ir até %s%s (%s, %s)" % [nome, extra, UniverseSession.duration_text(float(tr.horas)), tr.meio]) if okt else "Ir até %s%s (sem caminho)" % [nome, extra], func() -> void:
		if not okt:
			_say("Não há caminho até %s: %s" % [nome, str(tr.get("motivo", "?"))], Style.WARN)
		elif float(tr.horas) > 24.0 * 7.0:
			Style.confirm(self, "A viagem até %s leva %s (%s): esse tempo passa para todo mundo. Viajar mesmo assim?" % [nome, UniverseSession.duration_text(float(tr.horas)), tr.meio], "Viajar", func() -> void: _go(rid, true))
		else:
			_go(rid, true), 28)
	return b


var _cron_focus := -1                 # "ver na crônica": a entrada escolhida numa manchete


## Encarnar pelo painel (GP-01). Com `go_rid`, depois de entrar você viaja até lá.
func _incarnate(who: String, go_rid: String = "") -> void:
	_say("Encarnando…")
	var r := pm.incarnate(who, go_rid)
	if not bool(r.get("ok", false)):
		_say("Não deu: %s" % str(r.get("erro", "")), Style.WARN)


func _name(iid: String) -> String:
	return str(uw.session.instances().get(iid, {}).get("def", {}).get("nome", "?"))


# ------------------------------------------------------------------ Manchetes (GP-06, GP-07)

func _headlines() -> void:
	var s := uw.session
	var hl := Headlines.since(s)
	ForgeCommon.section(_box, "Enquanto você estava fora" if _arrived else "Manchetes — o que importa desde a última leitura")
	# Regras de importância deste universo (GP-07): quantas mostrar e o que pesa mais.
	var rl := Headlines.rules(s)
	var rr := HBoxContainer.new()
	rr.add_child(Style.label("Mostrar até ", 12, Style.TEXT_DIM))
	for n in rl.get("opcoes_max", [3, 5, 8]):
		var nn := int(n)
		rr.add_child((Style.accent_button if int(rl.get("max", 5)) == nn else Style.button).call(str(nn), func() -> void:
			Headlines.set_rule(s, "max", nn)
			_build(), 26))
	rr.add_child(Style.label("   pesa mais: ", 12, Style.TEXT_DIM))
	var groups: Dictionary = rl.get("grupos", {})
	for gid in groups:
		var g := str(gid)
		var on: bool = g in (rl.get("destaque", []) as Array)
		rr.add_child((Style.accent_button if on else Style.button).call(str(groups[gid].get("rotulo", g)), func() -> void:
			var cur: Array = (Headlines.rules(s).get("destaque", []) as Array).duplicate()
			if g in cur:
				cur.erase(g)
			else:
				cur.append(g)
			Headlines.set_rule(s, "destaque", cur)
			_build(), 26))
	_box.add_child(rr)
	if hl.is_empty():
		_lbl("Nada de novo desde a última leitura. Passe o tempo (aba Agora) ou viva um pouco: o que acontecer de importante aparece aqui.", 13, Style.TEXT_DIM)
		return
	_saw_headlines = true
	_lbl("%d de %d registro(s) novos na crônica — os mais importantes (regra em dados: content/procgen/gameplay.json)." % [hl.size(), Headlines.count_since(s)], 12, Style.TEXT_DIM)
	for h in hl:
		_lbl("dia %d — %s" % [int(h.dia), str(h.texto)], 15, Style.GOLD)
		var row := HBoxContainer.new()
		var idx := int(h.indice)
		row.add_child(Style.button("Ver na crônica", func() -> void:
			_tab = "cronica"
			_only_hand = false
			_cron_focus = idx
			_build(), 28))
		var rid := str(h.regiao)
		if not rid.is_empty():
			var here := Ambitions.nearest_region(s, uw.dir_of(_focus()), 1500.0) == rid
			if here:
				row.add_child(Style.label("  você está em %s  " % str(h.lugar), 12, Style.TEXT_DIM))
			elif uw.is_creator():
				row.add_child(Style.button("Ir até lá (%s)" % str(h.lugar), func() -> void: _go(rid, false), 28))
			else:
				row.add_child(_travel_button(rid, str(h.lugar)))
		var who := str(h.sugestao)
		if not who.is_empty() and who != uw.player_iid and uw.can_incarnate(who).is_empty():
			row.add_child(Style.button("Encarnar %s" % str(h.sugestao_nome), func() -> void: _incarnate(who), 28))
		elif who == uw.player_iid and not who.is_empty():
			row.add_child(Style.label("  (é você)  ", 12, Style.TEXT_DIM))
		_box.add_child(row)
	_lbl("Ao fechar o painel, estas ficam lidas.", 12, Style.TEXT_DIM)
	_box.add_child(Style.button("Marcar como lidas agora", func() -> void:
		Headlines.mark_read(s)
		_arrived = false
		_saw_headlines = false
		_say("Manchetes lidas. As próximas contam a partir de agora.")
		_build(), 32))


# ------------------------------------------------------------------ Fios (GP-08 a GP-11, GP-13)

func _threads() -> void:
	var s := uw.session
	var th := s.threads()
	th.refresh()
	ForgeCommon.section(_box, "Fios — situações em aberto no universo (não são roteiro: resolvem-se pelo que você e os outros fazem)")
	var fr := HBoxContainer.new()
	for f in [["todos", "Todos"], ["meu", "Do meu personagem"], ["perto", "Perto de mim"], ["canone", "Do meu cânone"]]:
		var fid: String = f[0]
		fr.add_child((Style.accent_button if _fio_filter == fid else Style.button).call(f[1], func() -> void:
			_fio_filter = fid
			_build(), 28))
	_box.add_child(fr)
	var filt := {}
	match _fio_filter:
		"meu": filt = {"de": uw.player_iid if not uw.player_iid.is_empty() else "ninguém"}
		"perto": filt = {"perto": Ambitions.nearest_region(s, uw.dir_of(_focus()))}
		"canone": filt = {"canone": true}
	var list := th.list(filt)
	if list.is_empty():
		_lbl("Nenhum fio aberto neste filtro. Fios nascem de juras, rivais na mesma cidade, artefatos, viagens, mestre e aprendiz, Estados e acontecimentos — passe o tempo ou mexa no universo.", 13, Style.TEXT_DIM)
	for t in list.slice(0, 30):
		_lbl("%s" % str(t.titulo), 15, Style.GOLD if int(t.urgencia) >= 3 else Style.TEXT)
		_lbl("   %s • %s • aberto no dia %d\n   O que pode mudar: %s" % [StoryThreads.urgency_text(int(t.urgencia)), str(t.lugar_nome) if not str(t.lugar_nome).is_empty() else "sem lugar certo",
			int(t.get("aberto_dia", 0)), str(t.muda)], 12, Style.TEXT_DIM)
		var row := HBoxContainer.new()
		var rid := str(t.lugar)
		var n := 0
		for who in t.get("sugestoes", []):
			var w := str(who)
			if n >= 3 or w.is_empty() or not uw.can_incarnate(w).is_empty():
				continue
			n += 1
			var far := not rid.is_empty() and Ambitions.where_rid(s, w) != rid
			var eb := Style.button("Encarnar %s%s" % [_name(w), " (depois: ir até lá?)" if far else ""], func() -> void: _incarnate(w, rid), 28)
			if far:
				eb.tooltip_text = "Você entra onde %s está. Em seguida o jogo mostra quanto tempo leva a viagem até %s e pergunta se você quer ir." % [_name(w), str(t.lugar_nome)]
			row.add_child(eb)
		if not rid.is_empty():
			row.add_child(Style.button("Assistir (sem corpo)", func() -> void:
				var r := pm.leave_body(rid)
				if not bool(r.get("ok", false)):
					_say("Não deu: %s" % str(r.get("erro", "")), Style.WARN), 28))
			if not uw.is_creator() and Ambitions.nearest_region(s, uw.dir_of(_focus()), 1500.0) != rid:
				row.add_child(_travel_button(rid, str(t.lugar_nome), " como %s" % uw.player.nome))
		_box.add_child(row)
	var done := th.closed(8)
	if not done.is_empty():
		ForgeCommon.section(_box, "Encerrados há pouco")
		for t in done:
			_lbl("%s — %s no dia %d" % [str(t.titulo), "resolvido" if str(t.status) == "resolvido" else "expirou", int(t.get("fechado_dia", 0))], 13, Style.TEXT)
			_lbl("   %s" % str(t.get("desfecho", "")), 12, Style.TEXT_DIM)


# ------------------------------------------------------------------ Regiões

var _edit_rid := ""


func _regions() -> void:
	if not _edit_rid.is_empty():
		_place_editor(_edit_rid)
	ForgeCommon.section(_box, "Regiões do universo (mais perto primeiro)")
	for r in uw.region_rows(_focus()):
		_region_row(r)


## Editor de lugares (FM-09): nome, descrição, área, ligações; mover para onde você está.
func _place_editor(rid: String) -> void:
	var s := uw.session
	var reg := s.region(rid)
	var pl := s.region_planet(rid)
	ForgeCommon.section(_box, "Editar lugar: %s" % str(reg.get("nome", rid)))
	var g := GridContainer.new()
	g.columns = 2
	_box.add_child(g)
	g.add_child(_lbl_node("Nome"))
	var nome := LineEdit.new()
	nome.text = str(reg.get("nome", ""))
	nome.max_length = 60
	nome.custom_minimum_size = Vector2(360, 0)
	g.add_child(nome)
	g.add_child(_lbl_node("Descrição"))
	var desc := TextEdit.new()
	desc.text = str(reg.get("descricao", ""))
	desc.custom_minimum_size = Vector2(360, 70)
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	g.add_child(desc)
	g.add_child(_lbl_node("Área (raio, m)"))
	var area := SpinBox.new()
	area.min_value = 30.0
	area.max_value = 20000.0
	area.step = 10.0
	area.value = float(reg.get("raio_m", pl.get("raio", 300.0)))
	g.add_child(area)
	_lbl("Ligações (caminho conhecido: viagem como por estrada; linha dourada no mapa):", 12, Style.TEXT_DIM)
	var flow := HFlowContainer.new()
	_box.add_child(flow)
	var checks := {}
	var have: Array = reg.get("ligacoes", [])
	for r in s.regions():
		var o := str(r.id)
		if o == rid:
			continue
		var cb := CheckBox.new()
		cb.text = str(r.get("nome", o))
		cb.button_pressed = o in have
		flow.add_child(cb)
		checks[o] = cb
	var h := HBoxContainer.new()
	_box.add_child(h)
	h.add_child(Style.button("Salvar o lugar", func() -> void:
		var links := []
		for o in checks:
			if (checks[o] as CheckBox).button_pressed:
				links.append(o)
		var res := s.edit_place(rid, {"nome": nome.text, "descricao": desc.text, "raio_m": area.value, "ligacoes": links})
		_say(("Lugar salvo%s." % ("" if (res.get("mudou", []) as Array).is_empty() else " (" + ", ".join(res.mudou) + ")")) if bool(res.ok) else "Não deu: %s" % str(res.get("erro", "")), Style.GOLD if bool(res.ok) else Style.WARN)
		if bool(res.ok):
			_build(), 30))
	h.add_child(Style.button("Mover para onde estou", func() -> void:
		var res: Dictionary = pm.move_region_here(rid)
		_say(("%s agora fica aqui." % str(s.region(rid).get("nome", rid))) if bool(res.get("ok", false)) else "Não deu: %s" % str(res.get("erro", "")), Style.GOLD if bool(res.get("ok", false)) else Style.WARN)
		if bool(res.get("ok", false)):
			_build(), 30))
	h.add_child(Style.button("Fechar o editor", func() -> void:
		_edit_rid = ""
		_build(), 30))


func _lbl_node(t: String) -> Label:
	return Style.label(t, 13, Style.TEXT)


func _region_row(r: Dictionary, compact: bool = false) -> void:
	var rid := str(r.id)
	var km := float(r.km)
	var line := "%s%s — %s%s" % ["● " if bool(r.aqui) else "", r.nome, (r.lugar + ", ") if not str(r.lugar).is_empty() else "", ("%.1f km" % km) if km >= 0.0 else "sem lugar no planeta"]
	_lbl(line, 14, Style.GOLD if bool(r.aqui) else Style.TEXT)
	var rd := uw.session.region(rid)
	if not str(rd.get("descricao", "")).is_empty():
		_lbl("   " + str(rd.descricao).left(160), 12, Style.TEXT_DIM)
	if not (rd.get("ligacoes", []) as Array).is_empty():
		_lbl("   ligado a: " + ", ".join((rd.ligacoes as Array).map(func(o: Variant) -> String: return str(uw.session.region(str(o)).get("nome", o)))), 12, Style.TEXT_DIM)
	var who := (r.gente as Array).map(func(g: Dictionary) -> String: return str(g.nome) + ((" (%s)" % g.atividade) if not str(g.atividade).is_empty() else ""))
	_lbl("   " + (", ".join(who) if not who.is_empty() else "ninguém do universo mora aqui agora"), 12, Style.TEXT_DIM)
	var pop: Dictionary = uw.session.state.data.get("populacao", {}).get(rid, {})
	if not pop.is_empty():
		_lbl("   %s habitantes • %s • comida %d%% • segurança %d%%" % [PlanetSpec._thousands(int(pop.get("populacao", 0))), str(pop.get("estado", "")), int(float(pop.get("comida", 1.0)) * 100), int(float(pop.get("seguranca", 1.0)) * 100)], 12, Style.TEXT_DIM)
	var hp := HBoxContainer.new()
	if not compact:
		_box.add_child(hp)
	hp.add_child(Style.button("Editar lugar", func() -> void:
		_edit_rid = rid
		_scroll_top()
		_build(), 28))
	hp.add_child(Style.button("Povoar com gente comum (12)", func() -> void:
		var res := uw.populate(rid, 12)
		_say(("%d pessoas comuns (famílias e vizinhos) passaram a morar em %s — geradas, fora do seu cânone." % [(res.get("instancias", []) as Array).size(), r.nome]) if bool(res.ok) else "Não deu: %s" % str(res.get("erro", "")), Style.GOLD if bool(res.ok) else Style.WARN)
		_build(), 28))
	if km < 0.0 or km < 0.5:
		return
	var h := HBoxContainer.new()
	h.add_child(Style.button("Ir direto (criador)" if not uw.is_creator() else "Ir olhar (sem corpo, o tempo não passa)", func() -> void: _go(rid, false), 30))
	if uw.is_creator():
		_box.add_child(h)
		return
	var tr := uw.trip(rid, _focus()) if not compact else {}
	var tlabel := ("Viajar até lá (%s, %s)" % [UniverseSession.duration_text(float(tr.horas)), tr.meio]) if bool(tr.get("ok", false)) else "Viajar até lá (o tempo passa)"
	h.add_child(Style.button(tlabel, func() -> void:
		var t2 := uw.trip(rid, _focus())
		if bool(t2.get("ok", false)) and float(t2.horas) > 24.0 * 7.0:
			Style.confirm(self, "A viagem até %s leva %s (%s): esse tempo passa para todo mundo. Viajar mesmo assim?" % [r.nome, UniverseSession.duration_text(float(t2.horas)), t2.meio], "Viajar", func() -> void: _go(rid, true))
		else:
			_go(rid, true), 30))
	_box.add_child(h)


func _go(rid: String, travel: bool) -> void:
	_say("Planejando…" if travel else "Indo…")
	var r := pm.go_region(rid, travel)
	if not bool(r.get("ok", false)):
		_say("Não deu: %s" % str(r.get("motivo", r.get("erro", "erro ao salvar"))), Style.WARN)


# ------------------------------------------------------------------ Personagens

var _rel_iid := ""
var _rel_truth := true


## A ficha de Relações de uma pessoa (VS-14). O olhar de criador mostra também a verdade.
func _relations() -> void:
	var sw := uw.session.social()
	var h := HBoxContainer.new()
	h.add_child(Style.button("← Voltar aos personagens", func() -> void:
		_rel_iid = ""
		_build(), 30))
	h.add_child(Style.button("Ver a verdade (olhar de criador): %s" % ("sim" if _rel_truth else "não — só o que a pessoa sente e sabe"), func() -> void:
		_rel_truth = not _rel_truth
		_build(), 30))
	var locked := sw.romance_locked(_rel_iid)
	var who_r := _rel_iid
	h.add_child(Style.button("Romance para esta pessoa: %s" % ("travado" if locked else "permitido"), func() -> void:
		sw.set_romance_locked(who_r, not locked)
		_say("%s: romance %s neste universo." % [sw.nome(who_r), "permitido" if locked else "travado (ninguém corteja, e ela não corteja ninguém)"])
		_build(), 30))
	_box.add_child(h)
	_lbl("Ficha de %s — %s" % [sw.nome(_rel_iid), uw.where_text(_rel_iid)], 16, Style.GOLD)
	_family_and_bio(sw, _rel_iid)
	RelationsView.fill(_box, sw, _rel_iid, _rel_truth)


## Árvore genealógica (FG-05), grupo, e a biografia viva (BV-01 a BV-03): o vivido, em ordem, com
## "ver na crônica"; o passado proposto do gerador vem à parte.
func _family_and_bio(sw: SocialWeb, iid: String) -> void:
	var tree := sw.family_tree(iid)
	ForgeCommon.section(_box, "Árvore genealógica")
	var any := false
	for row in [["avos", "Avós"], ["pais", "Pais"], ["irmaos", "Irmãos"], ["conjuge", "Casado(a) com"], ["filhos", "Filhos"], ["netos", "Netos"]]:
		var list: Array = tree[row[0]]
		if list.is_empty():
			continue
		any = true
		_lbl("%s: %s" % [row[1], ", ".join(list.map(func(r: Dictionary) -> String: return "%s (%s)" % [str(r.nome), ("%d anos" % int(r.idade)) if bool(r.vivo) else "†"]))], 13)
	if not any:
		_lbl("Sem parentes conhecidos neste universo.", 12, Style.TEXT_DIM)
	var inh: Dictionary = tree.get("herdado", {})
	if not inh.is_empty():
		var bits := []
		if not str(inh.get("corpo_de", "")).is_empty() and uw.session.instances().has(str(inh.corpo_de)):
			bits.append("a aparência de %s" % sw.nome(str(inh.corpo_de)))
		if not str(inh.get("dom", "")).is_empty():
			bits.append("o dom de %s" % sw.nome(str(inh.dom)))
		if not str(inh.get("potencial", "")).is_empty():
			bits.append("o potencial de %s" % sw.nome(str(inh.potencial)))
		var ran: Array = (inh.get("rancores", []) as Array).filter(func(x: Variant) -> bool: return uw.session.instances().has(str(x)))
		if not ran.is_empty():
			bits.append("o rancor da família contra %s" % ", ".join(ran.map(func(x: Variant) -> String: return sw.nome(str(x)))))
		if not bits.is_empty():
			_lbl("Herdou: " + "; ".join(bits) + ".", 12, Style.GOLD)
	var g := sw.groups.of(iid)
	if not g.is_empty():
		var gd := sw.groups.describe(g, _rel_truth)
		ForgeCommon.section(_box, "Grupo")
		_lbl("%s (%s) — %s; líder: %s; objetivo: %s" % [gd.nome, gd.tipo, "lidera" if str(gd.lider) == iid else "membro", gd.lider_nome, gd.objetivo], 13)
	var bio := sw.biography(iid)
	ForgeCommon.section(_box, "Biografia — " + str(bio.rotulo))
	if not (bio.titulos as Array).is_empty():
		_lbl("Títulos: " + ", ".join(bio.titulos), 13, Style.GOLD)
	if not str(bio.origem_poder).is_empty():
		_lbl("Como ganhou o poder: " + str(bio.origem_poder), 12)
	var lived: Array = bio.vivido
	if lived.is_empty():
		_lbl("Ainda não viveu nada digno de nota neste universo.", 12, Style.TEXT_DIM)
	if lived.size() > 24:
		_lbl("(os %d feitos mais antigos estão na crônica)" % (lived.size() - 24), 11, Style.TEXT_DIM)
	for f in lived.slice(maxi(0, lived.size() - 24)):
		var h := HBoxContainer.new()
		var idx := int(f.cronica)
		var l := Style.label("dia %d — %s" % [int(f.dia), str(f.texto)], 12, Style.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		h.add_child(l)
		if idx >= 0:
			h.add_child(Style.button("ver na crônica", func() -> void:
				_cron_focus = idx
				_tab = "cronica"
				_build(), 22))
		_box.add_child(h)
	if not str(bio.passado_proposto).is_empty():
		ForgeCommon.section(_box, "Passado proposto pelo gerador (antes da simulação — não foi vivido aqui)")
		_lbl(str(bio.passado_proposto), 12, Style.TEXT_DIM)


func _people() -> void:
	var s := uw.session
	if not _rel_iid.is_empty() and s.instances().has(_rel_iid):
		_relations()
		return
	ForgeCommon.section(_box, "Personagens do universo")
	_lbl("Para conversar com alguém, chegue perto de corpo inteiro e aperte %s. A ficha de cada pessoa mostra a árvore genealógica, a biografia (o que viveu aqui) e o que ela sente, sabe e acredita." % Forja.key_of("conversar"), 12, Style.TEXT_DIM)
	var rids := []
	var opts := OptionButton.new()
	for r in s.regions():
		rids.append(str(r.id))
		opts.add_item(str(r.get("nome", r.id)))
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		var me := str(iid) == uw.player_iid
		_lbl("%s%s — %s%s" % ["★ " if me else "", str(rec.get("def", {}).get("nome", "?")), uw.where_text(str(iid)),
			"" if str(rec.get("estado", "ativo")) == "ativo" else " (%s)" % rec.estado], 14, Style.GOLD if me else Style.TEXT)
		var sw := s.social()
		var tt := sw.ties_text(str(iid))
		if not tt.is_empty():
			_lbl("   laços: " + tt, 12, Style.TEXT_DIM)
		var ff := sw.deeds(str(iid))
		if not ff.is_empty():
			_lbl("   feitos: " + " • ".join(ff.slice(maxi(0, ff.size() - 4)).map(func(f: Dictionary) -> String: return "%s (dia %d)" % [f.texto, int(f.dia)])), 12, Style.TEXT_DIM)
		var who0 := str(iid)
		var alive0 := str(rec.get("estado", "ativo")) != "morto"
		var rb := Style.button("Ficha de %s (família, biografia, relações)" % str(rec.get("def", {}).get("nome", "?")), func() -> void:
			_rel_iid = who0
			_build(), 26)
		rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_box.add_child(rb)
		if alive0:
			var amb := Ambitions.texts(s, who0)
			if not amb.is_empty():
				_lbl("   ambições: " + " • ".join(amb), 12, Style.TEXT_DIM)
		if me or not alive0:
			continue
		if rec.has("viagem") or rids.is_empty():
			if uw.can_incarnate(who0).is_empty():
				_box.add_child(Style.button("Encarnar %s (assume a viagem)" % str(rec.get("def", {}).get("nome", "?")), func() -> void: _incarnate(who0), 28))
			continue
		var h := HBoxContainer.new()
		var dest := OptionButton.new()
		for r in s.regions():
			dest.add_item(str(r.get("nome", r.id)))
		h.add_child(Style.label("   mandar viajar para", 12, Style.TEXT_DIM))
		h.add_child(dest)
		var who := str(iid)
		h.add_child(Style.button("Partir", func() -> void:
			var res := uw.send_travel(who, str(rids[dest.selected]))
			_say(("Partiu (cerca de %s)." % UniverseSession.duration_text(float(res.horas))) if bool(res.ok) else "Não partiu: %s" % str(res.get("erro", "")), Style.GOLD if bool(res.ok) else Style.WARN)
			_build(), 28))
		h.add_child(Style.button("Duelo na arena (laboratório)", func() -> void: _duel(who), 28))
		if uw.can_incarnate(who).is_empty():
			h.add_child(Style.button("Encarnar", func() -> void: _incarnate(who), 28))
		_box.add_child(h)


## Duelo numa arena de laboratório (MU-04): você e a pessoa, em cópias — nada conta na história.
## O universo é salvo antes; "Voltar ao Meu Universo" (pausa) traz você de volta ao mesmo ponto.
func _duel(who: String) -> void:
	if uw.player == null:
		return
	if pm.save_position(pm.focus_entity()) != OK:
		_say("Não salvou; o duelo fica para depois.", Style.WARN)
		return
	var mine: Dictionary = uw.session.instances()[uw.player_iid].get("def", {})
	var other := str(uw.session.instances()[who].get("def_id", ""))
	Forja.goto(ARENA, {"teste_entidade": mine, "oponentes": [other], "voltar": {"cena": ARENA, "nav": {"mundo": pm.nav}, "rotulo": "vida no Meu Universo"}})


# ------------------------------------------------------------------ Pôr e criar (MU-02)

func _near_region() -> String:
	var rows := uw.region_rows(_focus())
	return str(rows[0].id) if not rows.is_empty() else ""


func _create() -> void:
	var s := uw.session
	var regs := _region_pairs()
	var near := _near_region()
	ForgeCommon.section(_box, "Pôr um personagem no universo")
	var h1 := HBoxContainer.new()
	var ents := []
	for d in Forja.listed("entidade"):
		if "objeto" in d.get("tags", []) or "alvo" in d.get("tags", []) or "populacao" in d.get("tags", []) or "surgido" in d.get("tags", []):
			continue                     # gente comum gerada e surgidos já moram no universo
		ents.append([Forja.registry.label_with_origin(d), str(d.id)])
	var oe := _opt(ents)
	var orr := _opt(regs)
	for i in orr.item_count:
		if str(orr.get_item_metadata(i)) == near:
			orr.selected = i
	h1.add_child(oe)
	h1.add_child(Style.label(" em ", 13, Style.TEXT))
	h1.add_child(orr)
	var team := SpinBox.new()
	team.min_value = 0
	team.max_value = 9
	team.prefix = "equipe"
	team.custom_minimum_size.x = 110
	h1.add_child(team)
	h1.add_child(Style.accent_button("Pôr", func() -> void:
		if oe.item_count == 0 or orr.item_count == 0:
			return
		uw.presence.unload_all()
		var a := randf() * TAU
		var iid := s.add_instance(str(oe.get_item_metadata(oe.selected)), str(orr.get_item_metadata(orr.selected)), Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 12.0), int(team.value))
		_say(("%s passou a morar em %s (cópia própria da definição)." % [s.instances()[iid].def.get("nome", "?"), orr.get_item_text(orr.selected)]) if not iid.is_empty() else "Não deu.", Style.GOLD if not iid.is_empty() else Style.WARN)
		_build(), 30))
	_box.add_child(h1)
	if ents.is_empty():
		_lbl("Você ainda não tem personagens seus (Forja de Personagem), nem exemplos visíveis (Biblioteca → Mostrar exemplos).", 12, Style.WARN)
	ForgeCommon.section(_box, "Pôr um item no chão")
	var h2 := HBoxContainer.new()
	var its := []
	for d2 in Forja.listed("item"):
		its.append([Forja.registry.label_with_origin(d2), str(d2.id)])
	var oi := _opt(its)
	var or2 := _opt(regs)
	for i in or2.item_count:
		if str(or2.get_item_metadata(i)) == near:
			or2.selected = i
	h2.add_child(oi)
	h2.add_child(Style.label(" em ", 13, Style.TEXT))
	h2.add_child(or2)
	h2.add_child(Style.accent_button("Pôr", func() -> void:
		if oi.item_count == 0 or or2.item_count == 0:
			return
		uw.presence.unload_all()
		var a := randf() * TAU
		var uid := s.place_item(str(oi.get_item_metadata(oi.selected)), str(or2.get_item_metadata(or2.selected)), Vector3(cos(a), 0, sin(a)) * randf_range(4.0, 14.0))
		_say("Item posto em %s (aparece no chão da cidade)." % or2.get_item_text(or2.selected) if not uid.is_empty() else "Não deu.", Style.GOLD if not uid.is_empty() else Style.WARN)
		_build(), 30))
	_box.add_child(h2)
	ForgeCommon.section(_box, "Variante (a instância vira uma definição nova sua, com o que viveu)")
	var h3 := HBoxContainer.new()
	var ov := _opt(_people_pairs())
	if ov.item_count == 0:
		_lbl("Ninguém além de você no universo ainda.", 12, Style.TEXT_DIM)
	var nm := LineEdit.new()
	nm.placeholder_text = "nome da variante"
	nm.custom_minimum_size.x = 220
	h3.add_child(ov)
	h3.add_child(nm)
	h3.add_child(Style.accent_button("Criar variante", func() -> void:
		if ov.item_count == 0:
			return
		var who := str(ov.get_item_metadata(ov.selected))
		var nome := nm.text.strip_edges()
		if nome.is_empty():
			nome = "%s (variante dia %d)" % [s.instances()[who].def.get("nome", "?"), s.day()]
		var v := s.make_variant(who, nome)
		_say(("Variante \"%s\" salva na biblioteca (autoral)." % nome) if not v.is_empty() else "Não deu.", Style.GOLD if not v.is_empty() else Style.WARN), 30))
	_box.add_child(h3)
	ForgeCommon.section(_box, "Realidade alternativa (um universo novo, cópia deste a partir de hoje; o original não muda)")
	var h4 := HBoxContainer.new()
	var rn := LineEdit.new()
	rn.placeholder_text = "nome da nova realidade"
	rn.custom_minimum_size.x = 260
	h4.add_child(rn)
	h4.add_child(Style.accent_button("Criar a realidade", func() -> void:
		if pm.save_position(pm.focus_entity()) != OK:
			_say("Não salvou o universo antes da cópia.", Style.WARN)
			return
		var fr := s.fork_universe(rn.text, "user://forja/universos")
		if not bool(fr.ok):
			_say("Não deu: %s" % str(fr.get("erro", "")), Style.WARN)
			return
		_alt_id = str(fr.id)
		_say("Realidade \"%s\" criada a partir do dia %d. Ela aparece no seletor do Meu Universo; dá para ir agora." % [str(fr.nome), s.day()])
		_build(), 30))
	_box.add_child(h4)
	if not _alt_id.is_empty() and Forja.registry.has(_alt_id):
		var alt_id := _alt_id
		_box.add_child(Style.button("Ir para \"%s\" agora (você continua sendo você lá)" % str(Forja.registry.get_def(alt_id).get("nome", alt_id)), func() -> void:
			Forja.settings["universo_principal"] = alt_id
			Forja.save_settings()
			Forja.goto(ARENA, {"mundo": {"universo": alt_id, "inst": uw.player_iid, "criador": uw.is_creator()}}), 30))
	ForgeCommon.section(_box, "Estilo visual do universo")
	if Forja.registry.is_base(s.universe_id):
		_lbl("O universo de exemplos é só leitura: crie um universo seu para escolher o estilo.", 12, Style.TEXT_DIM)
	else:
		var styles := [["padrão", ""]]
		for d3 in Forja.registry.list_by_origin("estilo_visual"):
			styles.append([str(d3.nome), str(d3.id)])
		var os := _opt(styles)
		var cur := str(s.universe_def().get("estilo_visual", ""))
		for i in os.item_count:
			if str(os.get_item_metadata(i)) == cur:
				os.selected = i
		var h5 := HBoxContainer.new()
		h5.add_child(os)
		h5.add_child(Style.accent_button("Usar este estilo", func() -> void:
			var raw := Forja.registry.get_raw(s.universe_id).duplicate(true)
			raw.estilo_visual = str(os.get_item_metadata(os.selected))
			var r := Forja.registry.save_def(raw)
			_say("Estilo: %s (vale da próxima vez que o mundo for montado — ao trocar de região ou reabrir)." % os.get_item_text(os.selected) if r.ok else "Não salvou: %s" % r.erro, Style.GOLD if r.ok else Style.WARN), 30))
		_box.add_child(h5)
	ForgeCommon.section(_box, "Lugar novo no universo")
	if Forja.registry.is_base(s.universe_id):
		_lbl("O universo de exemplos é só leitura: lugares novos só em universos seus.", 12, Style.TEXT_DIM)
	else:
		var h6 := HBoxContainer.new()
		var ln := LineEdit.new()
		ln.placeholder_text = "nome do lugar"
		ln.custom_minimum_size.x = 220
		h6.add_child(ln)
		var ob := _opt([["cidade", "cidade"], ["bosque", "bosque"], ["ruínas", "ruinas"], ["deserto", "deserto"], ["geleira", "geleira"]])
		h6.add_child(ob)
		h6.add_child(Style.accent_button("Criar lugar", func() -> void:
			var rr := s.add_region(ln.text, str(ob.get_item_metadata(ob.selected)))
			_say(("Lugar criado: %s (mora numa cidade do planeta; veja no mapa)." % ln.text.strip_edges()) if bool(rr.ok) else str(rr.get("erro", "não deu")), Style.GOLD if bool(rr.ok) else Style.WARN)
			_build(), 30))
		_box.add_child(h6)
	ForgeCommon.section(_box, "Organizações do universo")
	var orgs := []
	for oid in Organizations.all(s.state.data):
		var o: Dictionary = Organizations.all(s.state.data)[oid]
		if Organizations.active(o) and Organizations.member_count(o) > 0:
			orgs.append(o)
	orgs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Organizations.member_count(a) > Organizations.member_count(b))
	if orgs.is_empty():
		_lbl("Nenhuma com membros do universo ainda (surgem sozinhas pelo que acontece).", 12, Style.TEXT_DIM)
	for o in orgs.slice(0, 8):
		var names := {}
		for iid in o.membros:
			names[iid] = str(s.instances().get(iid, {}).get("def", {}).get("nome", iid))
		_lbl("%s — %s, %d membro(s), prestígio %d%%" % [o.nome, o.rotulo, Organizations.member_count(o), int(float(o.prestigio) * 100)], 13, Style.TEXT)
		_lbl("   " + s.organizations().describe(o, names), 12, Style.TEXT_DIM)
	ForgeCommon.section(_box, "Mais")
	var dc := s.demo_count()
	if int(dc.get("personagens", 0)) + int(dc.get("itens", 0)) > 0:
		_box.add_child(Style.button("Tirar exemplos deste universo (%d personagem(ns), %d item(ns))…" % [int(dc.personagens), int(dc.itens)], func() -> void:
			Style.confirm(self, "Tirar os exemplos e testes deste universo? O que é seu fica (item seu que um exemplo carregava cai no chão).", "Tirar", func() -> void:
				uw.presence.unload_all()
				var rd := s.remove_demo()
				_say("Saíram: %s." % (", ".join(rd.personagens) if not (rd.personagens as PackedStringArray).is_empty() else "só itens"))
				_build()), 30))
	var back := {"cena": ARENA, "nav": {"mundo": pm.nav}, "rotulo": "vida no Meu Universo"}
	_box.add_child(Style.button("Gerador de personagens (volta aqui) — salva antes", func() -> void:
		if pm.save_position(pm.focus_entity()) == OK:
			Forja.goto("res://scenes/gerador_personagens.tscn", {"universo": s.universe_id, "voltar": back}), 30))
	_box.add_child(Style.button("Gerenciar o universo (tela completa; volta aqui) — salva antes", func() -> void:
		if pm.save_position(pm.focus_entity()) == OK:
			Forja.goto(MANAGE, {"voltar": back}), 30))


# ------------------------------------------------------------------ Drama (Parte 3)

func _drama() -> void:
	var sw := uw.session.social()
	ForgeCommon.section(_box, "Regras do drama (deste universo)")
	var h := HBoxContainer.new()
	h.add_child(Style.label("Ritmo: ", 13, Style.TEXT))
	var cur := str(sw.rule("frequencia"))
	for f in ["calmo", "normal", "novela"]:
		var fid: String = f
		var txt := ("● " if fid == cur else "") + fid
		h.add_child((Style.accent_button if fid == cur else Style.button).call(txt, func() -> void:
			sw.set_rule("frequencia", fid)
			_say("Ritmo do drama: %s — %s." % [fid, str(sw.cfg.get("frequencias", {}).get(fid, {}).get("texto", ""))])
			_build(), 30))
	_box.add_child(h)
	var h2 := HBoxContainer.new()
	var final := str(sw.rule("morte_encarnado")) == "definitiva"
	h2.add_child(Style.button("Se quem eu encarno cai para um inimigo: %s" % ("morre de verdade" if final else "fica ferido e é socorrido"), func() -> void:
		sw.set_rule("morte_encarnado", "ferido" if final else "definitiva")
		_say("Regra do universo: quem você encarna %s." % ("fica ferido e é socorrido" if final else "morre de verdade (você volta a ser o criador e a história segue)"))
		_build(), 28))
	var mortes := bool(sw.rule("mortes"))
	h2.add_child(Style.button("Vinganças podem matar: %s" % ("sim" if mortes else "não"), func() -> void:
		sw.set_rule("mortes", not mortes)
		_build(), 30))
	_box.add_child(h2)
	# Etapa 8 (MT-03): a ferrugem é ligável por universo.
	var hrust := HBoxContainer.new()
	var rust := bool(sw.rule("ferrugem"))
	hrust.add_child(Style.button("Ferro e aço enferrujam com água e tempo: %s" % ("sim" if rust else "não"), func() -> void:
		sw.set_rule("ferrugem", not rust)
		_say("Regra do universo: %s." % ("o metal não enferruja mais" if rust else "ferro e aço largados ao tempo enferrujam (bronze e ouro, não)"))
		_build(), 28))
	_box.add_child(hrust)
	var hs := HBoxContainer.new()
	hs.add_child(Style.label("Gente comum ganha poder sozinha: ", 13, Style.TEXT))
	var rn := sw.rise.rate_name()
	for f3 in ["nunca", "raro", "normal", "comum"]:
		var sid3: String = f3
		hs.add_child((Style.accent_button if sid3 == rn else Style.button).call(("● " if sid3 == rn else "") + sid3, func() -> void:
			sw.set_rule("surgimento", sid3)
			_say("Surgimento de heróis e vilões: %s — %s." % [sid3, str(sw.cfg.get("surgimento_regra", {}).get(sid3, {}).get("texto", ""))])
			_build(), 28))
	_box.add_child(hs)
	var hf := HBoxContainer.new()
	hf.add_child(Style.label("Casais têm filhos: ", 13, Style.TEXT))
	var fn := sw.family.rate_name()
	for f4 in ["nenhum", "poucos", "normal", "muitos"]:
		var fid4: String = f4
		hf.add_child((Style.accent_button if fid4 == fn else Style.button).call(("● " if fid4 == fn else "") + fid4, func() -> void:
			sw.set_rule("filhos", fid4)
			_say("Filhos neste universo: %s — %s." % [fid4, str(sw.cfg.get("filhos_regra", {}).get(fid4, {}).get("texto", ""))])
			_build(), 28))
	_box.add_child(hf)
	_groups_section(sw)
	_narrator_rules(sw)
	ForgeCommon.section(_box, "Regras dos sentimentos (deste universo)")
	var hr := HBoxContainer.new()
	hr.add_child(Style.label("Romance: ", 13, Style.TEXT))
	var rom := str(sw.rule("romance"))
	for f2 in [["livre", "livre"], ["raro", "raro"], ["nenhum", "não existe"]]:
		var rid2: String = f2[0]
		hr.add_child((Style.accent_button if rid2 == rom else Style.button).call(("● " if rid2 == rom else "") + str(f2[1]), func() -> void:
			sw.set_rule("romance", rid2)
			_say("Romance neste universo: %s. (Sempre só entre adultos, nunca entre parentes.)" % str(f2[1]))
			_build(), 28))
	_box.add_child(hr)
	var hl := HBoxContainer.new()
	hl.add_child(Style.label("Gente com vida social completa por região: ", 13, Style.TEXT))
	var capv := int(sw.rule("vida_social_max"))
	for cv in [50, 100, 200, 400]:
		var cvv: int = cv
		hl.add_child((Style.accent_button if cvv == capv else Style.button).call(("● " if cvv == capv else "") + str(cvv), func() -> void:
			sw.set_rule("vida_social_max", cvv)
			_say("Até %d pessoas por região com vida social completa (acima disso ficam os seus, os notáveis e quem já tem laços)." % cvv)
			_build(), 28))
	_box.add_child(hl)
	_lbl("Quanto cada acontecimento pesa no que as pessoas sentem (×0 = não muda nada; ×1 = normal; ×2 = o dobro). O tempo apaga devagar afeto, atração, medo e mágoa comum; mágoa grave (70 ou mais) não se apaga.", 12, Style.TEXT_DIM)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	for er in sw.event_rules():
		var eid := str(er.id)
		var row := HBoxContainer.new()
		var nl := Style.label(str(er.rotulo), 12, Style.TEXT)
		nl.custom_minimum_size.x = 250
		nl.clip_text = true
		row.add_child(nl)
		for m in [0.0, 0.5, 1.0, 2.0]:
			var mm: float = m
			var on := is_equal_approx(float(er.peso), mm)
			var bt := Style.button(("●" if on else "") + "×%s" % str(mm).trim_suffix(".0"), func() -> void:
				sw.set_event_mult(eid, mm)
				_say("“%s” agora pesa ×%s neste universo." % [str(er.rotulo), str(mm).trim_suffix(".0")])
				_build(), 24)
			bt.custom_minimum_size.x = 52
			row.add_child(bt)
		grid.add_child(row)
	_box.add_child(grid)
	ForgeCommon.section(_box, "Quem segue quem, juramentos e promessas")
	var any_f := false
	for ld in sw.d.get("seguidores", {}):
		for fw in sw.talk.followers(str(ld)):
			any_f = true
			_lbl("%s segue %s%s%s" % [sw.nome(fw), sw.nome(str(ld)), " — por medo" if bool(sw.d.seguidores[ld][fw].get("medo", false)) else "", " (jurou lealdade)" if sw.talk.oath_of(fw) == str(ld) else ""], 13)
	for pr in (sw.d.get("promessas", []) as Array).slice(maxi(0, (sw.d.get("promessas", []) as Array).size() - 8)):
		any_f = true
		_lbl("%s prometeu a %s: %s — %s" % [sw.nome(str(pr.de)), sw.nome(str(pr.para)), str(pr.texto), str({"aberta": "até o dia %d" % int(pr.prazo)}.get(str(pr.estado), str(pr.estado)))], 13,
			Style.WARN if str(pr.estado) == "quebrada" else Style.TEXT)
	if not any_f:
		_lbl("Ninguém ainda.", 12, Style.TEXT_DIM)
	ForgeCommon.section(_box, "Heróis e vilões que surgiram (GERADOS — fora do seu cânone até você promover)")
	var risen := sw.rise.list()
	if risen.is_empty():
		_lbl("Ninguém ainda.", 12, Style.TEXT_DIM)
	for e in risen:
		var who := str(e.iid)
		_lbl("%s — %s (dia %d, %s)%s%s" % [e.nome, "vilão" if str(e.papel) == "vilao" else "herói", int(e.dia), uw.where_text(who), " • autoral" if bool(e.autoral) else "", " • morto" if bool(e.morto) else ""], 13, Style.GOLD if str(e.papel) == "heroi" else Style.WARN)
		_lbl("   " + str(e.texto), 12, Style.TEXT_DIM)
		if bool(e.autoral):
			continue
		var hb := HBoxContainer.new()
		hb.add_child(Style.button("Promover a autoral", func() -> void:
			var r := sw.rise.promote(who)
			_say(("%s agora é seu (autoral)." % sw.nome(who)) if bool(r.ok) else "Não deu: %s" % str(r.erro), Style.GOLD if bool(r.ok) else Style.WARN)
			_build(), 28))
		hb.add_child(Style.button("Apagar…", func() -> void:
			Style.confirm(self, "Apagar %s do universo? A ficha e o poder gerados saem da biblioteca (o que %s carregava fica no chão). Não dá para desfazer." % [sw.nome(who), sw.nome(who)], "Apagar", func() -> void:
				uw.presence.unload_all()
				var r2 := sw.rise.erase(who)
				_say("Apagado." if bool(r2.ok) else "Não deu: %s" % str(r2.erro), Style.GOLD if bool(r2.ok) else Style.WARN)
				_build()), 28))
		_box.add_child(hb)
	ForgeCommon.section(_box, "Juras de vingança")
	var any := false
	for a in sw.d.juras:
		var j: Dictionary = sw.d.juras[a]
		any = true
		_lbl("%s jurou vingança contra %s%s (dia %d)" % [sw.nome(str(a)), sw.nome(str(j.alvo)), str(j.get("motivo", "")), int(j.get("dia", 0))], 13, Style.TEXT)
	if not any:
		_lbl("Nenhuma.", 12, Style.TEXT_DIM)
	ForgeCommon.section(_box, "Casais e rivalidades")
	var rows := []
	for k in sw.d.lacos:
		var l: Dictionary = sw.d.lacos[k]
		var ab: PackedStringArray = str(k).split("|")
		var word := str({"casal": "casados", "namoro": "namoram", "rivais": "rivais"}.get(str(l.get("tipo", "")), str(l.get("tipo", ""))))
		rows.append("%s e %s — %s desde o dia %d" % [sw.nome(ab[0]), sw.nome(ab[1]), word, int(l.get("desde", 0))])
	if rows.is_empty():
		_lbl("Nenhum ainda.", 12, Style.TEXT_DIM)
	for r in rows:
		_lbl(str(r), 13, Style.TEXT)
	ForgeCommon.section(_box, "Segredos (só você vê)")
	var secs := (sw.d.segredos as Array).filter(func(x: Dictionary) -> bool: return not bool(x.get("revelado", false)))
	if secs.is_empty():
		_lbl("Nenhum.", 12, Style.TEXT_DIM)
	for sc in secs.slice(maxi(0, secs.size() - 10)):
		_lbl("%s %s (sabem: %d)" % [sw.nome(str(sc.sobre[0])), str(sc.texto), (sc.conhecem as Dictionary).size()], 13, Style.TEXT)
	ForgeCommon.section(_box, "Rumores que correm")
	var rums: Array = sw.d.rumores
	if rums.is_empty():
		_lbl("Nenhum.", 12, Style.TEXT_DIM)
	var recent := rums.slice(maxi(0, rums.size() - 10))
	recent.reverse()
	for r in recent:
		_lbl("“%s” — %d pessoa(s) sabem, em %d lugar(es)" % [str(r.texto), (r.conhecem as Dictionary).size(), (r.regioes as Dictionary).size()], 12, Style.TEXT_DIM)


# ------------------------------------------------------------------ Grupos (Etapa 6)

var _new_grp := {"nome": "", "tipo": "guilda"}


## Os grupos do universo (líder, membros, objetivo, rivais, território, segredos — você, criador, vê
## todos os segredos), os da biblioteca para pôr aqui, e o formulário para criar o seu.
func _groups_section(sw: SocialWeb) -> void:
	ForgeCommon.section(_box, "Grupos com agenda")
	var grp := sw.groups
	var act := grp.active()
	if act.is_empty():
		_lbl("Nenhum grupo ainda. Eles surgem da vida das pessoas — ou você põe um.", 12, Style.TEXT_DIM)
	for g in act:
		var d := grp.describe(g, true)
		_lbl("%s — %s em %s%s • líder: %s • %d membro(s): %s" % [d.nome, d.tipo, d.territorio, " • FORA DA LEI" if bool(d.fora_da_lei) else "", d.lider_nome, (d.membros as Array).size(), ", ".join(d.membros)], 13, Style.GOLD)
		var extra := "   objetivo: %s" % d.objetivo
		if not (d.rivais as Array).is_empty():
			extra += " • rivais: " + ", ".join(d.rivais)
		if not (d.guerra as Array).is_empty():
			extra += " • EM GUERRA com " + ", ".join(d.guerra)
		_lbl(extra, 12, Style.TEXT)
		if not (d.segredos as Array).is_empty():
			_lbl("   segredo: " + "; ".join(d.segredos), 12, Style.WARN)
	var types := SocialGroups.types()
	var people := _people_pairs(func(iid: String) -> bool: return sw.can_fight(iid) and grp.of(iid).is_empty())
	var lib: Array = uw.session.registry.list("grupo")
	if not lib.is_empty() and not people.is_empty():
		var h := HBoxContainer.new()
		h.add_child(Style.label("Pôr um grupo da biblioteca: ", 12, Style.TEXT))
		var og := _opt(lib.map(func(x: Dictionary) -> Array: return ["%s (%s)" % [str(x.nome), str(types.get(str(x.get("tipo_grupo", "")), {}).get("rotulo", "grupo"))], str(x.id)]))
		var ol := _opt(people)
		h.add_child(og)
		h.add_child(Style.label(" liderado por ", 12, Style.TEXT))
		h.add_child(ol)
		h.add_child(Style.accent_button("Pôr no universo", func() -> void:
			var lead := str(ol.get_item_metadata(ol.selected))
			sw.begin_now()
			var ng := grp.found_from_def(str(og.get_item_metadata(og.selected)), lead, Ambitions.where_rid(uw.session, lead))
			sw.end_now()
			_say(("%s agora existe em %s." % [str(ng.nome), sw.place_name(str(ng.territorio))]) if not ng.is_empty() else "Não deu: a pessoa já é de um grupo, ou não pode liderar.", Style.GOLD if not ng.is_empty() else Style.WARN)
			_build(), 28))
		_box.add_child(h)
	if people.is_empty():
		return
	var f := HBoxContainer.new()
	f.add_child(Style.label("Criar um grupo meu: ", 12, Style.TEXT))
	var ne := LineEdit.new()
	ne.placeholder_text = "Nome do grupo"
	ne.text = str(_new_grp.nome)
	ne.custom_minimum_size.x = 220
	ne.text_changed.connect(func(t: String) -> void: _new_grp.nome = t)
	f.add_child(ne)
	var ot := _opt(types.keys().map(func(k: String) -> Array: return [str(types[k].rotulo), k]))
	for i in ot.item_count:
		if str(ot.get_item_metadata(i)) == str(_new_grp.tipo):
			ot.selected = i
	ot.item_selected.connect(func(i2: int) -> void: _new_grp.tipo = str(ot.get_item_metadata(i2)))
	f.add_child(ot)
	f.add_child(Style.label(" líder ", 12, Style.TEXT))
	var ol2 := _opt(people)
	f.add_child(ol2)
	f.add_child(Style.accent_button("Criar e pôr no universo", func() -> void:
		var nm := str(_new_grp.nome).strip_edges()
		if nm.is_empty():
			_say("Dê um nome ao grupo.", Style.WARN)
			return
		var gd := DefTypes.new_def("grupo", nm)
		gd.tipo_grupo = str(_new_grp.tipo)
		gd.objetivo = str(types[str(_new_grp.tipo)].get("objetivo", ""))
		gd.origem = "autoral"
		var rs := uw.session.registry.save_def(gd)
		if not bool(rs.get("ok", false)):
			_say("Não deu para salvar na biblioteca: %s" % str(rs.get("erro", "")), Style.WARN)
			return
		var lead2 := str(ol2.get_item_metadata(ol2.selected))
		sw.begin_now()
		var ng2 := grp.found_from_def(str(rs.def.id), lead2, Ambitions.where_rid(uw.session, lead2))
		sw.end_now()
		_new_grp = {"nome": "", "tipo": "guilda"}
		_say(("%s está na sua biblioteca (AUTORAL) e no universo, liderado por %s." % [nm, sw.nome(lead2)]) if not ng2.is_empty() else "Salvo na biblioteca, mas não deu para pôr no universo.", Style.GOLD if not ng2.is_empty() else Style.WARN)
		_build(), 28))
	_box.add_child(f)


# ------------------------------------------------------------------ Narrador (Etapa 5)

var _new_pat := {"nome": "", "tipo": "sentimento", "sentimento": "ressentimento", "minimo": 60, "acontecimentos": {}}


## O narrador: quantas situações por região, o que está aberto agora, os padrões (ligar, desligar)
## e o formulário para criar o seu.
func _narrator_rules(sw: SocialWeb) -> void:
	ForgeCommon.section(_box, "Narrador (procura situações com potencial e faz acontecer)")
	_lbl("A intensidade é o ritmo lá de cima (calmo, normal, novela). Cada situação vira um fio (aba Fios) e, quando amadurece, um acontecimento.", 12, Style.TEXT_DIM)
	var nar := sw.narrator
	var hl := HBoxContainer.new()
	hl.add_child(Style.label("Situações abertas ao mesmo tempo por região: ", 13, Style.TEXT))
	var cur := nar.limit()
	for v in [0, 1, 2, 3, 5]:
		var vv: int = v
		hl.add_child((Style.accent_button if vv == cur else Style.button).call(("● " if vv == cur else "") + (str(vv) if vv > 0 else "nenhuma"), func() -> void:
			sw.set_rule("fios_por_regiao", vv)
			_say("Narrador: até %d situação(ões) por região." % vv if vv > 0 else "Narrador desligado: nenhuma situação nova.")
			_build(), 28))
	_box.add_child(hl)
	var open_s := nar.open_list()
	if open_s.is_empty():
		_lbl("Nenhuma situação aberta agora.", 12, Style.TEXT_DIM)
	for sit in open_s:
		_lbl("• %s — %s (%s; amadurece no dia %d)%s" % [str(sit.titulo), str(sit.nome), sw.place_name(str(sit.regiao)), int(sit.amadurece), " • esperando acontecer na sua frente" if str(sit.estado) == "madura" else ""], 13, Style.TEXT)
	for sit2 in nar.closed_list(4):
		_lbl("  encerrada (dia %d): %s → %s" % [int(sit2.get("fim_dia", 0)), str(sit2.titulo), str(sit2.get("desfecho", ""))], 12, Style.TEXT_DIM)
	_lbl("Padrões de situação (os da FORJA e os seus):", 13, Style.GOLD)
	var conds: Dictionary = Narrator.cfg().get("condicoes", {})
	var evs: Dictionary = Narrator.cfg().get("acontecimentos", {})
	for p in nar.patterns():
		var pid := str(p.id)
		var on := bool(p.ligado)
		var row := HBoxContainer.new()
		row.add_child(Style.button("ligado" if on else "desligado", func() -> void:
			nar.set_enabled(pid, not on)
			_build(), 26))
		var lb := Style.label("%s%s — procura: %s • pode virar: %s" % [str(p.nome), " (seu)" if str(p.get("origem", "")) == "seu" else "", str(conds.get(str(p.condicao.tipo), "?")).to_lower(),
			", ".join((p.acontecimentos as Array).map(func(e: Variant) -> String: return str(evs.get(str(e), e)).to_lower()))], 12, Style.TEXT if on else Style.TEXT_DIM)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.clip_text = true
		lb.tooltip_text = lb.text
		row.add_child(lb)
		if str(p.get("origem", "")) == "seu":
			row.add_child(Style.button("Apagar…", func() -> void:
				Style.confirm(self, "Apagar o seu padrão \"%s\"? Vale para todos os universos. Não dá para desfazer." % str(p.nome), "Apagar", func() -> void:
					Narrator.delete_user_pattern(pid)
					_build()), 26))
		_box.add_child(row)
	# Criar o meu padrão
	_lbl("Criar um padrão meu:", 13, Style.GOLD)
	var f1 := HBoxContainer.new()
	var name_e := LineEdit.new()
	name_e.placeholder_text = "Nome (ex.: Inveja do vizinho)"
	name_e.text = str(_new_pat.nome)
	name_e.custom_minimum_size.x = 260
	name_e.text_changed.connect(func(t: String) -> void: _new_pat.nome = t)
	f1.add_child(name_e)
	f1.add_child(Style.label(" procura: ", 12, Style.TEXT))
	var oc := _opt(conds.keys().map(func(k: String) -> Array: return [str(conds[k]), k]))
	for i in oc.item_count:
		if str(oc.get_item_metadata(i)) == str(_new_pat.tipo):
			oc.selected = i
	oc.fit_to_longest_item = false
	oc.custom_minimum_size.x = 420
	oc.clip_text = true
	oc.item_selected.connect(func(i2: int) -> void:
		_new_pat.tipo = str(oc.get_item_metadata(i2))
		_build())
	f1.add_child(oc)
	_box.add_child(f1)
	if str(_new_pat.tipo) == "sentimento":
		var f2 := HBoxContainer.new()
		f2.add_child(Style.label("   sentimento: ", 12, Style.TEXT))
		for k in SocialWeb.KEYS:
			var kk: String = k
			f2.add_child((Style.accent_button if kk == str(_new_pat.sentimento) else Style.button).call(str(RelationsView.NAMES.get(kk, kk)), func() -> void:
				_new_pat.sentimento = kk
				_build(), 24))
		f2.add_child(Style.label("  a partir de: ", 12, Style.TEXT))
		for mv in [40, 60, 80]:
			var mm: int = mv
			f2.add_child((Style.accent_button if mm == int(_new_pat.minimo) else Style.button).call(str(mm), func() -> void:
				_new_pat.minimo = mm
				_build(), 24))
		_box.add_child(f2)
	var f3 := HFlowContainer.new()
	f3.add_child(Style.label("   pode virar: ", 12, Style.TEXT))
	for e in evs:
		var ee := str(e)
		var sel: bool = (_new_pat.acontecimentos as Dictionary).has(ee)
		f3.add_child((Style.accent_button if sel else Style.button).call(("✓ " if sel else "") + str(evs[e]), func() -> void:
			if sel:
				(_new_pat.acontecimentos as Dictionary).erase(ee)
			else:
				_new_pat.acontecimentos[ee] = true
			_build(), 24))
	_box.add_child(f3)
	var mk := Style.accent_button("Criar padrão", func() -> void:
		var cond := {"tipo": str(_new_pat.tipo)}
		if str(_new_pat.tipo) == "sentimento":
			cond.sentimento = str(_new_pat.sentimento)
			cond.minimo = int(_new_pat.minimo)
			cond.mesma_cidade = true
		var r := Narrator.save_user_pattern({"nome": str(_new_pat.nome), "condicao": cond, "acontecimentos": (_new_pat.acontecimentos as Dictionary).keys()})
		if bool(r.ok):
			_say("Padrão \"%s\" criado. O narrador já procura por ele." % str(_new_pat.nome).strip_edges())
			_new_pat = {"nome": "", "tipo": "sentimento", "sentimento": "ressentimento", "minimo": 60, "acontecimentos": {}}
		else:
			_say("Não deu: %s." % str(r.erro), Style.WARN)
		_build(), 30)
	mk.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_box.add_child(mk)
	ForgeCommon.section(_box, "Planos de vilão e lugares dominados")
	var any_p := false
	for pl in sw.plans.active():
		any_p = true
		_lbl("%s — fase %d (%s)" % [str(pl.titulo), int(pl.fase) + 1, sw.place_name(str(pl.regiao))], 13, Style.WARN)
	for rid in sw.d.get("dominios", {}):
		var ru := sw.plans.ruler_of(str(rid))
		if not ru.is_empty():
			any_p = true
			_lbl("%s manda em %s" % [sw.nome(ru), sw.place_name(str(rid))], 13, Style.WARN)
	if not any_p:
		_lbl("Nenhum agora.", 12, Style.TEXT_DIM)


# ------------------------------------------------------------------ Mão invisível (Parte 3, J)

var _only_hand := false
var _alt_id := ""


func _opt(pairs: Array) -> OptionButton:
	var o := OptionButton.new()
	for p in pairs:
		o.add_item(str(p[0]))
		o.set_item_metadata(o.item_count - 1, p[1])
	return o


func _people_pairs(filter: Callable = Callable()) -> Array:
	var s := uw.session
	var out := []
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("estado", "")) == "morto" or str(iid) == uw.player_iid:
			continue
		if filter.is_valid() and not bool(filter.call(str(iid))):
			continue
		out.append(["%s (%s)" % [str(rec.get("def", {}).get("nome", "?")), uw.where_text(str(iid))], str(iid)])
	out.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	return out


func _region_pairs() -> Array:
	return uw.session.regions().map(func(r: Dictionary) -> Array: return [str(r.get("nome", r.id)), str(r.id)])


# ------------------------------------------------------------------ espécies, monstros e titãs (Etapa 7)

## Espécies deste universo (quem vive onde, relações entre os povos), ninhos de monstros com o
## perigo de cada lugar, bestiário e titãs. Tudo o que se faz aqui é a sua mão invisível.
func _creatures() -> void:
	var s := uw.session
	var sw := s.social()
	var reg := s.registry
	var R := Species.rules()
	var go := func(r: Dictionary, okmsg: String) -> void:
		uw.presence.unload_all()
		_say(okmsg if bool(r.get("ok", false)) else "Não deu: %s" % str(r.get("erro", "")), Style.GOLD if bool(r.get("ok", false)) else Style.WARN)
		_build()
	var top := HBoxContainer.new()
	var tl := Style.label("Raças, monstros e titãs deste universo. Espécies novas você cria na Forja de Espécies.", 12, Style.TEXT_DIM)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tl)
	top.add_child(Style.button("Abrir a Forja de Espécies", func() -> void:
		if pm.save_position(pm.focus_entity()) != OK:
			_say("Não salvou; a Forja fica para depois.", Style.WARN)
			return
		Forja.goto("res://scenes/forja_especies.tscn", {"voltar": {"cena": ARENA, "nav": pm.nav, "rotulo": "Meu Universo"}}), 30))
	_box.add_child(top)
	# ---------------- povos
	ForgeCommon.section(_box, "Povos: quem vive onde")
	var present := {}
	for r in s.regions():
		var rid := str(r.id)
		var counts := s.species_in(rid)
		var parts := PackedStringArray()
		for sid in counts:
			present[sid] = true
			var spx := Species.get_def(reg, str(sid))
			parts.append("%d %s" % [int(counts[sid]), "de espécie apagada" if spx.is_empty() else (Species.nome(spx).to_lower() if int(counts[sid]) == 1 else Species.plural(spx))])
		var own := str(r.get("especie", ""))
		var kind := "lugar de %s" % Species.plural(Species.get_def(reg, own)) if not own.is_empty() and not Species.get_def(reg, own).is_empty() else ("misto" if counts.size() > 1 else "")
		_lbl("• %s%s: %s — %s" % [str(r.get("nome", rid)), " (%s)" % kind if not kind.is_empty() else "", ", ".join(parts) if not parts.is_empty() else "ninguém", SocialMonsters.danger_label(sw.monsters.danger(rid))], 13)
	var civs := Species.all(reg, "civilizada").map(func(d: Dictionary) -> Array: return [str(d.nome), str(d.id)])
	var hp := HBoxContainer.new()
	var osp := _opt(civs)
	var orp := _opt(_region_pairs())
	var qn := SpinBox.new()
	qn.min_value = 2
	qn.max_value = 30
	qn.value = 8
	hp.add_child(Style.label("Povoar ", 13))
	hp.add_child(orp)
	hp.add_child(Style.label(" com ", 13))
	hp.add_child(qn)
	hp.add_child(osp)
	hp.add_child(Style.accent_button("Povoar", func() -> void:
		if osp.item_count == 0 or orp.item_count == 0:
			return
		var rid2 := str(orp.get_item_metadata(orp.selected))
		var r := SocialWeb.populate(s, rid2, int(qn.value), absi(hash("%s|%d" % [rid2, s.day()])), true, str(osp.get_item_metadata(osp.selected)))
		go.call(r, "Chegaram %d moradores." % (r.get("instancias", []) as Array).size()), 30))
	_box.add_child(hp)
	if not reg.is_base(s.universe_id):
		var hr := HBoxContainer.new()
		var orx := _opt(_region_pairs())
		var osx := _opt([["misto (qualquer espécie)", ""]] + civs)
		hr.add_child(Style.label("Fazer de ", 13))
		hr.add_child(orx)
		hr.add_child(Style.label(" um lugar de ", 13))
		hr.add_child(osx)
		hr.add_child(Style.button("Aplicar", func() -> void:
			var okk := s.set_region_species(str(orx.get_item_metadata(orx.selected)), str(osx.get_item_metadata(osx.selected)))
			go.call({"ok": okk, "erro": "não deu para gravar"}, "Feito: quem nascer ou chegar ali sem espécie definida será desse povo, e as construções seguem a cultura dele."), 30))
		_box.add_child(hr)
	var orgs: Dictionary = Organizations.all(s.state.data)
	var olines := PackedStringArray()
	for oid in orgs:
		var lab := s.org_species_label(orgs[oid])
		if Organizations.active(orgs[oid]) and not lab.is_empty():
			olines.append("%s (%s)" % [str(orgs[oid].nome), lab])
	if not olines.is_empty():
		_lbl("Organizações e Estados: %s." % ", ".join(olines), 12, Style.TEXT_DIM)
	# ---------------- relações
	ForgeCommon.section(_box, "Relações entre as espécies (regra deste universo)")
	var ids: Array = present.keys()
	ids.sort()
	var table := sw.species_relations()
	for key in table:
		for x in str(key).split("|"):
			if not x in ids and not Species.get_def(reg, x).is_empty():
				ids.append(x)
	var kinds := []
	for k in R.get("relacoes", {}):
		kinds.append([str(R.relacoes[k].get("rotulo", k)), str(k)])
	if ids.size() < 2:
		_lbl("Só há uma espécie de gente aqui. Traga outro povo (acima) e escolha como eles se veem: aliança, comércio, desconfiança ou ódio antigo.", 12, Style.TEXT_DIM)
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := str(ids[i])
			var b := str(ids[j])
			var hx := HBoxContainer.new()
			var lx := Style.label("%s e %s:" % [Species.nome(Species.get_def(reg, a)), Species.nome(Species.get_def(reg, b))], 13)
			lx.custom_minimum_size.x = 320
			hx.add_child(lx)
			var ok := _opt(kinds)
			var cur := Species.relation(table, a, b)
			for q in ok.item_count:
				if str(ok.get_item_metadata(q)) == cur:
					ok.select(q)
			ok.item_selected.connect(func(q: int) -> void:
				sw.set_species_relation(a, b, str(ok.get_item_metadata(q)))
				_say("Regra gravada. Vale como primeira impressão entre quem ainda não se conhece — e o narrador passa a procurar (ou deixa de procurar) o “ódio antigo”."))
			hx.add_child(ok)
			_box.add_child(hx)
	# ---------------- monstros
	ForgeCommon.section(_box, "Ninhos de monstros")
	var nests := sw.monsters.nests()
	if nests.is_empty():
		_lbl("Nenhum ninho neste universo.", 12, Style.TEXT_DIM)
	for n in nests:
		var sp := Species.get_def(reg, str(n.especie))
		var hn := HBoxContainer.new()
		var lord := str(n.get("senhor", ""))
		var ln := Style.label("• %s de %s perto de %s — %d bichos, fome %d%%, %d ataque(s)%s" % [str(sp.get("ninho", {}).get("rotulo", "ninho")).capitalize(), Species.plural(sp),
			sw.place_name(str(n.regiao)), int(n.n), int(clampf(float(n.fome), 0.0, 1.0) * 100.0), int(n.get("ataques", 0)), " — obedecem a %s" % sw.nome(lord) if not lord.is_empty() else ""], 13)
		ln.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ln.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hn.add_child(ln)
		if uw.player != null and not uw.player_iid.is_empty():
			var nid := str(n.id)
			hn.add_child(Style.button("Tentar domar (%d%%)" % int(sw.monsters.tame_chance(uw.player_iid, nid) * 100.0), func() -> void:
				uw.sync_player()
				var r := sw.hand.tame(uw.player_iid, nid)
				go.call(r, "Deu certo: ele agora anda com você e luta do seu lado."), 28))
		_box.add_child(hn)
	var beasts := Species.all(reg, "fera").map(func(d: Dictionary) -> Array: return [str(d.nome), str(d.id)])
	var hm := HBoxContainer.new()
	var om := _opt(beasts)
	var orm := _opt(_region_pairs())
	hm.add_child(Style.label("Pôr um ninho de ", 13))
	hm.add_child(om)
	hm.add_child(Style.label(" perto de ", 13))
	hm.add_child(orm)
	hm.add_child(Style.accent_button("Pôr", func() -> void:
		if om.item_count == 0 or orm.item_count == 0:
			return
		go.call(sw.hand.place_nest(str(om.get_item_metadata(om.selected)), str(orm.get_item_metadata(orm.selected))), "O bando se instalou. Com o tempo cresce, passa fome e ataca."), 30))
	_box.add_child(hm)
	# ---------------- bestiário
	ForgeCommon.section(_box, "Bestiário (preenche quando você ou alguém do universo encontra a criatura)")
	var hnest := HBoxContainer.new()
	hnest.add_child(Style.label("Ninhos aparecem sozinhos: ", 13))
	var nl: Dictionary = SocialMonsters.cfg().get("surgir", {}).get("regra_rotulos", {})
	var on := _opt(nl.keys().map(func(k: String) -> Array: return [str(nl[k]), k]))
	for q0 in on.item_count:
		if str(on.get_item_metadata(q0)) == sw.monsters.spawn_rate_name():
			on.select(q0)
	on.item_selected.connect(func(q1: int) -> void:
		sw.set_rule("ninhos", str(on.get_item_metadata(q1)))
		_say("Regra gravada."))
	hnest.add_child(on)
	_box.add_child(hnest)
	var best := sw.monsters.bestiary()
	if best.is_empty():
		_lbl("Ainda vazio: ninguém viu um monstro.", 12, Style.TEXT_DIM)
	for b2 in best:
		_lbl("• " + str(b2.texto), 13)
	# ---------------- titãs
	ForgeCommon.section(_box, "Titãs")
	var hrule := HBoxContainer.new()
	hrule.add_child(Style.label("Titãs despertam sozinhos: ", 13))
	var rl: Dictionary = SocialTitans.cfg().get("regra_rotulos", {})
	var ot := _opt(rl.keys().map(func(k: String) -> Array: return [str(rl[k]), k]))
	for q2 in ot.item_count:
		if str(ot.get_item_metadata(q2)) == sw.titans.rate_name():
			ot.select(q2)
	ot.item_selected.connect(func(q3: int) -> void:
		sw.set_rule("titas", str(ot.get_item_metadata(q3)))
		_say("Regra gravada."))
	hrule.add_child(ot)
	_box.add_child(hrule)
	var titans := sw.titans.all()
	if titans.is_empty():
		_lbl("Nenhum titã conhecido. Pela regra, um que ninguém conhecia pode acordar no lugar mais vazio.", 12, Style.TEXT_DIM)
	for t in titans:
		var ht := HBoxContainer.new()
		var lt := Style.label("• " + sw.titans.describe(t), 13, Style.WARN if str(t.estado) == "desperto" else Style.TEXT)
		lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lt.tooltip_text = str(t.historia)
		ht.add_child(lt)
		if str(t.estado) == "dormindo":
			var tid := str(t.id)
			ht.add_child(Style.button("Despertar", func() -> void:
				Style.confirm(self, "Despertar %s? Ele vai andar até as cidades; os moradores fogem, e pode morrer gente." % str(t.nome), "Despertar", func() -> void:
					go.call(sw.hand.awaken_titan(tid), "A terra tremeu. Está nas manchetes.")), 28))
		_box.add_child(ht)
		_lbl("   " + str(t.historia), 12, Style.TEXT_DIM)
	var hb := HBoxContainer.new()
	var orb := _opt(_region_pairs())
	var nmt := LineEdit.new()
	nmt.placeholder_text = "nome (vazio = um nome gerado)"
	nmt.custom_minimum_size.x = 220
	var alt := SpinBox.new()
	alt.min_value = 30
	alt.max_value = 200
	alt.value = 60
	alt.suffix = " m"
	hb.add_child(Style.label("Pôr um titã para dormir sob ", 13))
	hb.add_child(orb)
	hb.add_child(nmt)
	hb.add_child(alt)
	hb.add_child(Style.accent_button("Pôr", func() -> void:
		if orb.item_count == 0:
			return
		var o := {"altura": float(alt.value)}
		if not nmt.text.strip_edges().is_empty():
			o.nome = nmt.text.strip_edges()
		go.call(sw.hand.bury_titan(str(orb.get_item_metadata(orb.selected)), o), "Ele dorme lá. A ficha dele está na sua biblioteca como GERADO."), 30))
	_box.add_child(hb)
	_lbl("De corpo inteiro o titã tem partes: mire nos pontos que brilham (cabeça e núcleo do peito doem o triplo); a casca absorve quase tudo. Abaixo de 66% e de 33% de vida ele entra em fúria.", 12, Style.TEXT_DIM)


func _hand() -> void:
	var s := uw.session
	var sw := s.social()
	_lbl("Você mexe no universo sem aparecer. A crônica conta o que acontece depois — nunca a sua mão (só você vê, na Crônica, em \"minhas intervenções\").", 12, Style.TEXT_DIM)
	var go := func(r: Dictionary, okmsg: String) -> void:
		uw.presence.unload_all()
		_say(okmsg if bool(r.get("ok", false)) else "Não deu: %s" % str(r.get("erro", "")), Style.GOLD if bool(r.get("ok", false)) else Style.WARN)
		_build()
	# Deixar um artefato
	ForgeCommon.section(_box, "Deixar um artefato num lugar")
	var arts := []
	for d in s.registry.list("item"):
		if "artefato" in d.get("categorias", []) or not (d.get("poderes", []) as Array).is_empty():
			arts.append([str(d.get("nome", d.id)), str(d.id)])
	var h1 := HBoxContainer.new()
	var oa := _opt(arts)
	var orr := _opt(_region_pairs())
	h1.add_child(oa)
	h1.add_child(Style.label(" em ", 13, Style.TEXT))
	h1.add_child(orr)
	h1.add_child(Style.accent_button("Deixar lá", func() -> void:
		if oa.item_count == 0 or orr.item_count == 0:
			return
		go.call(sw.hand.place_item(str(oa.get_item_metadata(oa.selected)), str(orr.get_item_metadata(orr.selected))), "Está lá, largado. Alguém vai achar."), 30))
	_box.add_child(h1)
	# Espalhar um rumor
	ForgeCommon.section(_box, "Espalhar um rumor FALSO (inventado por você)")
	var h2 := HBoxContainer.new()
	var op := _opt(_people_pairs())
	var ok := _opt(CreatorHand.RUMOR_TIPOS.keys().filter(func(k: String) -> bool: return k != "boato").map(func(k: String) -> Array: return [str(CreatorHand.RUMOR_TIPOS[k]), k]))
	h2.add_child(Style.label("dizem que ", 13, Style.TEXT))
	h2.add_child(op)
	h2.add_child(ok)
	h2.add_child(Style.accent_button("Espalhar", func() -> void:
		if op.item_count == 0:
			return
		go.call(sw.hand.spread_rumor(str(op.get_item_metadata(op.selected)), str(ok.get_item_metadata(ok.selected))), "O rumor começou a correr."), 30))
	_box.add_child(h2)
	ForgeCommon.section(_box, "Espalhar um rumor VERDADEIRO (algo que aconteceu)")
	var facts := sw.hand.true_facts("", 14)
	if facts.is_empty():
		_lbl("Ainda não aconteceu nada digno de virar rumor.", 12, Style.TEXT_DIM)
	else:
		var h2b := HBoxContainer.new()
		var of := _opt(facts.map(func(x: Dictionary) -> Array: return ["dia %d: %s" % [int(x.dia), str(x.texto)], int(x.i)]))
		of.fit_to_longest_item = false
		of.clip_text = true
		of.custom_minimum_size.x = 620
		var orf := _opt(_region_pairs())
		h2b.add_child(of)
		h2b.add_child(Style.label(" em ", 13, Style.TEXT))
		h2b.add_child(orf)
		h2b.add_child(Style.accent_button("Espalhar", func() -> void:
			var fi := int(of.get_item_metadata(of.selected))
			var fact: Dictionary = facts.filter(func(x: Dictionary) -> bool: return int(x.i) == fi)[0]
			go.call(sw.hand.spread_rumor("", "", str(orf.get_item_metadata(orf.selected)), "", fact), "A verdade começou a correr."), 30))
		_box.add_child(h2b)
	# Revelar um segredo
	ForgeCommon.section(_box, "Revelar um segredo a alguém")
	var secs := (sw.d.segredos as Array).filter(func(x: Dictionary) -> bool: return not bool(x.get("revelado", false)))
	if secs.is_empty():
		_lbl("Nenhum segredo agora.", 12, Style.TEXT_DIM)
	else:
		var h3 := HBoxContainer.new()
		var osc := _opt(secs.map(func(x: Dictionary) -> Array: return ["%s %s" % [sw.nome(str(x.sobre[0])), str(x.texto)], str(x.id)]))
		var ot := _opt(_people_pairs())
		h3.add_child(osc)
		h3.add_child(Style.label(" para ", 13, Style.TEXT))
		h3.add_child(ot)
		h3.add_child(Style.accent_button("Revelar", func() -> void:
			go.call(sw.hand.reveal_secret(str(osc.get_item_metadata(osc.selected)), str(ot.get_item_metadata(ot.selected))), "Agora sabe."), 30))
		_box.add_child(h3)
	# Provocar um encontro
	ForgeCommon.section(_box, "Provocar um encontro")
	var h4 := HBoxContainer.new()
	var o1 := _opt(_people_pairs())
	var o2 := _opt(_people_pairs())
	if o2.item_count > 1:
		o2.selected = 1
	h4.add_child(o1)
	h4.add_child(Style.label(" e ", 13, Style.TEXT))
	h4.add_child(o2)
	h4.add_child(Style.accent_button("Fazer se encontrarem", func() -> void:
		if o1.item_count == 0:
			return
		go.call(sw.hand.provoke_meeting(str(o1.get_item_metadata(o1.selected)), str(o2.get_item_metadata(o2.selected))), "Os caminhos se cruzaram."), 30))
	_box.add_child(h4)
	# Despertar o dom
	ForgeCommon.section(_box, "Despertar o dom de uma pessoa comum")
	var h5 := HBoxContainer.new()
	var oc := _opt(_people_pairs(func(iid: String) -> bool: return sw.rise.commoner(iid)))
	h5.add_child(oc)
	h5.add_child(Style.accent_button("Despertar", func() -> void:
		if oc.item_count == 0:
			return
		var who := str(oc.get_item_metadata(oc.selected))
		var r := sw.hand.awaken(who)
		go.call(r, "%s despertou — %s" % [sw.nome(who), str(r.get("texto", ""))]), 30))
	_box.add_child(h5)


func _chronicle_tab() -> void:
	var h := HBoxContainer.new()
	h.add_child((Style.button if _only_hand or _only_chapters else Style.accent_button).call("Tudo", func() -> void:
		_only_hand = false
		_only_chapters = false
		_build(), 28))
	h.add_child((Style.accent_button if _only_hand else Style.button).call("Minhas intervenções", func() -> void:
		_only_hand = true
		_only_chapters = false
		_build(), 28))
	h.add_child((Style.accent_button if _only_chapters else Style.button).call("Capítulos", func() -> void:
		_only_chapters = true
		_only_hand = false
		_build(), 28))
	_box.add_child(h)
	if _only_chapters:
		_chapters()
		return
	if not _only_hand:
		var all: Array = uw.session.state.data.get("cronologia", [])
		if _cron_focus >= 0 and _cron_focus < all.size():
			ForgeCommon.section(_box, "A manchete na crônica (com o que veio antes e depois)")
			for i in range(mini(all.size() - 1, _cron_focus + 4), maxi(-1, _cron_focus - 5), -1):
				var c: Dictionary = all[i]
				_lbl("%sdia %d — %s" % ["▶ " if i == _cron_focus else "   ", int(c.get("dia", 0)), Headlines.text_of(c)], 14 if i == _cron_focus else 12, Style.GOLD if i == _cron_focus else Style.TEXT_DIM)
			_box.add_child(Style.button("Mostrar a crônica inteira", func() -> void:
				_cron_focus = -1
				_build(), 28))
			return
		_chronicle(40)
		return
	var hist := uw.session.social().hand.history()
	if hist.is_empty():
		_lbl("Nenhuma intervenção sua ainda (aba Mão invisível).", 12, Style.TEXT_DIM)
	for e in hist:
		_lbl("dia %d — %s" % [int(e.dia), str(e.texto)], 13, Style.GOLD)
		var cons: Array = e.consequencias
		if cons.is_empty():
			_lbl("   (nada ainda)", 12, Style.TEXT_DIM)
		for c in cons.slice(0, 12):
			_lbl("   → dia %d — %s" % [int(c.get("dia", 0)), str(c.get("texto", ""))], 12, Style.TEXT_DIM)
		if cons.size() > 12:
			_lbl("   … e mais %d" % (cons.size() - 12), 12, Style.TEXT_DIM)


var _only_chapters := false


## Capítulos das suas histórias neste universo (NH-06), cada um com o que guarda: gravação e filme.
func _chapters() -> void:
	var s := uw.session
	var ch := StoryPath.chapters(s)
	if ch.is_empty():
		_lbl("Nenhum capítulo ainda. \"✎ Nova história\" (no alto) leva da ideia ao capítulo jogado e filmado.", 13, Style.TEXT_DIM)
	for c in ch:
		_lbl("Capítulo %d — %s (dia %d)" % [int(c.capitulo), str(c.titulo), int(c.dia)], 15, Style.GOLD)
		_lbl("   %s %s" % [str(c.resumo), str(c.desfecho)], 12, Style.TEXT_DIM)
		_lbl("   guarda: %s • %s" % ["gravação (replay)" if bool(c.tem_replay) else "sem gravação", "filme no Cinema" if bool(c.tem_filme) else "ainda não filmado"], 12, Style.TEXT if bool(c.tem_replay) else Style.TEXT_DIM)
		var row := HBoxContainer.new()
		var hid := str(c.id)
		var pid := str(c.producao)
		if bool(c.tem_filme):
			row.add_child(Style.button("Abrir o filme no Cinema", func() -> void:
				if pm.save_position(pm.focus_entity()) == OK:
					Forja.goto("res://scenes/cinema.tscn", {"cinema": pid, "voltar": {"cena": ARENA, "nav": {"mundo": pm.nav}, "rotulo": "vida no Meu Universo"}}), 28))
		elif bool(c.tem_replay):
			row.add_child(Style.button("Filmar este capítulo", func() -> void:
				if pm.save_position(pm.focus_entity()) == OK:
					Forja.settings["universo_principal"] = s.universe_id
					Forja.save_settings()
					Forja.goto("res://scenes/nova_historia.tscn", {"historia": hid, "etapa": "filmar", "voltar_mundo": pm.nav}), 28))
		if row.get_child_count() > 0:
			_box.add_child(row)
	var dr := StoryPath.drafts(s).filter(func(x: Dictionary) -> bool: return not x.has("capitulo"))
	if not dr.is_empty():
		ForgeCommon.section(_box, "Rascunhos (histórias começadas)")
		for x in dr:
			var did := str(x.id)
			_box.add_child(Style.button("Continuar \"%s\" (passo: %s)" % [str(x.get("titulo", "?")), str(x.get("etapa", "ideia"))], func() -> void:
				if pm.save_position(pm.focus_entity()) == OK:
					Forja.settings["universo_principal"] = s.universe_id
					Forja.save_settings()
					Forja.goto("res://scenes/nova_historia.tscn", {"historia": did, "etapa": str(x.get("etapa", "ideia")), "voltar_mundo": pm.nav}), 28))


# ------------------------------------------------------------------ Avisos (P-104)

func _notices() -> void:
	var s := uw.session
	ForgeCommon.section(_box, "Técnicas esperando a sua aprovação")
	var pend := uw.pending_all()
	if pend.is_empty():
		_lbl("Nenhuma.", 12, Style.TEXT_DIM)
	for p in pend:
		var pd := Forja.registry.get_def(str(p.poder))
		_lbl("%s descobriu \"%s\" (%s)%s" % [p.nome, str(p.app.get("nome", p.app.get("id", ""))), str(pd.get("nome", p.poder)), "" if bool(p.aqui) else " — longe daqui"], 13, Style.TEXT)
		var h := HBoxContainer.new()
		var iid := str(p.iid)
		var pid := str(p.poder)
		var aid := str(p.app.get("id", ""))
		h.add_child(Style.accent_button("Aprovar", func() -> void:
			uw.decide(iid, pid, aid, true)
			_say("Aprovada: a técnica passa a valer.")
			_build(), 28))
		h.add_child(Style.button("Recusar", func() -> void:
			uw.decide(iid, pid, aid, false)
			_say("Recusada.", Style.TEXT_DIM)
			_build(), 28))
		_box.add_child(h)
	ForgeCommon.section(_box, "Fichas que mudaram na biblioteca")
	var outd := s.outdated()
	if outd.is_empty():
		_lbl("Nenhuma.", 12, Style.TEXT_DIM)
	for iid in outd:
		var rec: Dictionary = s.instances()[iid]
		_lbl("%s: a ficha na biblioteca é mais nova que a do universo. Os anos vividos continuam; escolha o que trazer." % rec.get("def", {}).get("nome", "?"), 13, Style.TEXT)
		var h2 := HBoxContainer.new()
		for f in [["poderes", "poderes"], ["corpo", "corpo"], ["propriedades", "propriedades"], ["vida", "objetivos e vida"]]:
			var field: String = f[0]
			var who := str(iid)
			h2.add_child(Style.button("trazer %s" % f[1], func() -> void:
				s.apply_definition(who, [field])
				_say("Feito: vale quando %s aparecer de novo no mundo." % rec.get("def", {}).get("nome", "?"))
				_build(), 26))
		_box.add_child(h2)


# ------------------------------------------------------------------ Crônica

func _chronicle(n: int) -> void:
	var chron: Array = uw.session.state.data.get("cronologia", [])
	if chron.is_empty():
		_lbl("Nada ainda.", 12, Style.TEXT_DIM)
	var last := chron.slice(maxi(0, chron.size() - n))
	last.reverse()                       # mais recente primeiro
	for c in last:
		_lbl("dia %d — %s" % [int(c.get("dia", 0)), c.get("texto", "")], 12, Style.TEXT_DIM)


func _scroll_top() -> void:
	var sc := _box.get_parent() as ScrollContainer
	if sc != null:
		sc.scroll_vertical = 0

