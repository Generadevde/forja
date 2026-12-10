class_name CinemaStage
extends Node3D
## Palco do Cinema (§142, §150, §171, §174): mostra UMA cena de uma produção — cenário, atores
## (o mesmo visual do jogo), efeitos de poder (o mesmo VfxRuntime), câmera da timeline, luz e
## textos. A lógica é do CinemaPlayback; aqui é só apresentação.
##
## Dois modos de mostrar:
##   ao vivo  — reprodução/exportação: a simulação anda e o palco mostra o mundo como está;
##   amostra  — cursor arrastado num trecho já simulado: poses gravadas, efeitos escondidos,
##              nada da simulação roda (busca temporal sem repetir golpes nem poderes).

signal time_changed(t: float)

var registry: ContentRegistry
var project: Dictionary = {}
var scene_index := 0
var playback: CinemaPlayback
var cam: Camera3D
var playing := false
var speed := 1.0
var placeholders := true            # prévia mostra "(escreva a fala)"; o vídeo não
var effects := true                 # efeitos de poder (testes sem árvore desligam)
var _set: Node3D                    # cenário (refeito ao trocar de cena)
var _actors_root: Node3D
var _vfx: VfxRuntime
var _wfx: WorldEffectsView
var _visuals: Dictionary = {}        # uid -> Node3D
var _env: Environment
var _sun: DirectionalLight3D
var _base_light := {}
var _ui: CanvasLayer
var _texts: Dictionary = {}          # estilo -> Label
var _scrub_t := -1.0                 # >= 0: mostrando amostra (estado vivo "sujo")
var _dirty := false
var _vfx_shown := true


func setup(reg: ContentRegistry) -> void:
	registry = reg
	cam = Camera3D.new()
	cam.name = "CameraCinema"
	cam.current = true
	cam.near = 0.05
	cam.far = 900.0
	add_child(cam)
	_actors_root = Node3D.new()
	_actors_root.name = "Atores"
	add_child(_actors_root)
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	for st in ["titulo", "legenda", "local", "creditos", "fala"]:
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", Color("#FFF0F5"))
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.95))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.visible = false
		_ui.add_child(l)
		_texts[st] = l


## Carrega a cena `idx` da produção e mostra o instante zero.
func load_scene(p: Dictionary, idx: int) -> void:
	project = p
	scene_index = clampi(idx, 0, maxi((p.get("cenas", []) as Array).size() - 1, 0))
	if playback != null:
		playback.dispose()
	_clear_visuals()
	playback = CinemaPlayback.new(registry, project, scene_index)
	playback.world_created = _on_world_created
	playback.world_disposing = _on_world_disposing
	playback.reset()
	_build_set()
	playing = false
	_scrub_t = -1.0
	_dirty = false
	_show_live()


## Efeitos visíveis agora (falso na amostra: nada roda enquanto o cursor é arrastado).
func effects_visible() -> bool:
	return _vfx_shown


func scene() -> Dictionary:
	return playback.scene if playback != null else {}


func time() -> float:
	return _scrub_t if _scrub_t >= 0.0 else (playback.t if playback != null else 0.0)


func _build_set() -> void:
	if _set != null:
		_set.queue_free()
	_set = Node3D.new()
	_set.name = "Cenario"
	add_child(_set)
	var ar := playback.arena.duplicate(true)
	var est := registry.get_def(str(project.get("estilo_visual", ""))) if not str(project.get("estilo_visual", "")).is_empty() else {}
	if est.is_empty():
		var uni := registry.get_def(str(project.get("universo", "")))
		est = registry.get_def(str(uni.get("estilo_visual", ""))) if not uni.is_empty() else {}
	if not est.is_empty():
		ar.estilo = est
	var built: Dictionary
	if PlanetSet.has_planet(ar):
		# gravada no Meu Universo: céu e sol do lugar, o chão do planeta e as cidades de perto
		built = ArenaBuilder.environment(_set, ar, true)
		PlanetSet.build_visuals(_set, ar)
	else:
		built = ArenaBuilder.build(_set, ar)
	_env = built.get("ambiente")
	_sun = built.get("sol")
	_base_light = {"sol": _sun.light_energy, "cor_sol": _sun.light_color, "ambiente": _env.ambient_light_energy, "exposicao": _env.tonemap_exposure}


func _on_world_created(w: SimWorld) -> void:
	_clear_visuals()
	w.entity_added.connect(_on_entity_added)
	w.entity_removed.connect(_on_entity_removed)
	w.entity_changed.connect(_on_entity_changed)
	if not effects:
		return
	_vfx = VfxRuntime.new()
	_vfx.name = "Vfx"
	add_child(_vfx)
	_vfx.setup(w, cam)
	_vfx.show_numbers = false
	_wfx = WorldEffectsView.new()
	add_child(_wfx)
	_wfx.setup(w)


func _on_world_disposing(w: SimWorld) -> void:
	for sig in [w.entity_added, w.entity_removed, w.entity_changed]:
		for c in (sig as Signal).get_connections():
			(sig as Signal).disconnect(c.callable)
	_clear_visuals()


func _clear_visuals() -> void:
	for uid in _visuals:
		if is_instance_valid(_visuals[uid]):
			(_visuals[uid] as Node).queue_free()
	_visuals.clear()
	for n in [_vfx, _wfx]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_vfx = null
	_wfx = null


func _on_entity_added(e: EntityState) -> void:
	var vis := VisualRegistry.create_actor(e, e.def.get("corpo", {}))
	_actors_root.add_child(vis)
	_visuals[e.uid] = vis


func _on_entity_changed(e: EntityState) -> void:
	_on_entity_removed(e)
	_on_entity_added(e)


func _on_entity_removed(e: EntityState) -> void:
	if _visuals.has(e.uid):
		if is_instance_valid(_visuals[e.uid]):
			(_visuals[e.uid] as Node).queue_free()
		_visuals.erase(e.uid)


# ------------------------------------------------------------------ tempo

## Reprodução/exportação: anda `dt` (vezes a velocidade) e mostra.
func advance(dt: float) -> void:
	if playback == null:
		return
	if _dirty:
		prepare_live()
	playback.advance(dt * speed)
	_show_live()
	time_changed.emit(playback.t)


## Antes de reproduzir a partir de onde o cursor está: o estado de verdade naquele instante.
func prepare_live() -> void:
	var at := time()
	if _dirty:
		playback.reset()
	playback.simulate_to(at)
	_scrub_t = -1.0
	_dirty = false
	_show_live()


## Arrastar o cursor: trecho já simulado = amostra (nada roda); adiante = simula até lá.
func scrub(t: float) -> void:
	if playback == null:
		return
	var at := clampf(t, 0.0, playback.duration())
	var pose := playback.pose_at(at)
	if pose.is_empty():
		if _dirty:
			playback.reset()
			_dirty = false
		playback.simulate_to(at)
		_scrub_t = -1.0
		_show_live()
	else:
		_scrub_t = at
		_dirty = true
		_show_pose(pose, at)
	time_changed.emit(at)


func _show_live() -> void:
	_vfx_shown = true
	if _vfx != null:
		_vfx.visible = true
	if _wfx != null:
		_wfx.visible = true
	for uid in _visuals:
		var v: Node3D = _visuals[uid]
		var e := _entity(int(uid))
		if e != null and is_instance_valid(v):
			v.visible = not bool(e.memory.get("cinema_oculto", false))
	_present(playback.t, func(aid: String) -> Dictionary: return playback.actor_info(aid))


## Poses gravadas nos corpos (só para desenhar; o estado de verdade é refeito ao reproduzir).
func _show_pose(pose: Dictionary, at: float) -> void:
	_vfx_shown = false
	if _vfx != null:
		_vfx.visible = false
	if _wfx != null:
		_wfx.visible = false
	for aid in playback.actors:
		var e: EntityState = playback.actors[aid]
		if e == null or not pose.has(aid):
			continue
		var r: Array = pose[aid]
		e.position = Vector3(float(r[0]), float(r[1]), float(r[2]))
		e.facing = Vector3(float(r[3]), 0.0, float(r[4])).normalized()
		e.velocity = Vector3(float(r[5]), float(r[6]), float(r[7]))
		e.on_ground = float(r[8]) > 0.5
		var v: Node3D = _visuals.get(e.uid)
		if v != null and is_instance_valid(v):
			v.visible = float(r[9]) < 0.5
	_present(at, func(aid: String) -> Dictionary:
		if not pose.has(aid):
			return {}
		var r: Array = pose[aid]
		var e: EntityState = playback.actors.get(aid)
		return {"pos": Vector3(float(r[0]), float(r[1]), float(r[2])), "altura": e.height if e != null else 1.8})


func _entity(uid: int) -> EntityState:
	for e in playback.world.entities:
		if e.uid == uid:
			return e
	return null


## Câmera, luz e textos no instante t (trilhas avaliáveis).
func _present(t: float, actor_pos: Callable) -> void:
	var sc := playback.scene
	# Rosto e pose de direção (só apresentação; vale igual reproduzindo ou arrastando o cursor).
	var vis := CinemaModel.visual_at(sc, t)
	for aid in playback.actors:
		var e: EntityState = playback.actors[aid]
		if e == null:
			continue
		var v: Dictionary = vis.get(aid, {})
		if v.has("emocao"):
			e.memory.emocao = v.emocao
		else:
			e.memory.erase("emocao")
		if v.has("pose"):
			e.memory.cinema_pose = v.pose
		else:
			e.memory.erase("cinema_pose")
	var pose := CinemaTimeline.camera_at(sc, t, actor_pos)
	if not pose.is_empty():
		var p: Vector3 = pose.pos
		var a: Vector3 = pose.alvo
		# O palco fica na origem: local = global (funciona também fora da árvore, nos testes).
		var basis := cam.transform.basis
		if p.distance_to(a) > 0.01:
			var up := Vector3.UP if absf((a - p).normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			basis = Basis.looking_at(a - p, up)
		cam.transform = Transform3D(basis, p)
		cam.fov = float(pose.fov)
	var lt := CinemaTimeline.light_at(sc, t)
	if _sun != null and _env != null:
		_sun.light_energy = float(lt.get("sol", _base_light.sol))
		_sun.light_color = lt.get("cor_sol", _base_light.cor_sol)
		_env.ambient_light_energy = float(lt.get("ambiente", _base_light.ambiente))
		_env.tonemap_exposure = float(lt.get("exposicao", _base_light.exposicao))
	_show_texts(CinemaTimeline.texts_at(sc, t, placeholders))


func _show_texts(list: Array) -> void:
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	var hgt := vs.y
	for k in _texts:
		(_texts[k] as Label).visible = false
	var falas := PackedStringArray()
	var fala_alpha := 0.0
	for it in list:
		var st := str(it.estilo)
		if st == "fala":
			falas.append("%s: %s" % [it.quem, it.texto])
			fala_alpha = maxf(fala_alpha, float(it.alpha))
			continue
		var l: Label = _texts.get(st)
		if l == null:
			continue
		l.text = str(it.texto)
		l.modulate.a = float(it.alpha)
		l.visible = true
	if not falas.is_empty():
		var lf: Label = _texts.fala
		lf.text = "\n".join(falas)
		lf.modulate.a = fala_alpha
		lf.visible = true
	_layout(_texts.titulo, Rect2(vs.x * 0.08, hgt * 0.30, vs.x * 0.84, hgt * 0.3), hgt * 0.085, true)
	_layout(_texts.creditos, Rect2(vs.x * 0.1, hgt * 0.15, vs.x * 0.8, hgt * 0.7), hgt * 0.05, false)
	_layout(_texts.local, Rect2(vs.x * 0.05, hgt * 0.06, vs.x * 0.6, hgt * 0.08), hgt * 0.035, false)
	(_texts.local as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_layout(_texts.legenda, Rect2(vs.x * 0.1, hgt * 0.80, vs.x * 0.8, hgt * 0.14), hgt * 0.04, false)
	_layout(_texts.fala, Rect2(vs.x * 0.1, hgt * (0.70 if (_texts.legenda as Label).visible else 0.80), vs.x * 0.8, hgt * 0.14), hgt * 0.04, false)


func _layout(l: Label, r: Rect2, font_px: float, bold: bool) -> void:
	l.position = r.position
	l.size = r.size
	l.add_theme_font_size_override("font_size", maxi(10, roundi(font_px)))
	l.add_theme_constant_override("outline_size", maxi(2, roundi(font_px * (0.12 if bold else 0.08))))


## Qualidade de exportação/prévia (§180–181): só apresentação, não muda o jogo normal.
func apply_quality(q: String) -> void:
	var vp := get_viewport()
	match q:
		"rascunho":
			vp.msaa_3d = Viewport.MSAA_DISABLED
			if _sun != null:
				_sun.shadow_enabled = false
			if _env != null:
				_env.glow_enabled = false
		"previa":
			vp.msaa_3d = Viewport.MSAA_2X
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			if _sun != null:
				_sun.shadow_enabled = true
				_sun.directional_shadow_max_distance = 120.0


func _exit_tree() -> void:
	if playback != null:
		playback.dispose()
		playback = null
