extends Node3D
## Tela inicial: JOGAR (experiências prontas, geradas por seed) separado de CRIAR (Forjas).
## Começar a brincar em menos de um minuto: "Batalha épica" e "Laboratório" já vêm prontos.

const ARENA := "res://scenes/arena.tscn"

var ui: Control
var right: PanelContainer
var right_box: VBoxContainer
var preview_actor: ActorVisual
var stage: CreationStage
var _cam: Camera3D
var _t := 0.0
var _section := "jogar"
var _mode := "batalha"
var _opts := {"fonte": "mistura", "escala": "super", "dificuldade": "justa", "leis": false, "aliados": 0, "heroi_id": "", "ondas": 10}
var _seed_text := ""
var _preview: Dictionary = {}
var _preview_box: VBoxContainer
var _gen: EncounterGenerator


func _ready() -> void:
	_gen = EncounterGenerator.new(Forja.registry)
	_seed_text = str(randi() % 1000000)
	var last: Dictionary = Forja.session.get("jogar_opcoes", {})
	_opts.merge(last, true)
	_build_stage()
	_build_ui()
	_show_section("inicio")


# ------------------------------------------------------------------ palco 3D

func _build_stage() -> void:
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_cam.position = Vector3(0.42, 1.75, 6.6)
	_cam.look_at(Vector3(0.42, 1.3, 0))
	# Computador mais fraco: fundo estático no lugar da cena 3D (Configurações → Menu em 3D).
	if not bool(Forja.settings.get("menu_3d", true)):
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Style.BG
		var we := WorldEnvironment.new()
		we.environment = env
		add_child(we)
		return
	stage = CreationStage.new()
	add_child(stage)
	stage.build(str(Forja.settings.get("cenario_menu", "camara_cosmica")))
	preview_actor = stage.actor
	var hero_id := str(Forja.session.get("heroi_vitrine", "base:entidade.jhon_black"))
	var hd := Forja.registry.get_def(hero_id)
	if hd.is_empty():
		hd = Forja.registry.get_def("base:entidade.jhon_black")
	stage.show_creation(hd, Forja.registry)


## Cena do menu parada quando a janela não está em foco (não gasta à toa).
func _notification(what: int) -> void:
	if stage == null:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stage.set_paused(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		stage.set_paused(false)


# ------------------------------------------------------------------ interface

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.theme = Style.theme()
	layer.add_child(ui)
	# --- barra superior (referência 01)
	var top := Panel.new()
	top.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#3a1620"), 1, 0, 0))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 66
	ui.add_child(top)
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 22
	bar.offset_right = -18
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	bar.add_child(GlyphIcon.make("cristal", Style.ACCENT, 46))
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -6)
	logo.alignment = BoxContainer.ALIGNMENT_CENTER
	var lt := Style.title("FORJA", 32)
	lt.add_theme_color_override("font_color", Color("#f3e9f6"))
	logo.add_child(lt)
	logo.add_child(Style.label("Simulador de Universos", 13, Style.TEXT_DIM))
	bar.add_child(logo)
	var sp := Control.new()
	sp.custom_minimum_size.x = 60
	bar.add_child(sp)
	_nav_buttons.clear()
	for item in [["inicio", "Início"], ["jogar", "Jogar"], ["criar", "Criar"], ["testes", "Testes"], ["biblioteca", "Biblioteca"], ["aprender", "Aprender"]]:
		var b := Style.button(item[1], _show_section.bind(item[0]), 42)
		b.custom_minimum_size.x = 118
		b.add_theme_font_size_override("font_size", 17)
		_nav_buttons[item[0]] = b
		bar.add_child(b)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(fill)
	var help := Style.button("?", func() -> void: HelpCenter.open(self, "menu"), 40)
	help.custom_minimum_size.x = 42
	help.tooltip_text = "Como jogar"
	bar.add_child(help)
	var upd := Style.button("⟳", _show_updates, 40)
	upd.custom_minimum_size.x = 42
	upd.tooltip_text = "Atualizar a FORJA pelo GitHub"
	bar.add_child(upd)
	var cfg := Style.button("⚙", _show_section.bind("config"), 40)
	cfg.custom_minimum_size.x = 42
	cfg.tooltip_text = "Configurações"
	bar.add_child(cfg)
	var quit := Style.button("⏻", func(): get_tree().quit(), 40)
	quit.custom_minimum_size.x = 42
	quit.tooltip_text = "Sair"
	quit.add_theme_color_override("font_color", Style.ACCENT_2)
	bar.add_child(quit)
	# --- cartões à esquerda
	var left := VBoxContainer.new()
	left.position = Vector2(22, 88)
	left.add_theme_constant_override("separation", 10)
	ui.add_child(left)
	_cards.clear()
	for c in [["personagens", "pessoa", "Personagens", "Crie heróis, vilões e criaturas"], ["poderes", "chama", "Poderes", "Crie e edite habilidades e fenômenos"],
			["mundos", "montanha", "Meu Universo", "O planeta, as cidades e quem vive nelas"], ["batalhas", "espadas", "Batalhas", "Confrontos gerados e sobrevivência"],
			["biblioteca", "livro", "Biblioteca", "Salve, organize e reutilize criações"], ["config", "engrenagem", "Configurações", "Ajustes, desempenho e acessibilidade"]]:
		var card := _card(c[1], c[2], c[3])
		card.pressed.connect(_on_card.bind(c[0]))
		card.disabled = false
		_cards[c[0]] = card
		left.add_child(card)
	# --- painel direito
	right = Style.panel(16)
	right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -486
	right.offset_right = -22
	right.offset_top = 88
	right.offset_bottom = -50
	ui.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	right_box = VBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right_box)
	# --- barra de status inferior
	var status := Panel.new()
	status.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12f0"), Color("#2a2030"), 1, 0, 0))
	status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	status.offset_top = -38
	ui.add_child(status)
	var sl := Style.label("   FORJA v%s (Hobby)" % Forja.VERSION, 14, Style.TEXT)
	sl.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	sl.offset_left = 16
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_child(sl)
	var mem := OS.get_memory_info()
	var ram := float(mem.get("physical", 0)) / 1073741824.0
	var gpu := RenderingServer.get_video_adapter_name()
	var sr := Style.label("Godot %s   •   %s   •   RAM: %.0f GB   •   GPU: %s   " % [Engine.get_version_info().string.split("-")[0], OS.get_distribution_name() if not OS.get_distribution_name().is_empty() else OS.get_name(), ram, gpu if not gpu.is_empty() else "?"], 13, Style.TEXT_DIM)
	sr.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	sr.offset_left = -760
	sr.offset_right = -16
	sr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_child(sr)
	if not Forja.registry.load_errors.is_empty() or not Forja.registry.load_notes.is_empty():
		var warn := Style.label("⚠ Biblioteca: %d avisos (veja Biblioteca)" % (Forja.registry.load_errors.size() + Forja.registry.load_notes.size()), 13, Style.WARN)
		warn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		warn.offset_top = -32
		status.add_child(warn)


var _nav_buttons := {}
var _cards := {}


func _card(icon: String, title: String, sub: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(380, 78)
	b.add_theme_stylebox_override("normal", Style.box(Color("#1a1620e8"), Color("#3a3240"), 1, 10, 10))
	b.add_theme_stylebox_override("hover", Style.box(Color("#241c28f0"), Style.ACCENT, 1, 10, 10))
	b.add_theme_stylebox_override("pressed", Style.box(Color("#4a1220f0"), Style.ACCENT_2, 2, 10, 10))
	b.add_theme_stylebox_override("disabled", Style.box(Color("#15121af0"), Color("#2a2530"), 1, 10, 10))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ic := GlyphIcon.make(icon, Style.ACCENT_2, 46)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Style.title(title, 24)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var st := Style.label(sub, 14, Style.TEXT_DIM)
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(st)
	h.add_child(v)
	return b


func _big_button(t: String, sub: String, cb: Callable) -> Button:
	var b := Style.button("", cb, 64)
	b.text = "%s\n%s" % [t, sub]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 16)
	return b


func _on_card(id: String) -> void:
	match id:
		"personagens": Forja.goto("res://scenes/forja_personagem.tscn")
		"poderes": Forja.goto("res://scenes/forja_poderes.tscn")
		"batalhas": _show_section("jogar")
		"mundos":
			_mode = "meu"
			_show_section("jogar")
		"biblioteca": _show_section("biblioteca")
		"config": _show_section("config")


func _show_help() -> void:
	_clear_right()
	right_box.add_child(Style.title("Como jogar", 26))
	for l in ["JOGAR: escolha Batalha épica ou Sobrevivência. Tudo é gerado pela seed e validado antes de começar.",
			"CRIAR: monte personagens e poderes. Tudo fica em user://forja e aparece no Jogar.",
			"Na arena: WASD move, mouse mira, botão esquerdo golpeia ou lança a massa da mão, botão direito usa o verbo ativo.",
			"Segure Q para a roda de verbos. Teclas 1–5 são aplicações favoritas. Roda do mouse muda a intensidade.",
			"F1 mostra todos os controles dentro da arena. F3 mostra o trace do poder."]:
		var lb := Style.label("• " + l, 14)
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_box.add_child(lb)


func _clear_right() -> void:
	for c in right_box.get_children():
		c.queue_free()


func _show_section(s: String) -> void:
	_section = s
	_clear_right()
	for k in _nav_buttons:
		var b: Button = _nav_buttons[k]
		if k == s:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
		else:
			b.remove_theme_stylebox_override("normal")
	match s:
		"inicio": _build_home()
		"jogar": _build_play()
		"testes":
			_mode = "laboratorio"
			_build_play()
		"criar": _build_create()
		"biblioteca": _build_library()
		"aprender": _build_learn()
		"config": _build_config()
		"atualizar": _build_updates()
	_fit_right(right_box)


## Toda tela cabe em 1366×768: no painel da direita, listas e botões não alargam o painel (o texto
## longo é cortado com reticências; o item inteiro aparece ao abrir a lista ou na dica).
func _fit_right(n: Node) -> void:
	for c in n.get_children():
		if c is OptionButton:
			(c as OptionButton).fit_to_longest_item = false
			(c as OptionButton).clip_text = true
			(c as OptionButton).custom_minimum_size.x = maxf((c as OptionButton).custom_minimum_size.x, 120.0)
		elif c is Button:
			(c as Button).clip_text = true
			(c as Button).custom_minimum_size.x = maxf((c as Button).custom_minimum_size.x, minf(160.0, 24.0 + 8.0 * (c as Button).text.length()))
			if (c as Button).tooltip_text.is_empty():
				(c as Button).tooltip_text = (c as Button).text
		elif c is LineEdit:
			(c as LineEdit).custom_minimum_size.x = minf((c as LineEdit).custom_minimum_size.x, 200.0)
		elif c is Label and (c as Label).autowrap_mode == TextServer.AUTOWRAP_OFF and (c as Label).text.length() > 28:
			(c as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			(c as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			(c as Label).custom_minimum_size.x = minf((c as Label).custom_minimum_size.x, 120.0)
		_fit_right(c)


# ------------------------------------------------------------------ ATUALIZAR

var _updater: ForjaUpdater
var _upd_label: Label
var _upd_box: VBoxContainer
var _upd_info: Dictionary = {}


func _show_updates() -> void:
	_show_section("atualizar")
	_check_updates()


func _build_updates() -> void:
	if _updater == null:
		_updater = ForjaUpdater.new()
		add_child(_updater)
		_updater.progress.connect(func(t: String, _f: float) -> void:
			if is_instance_valid(_upd_label):
				_upd_label.text = t)
		_updater.checked.connect(_on_checked)
		_updater.installed.connect(_on_installed)
	right_box.add_child(Style.title("Atualizar", 26))
	var info := Style.label("Versão instalada: %s\nFonte: github.com/%s (branch %s). A FORJA só acessa a internet quando você aperta um botão aqui. Antes de instalar, os arquivos trocados vão para uma cópia de segurança; suas criações (biblioteca, saves, cronologia) não são tocadas." % [Forja.VERSION, ForjaUpdater.REPO, ForjaUpdater.BRANCH], 13, Style.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(info)
	right_box.add_child(Style.accent_button("Procurar atualização", _check_updates))
	_upd_label = Style.label("", 14)
	_upd_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_upd_label)
	_upd_box = VBoxContainer.new()
	right_box.add_child(_upd_box)
	var last := str(Forja.settings.get("ultima_copia_atualizacao", ""))
	if not last.is_empty() and FileAccess.file_exists(last):
		right_box.add_child(Style.button("Desfazer a última atualização", func() -> void:
			var r := ForjaUpdater.restore_backup(ProjectSettings.globalize_path(last), ProjectSettings.globalize_path("res://"))
			_upd_label.text = ("Voltei %d arquivo(s) e removi %d. Reinicie para valer." % [r.restaurados, r.removidos]) if r.ok else str(r.erro)
			if r.ok:
				Forja.settings.erase("ultima_copia_atualizacao")
				Forja.save_settings()
				_restart_button(), 34))
	if not ForjaUpdater.can_self_update():
		_upd_label.text = "Esta cópia é um executável exportado: atualize baixando de novo. O botão funciona rodando a partir da pasta do projeto."


func _check_updates() -> void:
	if _updater == null or not is_instance_valid(_upd_label):
		return
	for c in _upd_box.get_children():
		c.queue_free()
	_updater.check()


func _on_checked(info: Dictionary) -> void:
	_upd_info = info
	if not is_instance_valid(_upd_box):
		return
	for c in _upd_box.get_children():
		c.queue_free()
	if not info.ok:
		_upd_label.text = "Não deu: %s" % info.erro
		return
	var notes: Array = info.get("notas", [])
	_upd_label.text = ("Nova versão disponível: %s (você tem %s)." if info.nova else "Você já está na versão mais nova (%s). Pode reinstalar se quiser (%s instalada).") % [info.remota, info.local]
	for n in notes.slice(0, 8):
		var l := Style.label("• " + str(n), 13, Style.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_upd_box.add_child(l)
	if ForjaUpdater.can_self_update():
		_upd_box.add_child(Style.accent_button(("Baixar e instalar %s" if info.nova else "Reinstalar %s") % info.remota, func() -> void: _updater.download_and_install(str(info.remota))))


func _on_installed(r: Dictionary) -> void:
	if not is_instance_valid(_upd_label):
		return
	for c in _upd_box.get_children():
		c.queue_free()
	if not r.ok:
		_upd_label.text = "Não instalou: %s" % r.erro
		return
	var extra := ""
	if int(r.get("apagados", 0)) > 0:
		extra += " %d arquivo(s) que saíram da FORJA foram apagados (estão na cópia de segurança)." % int(r.apagados)
	if not (r.get("mantidos", []) as Array).is_empty():
		extra += " %d arquivo(s) antigos foram mantidos porque estavam diferentes do que a FORJA instalou." % (r.mantidos as Array).size()
	_upd_label.text = "Instalada a versão %s: %d arquivo(s), %d novo(s).%s Cópia de segurança guardada. Reinicie para usar a versão nova (a FORJA reimporta os arquivos e abre de novo — pode levar um minuto)." % [r.versao, r.escritos, r.novos, extra]
	_restart_button()


func _restart_button() -> void:
	_upd_box.add_child(Style.accent_button("Reiniciar agora", func() -> void:
		_upd_label.text = "Reimportando e reiniciando…"
		await get_tree().process_frame
		await get_tree().process_frame
		_updater.restart()))


# ------------------------------------------------------------------ INÍCIO

func _build_home() -> void:
	var reg := Forja.registry
	var n_ent := 0
	var n_mine := 0
	for d in reg.list("entidade"):
		if not "objeto" in d.get("tags", []) and not "alvo" in d.get("tags", []):
			n_ent += 1
			if not reg.is_demo(str(d.id)):
				n_mine += 1
	var head := HBoxContainer.new()
	head.add_child(GlyphIcon.make("livro", Style.TEXT, 26))
	head.add_child(Style.title("Projeto Atual", 22))
	right_box.add_child(head)
	var card := HBoxContainer.new()
	card.add_theme_constant_override("separation", 14)
	var thumb := ColorRect.new()
	thumb.color = Color("#4f93dc")
	thumb.custom_minimum_size = Vector2(170, 104)
	var mtn := GlyphIcon.make("montanha", Color("#5d7a3e"), 96)
	mtn.position = Vector2(36, 8)
	thumb.add_child(mtn)
	card.add_child(thumb)
	var info := VBoxContainer.new()
	var uni := reg.get_raw(str(Forja.settings.get("universo_principal", "base:universo.exemplos")))
	if uni.is_empty():
		uni = reg.get_raw("base:universo.exemplos")
	info.add_child(Style.title(str(uni.get("nome", "Universo")), 20))
	info.add_child(Style.label("%d personagens seus • %d exemplos" % [n_mine, n_ent - n_mine], 14))
	info.add_child(Style.label("%d poderes" % reg.list("poder").size(), 14))
	info.add_child(Style.label("%d verbos (grafos)" % reg.list("grafo").size(), 14))
	info.add_child(Style.label("Arenas: geradas por seed", 14))
	card.add_child(info)
	right_box.add_child(card)
	var last: Dictionary = Forja.session.get("ultimo", {})
	var cont := Style.accent_button("▶  Continuar última sessão", func(): Forja.goto(ARENA, last.get("nav", {})))
	cont.disabled = last.is_empty()
	right_box.add_child(cont)
	right_box.add_child(Style.accent_button("✎  Nova história — da ideia ao capítulo filmado", func(): Forja.goto("res://scenes/nova_historia.tscn", {})))
	# Rascunho salvo (NH-05): continua de onde parou.
	var hu := str(Forja.settings.get("universo_principal", "base:universo.exemplos"))
	if not Forja.registry.get_def(hu).is_empty():
		var dr := StoryPath.drafts(UniverseSession.open(Forja.registry, hu))
		if not dr.is_empty():
			var d0: Dictionary = dr[0]
			var passo := maxi(0, StoryPath.ETAPAS.find(str(d0.get("etapa", "ideia")))) + 1
			var cb := Style.button("↻  Continuar a história (passo %d de %d%s): %s" % [passo, StoryPath.ETAPAS.size(), ", +%d rascunho(s)" % (dr.size() - 1) if dr.size() > 1 else "", str(d0.get("titulo", "?"))], func():
				Forja.goto("res://scenes/nova_historia.tscn", {"historia": str(d0.id), "etapa": str(d0.get("etapa", "ideia"))}), 38)
			cb.clip_text = true
			right_box.add_child(cb)
	right_box.add_child(Style.button("⚔  Batalha épica agora (seed aleatória)", _quick_battle, 42))
	var sp := Control.new()
	sp.custom_minimum_size.y = 8
	right_box.add_child(sp)
	var head2 := HBoxContainer.new()
	head2.add_child(Style.label("☆", 22, Style.WARN))
	head2.add_child(Style.title("Acesso Rápido", 22))
	right_box.add_child(head2)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	right_box.add_child(grid)
	for q in [["pessoa", "Editor de\nPersonagem", "res://scenes/forja_personagem.tscn", ""], ["chama", "Editor de\nPoderes", "res://scenes/forja_poderes.tscn", ""],
			["montanha", "Editor de\nMundo", "", "Fase 4"], ["arena", "Arena de\nTestes", "lab", ""], ["claquete", "Modo\nDiretor", "", "Fase 6"], ["play", "Simulação\nAutomática", "assistir", ""]]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(138, 104)
		b.add_theme_stylebox_override("normal", Style.box(Color("#2a1018e0") if q[0] in ["pessoa", "chama", "arena"] else Color("#1e1430e0"), Color("#5a1a2a") if q[0] in ["pessoa", "chama", "arena"] else Color("#3a2a5a"), 1, 10, 8))
		b.add_theme_stylebox_override("hover", Style.box(Color("#3a1420f0"), Style.ACCENT_2, 2, 10, 8))
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := GlyphIcon.make(q[0], Style.ACCENT_2 if q[0] in ["pessoa", "chama", "arena"] else Color("#a98bff"), 40)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(icon)
		var lb := Style.label(str(q[1]) + ("\n(%s)" % q[3] if not str(q[3]).is_empty() else ""), 13)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(lb)
		b.add_child(v)
		b.disabled = not str(q[3]).is_empty()
		b.pressed.connect(_quick_access.bind(str(q[2])))
		grid.add_child(b)


func _quick_access(target: String) -> void:
	match target:
		"lab":
			Forja.goto(ARENA, {"modo": "laboratorio", "jogador": "base:entidade.jhon_black", "oponentes": ["base:entidade.vilg_bronze"]})
		"assistir":
			var r := _gen.generate(randi() & 0x7FFFFFFF, {"modo": "batalha", "fonte": "mistura", "aliados": 1, "exemplos": Forja.show_examples()})
			if r.ok:
				Forja.goto(ARENA, {"encontro": r.encontro, "assistir": true})
		"":
			pass
		_:
			Forja.goto(target)


func _quick_battle() -> void:
	var opts := _opts.duplicate(true)
	opts.modo = "batalha"
	opts.exemplos = Forja.show_examples()
	var r := _gen.generate(randi() & 0x7FFFFFFF, opts)
	if r.ok:
		Forja.goto(ARENA, {"encontro": r.encontro})


# ------------------------------------------------------------------ JOGAR

const MODES := [
	["batalha", "Batalha épica", "Confronto gerado: duelo, chefe, bando ou chefe com artefato.", ""],
	["sobrevivencia", "Sobrevivência", "Ondas crescentes geradas por seed. Quanto você aguenta?", ""],
	["laboratorio", "Laboratório", "Arena de teste e demonstração, sem objetivo: seus personagens e todos os exemplos da FORJA. Nada aqui entra no seu universo.", ""],
	["acontecimentos", "Acontecimentos", "Eventos da biblioteca ou gerados: viva, assista ou troque de personagem. As consequências ficam na cronologia.", ""],
	["meu", "Meu Universo", "Um universo só: o planeta, as cidades das regiões, quem vive nelas e o tempo que corre enquanto você anda. Você entra como um personagem do universo — o que ele pega, aprende ou perde fica na história. No mundo: {painel_universo} painel do universo (tempo, regiões, viagens, pôr e criar, drama, técnicas), {mapa} mapa (clique e vá), {cronica} crônica daqui, {descansar} descansar, {pegar} pegar ou pedir a quem está perto. Salva sozinho.", ""],
	["campanha", "Campanha procedural", "Conflitos e capítulos encadeados.", "Fase 6"],
	["universo", "Universo aleatório", "Leis, povos e história gerados do zero.", "Fase 6"],
]


## Troca {ação} pela tecla de agora (se o jogador trocou as teclas, o texto acompanha).
func _keys_text(t: String) -> String:
	var out := t
	for a in Forja.INPUTS:
		out = out.replace("{%s}" % a, Forja.key_of(str(a)))
	return out


func _build_play() -> void:
	right_box.add_child(Style.title("Jogar", 26))
	var modes := GridContainer.new()
	modes.columns = 2
	right_box.add_child(modes)
	for m in MODES:
		var b := Style.button(str(m[1]), func(): _mode = m[0]; _show_section("jogar"), 40)
		b.custom_minimum_size.x = 200
		b.tooltip_text = _keys_text(str(m[2])) + ("\nAinda não implementado — entra na %s do roteiro." % m[3] if not str(m[3]).is_empty() else "")
		b.disabled = not str(m[3]).is_empty()
		if m[0] == _mode:
			b.add_theme_stylebox_override("normal", Style.box(Style.ACCENT_DIM, Style.ACCENT, 2, 8, 10))
		modes.add_child(b)
	var desc := ""
	for m in MODES:
		if m[0] == _mode:
			desc = _keys_text(str(m[2]))
	var desc_l := Style.label(desc, 13, Style.TEXT_DIM)
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(desc_l)
	# Personagem
	var heroes := OptionButton.new()
	heroes.add_item("Herói gerado pela seed")
	heroes.set_item_metadata(0, "")
	var sel := 0
	# O Laboratório é a demonstração: lá os exemplos sempre aparecem. Nos outros modos, só se pedir.
	var pool: Array[Dictionary] = Forja.registry.list("entidade") if _mode == "laboratorio" else Forja.listed("entidade", str(_opts.heroi_id))
	for d in pool:
		var tags: Array = d.get("tags", [])
		if "objeto" in tags or "alvo" in tags or "artefato" in tags:
			continue
		heroes.add_item(Forja.registry.label_with_origin(d))
		heroes.set_item_metadata(heroes.item_count - 1, d.id)
		if d.id == _opts.heroi_id:
			sel = heroes.item_count - 1
	heroes.select(sel)
	heroes.item_selected.connect(func(i): _opts.heroi_id = heroes.get_item_metadata(i); _refresh_preview())
	if _mode == "acontecimentos":
		_build_events()
		return
	if _mode in ["meu", "vivo", "mundo"]:
		_build_my_universe()
		return
	_row("Seu personagem", heroes)
	if _mode == "laboratorio":
		right_box.add_child(Style.label("Oponente do Laboratório:", 13, Style.TEXT_DIM))
		var foes := OptionButton.new()
		for d in Forja.registry.list("entidade"):
			foes.add_item(Forja.registry.label_with_origin(d))
			foes.set_item_metadata(foes.item_count - 1, d.id)
			if d.id == "base:entidade.vilg_bronze":
				foes.select(foes.item_count - 1)
		right_box.add_child(foes)
		right_box.add_child(Style.label("Companhia com vida própria (treina, descansa, pega itens, procura mestre):", 13, Style.TEXT_DIM))
		var mates := OptionButton.new()
		mates.add_item("ninguém")
		mates.set_item_metadata(0, "")
		for d in Forja.registry.list("entidade"):
			if not d.get("vida", {}).is_empty():
				mates.add_item(Forja.registry.label_with_origin(d))
				mates.set_item_metadata(mates.item_count - 1, d.id)
		right_box.add_child(mates)
		right_box.add_child(Style.accent_button("ENTRAR NO LABORATÓRIO", func():
			var hid: String = _opts.heroi_id if not str(_opts.heroi_id).is_empty() else "base:entidade.jhon_black"
			var nav := {"modo": "laboratorio", "jogador": hid, "oponentes": [foes.get_item_metadata(foes.selected)]}
			if not str(mates.get_item_metadata(mates.selected)).is_empty():
				nav.aliados = [mates.get_item_metadata(mates.selected)]
			Forja.goto(ARENA, nav)))
		return
	_row("Fonte dos personagens", _option([["minhas", "Minhas criações"], ["gerado", "Gerado"], ["mistura", "Mistura"]], "fonte"))
	if not Forja.show_examples():
		var nb := Style.label("\"Minhas criações\" usa só o que é seu (autoral, gerado, população). Os exemplos da FORJA entram se você ligar \"Mostrar exemplos\" na Biblioteca.", 12, Style.TEXT_DIM)
		nb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_box.add_child(nb)
	_row("Escala de poder", _option([["humano", "Humano"], ["super", "Super-humano"], ["lendario", "Lendário"], ["cosmico", "Cósmico"]], "escala"))
	_row("Dificuldade", _option([["tranquila", "Tranquila"], ["justa", "Justa"], ["dificil", "Difícil"], ["epica", "Épica"]], "dificuldade"))
	if _mode == "batalha":
		var al := SpinBox.new()
		al.min_value = 0
		al.max_value = 2
		al.value = int(_opts.aliados)
		al.value_changed.connect(func(v): _opts.aliados = int(v); _refresh_preview())
		_row("Aliados gerados", al)
	else:
		var on := SpinBox.new()
		on.min_value = 3
		on.max_value = 30
		on.value = int(_opts.ondas)
		on.value_changed.connect(func(v): _opts.ondas = int(v); _refresh_preview())
		_row("Ondas", on)
	var laws := CheckBox.new()
	laws.text = "Permitir leis alternativas da realidade"
	laws.button_pressed = bool(_opts.leis)
	laws.toggled.connect(func(on): _opts.leis = on; _refresh_preview())
	right_box.add_child(laws)
	var srow := HBoxContainer.new()
	var seed_edit := LineEdit.new()
	seed_edit.text = _seed_text
	seed_edit.placeholder_text = "número ou frase"
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_edit.text_submitted.connect(func(t): _seed_text = t; _refresh_preview())
	seed_edit.focus_exited.connect(func(): if seed_edit.text != _seed_text: _seed_text = seed_edit.text; _refresh_preview())
	srow.add_child(Style.label("Seed", 14, Style.TEXT_DIM))
	srow.add_child(seed_edit)
	srow.add_child(Style.button("🎲", func(): _seed_text = str(randi() % 1000000); seed_edit.text = _seed_text; _refresh_preview(), 34))
	right_box.add_child(srow)
	_preview_box = VBoxContainer.new()
	right_box.add_child(_preview_box)
	_refresh_preview()


## Meu Universo (pedido do criador, 10/12): uma porta só. Escolhe o universo e quem você é (uma
## instância dele, ou alguém da biblioteca que entra agora numa região) e abre SEMPRE no planeta.
func _build_my_universe() -> void:
	var reg := Forja.registry
	var uid := str(Forja.settings.get("universo_principal", "base:universo.exemplos"))
	if reg.get_def(uid).is_empty():
		uid = "base:universo.exemplos"
	var pick := OptionButton.new()
	var uids := []
	for u in reg.list_by_origin("universo"):
		pick.add_item(reg.label_with_origin(u))
		uids.append(str(u.id))
		if str(u.id) == uid:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void:
		Forja.settings["universo_principal"] = str(uids[i])
		Forja.save_settings()
		_show_section("jogar"))
	_row("Universo", pick)
	var nh := HBoxContainer.new()
	var nm := LineEdit.new()
	nm.placeholder_text = "nome de um universo novo (começa vazio)"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nm)
	nh.add_child(Style.button("+ Criar", func() -> void:
		var r := UniverseSession.create_empty(reg, nm.text, "base:universo.exemplos", "Região inicial", "bosque", {"ninhos": "normal"})
		if bool(r.ok):
			Forja.settings["universo_principal"] = str(r.id)
			Forja.save_settings()
		_show_section("jogar"), 32))
	right_box.add_child(nh)
	var s := UniverseSession.open(reg, uid)
	var ids := s.instances().keys().filter(func(x: String) -> bool: return bool(s.instances()[x].get("controlavel", true)) and str(s.instances()[x].get("estado", "ativo")) != "morto")
	var who := OptionButton.new()
	var cur := s.player_iid()
	if not cur.is_empty() and not cur in ids and str(s.instances()[cur].get("estado", "ativo")) != "morto":
		ids.append(cur)                  # quem você encarnou por último (qualquer pessoa viva pode ser encarnada lá dentro)
	who.add_item("Criador (sem corpo) — olhar, mexer e escolher quem encarnar lá dentro")
	for iid in ids:
		who.add_item("%s — %s" % [str(s.instances()[iid].get("def", {}).get("nome", "?")), _where(s, str(iid))])
		if str(iid) == cur:
			who.select(who.item_count - 1)
	if cur.is_empty() and not ids.is_empty() and not s.state.data.has("olhar"):
		who.select(1)                    # primeira vez: entra como alguém (o papel de criador fica a um clique)
	_row("Você é", who)
	var info := Style.label("Dia %d • %d região(ões) • %d personagem(ns) vivendo nele." % [s.day(), s.regions().size(), s.instances().size()], 13, Style.TEXT_DIM)
	right_box.add_child(info)
	var enter := func(iid: String) -> void:
		var r := UniverseWorld.ensure_planet(uid)
		if not bool(r.ok):
			info.text = "Não deu para abrir o planeta: %s" % str(r.get("erro", ""))
			info.add_theme_color_override("font_color", Style.WARN)
			return
		var s2 := UniverseSession.open(reg, uid)
		var left_body := iid.is_empty() and not s2.player_iid().is_empty()
		if left_body:
			var pd := s2.planet_dir(s2.player_iid()) if s2.planet != null else PackedFloat64Array()
			if not pd.is_empty():
				s2.state.data.olhar = {"dir": PlanetMath.to_array(pd)}
		if left_body:
			# Entrar como criador: quem você era volta a viver por conta própria (mesma regra de sair do corpo lá dentro).
			s2.state.data.ultimo_encarnado = s2.player_iid()
			s2.release_instance(s2.player_iid())
		elif not iid.is_empty() and iid != s2.player_iid() and not s2.player_iid().is_empty():
			s2.state.data.ultimo_encarnado = s2.player_iid()
			s2.release_instance(s2.player_iid())
		s2.set_player(iid)
		s2.save()
		Forja.goto(ARENA, {"mundo": {"universo": uid, "inst": iid, "criador": iid.is_empty(), "olhar_novo": left_body}})
	right_box.add_child(Style.accent_button("ENTRAR NO MEU UNIVERSO" if cur.is_empty() else "CONTINUAR NO MEU UNIVERSO", func() -> void:
		enter.call(str(ids[who.selected - 1]) if who.selected > 0 else "")))
	# Trazer alguém da biblioteca para dentro do universo (vira instância numa região).
	right_box.add_child(Style.label("Trazer da biblioteca para o universo (entra numa região e é você quem controla):", 13, Style.TEXT_DIM))
	var defs := OptionButton.new()
	var dids := []
	for d in Forja.listed("entidade", "base:entidade.jhon_black"):
		var tags: Array = d.get("tags", [])
		if "objeto" in tags or "alvo" in tags or "artefato" in tags:
			continue
		defs.add_item(reg.label_with_origin(d))
		dids.append(str(d.id))
	var rg := OptionButton.new()
	var rids := []
	for r in s.regions():
		rg.add_item(str(r.get("nome", r.id)))
		rids.append(str(r.id))
	var bh := HBoxContainer.new()
	defs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(defs)
	bh.add_child(rg)
	right_box.add_child(bh)
	right_box.add_child(Style.button("Pôr no universo e entrar", func() -> void:
		if dids.is_empty():
			return
		var s3 := UniverseSession.open(reg, uid)
		var iid := s3.add_instance(str(dids[defs.selected]), str(rids[rg.selected]))
		if iid.is_empty():
			info.text = "Não deu para pôr no universo."
			return
		s3.save()
		enter.call(iid), 34))
	var keys := Style.label(Forja.key_of("salvar_rapido") + " salva na hora; o universo também salva sozinho a cada 5 minutos e ao fechar o jogo. Esc pausa. A arena de uma região ficou no Laboratório (nada lá muda o universo).", 12, Style.TEXT_DIM)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(keys)
	right_box.add_child(Style.button("Gerenciar o universo (lugares, pôr personagens, estilo, realidades)", func(): Forja.goto("res://scenes/universo.tscn", {}), 32))
	right_box.add_child(Style.button("Mapa planetário (prévia do planeta)", func():
		var sd := 2026
		if WorldStore.exists(uid, "user://forja/universos"):
			sd = int(WorldStore.open(uid, "user://forja/universos").meta.get("seed", 2026))
		Forja.goto("res://scenes/planeta.tscn", {"seed": sd}), 32))


static func _where(s: UniverseSession, iid: String) -> String:
	var rec: Dictionary = s.instances().get(iid, {})
	if iid == s.player_iid():
		return "onde você parou"
	if rec.has("viagem"):
		return "viajando"
	var rid := str(rec.get("regiao", ""))
	return str(s.region(rid).get("nome", rid)) if not rid.is_empty() else "no mundo"


## (Antigo) Mundo Principal com escolha de formato — fica para referência; a porta agora é Meu Universo.
func _build_world_entry(heroes: OptionButton) -> void:
	var uid := str(Forja.settings.get("universo_principal", "base:universo.exemplos"))
	if Forja.registry.get_def(uid).is_empty():
		uid = "base:universo.exemplos"
	_row("Seu personagem", heroes)
	var uname := str(Forja.registry.get_def(uid).get("nome", uid))
	var exists := WorldStore.exists(uid)
	var preset := OptionButton.new()
	var pks: Array = WorldCoords.PRESETS.keys()
	for k in pks:
		preset.add_item(str(WorldCoords.PRESET_ROTULO[k]))
		if str(k) == "epico":
			preset.select(preset.item_count - 1)
	var seed_le := LineEdit.new()
	seed_le.placeholder_text = "seed (vazio = do universo)"
	# Formato (Anexo VI): planeta do tamanho de Júpiter por padrão; o plano continua como opção.
	var fmt := OptionButton.new()
	fmt.add_item("Planeta — tamanho de Júpiter (69.911 km de raio)")
	fmt.add_item("Plano — formato opcional (8 a 262 km de lado)")
	if exists:
		var st := WorldStore.open(uid)
		var desc := "planeta do tamanho de Júpiter" if st.is_planet() else "plano %s" % WorldCoords.PRESET_ROTULO.get(str(st.meta.tamanho), "")
		var info := Style.label("Universo: %s  •  mundo %s, seed %d  •  %d chunk(s) alterado(s)" % [uname, desc, int(st.meta.seed), (st.meta.get("chunks_alterados", []) as Array).size()], 13, Style.TEXT_DIM)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_box.add_child(info)
	else:
		right_box.add_child(Style.label("Universo: %s — o Mundo Principal ainda não existe. Escolha o formato (nada é gerado antes de ser visto)." % uname, 13, Style.TEXT_DIM))
		_row("Formato", fmt)
		_row("Tamanho (plano)", preset)
		_row("Seed", seed_le)
		fmt.item_selected.connect(func(i: int) -> void: preset.disabled = i == 0)
		preset.disabled = true
	right_box.add_child(Style.accent_button("ENTRAR NO MUNDO PRINCIPAL" if exists else "CRIAR E ENTRAR", func():
		var hid: String = _opts.heroi_id if not str(_opts.heroi_id).is_empty() else "base:entidade.jhon_black"
		var mn := {"universo": uid, "jogador": hid}
		if not exists:
			mn.tamanho = str(pks[preset.selected])
			mn.seed = int(seed_le.text) if seed_le.text.strip_edges().is_valid_int() else 0
			mn.formato = "planeta" if fmt.selected == 0 else "plano"
			WorldStore.open(uid, "user://forja/universos", int(mn.seed), str(mn.tamanho), str(mn.formato)).save_meta()
		Forja.goto(ARENA, {"mundo": mn})))
	var keys := Style.label("No mundo: M mapa (no planeta, o globo) • F4 painel de chunks/planetário • F5 salvar posição • Esc pausa (salvar e voltar).", 12, Style.TEXT_DIM)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(keys)
	# Projeto Júpiter: o planeta do tamanho de Júpiter já existe como mapa (a superfície jogável na
	# esfera vem na etapa 3; o mundo plano acima continua funcionando).
	right_box.add_child(Style.button("Mapa planetário — Projeto Júpiter (prévia do planeta)", func():
		var sd := 2026
		if WorldStore.exists(uid, "user://forja/universos"):
			sd = int(WorldStore.open(uid, "user://forja/universos").meta.get("seed", 2026))
		Forja.goto("res://scenes/planeta.tscn", {"seed": sd}), 34))


## Acontecimentos: lista da biblioteca, "Surpreenda-me" e a cronologia do universo.
func _build_events() -> void:
	var hint := Style.label("Escolha um acontecimento. Em \"Viver\" você controla um dos heróis (Tab troca, F2 só assiste).", 13, Style.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(hint)
	var hidden_ev := Forja.registry.list("evento").size() - Forja.listed("evento").size()
	if hidden_ev > 0:
		right_box.add_child(Style.label("%d acontecimento(s) de exemplo escondido(s) — ligue \"Mostrar exemplos\" na Biblioteca para vê-los." % hidden_ev, 12, Style.TEXT_DIM))
	for d in Forja.listed("evento"):
		var info := Style.label("%s — %s" % [Forja.registry.label_with_origin(d), str(d.get("descricao", "")).left(120)], 13)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 100
		right_box.add_child(info)
		var row := HBoxContainer.new()
		var id: String = d.id
		row.add_child(Style.accent_button("Viver", func(): Forja.goto(ARENA, {"evento": id})))
		row.add_child(Style.button("Assistir", func(): Forja.goto(ARENA, {"evento": id, "assistir": true})))
		right_box.add_child(row)
	var gen_row := HBoxContainer.new()
	gen_row.add_child(Style.accent_button("🎲  Surpreenda-me", func():
		var ev := EventGenerator.new(Forja.registry).generate(randi())
		Forja.goto(ARENA, {"evento": ev})))
	gen_row.add_child(Style.button("Salvar um gerado na biblioteca", func():
		var ev2 := EventGenerator.new(Forja.registry).generate(randi())
		ev2.id = ForjaUUID.v4()
		var r := Forja.registry.save_def(ev2)
		_show_section("jogar")
		if not r.ok:
			push_warning(str(r.erro))))
	right_box.add_child(gen_row)
	var surprise := CheckBox.new()
	surprise.text = "Surpresas durante batalhas (F6 na hora)"
	surprise.button_pressed = bool(Forja.settings.get("eventos_surpresa", false))
	surprise.toggled.connect(func(on): Forja.settings["eventos_surpresa"] = on; Forja.save_settings())
	right_box.add_child(surprise)
	# Cronologia persistente do universo de exemplo.
	var st := UniverseState.new(UniverseState.dir_for("base:universo.exemplos").path_join("estado.json")).load_or_new()
	right_box.add_child(Style.title("Cronologia do universo (dia %d)" % int(st.data.dia), 18))
	var chron: Array = st.data.cronologia
	if chron.is_empty():
		right_box.add_child(Style.label("Nada aconteceu ainda. Viva um acontecimento e ele fica registrado aqui.", 13, Style.TEXT_DIM))
	for i in range(chron.size() - 1, maxi(-1, chron.size() - 7), -1):
		var c: Dictionary = chron[i]
		var deaths: Array = c.get("mortes", [])
		right_box.add_child(Style.label("Dia %d — %s: %s%s" % [int(c.get("dia", 0)), c.get("nome", "?"), c.get("desfecho", ""),
			("  (mortes: %s)" % ", ".join(PackedStringArray(deaths.slice(0, 4)))) if not deaths.is_empty() else ""], 13))
	var places := PackedStringArray()
	for p in st.data.locais:
		places.append("%s %d%% destruída" % [p, int(float(st.data.locais[p].get("destruicao", 0.0)) * 100.0)])
	if not places.is_empty():
		right_box.add_child(Style.label("Lugares: " + "  •  ".join(places), 13, Style.TEXT_DIM))
	for s in st.data.agendados:
		var sd := Forja.registry.get_def(str(s.get("evento", "")))
		var due: bool = int(s.get("dia", 0)) <= int(st.data.dia)
		var line := HBoxContainer.new()
		line.add_child(Style.label("%s %s (dia %d)" % ["Chegou o dia:" if due else "A caminho:", sd.get("nome", s.get("evento", "?")), int(s.get("dia", 0))], 13, Style.ACCENT_2))
		if due and not sd.is_empty():
			var sid: String = sd.id
			line.add_child(Style.accent_button("Viver", func():
				st.data.agendados.erase(s)
				st.save()
				Forja.goto(ARENA, {"evento": sid})))
		right_box.add_child(line)
	var adv := Style.button("Passar 7 dias", func():
		st.advance_days(7)
		st.save()
		_show_section("jogar"))
	right_box.add_child(adv)


func _row(label: String, ctl: Control) -> void:
	var h := HBoxContainer.new()
	var l := Style.label(label, 14, Style.TEXT_DIM)
	l.custom_minimum_size.x = 170
	h.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctl)
	right_box.add_child(h)


func _option(items: Array, key: String) -> OptionButton:
	var o := OptionButton.new()
	for i in items.size():
		o.add_item(items[i][1])
		o.set_item_metadata(i, items[i][0])
		if items[i][0] == _opts.get(key):
			o.select(i)
	o.item_selected.connect(func(i): _opts[key] = o.get_item_metadata(i); _refresh_preview())
	return o


func _refresh_preview() -> void:
	if _preview_box == null:
		return
	for c in _preview_box.get_children():
		c.queue_free()
	var opts := _opts.duplicate(true)
	opts.modo = _mode
	opts.exemplos = Forja.show_examples()
	var t0 := Time.get_ticks_msec()
	var r := _gen.generate(EncounterGenerator.seed_from(_seed_text), opts)
	var ms := Time.get_ticks_msec() - t0
	_preview = r
	var p := Style.panel(12)
	p.add_theme_stylebox_override("panel", Style.box(Color("#151219"), Style.ACCENT_DIM, 1, 10, 12))
	_preview_box.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	if not r.ok:
		v.add_child(Style.label("Não foi possível gerar um encontro válido com essa seed:", 14, Style.WARN))
		for prob in r.problemas.slice(0, 3):
			var l := Style.label("• " + prob, 12, Style.TEXT_DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		return
	var e: Dictionary = r.encontro
	v.add_child(Style.title(str(e.titulo), 18))
	var prem := Style.label(str(e.premissa), 13, Style.TEXT)
	prem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(prem)
	v.add_child(Style.label("%s  •  %s  •  %s" % [e.arena.rotulo_bioma, e.dificuldade, e.objetivo.texto], 12, Style.WARN))
	if not e.lei.is_empty():
		v.add_child(Style.label("Lei alternativa: %s — %s" % [e.lei.rotulo, e.lei.descricao], 12, Style.PURPLE.lightened(0.3)))
	var hero: Dictionary = e.jogador.def
	v.add_child(Style.label("Você: %s %s" % [hero.nome, ("— " + str(hero.get("titulo", ""))) if hero.has("titulo") else ""], 13))
	for en in e.inimigos.slice(0, 6):
		var d: Dictionary = en.def
		var pw := ""
		if not d.get("poderes", []).is_empty():
			var p0: Variant = d.poderes[0]
			pw = str(p0.nome) if typeof(p0) == TYPE_DICTIONARY else str(Forja.registry.get_def(str(p0)).get("nome", ""))
		v.add_child(Style.label("• %s, %s%s%s" % [d.nome, d.get("titulo", en.get("papel", "")), ("  [" + pw + "]") if not pw.is_empty() else "", "  (sua criação)" if en.get("origem", "") == "biblioteca" else ""], 13, Style.ACCENT_2.lightened(0.3)))
	if e.modo == "sobrevivencia":
		v.add_child(Style.label("Ondas geradas na hora, cada uma com a própria sub-seed.", 12, Style.TEXT_DIM))
	v.add_child(Style.label("✓ validado em %d tentativa(s), %d ms — arena alcançável, poderes compilam, vitória possível" % [e.tentativas, ms], 11, Style.OK))
	_preview_box.add_child(Style.accent_button("JOGAR", func(): _play()))


func _play() -> void:
	if not _preview.get("ok", false):
		return
	Forja.save_session({"jogar_opcoes": _opts})
	Forja.goto(ARENA, {"encontro": _preview.encontro})


# ------------------------------------------------------------------ CRIAR

const CREATE := [
	["Forja de Personagem", "Identidade, proporções, cores, propriedades e poderes.", "res://scenes/forja_personagem.tscn", ""],
	["Gerador de personagens", "Fichas com passado, desejo, conflito e poder coerente com a origem; família, equipe, vila ou rivais. Você aprova quem entra no universo.", "res://scenes/gerador_personagens.tscn", ""],
	["Forja de Poderes", "Verbos, aplicações, parâmetros e cor — testando na hora.", "res://scenes/forja_poderes.tscn", ""],
	["Forja de Espécies", "Raças e monstros: anatomia (quadrúpede, alado, serpente…), tamanho, tempo de vida, cultura ou ninho — e põe no universo como povoado ou bando.", "res://scenes/forja_especies.tscn", ""],
	["Forja de Mundos", "A identidade do mundo do seu universo: perfil (medieval, selvagem, devastado…), tamanho, densidade de gente, mato, pedras e criaturas, relevo, clima e cores — com mapa e amostra na hora.", "res://scenes/forja_mundos.tscn", ""],
	["Forja de Materiais", "Materiais que reagem: dureza, calor, corte, peso — metal entorta, madeira racha e queima, vidro estilhaça. Crie os seus e teste na bancada.", "res://scenes/forja_materiais.tscn", ""],
	["Regras do universo", "Leis, propriedades padrão e estados (queimando, congelado…).", "res://scenes/regras_universo.tscn", ""],
	["Editor de grafo avançado", "Nós, portas, erros no nó e bancada com trace passo a passo.", "res://scenes/editor_grafo.tscn", ""],
	["Oficina de Evolução", "Como cada personagem muda: curvas com gráfico, potencial, maestria, regras e bancada que simula anos de treino.", "res://scenes/oficina_evolucao.tscn", ""],
	["Oficina de Objetos", "Itens e artefatos: montar com peças, propriedades, uso, poderes, gatilhos e regras — testando no Laboratório.", "res://scenes/oficina_objetos.tscn", ""],
	["Efeitos e som", "Camadas de VFX, curvas e áudio.", "", "Fase 3"],
	["Movimentos e animações", "Poses, golpes e combos.", "", "Fase 3"],
	["Mundo e construção", "Terreno, vilas e blocos.", "", "Fase 4"],
	["Forja de Eventos", "Participantes, etapas, desfechos e consequências; validação e teste na hora.", "res://scenes/forja_eventos.tscn", ""],
	["FORJA Cinema", "Cenas com os seus personagens e poderes de verdade: câmeras, enquadramentos, ações, falas, textos e luz — e exportação de vídeo que abre fora da FORJA.", "res://scenes/cinema.tscn", ""],
	["História e cânone", "Lore, linha do tempo e Diretor.", "", "Fase 6"],
]


func _build_create() -> void:
	right_box.add_child(Style.title("Criar", 26))
	right_box.add_child(Style.label("Tudo que você cria aqui fica em user://forja e pode ser jogado no menu Jogar.", 13, Style.TEXT_DIM))
	for c in CREATE:
		var b := _big_button(c[0] + ("   — %s" % c[3] if not str(c[3]).is_empty() else ""), c[1], func(): Forja.goto(c[2]))
		b.disabled = str(c[2]).is_empty()
		if b.disabled:
			b.tooltip_text = "Ainda não implementado. Entra na %s do roteiro." % c[3]
		right_box.add_child(b)


# ------------------------------------------------------------------ APRENDER (cap. 32, seção 37)

func _build_learn() -> void:
	right_box.add_child(Style.title("Aprender fazendo", 26))
	var intro := Style.label("Tutoriais práticos: cada passo abre a tela certa e se marca sozinho quando você faz de verdade (o que você cria é seu; testes no Laboratório não mudam nada). Um painel acompanha você pelas telas até terminar ou sair.", 13, Style.TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(intro)
	var st := Forja.tutorial_state()
	var n := 0
	for t in TutorialChecks.all():
		n += 1
		var td: Dictionary = t
		var done: bool = str(td.id) in st.get("concluidos", [])
		var active: bool = str(st.get("ativo", "")) == str(td.id)
		var h := HBoxContainer.new()
		var l := Style.label("%d. %s%s" % [n, td.titulo, "   ✓" if done else ("   (em andamento)" if active else "")], 15, Style.OK if done else Style.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(Style.button("Refazer" if done else ("Continuar" if active else "Começar"), func() -> void:
			if not active:
				Forja.tutorial_start(str(td.id))
			var first: Dictionary = (td.get("passos", [{}]) as Array)[int(Forja.tutorial_state().get("passo", 0))] if not (td.get("passos", []) as Array).is_empty() else {}
			if first.has("abrir") and str(first.abrir) != "res://scenes/main_menu.tscn":
				Forja.goto(str(first.abrir), {})
			else:
				_show_section("aprender"), 32))
		right_box.add_child(h)


# ------------------------------------------------------------------ BIBLIOTECA

const TYPE_LABEL := {"entidade": "personagem", "poder": "poder", "item": "objeto", "universo": "universo", "evento": "acontecimento", "estilo_visual": "estilo", "snapshot": "instante", "pacote": "pacote", "cinematica": "cinematográfica"}
const TYPE_COLOR := {"entidade": Color("#FF598C"), "poder": Color("#E5BB69"), "item": Color("#54CDE6"), "universo": Color("#9a7ee0"), "evento": Color("#ffb347"), "estilo_visual": Color("#c8b8ff"), "cinematica": Color("#9a82ff")}
const ORIGIN_HELP := {
	"autoral": "criado ou importado por você (inclui cópias suas de exemplos).",
	"gerado": "proposto pelo gerador e aceito por você.",
	"populacao": "habitante de um mundo, gente comum.",
	"teste": "fixture descartável — \"Remover testes\" leva para a lixeira.",
	"exemplo": "demonstração que vem com a FORJA. Não entra no seu universo sozinho; fica no Laboratório.",
}


## Remove as fixtures de teste do usuário, protegendo o que os saves usam. Devolve o relatório.
static func remove_tests_report() -> String:
	var protect := Forja.registry.ids_in_saves(["user://forja/universos", "user://forja/snapshots"])
	var r := Forja.registry.remove_test_content(protect)
	var lines := ["Removidos (lixeira): %s" % (", ".join(r.removidos) if not r.removidos.is_empty() else "nenhum")]
	for k in r.mantidos:
		lines.append("Ficou %s: %s" % [k.nome, k.motivo])
	return "\n".join(lines)


func _build_library() -> void:
	right_box.add_child(Style.title("Biblioteca", 26))
	var search := LineEdit.new()
	search.placeholder_text = "buscar por nome, descrição ou tag"
	right_box.add_child(search)
	var top := HBoxContainer.new()
	right_box.add_child(top)
	# Filtro por origem (anexo 04.1): o que é seu separado do que é exemplo ou teste.
	var filt := OptionButton.new()
	filt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for f in [["", "Todas as origens"], ["autoral", "Só autoral (seu)"], ["gerado", "Gerado e aceito"], ["populacao", "População"], ["teste", "Teste"], ["exemplo", "Exemplos da FORJA"]]:
		filt.add_item(str(f[1]))
		filt.set_item_metadata(filt.item_count - 1, str(f[0]))
	top.add_child(filt)
	var show := CheckBox.new()
	show.text = "Mostrar exemplos"
	show.button_pressed = Forja.show_examples()
	top.add_child(show)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(0, 330)
	right_box.add_child(list)
	var info := Style.label("", 12, Style.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var counts := Style.label("", 12, Style.TEXT_DIM)
	var fill := func(text: String):
		list.clear()
		var only := str(filt.get_item_metadata(filt.selected))
		var hidden := 0
		for d in Forja.registry.search(text):
			if d.tipo == "grafo":
				continue
			var o := Forja.registry.origem_de(str(d.id))
			if not only.is_empty() and o != only:
				continue
			# Escolher "Teste" ou "Exemplos" no filtro já é pedir para ver.
			if only.is_empty() and not show.button_pressed and o in DefTypes.ORIGENS_DEMONSTRACAO:
				hidden += 1
				continue
			list.add_item("[%s] %s  — %s" % [TYPE_LABEL.get(str(d.tipo), d.tipo), d.nome, DefTypes.origin_label(o)])
			list.set_item_metadata(list.item_count - 1, d.id)
			# Cada tipo com a sua cor (Expansão Gráfica §87); exemplos e testes apagados.
			list.set_item_custom_fg_color(list.item_count - 1, Style.TEXT_DIM if o in DefTypes.ORIGENS_DEMONSTRACAO else TYPE_COLOR.get(str(d.tipo), Style.TEXT))
		counts.text = "%d na lista%s" % [list.item_count, (" • %d exemplo(s)/teste(s) escondido(s) — marque \"Mostrar exemplos\"" % hidden) if hidden > 0 else ""]
	fill.call("")
	search.text_changed.connect(func(t): fill.call(t))
	filt.item_selected.connect(func(_i): fill.call(search.text))
	show.toggled.connect(func(on: bool):
		Forja.settings["mostrar_exemplos"] = on
		Forja.save_settings()
		fill.call(search.text))
	right_box.add_child(counts)
	list.item_selected.connect(func(i):
		var d := Forja.registry.get_raw(str(list.get_item_metadata(i)))
		var refs := Forja.registry.referrers(d.id)
		var o := Forja.registry.origem_de(d.id)
		info.text = "%s\n%s\nOrigem: %s — %s\nid: %s • revisão %s • usado por %d item(ns)" % [d.nome, d.get("descricao", ""), DefTypes.origin_label(o), ORIGIN_HELP.get(o, ""), d.id, d.get("revision", 1), refs.size()])
	right_box.add_child(info)
	var h := HFlowContainer.new()
	right_box.add_child(h)
	h.add_child(Style.button("Abrir no Cinema", func():
		var s := list.get_selected_items()
		if s.is_empty():
			return
		var id := str(list.get_item_metadata(s[0]))
		if str(Forja.registry.get_raw(id).get("tipo", "")) != "cinematica":
			info.text = "Só produções do Cinema abrem lá (escolha uma [cinematográfica])."
			return
		Forja.goto("res://scenes/cinema.tscn", {"cinema": id})))
	h.add_child(Style.button("Duplicar", func():
		var s := list.get_selected_items()
		if s.is_empty():
			return
		var copy := Forja.registry.duplicate_def(str(list.get_item_metadata(s[0])))
		var r := Forja.registry.save_def(copy)
		info.text = "Cópia criada: %s (agora é sua: AUTORAL)" % copy.nome if r.ok else "Erro: %s" % r.erro
		fill.call(search.text)))
	h.add_child(Style.button("Excluir", func():
		var s := list.get_selected_items()
		if s.is_empty():
			return
		var id := str(list.get_item_metadata(s[0]))
		var del := func():
			var r := Forja.registry.delete_def(id)
			if r.ok:
				info.text = "Movido para a lixeira (user://forja/lixeira)."
			elif r.has("referencias"):
				info.text = "Não excluído: usado por %s. Remova as referências primeiro." % ", ".join(PackedStringArray(Array(r.referencias).map(func(x): return Forja.registry.get_raw(x).get("nome", x))))
			else:
				info.text = "Não excluído: %s" % r.erro
			fill.call(search.text)
		if Forja.registry.is_base(id):
			del.call()   # base não sai: a própria biblioteca explica
		elif Forja.registry.origem_de(id) == "teste":
			del.call()
		else:
			Style.confirm(ui, "Excluir \"%s\" (%s)? Vai para a lixeira — dá para recuperar copiando o arquivo de volta." % [Forja.registry.get_raw(id).get("nome", id), DefTypes.origin_label(Forja.registry.origem_de(id))], "Excluir", del)))
	h.add_child(Style.button("Remover testes", func():
		var n := 0
		for d in Forja.registry.search(""):
			if not Forja.registry.is_base(str(d.id)) and Forja.registry.origem_de(str(d.id)) == "teste":
				n += 1
		if n == 0:
			info.text = "Nenhuma definição sua marcada como TESTE. Exemplos da FORJA não são apagados — ficam escondidos (desmarque \"Mostrar exemplos\")."
			return
		Style.confirm(ui, "Mover para a lixeira %d definição(ões) marcadas como TESTE?\nNada AUTORAL, GERADO ou de POPULAÇÃO é tocado. Teste que um universo salvo ou uma criação sua usa fica." % n, "Remover testes", func():
			info.text = remove_tests_report()
			fill.call(search.text))))
	h.add_child(Style.button("Exportar pacote", func():
		var s := list.get_selected_items()
		if s.is_empty():
			return
		var id := str(list.get_item_metadata(s[0]))
		var path := "user://forja/pacotes/%s.forja.json" % Forja.registry.get_raw(id).nome.to_snake_case().validate_filename()
		var r := Forja.registry.export_package(id, path)
		info.text = ("Pacote salvo em %s (%d itens próprios)" % [ProjectSettings.globalize_path(path), r.itens]) if r.ok else "Erro: %s" % r.erro))
	h.add_child(Style.button("Importar pacote", func(): _import_dialog(info, fill, search)))
	h.add_child(Style.button("Abrir pasta", func(): OS.shell_open(ProjectSettings.globalize_path("user://forja"))))
	for e in Forja.registry.load_errors + Forja.registry.load_notes:
		var l := Style.label("⚠ " + e, 12, Style.WARN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right_box.add_child(l)


func _import_dialog(info: Label, fill: Callable, search: LineEdit) -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.json ; Pacote FORJA"])
	fd.size = Vector2i(800, 520)
	ui.add_child(fd)
	fd.file_selected.connect(func(path):
		var r := Forja.registry.import_package(path, "copia")
		info.text = "Importados %d itens. %s" % [r.get("salvos", 0), "; ".join(r.get("problemas", PackedStringArray()))]
		fill.call(search.text)
		fd.queue_free())
	fd.popup_centered()


# ------------------------------------------------------------------ CONFIGURAÇÕES

func _build_config() -> void:
	right_box.add_child(Style.title("Configurações", 26))
	var s := Forja.settings
	ForgeCommon.row(right_box, "Modo de edição", ForgeCommon.mode_selector(func() -> void: pass), 190)
	_slider("Sensibilidade do mouse", "sensibilidade_mouse", 0.0005, 0.008, 0.0005)
	_slider("Tremor de câmera", "tremor_camera", 0.0, 1.5, 0.1)
	_slider("Volume geral", "volume_mestre", 0.0, 1.0, 0.05)
	_slider("Volume do combate", "volume_combate", 0.0, 1.0, 0.05)
	_slider("Volume do mundo (passos, quedas)", "volume_mundo", 0.0, 1.0, 0.05)
	_slider("Volume do ambiente", "volume_ambiente", 0.0, 1.0, 0.05)
	_slider("Volume da interface", "volume_interface", 0.0, 1.0, 0.05)
	_slider("Escala da interface", "escala_ui", 0.8, 1.4, 0.05)
	_slider("Resolução 3D (desempenho)", "escala_render_3d", 0.5, 1.0, 0.05)
	for pair in [["inverter_y", "Inverter eixo vertical"], ["reduzir_flashes", "Reduzir flashes"], ["camera_lenta_radial", "Câmera lenta no menu radial"], ["mostrar_fps", "Mostrar FPS"], ["mostrar_exemplos", "Mostrar exemplos da FORJA nas listas (o Laboratório sempre mostra)"], ["menu_3d", "Menu em 3D (desligue em computador fraco: fundo estático)"], ["legendas_sons", "Legendas de sons (o que soou e de onde)"], ["audio_mono", "Áudio mono (os dois lados iguais)"]]:
		var cb := CheckBox.new()
		cb.text = pair[1]
		cb.button_pressed = bool(s.get(pair[0], false))
		cb.toggled.connect(func(on): Forja.settings[pair[0]] = on; Forja.save_settings())
		right_box.add_child(cb)
	var cen := OptionButton.new()
	var cks: Array = CreationStage.CENARIOS.keys()
	for k in cks:
		cen.add_item(str(CreationStage.CENARIOS[k]))
		if str(k) == str(s.get("cenario_menu", "camara_cosmica")):
			cen.select(cen.item_count - 1)
	cen.item_selected.connect(func(i: int) -> void:
		Forja.settings["cenario_menu"] = str(cks[i])
		Forja.save_settings())
	ForgeCommon.row(right_box, "Cenário do menu", cen, 190)
	_build_replay_config()
	_build_keys()
	right_box.add_child(Style.label("Renderizador atual: %s. Para comparar, rode tools/benchmark.sh." % ProjectSettings.get_setting("rendering/renderer/rendering_method"), 12, Style.TEXT_DIM))


## Replays (anexo V §165–167): qualidade, limite de espaço e duração, momentos automáticos.
func _build_replay_config() -> void:
	right_box.add_child(Style.title("Replays (Cinema)", 18))
	var q := OptionButton.new()
	var qk: Array = ReplayRecorder.QUALIDADES.keys()
	for k in qk:
		q.add_item("%s — %d amostras/s" % [ReplayRecorder.QUALIDADES[k].rotulo, int(ReplayRecorder.QUALIDADES[k].hz)])
		if str(k) == str(Forja.settings.get("replay_qualidade", "equilibrada")):
			q.select(q.item_count - 1)
	q.item_selected.connect(func(i: int) -> void:
		Forja.settings["replay_qualidade"] = str(qk[i])
		Forja.save_settings())
	ForgeCommon.row(right_box, "Qualidade da gravação", q, 190)
	_slider("Espaço para replays (MB)", "replay_limite_mb", 50.0, 4000.0, 50.0)
	_slider("Gravação mais longa (min)", "replay_max_min", 1.0, 60.0, 1.0)
	var mom := CheckBox.new()
	mom.text = "Guardar momentos importantes sozinho (derrotas, grandes impactos, transformações, confrontos — 6 s antes e 4 s depois)"
	mom.button_pressed = bool(Forja.settings.get("replay_momentos", false))
	mom.toggled.connect(func(on): Forja.settings["replay_momentos"] = on; Forja.save_settings())
	right_box.add_child(mom)
	var used := ReplayStore.total_bytes() / (1024.0 * 1024.0)
	var info := Style.label("%d gravações, %.1f MB usados. As mais antigas não protegidas saem quando o espaço acaba; abra e proteja as suas no Cinema." % [ReplayStore.list().size(), used], 12, Style.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(info)


## Teclas: clique em "Trocar" e aperte a nova tecla (Esc cancela). Conflitos aparecem em vermelho.
func _build_keys() -> void:
	right_box.add_child(Style.title("Teclas", 18))
	var map := Forja.bindings()
	var conf := KeyBindings.conflicts(map)
	var bad := {}
	for k in conf:
		for a in conf[k]:
			bad[a] = true
	for a in Forja.INPUTS:
		var h := HBoxContainer.new()
		var l := Style.label(str(KeyBindings.LABELS.get(a, a)), 13, Color(1, 0.45, 0.4) if bad.has(a) else Style.TEXT_DIM)
		l.custom_minimum_size.x = 190
		h.add_child(l)
		var kb := KeyButton.new()
		kb.action = a
		kb.text = KeyBindings.describe(map, a)
		kb.custom_minimum_size.x = 120
		kb.captured.connect(_on_key_captured)
		h.add_child(kb)
		if bad.has(a):
			h.add_child(Style.label("conflito", 12, Color(1, 0.45, 0.4)))
		right_box.add_child(h)
	right_box.add_child(Style.label("Mouse: esquerdo golpe/lançar, direito verbo ativo, roda intensidade (fixos por enquanto).", 12, Style.TEXT_DIM))
	right_box.add_child(Style.button("Restaurar teclas padrão", func() -> void: Forja.reset_bindings(); _show_section("config"), 34))


func _on_key_captured(action: String, code: int) -> void:
	Forja.set_binding(action, [code])
	_show_section("config")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F1:
		HelpCenter.open(self, "menu")


## Botão que espera a próxima tecla.
class KeyButton extends Button:
	signal captured(action: String, code: int)
	var action := ""
	var waiting := false

	func _pressed() -> void:
		waiting = true
		text = "aperte…"

	func _input(event: InputEvent) -> void:
		if not waiting or not (event is InputEventKey) or not event.pressed or event.echo:
			return
		get_viewport().set_input_as_handled()
		waiting = false
		var code: int = (event as InputEventKey).physical_keycode
		if code == KEY_ESCAPE:
			text = KeyBindings.describe(Forja.bindings(), action)
			return
		captured.emit(action, code)


func _slider(label: String, key: String, lo: float, hi: float, step: float) -> void:
	var hs := HSlider.new()
	hs.min_value = lo
	hs.max_value = hi
	hs.step = step
	hs.value = float(Forja.settings.get(key, lo))
	var val := Style.label("%.2f" % hs.value, 13, Style.TEXT_DIM)
	hs.value_changed.connect(func(x): Forja.settings[key] = x; val.text = "%.2f" % x; Forja.save_settings())
	var h := HBoxContainer.new()
	var l := Style.label(label, 14, Style.TEXT_DIM)
	l.custom_minimum_size.x = 190
	h.add_child(l)
	hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(hs)
	h.add_child(val)
	right_box.add_child(h)
