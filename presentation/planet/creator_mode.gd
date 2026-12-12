class_name CreatorMode
extends Node3D
## Modo criador dentro do Meu Universo (Etapa 9, FM-01 a FM-04; pedido de mundos, seção 19): sem
## trocar de tela, você voa, não leva dano e mexe no terreno com pincéis apontando a mira.
## Botão esquerdo aplica (segure); roda do mouse muda o tamanho; Shift + roda muda a força (ou a
## densidade da vegetação); 1 a 0 trocam a ferramenta; R troca a opção (qual bioma, qual chão,
## qual vegetação); botão direito pega a altura para o "Aplainar"; L trava ou destrava a área sob a
## mira (seção 18: nada mexe dentro dela); Ctrl+Z desfaz, Ctrl+Y refaz; T pausa ou solta o tempo do
## universo. Cada pincelada (do apertar ao soltar) é uma ação do desfazer e é gravada no mundo quando
## termina.

const TOOLS := [["levantar", "Levantar"], ["abaixar", "Abaixar"], ["aplainar", "Aplainar"], ["suavizar", "Suavizar"], ["cavar", "Cavar"], ["ruido", "Textura natural"],
	["pintar", "Pintar"], ["vegetacao", "Vegetação"], ["agua", "Água e estradas"], ["restaurar", "Restaurar o natural"], ["clima", "Clima e luz"]]
const TEMPO_ROT := ["natural", "limpo", "nublado", "chuva", "tempestade", "neve", "neblina", "cinzas"]
const HORAS := [-1.0, 6.0, 9.0, 12.0, 15.0, 18.0, 21.0, 0.0]
const BIOMA_ROT := ["Campo", "Floresta", "Pântano", "Deserto", "Praia", "Neve", "Montanha", "Vulcânico"]
const CHAO_ROT := ["Grama", "Terra", "Areia", "Pedra", "Neve"]
const OPCOES := {
	"pintar": ["Bioma: Campo", "Bioma: Floresta", "Bioma: Pântano", "Bioma: Deserto", "Bioma: Praia", "Bioma: Neve", "Bioma: Montanha", "Bioma: Vulcânico",
		"Chão: Grama", "Chão: Terra", "Chão: Areia", "Chão: Pedra", "Chão: Neve", "Apagar a pintura (bioma e chão)"],
	"vegetacao": ["Árvores", "Arbustos", "Capim", "Apagar toda a vegetação", "Natural (apagar a pintura)"],
	"agua": ["Lago (enche até a altura)", "Rio (arraste o caminho)", "Apagar a água", "Estrada (arraste o caminho)", "Caminho de terra (arraste o caminho)", "Apagar a estrada"],
}
const RATE := 0.16                 # segundos entre passadas com o botão apertado
const REACH := 600.0

var pm: Node                        # PlanetMode
var active := false
var tool := 0
var radius := 24.0
var force := 3.0
var density := 1.0                  # vegetação: 0 = nada, 1 = normal, até 5
var option := {"pintar": 1, "vegetacao": 0, "agua": 0}
var c_tempo := 3                  # Clima e luz: índice em TEMPO_ROT (chuva)
var c_hora := 0                   # índice em HORAS (o ciclo do dia)
var _path: Array = []                 # rio sendo desenhado (direções)
var _path_mesh: MeshInstance3D
var time_paused := true
var target_h := 0.0
var has_target := false
var history := CreatorHistory.new()
var strokes := 0
var _acc := {}
var _stroking := false
var _cool := 0.0
var _prev_lmb := false
var _was_flying := false
var _ring: MeshInstance3D
var _bar: PanelContainer
var _bar_lbl: Label
var _hit := Vector3.ZERO
var _has_hit := false
var _locks_mesh: MeshInstance3D
var _lock_draw_t := 0.0


func setup(planet_mode: Node, ui_layer: CanvasLayer) -> void:
	pm = planet_mode
	_ring = MeshInstance3D.new()
	_ring.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffd84a")
	m.no_depth_test = true
	_ring.material_override = m
	_ring.visible = false
	add_child(_ring)
	_locks_mesh = MeshInstance3D.new()
	_locks_mesh.mesh = ImmediateMesh.new()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color("#ff5a4a")
	lm.no_depth_test = true
	_locks_mesh.material_override = lm
	_locks_mesh.visible = false
	add_child(_locks_mesh)
	_path_mesh = MeshInstance3D.new()
	_path_mesh.mesh = ImmediateMesh.new()
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color("#5ac8ff")
	pmat.no_depth_test = true
	_path_mesh.material_override = pmat
	add_child(_path_mesh)
	_bar = PanelContainer.new()
	_bar.add_theme_stylebox_override("panel", Style.box(Color("#0f0c12e6"), Color("#ffd84a"), 1, 6, 8))
	_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_bar.position = Vector2(-370, 150)
	_bar.custom_minimum_size = Vector2(740, 0)
	_bar.visible = false
	_bar_lbl = Style.label("", 13, Style.TEXT)
	_bar_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bar.add_child(_bar_lbl)
	ui_layer.add_child(_bar)


func toggle(e: EntityState) -> void:
	set_active(not active, e)


func set_active(on: bool, e: EntityState) -> void:
	if on == active:
		return
	active = on
	_bar.visible = on
	_ring.visible = false
	if e != null:
		if on:
			_was_flying = e.flying
			e.flying = true
			e.memory["modo_criador"] = true       # sem dano enquanto cria (CombatResolver)
		else:
			e.memory.erase("modo_criador")
			if not _was_flying and e.controller == "jogador":
				e.flying = false
	if not on:
		_end_stroke()
		sel = []
		if pm != null and pm.build_view != null:
			pm.build_view.set_ghost(false)
			pm.build_view.set_selection([])
	if pm != null and pm.hud != null:
		pm.hud.creator_hints = on
		pm.hud.creator_build = on and building()
	_refresh_bar()


func tool_id() -> String:
	return str(TOOLS[tool][0])


## Teclas do modo (a Arena manda os eventos para cá primeiro). Devolve true se usou o evento.
func handle_input(event: InputEvent) -> bool:
	if not active:
		return false
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_TAB:
		set_toolset("construir" if toolset == "terreno" else "terreno")
		return true
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).ctrl_pressed and (event as InputEventKey).keycode in [KEY_Z, KEY_Y]:
		if (event as InputEventKey).keycode == KEY_Z:
			undo()
		else:
			redo()
		return true
	if building():
		return _build_keys(event)
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).keycode
		if (k >= KEY_1 and k <= KEY_9) or k == KEY_0 or k == KEY_MINUS:
			tool = 10 if k == KEY_MINUS else (9 if k == KEY_0 else k - KEY_1)
			_refresh_bar()
			return true
		if k == KEY_R and tool_id() == "clima":
			c_tempo = (c_tempo + (TEMPO_ROT.size() - 1 if (event as InputEventKey).shift_pressed else 1)) % TEMPO_ROT.size()
			_refresh_bar()
			return true
		if k == KEY_U and tool_id() == "clima":
			c_hora = (c_hora + (HORAS.size() - 1 if (event as InputEventKey).shift_pressed else 1)) % HORAS.size()
			_refresh_bar()
			return true
		if k == KEY_R and OPCOES.has(tool_id()):
			var nop := (OPCOES[tool_id()] as Array).size()
			option[tool_id()] = (int(option[tool_id()]) + (nop - 1 if (event as InputEventKey).shift_pressed else 1)) % nop
			_refresh_bar()
			return true
		if k == KEY_L and _has_hit:
			toggle_lock(_dir_of(_hit))
			return true
		if k == KEY_Z and (event as InputEventKey).ctrl_pressed:
			undo()
			return true
		if k == KEY_Y and (event as InputEventKey).ctrl_pressed:
			redo()
			return true
		if k == KEY_T:
			time_paused = not time_paused
			_refresh_bar()
			return true
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var up := mb.button_index == MOUSE_BUTTON_WHEEL_UP
			if mb.shift_pressed and tool_id() == "vegetacao":
				density = clampf(density + (0.25 if up else -0.25), 0.25, 5.0)
			elif mb.shift_pressed:
				force = clampf(force * (1.25 if up else 0.8), 0.25, 40.0)
			else:
				radius = clampf(radius * (1.2 if up else 1.0 / 1.2), 4.0, 400.0)
			_refresh_bar()
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT and _has_hit:
			target_h = pm.terrain.height_dir(pm.uw.dir_of(_hit) if pm.uw != null else PlanetMath.normalized(pm.frame.to_global(_hit)))
			has_target = true
			_refresh_bar()
			return true
	return false


## Chamado pela Arena a cada quadro de física no lugar de golpes e poderes.
func gather(origin: Vector3, dir: Vector3, lmb: bool, dt: float, ignore: EntityState) -> void:
	if building():
		_draw_locks(dt)
		_gather_build(origin, dir, lmb)
		_prev_lmb = lmb
		return
	var hit: Dictionary = pm.world.raycast(origin, dir, REACH, ignore)
	_has_hit = hit.get("pos") is Vector3 and (hit.pos as Vector3).distance_to(origin) < REACH - 1.0
	if _has_hit:
		_hit = hit.pos
	_draw_ring()
	_draw_locks(dt)
	_cool -= dt
	if tool_id() == "agua":
		_gather_water(lmb)
		_prev_lmb = lmb
		return
	if tool_id() == "clima":
		if lmb and not _prev_lmb and _has_hit:
			apply_climate_at(_dir_of(_hit))
		_prev_lmb = lmb
		return
	if lmb and _has_hit:
		if not _prev_lmb:
			_stroking = true
			_acc = {}
			if tool_id() == "aplainar" and not has_target:
				target_h = pm.terrain.height_dir(_dir_of(_hit))
		if _stroking and _cool <= 0.0:
			_cool = RATE
			apply_at(_dir_of(_hit))
	elif not lmb and _prev_lmb:
		_end_stroke()
	_prev_lmb = lmb


func _dir_of(local: Vector3) -> PackedFloat64Array:
	return PlanetMath.normalized(pm.frame.to_global(local))


## Uma passada da ferramenta atual nesta direção (também usada por testes e capturas).
func apply_at(d: PackedFloat64Array) -> void:
	var st: WorldStore = pm.store
	var keys: Array = pm.terrain.chunks_touching(d, clampf(radius, 2.0, 600.0))
	var miss := keys.filter(func(k: int) -> bool: return not _acc.has(k))
	CreatorHistory.merge_before(_acc, pm.terrain.snapshot(miss))
	var r: Dictionary
	match tool_id():
		"pintar":
			var opt := int(option.pintar)
			if opt < BIOMA_ROT.size():
				r = st.paint_terrain("bioma", opt + 1, d, radius)
			elif opt < BIOMA_ROT.size() + CHAO_ROT.size():
				r = st.paint_terrain("chao", opt - BIOMA_ROT.size() + 1, d, radius)
			else:
				var ks: Array = st.paint_terrain("bioma", 0, d, radius).chaves
				ks.append_array(st.paint_terrain("chao", 0, d, radius).chaves)
				r = {"chaves": ks}
		"vegetacao":
			var o := int(option.vegetacao)
			if o <= 2:
				r = st.paint_terrain(str(["arvores", "arbustos", "capim"][o]), PlanetTerrain.veg_value(density), d, radius)
			else:
				var all := []
				for layer in ["arvores", "arbustos", "capim"]:
					all.append_array(st.paint_terrain(layer, PlanetTerrain.veg_value(0.0) if o == 3 else 0, d, radius).chaves)
				r = {"chaves": all}
		"restaurar":
			r = st.restore_terrain(d, radius, force)
		_:
			r = st.brush_terrain(tool_id(), d, radius, force, target_h)
	_refresh_ground(r.chaves)


# ------------------------------------------------------------------ água (FM-05)

## Lago: um clique (nível = a altura escolhida com o botão direito, ou 2 m acima do chão clicado).
## Rio: segure e arraste; ao soltar, o rio nasce no ponto mais alto do caminho. Apagar: um clique.
func _gather_water(lmb: bool) -> void:
	var o := int(option.agua)
	if o in [1, 3, 4]:
		if lmb and _has_hit:
			var d := _dir_of(_hit)
			if _path.is_empty() or pm.terrain.spec.radius() * PlanetMath.angle(PlanetMath.of(_path[_path.size() - 1]), d) > 6.0:
				_path.append(PlanetMath.to_array(d))
				_draw_path()
		elif not lmb and _prev_lmb:
			if o == 1:
				finish_river()
			else:
				finish_road("estrada" if o == 3 else "caminho")
		return
	if lmb and not _prev_lmb and _has_hit:
		if o == 0:
			make_lake_at(_dir_of(_hit))
		elif o == 2:
			erase_water_at(_dir_of(_hit))
		else:
			erase_road_at(_dir_of(_hit))


func make_lake_at(d: PackedFloat64Array) -> void:
	var lv: float = target_h if has_target else (pm.terrain as PlanetTerrain).height_dir(d) + 2.0
	_water_action("Lago", func() -> Dictionary: return pm.store.make_lake(d, radius, lv))


func finish_river() -> void:
	var path := _path.duplicate()
	_path = []
	_draw_path()
	if path.size() < 2:
		if pm.hud != null:
			pm.hud.toast("Arraste com o botão apertado para desenhar o rio.", Style.TEXT_DIM, 2.0)
		return
	var wd := clampf(radius * 0.5, 2.0, 60.0)
	var pf := clampf(force, 0.5, 10.0)
	_water_action("Rio", func() -> Dictionary: return pm.store.make_river(path, wd, pf))


## Estrada ou caminho desenhado: o chão é assentado sob ela; sobre água vira ponte (FM-10).
func finish_road(tipo: String) -> void:
	var path := _path.duplicate()
	_path = []
	_draw_path()
	if path.size() < 2:
		if pm.hud != null:
			pm.hud.toast("Arraste com o botão apertado para desenhar a estrada.", Style.TEXT_DIM, 2.0)
		return
	_road_action("Estrada" if tipo == "estrada" else "Caminho de terra", func() -> Dictionary: return pm.store.make_road(path, tipo))


func erase_road_at(d: PackedFloat64Array) -> void:
	var R: float = (pm.terrain as PlanetTerrain).spec.radius()
	var found := ""
	for rd in (pm.terrain as PlanetTerrain).drawn_roads:
		for p in rd.pontos:
			if R * PlanetMath.angle(PlanetMath.of(p), d) < float(rd.largura) * 0.5 + 4.0:
				found = str(rd.id)
				break
		if not found.is_empty():
			break
	if found.is_empty():
		if pm.hud != null:
			pm.hud.toast("Não há estrada desenhada aqui (as geradas entre os lugares não se apagam).", Style.TEXT_DIM, 2.5)
		return
	_road_action("Apagar estrada", func() -> Dictionary:
		pm.store.remove_road(found)
		return {"chaves": [], "antes": {}})


## Como `_water_action`, para as estradas desenhadas.
func _road_action(lbl: String, op: Callable) -> void:
	var st: WorldStore = pm.store
	var r0 := st.roads()
	var r: Dictionary = op.call()
	if r.is_empty():
		if pm.hud != null:
			pm.hud.toast("Não deu para fazer a estrada aqui.", Style.WARN, 2.0)
		return
	var keys: Array = r.get("chaves", [])
	var before: Dictionary = r.get("antes", {})
	var after: Dictionary = pm.terrain.snapshot(keys)
	var r1 := st.roads()
	var me := self
	history.push(lbl, func() -> void:
		st.restore_snapshot(before)
		st.set_roads(r0)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change(), func() -> void:
		st.restore_snapshot(after)
		st.set_roads(r1)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change())
	strokes += 1
	_refresh_ground(keys)
	_after_change()
	if pm.hud != null:
		pm.hud.toast(lbl + " feita.", Style.GOLD, 2.0)
	_refresh_bar()


func erase_water_at(d: PackedFloat64Array) -> void:
	var b: Dictionary = (pm.terrain as PlanetTerrain).water.body_at(d)
	if b.is_empty():
		if pm.hud != null:
			pm.hud.toast("Não há água do criador aqui (o mar some subindo o chão acima de 0).", Style.TEXT_DIM, 2.5)
		return
	var id := str(b.id)
	_water_action("Apagar água", func() -> Dictionary:
		pm.store.remove_water(id)
		return {"chaves": [], "antes": {}})


## Faz a ação de água e põe no desfazer (terreno mexido + lista de águas, antes e depois).
func _water_action(lbl: String, op: Callable) -> void:
	var st: WorldStore = pm.store
	var w0 := st.waters()
	var r: Dictionary = op.call()
	if r.is_empty():
		if pm.hud != null:
			pm.hud.toast("Não deu para fazer a água aqui.", Style.WARN, 2.0)
		return
	var keys: Array = r.get("chaves", [])
	var before: Dictionary = r.get("antes", {})
	var after: Dictionary = pm.terrain.snapshot(keys)
	var w1 := st.waters()
	var me := self
	history.push(lbl, func() -> void:
		st.restore_snapshot(before)
		st.set_waters(w0)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change(), func() -> void:
		st.restore_snapshot(after)
		st.set_waters(w1)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change())
	strokes += 1
	_refresh_ground(keys)
	_after_change()
	if pm.hud != null:
		var body: Dictionary = r.get("corpo", {})
		var extra := ""
		if str(body.get("tipo", "")) == "rio" and int(body.get("quedas", 0)) > 0:
			extra = " — com %d cachoeira(s)" % int(body.quedas)
		pm.hud.toast(lbl + " feito" + extra + ".", Style.GOLD, 2.0)
	_refresh_bar()


func _draw_path() -> void:
	var im: ImmediateMesh = _path_mesh.mesh
	im.clear_surfaces()
	if _path.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in _path:
		var lp: Vector3 = pm.frame.to_local(PlanetMath.scale(PlanetMath.of(p), pm.terrain.spec.radius()))
		lp.y = pm.world.ground_at(lp.x, lp.z) + 0.6
		im.surface_add_vertex(lp)
	im.surface_end()


## Trava a área sob a mira (com o tamanho atual) ou destrava a que está ali. Entra no desfazer.
func toggle_lock(d: PackedFloat64Array) -> void:
	var st: WorldStore = pm.store
	var r := radius
	var res := st.toggle_lock(d, r)
	history.push("Travar área" if bool(res.travou) else "Destravar área", func() -> void: st.toggle_lock(d, r), func() -> void: st.toggle_lock(d, r))
	if pm.hud != null:
		pm.hud.toast(("Área travada (%d m): nada do modo criador mexe nela." % int(round(r))) if bool(res.travou) else "Área destravada.", Style.GOLD, 2.5)
	_lock_draw_t = 0.0
	_refresh_bar()


func _refresh_ground(keys: Array) -> void:
	if keys.is_empty():
		return
	pm.ground.invalidate(keys)
	pm.view.refresh(keys)


func _end_stroke() -> void:
	if not _stroking and _acc.is_empty():
		return
	_stroking = false
	if _acc.is_empty():
		return
	var before := _acc
	var keys: Array = before.keys()
	var after: Dictionary = pm.terrain.snapshot(keys)
	var st: WorldStore = pm.store
	var me := self
	var lbl := str(TOOLS[tool][1]) + ((": " + str(OPCOES[tool_id()][int(option[tool_id()])])) if OPCOES.has(tool_id()) else "")
	history.push(lbl, func() -> void:
		st.restore_snapshot(before)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change(), func() -> void:
		st.restore_snapshot(after)
		st.flush_grids()
		me._refresh_ground(keys)
		me._after_change())
	_acc = {}
	strokes += 1
	st.flush_grids()
	_after_change()
	_refresh_bar()


## O chão mudou de vez: os pontos de interesse de perto se assentam de novo; a água se redesenha.
func _after_change() -> void:
	if pm.water_view != null:
		pm.water_view.changed()
	if pm.road_view != null:
		pm.road_view.changed()
	if pm.points_view != null and pm.points_view.points != null:
		pm.points_view.reseat()


func undo() -> void:
	_end_stroke()
	var what := history.undo()
	if pm.hud != null:
		pm.hud.toast(("Desfeito: %s" % what) if not what.is_empty() else "Nada para desfazer.", Style.TEXT_DIM, 1.5)
	_refresh_bar()


func redo() -> void:
	_end_stroke()
	var what := history.redo()
	if pm.hud != null:
		pm.hud.toast(("Refeito: %s" % what) if not what.is_empty() else "Nada para refazer.", Style.TEXT_DIM, 1.5)
	_refresh_bar()


## As áreas travadas perto, em vermelho (redesenhadas a cada meio segundo).
func _draw_locks(dt: float) -> void:
	_locks_mesh.visible = active
	_lock_draw_t -= dt
	if not active or _lock_draw_t > 0.0:
		return
	_lock_draw_t = 0.5
	var im: ImmediateMesh = _locks_mesh.mesh
	im.clear_surfaces()
	var spec: PlanetSpec = pm.terrain.spec
	for lk in pm.store.locks():
		var lp: Vector3 = pm.frame.to_local(PlanetMath.scale(lk[0], spec.radius()))
		var rr := float(lk[1])
		if Vector2(lp.x, lp.z).length() - rr > 1500.0:
			continue
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for i in 49:
			var a := TAU * float(i) / 48.0
			var p := lp + Vector3(cos(a), 0.0, sin(a)) * rr
			p.y = pm.world.ground_at(p.x, p.z) + 0.5
			im.surface_add_vertex(p)
		im.surface_end()


func _draw_ring() -> void:
	_ring.visible = active and _has_hit
	if not _ring.visible:
		return
	var im: ImmediateMesh = _ring.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 49:
		var a := TAU * float(i) / 48.0
		var p := _hit + Vector3(cos(a), 0.0, sin(a)) * radius
		p.y = pm.world.ground_at(p.x, p.z) + 0.35
		im.surface_add_vertex(p)
	im.surface_end()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(_hit + Vector3.UP * 0.3)
	im.surface_add_vertex(_hit + Vector3.UP * (2.0 + radius * 0.15))
	im.surface_end()


func _refresh_bar() -> void:
	if _bar_lbl == null:
		return
	if building() and city_mode:
		var cc: Dictionary = WorldBuilds.cfg().get("cidades", {})
		var tam := str(_city_sizes()[c_tam])
		var est := str(_city_styles()[c_est])
		var cul := "a do lugar" if c_cult == 0 else str(ProcLibrary.shared().section("culturas").get(_city_cultures()[c_cult - 1], {}).get("nome", _city_cultures()[c_cult - 1]))
		_bar_lbl.text = "CIDADE — segure e arraste o contorno; ao soltar, o gerador preenche ruas e prédios dentro dele\nTamanho (R): %s • estilo (N): %s • cultura (K): %s\nDepois: botão direito num prédio apaga; com uma planta (P), clique num prédio para trocar\nC volta às peças • Ctrl+Z desfaz (%d) • %s sai" % [
			str(cc.get("rotulos_tamanho", {}).get(tam, tam)), str(cc.get("estilos", {}).get(est, {}).get("rotulo", est)), cul, history.labels().size(), Forja.key_of("modo_criador")]
		return
	if building():
		var bparts := []
		var lst: Array = _page_list()
		for q in lst.size():
			var pd: Dictionary = WorldBuilds.pieces_def().get(lst[q], {})
			var lbl := str(pd.get("curto", pd.get("rotulo", lst[q])))
			bparts.append(("[%d %s]" if q == b_piece and b_planta.is_empty() and clip.is_empty() else "%d %s") % [(q + 1) % 10, lbl])
		var pl := "—"
		if not b_planta.is_empty():
			pl = str((pm.store as WorldStore).builds().blueprints().get(b_planta, {}).get("nome", b_planta))
		var mat := "padrão" if str(MATERIAIS[b_mat]).is_empty() else str(MATERIAIS[b_mat]).get_slice(".", 1)
		var tinta := _cor()
		var head: String = ("PRANCHETA — %d peças %s: cada clique cola (1–0 ou P larga)" % [clip.size(), "levadas" if clip_move else "copiadas"]) if not clip.is_empty() else (["CONSTRUIR — ", "MÓVEIS — ", "MODELOS (I: próximo) — "][b_page]) + " ".join(bparts)
		if b_page == 2 and not bparts.is_empty() and clip.is_empty():
			head = "MODELO (I: próximo) — %s (%d de %d)" % [str(WorldBuilds.pieces_def().get(b_tipo(), {}).get("rotulo", b_tipo())), b_piece + 1, bparts.size()]
		var cmds := ("%d escolhidas: Ctrl+C copia • Ctrl+X move • Del apaga • Ctrl+G agrupa • Ctrl+L alinha" % sel.size()) if not sel.is_empty() else "Q escolhe (Shift: obra) • O painel (avançado, JSON) • Ctrl+S guarda planta • Ctrl+R conserta • C cidade • %s sai" % Forja.key_of("modo_criador")
		_bar_lbl.text = "%s\nPlanta (P): %s • giro %d° (R) • escala %s (roda) • espelho %s (X) • grade %s (G)\nMaterial (N): %s • tinta (K): %s • %s • Ctrl+Z desfaz (%d)\n%s" % [
			head, pl, int(b_giro), String.num(b_escala.x, 2) + ("" if is_equal_approx(b_escala.y, b_escala.x) else "/" + String.num(b_escala.y, 2)), "sim" if b_espelho else "não", "sim" if b_grade else "livre",
			mat, "nenhuma" if tinta.is_empty() else "#" + tinta, "1–0: estrutura" if b_page != 0 else "Shift+1–9: móveis • I: modelos", history.labels().size(), cmds]
		return
	var parts := []
	for i in TOOLS.size():
		var kl := "−" if i == 10 else str((i + 1) % 10)
		parts.append(("[%s %s]" if i == tool else "%s %s") % [kl, str(TOOLS[i][1])])
	var extra := " • força %s" % String.num(force, 1)
	if tool_id() == "aplainar":
		extra += " • altura alvo: %s" % (("%.1f m" % target_h) if has_target else "a do primeiro toque (botão direito escolhe)")
	elif tool_id() == "clima":
		extra = " • R tempo: %s • U hora: %s • clique aplica no círculo (natural + ciclo apaga)" % [TEMPO_ROT[c_tempo], "ciclo do dia" if float(HORAS[c_hora]) < 0.0 else "%02d h fixa" % int(HORAS[c_hora])]
	elif OPCOES.has(tool_id()):
		extra = " • R: %s" % str(OPCOES[tool_id()][int(option[tool_id()])])
		if tool_id() == "vegetacao" and int(option.vegetacao) <= 2:
			extra += " • densidade ×%s (Shift + roda)" % String.num(density, 2)
		elif tool_id() == "agua" and int(option.agua) == 0:
			extra += " • nível: %s" % (("%.1f m" % target_h) if has_target else "2 m acima do chão (botão direito escolhe)")
		elif tool_id() == "agua" and int(option.agua) == 1:
			extra += " • largura %d m • fundo %s m" % [int(round(clampf(radius * 0.5, 2.0, 60.0))), String.num(clampf(force, 0.5, 10.0), 1)]
	var nl: int = (pm.store as WorldStore).locks().size() if pm != null and pm.store != null else 0
	_bar_lbl.text = "MODO CRIADOR (Tab: construir) — %s\nTamanho %d m%s • L trava área (%d) • %d para desfazer • T: tempo %s • %s sai" % [
		"  ".join(parts), int(round(radius)), extra, nl, history.labels().size(), "PARADO" if time_paused else "correndo", Forja.key_of("modo_criador")]


# ------------------------------------------------------------------ construir (CN-01..03)

const PECAS_ORDEM := ["parede", "piso", "telhado", "porta", "janela", "escada", "coluna", "cerca", "cubo", "rampa"]
const MATERIAIS := ["", "base:material.pedra", "base:material.madeira", "base:material.ferro", "base:material.bronze", "base:material.ouro",
	"base:material.cristal", "base:material.gelo", "base:material.osso", "base:material.vidro"]
const MODOS := ["decorativa", "fisica", "habitavel"]

var toolset := "terreno"                 # "terreno" ou "construir" (Tab troca)
var b_piece := 0
var b_giro := 0.0
var b_escala := Vector3.ONE
var b_espelho := false
var b_grade := true
var b_mat := 0
var b_planta := ""                       # planta escolhida ("" = peça solta)
var b_page := 0                          # 0 = estrutura (1–0), 1 = móveis (Shift + 1–9)
var b_cor := 0                           # tinta da peça nova (K), índice em `cores`
var sel: Array = []                      # peças escolhidas [{obra, i}] (Q)
var clip: Array = []                     # prancheta: peças copiadas ou levadas (Ctrl+C / Ctrl+X)
var clip_move := false                   # a prancheta veio de Ctrl+X: cola uma vez e acaba
var city_mode := false                   # C: desenhar o contorno de uma cidade (CN-06)
var c_tam := 1                           # índice em cidades.tamanhos (vila)
var c_est := 0                           # índice em cidades.estilos
var c_cult := 0                          # 0 = a cultura da região; depois, as culturas da biblioteca
var _b_start := {}
var preview := true                      # mostra a peça transparente na mira (a captura de teste desliga)
var _b_last := {}                        # último ponto da mira: {cf, pos (no referencial da obra), obra, dir}


func set_toolset(t: String) -> void:
	toolset = t
	sel = []
	clip = []
	city_mode = false
	if pm != null and pm.build_view != null:
		pm.build_view.set_selection([])
	_end_stroke()
	_path = []
	_draw_path()
	if pm.build_view != null:
		pm.build_view.set_ghost(false)
	if pm.hud != null:
		pm.hud.creator_build = building()
	_refresh_bar()


func _page_list() -> Array:
	if b_page == 2:
		var ks: Array = WorldBuilds.models().keys()
		ks.sort()
		return ks
	return WorldBuilds.furniture_ids() if b_page == 1 else PECAS_ORDEM


func b_tipo() -> String:
	var lst: Array = _page_list()
	return str(lst[clampi(b_piece, 0, lst.size() - 1)]) if not lst.is_empty() else "parede"


func building() -> bool:
	return toolset == "construir"


func _builds() -> WorldBuilds:
	return (pm.store as WorldStore).builds()


func _build_keys(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var k := ke.keycode
		if k == KEY_C and not ke.ctrl_pressed:
			city_mode = not city_mode
			_path = []
			_draw_path()
			_refresh_bar()
			return true
		if city_mode and k in [KEY_R, KEY_N, KEY_K]:
			var back := ke.shift_pressed
			if k == KEY_R:
				c_tam = (c_tam + (-1 if back else 1) + _city_sizes().size()) % _city_sizes().size()
			elif k == KEY_N:
				c_est = (c_est + (-1 if back else 1) + _city_styles().size()) % _city_styles().size()
			else:
				c_cult = (c_cult + (-1 if back else 1) + _city_cultures().size() + 1) % (_city_cultures().size() + 1)
			_refresh_bar()
			return true
		if (k >= KEY_1 and k <= KEY_9) or k == KEY_0:
			var page := 1 if ke.shift_pressed else 0
			var idx := 9 if k == KEY_0 else k - KEY_1
			if page == 1 and idx >= WorldBuilds.furniture_ids().size():
				return true
			b_page = page
			b_piece = idx
			b_planta = ""
			clip = []
		elif k == KEY_R and not ke.ctrl_pressed:
			b_giro = fposmod(b_giro + (15.0 if ke.shift_pressed else 90.0), 360.0)
		elif k == KEY_Q:
			_select_here(ke.shift_pressed)
		elif k == KEY_C and ke.ctrl_pressed:
			copy_selection(false)
		elif k == KEY_X and ke.ctrl_pressed:
			copy_selection(true)
		elif k == KEY_DELETE or k == KEY_BACKSPACE:
			delete_selection()
		elif k == KEY_G and ke.ctrl_pressed:
			group_selection()
		elif k == KEY_L and ke.ctrl_pressed:
			align_selection()
		elif k == KEY_R and ke.ctrl_pressed:
			repair_here()
		elif k == KEY_O:
			open_panel()
		elif k == KEY_I:
			# Modelos importados (CN-08): relê a pasta e passa para o próximo.
			var res := WorldBuilds.import_models()
			var ms: Array = WorldBuilds.models().keys()
			if ms.is_empty():
				_toast("Nenhum modelo: ponha arquivos .glb ou .gltf em %s" % ProjectSettings.globalize_path(str(WorldBuilds.cfg().get("modelos", {}).get("pasta", "user://forja/modelos"))))
				return true
			for rr in res.recusados:
				_toast("%s recusado: %s" % [str(rr.arquivo), str(rr.motivo)])
			b_piece = (b_piece + 1) % ms.size() if b_page == 2 else 0
			b_page = 2
			b_planta = ""
			clip = []
		elif k == KEY_K:
			var cores: Array = WorldBuilds.cfg().get("cores", [""])
			b_cor = (b_cor + (cores.size() - 1 if ke.shift_pressed else 1)) % cores.size()
			if not sel.is_empty():
				_restyle(null, str(cores[b_cor]), "Pintar")
		elif k == KEY_P:
			clip = []
			var ids: Array = _builds().blueprints().keys()
			ids.sort()
			ids.push_front("")
			b_planta = str(ids[(ids.find(b_planta) + (ids.size() - 1 if ke.shift_pressed else 1)) % ids.size()])
		elif k == KEY_G and not ke.ctrl_pressed:
			b_grade = not b_grade
		elif k == KEY_X and not ke.ctrl_pressed:
			b_espelho = not b_espelho
		elif k == KEY_N:
			b_mat = (b_mat + (MATERIAIS.size() - 1 if ke.shift_pressed else 1)) % MATERIAIS.size()
			if not sel.is_empty():
				_restyle(str(MATERIAIS[b_mat]), null, "Trocar material")
		elif k == KEY_H or k == KEY_U:
			_cycle_obra(k == KEY_H)
		elif k == KEY_S and ke.ctrl_pressed:
			save_blueprint_here()
		else:
			return false
		_refresh_bar()
		return true
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var f := 1.1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1
			if mb.shift_pressed:
				b_escala.y = clampf(b_escala.y * f, 0.1, 10.0)
			else:
				b_escala = (b_escala * f).clamp(Vector3.ONE * 0.1, Vector3.ONE * 10.0)
			_refresh_bar()
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			delete_piece_here()
			return true
	return false


## Raio de física (acerta chão perto, pontes e construções); se não acertar, o chão da simulação.
## {pos (referencial do PlanetMode), obra, peca} ou vazio.
func _ray(origin: Vector3, dir: Vector3) -> Dictionary:
	var vp := (pm as Node).get_viewport()
	if vp != null and vp.get_world_3d() != null:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * REACH)
		var me: EntityState = pm.get("player") if pm.get("player") is EntityState else null
		if me != null and me.body != null and is_instance_valid(me.body) and me.body is CollisionObject3D:
			q.exclude = [(me.body as CollisionObject3D).get_rid()]
		var r := vp.get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty():
			var out := {"pos": r.position, "obra": "", "peca": -1, "cidade": "", "edificio": ""}
			var col: Object = r.collider
			if col is CollisionObject3D:
				var owner_id := (col as CollisionObject3D).shape_find_owner(int(r.shape))
				var sn: Object = (col as CollisionObject3D).shape_owner_get_owner(owner_id)
				if sn != null and (sn as Node).has_meta("obra"):
					out.obra = str((sn as Node).get_meta("obra"))
					out.peca = int((sn as Node).get_meta("peca"))
				elif sn != null and (sn as Node).has_meta("edificio"):
					out.cidade = str((sn as Node).get_meta("cidade"))
					out.edificio = str((sn as Node).get_meta("edificio"))
			return out
	var hit: Dictionary = pm.world.raycast(origin, dir, REACH, null)
	if hit.get("pos") is Vector3 and (hit.pos as Vector3).distance_to(origin) < REACH - 1.0:
		return {"pos": hit.pos, "obra": "", "peca": -1, "cidade": "", "edificio": ""}
	return {}


func _gather_build(origin: Vector3, dir: Vector3, lmb: bool) -> void:
	_ring.visible = false
	var hit := _ray(origin, dir)
	if city_mode:
		pm.build_view.set_ghost(false)
		if lmb and not hit.is_empty():
			var cd := _dir_of(hit.pos)
			if _path.is_empty() or (pm.terrain as PlanetTerrain).spec.radius() * PlanetMath.angle(PlanetMath.of(_path[_path.size() - 1]), cd) > 8.0:
				_path.append(PlanetMath.to_array(cd))
				_draw_path()
		elif not lmb and _prev_lmb:
			finish_city()
		return
	if hit.is_empty():
		pm.build_view.set_ghost(false)
		_b_last = {}
		return
	_hit = hit.pos
	_has_hit = true
	var gd := _dir_of(hit.pos)
	var b := _builds()
	var o: Dictionary = b.get_obra(str(hit.obra)) if not str(hit.obra).is_empty() else b.obra_near(gd)
	var cf: LocalFrame = b.frame_of(o) if not o.is_empty() else LocalFrame.at_global((pm.terrain as PlanetTerrain).spec, gd, (pm.terrain as PlanetTerrain).height_dir(gd))
	var lp: Vector3 = cf.to_local(pm.frame.to_global(hit.pos))
	var step := minf(0.25, _builds().rule("grade_m")) if (b_page == 1 and b_planta.is_empty() and clip.is_empty()) else _builds().rule("grade_m")
	if b_grade:
		lp = Vector3(snappedf(lp.x, step), snappedf(lp.y, 0.1), snappedf(lp.z, step))
	_b_last = {"cf": cf, "pos": lp, "obra": str(o.get("id", "")), "dir": gd, "peca": int(hit.peca), "obra_mira": str(hit.obra), "cidade": str(hit.get("cidade", "")), "edificio": str(hit.get("edificio", ""))}
	var pieces := _preview_pieces()
	pm.build_view.set_ghost(preview, cf, pieces, JSON.stringify(pieces), lp)
	if lmb and not _prev_lmb:
		_b_start = _b_last.duplicate()
		_b_start["ctrl"] = Input.is_key_pressed(KEY_CTRL)
	elif not lmb and _prev_lmb and not _b_start.is_empty():
		var start := _b_start
		_b_start = {}
		if not str(start.get("edificio", "")).is_empty() and not b_planta.is_empty() and clip.is_empty():
			swap_city_building(str(start.cidade), str(start.edificio))     # trocar o prédio pela planta
			return
		var scf: LocalFrame = start.cf
		var end_lp: Vector3 = scf.to_local(pm.frame.to_global(hit.pos))
		if b_grade:
			end_lp = Vector3(snappedf(end_lp.x, step), snappedf(end_lp.y, 0.1), snappedf(end_lp.z, step))
		place_from(start, end_lp, bool(start.get("ctrl", false)))


## As peças da prévia (relativas ao ponto da mira): a planta escolhida ou a peça solta.
func _preview_pieces() -> Array:
	if not clip.is_empty():
		return _rotated(clip, b_giro)
	if not b_planta.is_empty():
		var bp: Dictionary = _builds().blueprints().get(b_planta, {})
		var out := []
		var basis := Basis(Vector3.UP, deg_to_rad(b_giro))
		for pc in bp.get("pecas", []):
			var p: Dictionary = (pc as Dictionary).duplicate(true)
			var v := basis * WorldBuilds._v3(p.get("pos", [0, 0, 0]))
			p.pos = [v.x, v.y, v.z]
			p.giro = float(p.get("giro", 0.0)) + b_giro
			out.append(p)
		return out
	return [WorldBuilds.make_piece(b_tipo(), Vector3.ZERO, b_giro, b_escala, b_espelho, str(MATERIAIS[b_mat]), _cor())]


func _cor() -> String:
	var cores: Array = WorldBuilds.cfg().get("cores", [""])
	return str(cores[b_cor % cores.size()]) if not cores.is_empty() else ""


static func _rotated(pieces: Array, giro: float) -> Array:
	var out := []
	var basis := Basis(Vector3.UP, deg_to_rad(giro))
	for pc in pieces:
		var p: Dictionary = (pc as Dictionary).duplicate(true)
		var v := basis * WorldBuilds._v3(p.get("pos", [0, 0, 0]))
		p.pos = [v.x, v.y, v.z]
		p.giro = float(p.get("giro", 0.0)) + giro
		out.append(p)
	return out


## Põe a peça (ou a planta) do ponto `start` até `end_lp`: um ponto só = uma peça; arrastando =
## repetir em linha; arrastando com Ctrl = preencher a área. Entra no desfazer e grava.
func place_from(start: Dictionary, end_lp: Vector3, fill: bool) -> int:
	var b := _builds()
	var before := b.snapshot()
	var cf: LocalFrame = start.cf
	var sp: Vector3 = start.pos
	var n := 0
	var touched := ""
	if not clip.is_empty():
		var o3: Dictionary = b.get_obra(str(start.obra))
		if o3.is_empty():
			var origin3 := cf.to_global(Vector3.ZERO)
			o3 = b.new_obra(PlanetMath.normalized(origin3), PlanetMath.length(origin3) - (pm.terrain as PlanetTerrain).spec.radius())
		for p in _rotated(clip, b_giro):
			var v := WorldBuilds._v3(p.pos) + sp
			p.pos = [v.x, v.y, v.z]
			if b.add_piece(o3, p) >= 0:
				n += 1
		touched = str(o3.id)
		if clip_move:
			clip = []
			clip_move = false
	elif not b_planta.is_empty():
		var bp: Dictionary = b.blueprints().get(b_planta, {})
		if bp.is_empty():
			return 0
		var g := cf.to_global(sp)
		var R: float = (pm.terrain as PlanetTerrain).spec.radius()
		var o := b.place_blueprint(bp, PlanetMath.normalized(g), PlanetMath.length(g) - R, b_giro)
		touched = str(o.id)
		n = (o.pecas as Array).size()
	else:
		var tipo := b_tipo()
		var o2: Dictionary = b.get_obra(str(start.obra))
		if o2.is_empty():
			# Obra nova com o mesmo referencial da prévia (âncora no ponto da mira).
			var origin := cf.to_global(Vector3.ZERO)
			o2 = b.new_obra(PlanetMath.normalized(origin), PlanetMath.length(origin) - (pm.terrain as PlanetTerrain).spec.radius())
		var spots: Array = [sp]
		var giro := b_giro
		if Vector2(end_lp.x - sp.x, end_lp.z - sp.z).length() >= 1.0:
			spots = WorldBuilds.fill_positions(tipo, sp, end_lp, b_escala) if fill else WorldBuilds.line_positions(tipo, sp, end_lp, b_giro, b_escala)
			if not fill:
				giro = WorldBuilds.line_giro(sp, end_lp, b_giro)     # arrastando, a peça segue a linha
		for q in spots:
			if b.add_piece(o2, WorldBuilds.make_piece(tipo, q, giro, b_escala, b_espelho, str(MATERIAIS[b_mat]), _cor())) >= 0:
				n += 1
		touched = str(o2.id)
	if n == 0:
		return 0
	_build_history("Construir" if n == 1 else "Construir (%d peças)" % n, before)
	pm.build_view.changed(touched)
	return n


func delete_piece_here() -> void:
	var vp := (pm as Node).get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var c := vp.get_visible_rect().size * 0.5
	var hit := _ray(cam.project_ray_origin(c), cam.project_ray_normal(c))
	if not hit.is_empty() and str(hit.obra).is_empty() and not str(hit.get("edificio", "")).is_empty():
		remove_city_building(str(hit.cidade), str(hit.edificio))
		return
	if hit.is_empty() or str(hit.obra).is_empty():
		if pm.hud != null:
			pm.hud.toast("Mire numa peça de construção (ou num prédio de cidade) para tirá-la.", Style.TEXT_DIM, 1.5)
		return
	remove_piece(str(hit.obra), int(hit.peca))


func remove_piece(obra_id: String, idx: int) -> bool:
	var b := _builds()
	var o := b.get_obra(obra_id)
	if o.is_empty():
		return false
	var before := b.snapshot()
	if not b.remove_piece(o, idx):
		return false
	_build_history("Tirar peça", before)
	pm.build_view.changed(obra_id)
	return true


## H: troca o modo da obra sob a mira (decorativa, física, habitável); U: a função dela.
func _cycle_obra(mode: bool) -> void:
	if _b_last.is_empty() or str(_b_last.obra).is_empty():
		if pm.hud != null:
			pm.hud.toast("Mire numa obra.", Style.TEXT_DIM, 1.5)
		return
	var b := _builds()
	var o := b.get_obra(str(_b_last.obra))
	var before := b.snapshot()
	if mode:
		o.modo = MODOS[(MODOS.find(str(o.get("modo", "fisica"))) + 1) % MODOS.size()]
	else:
		var fs: Array = WorldBuilds.cfg().get("funcoes", {}).keys()
		fs.sort()
		fs.push_front("")
		o.funcao = str(fs[(fs.find(str(o.get("funcao", ""))) + 1) % fs.size()])
	_build_history("Modo da obra" if mode else "Função da obra", before)
	pm.build_view.changed(str(o.id))
	if pm.hud != null:
		var fl: Dictionary = WorldBuilds.cfg().get("funcoes", {})
		pm.hud.toast("%s: %s%s" % [str(o.nome), str(o.modo), (" — " + str(fl.get(str(o.funcao), o.funcao))) if not str(o.funcao).is_empty() else ""], Style.GOLD, 2.0)


## Ctrl+S: guarda a obra sob a mira como planta sua.
func save_blueprint_here() -> void:
	if _b_last.is_empty() or str(_b_last.obra).is_empty():
		if pm.hud != null:
			pm.hud.toast("Mire numa obra para guardá-la como planta.", Style.TEXT_DIM, 1.5)
		return
	var b := _builds()
	var o := b.get_obra(str(_b_last.obra))
	var id := b.save_blueprint(o, str(o.nome))
	b_planta = id
	if pm.hud != null:
		pm.hud.toast("Planta \"%s\" guardada (P para escolher)." % str(o.nome), Style.GOLD, 2.5)


func _build_history(lbl: String, before: Array) -> void:
	var st: WorldStore = pm.store
	var b := st.builds()
	var after := b.snapshot()
	var me := self
	history.push(lbl, func() -> void:
		b.restore(before)
		st.save_builds()
		me.set_selection([])
		me.pm.build_view.changed(), func() -> void:
		b.restore(after)
		st.save_builds()
		me.set_selection([])
		me.pm.build_view.changed())
	st.save_builds()
	strokes += 1
	_refresh_bar()


# ------------------------------------------------------------------ escolher, copiar, mover (CN-02)

func set_selection(list: Array) -> void:
	sel = list
	if pm != null and pm.build_view != null:
		pm.build_view.set_selection(sel)
	_refresh_bar()


## Q: escolhe (ou tira da escolha) a peça sob a mira; Shift + Q: a obra inteira; Q no vazio limpa.
func _select_here(whole: bool) -> void:
	if _b_last.is_empty() or str(_b_last.get("obra_mira", "")).is_empty():
		set_selection([])
		return
	select_piece(str(_b_last.obra_mira), int(_b_last.peca), whole)


func select_piece(obra_id: String, idx: int, whole: bool = false) -> void:
	var o := _builds().get_obra(obra_id)
	if o.is_empty():
		return
	var list := sel.duplicate(true)
	if whole:
		var all_in := true
		for i in (o.pecas as Array).size():
			if not _has_sel(list, obra_id, i):
				all_in = false
				list.append({"obra": obra_id, "i": i})
		if all_in:
			list = list.filter(func(s: Dictionary) -> bool: return str(s.obra) != obra_id)
	else:
		var found := -1
		for k in list.size():
			if str(list[k].obra) == obra_id and int(list[k].i) == idx:
				found = k
		if found >= 0:
			list.remove_at(found)
		else:
			list.append({"obra": obra_id, "i": idx})
	set_selection(list)


static func _has_sel(list: Array, obra_id: String, i: int) -> bool:
	for s in list:
		if str(s.obra) == obra_id and int(s.i) == i:
			return true
	return false


## Ctrl+C copia as escolhidas para a prancheta (a prévia vira elas; cada clique cola uma cópia).
## Ctrl+X leva: tira do lugar e a próxima colagem põe onde você mirar (mover).
func copy_selection(cut: bool) -> int:
	if sel.is_empty():
		_toast("Escolha peças com Q primeiro.")
		return 0
	var b := _builds()
	clip = b.copy_pieces(sel)
	clip_move = cut
	b_planta = ""
	b_giro = 0.0
	if cut:
		var before := b.snapshot()
		b.remove_pieces(sel)
		sel = []
		_build_history("Mover (%d peças)" % clip.size(), before)
		pm.build_view.changed()
	set_selection([])
	_toast(("Levando %d peças: clique onde pôr." if cut else "%d peças copiadas: cada clique cola uma cópia.") % clip.size())
	return clip.size()


func delete_selection() -> int:
	if sel.is_empty():
		return 0
	var b := _builds()
	var before := b.snapshot()
	var n := b.remove_pieces(sel)
	_build_history("Apagar (%d peças)" % n, before)
	set_selection([])
	pm.build_view.changed()
	return n


## Ctrl+G: as escolhidas viram uma obra só delas (para mover, guardar como planta, mudar o modo).
func group_selection() -> Dictionary:
	if sel.is_empty():
		return {}
	var b := _builds()
	var before := b.snapshot()
	var o := b.group_pieces(sel, "Grupo %d" % b.next_id)
	_build_history("Agrupar", before)
	set_selection([])
	pm.build_view.changed()
	_toast("%s: %d peças." % [str(o.get("nome", "Grupo")), (o.get("pecas", []) as Array).size()])
	return o


## Ctrl+L: alinha as escolhidas pela primeira (mesma base, mesmo giro, na grade).
func align_selection() -> int:
	var b := _builds()
	var before := b.snapshot()
	var n := b.align_pieces(sel, 1.0 if b_grade else 0.0)
	if n == 0:
		_toast("Escolha duas ou mais peças com Q.")
		return 0
	_build_history("Alinhar", before)
	set_selection(sel)
	pm.build_view.changed()
	return n


func _restyle(material: Variant, cor: Variant, lbl: String) -> void:
	var b := _builds()
	var before := b.snapshot()
	if b.restyle_pieces(sel, material, cor) > 0:
		var keep := sel.duplicate(true)
		_build_history(lbl, before)
		set_selection(keep)
		pm.build_view.changed()


## Ctrl+R: conserta a obra sob a mira (as ruínas voltam a ser peças inteiras).
func repair_here() -> int:
	if _b_last.is_empty() or str(_b_last.get("obra_mira", "")).is_empty():
		_toast("Mire numa obra para consertar.")
		return 0
	return repair_obra(str(_b_last.obra_mira))


func repair_obra(obra_id: String) -> int:
	var b := _builds()
	var o := b.get_obra(obra_id)
	if o.is_empty():
		return 0
	var before := b.snapshot()
	var n := WorldBuilds.repair(o)
	if n == 0:
		_toast("Nada para consertar aqui.")
		return 0
	_build_history("Consertar", before)
	pm.build_view.changed(obra_id)
	_toast("%s consertada (%d peças)." % [str(o.get("nome", "Obra")), n])
	return n


func _toast(t: String) -> void:
	if pm != null and pm.hud != null:
		pm.hud.toast(t, Style.TEXT_DIM, 2.0)


# ------------------------------------------------------------------ cidades pelo contorno (CN-06)

static func _city_sizes() -> Array:
	return WorldBuilds.cfg().get("cidades", {}).get("tamanhos", ["vila"])


static func _city_styles() -> Array:
	return (WorldBuilds.cfg().get("cidades", {}).get("estilos", {"do_lugar": {}}) as Dictionary).keys()


static func _city_cultures() -> Array:
	var ks: Array = ProcLibrary.shared().section("culturas").keys()
	ks.sort()
	return ks


## Ao soltar o botão no modo cidade: o contorno vira uma cidade (o gerador preenche). Entra no desfazer.
func finish_city() -> Dictionary:
	var path := _path.duplicate()
	_path = []
	_draw_path()
	var st: WorldStore = pm.store
	var before := st.cities()
	var cult := "" if c_cult == 0 else str(_city_cultures()[c_cult - 1])
	var pl := st.make_city(path, str(_city_sizes()[c_tam]), str(_city_styles()[c_est]), cult)
	if pl.has("erro"):
		_toast(str(pl.erro))
		return pl
	var after := st.cities()
	var me := self
	var pid := str(pl.id)
	history.push("Cidade %s" % str(pl.nome), func() -> void:
		st.set_cities(before)
		me.pm.refresh_places(pid), func() -> void:
		st.set_cities(after)
		me.pm.refresh_places(pid))
	strokes += 1
	pm.refresh_places(pid)
	_refresh_bar()
	_toast("%s (%s) desenhada: o gerador preenche ruas e prédios dentro do contorno." % [str(pl.nome), str(WorldBuilds.cfg().get("cidades", {}).get("rotulos_tamanho", {}).get(str(pl.tipo), pl.tipo))])
	return pl


## Botão direito num prédio de cidade: apaga (só ele; gravado na cidade). Entra no desfazer.
func remove_city_building(pid: String, bid: String) -> bool:
	var cr: Dictionary = pm.city_entry(pid)
	if cr.is_empty():
		return false
	var v: CityView = cr.view
	if v.state == null or v.state.removed(bid):
		return false
	var prev: Dictionary = v.state.state_of(bid).duplicate(true)
	v.state.set_removed(bid, true)
	v.state.save()
	v.refresh_buildings([bid])
	var me := self
	history.push("Apagar prédio", func() -> void:
		me._city_state_set(pid, bid, prev), func() -> void:
		me._city_state_set(pid, bid, {"estado": "removido"}))
	strokes += 1
	_refresh_bar()
	return true


func _city_state_set(pid: String, bid: String, st: Dictionary) -> void:
	var cr: Dictionary = pm.city_entry(pid)
	var cs: CityState = (cr.view as CityView).state if not cr.is_empty() else CityState.open((pm.store as WorldStore).dir, pid)
	if st.is_empty():
		cs.edificios.erase(bid)
	else:
		cs.edificios[bid] = st.duplicate(true)
	cs.save()
	if not cr.is_empty():
		(cr.view as CityView).refresh_buildings([bid])


## Com uma planta escolhida, clicar num prédio de cidade troca: o prédio sai e a planta entra no
## meio do lote dele. Um desfazer volta os dois.
func swap_city_building(pid: String, bid: String) -> Dictionary:
	var cr: Dictionary = pm.city_entry(pid)
	if cr.is_empty() or b_planta.is_empty():
		return {}
	var v: CityView = cr.view
	var bd := v.building_data(bid)
	if bd.is_empty():
		return {}
	var bp: Dictionary = _builds().blueprints().get(b_planta, {})
	if bp.is_empty():
		return {}
	var b := _builds()
	var before := b.snapshot()
	var prev: Dictionary = v.state.state_of(bid).duplicate(true)
	v.state.set_removed(bid, true)
	v.state.save()
	v.refresh_buildings([bid])
	var g := (cr.frame as LocalFrame).to_global(Vector3(float(bd.x), float(bd.base), float(bd.z)))
	var o := b.place_blueprint(bp, PlanetMath.normalized(g), PlanetMath.length(g) - (pm.terrain as PlanetTerrain).spec.radius(), b_giro)
	var st: WorldStore = pm.store
	st.save_builds()
	pm.build_view.changed(str(o.id))
	var after := b.snapshot()
	var me := self
	history.push("Trocar prédio", func() -> void:
		b.restore(before)
		st.save_builds()
		me.pm.build_view.changed()
		me._city_state_set(pid, bid, prev), func() -> void:
		b.restore(after)
		st.save_builds()
		me.pm.build_view.changed()
		me._city_state_set(pid, bid, {"estado": "removido"}))
	strokes += 1
	_refresh_bar()
	return o


# ------------------------------------------------------------------ painel da obra (CN-10)

var panel: BuildPanel = null


## O: abre o painel da obra sob a mira (ou só as regras do mundo). O mundo para enquanto está aberto.
func open_panel() -> BuildPanel:
	if panel != null:
		return panel
	var oid := ""
	if not _b_last.is_empty():
		oid = str(_b_last.get("obra_mira", ""))
		if oid.is_empty():
			oid = str(_b_last.get("obra", ""))
	panel = BuildPanel.new()
	panel.setup(self, oid)
	_bar.visible = false
	_ring.visible = false
	if _bar != null and _bar.get_parent() != null:
		_bar.get_parent().add_child(panel)
	var arena: Node = pm.get_parent() if pm != null else null
	if arena != null and "paused" in arena:
		arena.set("paused", true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	panel.closed.connect(func() -> void:
		panel = null
		_bar.visible = active
		if arena != null and "paused" in arena:
			arena.set("paused", false)
		if arena == null or not bool(arena.get("capture_mode")):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	return panel


## O painel muda a obra por aqui: uma entrada no desfazer, grava e redesenha (os três modos mexem
## nos mesmos dados — a obra de `construcoes.json`).
func panel_change(lbl: String, obra_id: String, mutate: Callable) -> void:
	var b := _builds()
	var before := b.snapshot()
	mutate.call()
	_build_history(lbl, before)
	if pm.build_view != null:
		pm.build_view.changed(obra_id)


## Regras do mundo pelo painel (avançado ou JSON): entram no desfazer.
func panel_rules(d: Dictionary) -> Dictionary:
	var st: WorldStore = pm.store
	var before: Dictionary = (st.meta.get("regras_construcao", {}) as Dictionary).duplicate()
	var r := st.set_build_rules(d)
	if not bool(r.ok):
		return r
	var after: Dictionary = (r.regras as Dictionary).duplicate()
	history.push("Regras de construção", func() -> void:
		st.set_build_rules(before), func() -> void:
		st.set_build_rules(after))
	strokes += 1
	_refresh_bar()
	return r


# ------------------------------------------------------------------ clima e luz por lugar (FM-07)

## Clique com a ferramenta Clima e luz: o círculo do pincel ganha o tempo e a hora escolhidos (R e
## Shift+R trocam o tempo; U troca a hora: ciclo do dia ou fixa). "natural" + "ciclo" apaga.
func apply_climate_at(d: PackedFloat64Array) -> Dictionary:
	var st: WorldStore = pm.store
	var before := st.place_climates()
	var tempo := "" if c_tempo == 0 else str(TEMPO_ROT[c_tempo])
	var r := st.set_place_climate(d, radius, tempo, float(HORAS[c_hora]))
	if r.is_empty():
		_toast("Aqui não há clima do criador para apagar.")
		return r
	var after := st.place_climates()
	var me := self
	history.push("Clima e luz", func() -> void:
		st.set_place_climates(before)
		me._climate_changed(), func() -> void:
		st.set_place_climates(after)
		me._climate_changed())
	strokes += 1
	_climate_changed()
	if r.has("apagado"):
		_toast("Clima do lugar apagado: volta o natural.")
	else:
		_toast("Clima do lugar: %s, %s (raio %.0f m)." % [TEMPO_ROT[c_tempo], "ciclo do dia" if float(HORAS[c_hora]) < 0.0 else "%02d h fixa" % int(HORAS[c_hora]), float(r.raio)])
	return r


func _climate_changed() -> void:
	if pm != null and pm.world != null:
		pm.world.refresh_weather()
	_refresh_bar()

