extends Node3D
## Forja de Personagem (layout da referência 05_criador_personagem.png):
## abas no topo, controles à esquerda, herói no pedestal ao centro, cores/energia/
## visualização à direita. Cada controle altera direto a definição JSON real.
## Conteúdo base é somente leitura: ao salvar, vira uma cópia sua.

const ARENA := "res://scenes/arena.tscn"
const MENU := "res://scenes/main_menu.tscn"

var cur: Dictionary = {}
var _orig_id := ""
var _dirty := false
var _rebuild := true
var _tab := "corpo"
var _slot := "roupa"
var _history: Array[String] = []
var _redo: Array[String] = []
var _last_push := 0.0
var _t := 0.0
var actor: ActorVisual
var ui: Control
var left: VBoxContainer
var right: VBoxContainer
var _tabs_box: HBoxContainer
var _status: Label
var _dirty_label: Label
var _picker: ColorPickerButton
var _who: OptionButton
var _yaw := PI
var _stage: Dictionary


func _ready() -> void:
	_stage = ForgeCommon.stage(self, Style.ACCENT)
	var cam: Camera3D = _stage.camera
	cam.position = Vector3(0.05, 1.45, 5.4)
	cam.look_at(Vector3(0.05, 1.1, 0))
	actor = ActorVisual.new()
	add_child(actor)
	actor.position = Vector3(0, 0.31, 0)
	ui = ForgeCommon.ui_root(self)
	_build_top()
	left = ForgeCommon.side_panel(ui, true, 380)
	right = ForgeCommon.side_panel(ui, false, 330)
	_build_bottom()
	var start := str(Forja.nav.get("entidade", Forja.session.get("ultima_entidade", "base:entidade.jhon_black")))
	if start.is_empty() or not Forja.registry.has(start):
		start = str(Forja.session.get("ultima_entidade", "base:entidade.jhon_black"))
	_load(start)


# ------------------------------------------------------------------ dados

func _load(id: String) -> void:
	var d := Forja.registry.get_raw(id)
	if d.is_empty():
		d = Forja.registry.get_raw("base:entidade.jhon_black")
	cur = d.duplicate(true)
	_orig_id = str(cur.get("id", ""))
	_ensure_fields()
	_history.clear()
	_redo.clear()
	_dirty = false
	_rebuild = true
	_refresh_all()


func _ensure_fields() -> void:
	if not cur.has("corpo"):
		cur.corpo = {}
	var c: Dictionary = cur.corpo
	for k in [["altura", 1.8], ["largura", 1.0], ["ombros", 1.0], ["quadril", 1.0], ["tronco", 1.0], ["musculatura", 0.5], ["cabeca", 1.0], ["bracos", 1.0], ["pernas", 1.0], ["brilho", 1.0]]:
		if not c.has(k[0]):
			c[k[0]] = k[1]
	if not c.has("cores"):
		c.cores = {}
	for k in [["pele", "#c4906c"], ["roupa", "#1b1820"], ["roupa2", "#34303b"], ["detalhe", "#d0152d"], ["cabelo", "#121015"], ["emissao", "#ff2238"]]:
		if not c.cores.has(k[0]):
			c.cores[k[0]] = k[1]
	for k in ["identidade", "propriedades", "personalidade", "derrota"]:
		if not cur.has(k) or typeof(cur[k]) != TYPE_DICTIONARY:
			cur[k] = {}
	if not cur.has("poderes"):
		cur.poderes = []


func _change() -> void:
	var now := _t
	if now - _last_push > 0.4:
		_history.append(JSON.stringify(cur))
		if _history.size() > 80:
			_history.pop_front()
		_redo.clear()
	_last_push = now
	_dirty = true
	_rebuild = true
	_update_status()


func _undo() -> void:
	if _history.is_empty():
		return
	_redo.append(JSON.stringify(cur))
	cur = JSON.parse_string(_history.pop_back())
	_dirty = true
	_rebuild = true
	_refresh_all()


func _redo_action() -> void:
	if _redo.is_empty():
		return
	_history.append(JSON.stringify(cur))
	cur = JSON.parse_string(_redo.pop_back())
	_dirty = true
	_rebuild = true
	_refresh_all()


var _saved_here := ""


func _save() -> bool:
	var reg := Forja.registry
	var d := cur.duplicate(true)
	var note := ""
	if reg.is_base(str(d.get("id", ""))) or str(d.get("id", "")).begins_with("gen:"):
		var old_name: String = d.nome
		d.id = ForjaUUID.v4()
		d.copiado_de = _orig_id
		d.revision = 1
		if reg.is_base(_orig_id):
			d.nome = "%s (meu)" % old_name
			d.tags = (d.get("tags", []) as Array).filter(func(t): return t != "exemplo")
		# A cópia é sua (ou um gerado que você aceitou); "exemplo" só existe no que vem com a FORJA.
		if str(d.get("origem", "")) in ["", "exemplo"]:
			d.origem = "autoral" if reg.is_base(_orig_id) else "gerado"
		note = "Conteúdo base é somente leitura: salvo como cópia sua. "
	if not d.has("schema_version"):
		d.schema_version = DefTypes.SCHEMA_VERSION
	# Poderes gerados embutidos viram itens próprios da biblioteca.
	var ids := []
	for p in d.get("poderes", []):
		if typeof(p) == TYPE_DICTIONARY:
			var rp := GeneratedContent.save_power(reg, p)
			if rp.ok:
				ids.append(rp.poder_id)
		else:
			ids.append(p)
	d.poderes = ids
	var r := reg.save_def(d)
	if not r.ok:
		_status.text = "Não salvou: %s" % r.erro
		_status.add_theme_color_override("font_color", Style.WARN)
		return false
	cur = r.def.duplicate(true)
	_orig_id = cur.id
	_dirty = false
	_saved_here = str(cur.id)              # quem chamou (ex.: Nova história) só recebe o que foi salvo nesta visita
	Forja.save_session({"ultima_entidade": cur.id, "heroi_vitrine": cur.id})
	_status.text = note + "Salvo em user://forja (revisão %d)." % int(cur.revision)
	_status.add_theme_color_override("font_color", Style.OK)
	_refresh_who()
	_update_status()
	return true


func _test_now() -> void:
	if _dirty or Forja.registry.is_base(_orig_id) == false and not Forja.registry.has(_orig_id):
		if not _save():
			return
	var foe := "base:entidade.vilg_bronze" if cur.id != "base:entidade.vilg_bronze" else "base:entidade.jhon_black"
	Forja.goto(ARENA, {"modo": "laboratorio", "jogador": cur.id, "oponentes": [foe]})


func _new_blank() -> void:
	var d := DefTypes.new_def("entidade", "Novo personagem")
	d.universo = "base:universo.exemplos"
	d.canon = "canon"   # origem "autoral" já vem do new_def
	d.corpo = {"altura": 1.8, "cabelo": "curto", "capa": false}
	d.poderes = []
	d.derrota = {"politica": "incapacitar", "segundos": 6, "restaurar": 0.5}
	cur = d
	_orig_id = d.id
	_ensure_fields()
	_dirty = true
	_rebuild = true
	_refresh_all()


func _generate() -> void:
	var g := EntityGenerator.new()
	var d := g.generate(ProcRng.new(randi()), {"papel": "heroi", "escala": "super"})
	cur = d
	_orig_id = d.id
	_ensure_fields()
	_dirty = true
	_rebuild = true
	_status.text = "Personagem gerado (tema e poder pelas regras procedurais). Ajuste o que quiser e salve."
	_refresh_all()


func _duplicate() -> void:
	var d := cur.duplicate(true)
	d.id = ForjaUUID.v4()
	d.nome = "%s (cópia)" % d.nome
	d.revision = 1
	cur = d
	_orig_id = d.id
	_dirty = true
	_refresh_all()


# ------------------------------------------------------------------ interface

func _build_top() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#3a1620"), 1, 0, 0))
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 60
	ui.add_child(bar)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -14
	bar.add_child(h)
	h.add_child(GlyphIcon.make("cristal", Style.ACCENT, 40))
	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", -6)
	lv.add_child(Style.title("FORJA", 26))
	lv.add_child(Style.label("CRIADOR DE PERSONAGEM", 12, Style.TEXT_DIM))
	h.add_child(lv)
	var sp := Control.new()
	sp.custom_minimum_size.x = 16
	h.add_child(sp)
	_tabs_box = HBoxContainer.new()
	h.add_child(_tabs_box)
	for t in [["corpo", "Corpo"], ["cabelo", "Cabelo"], ["traje", "Traje"], ["cores", "Cores"], ["energia", "Energia"], ["identidade", "Identidade"], ["atributos", "Atributos"], ["poder", "Poder"], ["derrota", "Derrota"]]:
		var b := Style.button(t[1], _set_tab.bind(t[0]), 40)
		b.custom_minimum_size.x = 80
		b.set_meta("tab", t[0])
		_tabs_box.add_child(b)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	_dirty_label = Style.label("", 13, Style.WARN)
	h.add_child(_dirty_label)
	h.add_child(Style.accent_button("Testar agora ▶", _test_now, 40))
	h.add_child(Style.button("Salvar", _save, 40))
	ForgeCommon.back_button(h, func() -> Dictionary: return {"entidade_criada": _saved_here} if not _saved_here.is_empty() and Forja.registry.has(_saved_here) else {})
	h.add_child(Style.button("✕", func(): Forja.goto(MENU), 40))


func _build_bottom() -> void:
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	h.offset_top = -70
	h.offset_left = -170
	h.offset_right = 170
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	ui.add_child(h)
	h.add_child(Style.button("⟲", func(): _yaw += 0.5, 44))
	h.add_child(Style.button("▶ pose", func(): actor.preview_pose = "acao" if actor.preview_pose == "idle" else "idle", 44))
	h.add_child(Style.button("⟳", func(): _yaw -= 0.5, 44))
	h.add_child(Style.button("Desfazer", _undo, 44))
	h.add_child(Style.button("Refazer", _redo_action, 44))


func _set_tab(t: String) -> void:
	_tab = t
	_refresh_left()


func _refresh_all() -> void:
	_refresh_left()
	_refresh_right()
	_update_status()


func _update_status() -> void:
	if _dirty_label:
		_dirty_label.text = "● alterações não salvas   " if _dirty else ""


func _clear(box: Container) -> void:
	for c in box.get_children():
		c.queue_free()


func _slider_row(box: VBoxContainer, label: String, lo: float, hi: float, step: float, get_v: Callable, set_v: Callable) -> void:
	ForgeCommon.row(box, label, ForgeCommon.slider(lo, hi, step, float(get_v.call()), func(x: float) -> void:
		set_v.call(x)
		_change()
	), 128)


func _corpo_set(key: String, x: Variant) -> void:
	cur.corpo[key] = x


func _refresh_left() -> void:
	_clear(left)
	for b in _tabs_box.get_children():
		var on: bool = b.get_meta("tab") == _tab
		if on:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
		else:
			b.remove_theme_stylebox_override("normal")
	var c: Dictionary = cur.corpo
	match _tab:
		"corpo":
			ForgeCommon.section(left, "Modelo base")
			var presets := HBoxContainer.new()
			for p in [["Atlético", {"largura": 1.0, "ombros": 1.05, "quadril": 1.0, "musculatura": 0.6}], ["Esguio", {"largura": 0.88, "ombros": 0.95, "quadril": 1.0, "musculatura": 0.25}],
					["Colosso", {"largura": 1.25, "ombros": 1.15, "quadril": 1.05, "musculatura": 0.95}], ["Feminino", {"largura": 0.92, "ombros": 0.9, "quadril": 1.15, "musculatura": 0.35}]]:
				presets.add_child(Style.button(p[0], _apply_preset.bind(p[1]), 34))
			left.add_child(presets)
			ForgeCommon.section(left, "Proporções")
			for k in [["Altura (m)", "altura", 1.2, 3.6, 0.01], ["Largura", "largura", 0.7, 1.5, 0.01], ["Ombros", "ombros", 0.8, 1.3, 0.01], ["Quadril", "quadril", 0.8, 1.3, 0.01],
					["Tronco", "tronco", 0.85, 1.2, 0.01], ["Musculatura", "musculatura", 0.0, 1.0, 0.01], ["Braços", "bracos", 0.8, 1.3, 0.01], ["Pernas", "pernas", 0.8, 1.3, 0.01], ["Cabeça", "cabeca", 0.8, 1.25, 0.01]]:
				_slider_row(left, k[0], k[2], k[3], k[4], func(): return float(c.get(k[1], 1.0)), _corpo_set.bind(k[1]))
			ForgeCommon.section(left, "Detalhes")
			for t in [["Capa", "capa", true], ["Ombreiras", "ombreiras", true], ["Asas (Fase 3)", "asas", false], ["Cauda (Fase 3)", "cauda", false], ["Braços extras (Fase 7)", "bracos_extras", false]]:
				var cb := CheckButton.new()
				cb.text = t[0]
				cb.button_pressed = bool(c.get(t[1], false))
				cb.disabled = not t[2]
				cb.toggled.connect(_toggle_corpo.bind(t[1]))
				left.add_child(cb)
		"traje":
			# Corpo feito por artista (pacotes CC0 do Quaternius): corpo base, traje por peça e as cores de cada uma.
			if not HeroBody.available():
				left.add_child(Style.label("Os modelos de personagem não estão no projeto; o corpo de blocos continua valendo.", 13, Style.WARN))
			ForgeCommon.section(left, "Corpo base")
			var bh := HBoxContainer.new()
			for bs in [["m", "Homem"], ["f", "Mulher"]]:
				var bb := Style.button(bs[1], func() -> void:
					c.base = bs[0]
					_change()
					_refresh_left(), 36)
				if HeroBody.sex_of(c, cur) == bs[0]:
					bb.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
				bh.add_child(bb)
			left.add_child(bh)
			left.add_child(Style.label("Proporção heroica (a única da versão gratuita dos modelos). Altura, largura, ombros, musculatura e cabeça ficam na aba Corpo, dentro de limites que não deformam.", 12, Style.TEXT_DIM))
			(left.get_child(left.get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ForgeCommon.section(left, "Peças do traje")
			var tr: Dictionary = HeroBody.default_outfit(c, cur)
			for rg in [["tronco", "Tronco"], ["bracos", "Braços e mãos"], ["pernas", "Pernas"], ["pes", "Pés"]]:
				var ob := OptionButton.new()
				for tk in [["ranger", "Couro e fivelas (patrulheiro)"], ["peasant", "Pano simples (aldeão)"]]:
					ob.add_item(tk[1])
					if str(tr[rg[0]]) == tk[0]:
						ob.select(ob.item_count - 1)
				ob.item_selected.connect(func(i: int) -> void:
					if not c.has("traje"):
						c.traje = {}
					c.traje[rg[0]] = ["ranger", "peasant"][i]
					_change())
				var rowh := HBoxContainer.new()
				ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rowh.add_child(ob)
				var pcs: Dictionary = c.get("cores_peca", {}).get(rg[0], {})
				var has_own := pcs.has("tecido")
				var cbtn := ForgeCommon.color_button(Color.html(str(pcs.get("tecido", c.cores.get("tecido", "#16171c")))), func(col: Color) -> void:
					if not c.has("cores_peca"):
						c.cores_peca = {}
					if not c.cores_peca.has(rg[0]):
						c.cores_peca[rg[0]] = {}
					c.cores_peca[rg[0]].tecido = "#" + col.to_html(false)
					_change())
				cbtn.tooltip_text = "Cor do pano só desta peça" + ("" if has_own else " (hoje usa a cor geral do tecido)")
				rowh.add_child(cbtn)
				ForgeCommon.row(left, rg[1], rowh, 110)
			for acc in [["ombreira", "Ombreira de metal"], ["capuz", "Capuz (cobre o cabelo)"]]:
				var cb2 := CheckButton.new()
				cb2.text = acc[1]
				cb2.button_pressed = bool(tr.get(acc[0], false))
				cb2.toggled.connect(func(on: bool) -> void:
					if not c.has("traje"):
						c.traje = {}
					c.traje[acc[0]] = on
					_change())
				left.add_child(cb2)
			ForgeCommon.section(left, "Cores do traje")
			for ck in [["Tecido", "tecido", "#16171c"], ["Couro", "couro", "#3a281c"], ["Metal", "metal", "#6a6a72"]]:
				ForgeCommon.row(left, ck[0], ForgeCommon.color_button(Color.html(str(c.cores.get(ck[1], ck[2]))), _set_color.bind(ck[1])), 128)
			var tip := Style.label("Tom sério: aço escuro, bronze, couro, tecido quase preto, vermelho escuro. Sem escolher aqui, as cores antigas da ficha (roupa, botas) entram escurecidas.", 12, Style.TEXT_DIM)
			tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			left.add_child(tip)
			ForgeCommon.section(left, "Rosto")
			ForgeCommon.row(left, "Pele", ForgeCommon.color_button(Color.html(str(c.cores.pele)), _set_color.bind("pele")), 128)
			ForgeCommon.row(left, "Olhos", ForgeCommon.color_button(Color.html(str(c.cores.get("olhos", "#6a4a2a"))), _set_color.bind("olhos")), 128)
			var brb := CheckButton.new()
			brb.text = "Barba (só no corpo de homem)"
			brb.button_pressed = bool(c.get("barba", false))
			brb.toggled.connect(func(on: bool) -> void:
				c.barba = on
				_change())
			left.add_child(brb)
			left.add_child(Style.label("Penteado e cor do cabelo: aba Cabelo.", 12, Style.TEXT_DIM))
		"cabelo":
			if HeroBody.available():
				ForgeCommon.section(left, "Penteado (corpo novo)")
				var g2 := GridContainer.new()
				g2.columns = 3
				var cur_h := str(c.get("cabelo_modelo", HeroBody.CABELO_ANTIGO.get(str(c.get("cabelo", "curto")), "partido")))
				for hk in HeroBody.CABELOS:
					var hb2 := Style.button(str(HeroBody.CABELOS[hk].rotulo), func() -> void:
						c.cabelo_modelo = hk
						_change()
						_refresh_left(), 40)
					hb2.custom_minimum_size.x = 110
					if cur_h == hk:
						hb2.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
					g2.add_child(hb2)
				left.add_child(g2)
			ForgeCommon.section(left, "Estilo" if not HeroBody.available() else "Estilo antigo (corpo leve, de longe)")
			var grid := GridContainer.new()
			grid.columns = 3
			for hs in [["espetado", "Espetado"], ["curto", "Curto"], ["longo", "Longo"], ["coque", "Coque"], ["raspado", "Raspado"], ["nenhum", "Nenhum"]]:
				var b := Style.button(hs[1], _set_hair.bind(hs[0]), 40)
				b.custom_minimum_size.x = 110
				if str(c.get("cabelo", "")) == hs[0]:
					b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
				grid.add_child(b)
			left.add_child(grid)
			ForgeCommon.row(left, "Cor do cabelo", ForgeCommon.color_button(Color.html(str(c.cores.cabelo)), _set_color.bind("cabelo")), 128)
			left.add_child(Style.label("Modelar cabelo do zero (mechas, volumes): Fase 3, no editor de peças.", 12, Style.TEXT_DIM))
		"cores":
			ForgeCommon.section(left, "Cores por parte")
			for k in [["Pele", "pele"], ["Roupa", "roupa"], ["Roupa secundária / botas", "roupa2"], ["Detalhes / capa", "detalhe"], ["Cabelo", "cabelo"], ["Emissão (energia)", "emissao"]]:
				ForgeCommon.row(left, k[0], ForgeCommon.color_button(Color.html(str(c.cores[k[1]])), _set_color.bind(k[1])), 170)
		"energia":
			ForgeCommon.section(left, "Emissão de energia")
			ForgeCommon.row(left, "Cor", ForgeCommon.color_button(Color.html(str(c.cores.emissao)), _set_color.bind("emissao")), 128)
			_slider_row(left, "Brilho", 0.0, 3.0, 0.05, func(): return float(c.get("brilho", 1.0)), _corpo_set.bind("brilho"))
			left.add_child(Style.label("A cor do poder ativo tem prioridade sobre a emissão do corpo na arena.", 12, Style.TEXT_DIM))
		"identidade":
			ForgeCommon.section(left, "Identidade")
			var idn: Dictionary = cur.identidade
			_text_row("Nome", str(cur.get("nome", "")), _set_root.bind("nome"))
			_text_row("Título", str(cur.get("titulo", "")), _set_root.bind("titulo"))
			# Espécie (Etapa 7, ES-02): uma das da biblioteca; padrão humano. Decide anatomia, golpes e
			# onde equipa; o texto livre de antes continua valendo como descrição.
			var sp_ob := OptionButton.new()
			var sp_ids := []
			for sd in Forja.registry.list_by_origin("especie"):
				sp_ob.add_item("%s — %s" % [Forja.registry.label_with_origin(sd), str(Species.anatomy(str(sd.get("anatomia", "humanoide"))).get("rotulo", ""))])
				sp_ids.append(str(sd.id))
				if str(sd.id) == Species.id_in(cur):
					sp_ob.select(sp_ob.item_count - 1)
			sp_ob.item_selected.connect(func(i: int) -> void:
				if str(sp_ids[i]) == Species.HUMANO:
					cur.erase("especie")
				else:
					cur.especie = str(sp_ids[i])
				var an := str(Forja.registry.get_def(str(sp_ids[i])).get("anatomia", "humanoide"))
				if an == "humanoide":
					(cur.corpo as Dictionary).erase("forma")
				else:
					cur.corpo.forma = an
				_change())
			ForgeCommon.row(left, "Espécie", sp_ob, 128)
			# Corpo feito de um material (Etapa 8): um golem de pedra, uma estátua de bronze viva, um ser de
			# cristal. Sente cada tipo de dano conforme o material; carne e osso é o padrão.
			var bm_ob := OptionButton.new()
			var bm_ids := [""]
			bm_ob.add_item("Carne e osso (padrão)")
			for md in Materials.all(Forja.registry):
				bm_ob.add_item(Materials.nome(md))
				bm_ids.append(str(md.id))
				if str(md.id) == str((cur.corpo as Dictionary).get("material", "")):
					bm_ob.select(bm_ob.item_count - 1)
			bm_ob.item_selected.connect(func(i2: int) -> void:
				if str(bm_ids[i2]).is_empty():
					(cur.corpo as Dictionary).erase("material")
				else:
					cur.corpo.material = str(bm_ids[i2])
				_change())
			ForgeCommon.row(left, "Corpo feito de", bm_ob, 128)
			_text_row("Linhagem", str(idn.get("linhagem", "")), _set_ident.bind("linhagem"))
			_text_row("Origem", str(idn.get("origem", "")), _set_ident.bind("origem"))
			_text_row("Objetivos", str(idn.get("objetivos", "")), _set_ident.bind("objetivos"))
			left.add_child(Style.label("Biografia", 13, Style.TEXT_DIM))
			var te := TextEdit.new()
			te.custom_minimum_size = Vector2(0, 110)
			te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			te.text = str(idn.get("biografia", ""))
			te.text_changed.connect(func(): cur.identidade.biografia = te.text; _change())
			left.add_child(te)
			# Anexo 04.1: ORIGEM (quem fez) é separada da SITUAÇÃO na história (cânone, hipótese…).
			var orig := OptionButton.new()
			var cur_o := DefTypes.origin_of(cur, Forja.registry.is_base(str(cur.get("id", ""))) and str(cur.get("id", "")) == _orig_id)
			var o_opts := [["autoral", "Autoral — meu"], ["populacao", "População — gente comum do mundo"], ["teste", "Teste — descartável"]]
			if cur_o in ["gerado", "exemplo"]:
				o_opts.append([cur_o, "Gerado — proposto e aceito" if cur_o == "gerado" else "Exemplo da FORJA (salvar cria a sua cópia)"])
			for i in o_opts.size():
				orig.add_item(str(o_opts[i][1]))
				orig.set_item_metadata(i, o_opts[i][0])
				if cur_o == o_opts[i][0]:
					orig.select(i)
			orig.item_selected.connect(func(i): cur.origem = orig.get_item_metadata(i); _change())
			ForgeCommon.row(left, "Origem", orig, 128)
			var canon := OptionButton.new()
			var opts := [["canon", "Cânone"], ["hipotese", "Hipótese"], ["alternativo", "Universo alternativo"]]
			var cur_c := str(cur.get("canon", "canon"))
			if not cur_c in ["canon", "hipotese", "alternativo"]:
				opts.append([cur_c, "(marcação antiga: %s)" % cur_c])
			for i in opts.size():
				canon.add_item(opts[i][1])
				canon.set_item_metadata(i, opts[i][0])
				if cur_c == opts[i][0]:
					canon.select(i)
			canon.item_selected.connect(func(i): cur.canon = canon.get_item_metadata(i); _change())
			ForgeCommon.row(left, "Situação", canon, 128)
			ForgeCommon.section(left, "Personalidade (usada pela IA)")
			var pers: Dictionary = cur.personalidade
			for k in [["Agressividade", "agressividade"], ["Cautela", "cautela"], ["Paciência", "paciencia"]]:
				_slider_row(left, k[0], 0.0, 1.0, 0.01, func(): return float(pers.get(k[1], 0.5)), _set_pers.bind(k[1]))
		"atributos":
			ForgeCommon.section(left, "Atributos (propriedades do universo)")
			var uni := Forja.registry.get_def(str(cur.get("universo", "base:universo.exemplos")))
			var preset: Dictionary = uni.get("propriedades_padrao", {}).get(str(cur.get("preset_propriedades", "humanoide")), {})
			for k in [["Integridade máx.", "integridade_max", 1, 20000, 10], ["Resistência", "resistencia", 0, 2000, 1], ["Força aplicada", "forca", 0, 5000, 1], ["Velocidade (m/s)", "velocidade", 0, 40, 0.1],
					["Impulso de salto", "salto", 0, 40, 0.1], ["Saltos no ar", "saltos_extras", 0, 5, 1], ["Massa (relativa)", "massa", 0.1, 20, 0.05]]:
				var base_v := float(preset.get(k[1], {}).get("base", 0.0))
				_slider_row(left, k[0], k[2], k[3], k[4], _prop_get.bind(k[1], base_v), _prop_set.bind(k[1]))
			var nt := CheckButton.new()
			nt.text = "Força sem teto narrativo"
			nt.button_pressed = str(cur.propriedades.get("forca", {}).get("teto", "")) == "sem_teto" if typeof(cur.propriedades.get("forca", {})) == TYPE_DICTIONARY else false
			nt.toggled.connect(_toggle_no_ceiling)
			left.add_child(nt)
			left.add_child(Style.label("“Sem teto” não é infinito: o valor continua finito e a intensidade (roda do mouse) escolhe quanto usar.", 12, Style.TEXT_DIM))
		"poder":
			ForgeCommon.section(left, "Poderes")
			var have: Array = cur.poderes
			for pd in Forja.registry.list("poder"):
				var cb := CheckBox.new()
				cb.text = Forja.registry.label_with_origin(pd)
				cb.button_pressed = pd.id in have
				cb.toggled.connect(_toggle_power.bind(pd.id))
				left.add_child(cb)
			for p in have:
				if typeof(p) == TYPE_DICTIONARY:
					left.add_child(Style.label("• %s (gerado, será salvo junto)" % p.get("nome", "?"), 13, Style.OK))
			left.add_child(Style.label("O primeiro da lista é o poder ativo na arena.", 12, Style.TEXT_DIM))
			left.add_child(Style.button("Gerar um poder novo (pelos verbos existentes)", _gen_power, 38))
			left.add_child(Style.button("Abrir na Forja de Poderes", _open_power, 38))
		"derrota":
			ForgeCommon.section(left, "Quando a integridade acaba")
			var dpol: Dictionary = cur.derrota
			var pol := OptionButton.new()
			var ps := [["incapacitar", "Incapacitado e volta (imortal)"], ["morrer", "Fora de combate"], ["retorno", "Volta só sob condição"]]
			for i in ps.size():
				pol.add_item(ps[i][1])
				pol.set_item_metadata(i, ps[i][0])
				if str(dpol.get("politica", "incapacitar")) == ps[i][0]:
					pol.select(i)
			pol.item_selected.connect(func(i): cur.derrota.politica = pol.get_item_metadata(i); _change(); _refresh_left())
			ForgeCommon.row(left, "Política", pol, 110)
			if str(dpol.get("politica", "incapacitar")) != "morrer":
				_slider_row(left, "Segundos", 0.5, 60, 0.5, func(): return float(dpol.get("segundos", 6)), _set_derrota.bind("segundos"))
				_slider_row(left, "Restaura (0–1)", 0.05, 1.0, 0.05, func(): return float(dpol.get("restaurar", 0.5)), _set_derrota.bind("restaurar"))
			if str(dpol.get("politica", "")) == "retorno":
				var cond: Dictionary = dpol.get("condicao", {"tipo": "proximidade_tag", "tag": "", "raio": 6})
				cur.derrota.condicao = cond
				_text_row("Precisa de objeto com a tag", str(cond.get("tag", "")), func(t): cur.derrota.condicao.tipo = "proximidade_tag"; cur.derrota.condicao.tag = t; _change())
				_slider_row(left, "A menos de (m)", 1, 100, 0.5, func(): return float(cond.get("raio", 6)), func(x): cur.derrota.condicao.raio = x)
				left.add_child(Style.label("Exemplo: Vilg Bronze volta se a 'armadura_vilg' estiver perto. Coloque o objeto em 'acompanhantes' no JSON.", 12, Style.TEXT_DIM))


func _text_row(label: String, value: String, cb: Callable) -> void:
	var le := LineEdit.new()
	le.text = value
	le.text_changed.connect(func(t): cb.call(t); _change())
	ForgeCommon.row(left, label, le, 128)


func _refresh_right() -> void:
	_clear(right)
	ForgeCommon.section(right, "Personagem")
	_who = OptionButton.new()
	right.add_child(_who)
	_refresh_who()
	var h := HBoxContainer.new()
	h.add_child(Style.button("Novo", _new_blank, 34))
	h.add_child(Style.button("Gerar 🎲", _generate, 34))
	h.add_child(Style.button("Duplicar", _duplicate, 34))
	right.add_child(h)
	_status = ForgeCommon.status_label()
	right.add_child(_status)
	if Forja.registry.is_base(_orig_id):
		_status.text = "Exemplo base (somente leitura). Ao salvar, vira uma cópia sua."
	ForgeCommon.section(right, "Cores e materiais")
	var slots := GridContainer.new()
	slots.columns = 3
	for k in [["pele", "Pele"], ["roupa", "Roupa"], ["roupa2", "Botas"], ["detalhe", "Detalhe"], ["cabelo", "Cabelo"], ["emissao", "Energia"]]:
		var b := Style.button(k[1], _pick_slot.bind(k[0]), 30)
		b.custom_minimum_size.x = 80
		if k[0] == _slot:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 6, 6))
		slots.add_child(b)
	right.add_child(slots)
	var sw := GridContainer.new()
	sw.columns = 8
	for hex in ["#e0213a", "#8b1020", "#3a3440", "#1b1820", "#d8d4dc", "#6a6670", "#2a2630", "#121015",
			"#f1c9a5", "#c4906c", "#7d4f35", "#5b3826", "#ffb347", "#2a7bff", "#22cc66", "#8a4dff"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(32, 28)
		b.add_theme_stylebox_override("normal", Style.box(Color.html(hex), Color(1, 1, 1, 0.2), 1, 4, 2))
		b.add_theme_stylebox_override("hover", Style.box(Color.html(hex), Color.WHITE, 2, 4, 2))
		b.pressed.connect(_swatch.bind(hex))
		sw.add_child(b)
	right.add_child(sw)
	_picker = ForgeCommon.color_button(Color.html(str(cur.corpo.cores.get(_slot, "#ffffff"))), _set_color_slot)
	ForgeCommon.row(right, "Cor livre", _picker, 80)
	ForgeCommon.section(right, "Visualização")
	var poses := HBoxContainer.new()
	poses.add_child(Style.button("Parado", func(): actor.preview_pose = "idle", 34))
	poses.add_child(Style.button("Ação", func(): actor.preview_pose = "acao", 34))
	right.add_child(poses)
	ForgeCommon.section(right, "Resumo")
	var pw_names := []
	for p in cur.poderes:
		pw_names.append(str(p.get("nome", "?")) if typeof(p) == TYPE_DICTIONARY else str(Forja.registry.get_raw(str(p)).get("nome", p)))
	var summ := Style.label("%s\n%s\nPoderes: %s" % [cur.get("nome", ""), cur.get("titulo", ""), ", ".join(PackedStringArray(pw_names)) if not pw_names.is_empty() else "nenhum"], 13)
	summ.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(summ)


func _refresh_who() -> void:
	if _who == null:
		return
	_who.clear()
	var sel := -1
	for d in Forja.registry.list_by_origin("entidade"):
		var tags: Array = d.get("tags", [])
		if "objeto" in tags or "artefato" in tags:
			continue
		_who.add_item(Forja.registry.label_with_origin(d))
		_who.set_item_metadata(_who.item_count - 1, d.id)
		if d.id == _orig_id:
			sel = _who.item_count - 1
	if sel < 0:
		_who.add_item("%s  (não salvo)" % cur.get("nome", "?"))
		_who.set_item_metadata(_who.item_count - 1, "")
		sel = _who.item_count - 1
	_who.select(sel)
	if not _who.item_selected.is_connected(_on_who):
		_who.item_selected.connect(_on_who)


func _on_who(i: int) -> void:
	var id := str(_who.get_item_metadata(i))
	if not id.is_empty():
		_load(id)


# ------------------------------------------------------------------ setters

func _apply_preset(p: Dictionary) -> void:
	for k in p:
		cur.corpo[k] = p[k]
	_change()
	_refresh_left()


func _toggle_corpo(on: bool, key: String) -> void:
	cur.corpo[key] = on
	_change()


func _set_hair(style: String) -> void:
	cur.corpo.cabelo = style
	_change()
	_refresh_left()


func _set_color(c: Color, key: String) -> void:
	cur.corpo.cores[key] = "#" + c.to_html(false)
	_change()


func _set_color_slot(c: Color) -> void:
	_set_color(c, _slot)


func _pick_slot(key: String) -> void:
	_slot = key
	_refresh_right()


func _swatch(hex: String) -> void:
	cur.corpo.cores[_slot] = hex
	if _picker:
		_picker.color = Color.html(hex)
	_change()


func _set_root(t: String, key: String) -> void:
	cur[key] = t


func _set_ident(t: String, key: String) -> void:
	cur.identidade[key] = t


func _set_pers(x: float, key: String) -> void:
	cur.personalidade[key] = x


func _set_derrota(x: float, key: String) -> void:
	cur.derrota[key] = x


func _prop_get(key: String, default: float) -> float:
	var v: Variant = cur.propriedades.get(key, null)
	if typeof(v) == TYPE_DICTIONARY:
		return float(v.get("base", default))
	if typeof(v) in [TYPE_FLOAT, TYPE_INT]:
		return float(v)
	return default


func _prop_set(x: float, key: String) -> void:
	var v: Variant = cur.propriedades.get(key, {})
	if typeof(v) != TYPE_DICTIONARY:
		v = {}
	v.base = x
	cur.propriedades[key] = v
	if key == "integridade_max":
		var iv: Variant = cur.propriedades.get("integridade", {})
		if typeof(iv) != TYPE_DICTIONARY:
			iv = {}
		iv.base = x
		cur.propriedades["integridade"] = iv


func _toggle_no_ceiling(on: bool) -> void:
	var v: Variant = cur.propriedades.get("forca", {})
	if typeof(v) != TYPE_DICTIONARY:
		v = {}
	if on:
		v.teto = "sem_teto"
	else:
		v.erase("teto")
	cur.propriedades["forca"] = v
	_change()


func _toggle_power(on: bool, id: String) -> void:
	var list: Array = cur.poderes
	if on and not id in list:
		list.append(id)
	elif not on:
		list.erase(id)
	_change()
	_refresh_right()


func _gen_power() -> void:
	var pd := PowerGenerator.new().generate(ProcRng.new(randi()), {"escala": "super"})
	var r := GeneratedContent.save_power(Forja.registry, pd)
	if r.ok:
		(cur.poderes as Array).push_front(r.poder_id)
		_status.text = "Poder gerado e salvo: %s. Edite na Forja de Poderes." % pd.nome
		_change()
		_refresh_left()
		_refresh_right()


func _open_power() -> void:
	var first := ""
	for p in cur.poderes:
		if typeof(p) == TYPE_STRING:
			first = p
			break
	if _dirty:
		_save()
	var pn := {"poder": first, "voltar_entidade": cur.get("id", "")}
	if Forja.nav.get("voltar") is Dictionary:
		pn.voltar = Forja.nav.voltar       # veio da Nova história: a Forja de Poderes também sabe voltar para lá
	Forja.goto("res://scenes/forja_poderes.tscn", pn)


# ------------------------------------------------------------------ laço

func _process(delta: float) -> void:
	_t += delta
	if _rebuild:
		_rebuild = false
		actor.preview_def = cur
		actor.build(null, cur.corpo)
		if actor.aura != null:
			actor.aura.emitting = false
	actor.rotation.y = lerp_angle(actor.rotation.y, _yaw + sin(_t * 0.25) * 0.15, clampf(delta * 5.0, 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.ctrl_pressed:
		if event.keycode == KEY_Z:
			_undo()
		elif event.keycode == KEY_Y:
			_redo_action()
		elif event.keycode == KEY_S:
			_save()
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		_yaw += event.relative.x * 0.01
