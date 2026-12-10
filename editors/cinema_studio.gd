extends Control
## FORJA Cinema — estúdio (anexo V, §137–144, §177–179). Etapa 1: produção com cenas, elenco
## (personagens da biblioteca, versão congelada), câmeras com quadros-chave e enquadramentos que
## leem o tamanho do ator, cortes, ações de atores pelas intenções reais, falas, textos e luz;
## reprodução com busca temporal que não repete lógica; desfazer/refazer; salvar na biblioteca
## (com cópia automática); exportação de vídeo REAL numa instância separada (Movie Maker).
## Tudo roda num laboratório isolado: nada do universo muda.

const MENU := "res://scenes/main_menu.tscn"
const AUTOSAVE_DIR := "user://forja/cinema/autosave"
const SPEEDS := [0.25, 0.5, 1.0, 2.0]

var project: Dictionary = {}
var scene_idx := 0
var stage: CinemaStage
var timeline: CinemaTimelineView
var _vp: SubViewport
var _left: VBoxContainer
var _right: VBoxContainer
var _time_lbl: Label
var _play_btn: Button
var _proj_pick: OptionButton
var _status: Label
var _undo: Array[String] = []
var _redo: Array[String] = []
var _dirty := false
var _autosave_t := 0.0
var _sel := {"kind": "", "track": "", "item": ""}
var _free_cam := false
var _orbit := {"yaw": 0.6, "pitch": -0.25, "dist": 8.0, "pivot": Vector3(0, 1, 0)}
var _export_win: Window
var _job := {}
var _speed_i := 2


func _ready() -> void:
	theme = Style.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Style.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 4)
	add_child(root)
	root.add_child(_build_bar())
	var hs := HSplitContainer.new()
	hs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(hs)
	hs.add_child(_side_panel(true))
	var center := VSplitContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hs2 := HSplitContainer.new()
	hs2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hs.add_child(hs2)
	hs2.add_child(center)
	hs2.add_child(_side_panel(false))
	center.add_child(_build_viewport())
	timeline = CinemaTimelineView.new()
	timeline.custom_minimum_size = Vector2(300, 190)
	timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	timeline.seek.connect(_on_seek)
	timeline.selected.connect(func(k: String, tid: String, iid: String) -> void: _select(k, tid, iid))
	timeline.about_to_change.connect(_checkpoint)
	timeline.changed.connect(func() -> void: _after_edit(false))
	timeline.add_at.connect(_add_default_at)
	var tl_box := VBoxContainer.new()
	tl_box.add_child(_build_timeline_bar())
	tl_box.add_child(timeline)
	tl_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(tl_box)
	center.split_offset = 0
	_status = Style.label("", 12, Style.TEXT_DIM)
	root.add_child(_status)
	stage = CinemaStage.new()
	_vp.add_child(stage)
	stage.setup(Forja.registry)
	stage.time_changed.connect(func(t: float) -> void:
		timeline.time = t
		timeline.queue_redraw()
		_update_time())
	_open_initial()


# ------------------------------------------------------------------ montagem da tela

func _build_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	var t := Style.label(" FORJA Cinema", 17, Style.ACCENT_2)
	bar.add_child(t)
	_proj_pick = OptionButton.new()
	_proj_pick.custom_minimum_size = Vector2(170, 32)
	_proj_pick.item_selected.connect(func(i: int) -> void:
		var id := str(_proj_pick.get_item_metadata(i))
		if id != str(project.get("id", "")):
			_open_project(Forja.registry.get_def(id)))
	bar.add_child(_proj_pick)
	bar.add_child(Style.button("+ Nova", _new_production_dialog, 32))
	bar.add_child(Style.button("Salvar", _save, 32))
	bar.add_child(Style.button("↶", _undo_once, 32))
	bar.add_child(Style.button("↷", _redo_once, 32))
	bar.add_child(VSeparator.new())
	bar.add_child(Style.button("⏮", func() -> void: _on_seek(0.0), 32))
	_play_btn = Style.accent_button("▶", _toggle_play, 32)
	_play_btn.custom_minimum_size.x = 44
	bar.add_child(_play_btn)
	bar.add_child(Style.button("⏹", _stop, 32))
	var sp := Style.button("1×", Callable(), 32)
	sp.pressed.connect(func() -> void:
		_speed_i = (_speed_i + 1) % SPEEDS.size()
		stage.speed = float(SPEEDS[_speed_i])
		sp.text = "%s×" % str(SPEEDS[_speed_i]).trim_suffix(".0"))
	sp.tooltip_text = "Velocidade da prévia (câmera lenta / acelerada). O vídeo exportado sai sempre em 1×."
	bar.add_child(sp)
	_time_lbl = Style.label("0:00.00 / 0:00.00", 14, Style.TEXT)
	_time_lbl.custom_minimum_size.x = 150
	bar.add_child(_time_lbl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(Style.accent_button("Exportar vídeo…", _export_dialog, 32))
	bar.add_child(Style.button("Ajuda (F1)", func() -> void: HelpCenter.open(self, "cinema"), 32))
	ForgeCommon.back_button(bar)
	bar.add_child(Style.button("Voltar", _back, 32))
	return bar


func _side_panel(left: bool) -> Control:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(228 if left else 270, 200)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	sc.add_child(v)
	if left:
		_left = v
	else:
		_right = v
	return sc


var _aspect: AspectRatioContainer


func _build_viewport() -> Control:
	# A prévia tem a proporção do vídeo (o enquadramento que você vê é o que sai).
	_aspect = AspectRatioContainer.new()
	_aspect.ratio = 16.0 / 9.0
	_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect.custom_minimum_size = Vector2(320, 180)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect.add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.handle_input_locally = false
	svc.add_child(_vp)
	svc.gui_input.connect(_viewport_input)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	return _aspect


func _build_timeline_bar() -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 3)
	h.add_theme_constant_override("v_separation", 2)
	h.add_child(Style.label("Timeline", 13, Style.ACCENT_2))
	h.add_child(Style.button("Dividir no cursor", _split_selected, 26))
	h.add_child(Style.button("Duplicar", _duplicate_selected, 26))
	h.add_child(Style.button("Excluir", _delete_selected, 26))
	h.add_child(Style.button("+ Marcador", func() -> void:
		_checkpoint()
		CinemaModel.add_marker(_scene(), stage.time(), "marcador %d" % ((_scene().marcadores as Array).size() + 1))
		_after_edit(false), 26))
	var snap := CheckBox.new()
	snap.text = "Encaixar"
	snap.button_pressed = true
	snap.tooltip_text = "Encaixa em meio segundo, marcadores e pontas de outros clipes (segure Shift para soltar)."
	snap.toggled.connect(func(on: bool) -> void: timeline.snap = on)
	h.add_child(snap)
	h.add_child(Style.button("Caber", func() -> void:
		timeline.fit()
		timeline.queue_redraw(), 26))
	var free := CheckBox.new()
	free.text = "Câmera livre"
	free.tooltip_text = "Arraste na imagem para girar, roda do mouse para aproximar. \"+ Chave desta vista\" grava a pose na câmera escolhida."
	free.toggled.connect(func(on: bool) -> void:
		_free_cam = on
		if not on:
			stage.scrub(stage.time()))
	h.add_child(free)
	h.add_child(Style.button("+ Chave desta vista", _key_from_view, 26))
	return h


# ------------------------------------------------------------------ produção

func _open_initial() -> void:
	var nav: Dictionary = Forja.nav
	var want := str(nav.get("cinema", ""))
	var p := Forja.registry.get_def(want) if not want.is_empty() else {}
	if p.is_empty():
		var mine := Forja.registry.list("cinematica")
		if not mine.is_empty():
			p = mine[0]
	if p.is_empty():
		p = CinemaModel.new_project("Minha primeira cinematográfica")
		var jhon := Forja.registry.get_def("base:entidade.jhon_black")
		CinemaModel.template_scene("apresentacao", p, [jhon], "cidade")
		_say("Produção nova com um assistente de apresentação. Troque o personagem, a câmera e o texto à vontade; nada é salvo até \"Salvar\".", Style.TEXT_DIM)
	_open_project(p)


func _open_project(p: Dictionary) -> void:
	project = p.duplicate(true)
	var r: Array = project.get("config", {}).get("resolucao", [1280, 720])
	if _aspect != null and r.size() == 2 and int(r[1]) > 0:
		_aspect.ratio = float(r[0]) / float(r[1])
	scene_idx = 0
	_undo.clear()
	_redo.clear()
	_dirty = false
	_sel = {"kind": "", "track": "", "item": ""}
	_refresh_picker()
	_load_scene()


func _refresh_picker() -> void:
	_proj_pick.clear()
	var ids := []
	for d in Forja.registry.list("cinematica"):
		_proj_pick.add_item(str(d.get("nome", "?")))
		_proj_pick.set_item_metadata(_proj_pick.item_count - 1, str(d.id))
		ids.append(str(d.id))
	if not str(project.get("id", "")) in ids:
		_proj_pick.add_item(str(project.get("nome", "?")) + " (não salva)")
		_proj_pick.set_item_metadata(_proj_pick.item_count - 1, str(project.get("id", "")))
	for i in _proj_pick.item_count:
		if str(_proj_pick.get_item_metadata(i)) == str(project.get("id", "")):
			_proj_pick.select(i)


func _scene() -> Dictionary:
	var scs: Array = project.get("cenas", [])
	return scs[clampi(scene_idx, 0, scs.size() - 1)] if not scs.is_empty() else {}


func _load_scene() -> void:
	if (project.get("cenas", []) as Array).is_empty():
		CinemaModel.add_scene(project, CinemaModel.new_scene("Cena 1"))
	scene_idx = clampi(scene_idx, 0, (project.cenas as Array).size() - 1)
	stage.load_scene(project, scene_idx)
	timeline.set_scene(_scene())
	timeline.time = 0.0
	_rebuild_panels()
	_update_time()


## Depois de editar: a simulação refaz do começo e volta ao instante atual (só nesta cena).
func _after_edit(structural: bool = true) -> void:
	_dirty = true
	var t := stage.time()
	var was_playing := stage.playing
	stage.playing = false
	stage.load_scene(project, scene_idx)
	stage.scrub(t)
	stage.playing = was_playing
	timeline.set_scene(_scene()) if structural else timeline.queue_redraw()
	timeline.time = t
	_rebuild_panels()
	_update_time()


func _checkpoint() -> void:
	_undo.append(JSON.stringify(project))
	if _undo.size() > 80:
		_undo.pop_front()
	_redo.clear()


func _undo_once() -> void:
	if _undo.is_empty():
		return
	_redo.append(JSON.stringify(project))
	project = JSON.parse_string(_undo.pop_back())
	_after_edit()
	_say("Desfeito.", Style.TEXT_DIM)


func _redo_once() -> void:
	if _redo.is_empty():
		return
	_undo.append(JSON.stringify(project))
	project = JSON.parse_string(_redo.pop_back())
	_after_edit()
	_say("Refeito.", Style.TEXT_DIM)


func _save() -> void:
	var r := Forja.registry.save_def(project)
	if not r.ok:
		_say("Não salvou: %s" % r.erro, Style.WARN)
		return
	project = (r.def as Dictionary).duplicate(true)
	_dirty = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_autosave_path()))
	_refresh_picker()
	_say("Salva na biblioteca: %s (versão %d)." % [project.nome, int(project.get("revision", 1))], Style.OK)


func _autosave_path() -> String:
	return AUTOSAVE_DIR.path_join(ForjaUUID.file_name(str(project.get("id", "x"))))


func _process(delta: float) -> void:
	if stage == null or stage.playback == null:
		return
	if stage.playing:
		stage.advance(delta)
		if stage.playback.t >= stage.playback.duration() - 0.0001:
			stage.playing = false
			_play_btn.text = "▶"
	if _free_cam:
		_apply_orbit()
	_autosave_t += delta
	if _dirty and _autosave_t > 45.0:
		_autosave_t = 0.0
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(AUTOSAVE_DIR))
		AtomicFile.write_json(_autosave_path(), project)


func _toggle_play() -> void:
	if stage.playing:
		stage.playing = false
		_play_btn.text = "▶"
		return
	if stage.time() >= stage.playback.duration() - 0.01:
		stage.scrub(0.0)
	stage.prepare_live()
	stage.playing = true
	_play_btn.text = "⏸"


func _stop() -> void:
	stage.playing = false
	_play_btn.text = "▶"
	_on_seek(0.0)


func _on_seek(t: float) -> void:
	stage.playing = false
	_play_btn.text = "▶"
	stage.scrub(t)
	timeline.time = t
	timeline.queue_redraw()
	_update_time()


func _update_time() -> void:
	if stage == null or stage.playback == null:
		return
	_time_lbl.text = "%s / %s" % [_clock(stage.time()), _clock(stage.playback.duration())]


static func _clock(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func _say(msg: String, c: Color) -> void:
	_status.text = msg
	_status.add_theme_color_override("font_color", c)


func _back() -> void:
	if _dirty:
		Style.confirm(self, "Sair sem salvar? As mudanças desta produção ficam só na cópia automática.", "Sair", func() -> void: Forja.goto(MENU))
	else:
		Forja.goto(MENU)


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
		return
	match k.keycode:
		KEY_SPACE:
			_toggle_play()
		KEY_Z:
			if k.ctrl_pressed:
				_redo_once() if k.shift_pressed else _undo_once()
		KEY_Y:
			if k.ctrl_pressed:
				_redo_once()
		KEY_D:
			if k.ctrl_pressed:
				_duplicate_selected()
		KEY_S:
			if k.ctrl_pressed:
				_save()
			else:
				_split_selected()
		KEY_DELETE:
			_delete_selected()
		KEY_F1:
			HelpCenter.open(self, "cinema")
		KEY_LEFT:
			_on_seek(maxf(0.0, stage.time() - (1.0 if k.shift_pressed else 1.0 / 30.0)))
		KEY_RIGHT:
			_on_seek(minf(stage.playback.duration(), stage.time() + (1.0 if k.shift_pressed else 1.0 / 30.0)))
		_:
			return
	accept_event()


# ------------------------------------------------------------------ painel esquerdo

func _rebuild_panels() -> void:
	_build_left()
	_build_inspector()


func _build_left() -> void:
	for c in _left.get_children():
		c.queue_free()
	ForgeCommon.section(_left, "Cenas")
	for i in (project.cenas as Array).size():
		var sc: Dictionary = project.cenas[i]
		var b := Style.button("%s%s  •  %.0f s" % ["● " if i == scene_idx else "", sc.nome, float(sc.duracao)], func() -> void:
			scene_idx = i
			_sel = {"kind": "cena", "track": "", "item": ""}
			_load_scene(), 30)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_left.add_child(b)
	var asst := OptionButton.new()
	for k in CinemaModel.ASSISTENTES:
		asst.add_item(str(CinemaModel.ASSISTENTES[k]))
		asst.set_item_metadata(asst.item_count - 1, k)
	_left.add_child(asst)
	_left.add_child(Style.button("+ Cena com este assistente", func() -> void:
		_checkpoint()
		var defs := _scene_defs()
		CinemaModel.template_scene(str(asst.get_item_metadata(asst.selected)), project, defs, str(_scene().get("cenario", {}).get("bioma", "cidade")))
		scene_idx = (project.cenas as Array).size() - 1
		_dirty = true
		_load_scene()
		_say("Cena nova pelo assistente: tudo nela é editável.", Style.OK), 30))
	_build_replays_box()
	ForgeCommon.section(_left, "Elenco desta cena")
	for a in _scene().get("atores", []):
		var ad: Dictionary = a
		var b2 := Style.button("%s  (equipe %d)" % [ad.nome, int(ad.get("equipe", 0))], func() -> void: _select("ator", "", str(ad.id)), 28)
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_left.add_child(b2)
	if _is_replay_scene():
		var rn := Style.label("Cena de replay: o elenco é quem estava na gravação.", 12, Style.TEXT_DIM)
		rn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(rn)
	var pick := OptionButton.new()
	pick.visible = not _is_replay_scene()
	var chars := Forja.listed("entidade")
	for d in chars:
		if "objeto" in d.get("tags", []) or "alvo" in d.get("tags", []):
			continue
		pick.add_item(Forja.registry.label_with_origin(d))
		pick.set_item_metadata(pick.item_count - 1, str(d.id))
	_left.add_child(pick)
	var put := Style.button("+ Pôr na cena", func() -> void:
		if pick.item_count == 0:
			return
		_checkpoint()
		var d := Forja.registry.get_def(str(pick.get_item_metadata(pick.selected)))
		var n := (_scene().atores as Array).size()
		var a := CinemaModel.add_actor(project, _scene(), d, Vector3(n * 2.0, 0, 0), 0, 0.0)
		_after_edit()
		_select("ator", "", str(a.id))
		_say("%s entrou na cena (cópia congelada na produção)." % a.nome, Style.OK), 30)
	put.visible = not _is_replay_scene()
	_left.add_child(put)
	ForgeCommon.section(_left, "Acrescentar no cursor")
	var grid := GridContainer.new()
	grid.columns = 2
	for spec in [["+ Câmera", "camera"], ["+ Ação", "ator"], ["+ Fala", "dialogo"], ["+ Texto", "texto"], ["+ Luz", "luz"], ["+ Corte", "corte"]]:
		var kind := str(spec[1])
		var bb := Style.button(str(spec[0]), func() -> void: _add_of_kind(kind), 28)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(bb)
	_left.add_child(grid)
	# Enquadramento automático do ator escolhido.
	var fr := OptionButton.new()
	for k in CinemaModel.ENQUADRAMENTOS:
		fr.add_item(str(CinemaModel.ENQUADRAMENTOS[k]))
		fr.set_item_metadata(fr.item_count - 1, k)
	_left.add_child(fr)
	_left.add_child(Style.button("Enquadrar o ator escolhido", func() -> void: _frame_selected(str(fr.get_item_metadata(fr.selected))), 28))
	var probs := CinemaModel.validate(project, Forja.registry)
	var old := CinemaModel.outdated_cast(project, Forja.registry)
	if not probs.is_empty() or not old.is_empty():
		ForgeCommon.section(_left, "Avisos")
	for p in probs:
		var l := Style.label("• " + p, 12, Style.WARN)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(l)
	for o in old:
		var od: Dictionary = o
		var l2 := Style.label("• %s mudou na biblioteca (versão %d; o filme usa a %d)." % [od.nome, od.atual, od.congelada], 12, Style.TEXT_DIM)
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(l2)
		_left.add_child(Style.button("Usar a versão nova de %s" % od.nome, func() -> void:
			_checkpoint()
			CinemaModel.refresh_cast(project, Forja.registry, str(od.def))
			_after_edit(), 26))


func _is_replay_scene() -> bool:
	return str((_scene().get("fonte", {}) as Dictionary).get("tipo", "")) == "replay"


## Replays gravados nas arenas (§165–167): virar cena, proteger do limite de espaço, excluir.
func _build_replays_box() -> void:
	ForgeCommon.section(_left, "Replays gravados")
	var reps := ReplayStore.list()
	if reps.is_empty():
		var l := Style.label("Nada gravado ainda. Numa arena, F7 grava; ou ligue \"momentos importantes\" nas Configurações.", 12, Style.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(l)
		return
	var rp := OptionButton.new()
	for r in reps:
		rp.add_item("%s%s  •  %.0f s" % ["[protegido] " if bool(r.get("protegido", false)) else "", r.titulo, float(r.duracao)])
		rp.set_item_metadata(rp.item_count - 1, r)
		rp.set_item_tooltip(rp.item_count - 1, "%s\n%s\nQualidade: %s • %.1f MB • FORJA %s" % [", ".join(r.get("participantes", [])), str(r.criado).replace("T", " "),
			str(r.qualidade), float(r.bytes) / 1048576.0, str(r.versao_forja)])
	_left.add_child(rp)
	_left.add_child(Style.button("+ Cena com este replay", func() -> void:
		var r: Dictionary = rp.get_item_metadata(rp.selected)
		var player := ReplayStore.player(str(r.id))
		if player == null or not player.ok():
			_say("Não deu para abrir essa gravação (arquivo ausente ou de uma versão mais nova).", Style.WARN)
			return
		_checkpoint()
		CinemaModel.replay_scene(project, str(r.id), player)
		scene_idx = (project.cenas as Array).size() - 1
		_dirty = true
		_load_scene()
		var warn := player.compat(Forja.registry, Forja.VERSION)
		_say("Cena com o acontecimento gravado: nada é simulado de novo — escolha câmeras, cortes ou \"Dirigir esta cena\"." + ("" if warn.is_empty() else " Avisos: " + "; ".join(warn)), Style.OK if warn.is_empty() else Style.WARN), 30))
	var row := HBoxContainer.new()
	row.add_child(Style.button("Proteger / liberar", func() -> void:
		var r: Dictionary = rp.get_item_metadata(rp.selected)
		ReplayStore.set_protected(str(r.id), not bool(r.get("protegido", false)))
		_say("Protegido: o limite de espaço não apaga esta gravação." if not bool(r.get("protegido", false)) else "Liberado: pode sair quando o espaço acabar.", Style.OK)
		_build_left(), 26))
	row.add_child(Style.button("Excluir…", func() -> void:
		var r: Dictionary = rp.get_item_metadata(rp.selected)
		var dlg := ConfirmationDialog.new()
		dlg.dialog_text = "Excluir a gravação \"%s\"? Cenas que a usam ficam sem imagem." % r.titulo
		dlg.ok_button_text = "Excluir"
		add_child(dlg)
		dlg.confirmed.connect(func() -> void:
			ReplayStore.delete(str(r.id))
			_say("Gravação excluída.", Style.TEXT_DIM)
			_build_left())
		dlg.popup_centered(), 26))
	_left.add_child(row)


func _scene_defs() -> Array:
	var out := []
	for a in _scene().get("atores", []):
		out.append(CinemaModel.cast_def(project, Forja.registry, str(a.def)))
	if out.is_empty():
		out.append(Forja.registry.get_def("base:entidade.jhon_black"))
	return out


func _selected_actor_id() -> String:
	if str(_sel.kind) == "ator":
		return str(_sel.item)
	var found := CinemaModel.find_item(_scene(), str(_sel.item))
	if not found.is_empty():
		var c: Dictionary = (found[0].clipes as Array)[int(found[1])]
		if c.has("ator"):
			return str(c.ator)
	var atores: Array = _scene().get("atores", [])
	return str(atores[0].id) if not atores.is_empty() else ""


func _track_for(kind: String, prefer: String = "") -> Dictionary:
	if not prefer.is_empty():
		var tr := CinemaModel.track(_scene(), prefer)
		if str(tr.get("tipo", "")) == kind:
			return tr
	var list := CinemaModel.tracks_of(_scene(), kind)
	if not list.is_empty():
		return list[0]
	return CinemaModel.add_track(_scene(), kind)


func _add_of_kind(kind: String) -> void:
	_checkpoint()
	var t := stage.time()
	var sc := _scene()
	var dur := float(sc.duracao)
	var aid := _selected_actor_id()
	var tr := _track_for(kind, str(_sel.track))
	var new_id := ""
	match kind:
		"camera":
			var pose := CinemaTimeline.camera_at(sc, t, func(x: String) -> Dictionary: return stage.playback.actor_info(x))
			var p: Vector3 = pose.get("pos", Vector3(0, 2.2, 7))
			var a: Vector3 = pose.get("alvo", Vector3(0, 1, 0))
			if (tr.chaves as Array).is_empty() or str(_sel.track) != str(tr.id):
				tr = CinemaModel.add_track(sc, "camera", "Câmera %d" % CinemaModel.tracks_of(sc, "camera").size())
			CinemaModel.add_key(tr, {"t": t, "pos": [p.x, p.y, p.z], "alvo": [a.x, a.y, a.z], "fov": float(pose.get("fov", 50.0))})
			new_id = "%s#%d" % [tr.id, _key_index(tr, t)]
		"luz":
			CinemaModel.add_key(tr, {"t": t, "sol": 1.1, "ambiente": 0.55, "exposicao": 1.0, "cor_sol": "#fff1dc"})
			new_id = "%s#%d" % [tr.id, _key_index(tr, t)]
		"ator":
			if aid.is_empty():
				_say("Ponha um personagem na cena primeiro.", Style.WARN)
				_undo.pop_back()
				return
			var c := CinemaModel.add_clip(tr, {"inicio": minf(t, dur - 0.5), "duracao": minf(2.0, dur - minf(t, dur - 0.5)), "ator": aid, "acao": "caminhar_ate", "destino": [0.0, 0.0, -4.0]})
			new_id = str(c.id)
		"dialogo":
			if aid.is_empty():
				_say("Ponha um personagem na cena primeiro.", Style.WARN)
				_undo.pop_back()
				return
			var c2 := CinemaModel.add_clip(tr, {"inicio": minf(t, dur - 0.5), "duracao": minf(2.5, dur - minf(t, dur - 0.5)), "ator": aid, "texto": "", "provisorio": true})
			new_id = str(c2.id)
		"texto":
			var c3 := CinemaModel.add_clip(tr, {"inicio": minf(t, dur - 0.5), "duracao": minf(3.0, dur - minf(t, dur - 0.5)), "texto": "Texto", "estilo": "legenda"})
			new_id = str(c3.id)
		"corte":
			var cams := CinemaModel.tracks_of(sc, "camera")
			if cams.is_empty():
				_say("Crie uma câmera antes de cortar para ela.", Style.WARN)
				_undo.pop_back()
				return
			var c4 := CinemaModel.add_clip(tr, {"inicio": minf(t, dur - 0.5), "duracao": minf(3.0, dur - minf(t, dur - 0.5)), "camera": str(cams[-1].id)})
			new_id = str(c4.id)
	_after_edit()
	_select("chave" if kind in CinemaModel.TRILHA_CHAVES else "clipe", str(tr.id), new_id)


func _key_index(tr: Dictionary, t: float) -> int:
	var keys: Array = tr.chaves
	for i in keys.size():
		if absf(float(keys[i].t) - t) < 0.001:
			return i
	return keys.size() - 1


func _add_default_at(track_id: String, t: float) -> void:
	var tr := CinemaModel.track(_scene(), track_id)
	if tr.is_empty():
		return
	stage.scrub(t)
	_sel.track = track_id
	_add_of_kind(str(tr.tipo))


func _frame_selected(preset: String) -> void:
	var aid := _selected_actor_id()
	var a := CinemaModel.actor(_scene(), aid)
	if a.is_empty():
		_say("Escolha um ator (no elenco ou num clipe dele).", Style.WARN)
		return
	var info := stage.playback.actor_info(aid)
	var pos: Vector3 = info.get("pos", CinemaTimeline.v3(a.pos))
	var e: EntityState = stage.playback.actors.get(aid)
	var deg := rad_to_deg(atan2(-e.facing.x, -e.facing.z)) if e != null else float(a.get("frente_graus", 0.0))
	var other := Vector3.INF
	var oh := 1.8
	if preset == "dois":
		for b in _scene().atores:
			if str(b.id) != aid:
				var bi := stage.playback.actor_info(str(b.id))
				if not bi.is_empty():
					other = bi.pos
					oh = float(bi.altura)
				break
		if other == Vector3.INF:
			_say("O plano de dois precisa de outro ator na cena.", Style.WARN)
			return
	_checkpoint()
	var tr := _track_for("camera", str(_sel.track))
	var k := CinemaModel.frame_key(preset, pos, float(info.get("altura", 1.8)), deg, stage.time(), other, oh)
	CinemaModel.add_key(tr, k)
	_after_edit()
	_select("chave", str(tr.id), "%s#%d" % [tr.id, _key_index(tr, stage.time())])
	_say("%s de %s em %s (pelo tamanho dele: %.1f m)." % [CinemaModel.ENQUADRAMENTOS[preset], a.nome, _clock(stage.time()), float(info.get("altura", 1.8))], Style.OK)


# ------------------------------------------------------------------ seleção e edição

func _select(kind: String, track_id: String, item_id: String) -> void:
	_sel = {"kind": kind, "track": track_id, "item": item_id}
	timeline.sel_track = track_id
	timeline.sel_item = item_id
	timeline.queue_redraw()
	_build_inspector()


func _selected_clip() -> Array:
	if str(_sel.kind) != "clipe":
		return []
	return CinemaModel.find_item(_scene(), str(_sel.item))


func _split_selected() -> void:
	var f := _selected_clip()
	if f.is_empty():
		_say("Escolha um clipe para dividir no cursor.", Style.TEXT_DIM)
		return
	_checkpoint()
	var b := CinemaModel.split_clip(f[0], (f[0].clipes as Array)[int(f[1])], stage.time())
	if b.is_empty():
		_undo.pop_back()
		_say("O cursor precisa estar dentro do clipe (e a trilha destravada).", Style.WARN)
		return
	_after_edit(false)


func _duplicate_selected() -> void:
	var f := _selected_clip()
	if f.is_empty():
		return
	_checkpoint()
	var b := CinemaModel.duplicate_clip(_scene(), f[0], (f[0].clipes as Array)[int(f[1])])
	_after_edit(false)
	if not b.is_empty():
		_select("clipe", str(f[0].id), str(b.id))


func _delete_selected() -> void:
	var sc := _scene()
	match str(_sel.kind):
		"clipe":
			var f := _selected_clip()
			if f.is_empty():
				return
			_checkpoint()
			if not CinemaModel.remove_clip(f[0], (f[0].clipes as Array)[int(f[1])]):
				_undo.pop_back()
				_say("Trilha travada.", Style.WARN)
				return
		"chave":
			var parts := str(_sel.item).split("#")
			var tr := CinemaModel.track(sc, parts[0])
			if tr.is_empty() or bool(tr.get("bloqueada", false)):
				return
			_checkpoint()
			(tr.chaves as Array).remove_at(int(parts[1]))
		"trilha":
			_checkpoint()
			sc.trilhas = (sc.trilhas as Array).filter(func(o: Dictionary) -> bool: return str(o.id) != str(_sel.track))
		"ator":
			_checkpoint()
			CinemaModel.remove_actor(sc, str(_sel.item))
		_:
			return
	_sel = {"kind": "", "track": "", "item": ""}
	_after_edit()


# ------------------------------------------------------------------ inspetor (painel direito)

func _build_inspector() -> void:
	for c in _right.get_children():
		c.queue_free()
	var sc := _scene()
	match str(_sel.kind):
		"clipe":
			var f := _selected_clip()
			if not f.is_empty():
				_inspect_clip(f[0], (f[0].clipes as Array)[int(f[1])])
				return
		"chave":
			var parts := str(_sel.item).split("#")
			var tr := CinemaModel.track(sc, parts[0])
			if not tr.is_empty() and parts.size() == 2 and int(parts[1]) < (tr.chaves as Array).size():
				_inspect_key(tr, (tr.chaves as Array)[int(parts[1])])
				return
		"trilha":
			var tr2 := CinemaModel.track(sc, str(_sel.track))
			if not tr2.is_empty():
				_inspect_track(tr2)
				return
		"ator":
			var a := CinemaModel.actor(sc, str(_sel.item))
			if not a.is_empty():
				_inspect_actor(a)
				return
	_inspect_scene_and_project()


func _num(label: String, value: float, lo: float, hi: float, step: float, cb: Callable) -> void:
	var h := HBoxContainer.new()
	var l := Style.label(label, 13, Style.TEXT_DIM)
	l.custom_minimum_size.x = 112
	h.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void:
		_checkpoint()
		cb.call(v)
		_after_edit(false))
	h.add_child(s)
	_right.add_child(h)


func _text(label: String, value: String, cb: Callable, multiline: bool = false) -> void:
	_right.add_child(Style.label(label, 13, Style.TEXT_DIM))
	if multiline:
		var te := TextEdit.new()
		te.text = value
		te.custom_minimum_size = Vector2(0, 70)
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.focus_exited.connect(func() -> void:
			if te.text != value:
				_checkpoint()
				cb.call(te.text)
				_after_edit(false))
		_right.add_child(te)
	else:
		var le := LineEdit.new()
		le.text = value
		le.text_submitted.connect(func(s: String) -> void:
			_checkpoint()
			cb.call(s)
			_after_edit(false))
		le.focus_exited.connect(func() -> void:
			if le.text != value:
				_checkpoint()
				cb.call(le.text)
				_after_edit(false))
		_right.add_child(le)


func _choice(label: String, items: Array, current: String, cb: Callable) -> void:
	var h := HBoxContainer.new()
	var l := Style.label(label, 13, Style.TEXT_DIM)
	l.custom_minimum_size.x = 112
	h.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		o.add_item(str(it[1]))
		o.set_item_metadata(o.item_count - 1, str(it[0]))
		if str(it[0]) == current:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i: int) -> void:
		_checkpoint()
		cb.call(str(o.get_item_metadata(i)))
		_after_edit(false)
		_build_inspector())
	h.add_child(o)
	_right.add_child(h)


func _actor_items(include_none: bool) -> Array:
	var out := [["", "(nenhum)"]] if include_none else []
	for a in _scene().get("atores", []):
		out.append([str(a.id), str(a.nome)])
	return out


func _inspect_clip(tr: Dictionary, c: Dictionary) -> void:
	var sc := _scene()
	ForgeCommon.section(_right, "%s — clipe" % tr.nome)
	if bool(tr.get("bloqueada", false)):
		_right.add_child(Style.label("Trilha travada: destrave para editar.", 12, Style.WARN))
	_num("Início (s)", float(c.inicio), 0.0, float(sc.duracao), 0.05, func(v: float) -> void: CinemaModel.move_clip(sc, tr, c, v))
	_num("Duração (s)", float(c.duracao), 0.05, float(sc.duracao), 0.05, func(v: float) -> void: CinemaModel.resize_clip(sc, tr, c, v))
	match str(tr.tipo):
		"ator":
			_choice("Ator", _actor_items(false), str(c.get("ator", "")), func(v: String) -> void: c.ator = v)
			var acts := []
			for k in CinemaModel.ACOES:
				acts.append([k, CinemaModel.ACOES[k].rotulo])
			_choice("Ação", acts, str(c.get("acao", "")), func(v: String) -> void: c.acao = v)
			var params: Array = CinemaModel.ACOES.get(str(c.get("acao", "")), {}).get("params", [])
			if "destino" in params or "pos" in params:
				var key := "pos" if "pos" in params else "destino"
				var d := CinemaTimeline.v3(c.get(key), Vector3.ZERO) if c.get(key) is Array and (c.get(key) as Array).size() >= 3 else Vector3.ZERO
				_num("%s X" % ("Posição" if key == "pos" else "Destino"), d.x, -200.0, 200.0, 0.1, func(v: float) -> void: c[key] = [v, d.y, d.z])
				_num("%s Z" % ("Posição" if key == "pos" else "Destino"), d.z, -200.0, 200.0, 0.1, func(v: float) -> void: c[key] = [d.x, d.y, v])
				if key == "destino" and str(c.get("acao", "")) == "usar_poder":
					_num("Altura do alvo", d.y, -10.0, 100.0, 0.1, func(v: float) -> void: c[key] = [d.x, v, d.z])
			if "frente_graus" in params:
				_num("Frente (graus)", float(c.get("frente_graus", 0.0)), -360.0, 360.0, 5.0, func(v: float) -> void: c.frente_graus = v)
			if "alvo_ator" in params:
				_choice("Alvo", _actor_items(true), str(c.get("alvo_ator", "")), func(v: String) -> void:
					if v.is_empty():
						c.erase("alvo_ator")
					else:
						c.alvo_ator = v)
			if "parar_a" in params:
				_num("Parar a (m)", float(c.get("parar_a", 0.4)), 0.0, 30.0, 0.1, func(v: float) -> void: c.parar_a = v)
			if "aplicacao" in params:
				_num("Aplicação (1–5)", float(int(c.get("aplicacao", 0)) + 1), 1.0, 5.0, 1.0, func(v: float) -> void: c.aplicacao = int(v) - 1)
				_num("Segurar (s)", float(c.get("segurar", 0.4)), 0.0, 30.0, 0.05, func(v: float) -> void: c.segurar = v)
			if "emocao" in params:
				_choice("Emoção", _emotion_items(false), str(c.get("emocao", "neutra")), func(v: String) -> void: c.emocao = v)
			if "pose" in params:
				_choice("Pose / gesto", _pose_items(false), str(c.get("pose", "heroica")), func(v: String) -> void: c.pose = v)
			if "altura" in params:
				_num("Altura do voo (m)", float(c.get("altura", 3.0)), 0.0, 500.0, 0.5, func(v: float) -> void: c.altura = v)
			var note := Style.label(_action_note(str(c.get("acao", ""))), 12, Style.TEXT_DIM)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_right.add_child(note)
			_show_clip_log(c)
		"dialogo":
			_choice("Quem fala", _actor_items(false), str(c.get("ator", "")), func(v: String) -> void: c.ator = v)
			_choice("Para", _actor_items(true), str(c.get("para", "")), func(v: String) -> void: c.para = v)
			_text("Fala (escrita por você)", str(c.get("texto", "")), func(s: String) -> void:
				c.texto = s
				c.erase("provisorio"), true)
			_choice("Emoção ao falar", _emotion_items(true), str(c.get("emocao", "")), func(v: String) -> void:
				if v.is_empty():
					c.erase("emocao")
				else:
					c.emocao = v)
			_choice("Gesto ao falar", _pose_items(true), str(c.get("gesto", "")), func(v: String) -> void:
				if v.is_empty():
					c.erase("gesto")
				else:
					c.gesto = v)
		"texto":
			_text("Texto", str(c.get("texto", "")), func(s: String) -> void: c.texto = s, true)
			_choice("Estilo", [["titulo", "Título"], ["legenda", "Legenda"], ["local", "Local / data"], ["creditos", "Créditos"]], str(c.get("estilo", "legenda")), func(v: String) -> void: c.estilo = v)
		"corte":
			var cams := []
			for cam in CinemaModel.tracks_of(sc, "camera"):
				cams.append([str(cam.id), str(cam.nome)])
			_choice("Câmera", cams, str(c.get("camera", "")), func(v: String) -> void: c.camera = v)
	var row := HBoxContainer.new()
	row.add_child(Style.button("Dividir", _split_selected, 28))
	row.add_child(Style.button("Duplicar", _duplicate_selected, 28))
	row.add_child(Style.button("Excluir", _delete_selected, 28))
	_right.add_child(row)


func _emotion_items(include_none: bool) -> Array:
	var out := [["", "(do estado do personagem)"]] if include_none else []
	for k in CinemaModel.EMOCOES:
		out.append([k, str(CinemaModel.EMOCAO_ROTULO.get(k, k))])
	return out


func _pose_items(include_none: bool) -> Array:
	var out := [["", "(nenhum)"]] if include_none else []
	for k in CinemaModel.POSES:
		out.append([k, str(CinemaModel.POSES[k])])
	return out


func _action_note(ac: String) -> String:
	match ac:
		"expressao":
			return "Só o rosto (e a postura que a emoção traz): não muda a simulação. Sem clipe, o rosto segue o estado real (medo fugindo, dor ferido…)."
		"pose":
			return "Pose ou gesto do corpo enquanto o clipe durar (sentar, ajoelhar, apontar, acenar…). Só apresentação."
		"pegar_item", "soltar_item", "entregar_item":
			return "Objetos de verdade (ItemSystem): o mesmo que o jogador faz. Pegar = o mais perto ao alcance. Se não der, o registro diz por quê."
		"voar_ate":
			return "Voo de verdade: só quem tem a capacidade 'voo'. Liga o voo e vai até o destino na altura pedida."
		"usar_poder":
			return "Poder de verdade (PowerVM): gasta energia, respeita estados e resistências. Se faltar energia ou poder, o registro diz que falhou."
		"ia_combate":
			return "A IA de combate assume enquanto o clipe durar; depois o diretor reassume com a posição, energia e ferimentos como ficaram."
		"caminhar_ate", "correr_ate":
			return "Anda pelo mesmo controle do jogador; se não chegar a tempo (obstáculo, distância), o registro diz que não chegou."
		"desaparecer":
			return "Só some da imagem enquanto o clipe durar (o corpo continua no lugar)."
	return ""


func _show_clip_log(c: Dictionary) -> void:
	for l in stage.playback.director.log:
		if str(l.get("clipe", "")) == str(c.get("id", "")) and str(l.evento) == "fim":
			var ok := str(l.resultado) == "sucesso"
			_right.add_child(Style.label("Na última prévia: %s — %s" % ["sucesso" if ok else "falha", l.detalhe], 12, Style.OK if ok else Style.WARN))


func _inspect_key(tr: Dictionary, k: Dictionary) -> void:
	var sc := _scene()
	ForgeCommon.section(_right, "%s — quadro-chave" % tr.nome)
	_num("Tempo (s)", float(k.t), 0.0, float(sc.duracao), 0.05, func(v: float) -> void:
		k.t = v
		(tr.chaves as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t)))
	var interps := []
	for i in CinemaModel.INTERP:
		interps.append([i, CinemaModel.INTERP_ROTULO[i]])
	_choice("Até a próxima", interps, str(k.get("interp", "suave")), func(v: String) -> void: k.interp = v)
	if str(tr.tipo) == "camera":
		var p := CinemaTimeline.v3(k.get("pos"), Vector3.ZERO)
		for ax in 3:
			var nm: String = ["X", "Y", "Z"][ax]
			_num("Câmera %s" % nm, p[ax], -500.0, 500.0, 0.1, func(v: float) -> void:
				var q := CinemaTimeline.v3(k.get("pos"), Vector3.ZERO)
				q[ax] = v
				k.pos = [q.x, q.y, q.z])
		_choice("Mirar", _actor_items(true), str(k.get("alvo_ator", "")), func(v: String) -> void:
			if v.is_empty():
				k.erase("alvo_ator")
			else:
				k.alvo_ator = v)
		if str(k.get("alvo_ator", "")).is_empty():
			var a := CinemaTimeline.v3(k.get("alvo"), Vector3(0, 1, 0))
			for ax in 3:
				var nm2: String = ["X", "Y", "Z"][ax]
				_num("Alvo %s" % nm2, a[ax], -500.0, 500.0, 0.1, func(v: float) -> void:
					var q := CinemaTimeline.v3(k.get("alvo"), Vector3(0, 1, 0))
					q[ax] = v
					k.alvo = [q.x, q.y, q.z])
		else:
			_num("Altura mirada (0–1)", float(k.get("altura_alvo", 0.8)), 0.0, 1.5, 0.05, func(v: float) -> void: k.altura_alvo = v)
		_num("Abertura (FOV)", float(k.get("fov", 50.0)), 5.0, 140.0, 1.0, func(v: float) -> void: k.fov = v)
		if k.has("enquadramento"):
			_right.add_child(Style.label("Enquadramento: %s" % CinemaModel.ENQUADRAMENTOS.get(str(k.enquadramento), k.enquadramento), 12, Style.TEXT_DIM))
	else:
		_num("Sol", float(k.get("sol", 1.1)), 0.0, 8.0, 0.05, func(v: float) -> void: k.sol = v)
		_num("Ambiente", float(k.get("ambiente", 0.55)), 0.0, 4.0, 0.05, func(v: float) -> void: k.ambiente = v)
		_num("Exposição", float(k.get("exposicao", 1.0)), 0.1, 4.0, 0.05, func(v: float) -> void: k.exposicao = v)
		var cp := ColorPickerButton.new()
		cp.color = Color.html(str(k.get("cor_sol", "#fff1dc")))
		cp.custom_minimum_size = Vector2(0, 28)
		cp.popup_closed.connect(func() -> void:
			_checkpoint()
			k.cor_sol = "#" + cp.color.to_html(false)
			_after_edit(false))
		_right.add_child(Style.label("Cor do sol", 13, Style.TEXT_DIM))
		_right.add_child(cp)
	_right.add_child(Style.button("Excluir quadro-chave", _delete_selected, 28))


func _inspect_track(tr: Dictionary) -> void:
	ForgeCommon.section(_right, "Trilha: %s" % CinemaModel.TRILHA_ROTULO.get(str(tr.tipo), tr.tipo))
	_text("Nome", str(tr.nome), func(s: String) -> void: tr.nome = s)
	for spec in [["bloqueada", "Travar (não edita nem move)"], ["silenciada", "Silenciar (não toca)"], ["isolada", "Isolar (só as isoladas tocam)"]]:
		var key := str(spec[0])
		var cb := CheckBox.new()
		cb.text = str(spec[1])
		cb.button_pressed = bool(tr.get(key, false))
		cb.toggled.connect(func(on: bool) -> void:
			_checkpoint()
			tr[key] = on
			_after_edit(false))
		_right.add_child(cb)
	_right.add_child(Style.button("Excluir trilha", _delete_selected, 28))


func _inspect_actor(a: Dictionary) -> void:
	ForgeCommon.section(_right, "Ator: %s" % a.nome)
	var d := CinemaModel.cast_def(project, Forja.registry, str(a.def))
	_right.add_child(Style.label("Personagem: %s (cópia congelada na produção)" % d.get("nome", "?"), 12, Style.TEXT_DIM))
	_text("Nome na cena", str(a.nome), func(s: String) -> void: a.nome = s)
	var p := CinemaTimeline.v3(a.pos, Vector3.ZERO)
	_num("Posição X", p.x, -200.0, 200.0, 0.1, func(v: float) -> void: a.pos = [v, p.y, p.z])
	_num("Posição Z", p.z, -200.0, 200.0, 0.1, func(v: float) -> void: a.pos = [p.x, p.y, v])
	_num("Frente (graus)", float(a.get("frente_graus", 0.0)), -360.0, 360.0, 5.0, func(v: float) -> void: a.frente_graus = v)
	_num("Equipe", float(a.get("equipe", 0)), 0.0, 8.0, 1.0, func(v: float) -> void: a.equipe = int(v))
	var tip := Style.label("Equipes diferentes lutam entre si quando a IA de combate assume.", 12, Style.TEXT_DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(tip)
	_right.add_child(Style.button("Tirar da cena", _delete_selected, 28))


## Cena de replay: de onde vem, avisos de versão/definição, trecho usado da gravação.
func _replay_inspector(sc: Dictionary) -> void:
	var src: Dictionary = sc.fonte
	var info := Style.label("Replay: %s\nGravado em %s (FORJA %s). O que se vê é o que aconteceu: nada é simulado de novo." % [src.get("titulo", ""),
		str(src.get("gravado_em", "")).replace("T", " "), src.get("versao_forja", "?")], 12, Style.GOLD)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(info)
	var player := ReplayStore.player(str(src.get("replay", "")))
	if player == null:
		_right.add_child(Style.label("A gravação não foi encontrada.", 12, Style.WARN))
		return
	for w in player.compat(Forja.registry, Forja.VERSION):
		var wl := Style.label("• " + w, 12, Style.WARN)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right.add_child(wl)
	var total := player.duration()
	_num("Começa em (s da gravação)", float(src.inicio), 0.0, maxf(total - 0.5, 0.0), 0.1, func(v: float) -> void:
		src.inicio = minf(v, float(src.fim) - 0.5)
		sc.duracao = float(src.fim) - float(src.inicio)
		_reload_after_trim())
	_num("Termina em (s da gravação)", float(src.fim), 0.5, total, 0.1, func(v: float) -> void:
		src.fim = maxf(v, float(src.inicio) + 0.5)
		sc.duracao = float(src.fim) - float(src.inicio)
		_reload_after_trim())
	_right.add_child(Style.label("Duração da cena: %.1f s de %.1f s gravados" % [float(sc.duracao), total], 12, Style.TEXT_DIM))


func _reload_after_trim() -> void:
	_dirty = true
	_load_scene()


## Diretor automático (§152–154): simula a cena (a luta de verdade), escolhe os planos no estilo
## pedido e troca a direção anterior. Gerar de novo com outro estilo = outra versão da mesma cena.
var _auto_style := "anime"
var _auto_style2 := ""
var _auto_mix := 0.3


func _auto_direction_box(sc: Dictionary) -> void:
	ForgeCommon.section(_right, "Direção automática")
	var styles := []
	for k in AutoDirector.ESTILOS:
		styles.append([k, str(AutoDirector.ESTILOS[k].rotulo)])
	_choice("Estilo", styles, _auto_style, func(v: String) -> void: _auto_style = v)
	_choice("Misturar com", [["", "(nenhum)"]] + styles, _auto_style2, func(v: String) -> void: _auto_style2 = v)
	if not _auto_style2.is_empty():
		_num("Quanto do segundo estilo (%)", _auto_mix * 100.0, 0.0, 100.0, 5.0, func(v: float) -> void: _auto_mix = v / 100.0)
	var go := Style.accent_button("Dirigir esta cena", func() -> void:
		_checkpoint()
		var w := {_auto_style: 1.0 - (_auto_mix if not _auto_style2.is_empty() else 0.0)}
		if not _auto_style2.is_empty():
			w[_auto_style2] = float(w.get(_auto_style2, 0.0)) + _auto_mix
		var t0 := Time.get_ticks_msec()
		var res := AutoDirector.direct_scene(Forja.registry, project, scene_idx, AutoDirector.mix(w), int(Time.get_ticks_msec() % 100000))
		_dirty = true
		_say("Direção automática (%s): %d planos em %d ms. A luta é a mesma; só a câmera mudou." % [res.estilo, (res.planos as Array).size(), Time.get_ticks_msec() - t0], Style.OK)
		_load_scene())
	_right.add_child(go)
	var info: Dictionary = sc.get("direcao_auto", {})
	if info.is_empty():
		var hint := Style.label("Simula a cena (luta de verdade) e escolhe planos e cortes pelo estilo. As câmeras e cortes criados são editáveis; gerar de novo troca a direção anterior.", 12, Style.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right.add_child(hint)
		return
	_right.add_child(Style.label("Aplicada: %s, %d planos" % [info.get("estilo", ""), int(info.get("planos", 0))], 12, Style.GOLD))
	for l in (info.get("registro", []) as Array).slice(0, 12):
		var ll := Style.label("%5.1f s  %s" % [float(l.t), l.motivo], 11, Style.TEXT_DIM)
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right.add_child(ll)


func _inspect_scene_and_project() -> void:
	var sc := _scene()
	ForgeCommon.section(_right, "Cena")
	_text("Nome da cena", str(sc.nome), func(s: String) -> void: sc.nome = s)
	if _is_replay_scene():
		_replay_inspector(sc)
	else:
		_num("Duração (s)", float(sc.duracao), 1.0, 3600.0, 0.5, func(v: float) -> void: sc.duracao = v)
		var biomas := []
		for b in CinemaModel.BIOMAS:
			biomas.append([b, CinemaModel.BIOMA_ROTULO[b]])
		var cen: Dictionary = sc.cenario
		_choice("Cenário", biomas, str(cen.get("bioma", "cidade")), func(v: String) -> void: cen.bioma = v)
		_text("Semente do cenário", str(cen.get("seed", "")), func(s: String) -> void: cen.seed = s)
	var row := HBoxContainer.new()
	row.add_child(Style.button("Duplicar cena", func() -> void:
		_checkpoint()
		var cp: Dictionary = JSON.parse_string(JSON.stringify(sc))
		cp.id = ForjaUUID.v4().substr(0, 8)
		cp.nome = "%s (cópia)" % sc.nome
		(project.cenas as Array).insert(scene_idx + 1, cp)
		scene_idx += 1
		_dirty = true
		_load_scene(), 28))
	row.add_child(Style.button("Excluir cena", func() -> void:
		if (project.cenas as Array).size() <= 1:
			_say("A produção precisa de pelo menos uma cena.", Style.WARN)
			return
		_checkpoint()
		(project.cenas as Array).remove_at(scene_idx)
		scene_idx = maxi(scene_idx - 1, 0)
		_dirty = true
		_load_scene(), 28))
	_right.add_child(row)
	var mv := HBoxContainer.new()
	mv.add_child(Style.button("Mover ↑", func() -> void: _move_scene(-1), 28))
	mv.add_child(Style.button("Mover ↓", func() -> void: _move_scene(1), 28))
	_right.add_child(mv)
	_auto_direction_box(sc)
	ForgeCommon.section(_right, "Produção")
	_text("Nome", str(project.nome), func(s: String) -> void: project.nome = s)
	_text("Descrição", str(project.get("descricao", "")), func(s: String) -> void: project.descricao = s, true)
	var unis := []
	for u in Forja.registry.list_by_origin("universo"):
		unis.append([str(u.id), str(u.get("nome", u.id))])
	_choice("Regras de", unis, str(project.get("universo", "")), func(v: String) -> void: project.universo = v)
	var ctx := Style.label("Contexto: %s — cópias isoladas; nada do universo muda. Reconstituição, realidade alternativa e acontecimento canônico entram na etapa de integração com os universos vivos." % CinemaModel.CONTEXTO_ROTULO.laboratorio, 12, Style.TEXT_DIM)
	ctx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(ctx)
	_right.add_child(Style.button("Exportar legendas (SRT)", _export_srt, 28))


func _move_scene(d: int) -> void:
	var j := scene_idx + d
	if j < 0 or j >= (project.cenas as Array).size():
		return
	_checkpoint()
	var a: Dictionary = project.cenas[scene_idx]
	project.cenas[scene_idx] = project.cenas[j]
	project.cenas[j] = a
	scene_idx = j
	_dirty = true
	_load_scene()


# ------------------------------------------------------------------ câmera livre

func _viewport_input(ev: InputEvent) -> void:
	if not _free_cam:
		return
	if ev is InputEventMouseMotion and ((ev as InputEventMouseMotion).button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)) != 0:
		var r := (ev as InputEventMouseMotion).relative
		if (ev as InputEventMouseMotion).shift_pressed:
			var basis := stage.cam.global_transform.basis
			_orbit.pivot = (_orbit.pivot as Vector3) - basis.x * r.x * 0.01 * float(_orbit.dist) * 0.1 + basis.y * r.y * 0.01 * float(_orbit.dist) * 0.1
		else:
			_orbit.yaw = float(_orbit.yaw) - r.x * 0.008
			_orbit.pitch = clampf(float(_orbit.pitch) - r.y * 0.006, -1.45, 1.2)
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit.dist = maxf(0.5, float(_orbit.dist) * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit.dist = minf(400.0, float(_orbit.dist) * 1.1)


func _apply_orbit() -> void:
	var piv: Vector3 = _orbit.pivot
	var yaw := float(_orbit.yaw)
	var pitch := float(_orbit.pitch)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * float(_orbit.dist)
	stage.cam.global_position = piv + off
	stage.cam.look_at(piv, Vector3.UP)


func _key_from_view() -> void:
	if not _free_cam:
		_say("Ligue \"Câmera livre\", ajuste a vista e então grave a chave.", Style.TEXT_DIM)
		return
	_checkpoint()
	var tr := _track_for("camera", str(_sel.track))
	var p := stage.cam.global_position
	var a: Vector3 = _orbit.pivot
	CinemaModel.add_key(tr, {"t": stage.time(), "pos": [p.x, p.y, p.z], "alvo": [a.x, a.y, a.z], "fov": stage.cam.fov})
	_after_edit()
	_select("chave", str(tr.id), "%s#%d" % [tr.id, _key_index(tr, stage.time())])
	_say("Chave gravada em %s na %s." % [_clock(stage.time()), tr.nome], Style.OK)


# ------------------------------------------------------------------ nova produção

func _new_production_dialog() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Nova cinematográfica"
	dlg.ok_button_text = "Criar"
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 0)
	var nm := LineEdit.new()
	nm.placeholder_text = "nome da produção"
	v.add_child(Style.label("Nome", 13, Style.TEXT_DIM))
	v.add_child(nm)
	var kind := OptionButton.new()
	for k in CinemaModel.ASSISTENTES:
		kind.add_item(str(CinemaModel.ASSISTENTES[k]))
		kind.set_item_metadata(kind.item_count - 1, k)
	v.add_child(Style.label("Primeira cena (assistente)", 13, Style.TEXT_DIM))
	v.add_child(kind)
	var bio := OptionButton.new()
	for b in CinemaModel.BIOMAS:
		bio.add_item(str(CinemaModel.BIOMA_ROTULO[b]))
		bio.set_item_metadata(bio.item_count - 1, b)
	v.add_child(Style.label("Cenário", 13, Style.TEXT_DIM))
	v.add_child(bio)
	var picks: Array[OptionButton] = []
	var chars := Forja.listed("entidade").filter(func(d: Dictionary) -> bool: return not "objeto" in d.get("tags", []) and not "alvo" in d.get("tags", []))
	for n in 2:
		var o := OptionButton.new()
		for d in chars:
			o.add_item(Forja.registry.label_with_origin(d))
			o.set_item_metadata(o.item_count - 1, str(d.id))
		if o.item_count > n:
			o.select(n)
		v.add_child(Style.label("Personagem %d" % (n + 1), 13, Style.TEXT_DIM))
		v.add_child(o)
		picks.append(o)
	if chars.is_empty():
		v.add_child(Style.label("Você ainda não tem personagens seus (os exemplos estão escondidos). A cena começa vazia — ou mostre os exemplos nas Configurações.", 12, Style.WARN))
	dlg.add_child(v)
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		var p := CinemaModel.new_project(nm.text.strip_edges() if not nm.text.strip_edges().is_empty() else "Nova cinematográfica")
		var defs := []
		for o in picks:
			if o.item_count > 0:
				defs.append(Forja.registry.get_def(str(o.get_item_metadata(o.selected))))
		CinemaModel.template_scene(str(kind.get_item_metadata(kind.selected)) if not defs.is_empty() else "vazia", p, defs, str(bio.get_item_metadata(bio.selected)))
		_open_project(p)
		_dirty = true
		_say("Produção criada. Ela só vai para a biblioteca quando você salvar.", Style.OK)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered(Vector2i(560, 0))


# ------------------------------------------------------------------ exportação (§177–179)

func _export_srt() -> void:
	var srt := ""
	var off := 0.0
	var n := 1
	for sc in project.cenas:
		var part := CinemaTimeline.to_srt(sc, off, n)
		if not part.is_empty():
			srt += part + "\n"
			n += part.count(" --> ")
		off += float(sc.duracao)
	if srt.strip_edges().is_empty():
		_say("Nenhuma legenda ou fala escrita para exportar.", Style.TEXT_DIM)
		return
	var path := CinemaExport.unique_path(str(project.nome), "srt")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(srt)
	f.close()
	_say("Legendas em %s" % ProjectSettings.globalize_path(path), Style.OK)


func _export_dialog() -> void:
	var probs := CinemaModel.validate(project, Forja.registry)
	if not probs.is_empty():
		_say("Antes de exportar, resolva os avisos (painel à esquerda): %s" % probs[0], Style.WARN)
		return
	if _export_win != null and is_instance_valid(_export_win):
		_export_win.queue_free()
	_export_win = Window.new()
	_export_win.title = "Exportar vídeo"
	_export_win.size = Vector2i(620, 520)
	_export_win.close_requested.connect(func() -> void:
		if _job.is_empty():
			_export_win.queue_free())
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", Style.box(Style.PANEL, Style.LINE, 1, 6, 12))
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pc.add_child(v)
	_export_win.add_child(pc)
	var cfg: Dictionary = project.get("config", {})
	var res := OptionButton.new()
	for k in CinemaExport.RESOLUCOES:
		var r: Array = CinemaExport.RESOLUCOES[k]
		res.add_item("%s  (%d × %d)" % [k, r[0], r[1]])
		res.set_item_metadata(res.item_count - 1, r)
		if int(r[0]) == int(cfg.get("resolucao", [1280, 720])[0]):
			res.select(res.item_count - 1)
	var fps := OptionButton.new()
	for f in CinemaExport.FPS:
		fps.add_item("%d quadros por segundo" % f)
		fps.set_item_metadata(fps.item_count - 1, f)
		if int(f) == int(cfg.get("fps", 30)):
			fps.select(fps.item_count - 1)
	var ff := CinemaExport.ffmpeg_path()
	var fmt := OptionButton.new()
	for k in CinemaExport.FORMATOS:
		fmt.add_item(str(CinemaExport.FORMATOS[k]) + ("" if not k in ["mp4", "webm"] or not ff.is_empty() else " — FFmpeg não encontrado"))
		fmt.set_item_metadata(fmt.item_count - 1, k)
		if k in ["mp4", "webm"] and ff.is_empty():
			fmt.set_item_disabled(fmt.item_count - 1, true)
	var q := OptionButton.new()
	for k in CinemaExport.QUALIDADES:
		q.add_item(str(CinemaExport.QUALIDADES[k]))
		q.set_item_metadata(q.item_count - 1, k)
		if k == "final":
			q.select(q.item_count - 1)
	var which := OptionButton.new()
	which.add_item("A produção inteira (%d cenas, %s)" % [(project.cenas as Array).size(), _clock(_total_duration())])
	which.add_item("Só esta cena (%s)" % _scene().nome)
	for pair in [["Resolução", res], ["Quadros por segundo", fps], ["Formato", fmt], ["Qualidade", q], ["O que exportar", which]]:
		v.add_child(Style.label(str(pair[0]), 13, Style.TEXT_DIM))
		v.add_child(pair[1])
	var note := Style.label("A renderização abre uma janela separada da FORJA só com o palco e grava quadro a quadro (pode ser mais lenta que o tempo real). Os vídeos ficam em:\n%s" % ProjectSettings.globalize_path(CinemaExport.VIDEOS), 12, Style.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.visible = false
	v.add_child(bar)
	var info := Style.label("", 13, Style.TEXT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var row := HBoxContainer.new()
	var go := Style.accent_button("Renderizar", Callable(), 36)
	var cancel := Style.button("Cancelar renderização", Callable(), 36)
	cancel.visible = false
	var open_dir := Style.button("Abrir pasta dos vídeos", func() -> void:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CinemaExport.VIDEOS))
		OS.shell_open(ProjectSettings.globalize_path(CinemaExport.VIDEOS)), 36)
	row.add_child(go)
	row.add_child(cancel)
	row.add_child(open_dir)
	v.add_child(row)
	go.pressed.connect(func() -> void:
		var scenes: Array = range((project.cenas as Array).size()) if which.selected == 0 else [scene_idx]
		var prep := CinemaExport.prepare(project, scenes, {"nome": str(project.nome), "resolucao": res.get_item_metadata(res.selected),
			"fps": int(fps.get_item_metadata(fps.selected)), "formato": str(fmt.get_item_metadata(fmt.selected)), "qualidade": str(q.get_item_metadata(q.selected))})
		if not prep.ok:
			info.text = "Não foi possível: %s" % prep.erro
			return
		var pid := CinemaExport.launch(prep)
		if pid <= 0:
			info.text = "Não consegui abrir a instância de renderização."
			return
		_job = {"pid": pid, "prep": prep, "inicio": Time.get_ticks_msec(), "cenas": scenes}
		go.disabled = true
		cancel.visible = true
		bar.visible = true
		bar.max_value = float(prep.quadros)
		info.text = "Renderizando %d quadros…" % prep.quadros
		_poll_export(bar, info, go, cancel))
	cancel.pressed.connect(func() -> void:
		if _job.is_empty():
			return
		OS.kill(int(_job.pid))
		var out := str(_job.prep.saida)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(out))
		info.text = "Cancelado. O arquivo incompleto (que era novo) foi apagado; nada mais mudou."
		_job = {}
		go.disabled = false
		cancel.visible = false)
	add_child(_export_win)
	_export_win.popup_centered()


func _total_duration() -> float:
	var t := 0.0
	for sc in project.cenas:
		t += float(sc.duracao)
	return t


func _poll_export(bar: ProgressBar, info: Label, go: Button, cancel: Button) -> void:
	while not _job.is_empty() and is_instance_valid(bar):
		await get_tree().create_timer(0.5).timeout
		if _job.is_empty() or not is_instance_valid(bar):
			return
		var pr := CinemaExport.read_progress()
		var secs := (Time.get_ticks_msec() - int(_job.inicio)) / 1000.0
		if not pr.is_empty():
			bar.value = float(pr.get("quadro", 0))
			info.text = "Quadro %d de %d • cena %d de %d • %.0f s" % [int(pr.get("quadro", 0)), int(_job.prep.quadros), int(pr.get("cena", 0)) + 1, int(pr.get("cenas", 1)), secs]
			if str(pr.get("estado", "")) == "erro":
				info.text = "A renderização parou: %s" % pr.get("erro", "")
		if not OS.is_process_running(int(_job.pid)):
			var prep: Dictionary = _job.prep
			_job = {}
			cancel.visible = false
			go.disabled = false
			var chk := CinemaExport.inspect(str(prep.saida))
			if not bool(chk.get("ok", false)):
				info.text = "O vídeo não saiu: %s" % chk.get("erro", "arquivo vazio")
				return
			var msg := "Pronto: %d quadros (%.1f s a %d fps, %dx%d) em %.0f s.\n%s" % [int(chk.quadros), float(chk.get("duracao", float(chk.quadros) / float(prep.fps))), int(prep.fps), int(prep.resolucao[0]), int(prep.resolucao[1]), secs, ProjectSettings.globalize_path(str(prep.saida))]
			if int(chk.quadros) != int(prep.quadros):
				msg += "\nAtenção: esperava %d quadros." % int(prep.quadros)
			_export_srt()
			if str(prep.formato) in ["mp4", "webm"]:
				var dst := CinemaExport.unique_path(str(project.nome), str(prep.formato))
				var out := []
				var code := OS.execute(CinemaExport.ffmpeg_path(), CinemaExport.convert_args(str(prep.saida), dst, str(prep.formato)), out, true)
				msg += "\nConvertido pelo FFmpeg para %s: %s" % [str(prep.formato).to_upper(), ProjectSettings.globalize_path(dst) if code == 0 else "falhou (o AVI nativo continua lá)"]
			info.text = msg
			var exps: Array = project.get("exportacoes", [])
			exps.append({"arquivo": str(prep.saida), "quadros": int(chk.quadros), "fps": int(prep.fps), "resolucao": prep.resolucao, "em": DefTypes.now_iso()})
			project.exportacoes = exps
			_dirty = true
			return
