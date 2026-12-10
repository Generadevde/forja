class_name UniversePanel
extends Control
## Painel do universo dentro do mundo (tecla J — Meu Universo): o que era a tela do Universo vivo,
## sem sair do planeta. Passar o tempo, quem está onde, ir até uma região (viajando ou direto,
## como criador), mandar alguém viajar, aprovar técnicas, aplicar fichas que mudaram, a crônica do
## universo e o que aconteceu enquanto o tempo passou. O mundo fica parado enquanto está aberto.
## Tudo passa pelo UniverseWorld / UniverseSession (nada de regra aqui).

signal closed

const ARENA := "res://scenes/arena.tscn"
const MANAGE := "res://scenes/universo.tscn"

var pm: PlanetMode
var uw: UniverseWorld
var _box: VBoxContainer
var _status: Label
var _last: Array = []                 # o que foi para a crônica no último "passar o tempo"
var _tab := "geral"


static func open(parent: Node, p_mode: PlanetMode) -> UniversePanel:
	var p := UniversePanel.new()
	p.pm = p_mode
	p.uw = p_mode.uw
	parent.add_child(p)
	return p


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
	for t in [["geral", "Agora"], ["regioes", "Regiões"], ["gente", "Personagens"], ["drama", "Drama"], ["mao", "Mão invisível"], ["avisos", "Avisos"], ["cronica", "Crônica"]]:
		var tid: String = t[0]
		var b := Style.button(t[1], func() -> void:
			_tab = tid
			_build(), 32)
		top.add_child(b)
	top.add_child(Style.button("Fechar (J / Esc)", close, 32))
	v.add_child(top)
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
	closed.emit()
	queue_free()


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
	return uw.player.position if uw.player != null else Vector3.ZERO


func _build() -> void:
	for c in _box.get_children():
		c.queue_free()
	var s := uw.session
	_lbl("%s — dia %d, %s • você: %s, %s" % [str(s.universe_def().get("nome", s.universe_id)), s.day(), _clock(), uw.player.nome if uw.player != null else "?", _here_text()], 15, Style.TEXT)
	match _tab:
		"geral": _general()
		"regioes": _regions()
		"gente": _people()
		"drama": _drama()
		"mao": _hand()
		"avisos": _notices()
		"cronica": _chronicle_tab()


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
	ForgeCommon.section(_box, "Passar o tempo (todos vivem: treinos, viagens, disputas, descobertas)")
	var h := HBoxContainer.new()
	for t in [["1 hora", 1.0], ["6 horas", 6.0], ["1 dia", 24.0], ["1 semana", 168.0], ["1 mês", 720.0]]:
		var hours: float = t[1]
		h.add_child(Style.button(t[0], func() -> void: _advance(hours), 34))
	_box.add_child(h)
	_lbl("O relógio também corre enquanto você anda (×%d: um dia do universo em %d min de jogo)." % [int(uw.time_scale), int(1440.0 / uw.time_scale)], 12, Style.TEXT_DIM)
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
		_region_row(r)
	ForgeCommon.section(_box, "Últimos acontecimentos")
	_chronicle(8)
	ForgeCommon.section(_box, "Mais")
	_box.add_child(Style.button("Gerenciar o universo (lugares, pôr personagens, estilo, realidades) — salva antes", func() -> void:
		if uw.save_all() == OK:
			Forja.goto(MANAGE, {}), 32))


func _advance(hours: float) -> void:
	var rep := uw.advance_hours(hours)
	_last = rep.get("novos", [])
	_say("Passou %s. Agora é dia %d, %s. %d acontecimento(s) na crônica." % [UniverseSession.duration_text(hours), uw.session.day(), _clock(), _last.size()])
	_build()


# ------------------------------------------------------------------ Regiões

func _regions() -> void:
	ForgeCommon.section(_box, "Regiões do universo (mais perto primeiro)")
	for r in uw.region_rows(_focus()):
		_region_row(r)


func _region_row(r: Dictionary) -> void:
	var rid := str(r.id)
	var km := float(r.km)
	var line := "%s%s — %s%s" % ["● " if bool(r.aqui) else "", r.nome, (r.lugar + ", ") if not str(r.lugar).is_empty() else "", ("%.1f km" % km) if km >= 0.0 else "sem lugar no planeta"]
	_lbl(line, 14, Style.GOLD if bool(r.aqui) else Style.TEXT)
	var who := (r.gente as Array).map(func(g: Dictionary) -> String: return str(g.nome) + ((" (%s)" % g.atividade) if not str(g.atividade).is_empty() else ""))
	_lbl("   " + (", ".join(who) if not who.is_empty() else "ninguém do universo mora aqui agora"), 12, Style.TEXT_DIM)
	var hp := HBoxContainer.new()
	hp.add_child(Style.button("Povoar com gente comum (12)", func() -> void:
		var res := uw.populate(rid, 12)
		_say(("%d pessoas comuns (famílias e vizinhos) passaram a morar em %s — geradas, fora do seu cânone." % [(res.get("instancias", []) as Array).size(), r.nome]) if bool(res.ok) else "Não deu: %s" % str(res.get("erro", "")), Style.GOLD if bool(res.ok) else Style.WARN)
		_build(), 28))
	_box.add_child(hp)
	if km < 0.0 or km < 0.5:
		return
	var h := HBoxContainer.new()
	h.add_child(Style.button("Ir direto (criador)", func() -> void: _go(rid, false), 30))
	h.add_child(Style.button("Viajar até lá (o tempo passa)", func() -> void: _go(rid, true), 30))
	_box.add_child(h)


func _go(rid: String, travel: bool) -> void:
	_say("Planejando…" if travel else "Indo…")
	var r := uw.go_to(rid, _focus(), pm.store, pm.who, travel)
	if not bool(r.get("ok", false)):
		_say("Não deu: %s" % str(r.get("motivo", r.get("erro", "erro ao salvar"))), Style.WARN)
		return
	Forja.goto(ARENA, {"mundo": pm.nav})


# ------------------------------------------------------------------ Personagens

func _people() -> void:
	var s := uw.session
	ForgeCommon.section(_box, "Personagens do universo")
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
		if me or rec.has("viagem") or rids.is_empty():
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
		if bool(rec.get("controlavel", true)):
			h.add_child(Style.button("Controlar", func() -> void:
				var res2 := uw.switch_to(who)
				if not bool(res2.ok):
					_say("Não deu: %s" % str(res2.get("erro", "")), Style.WARN)
					return
				var nv := pm.nav.duplicate(true)
				nv.inst = who
				Forja.goto(ARENA, {"mundo": nv}), 28))
		_box.add_child(h)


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
	var mortes := bool(sw.rule("mortes"))
	h2.add_child(Style.button("Vinganças podem matar: %s" % ("sim" if mortes else "não"), func() -> void:
		sw.set_rule("mortes", not mortes)
		_build(), 30))
	var surge := bool(sw.rule("surgimento"))
	h2.add_child(Style.button("Gente comum pode ganhar poder: %s" % ("sim" if surge else "não (proibido)"), func() -> void:
		sw.set_rule("surgimento", not surge)
		_build(), 30))
	_box.add_child(h2)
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


# ------------------------------------------------------------------ Mão invisível (Parte 3, J)

var _only_hand := false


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
	ForgeCommon.section(_box, "Espalhar um rumor")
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
	h.add_child((Style.button if _only_hand else Style.accent_button).call("Tudo", func() -> void:
		_only_hand = false
		_build(), 28))
	h.add_child((Style.accent_button if _only_hand else Style.button).call("Minhas intervenções", func() -> void:
		_only_hand = true
		_build(), 28))
	_box.add_child(h)
	if not _only_hand:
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
