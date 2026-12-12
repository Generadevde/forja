extends Node3D
## Forja de Materiais (Etapa 8, MT-08): cria materiais para o seu universo sem mexer em arquivo.
## À esquerda, o material (modo simples: parte de um que já existe e ajusta propriedades, peso, cor;
## modo avançado: também as regras de reação; modo especialista: o JSON). No centro, uma peça de
## amostra feita dele. À direita, a bancada: bater, cortar, queimar, congelar, vibrar e consertar a
## amostra, vendo na hora o estado que fica e o que ele custa. "Testar ▶" leva uma espada, um escudo
## e uma armadura do material para o Laboratório.
## Tudo o que se mexe aqui altera a definição "material" de verdade; o que vem com a FORJA é só
## leitura e vira cópia sua ao salvar.

const MENU := "res://scenes/main_menu.tscn"
const ARENA := "res://scenes/arena.tscn"
const SELF_SCENE := "res://scenes/forja_materiais.tscn"
const SAMPLES := [["armadura", "Armadura"], ["arma", "Espada"], ["escudo", "Escudo"]]

var cur: Dictionary = {}
var _orig_id := ""
var _dirty := false
var _t := 0.0
var actor: ActorVisual
var ui: Control
var left: VBoxContainer
var right: VBoxContainer
var _status: Label
var _dirty_label: Label
var _pick: OptionButton
var _pick_ids: Array = []
var _stage: Dictionary
var sample := "armadura"
var bench_props := {"defs": {}, "base": {}}      # o estado da amostra na bancada
var bench_force := 300.0
var bench_log: Array = []


func _ready() -> void:
	_stage = ForgeCommon.stage(self, Color("#c0c8d8"))
	actor = ActorVisual.new()
	actor.bake_body = false
	add_child(actor)
	actor.position = Vector3(0, 0.31, 0)
	ui = ForgeCommon.ui_root(self)
	_build_top()
	left = ForgeCommon.side_panel(ui, true, 410)
	right = ForgeCommon.side_panel(ui, false, 360)
	var start := str(Forja.nav.get("material", Forja.session.get("ultimo_material", "")))
	if start.is_empty() or not Forja.registry.has(start):
		start = "base:material.aco"
	load_material(start)
	if Forja.nav.has("novo"):
		new_from_current()


func advanced() -> bool:
	return HelpIndex.mode() != "simples"


# ------------------------------------------------------------------ dados

func load_material(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:material.aco")
	cur = d.duplicate(true)
	_orig_id = str(cur.get("id", ""))
	_ensure()
	_dirty = false
	reset_bench()
	_refresh()


## Material novo a partir do que está aberto (o pedido: "parto de um material que já existe").
func new_from_current() -> void:
	var base := cur.duplicate(true)
	cur = Materials.blank("Novo material", base)
	cur.descricao = "Feito a partir de %s." % Materials.nome(base).to_lower()
	_orig_id = ""
	_ensure()
	_dirty = true
	reset_bench()
	_refresh()


func _ensure() -> void:
	if typeof(cur.get("propriedades")) != TYPE_DICTIONARY:
		cur.propriedades = {}
	for k in Materials.rules().get("propriedades", {}):
		if not cur.propriedades.has(k):
			cur.propriedades[k] = 50.0
	if typeof(cur.get("aparencia")) != TYPE_DICTIONARY:
		cur.aparencia = {}
	if not cur.aparencia.has("cor"):
		cur.aparencia.cor = "#b8c0cc"
	if not cur.has("densidade"):
		cur.densidade = 1.0
	if not Materials.families().has(str(cur.get("familia", ""))):
		cur.familia = "metal"


func _change(redraw: bool = false) -> void:
	_dirty = true
	_update_status()
	_draw_sample()
	if redraw:
		_refresh.call_deferred()
	else:
		_fill_bench.call_deferred()


func save() -> bool:
	var reg := Forja.registry
	var d := cur.duplicate(true)
	var note := ""
	if str(d.get("nome", "")).strip_edges().is_empty():
		_say("Dê um nome ao material.", true)
		return false
	if reg.is_base(str(d.get("id", ""))):
		d.id = ForjaUUID.v4()
		d.copiado_de = _orig_id
		d.revision = 1
		d.nome = "%s (meu)" % str(d.nome)
		d.tags = (d.get("tags", []) as Array).filter(func(t): return t != "exemplo")
		d.origem = "autoral"
		note = "O que vem com a FORJA é só leitura: salvei como cópia sua. "
	var errs := DefTypes.validate(d)
	if not errs.is_empty():
		_say("Corrija antes de salvar: %s" % errs[0], true)
		return false
	var r := reg.save_def(d)
	if not bool(r.ok):
		_say("Não deu para salvar: %s" % str(r.get("erro", "")), true)
		return false
	cur = (r.def as Dictionary).duplicate(true)
	_orig_id = str(cur.id)
	_dirty = false
	Forja.session["ultimo_material"] = _orig_id
	Forja.save_session(Forja.session)
	_say(note + "Material salvo: já aparece na Oficina de Objetos.")
	_refresh()
	return true


func _delete() -> void:
	var reg := Forja.registry
	if reg.is_base(_orig_id) or _orig_id.is_empty():
		_say("O que vem com a FORJA não pode ser apagado.", true)
		return
	Style.confirm(ui, "Apagar o material “%s”? Itens feitos dele continuam existindo, mas deixam de reagir até você escolher outro material." % str(cur.nome), "Apagar", func() -> void:
		var r := reg.delete_def(_orig_id)
		if not bool(r.ok):
			_say("Não deu para apagar: %s" % str(r.get("erro", "")), true)
			return
		load_material("base:material.aco"))


func _say(text: String, warn: bool = false) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", Style.WARN if warn else Style.TEXT_DIM)


func _update_status() -> void:
	if _dirty_label != null:
		_dirty_label.text = "● não salvo" if _dirty else ""


# ------------------------------------------------------------------ bancada (MT-08: testar antes de usar)

func reset_bench() -> void:
	bench_props = {"defs": {}, "base": {}}
	bench_log = []


## Aplica uma ação da bancada (bater, cortar, queimar, congelar, vibrar) na amostra. Devolve as mudanças.
func bench(acao: String) -> Array:
	var r := Materials.bench(Forja.registry, cur, acao, sample, bench_force, bench_props)
	var ch: Array = r.mudancas
	var label := str({"bater": "Pancada", "cortar": "Corte", "queimar": "Fogo", "congelar": "Frio", "vibrar": "Vibração"}.get(acao, acao))
	if ch.is_empty():
		bench_log.append("%s de %d: nada acontece." % [label, int(bench_force)])
	for c in ch:
		var st: Dictionary = Materials.states().get(str(c.estado), {})
		bench_log.append("%s de %d: %s %d%%%s" % [label, int(bench_force), str(st.get("rotulo", c.estado)), int(round(float(c.depois) * 100.0)), " — QUEBROU" if bool(c.quebrou) else ""])
	while bench_log.size() > 8:
		bench_log.pop_front()
	_draw_sample()
	_fill_bench()
	return ch


func bench_repair() -> void:
	Materials.repair(bench_props)
	bench_log.append("Consertada: volta ao normal.")
	_draw_sample()
	_fill_bench()


func bench_broken() -> bool:
	for e in Materials.state_of(bench_props):
		if float(bench_props.base.get(Materials.PREFIX + str(e), 0.0)) >= float(Materials.states().get(e, {}).get("quebra_em", 99.0)):
			return true
	return false


# ------------------------------------------------------------------ interface

func _build_top() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#2a3040"), 1, 0, 0))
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
	lv.add_child(Style.label("FORJA DE MATERIAIS", 12, Style.TEXT_DIM))
	h.add_child(lv)
	var sp := Control.new()
	sp.custom_minimum_size.x = 12
	h.add_child(sp)
	_pick = OptionButton.new()
	_pick.custom_minimum_size.x = 230
	_pick.tooltip_text = "Os materiais da biblioteca: os seus e os que vêm com a FORJA."
	_pick.item_selected.connect(func(i: int) -> void: load_material(str(_pick_ids[i])))
	h.add_child(_pick)
	h.add_child(Style.button("+ Novo a partir deste", new_from_current, 40))
	h.add_child(ForgeCommon.mode_selector(func() -> void: _refresh()))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	_dirty_label = Style.label("", 13, Style.WARN)
	h.add_child(_dirty_label)
	h.add_child(Style.accent_button("Testar ▶", _test, 40))
	h.add_child(Style.button("Salvar", save, 40))
	h.add_child(Style.button("Apagar", _delete, 40))
	h.add_child(Style.button("?", func() -> void: HelpCenter.open(self, "forja_materiais"), 40))
	ForgeCommon.back_button(h, func() -> Dictionary: return {"material_criado": _orig_id} if Forja.registry.has(_orig_id) else {})
	h.add_child(Style.button("✕", func(): Forja.goto(MENU), 40))


func _fill_pick() -> void:
	_pick.clear()
	_pick_ids = []
	for d in Forja.registry.list_by_origin("material"):
		_pick.add_item("%s — %s" % [Forja.registry.label_with_origin(d), str(Materials.families().get(Materials.family(d), {}).get("rotulo", ""))])
		_pick_ids.append(str(d.id))
		if str(d.id) == _orig_id:
			_pick.select(_pick.item_count - 1)
	if _orig_id.is_empty() or not _orig_id in _pick_ids:
		_pick.add_item("%s (novo, ainda não salvo)" % str(cur.get("nome", "?")))
		_pick_ids.append("")
		_pick.select(_pick.item_count - 1)


func _note(v: VBoxContainer, text: String, color: Color = Style.TEXT_DIM) -> void:
	var l := Style.label(text, 12, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 300
	v.add_child(l)


func _option(items: Array, selected: String, cb: Callable) -> OptionButton:
	var ob := OptionButton.new()
	for i in items.size():
		ob.add_item(str(items[i][1]))
		if str(items[i][0]) == selected:
			ob.select(i)
	ob.item_selected.connect(func(i: int) -> void: cb.call(str(items[i][0])))
	return ob


func _refresh() -> void:
	_fill_pick()
	_update_status()
	for c in left.get_children():
		c.queue_free()
	var R := Materials.rules()
	if HelpIndex.mode() == "especialista":
		_fill_json()
	else:
		_fill_left(R)
	_draw_sample()
	_fill_bench()


func _fill_left(R: Dictionary) -> void:
	ForgeCommon.section(left, "O material")
	if Forja.registry.is_base(_orig_id):
		_note(left, "Este vem com a FORJA: ao salvar vira uma cópia sua. Para criar outro, use “+ Novo a partir deste”.")
	var nm := LineEdit.new()
	nm.text = str(cur.get("nome", ""))
	nm.text_changed.connect(func(t: String) -> void:
		cur.nome = t
		_change())
	ForgeCommon.row(left, "Nome", nm, 130)
	var ds := LineEdit.new()
	ds.text = str(cur.get("descricao", ""))
	ds.placeholder_text = "ex.: o metal dos falsos deuses"
	ds.text_changed.connect(func(t: String) -> void:
		cur.descricao = t
		_dirty = true
		_update_status())
	ForgeCommon.row(left, "Descrição", ds, 130)
	var fams := []
	for k in R.get("familias", {}):
		fams.append([k, str(R.familias[k].get("rotulo", k))])
	ForgeCommon.row(left, "Reage como", _option(fams, Materials.family(cur), func(k: String) -> void:
		cur.familia = k
		cur.erase("reacoes")              # trocar de família volta às reações dela
		_change(true)), 130)
	_note(left, "A família decide o jeito de reagir: metal entorta e amassa, madeira racha e queima, pedra trinca, vidro estilhaça, pano rasga, gelo derrete.")
	ForgeCommon.section(left, "Propriedades (0 a 100)")
	for k in R.get("propriedades", {}):
		var key: String = k
		var spec: Dictionary = R.propriedades[k]
		var sl := ForgeCommon.slider(0.0, 100.0, 1.0, Materials.prop(cur, key), func(x: float) -> void:
			cur.propriedades[key] = x
			_change())
		sl.tooltip_text = str(spec.get("ajuda", ""))
		ForgeCommon.row(left, str(spec.get("rotulo", key)), sl, 170).tooltip_text = str(spec.get("ajuda", ""))
	var dn: Dictionary = R.get("densidade", {})
	ForgeCommon.row(left, str(dn.get("rotulo", "Peso por volume")) + " (kg/l)", ForgeCommon.slider(float(dn.get("min", 0.05)), float(dn.get("max", 25.0)), 0.05, float(cur.get("densidade", 1.0)), func(x: float) -> void:
		cur.densidade = x
		_change()), 170)
	ForgeCommon.section(left, "Aparência e som")
	ForgeCommon.row(left, "Cor", ForgeCommon.color_button(Color.html(str(cur.aparencia.get("cor", "#b8c0cc"))), func(c: Color) -> void:
		cur.aparencia.cor = "#" + c.to_html(false)
		_change()), 130)
	var fam_ap: Dictionary = Materials.families().get(Materials.family(cur), {}).get("aparencia", {})
	ForgeCommon.row(left, "Brilho de metal", ForgeCommon.slider(0.0, 1.0, 0.05, float(cur.aparencia.get("metal", fam_ap.get("metal", 0.0))), func(x: float) -> void:
		cur.aparencia.metal = x
		_change()), 130)
	ForgeCommon.row(left, "Aspereza", ForgeCommon.slider(0.0, 1.0, 0.05, float(cur.aparencia.get("rugosidade", fam_ap.get("rugosidade", 0.8))), func(x: float) -> void:
		cur.aparencia.rugosidade = x
		_change()), 130)
	var sons := []
	for k2 in SoundProfiles.MATERIAL:
		if str(k2) != "conserto":
			var lbl := str(SoundProfiles.ROTULO.get(str(SoundProfiles.MATERIAL[k2].natureza), k2))
			sons.append([k2, lbl.left(1).to_upper() + lbl.substr(1)])
	ForgeCommon.row(left, "Som ao ceder", _option(sons, str(cur.get("som", Materials.family(cur) if Materials.family(cur) != "tecido" else "tecido")), func(k3: String) -> void:
		cur.som = k3
		_dirty = true
		_update_status()), 130)
	if not advanced():
		_note(left, "Modo avançado mostra as regras de reação (o que acontece, a partir de que força, com que rapidez) e a ferrugem. Modo especialista mostra o JSON.")
		return
	ForgeCommon.section(left, "Regras de reação")
	var own := cur.get("reacoes", null) is Array
	_note(left, "Cada linha: quando ISTO passa DESTE ponto, o item fica ASSIM. “A partir de” e “Completa com” valem para uma propriedade média (50); a dureza, a resistência ao calor etc. deste material multiplicam os dois." if own else "Usando as reações da família. Mexa em qualquer linha para este material ter as suas.")
	var list: Array = Materials.reactions(cur)
	var trigs := []
	for g in R.get("gatilhos", {}):
		trigs.append([g, str(R.gatilhos[g].get("rotulo", g))])
	var sts := []
	for e in R.get("estados", {}):
		sts.append([e, str(R.estados[e].get("rotulo", e))])
	for i in list.size():
		var idx := i
		var r: Dictionary = list[i]
		var hb := HBoxContainer.new()
		hb.add_child(_option(trigs, str(r.get("gatilho", "impacto")), func(k4: String) -> void:
			_own_reactions()[idx].gatilho = k4
			_change(true)))
		hb.add_child(Style.label("→", 13, Style.TEXT_DIM))
		hb.add_child(_option(sts, str(r.get("estado", "amassado")), func(k5: String) -> void:
			_own_reactions()[idx].estado = k5
			_change(true)))
		hb.add_child(Style.button("✕", func() -> void:
			_own_reactions().remove_at(idx)
			_change(true), 26))
		left.add_child(hb)
		var hb2 := HBoxContainer.new()
		hb2.add_child(Style.label("   a partir de", 12, Style.TEXT_DIM))
		hb2.add_child(_spin(float(r.get("limiar", 0.0)), 0.0, 100000.0, 5.0, func(x: float) -> void:
			_own_reactions()[idx].limiar = x
			_change()))
		hb2.add_child(Style.label("completa com +", 12, Style.TEXT_DIM))
		hb2.add_child(_spin(float(r.get("escala", 100.0)), 1.0, 100000.0, 10.0, func(x: float) -> void:
			_own_reactions()[idx].escala = x
			_change()))
		left.add_child(hb2)
		if r.has("categorias"):
			_note(left, "      só em: " + ", ".join(PackedStringArray(r.categorias)))
	var hb3 := HBoxContainer.new()
	hb3.add_child(Style.button("+ Reação", func() -> void:
		_own_reactions().append({"gatilho": "impacto", "estado": "amassado", "limiar": 100, "escala": 400})
		_change(true), 30))
	if own:
		hb3.add_child(Style.button("Voltar às reações da família", func() -> void:
			cur.erase("reacoes")
			_change(true), 30))
	left.add_child(hb3)
	if Materials.family(cur) == "metal":
		var cb := CheckBox.new()
		cb.text = "Enferruja com água e tempo (se a regra do universo deixar)"
		cb.button_pressed = bool(cur.get("enferruja", false))
		cb.toggled.connect(func(on: bool) -> void:
			if on:
				cur.enferruja = true
			else:
				cur.erase("enferruja")
			_change())
		left.add_child(cb)


func _spin(value: float, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.value = value
	sb.custom_minimum_size.x = 90
	sb.value_changed.connect(cb)
	return sb


## As reações próprias do material (copia as da família na primeira vez que alguém mexe).
func _own_reactions() -> Array:
	if not (cur.get("reacoes", null) is Array):
		cur.reacoes = (Materials.reactions(cur) as Array).duplicate(true)
	return cur.reacoes


func _fill_json() -> void:
	_note(left, "Os mesmos dados que os outros modos editam. Aplicar valida antes de trocar.")
	var te := TextEdit.new()
	te.custom_minimum_size.y = 460
	te.text = JSON.stringify(cur, "\t")
	left.add_child(te)
	left.add_child(Style.accent_button("Aplicar", func() -> void:
		var parsed: Variant = JSON.parse_string(te.text)
		if typeof(parsed) != TYPE_DICTIONARY or str((parsed as Dictionary).get("tipo", "")) != "material":
			_say("JSON inválido (ou não é um material): confira vírgulas e chaves.", true)
			return
		var errs := DefTypes.validate(parsed)
		if not errs.is_empty():
			_say("Não aplicado: %s" % errs[0], true)
			return
		cur = parsed
		_ensure()
		_change(true)
		_say("Aplicado."), 34))


func _fill_bench() -> void:
	if right == null:
		return
	for c in right.get_children():
		c.queue_free()
	ForgeCommon.section(right, "Bancada de teste")
	_note(right, "Teste o material antes de usar. A amostra é uma peça feita só dele; o que acontece aqui é o que vai acontecer no jogo.")
	ForgeCommon.row(right, "Amostra", _option(SAMPLES, sample, func(k: String) -> void:
		sample = k
		reset_bench()
		_draw_sample()
		_fill_bench()), 90)
	ForgeCommon.row(right, "Força", ForgeCommon.slider(20.0, 3000.0, 10.0, bench_force, func(x: float) -> void: bench_force = x), 90)
	var grid := GridContainer.new()
	grid.columns = 3
	for a in [["bater", "Bater"], ["cortar", "Cortar"], ["queimar", "Queimar"], ["congelar", "Congelar"], ["vibrar", "Vibrar"]]:
		var act: String = a[0]
		var b := Style.button(str(a[1]), func() -> void: bench(act), 34)
		b.disabled = bench_broken()
		grid.add_child(b)
	grid.add_child(Style.accent_button("Consertar", bench_repair, 34))
	right.add_child(grid)
	ForgeCommon.section(right, "Como a amostra está")
	var item := Materials.sample_item(cur, sample)
	var lines := Materials.describe_with(Materials.BenchRegistry.new(Forja.registry, cur), item, bench_props)
	if bench_broken():
		_note(right, "A amostra quebrou. Conserte para testar de novo.", Style.WARN)
	for i in lines.size():
		_note(right, lines[i], Style.TEXT if i == 0 else Color("#ffb86b"))
	if lines.size() <= 1:
		_note(right, "Inteira.")
	if not Materials.state_of(bench_props).is_empty():
		var of := str(Materials.families().get(Materials.family(cur), {}).get("oficio", ""))
		var total := 0.0
		for e in Materials.state_of(bench_props):
			total += float(Materials.state_of(bench_props)[e])
		var hrs := maxf(1.0, float(Materials.rules().get("oficios", {}).get(of, {}).get("horas_por_nivel", 6)) * total)
		_note(right, "Conserto: %s." % ("não tem" if of.is_empty() else "%s, cerca de %d h" % [str(Materials.rules().get("oficios", {}).get(of, {}).get("rotulo", of)), int(ceil(hrs))]))
	if not bench_log.is_empty():
		ForgeCommon.section(right, "O que aconteceu")
		for l in bench_log:
			_note(right, str(l))
	ForgeCommon.section(right, "A partir de que força reage")
	var any := false
	var cat := Materials.category(item)
	for r in Materials.reactions(cur):
		if r.has("categorias") and not cat in (r.categorias as Array):
			continue
		if r.has("so_se") and not bool(cur.get(str(r.so_se), false)):
			continue
		var th := Materials.threshold(cur, r)
		any = true
		_note(right, "%s: %s a partir de %d; chega ao máximo com %d." % [str(Materials.rules().get("gatilhos", {}).get(str(r.gatilho), {}).get("rotulo", r.gatilho)),
			str(Materials.states().get(str(r.estado), {}).get("rotulo", r.estado)), int(round(float(th[0]))), int(round(float(th[0]) + float(th[1])))])
	if not any:
		_note(right, "Nada: este material não reage (só gasta e quebra).")
	_note(right, "Para comparar: um soco de gente comum é ~10, um golpe de espada ~40, um herói forte passa de 400.")
	ForgeCommon.section(right, "Peso")
	var lit := Materials.liters(item)
	_note(right, "Esta %s pesaria %.1f kg neste material." % [str(SAMPLES.filter(func(s: Array) -> bool: return s[0] == sample)[0][1]).to_lower(), lit * float(cur.get("densidade", 1.0))])
	_status = ForgeCommon.status_label()
	right.add_child(_status)


## A amostra no pedestal: do material, com a cor dele e as marcas do estado da bancada.
func _draw_sample() -> void:
	if actor == null:
		return
	var item := Materials.sample_item(cur, sample)
	var ap: Dictionary = cur.get("aparencia", {})
	actor.build(null, item.corpo)
	var fam_ap: Dictionary = Materials.families().get(Materials.family(cur), {}).get("aparencia", {})
	var metal := float(ap.get("metal", fam_ap.get("metal", 0.0)))
	var rough := float(ap.get("rugosidade", fam_ap.get("rugosidade", 0.8)))
	for mi in actor.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if m != null:
			var m2 := m.duplicate() as StandardMaterial3D
			m2.metallic = metal
			m2.roughness = rough
			(mi as MeshInstance3D).material_override = m2
	actor.set_material_look(Materials.state_of(bench_props))
	actor.visible = not bench_broken()
	# Espada e escudo são pequenos: ficam de pé e maiores no pedestal, para se ver a marca.
	actor.scale = Vector3.ONE * (1.9 if sample == "arma" else (1.6 if sample == "escudo" else 1.0))
	actor.position = Vector3(0, 1.25 if sample == "arma" else (0.75 if sample == "escudo" else 0.31), 0)
	actor.rotation.x = -1.15 if sample == "arma" else 0.0


func _test() -> void:
	if _dirty or not Forja.registry.has(_orig_id):
		if not save():
			return
	var items := []
	for s in SAMPLES:
		var d := Materials.sample_item(cur, str(s[0]))
		d.id = ForjaUUID.v4()
		d.descricao = "Amostra de %s para testar no Laboratório: bata, corte, queime, congele." % Materials.nome(cur).to_lower()
		items.append(d)
	Forja.goto(ARENA, {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.boneco", "base:entidade.vilg_bronze"],
		"teste_itens": items, "voltar": {"cena": SELF_SCENE, "nav": {"material": _orig_id}, "rotulo": "Forja de Materiais"}})


func _process(delta: float) -> void:
	_t += delta
	if actor != null:
		actor.rotation.y = 0.6 + sin(_t * 0.4) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ajuda"):
		HelpCenter.open(self, "forja_materiais")
