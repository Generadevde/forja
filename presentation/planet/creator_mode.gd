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
	["pintar", "Pintar"], ["vegetacao", "Vegetação"], ["agua", "Água e estradas"], ["restaurar", "Restaurar o natural"]]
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
	_bar.position = Vector2(-360, 150)
	_bar.custom_minimum_size = Vector2(720, 0)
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
	if pm != null and pm.hud != null:
		pm.hud.creator_hints = on
	_refresh_bar()


func tool_id() -> String:
	return str(TOOLS[tool][0])


## Teclas do modo (a Arena manda os eventos para cá primeiro). Devolve true se usou o evento.
func handle_input(event: InputEvent) -> bool:
	if not active:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).keycode
		if (k >= KEY_1 and k <= KEY_9) or k == KEY_0:
			tool = 9 if k == KEY_0 else k - KEY_1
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
	var parts := []
	for i in TOOLS.size():
		parts.append(("[%d %s]" if i == tool else "%d %s") % [(i + 1) % 10, str(TOOLS[i][1])])
	var extra := " • força %s" % String.num(force, 1)
	if tool_id() == "aplainar":
		extra += " • altura alvo: %s" % (("%.1f m" % target_h) if has_target else "a do primeiro toque (botão direito escolhe)")
	elif OPCOES.has(tool_id()):
		extra = " • R: %s" % str(OPCOES[tool_id()][int(option[tool_id()])])
		if tool_id() == "vegetacao" and int(option.vegetacao) <= 2:
			extra += " • densidade ×%s (Shift + roda)" % String.num(density, 2)
		elif tool_id() == "agua" and int(option.agua) == 0:
			extra += " • nível: %s" % (("%.1f m" % target_h) if has_target else "2 m acima do chão (botão direito escolhe)")
		elif tool_id() == "agua" and int(option.agua) == 1:
			extra += " • largura %d m • fundo %s m" % [int(round(clampf(radius * 0.5, 2.0, 60.0))), String.num(clampf(force, 0.5, 10.0), 1)]
	var nl: int = (pm.store as WorldStore).locks().size() if pm != null and pm.store != null else 0
	_bar_lbl.text = "MODO CRIADOR — %s\nTamanho %d m%s • L trava área (%d) • %d para desfazer • T: tempo %s • %s sai" % [
		"  ".join(parts), int(round(radius)), extra, nl, history.labels().size(), "PARADO" if time_paused else "correndo", Forja.key_of("modo_criador")]
