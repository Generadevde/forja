extends Control
## Universo vivo (cap. 32, partes IV.30–32 e V). O universo principal com as suas regiões e as
## instâncias vivas: quem está onde, fazendo o quê; entrar numa região controlando alguém (ou só
## olhando); pôr personagens e itens no universo; passar o tempo (horas, dias, anos, até o próximo
## acontecimento) com a simulação distante; crônica de cada um; definições que mudaram; realidade
## alternativa. Nada avança sozinho: o tempo só passa quando você manda.

const MENU := "res://scenes/main_menu.tscn"
const SELF := "res://scenes/universo.tscn"
const BIOMAS := [["bosque", "Bosque"], ["cidade", "Cidade"], ["ruinas", "Ruínas"], ["deserto", "Deserto"], ["geleira", "Geleira"], ["vulcanico", "Vulcânico"]]
const ARENA := "res://scenes/arena.tscn"
const ROOT := "user://forja/universos"
const STEPS := [["1 hora", 1.0], ["1 dia", 24.0], ["1 mês", 720.0], ["1 ano", 8760.0], ["10 anos", 87600.0]]

var session: UniverseSession
var universe_id := "base:universo.exemplos"
var _region := ""
var _inst := ""
var _org := ""
var _left: VBoxContainer
var _right: VBoxContainer
var _status: Label
var _report := {}
var _seed := 0


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	universe_id = str(Forja.settings.get("universo_principal", Forja.settings.get("universo_ativo", "base:universo.exemplos")))
	if Forja.registry.get_def(universe_id).is_empty():
		universe_id = "base:universo.exemplos"
	session = UniverseSession.open(Forja.registry, universe_id, ROOT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 48
	bar.add_child(Style.title("  Gerenciar universo —", 18))
	# Qual universo (anexo 04.1): o seu pode começar vazio; o de exemplos é só demonstração.
	var pick := OptionButton.new()
	var uids := []
	for u in Forja.registry.list_by_origin("universo"):
		pick.add_item(Forja.registry.label_with_origin(u))
		uids.append(str(u.id))
		if str(u.id) == universe_id:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void:
		session.save()
		Forja.settings["universo_principal"] = str(uids[i])
		Forja.save_settings()
		Forja.goto(SELF, {}))
	bar.add_child(pick)
	bar.add_child(Style.button("+ Novo universo vazio", func() -> void: _new_universe_dialog(), 34))
	bar.add_child(Style.button("Gerar personagens…", func() -> void:
		session.save()
		Forja.goto("res://scenes/gerador_personagens.tscn", {"universo": universe_id}), 34))
	var pad := Control.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(pad)
	bar.add_child(Style.accent_button("Salvar", func() -> void:
		var err := session.save()
		_say("Universo salvo." if err == OK else "Falha ao salvar: %s" % error_string(err), Style.OK if err == OK else Style.WARN), 34))
	ForgeCommon.back_button(bar)
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "universo_vivo"), 34))
	bar.add_child(Style.button("Voltar", func() -> void: Forja.goto(MENU), 34))
	root.add_child(bar)
	var time := HBoxContainer.new()
	time.add_child(Style.label("  Passar o tempo:", 13, Style.TEXT_DIM))
	for st in STEPS:
		var h: float = st[1]
		time.add_child(Style.button(str(st[0]), func() -> void: _advance(h), 30))
	time.add_child(Style.button("até o próximo acontecimento", func() -> void:
		var d := session.advance_until_event()
		_say("Avançou %d dia(s)." % d, Style.TEXT_DIM)
		_build(), 30))
	root.add_child(time)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var ls := ScrollContainer.new()
	ls.custom_minimum_size.x = 430
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.add_child(_left)
	body.add_child(ls)
	var rs := ScrollContainer.new()
	rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right = VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.add_child(_right)
	body.add_child(rs)
	_status = Style.label("", 13, Style.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	_region = str(session.regions()[0].get("id", ""))
	_say("Dia %d. O universo não avança sozinho enquanto o jogo está fechado: passe o tempo quando quiser." % session.day(), Style.TEXT_DIM)
	_build()


func _say(t: String, c: Color) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", c)


func _advance(hours: float) -> void:
	var t0 := Time.get_ticks_msec()
	_seed += 1
	_report = session.advance(hours, int(session.now()) + _seed * 7919)
	if hours >= 87600.0:
		Forja.tutorial_mark("dez_anos")
	var lines := []
	for a in _report.get("achados", []):
		lines.append("%s encontrou %s" % [a.quem, a.item])
	for d in _report.get("disputas", []):
		lines.append("%s venceu %s pelo %s" % [d.vencedor, d.perdedor, d.item])
	for iid in _report.get("partidas", []):
		lines.append("%s partiu em viagem" % session.instances().get(iid, {}).get("def", {}).get("nome", "?"))
	for iid in _report.get("chegadas", []):
		lines.append("%s chegou a %s" % [session.instances().get(iid, {}).get("def", {}).get("nome", "?"), session.region(str(session.instances().get(iid, {}).get("regiao", ""))).get("nome", "")])
	_say("Dia %d (%d ms). %s" % [session.day(), Time.get_ticks_msec() - t0, "; ".join(lines.slice(0, 6)) if not lines.is_empty() else "Ninguém achou nem disputou nada."], Style.TEXT)
	_build()


func _build() -> void:
	for c in _left.get_children():
		c.queue_free()
	for c in _right.get_children():
		c.queue_free()
	var ind: Dictionary = session.state.data.get("indicadores", {})
	_left.add_child(Style.label("Dia %d%s" % [session.day(), ("  •  %s habitantes, %d personagem(ns), %d viajando, %d região(ões) em crise" % [PlanetSpec._thousands(int(ind.populacao)), int(ind.personagens), int(ind.viajando), int(ind.regioes_em_crise)]) if not ind.is_empty() else ""], 15, Style.TEXT))
	for r in session.regions():
		var rid := str(r.get("id", ""))
		var n_items := 0
		for uid in session.items():
			if str(session.items()[uid].get("regiao", "")) == rid and not session.items()[uid].has("portador_inst"):
				n_items += 1
		var b := Style.button("%s%s — %d personagem(ns), %d item(ns) no chão" % ["● " if rid == _region else "", r.get("nome", rid), session.instances_in(rid).size(), n_items], func() -> void:
			_region = rid
			_inst = ""
			_build(), 34)
		_left.add_child(b)
		if rid != _region:
			continue
		_left.add_child(Style.label("   " + str(r.get("descricao", "")), 12, Style.TEXT_DIM))
		var pop: Dictionary = Multiscale.ensure_population(session).get(rid, {})
		if not pop.is_empty():
			_left.add_child(Style.label("   População: %s habitantes, %s • comida %d%% • segurança %d%% • ânimo %d%%" % [PlanetSpec._thousands(int(pop.populacao)), pop.estado,
				roundi(float(pop.comida) * 100.0), roundi(float(pop.seguranca) * 100.0), roundi(float(pop.humor) * 100.0)], 12, Style.GOLD if str(pop.estado) in ["tranquila", "próspera"] else Style.WARN))
		for iid in session.instances_in(rid):
			var rec: Dictionary = session.instances()[iid]
			var act := str(rec.get("vida", {}).get("atividade", {}).get("tipo", ""))
			var o := session.instance_origin(iid)
			var line := "      %s%s%s  •  força %s%s" % [str(rec.def.get("nome", "?")), "" if o == "autoral" else " · " + DefTypes.origin_label(o), "" if str(rec.get("estado", "ativo")) == "ativo" else " (%s)" % rec.estado,
				PropertySet.fmt(_val(rec, "forca")), (" • " + act.replace("_", " ")) if not act.is_empty() else ""]
			var ib := Style.button(line, func() -> void:
				_inst = iid
				_build(), 30)
			ib.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_left.add_child(ib)
	var tv := session.travelers()
	if not tv.is_empty():
		ForgeCommon.section(_left, "Em viagem")
		for iid in tv:
			var rec: Dictionary = session.instances()[iid]
			var v: Dictionary = rec.viagem
			var pct := 100.0 * float(v.progresso) / maxf(float(v.comprimento), 1.0)
			var left_h := (float(v.comprimento) - float(v.progresso)) / maxf(float(v.velocidade), 0.1) / 3600.0
			var l := Style.label("   %s: %s → %s%s  •  %.0f%%, faltam ~%s%s" % [rec.def.get("nome", "?"), session.region(str(v.de)).get("nome", "estrada") if not str(v.de).is_empty() else "estrada", session.region(str(v.para)).get("nome", v.para),
				(" (%s)" % v.meio_nome) if v.has("meio_nome") else "", pct, UniverseSession.duration_text(left_h),
				("  (%s)" % v.motivo) if not str(v.get("motivo", "")).is_empty() else ""], 12, Style.GOLD)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_left.add_child(l)
	var stuck := session.instances().keys().filter(func(i: String) -> bool: return session.instances()[i].has("parado"))
	if not stuck.is_empty():
		ForgeCommon.section(_left, "Parados no caminho")
		for iid in stuck:
			var pr: Dictionary = session.instances()[iid].parado
			var ls := Style.label("   %s: queria ir a %s — %s (tenta de novo quando o tempo passa)" % [session.instances()[iid].def.get("nome", "?"), session.region(str(pr.get("queria_ir", ""))).get("nome", "?"), pr.get("motivo", "")], 12, Style.WARN)
			ls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_left.add_child(ls)
	_orgs_box()
	if session.instances().is_empty():
		var empty := Style.label("Ninguém vive aqui ainda. Ponha um personagem seu (painel à direita) — nenhum herói de exemplo entra sozinho.", 12, Style.TEXT_DIM)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(empty)
	_regions_box()
	_style_box()
	_demo_box()
	_right_panel()


## Organizações (anexo III §69–72): as que têm personagens do universo primeiro, depois as de
## maior prestígio nos territórios das regiões. Clicar mostra fundadores, cargos, código, missões.
func _orgs_box() -> void:
	var data := session.state.data
	var terr := {}
	for r in session.regions():
		var pl := session.region_planet(str(r.id))
		terr[session.civs.id_at(PlanetMath.of(pl.dir)) if session.civs != null and pl.has("dir") else "reg:" + str(r.id)] = true
	var list := []
	for oid in Organizations.all(data):
		var o: Dictionary = Organizations.all(data)[oid]
		if Organizations.active(o) and (Organizations.member_count(o) > 0 or terr.has(str(o.territorio))):
			list.append(o)
	if list.is_empty():
		return
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := Organizations.member_count(a)
		var mb := Organizations.member_count(b)
		return ma > mb if ma != mb else float(a.prestigio) > float(b.prestigio))
	ForgeCommon.section(_left, "Organizações (%d)" % list.size())
	for o in list.slice(0, 10):
		var oid := str(o.id)
		var lid := str(o.lider)
		var lname := str(session.instances().get(lid, {}).get("def", {}).get("nome", "")) if (o.membros as Dictionary).has(lid) else ""
		var line := "   %s — %s%s%s • prestígio %d%%" % [o.nome, o.rotulo, (" • " + Organizations.rank_name(o, 0) + " " + lname) if not lname.is_empty() else "",
			(" • %d membro(s)" % Organizations.member_count(o)) if Organizations.member_count(o) > 0 else (" • efetivo %s" % PlanetSpec._thousands(int(o.efetivo)) if int(o.efetivo) > 0 else ""),
			int(float(o.prestigio) * 100)]
		var ob := Style.button(line, func() -> void:
			_org = oid
			_inst = ""
			_build(), 28)
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_left.add_child(ob)


func _org_panel(oid: String) -> void:
	var o: Dictionary = Organizations.all(session.state.data)[oid]
	ForgeCommon.section(_right, str(o.nome))
	var names := {}
	for iid in o.membros:
		names[iid] = str(session.instances().get(iid, {}).get("def", {}).get("nome", iid))
	var d := Style.label(session.organizations().describe(o, names), 13, Style.TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(d)
	_right.add_child(Style.label("Símbolo: %s (%s sobre %s) • sede: %s" % [o.simbolo.forma, o.simbolo.cor, o.simbolo.fundo, str(o.sede.get("nome", o.sede.get("regiao", "—")))], 12, Style.TEXT_DIM))
	if not (o.codigo as Array).is_empty():
		_right.add_child(Style.label("Código: " + "; ".join(o.codigo), 12, Style.TEXT_DIM))
	for h in (o.historico as Array).slice(maxi(0, (o.historico as Array).size() - 6)):
		_right.add_child(Style.label("  dia %d — %s" % [int(float(h.t) / 86400.0), h.texto], 12, Style.TEXT_DIM))


## Estilo visual do universo (céu, luz, névoa, cores): vale nas regiões e no Mundo Principal.
func _style_box() -> void:
	if Forja.registry.is_base(universe_id):
		return
	ForgeCommon.section(_left, "Estilo visual")
	var ob := OptionButton.new()
	var ids := [""]
	ob.add_item("padrão")
	var cur := str(session.universe_def().get("estilo_visual", ""))
	for d in Forja.registry.list_by_origin("estilo_visual"):
		ob.add_item(str(d.nome))
		ids.append(str(d.id))
		if str(d.id) == cur:
			ob.select(ob.item_count - 1)
	ob.item_selected.connect(func(i: int) -> void:
		var d := Forja.registry.get_raw(universe_id).duplicate(true)
		d.estilo_visual = str(ids[i])
		var r := Forja.registry.save_def(d)
		_say("Estilo visual: %s (vale ao entrar numa região ou no Mundo Principal)." % ob.get_item_text(i) if r.ok else "Não salvou: %s" % r.erro, Style.OK if r.ok else Style.WARN))
	_left.add_child(ob)


## Lugares novos no universo (só nos seus; o de exemplos é somente leitura).
func _regions_box() -> void:
	ForgeCommon.section(_left, "Novo lugar")
	if Forja.registry.is_base(universe_id):
		var l := Style.label("Este universo vem com a FORJA (somente leitura). Para ter lugares seus, crie um universo: \"+ Novo universo vazio\".", 12, Style.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(l)
		return
	var h := HBoxContainer.new()
	var nm := LineEdit.new()
	nm.placeholder_text = "nome do lugar"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	var bio := OptionButton.new()
	for b in BIOMAS:
		bio.add_item(str(b[1]))
	h.add_child(bio)
	h.add_child(Style.button("+ lugar", func() -> void:
		var r := session.add_region(nm.text, str(BIOMAS[bio.selected][0]))
		if r.ok:
			_region = str(r.id)
			session.save()
			_say("Lugar criado: %s." % nm.text.strip_edges(), Style.OK)
		else:
			_say(str(r.erro), Style.WARN)
		_build(), 30))
	_left.add_child(h)


## Exemplos e testes que estão neste universo: tirar sem tocar no que é seu (com confirmação).
func _demo_box() -> void:
	var c := session.demo_count()
	if int(c.personagens) + int(c.itens) == 0:
		return
	ForgeCommon.section(_left, "Exemplos neste universo")
	_left.add_child(Style.label("%d personagem(ns) e %d item(ns) de exemplo/teste." % [c.personagens, c.itens], 12, Style.TEXT_DIM))
	_left.add_child(Style.button("Tirar exemplos deste universo", func() -> void:
		Style.confirm(self, "Tirar deste universo %d personagem(ns) e %d item(ns) de exemplo/teste?\nO que é seu fica. Item seu que um exemplo carregava cai no chão onde ele estava. A biblioteca não muda." % [c.personagens, c.itens], "Tirar exemplos", func() -> void:
			var r := session.remove_demo()
			session.save()
			_inst = ""
			_say("Saíram: %s.%s" % [", ".join(r.personagens) if not (r.personagens as PackedStringArray).is_empty() else "só itens",
				(" Caíram no chão: %s." % ", ".join(r.itens_soltos)) if not (r.itens_soltos as PackedStringArray).is_empty() else ""], Style.OK)
			_build()), 30))


func _new_universe_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Novo universo vazio"
	dlg.ok_button_text = "Criar"
	dlg.cancel_button_text = "Cancelar"
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(460, 0)
	var info := Style.label("Começa sem ninguém: nenhum herói de exemplo, nenhum item. As regras (propriedades, estados, treino) vêm do universo atual para a simulação funcionar igual — edite depois no Editor de Universo.", 12, Style.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(440, 64)
	v.add_child(info)
	var nm := LineEdit.new()
	nm.placeholder_text = "nome do universo"
	v.add_child(nm)
	var rg := LineEdit.new()
	rg.placeholder_text = "primeiro lugar (ex.: Vila de Arn)"
	v.add_child(rg)
	var bio := OptionButton.new()
	for b in BIOMAS:
		bio.add_item(str(b[1]))
	v.add_child(bio)
	dlg.add_child(v)
	dlg.confirmed.connect(func() -> void:
		var r := UniverseSession.create_empty(Forja.registry, nm.text, universe_id, rg.text if not rg.text.strip_edges().is_empty() else "Região inicial", str(BIOMAS[bio.selected][0]), {"ninhos": "normal"})
		if not r.ok:
			_say("Não criou: %s" % r.erro, Style.WARN)
			dlg.queue_free()
			return
		session.save()
		Forja.settings["universo_principal"] = str(r.id)
		Forja.save_settings()
		Forja.tutorial_mark("universo_vazio")
		dlg.queue_free()
		Forja.goto(SELF, {}))
	dlg.canceled.connect(func() -> void: dlg.queue_free())
	add_child(dlg)
	dlg.popup_centered(Vector2i(500, 300))


func _val(rec: Dictionary, key: String) -> float:
	var ps := PropertySet.new()
	ps.from_dict(rec.get("props", {}))
	return ps.num(key) if ps.has(key) else 0.0


func _right_panel() -> void:
	var r := session.region(_region)
	_right.add_child(Style.title(str(r.get("nome", _region)), 20))
	var enter := HBoxContainer.new()
	var who := OptionButton.new()
	# Só quem foi marcado como controlável (fichas aprovadas podem entrar só para viver sozinhas).
	var ids := session.instances_in(_region).filter(func(x: String) -> bool: return bool(session.instances()[x].get("controlavel", true)))
	for iid in ids:
		who.add_item(str(session.instances()[iid].def.get("nome", "?")))
		if iid == _inst:
			who.select(who.item_count - 1)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not ids.is_empty():
		enter.add_child(who)
		# Meu Universo: entrar é sempre no planeta, como a instância (a arena da região ficou para o Laboratório).
		enter.add_child(Style.accent_button("▶ Entrar no planeta controlando", func() -> void:
			var iid: String = ids[who.selected]
			session.set_player(iid)
			session.save()
			var ok_p := UniverseWorld.ensure_planet(universe_id, ROOT)
			if not bool(ok_p.ok):
				_say("Não deu para abrir o planeta: %s" % str(ok_p.get("erro", "")), Style.WARN)
				return
			Forja.goto(ARENA, {"mundo": {"universo": universe_id, "inst": iid}}), 34))
		enter.add_child(Style.button("Arena da região (laboratório)", func() -> void:
			session.save()
			Forja.goto(ARENA, {"universo": {"id": universe_id, "regiao": _region, "controlar": ids[who.selected]}}), 34))
		_right.add_child(enter)
	ForgeCommon.section(_right, "Pôr no universo, aqui")
	var add := HBoxContainer.new()
	var ents := OptionButton.new()
	var ent_ids := []
	for d in Forja.listed("entidade"):
		if "objeto" in d.get("tags", []) or "alvo" in d.get("tags", []):
			continue
		ents.add_item(Forja.registry.label_with_origin(d))
		ent_ids.append(str(d.id))
	ents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(ents)
	var team := SpinBox.new()
	team.min_value = 0
	team.max_value = 9
	team.prefix = "equipe"
	team.custom_minimum_size.x = 110
	add.add_child(team)
	add.add_child(Style.button("+ personagem", func() -> void:
		if ent_ids.is_empty():
			return
		var a := randf() * TAU
		var iid := session.add_instance(str(ent_ids[ents.selected]), _region, Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 12.0), int(team.value))
		_inst = iid
		if not Forja.registry.is_demo(str(ent_ids[ents.selected])):
			Forja.tutorial_mark("seu_no_universo")
		_say("Personagem posto no universo (cópia própria da definição). Salve para guardar.", Style.TEXT_DIM)
		_build(), 30))
	_right.add_child(add)
	if ent_ids.is_empty():
		_right.add_child(Style.label("Você ainda não tem personagens seus. Crie na Forja de Personagem (Criar), ou ligue \"Mostrar exemplos\" na Biblioteca.", 12, Style.WARN))
	elif not Forja.show_examples():
		_right.add_child(Style.label("Exemplos da FORJA escondidos (Biblioteca → Mostrar exemplos).", 11, Style.TEXT_DIM))
	var addi := HBoxContainer.new()
	var its := OptionButton.new()
	var it_ids := []
	for d in Forja.listed("item"):
		its.add_item(Forja.registry.label_with_origin(d))
		it_ids.append(str(d.id))
	its.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addi.add_child(its)
	addi.add_child(Style.button("+ item no chão", func() -> void:
		if it_ids.is_empty():
			return
		var a := randf() * TAU
		session.place_item(str(it_ids[its.selected]), _region, Vector3(cos(a), 0, sin(a)) * randf_range(4.0, 18.0))
		_say("Item posto na região.", Style.TEXT_DIM)
		_build(), 30))
	_right.add_child(addi)
	var outdated := session.outdated()
	if not outdated.is_empty():
		ForgeCommon.section(_right, "Definições que mudaram na biblioteca")
		for iid in outdated:
			var h := HBoxContainer.new()
			h.add_child(Style.label(str(session.instances()[iid].def.get("nome", "?")), 13, Style.WARN))
			for f in [["corpo", "aparência"], ["poderes", "poderes"], ["evolucao", "evolução"], ["vida", "objetivos"]]:
				var ff: Array = f
				h.add_child(Style.button("aplicar %s" % ff[1], func() -> void:
					session.apply_definition(iid, [str(ff[0])])
					_build(), 26))
			_right.add_child(h)
		_right.add_child(Style.label("Aplicar só o que escolher: anos de evolução da instância continuam.", 12, Style.TEXT_DIM))
	if not _inst.is_empty() and session.instances().has(_inst):
		_instance_panel(_inst)
	if not _org.is_empty() and Organizations.all(session.state.data).has(_org):
		_org_panel(_org)
	ForgeCommon.section(_right, "Cronologia do universo")
	var chron: Array = session.state.data.get("cronologia", [])
	for c in chron.slice(maxi(0, chron.size() - 12)):
		_right.add_child(Style.label("dia %d — %s" % [int(c.get("dia", 0)), c.get("texto", "")], 12, Style.TEXT_DIM))
	ForgeCommon.section(_right, "Realidade alternativa")
	var fork := HBoxContainer.new()
	var name_le := LineEdit.new()
	name_le.placeholder_text = "nome da nova realidade"
	name_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fork.add_child(name_le)
	fork.add_child(Style.button("Criar cópia", func() -> void:
		var nm := name_le.text.strip_edges()
		if nm.is_empty():
			return
		var alt := session.fork(universe_id + "_" + nm.to_lower().replace(" ", "_"), ROOT)
		var err := alt.save()
		_say("Realidade \"%s\" criada a partir do dia %d (o original não muda)." % [nm, session.day()] if err == OK else "Falha: %s" % error_string(err), Style.OK if err == OK else Style.WARN), 30))
	_right.add_child(fork)


func _instance_panel(iid: String) -> void:
	var rec: Dictionary = session.instances()[iid]
	ForgeCommon.section(_right, str(rec.def.get("nome", "?")))
	var vida: Dictionary = rec.get("vida", {})
	var goals := []
	for g in rec.def.get("vida", {}).get("objetivos", []):
		goals.append(str(g.get("tipo", "")).replace("_", " "))
	if not goals.is_empty():
		_right.add_child(Style.label("Objetivos: " + ", ".join(goals), 13, Style.TEXT_DIM))
	var props := []
	for k in NpcLife.VERSION_KEYS:
		props.append("%s %s" % [k, PropertySet.fmt(_val(rec, k))])
	_right.add_child(Style.label("  ".join(props), 13, Style.TEXT))
	for pid in rec.get("evolucao", {}).get("maestria", {}):
		_right.add_child(Style.label("maestria de %s: %.1f" % [str(Forja.registry.get_def(str(pid)).get("nome", pid)), float(rec.evolucao.maestria[pid])], 13, Style.TEXT))
	var carried := []
	for uid in session.items():
		if str(session.items()[uid].get("portador_inst", "")) == iid:
			carried.append(str(session.items()[uid].get("def", {}).get("nome", uid)))
	if not carried.is_empty():
		_right.add_child(Style.label("Leva: " + ", ".join(carried), 13, Style.TEXT))
	var mine := Organizations.of_person(session.state.data, iid)
	if not mine.is_empty():
		_right.add_child(Style.label("Organizações: " + ", ".join(mine.map(func(o: Dictionary) -> String: return "%s (%s)" % [o.nome, Organizations.rank_name(o, int(o.membros[iid].cargo))])), 13, Style.GOLD))
	var move := HBoxContainer.new()
	var dest := OptionButton.new()
	var rids := []
	for r in session.regions():
		rids.append(str(r.id))
		dest.add_item(str(r.get("nome", r.id)))
	dest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	move.add_child(dest)
	move.add_child(Style.button("Viajar para lá", func() -> void:
		# Viagem de verdade: pela rota do Mundo Principal (ou distância estimada), leva tempo.
		var to := str(rids[dest.selected])
		var r := session.start_travel(iid, to, "decisão do criador")
		if r.ok:
			var how := "a pé"
			for m in r.get("avaliados", []):
				if str(m.get("meio", "")) == str(r.get("meio", "")):
					how = str(m.get("nome", how))
			_say("%s partiu: %.1f km, cerca de %s %s. Passe o tempo para chegar (sem atalho: a viagem anda no relógio do universo)." % [rec.def.get("nome", "?"), float(r.km), UniverseSession.duration_text(float(r.horas)), how], Style.OK)
		else:
			_say("Não partiu: %s" % r.erro, Style.WARN)
		_inst = ""
		_build(), 28))
	move.add_child(Style.button("Variante na biblioteca", func() -> void:
		var v := session.make_variant(iid, "%s (variante dia %d)" % [rec.def.get("nome", "?"), session.day()])
		_say("Variante criada: %s" % v.get("nome", "?") if not v.is_empty() else "Não foi possível criar a variante.", Style.TEXT_DIM), 28))
	_right.add_child(move)
	var pend := session.pending_techniques(iid)
	if not pend.is_empty():
		_right.add_child(Style.label("Técnicas descobertas esperando você:", 13, Style.WARN))
		for pt in pend:
			var ptd: Dictionary = pt
			var h := HBoxContainer.new()
			var steps := []
			for st in ptd.app.get("passos", []):
				steps.append(str(st.get("verbo", "")) + ("(%s)" % st.params.forma if st.get("params", {}).has("forma") else ""))
			var l := Style.label("%s: %s" % [ptd.app.get("nome", ""), " → ".join(steps)], 12, Style.TEXT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.add_child(l)
			h.add_child(Style.button("Aprovar", func() -> void:
				session.decide_technique(iid, str(ptd.poder), str(ptd.app.id), true)
				_build(), 26))
			h.add_child(Style.button("Recusar", func() -> void:
				session.decide_technique(iid, str(ptd.poder), str(ptd.app.id), false)
				_build(), 26))
			_right.add_child(h)
	var events: Array = []
	for c in vida.get("cronica", []):
		events.append([float(c.get("t", 0.0)), str(c.get("texto", ""))])
	for h in rec.get("evolucao", {}).get("hist", []):
		if str(h.get("tipo", "")) in ["aplicacao", "poder", "regra"]:
			events.append([float(h.get("t", 0.0)), "%s: %s" % [h.tipo, h.get("nome", h.get("para", h.get("chave", "")))]])
	if not events.is_empty():
		_right.add_child(Style.label("Crônica:", 13, Style.TEXT_DIM))
		for ev in events.slice(maxi(0, events.size() - 10)):
			_right.add_child(Style.label("   " + str(ev[1]), 12, Style.TEXT_DIM))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ajuda"):
		HelpCenter.open(self, "universo_vivo")
