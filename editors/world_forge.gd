extends Node
## Forja de Mundos (pedido de mundos, seções 19 e 20; fatia M1): a identidade e as densidades do
## mundo de um universo. Modo simples: perfil inicial, tamanho, densidade geral, civilização,
## natureza, perigo, exploração, verticalidade e atividade. Avançado: cada categoria, o clima, as
## cores e as vistas (biomas, densidades, regiões). Especialista: o JSON do perfil.
## No centro, o mapa do mundo e uma amostra de 60 km, redesenhados a cada mudança; à direita, o
## que existe na amostra. O que já foi feito à mão no mundo (terreno, regiões, posições) não muda.

const MENU := "res://scenes/main_menu.tscn"
const ROOT := "user://forja/universos"
const USER_PROFILES := "user://forja/procgen/perfis_mundo.json"
const SAMPLE_KM := 60.0

var uid := ""
var meta: Dictionary = {}
var profile: WorldProfile
var terrain: PlanetTerrain
var view := "biomas"
var sample_k := 0
var stats: Dictionary = {}
var ui: Control
var left: VBoxContainer
var right: VBoxContainer
var _status: Label
var _dirty_label: Label
var _dirty := false
var _pick: OptionButton
var _pick_ids: Array = []
var _world_tex: TextureRect
var _sample_tex: TextureRect
var _caption: Label
var _pending := 0.0
var _can_resize := true
var quality: Dictionary = {}             # último resultado da análise de qualidade (seção 22)
var _q_center := PackedFloat64Array()
const QUALIDADE_KM := 16.0


func _ready() -> void:
	ui = ForgeCommon.ui_root(self)
	var bg := ColorRect.new()
	bg.color = Color("#0b0a0e")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	_build_top()
	left = ForgeCommon.side_panel(ui, true, 400)
	right = ForgeCommon.side_panel(ui, false, 330)
	_build_center()
	var start := str(Forja.nav.get("universo", Forja.settings.get("universo_principal", "base:universo.exemplos")))
	if Forja.registry.get_def(start).is_empty():
		start = "base:universo.exemplos"
	load_universe(start)


func advanced() -> bool:
	return HelpIndex.mode() != "simples"


# ------------------------------------------------------------------ dados

func load_universe(id: String) -> void:
	uid = id
	if WorldStore.exists(uid, ROOT):
		var ws := WorldStore.open(uid, ROOT)
		meta = ws.meta.duplicate(true)
		_can_resize = ws.can_resize() and ws.is_planet()
	else:
		meta = {"seed": absi(hash(uid)) % 1000000 + 1, "formato": "planeta", "planeta": PlanetSpec.jupiter().to_dict()}
		_can_resize = true
	profile = WorldProfile.from_meta(meta)
	_dirty = false
	sample_k = 0
	_refresh()
	_redraw_now()


func is_planet() -> bool:
	return str(meta.get("formato", "plano")) == "planeta"


## Troca para um perfil inicial (ou um seu), mantendo o tamanho escolhido.
func use_preset(id: String) -> void:
	var keep: Variant = profile.data.identidade.get("raio_m")
	profile = WorldProfile.preset(id)
	if keep != null:
		profile.set_ident("raio_m", keep)
	_change(true)


func _change(rebuild: bool = false) -> void:
	_dirty = true
	_pending = 0.35
	_update_status()
	if rebuild:
		_refresh.call_deferred()


func save() -> bool:
	if not is_planet():
		_say("Este universo usa o mundo plano antigo: o perfil só vale para mundos no formato planeta.", true)
		return false
	var ws := WorldStore.open(uid, ROOT, int(meta.get("seed", 0)), "epico", "planeta")
	if profile.data.identidade.has("raio_m") and not ws.can_resize() and not is_equal_approx(float(profile.data.identidade.raio_m), ws.planet.spec.radius()):
		profile.data.identidade.erase("raio_m")
		_say("O tamanho não foi trocado: este mundo já tem coisas feitas (terreno, lugares ou posições).", true)
	var err := ws.set_profile(profile)
	if err != OK:
		_say("Não deu para salvar (erro %d)." % err, true)
		return false
	meta = WorldStore.open(uid, ROOT).meta.duplicate(true)
	_dirty = false
	_say("Mundo salvo. Entre pelo Meu Universo para andar nele; o que você já fez à mão continua lá.")
	_update_status()
	return true


## Guarda o perfil atual na sua biblioteca de perfis (aparece na lista de perfis iniciais).
func keep_profile() -> bool:
	var nome := str(profile.data.get("nome", "")).strip_edges()
	if nome.is_empty() or nome == "Padrão":
		_say("Dê um nome ao perfil antes de guardar.", true)
		return false
	var id := "meu_" + nome.to_lower().replace(" ", "_").validate_filename()
	var r := AtomicFile.read_plain_json(USER_PROFILES)
	var all: Dictionary = r.data if r.ok and typeof(r.data) == TYPE_DICTIONARY else {}
	if typeof(all.get("mundos")) != TYPE_DICTIONARY:
		all["mundos"] = {}
	if typeof(all.mundos.get("perfis")) != TYPE_DICTIONARY:
		all.mundos["perfis"] = {}
	var d := profile.to_dict()
	d.erase("id")
	(d.identidade as Dictionary).erase("raio_m")
	d["descricao"] = "Perfil seu."
	all.mundos.perfis[id] = d
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(USER_PROFILES.get_base_dir()))
	if AtomicFile.write_plain_json(USER_PROFILES, all) != OK:
		_say("Não deu para guardar o perfil.", true)
		return false
	ProcLibrary.shared().load_all()
	profile.data.id = id
	_say("Perfil \"%s\" guardado. Ele aparece na lista de perfis de qualquer universo. O arquivo é %s." % [nome, ProjectSettings.globalize_path(USER_PROFILES)])
	_refresh.call_deferred()
	return true


## Apaga um perfil seu da biblioteca (os que vêm com a FORJA não saem).
func drop_profile(id: String) -> void:
	var r := AtomicFile.read_plain_json(USER_PROFILES)
	if not r.ok or typeof(r.data) != TYPE_DICTIONARY or not (r.data.get("mundos", {}).get("perfis", {}) as Dictionary).has(id):
		_say("Só dá para apagar perfis seus.", true)
		return
	(r.data.mundos.perfis as Dictionary).erase(id)
	AtomicFile.write_plain_json(USER_PROFILES, r.data)
	ProcLibrary.shared().load_all()
	_say("Perfil apagado da sua lista (os mundos que já usam continuam como estão).")
	_refresh.call_deferred()


func _say(text: String, warn: bool = false) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", Style.WARN if warn else Style.TEXT_DIM)


func _update_status() -> void:
	if _dirty_label != null:
		_dirty_label.text = "● não salvo" if _dirty else ""


# ------------------------------------------------------------------ prévia

func _process(dt: float) -> void:
	if _pending > 0.0:
		_pending -= dt
		if _pending <= 0.0:
			_redraw_now()


func _redraw_now() -> void:
	_pending = 0.0
	if not is_planet():
		_caption.text = "Mundo plano antigo: sem prévia."
		return
	terrain = WorldPreview.terrain_for(meta, _effective())
	var c := WorldPreview.sample_center(terrain, meta, sample_k)
	_world_tex.texture = ImageTexture.create_from_image(WorldPreview.world_map(terrain, 200, 100))
	# As regiões têm centenas de km: a vista delas abre a janela 20 vezes (sem os pontos dos lugares).
	var km := SAMPLE_KM * (20.0 if view == "regioes" else (0.1 if view == "pontos" else 1.0))
	if view == "qualidade" and not quality.is_empty():
		km = QUALIDADE_KM
		_sample_tex.texture = ImageTexture.create_from_image(WorldPreview.quality_map(terrain, _q_center, km, 110, quality.achados))
	else:
		_sample_tex.texture = ImageTexture.create_from_image(WorldPreview.sample_map(terrain, c, km, 110, view))
	stats = WorldPreview.sample_stats(terrain, c, SAMPLE_KM)
	stats["pontos"] = WorldPreview.points_stats(terrain, c, 6.0)
	_caption.text = "%s de %d km: %s" % ["Vista" if view == "regioes" else "Amostra", int(km), str(stats.onde)]
	_fill_right()


## O perfil como ele vai valer neste mundo: num mundo já pisado, a geografia fica a de antes.
func _effective() -> WorldProfile:
	if _can_resize:
		return profile
	var p := WorldProfile.new(profile.to_dict())
	var old := WorldProfile.from_meta(meta)
	for k in WorldStore.GEOGRAFIA:
		if old.data.identidade.has(k):
			p.data.identidade[k] = old.data.identidade[k]
		else:
			p.data.identidade.erase(k)
	return p


## Analisa a qualidade do mundo SALVO em volta da amostra (seção 22).
func analyze_quality() -> void:
	if not is_planet():
		_say("A análise vale para mundos no formato planeta.", true)
		return
	if _dirty:
		_say("Salve no mundo antes de analisar: a análise olha o mundo como ele está gravado.", true)
		return
	var ws := WorldStore.open(uid, ROOT, int(meta.get("seed", 0)), "epico", "planeta")
	var wq := WorldQuality.new(ws)
	_q_center = WorldPreview.sample_center(ws.planet, meta, sample_k)
	quality = wq.analyze(_q_center, QUALIDADE_KM)
	view = "qualidade"
	_say("Análise de %d × %d km pronta em %.1f s: %d achado(s)." % [int(QUALIDADE_KM), int(QUALIDADE_KM), float(quality.ms) / 1000.0, (quality.achados as Array).size()])
	_redraw_now()


## Correção automática de um achado (grava no mundo) e nova análise.
func fix_issue(i: int) -> void:
	if quality.is_empty() or i >= (quality.achados as Array).size():
		return
	var ws := WorldStore.open(uid, ROOT)
	var msg := WorldQuality.new(ws).fix(quality.achados[i])
	analyze_quality()
	_say(msg if not msg.is_empty() else "Não deu para corrigir sozinho.", msg.is_empty())


## "É de propósito": esse tipo de achado não aparece mais naquela área.
func mark_issue(i: int) -> void:
	if quality.is_empty() or i >= (quality.achados as Array).size():
		return
	var ws := WorldStore.open(uid, ROOT)
	WorldQuality.new(ws).mark_intentional(quality.achados[i])
	analyze_quality()
	_say("Marcado como de propósito.")


func next_sample() -> void:
	sample_k += 1
	_redraw_now()


func set_view(v: String) -> void:
	view = v
	_redraw_now()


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
	lv.add_child(Style.label("FORJA DE MUNDOS", 12, Style.TEXT_DIM))
	h.add_child(lv)
	var sp := Control.new()
	sp.custom_minimum_size.x = 12
	h.add_child(sp)
	_pick = OptionButton.new()
	_pick.custom_minimum_size.x = 250
	_pick.tooltip_text = "De qual universo é o mundo."
	for u in Forja.registry.list("universo"):
		_pick_ids.append(str(u.id))
		_pick.add_item(str(u.get("nome", u.id)))
	_pick.item_selected.connect(func(i: int) -> void: load_universe(str(_pick_ids[i])))
	h.add_child(_pick)
	h.add_child(ForgeCommon.mode_selector(func() -> void: _refresh()))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(fill)
	_dirty_label = Style.label("", 13, Style.WARN)
	h.add_child(_dirty_label)
	h.add_child(Style.accent_button("Salvar no mundo", save, 40))
	h.add_child(Style.button("Guardar como perfil", keep_profile, 40))
	h.add_child(Style.button("?", func() -> void: HelpCenter.open(self, "forja_mundos"), 40))
	ForgeCommon.back_button(h)
	h.add_child(Style.button("✕", func(): Forja.goto(MENU), 40))


func _build_center() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 432
	v.offset_right = -362
	v.offset_top = 72
	v.offset_bottom = -16
	v.add_theme_constant_override("separation", 6)
	ui.add_child(v)
	v.add_child(Style.label("O MUNDO INTEIRO", 12, Style.ACCENT_2))
	_world_tex = TextureRect.new()
	_world_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_world_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_world_tex.custom_minimum_size = Vector2(0, 205)
	v.add_child(_world_tex)
	var hb := HBoxContainer.new()
	_caption = Style.label("", 12, Style.ACCENT_2)
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption.clip_text = true
	hb.add_child(_caption)
	hb.add_child(Style.button("Outra amostra ↻", next_sample, 28))
	v.add_child(hb)
	_sample_tex = TextureRect.new()
	_sample_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sample_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sample_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sample_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_sample_tex)
	_status = ForgeCommon.status_label()
	_status.custom_minimum_size.y = 36
	v.add_child(_status)


func _level_picker(current: float, on_pick: Callable, levels: Array = []) -> OptionButton:
	var lv: Array = levels if not levels.is_empty() else WorldProfile.levels()
	var ob := OptionButton.new()
	var best := 0
	var bd := INF
	for i in lv.size():
		ob.add_item(str(lv[i].rotulo))
		if absf(float(lv[i].fator) - current) < bd:
			bd = absf(float(lv[i].fator) - current)
			best = i
	ob.select(best)
	ob.item_selected.connect(func(i: int) -> void: on_pick.call(float(lv[i].fator)))
	return ob


func _refresh() -> void:
	for c in left.get_children():
		c.queue_free()
	if _pick != null and uid in _pick_ids:
		_pick.select(_pick_ids.find(uid))
	_update_status()
	var cfg := WorldProfile.cfg()
	if not is_planet():
		var w := ForgeCommon.status_label()
		w.text = "Este universo usa o mundo plano antigo. Ele continua funcionando como sempre; a Forja de Mundos vale para mundos no formato planeta."
		left.add_child(w)
		return
	ForgeCommon.section(left, "Perfil inicial")
	var pre := OptionButton.new()
	var pres := WorldProfile.presets()
	var sel := 0
	for i in pres.size():
		pre.add_item(str(pres[i].nome))
		if str(pres[i].id) == str(profile.data.get("id", "padrao")):
			sel = i
	pre.select(sel)
	pre.item_selected.connect(func(i: int) -> void: use_preset(str(pres[i].id)))
	ForgeCommon.row(left, "Começar de", pre)
	var desc := ForgeCommon.status_label()
	desc.text = str(pres[sel].descricao)
	left.add_child(desc)
	if str(pres[sel].id).begins_with("meu_"):
		left.add_child(Style.button("Apagar este perfil da minha lista", func() -> void: drop_profile(str(pres[sel].id)), 26))
	var name_le := LineEdit.new()
	name_le.text = str(profile.data.get("nome", ""))
	name_le.text_changed.connect(func(t: String) -> void:
		profile.data.nome = t
		_dirty = true
		_update_status())
	ForgeCommon.row(left, "Nome do perfil", name_le)
	ForgeCommon.section(left, "O mundo")
	var sizes: Array = cfg.get("tamanhos", [])
	var size_ob := OptionButton.new()
	var cur_r := float(profile.data.identidade.get("raio_m", meta.get("planeta", {}).get("raio_m", PlanetSpec.JUPITER_RAIO_M)))
	for i in sizes.size():
		size_ob.add_item(str(sizes[i].rotulo))
		if is_equal_approx(float(sizes[i].raio_m), cur_r):
			size_ob.select(i)
	size_ob.disabled = not _can_resize
	size_ob.tooltip_text = "O tamanho só troca enquanto o mundo está intocado (sem terreno alterado, lugares ancorados ou posições salvas)." if not _can_resize else "O tamanho do planeta."
	size_ob.item_selected.connect(func(i: int) -> void:
		profile.set_ident("raio_m", float(sizes[i].raio_m))
		_change())
	ForgeCommon.row(left, "Tamanho", size_ob)
	var simple: Dictionary = cfg.get("simples", {})
	for k in simple:
		var ob := _level_picker(profile.simple(k), func(f: float) -> void:
			profile.set_simple(k, f)
			_change(advanced()))
		ob.tooltip_text = str(simple[k].ajuda)
		ForgeCommon.row(left, str(simple[k].rotulo), ob)
	var rel := _level_picker(float(profile.ident("relevo")), func(f: float) -> void:
		profile.set_ident("relevo", f)
		_change(), cfg.get("relevo", []))
	rel.tooltip_text = "Quanto o terreno sobe e desce."
	rel.disabled = not _can_resize
	ForgeCommon.row(left, "Verticalidade", rel)
	var var_cb := CheckBox.new()
	var_cb.text = "Regiões com caráter próprio"
	var_cb.tooltip_text = "Cada região vira coração povoado, fronteira, terra selvagem, ermo ou terra de ruínas, e isso muda o que nasce nela."
	var_cb.button_pressed = profile.varied()
	var_cb.toggled.connect(func(on: bool) -> void:
		profile.data.regioes_variadas = on
		_change())
	left.add_child(var_cb)
	if not _can_resize:
		var lock := ForgeCommon.status_label()
		lock.text = "Este mundo já foi pisado (tem lugares, posições ou terreno seu): tamanho, verticalidade e mar ficam como estão, para nada sair do lugar. Densidades, clima e cores trocam à vontade. Um universo novo aceita tudo."
		lock.add_theme_color_override("font_color", Style.WARN)
		left.add_child(lock)
	var note := ForgeCommon.status_label()
	note.text = "Atividade já fica guardada, mas só passa a valer com os acontecimentos do mundo (fatia 6)."
	left.add_child(note)
	if advanced():
		ForgeCommon.section(left, "Cada categoria (× o modo simples)")
		var cats: Dictionary = cfg.get("categorias", {})
		for c in cats:
			var sl := ForgeCommon.slider(0.0, WorldProfile.MAX_FATOR, 0.05, float(profile.data.densidade.get(c, 1.0)), func(x: float) -> void:
				profile.set_density(c, x)
				_change())
			sl.tooltip_text = str(cats[c].ajuda)
			ForgeCommon.row(left, str(cats[c].rotulo) + (" *" if c in (cfg.get("sem_efeito", []) as Array) else ""), sl)
		var star := ForgeCommon.status_label()
		star.text = "* ainda sem efeito no jogo."
		left.add_child(star)
		ForgeCommon.section(left, "Clima e cores")
		ForgeCommon.row(left, "Temperatura média (°C)", ForgeCommon.slider(-30.0, 40.0, 1.0, float(profile.ident("temperatura_media_c")), func(x: float) -> void:
			profile.set_ident("temperatura_media_c", x)
			_change()))
		ForgeCommon.row(left, "Umidade (− seco, + úmido)", ForgeCommon.slider(-0.4, 0.4, 0.02, float(profile.ident("umidade")), func(x: float) -> void:
			profile.set_ident("umidade", x)
			_change()))
		ForgeCommon.row(left, "Mar (parte do mundo)", ForgeCommon.slider(0.05, 0.9, 0.01, float(profile.ident("oceanos")), func(x: float) -> void:
			profile.set_ident("oceanos", x)
			_change()))
		ForgeCommon.row(left, "Gravidade (m/s²)", ForgeCommon.slider(1.0, 25.0, 0.1, float(profile.ident("gravidade")), func(x: float) -> void:
			profile.set_ident("gravidade", x)
			_change()))
		for pair in [["cor_vegetacao", "Cor da vegetação", "#4a7a34"], ["cor_chao", "Cor do chão nu", "#8a8272"]]:
			var hb := HBoxContainer.new()
			var cur_c := str(profile.ident(pair[0]))
			hb.add_child(ForgeCommon.color_button(Color(cur_c) if cur_c.is_valid_html_color() else Color(pair[2]), func(c: Color) -> void:
				profile.set_ident(pair[0], c.to_html(false))
				_change()))
			hb.add_child(Style.button("natural", func() -> void:
				profile.set_ident(pair[0], "")
				_change(true), 26))
			ForgeCommon.row(left, str(pair[1]), hb)
	if HelpIndex.mode() == "especialista":
		ForgeCommon.section(left, "JSON do perfil (exportar e importar)")
		var te := TextEdit.new()
		te.custom_minimum_size.y = 200
		te.text = JSON.stringify(profile.to_dict(), "\t")
		left.add_child(te)
		left.add_child(Style.button("Aplicar o JSON", func() -> void:
			var parsed: Variant = JSON.parse_string(te.text)
			if typeof(parsed) != TYPE_DICTIONARY:
				_say("O JSON não é um perfil válido (precisa ser um objeto).", true)
				return
			profile = WorldProfile.new(parsed)
			_change(true), 28))
	_fill_right()


func _fill_right() -> void:
	if right == null:
		return
	for c in right.get_children():
		c.queue_free()
	if not is_planet() or stats.is_empty():
		return
	if advanced():
		ForgeCommon.section(right, "Vista da amostra")
		var vb := OptionButton.new()
		for i in WorldPreview.VIEWS.size():
			vb.add_item(str(WorldPreview.VIEWS[i][1]))
			if str(WorldPreview.VIEWS[i][0]) == view:
				vb.select(i)
		vb.item_selected.connect(func(i: int) -> void: set_view(str(WorldPreview.VIEWS[i][0])))
		right.add_child(vb)
	if advanced():
		ForgeCommon.section(right, "Qualidade do mundo")
		right.add_child(Style.button("Analisar %d km em volta da amostra" % int(QUALIDADE_KM), analyze_quality, 28))
		if not quality.is_empty():
			var sm: Dictionary = quality.resumo
			_line("Nada a apontar." if sm.is_empty() else ", ".join(sm.keys().map(func(k: String) -> String: return "%s: %d" % [WorldQuality.label(k), int(sm[k])])))
			var list: Array = quality.achados
			for i in mini(list.size(), 8):
				var it: Dictionary = list[i]
				var l := Style.label("• %s — %s" % [str(it.rotulo), str(it.texto)], 12, Style.WARN if str(it.gravidade) == "alta" else Style.TEXT)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = 100
				l.tooltip_text = "%s\n%s" % [str(it.dica), str(it.onde)]
				right.add_child(l)
				var hb := HBoxContainer.new()
				if it.has("corrigir"):
					var idx := i
					hb.add_child(Style.button("Corrigir", func() -> void: fix_issue(idx), 24))
				var idx2 := i
				hb.add_child(Style.button("É de propósito", func() -> void: mark_issue(idx2), 24))
				right.add_child(hb)
			if list.size() > 8:
				_line("… e mais %d (corrija ou marque os de cima para ver os outros)." % (list.size() - 8))
	ForgeCommon.section(right, "Onde é a amostra")
	_line("%s — %s" % [str(stats.continente.nome), str(stats.continente.indole_rotulo)])
	_line("%s — %s" % [str(stats.regiao.nome), str(stats.regiao.carater_rotulo)] if profile.varied() else str(stats.regiao.nome))
	_line(str(stats.subregiao.nome) + ((" — " + str(stats.subregiao.feicao_rotulo)) if profile.varied() and not str(stats.subregiao.feicao_rotulo).is_empty() else ""))
	ForgeCommon.section(right, "O que há nela")
	var tp: Dictionary = stats.tipos
	_line("%d lugar(es) habitado(s): %d aldeia(s), %d vila(s), %d cidade(s), %d metrópole(s)" % [int(stats.lugares), int(tp.aldeia), int(tp.vila), int(tp.cidade), int(tp.metropole)])
	_line("Gente: %s" % PlanetSpec._thousands(int(stats.gente)))
	var bi: Dictionary = stats.biomas
	var keys: Array = bi.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(bi[a]) > int(bi[b]))
	var total := 0
	for k in keys:
		total += int(bi[k])
	_line("Biomas: " + ", ".join(keys.slice(0, 4).map(func(k: String) -> String: return "%s %d%%" % [str(WorldPreview.BIOMA_ROTULO.get(k, k)), int(round(100.0 * float(bi[k]) / float(total)))])))
	_line("Vegetação aqui: ×%s" % String.num(float(stats.vegetacao_media), 2))
	if int(stats.lugares) == 0:
		_line("Nenhum lugar habitado nesta amostra: vazio de propósito (construções em \"%s\" ou região sem gente)." % str(WorldProfile.levels().filter(func(l: Dictionary) -> bool: return str(l.id) == WorldProfile.level_of(profile.density("construcoes")))[0].rotulo).to_lower())
	if stats.has("pontos"):
		ForgeCommon.section(right, "Para achar (em 6 km)")
		var ps: Dictionary = stats.pontos
		_line("%d pequenos, %d médios, %d grandes, %d extraordinários" % [int(ps.escalas.pequeno), int(ps.escalas.medio), int(ps.escalas.grande), int(ps.escalas.extraordinario)])
		var tk: Array = (ps.tipos as Dictionary).keys()
		tk.sort_custom(func(a: String, b: String) -> bool: return int(ps.tipos[a]) > int(ps.tipos[b]))
		if not tk.is_empty():
			_line(", ".join(tk.slice(0, 6).map(func(k: String) -> String: return "%s ×%d" % [k, int(ps.tipos[k])])))
		var rt: Dictionary = ps.ritmo
		_line("A pé, algo novo a cada: %s (pequeno), %s (médio), %s (importante)" % [_secs(float(rt.pequeno)), _secs(float(rt.medio)), _secs(float(rt.grande))])
	if not (stats.nomes as Array).is_empty():
		ForgeCommon.section(right, "Lugares mais perto")
		for n in stats.nomes:
			_line(str(n))
	if profile.varied() and (stats.regioes as Dictionary).size() > 1:
		ForgeCommon.section(right, "Regiões na amostra")
		for rn in stats.regioes:
			_line("%s — %s" % [rn, str(stats.regioes[rn])])
	ForgeCommon.section(right, "Perfil")
	_line(profile.summary())


func _secs(s: float) -> String:
	if s < 0.0:
		return "nada em 8 km"
	return "%d s" % int(round(s)) if s < 90.0 else "%.1f min" % (s / 60.0)


func _line(text: String) -> void:
	var l := Style.label(text, 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	right.add_child(l)
