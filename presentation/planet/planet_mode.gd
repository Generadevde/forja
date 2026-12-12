class_name PlanetMode
extends Node3D
## Mundo Principal no PLANETA (Anexo VI, etapa 3 do Projeto Júpiter). Mesmo papel do WorldMode
## (o mundo plano continua existindo como formato opcional): monta o chão e a superfície em
## volta do jogador, troca a origem flutuante quando ele se afasta (tudo vai junto: corpos,
## projéteis, campos, câmera, efeitos), salva a posição em coordenadas de alta precisão e mostra
## o painel de depuração planetária (F4, §212) e o globo com a sua posição (M).

signal rebased(t: Transform3D)

const REBASE_M := 1536.0
const TRAVEL_COLOR := Color(0.35, 0.75, 1.0)

var store: WorldStore
var world: SimWorld
var terrain: PlanetTerrain
var ground: PlanetGround
var frame: LocalFrame
var view: PlanetSurfaceView
var points_view: PointsView
var creator: CreatorMode
var water_view: WaterView
var road_view: RoadView
var build_view: BuildView
var _find_t := 0.0
var horizon: HorizonView
var cam: Camera3D                  # a câmera do jogo (alcance e neblina mudam com a altitude)
var env: Environment
var _fog_base := -1.0
var alt_ground := 0.0              # altura sobre o chão do foco (m)
var _compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var hud: ForjaHUD
var who := ""
var universe_id := ""
var rebases := 0
var _ui_layer: CanvasLayer
var _debug: Label
var _flight: Label
var _map: Control
var _map_vp: SubViewport
var _map_cam: Camera3D
var _map_globe: GlobeView
var _map_marker: MeshInstance3D
var _gen_ms := 0.0
var registry: ContentRegistry
var session: UniverseSession = null    # o universo vivo deste mundo (regiões em lugares do planeta)
var presence: PlanetPresence = null    # quem está de corpo inteiro em volta de você
var multiscale: Multiscale = null      # níveis 1–4: vistos de longe, vida distante, população, mundo
var uw: UniverseWorld = null           # Meu Universo: você (instância), o tempo que corre, o painel
var nav: Dictionary = {}               # como se chegou aqui (para recarregar noutro ponto do planeta)
var _panel: Control = null
var _far := {}                         # instância no nível 1 -> marcador visto de longe
var _far_t := 99.0
var _labels := {}                      # região de corpo inteiro -> Label3D com o nome
var _map_marks: Node3D
var _map_list: Label
var _map_t := 99.0
## Cidades de verdade em volta (anexo II §47–48, Júpiter §200): lugar -> {view, frame}.
var _cities := {}
var _city_t := 99.0
var _known_zones := {}
var _crowd: CityCrowd = null
var _crowd_city := ""
var _city_here := ""
var _places: PlanetPlaces = null
const CIDADE_VER_M := 2500.0          # além do raio da cidade, a partir de onde ela aparece


## Encontro do mundo planetário: onde parou (coordenada salva) ou um começo em terra firme.
static func encounter(s: WorldStore, nav: Dictionary, registry: ContentRegistry) -> Dictionary:
	var hero_id := str(nav.get("jogador", "base:entidade.jhon_black"))
	var hero := registry.get_def(hero_id)
	if hero.is_empty():
		hero = registry.get_def("base:entidade.jhon_black")
	var key := "def:" + str(hero.get("id", ""))
	var t := s.planet
	# Meu Universo: quem joga é uma instância do universo (P-119), com tudo o que viveu.
	var iid := str(nav.get("inst", ""))
	var rec := {}
	var start_dir := PackedFloat64Array()
	var creator := bool(nav.get("criador", false))
	if not iid.is_empty() or creator:
		var us := UniverseSession.open(registry, str(nav.get("universo", "")))
		rec = us.instances().get(iid, {}) if not creator else {}
		if not creator and (rec.is_empty() or str(rec.get("estado", "ativo")) == "morto"):
			creator = true               # quem você era não existe mais (ou morreu): você é o criador
			rec = {}
		if creator:
			# O criador sem corpo: um olhar onde você estava (ou na primeira região do universo).
			iid = ""
			key = "olhar"
			var od: Array = us.state.data.get("olhar", {}).get("dir", [])
			if od.size() == 3:
				start_dir = PlanetMath.of(od)
			elif not us.regions().is_empty():
				var pl0 := us.region_planet(str(us.regions()[0].id))
				if pl0.has("dir"):
					start_dir = PlanetMath.of(pl0.dir)
		elif not rec.is_empty():
			key = "inst:" + iid
			hero = rec.get("def", hero)
			if rec.has("mundo") and str(rec.get("regiao", "")).is_empty():
				start_dir = PlanetMath.of(rec.mundo.dir)
			else:
				start_dir = us.planet_dir(iid)
	var coord: PlanetCoord
	var fr: LocalFrame
	if s.has_planet_position(key) and not (creator and not start_dir.is_empty() and bool(nav.get("olhar_novo", false))):
		var p: Dictionary = s.meta.posicoes[key]
		coord = PlanetCoord.from_dict(p.planeta)
		var ex: Array = p.get("ex", [])
		fr = LocalFrame.at_global_aligned(t.spec, coord.to_global(t.spec), PlanetMath.of(ex)) if ex.size() == 3 else LocalFrame.at_coord(t.spec, coord)
	elif not start_dir.is_empty():
		coord = PlanetCoord.from_global(t.spec, PlanetMath.scale(start_dir, t.spec.radius()))
		fr = LocalFrame.at_coord(t.spec, coord)
	else:
		coord = t.find_spawn(t.start_direction())
		fr = LocalFrame.at_coord(t.spec, coord)
	var g := PlanetGround.new(t, fr)
	var y := g.surface_at(0.0, 0.0) + 0.3
	var ll := coord.lat_lon(t.spec)
	if creator:
		return {"forja_encontro": 1, "seed": 0, "modo": "mundo", "titulo": "Meu Universo — criador",
			"premissa": "Você é o criador (sem corpo): voe e olhe • %s: painel — manchetes, fios e encarnar • %s: encarnar quem está perto • %s: mapa" % [Forja.key_of("painel_universo"), Forja.key_of("encarnar"), Forja.key_of("mapa")],
			"arena": {"raio": 1.0e9, "spawns": [[0.0, y, 0.0]], "cores": {"ceu_topo": "#3d78c6", "ceu_horizonte": "#cfe0ea", "neblina": "#c8d8e2", "sol": "#fff1dc"},
				"sol": {"altura": 48.0, "azimute": 35.0}},
			"jogador": {"olhar": true, "pos": [0.0, y + 9.0, 0.0]},
			"aliados": [], "inimigos": [], "objetos": [], "itens": [], "objetivo": {"tipo": "livre", "texto": "Meu Universo • criador (sem corpo) • %s painel • %s encarnar quem está perto • %s mapa" % [Forja.key_of("painel_universo"), Forja.key_of("encarnar"), Forja.key_of("mapa")]},
			"escala": "super", "mundo": {"formato": "planeta", "quem": key, "inst": "", "criador": true, "universo": str(nav.get("universo", "")), "frame": fr.to_dict()}, "opcoes": nav}
	return {"forja_encontro": 1, "seed": 0, "modo": "mundo", "titulo": "Meu Universo" if not rec.is_empty() else "Mundo Principal (planeta)",
		"premissa": ("%s • %s: painel do universo (tempo, regiões, viagens, técnicas) • %s: mapa • %s: crônica daqui • %s: salvar" % [str(rec.get("def", {}).get("nome", "Meu Universo")), Forja.key_of("painel_universo"), Forja.key_of("mapa"), Forja.key_of("cronica"), Forja.key_of("salvar_rapido")]) if not rec.is_empty() else
			"%.3f° %s, %.3f° %s • M: globo • F4: painel planetário • Esc: salvar posição" % [absf(ll[0]), "N" if ll[0] >= 0.0 else "S", absf(ll[1]), "L" if ll[1] >= 0.0 else "O"],
		"arena": {"raio": 1.0e9, "spawns": [[0.0, y, 0.0]], "cores": {"ceu_topo": "#3d78c6", "ceu_horizonte": "#cfe0ea", "neblina": "#c8d8e2", "sol": "#fff1dc"},
			"sol": {"altura": 48.0, "azimute": 35.0}},
		"jogador": {"def": hero, "pos": [0.0, y, 0.0], "equipe": 0} if rec.is_empty() else {"def": hero, "registro": rec, "inst": iid, "pos": [0.0, y, 0.0], "equipe": int(rec.get("equipe", 0))},
		"aliados": [], "inimigos": [], "objetos": [], "itens": [], "objetivo": {"tipo": "livre", "texto": ("Meu Universo • %s painel do universo • %s mapa • %s crônica daqui • %s descansar" % [Forja.key_of("painel_universo"), Forja.key_of("mapa"), Forja.key_of("cronica"), Forja.key_of("descansar")]) if not rec.is_empty() else "Mundo Principal (planeta) • M globo • F4 painel"},
		"escala": "super", "mundo": {"formato": "planeta", "quem": key, "inst": iid if not rec.is_empty() else "", "universo": str(nav.get("universo", "")), "frame": fr.to_dict()}, "opcoes": nav}


## Antes do primeiro corpo: o chão da simulação e o anel físico já montado.
func prepare(s: WorldStore, w: SimWorld, enc: Dictionary) -> void:
	store = s
	world = w
	terrain = s.planet
	who = str(enc.mundo.quem)
	universe_id = str(enc.mundo.universo)
	nav = (enc.get("opcoes", {}) as Dictionary).duplicate(true)
	frame = LocalFrame.from_dict(terrain.spec, enc.mundo.frame)
	ground = PlanetGround.new(terrain, frame)
	world.set_terrain(ground, Vector2.ZERO)
	world.terrain_impact.connect(_on_terrain_impact)
	world.bus.fx.connect(_on_city_fx)
	world.bus.fx.connect(_on_build_fx)
	view = PlanetSurfaceView.new()
	view.name = "SuperficiePlaneta"
	get_parent().add_child(view)
	view.setup(terrain, ground, frame)
	points_view = PointsView.new()
	points_view.name = "PontosDeInteresse"
	get_parent().add_child(points_view)
	water_view = WaterView.new()
	water_view.name = "Aguas"
	get_parent().add_child(water_view)
	water_view.setup(terrain, frame)
	road_view = RoadView.new()
	road_view.name = "Estradas"
	get_parent().add_child(road_view)
	road_view.setup(terrain, frame, store.meta.get("regioes_planeta", {}) if store != null else {})
	if store != null and not store.builds().is_empty():
		WorldBuilds.import_models()            # CN-08: obra com modelo importado desenha desde o começo
	build_view = BuildView.new()
	build_view.name = "Construcoes"
	get_parent().add_child(build_view)
	build_view.setup(terrain, frame, store.builds() if store != null else WorldBuilds.new(), world)
	horizon = HorizonView.new()
	horizon.name = "HorizontePlaneta"
	get_parent().add_child(horizon)
	horizon.setup(terrain, frame)
	var t0 := Time.get_ticks_usec()
	view.prime(Vector3.ZERO)
	_gen_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if not FileAccess.file_exists(store.dir.path_join("mundo.json")):
		store.save_meta()
	_open_universe()


## O universo vivo no planeta: regiões em lugares de verdade, viagens que andam enquanto você joga.
func _open_universe() -> void:
	if universe_id.is_empty() or registry == null:
		return
	session = UniverseSession.open(registry, universe_id)
	if session.planet == null:
		session = null
		return
	# Um WorldStore só (o do jogo): as âncoras que a sessão acabou de gravar passam para ele.
	for k in ["regioes_planeta", "centro_planeta"]:
		if session.planet.meta.has(k):
			store.meta[k] = session.planet.meta[k]
	session.attach_planet(store)
	# Acontecimentos aqui gravam no próprio universo (crônica, memórias, mortes), sem relógio próprio.
	world.events.state = session.state
	world.events.advance_clock = false
	uw = UniverseWorld.new(session, world, frame)
	presence = uw.presence
	multiscale = uw.multiscale
	world.sound.emitted.connect(_on_world_sound)


## O personagem que entrou é a instância do universo (Meu Universo): ela passa a estar no mundo.
func attach_player(e: EntityState, iid: String) -> void:
	if uw == null or e == null or iid.is_empty():
		return
	uw.attach_player(e, iid)
	if hud != null:
		var outd := session.outdated().size()
		var pend := uw.pending_all().size()
		if outd + pend > 0:
			hud.toast("%s%s — %s abre o painel do universo" % [("%d técnica(s) esperando aprovação" % pend) if pend > 0 else "",
				(("; " if pend > 0 else "") + "%d personagem(ns) com a ficha mudada na biblioteca" % outd) if outd > 0 else "", Forja.key_of("painel_universo")], Style.GOLD, 5.0)


func setup_ui(ui_layer: CanvasLayer, p_hud: ForjaHUD) -> void:
	_ui_layer = ui_layer
	hud = p_hud
	creator = CreatorMode.new()
	creator.name = "ModoCriador"
	get_parent().add_child(creator)
	creator.setup(self, ui_layer)
	_debug = Style.label("", 12, Style.TEXT)
	_debug.position = Vector2(214, 152)
	_debug.visible = false
	_debug.add_theme_color_override("font_shadow_color", Color.BLACK)
	_debug.add_theme_constant_override("shadow_offset_x", 1)
	_debug.add_theme_constant_override("shadow_offset_y", 1)
	ui_layer.add_child(_debug)
	_flight = Style.label("", 15, Style.TEXT)
	_flight.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flight.position = Vector2(-260, 96)
	_flight.custom_minimum_size = Vector2(520, 0)
	_flight.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flight.add_theme_color_override("font_shadow_color", Color.BLACK)
	_flight.add_theme_constant_override("shadow_offset_x", 1)
	_flight.add_theme_constant_override("shadow_offset_y", 1)
	_flight.visible = false
	ui_layer.add_child(_flight)
	# Escala do tempo do universo (MU-06): acelerado fora de ação, 1:1 em combate e conversa.
	_scale_lbl = Style.label("", 13, Style.TEXT_DIM)
	_scale_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_scale_lbl.position = Vector2(-360, 236)
	_scale_lbl.custom_minimum_size = Vector2(340, 0)
	_scale_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	_scale_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_scale_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_scale_lbl.visible = false
	ui_layer.add_child(_scale_lbl)
	# Quem você é, onde está e as ambições da pessoa (GP-02).
	_id_lbl = Style.label("", 13, Style.TEXT)
	_id_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_id_lbl.position = Vector2(-440, 258)
	_id_lbl.custom_minimum_size = Vector2(420, 0)
	_id_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_id_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_id_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	_id_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_id_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_id_lbl.visible = false
	ui_layer.add_child(_id_lbl)


var _scale_lbl: Label


func scale_text() -> String:
	if uw == null:
		return ""
	if uw.in_action():
		return "tempo 1:1 — %s" % ("conversa" if uw.talking else "ação por perto")
	var x := uw.time_scale
	return "tempo ×%d (1 s = %s)%s" % [int(x), UniverseSession.duration_text(x / 3600.0) if x >= 60.0 else "%d s" % int(x), "" if uw.is_creator() else " • %s descansa" % Forja.key_of("descansar")]


## Dentro de um prédio (algum interior aberto em volta de você): dormir; fora: acampar.
func indoors() -> bool:
	for pid in _cities:
		var cv: CityView = _cities[pid].view
		if not cv.interior_info().is_empty():
			return true
	return false


## Descansar (tecla B): passa o tempo se não há perigo; sob um teto é dormir, fora é acampar.
func rest(hours: float) -> Dictionary:
	if uw == null:
		return {"ok": false, "erro": "sem universo"}
	return uw.rest(hours, indoors())


func tick(e: EntityState, dt: float = 1.0 / 60.0) -> void:
	if e == null or view == null:
		return
	# Transição de escala: alto ou rápido demais, sem anel físico; bem alto, sem chunks.
	alt_ground = e.position.y - world.ground_at(e.position.x, e.position.z)
	var spd := e.velocity.length()
	view.min_ring = 0 if alt_ground < 150.0 and spd < 150.0 else (1 if alt_ground < 450.0 and spd < 400.0 else 2)
	view.enabled = alt_ground < 2600.0
	view.update(e.position)
	if horizon != null:
		horizon.set_focus(e.position, 1400.0 if view.enabled else 0.0)
		horizon.update(cam.global_position if cam != null else e.position + Vector3.UP * 2.0)
	_scale_view(e)
	# Origem flutuante: longe demais da origem física, tudo vai para um referencial novo.
	var nf := frame.maybe_rebase(e.position, REBASE_M)
	if nf != null:
		var t := frame.rebase_transform(nf)
		world.rebase(t)
		frame = nf
		ground.set_frame(nf)
		view.rebase(nf)
		if points_view != null and points_view.points != null:
			points_view.rebase(nf)
		if water_view != null:
			water_view.rebase(nf)
		if road_view != null:
			road_view.rebase(nf)
		if build_view != null:
			build_view.rebase(nf)
		if horizon != null:
			horizon.rebase(nf)
		for pid in _cities:
			var cr: Dictionary = _cities[pid]
			(cr.view as CityView).set_frame_transform((cr.frame as LocalFrame).rebase_transform(nf))
		if uw != null:
			uw.rebase(t, nf)
			_far_t = 99.0                 # marcadores de longe: recalcula já no referencial novo
		rebases += 1
		rebased.emit(t)
	_last_e = e
	if uw != null:
		# Modo criador com o tempo parado: o relógio do universo não anda (FM-01).
		for ev in uw.tick(0.0 if creator != null and creator.active and creator.time_paused else dt, e.position):
			_on_universe_event(ev)
		_update_labels()
		_tick_identity(dt)
		if _death_t > 0.0:
			_death_t -= dt
			if _death_t <= 0.0:
				_become_creator(e)
		if _scale_lbl != null:
			_scale_lbl.visible = true
			_scale_lbl.text = scale_text()
			_scale_lbl.add_theme_color_override("font_color", Style.GOLD if uw.in_action() else Style.TEXT_DIM)
		if uw.autosave_due(dt) and _death_t <= 0.0:
			if save_position(uw.player if uw.player != null else e) == OK and hud != null:
				hud.toast("Universo salvo sozinho (dia %d)" % session.day(), Style.TEXT_DIM, 1.5)
		_far_t += dt
		if _far_t >= 0.5:
			_far_t = 0.0
			_update_far(e)
	_update_cities(e, dt)
	_update_points(e, dt)
	if water_view != null:
		water_view.update(e.position, dt)
	if build_view != null:
		build_view.update(e.position, dt)
	if road_view != null:
		road_view.update(e.position, dt)
		if road_view.segments_changed:
			road_view.segments_changed = false
			view.set_road_exclusions(road_view.segments)
	if _debug != null and _debug.visible:
		_debug.text = debug_text(e)
	if _flight != null:
		_flight.visible = e.flying or alt_ground > 8.0
		if _flight.visible:
			_flight.text = speed_text(e) + ("" if e.flying else " • V para voar")
	if _map != null and _map.visible:
		_update_map(e)


## Liga ou desliga o modo criador (tecla ou menu de pausa).
func toggle_creator(e: EntityState) -> void:
	if creator == null:
		return
	creator.toggle(e)
	if hud != null:
		hud.toast("Modo criador LIGADO: você voa, não leva dano e a mira é o pincel." if creator.active else "Modo criador desligado.", Style.GOLD, 2.5)
	if not creator.active and session != null:
		for txt in session.record_new_builds():     # CN-09: o que você ergueu entra na crônica
			world.bus.record("cidade", "", str(txt), {})
			if hud != null:
				hud.toast(str(txt), Style.TEXT_DIM, 3.0)


func creator_active() -> bool:
	return creator != null and creator.active


## Pontos de interesse: desenha os de perto e avisa quando você acha um médio ou maior.
func _update_points(e: EntityState, dt: float) -> void:
	if points_view == null:
		return
	if points_view.points == null:
		var pts: WorldPoints = session.points if session != null and session.points != null else WorldPoints.new(terrain, _places if _places != null else PlanetPlaces.new(terrain))
		points_view.setup(terrain, pts, frame)
	points_view.update(e.position, dt, alt_ground < 3000.0)
	if points_view.zones_dirty and points_view.stats.fila == 0:
		points_view.zones_dirty = false
		view.set_point_exclusions(points_view.tree_zones())
	_find_t += dt
	if _find_t < 0.5 or session == null:
		return
	_find_t = 0.0
	var fd := PlanetMath.normalized(frame.to_global(e.position))
	for p in points_view.points.near(fd, 260.0, ["medio", "grande", "extraordinario"], 400):
		var dist := PlanetMath.angle(PlanetMath.of(p.dir), fd) * terrain.spec.radius()
		if dist > float(p.raio) + (25.0 if str(p.escala) == "medio" else 60.0):
			continue
		var r := session.discover(p, e.nome, session.player_iid())
		if bool(r.novo) and hud != null:
			hud.toast("Achado: %s" % str(p.rotulo), Style.GOLD, 3.5)


## Cidades: as de perto aparecem (silhueta de longe, prédio por prédio perto, colisão na rua);
## as que ficaram longe saem. Cada uma tem o seu referencial tangente, fixo no planeta.
func _update_cities(e: EntityState, dt: float) -> void:
	_city_t += dt
	if _city_t >= 1.0:
		_city_t = 0.0
		if _places == null:
			_places = session.planet_places() if session != null and session.planet_places() != null else PlanetPlaces.new(terrain)
		var fd := PlanetMath.normalized(frame.to_global(e.position))
		var R := terrain.spec.radius()
		var keep := {}
		for pl in _places.near(fd, 9000.0, 400):
			var d := PlanetMath.angle(PlanetMath.of(pl.dir), fd) * R
			var plan_r := float(CityPlan.PERFIS.get(str(pl.tipo), CityPlan.PERFIS.cidade).raio) * 1.7
			if d > plan_r + CIDADE_VER_M:
				continue
			keep[str(pl.id)] = true
			if not _cities.has(str(pl.id)):
				_open_city(pl)
		var changed := false
		for pid in _cities.keys():
			if not keep.has(pid):
				var cr: Dictionary = _cities[pid]
				(cr.view as CityView).clear_statics()
				(cr.view as Node).queue_free()
				_cities.erase(pid)
				changed = true
		for pid in keep:
			if not _known_zones.has(pid):
				changed = true
		if changed:
			# Dentro da cidade não nasce mato do terreno (as árvores de lá são das praças e parques).
			_known_zones = keep
			var zones := []
			for pid in _cities:
				var cp: CityPlan = _cities[pid].plano
				zones.append([PlanetMath.of(_cities[pid].dir), cos(cp.raio * 1.04 / R)])
			view.set_tree_exclusions(zones)
	var night := 0.0
	if not world.weather.is_empty():
		var enu := WeatherSystem.sun_enu(float(world.weather.get("hora", 12.0)), float(world.weather.get("lat", 35.0)))
		night = clampf((0.06 - enu.z) / 0.16, 0.0, 1.0)
	var inside_city := ""
	for pid in _cities:
		var v: CityView = _cities[pid].view
		var lp := v.transform.affine_inverse() * e.position
		v.update(lp)
		v.set_night(night)
		if (_cities[pid].plano as CityPlan).inside(lp.x, lp.z):
			inside_city = pid
	# Gente na rua: só na cidade em que você está (anexo II §56).
	if _crowd != null and _crowd_city != inside_city:
		_crowd.clear()
		_crowd = null
	if inside_city != _city_here:
		_city_here = inside_city
		if not inside_city.is_empty() and session != null and session.civs != null:
			var cp0: CityPlan = _cities[inside_city].plano
			var pid := session.civs.id_at(PlanetMath.of(_cities[inside_city].dir))
			session.civs.touch(session.state.data, pid, session.now())
			var b := session.civs.base(pid)
			if not b.is_empty() and hud != null:
				var cap := " — capital de" if str(b.capital) == inside_city else " —"
				hud.toast("%s (%s)%s %s • %s %s" % [cp0.nome, str(PlanetPlaces.TIPOS.get(cp0.tipo, {}).get("rotulo", cp0.tipo)), cap, b.nome, b.lider.titulo, b.lider.nome], Style.GOLD, 4.0)
	if _crowd == null and not inside_city.is_empty() and registry != null and registry.has("base:entidade.habitante"):
		_crowd = CityCrowd.new(world, _cities[inside_city].plano, registry.get_def("base:entidade.habitante"))
		_crowd_city = inside_city
	if _crowd != null:
		var cv: CityView = _cities[_crowd_city].view
		_crowd.xf = cv.transform
		_crowd.tick(dt, cv.transform.affine_inverse() * e.position, float(world.weather.get("hora", 12.0)))


func _open_city(pl: Dictionary) -> void:
	var cf := LocalFrame.at_global(terrain.spec, PlanetMath.of(pl.dir), float(pl.get("altura", 0.0)))
	var pg := PlanetGround.new(terrain, cf)
	var tr := terrain
	var ground := func(x: float, z: float) -> float: return pg.surface_at(x, z)
	var water := func(x: float, z: float) -> bool: return tr.height_dir(PlanetMath.normalized(cf.to_global(Vector3(x, 0.0, z)))) < 1.0
	var plan := CityPlan.new(pl, ground, water)
	var v := CityView.new()
	v.state = CityState.open(store.dir, str(pl.id))
	get_parent().add_child(v)
	if session != null:
		v.arquitetura = session.architecture_at(str(pl.id))
	# Cidade desenhada pelo criador (CN-06): o estilo escolhido dá as cores e o material.
	var est: Dictionary = WorldBuilds.cfg().get("cidades", {}).get("estilos", {}).get(str(pl.get("estilo", "")), {})
	if est.has("parede"):
		v.arquitetura = {"parede": str(est.parede), "telhado": str(est.get("telhado", "")), "material": str(est.get("material", ""))}
	v.setup(plan, world)
	v.set_frame_transform(cf.rebase_transform(frame))
	_cities[str(pl.id)] = {"view": v, "frame": cf, "plano": plan, "dir": pl.dir, "lugar": pl}


## A cidade aberta (vista, referencial, plano, lugar) pelo id do lugar, ou vazio.
func city_entry(pid: String) -> Dictionary:
	return _cities.get(pid, {})


## Os lugares do planeta mudaram (cidade desenhada ou apagada no modo criador): esquece o que já
## tinha gerado, fecha a cidade da célula mexida e deixa a próxima atualização abrir de novo.
func refresh_places(pid: String = "") -> void:
	if _places != null:
		_places.clear_cache()
	if session != null and session.planet_places() != null:
		session.planet_places().clear_cache()
	if not pid.is_empty() and _cities.has(pid):
		var cr: Dictionary = _cities[pid]
		(cr.view as CityView).clear_statics()
		(cr.view as Node).queue_free()
		_cities.erase(pid)
	_known_zones = {}
	_city_t = 99.0
	if road_view != null:
		road_view.changed()


## O cenário para o Cinema remontar uma gravação feita aqui (Nova história → Filmar): o pedaço do
## planeta (semente, tamanho, referencial de agora) e as cidades abertas por perto. As posições da
## gravação são deste referencial.
func replay_arena(base: Dictionary) -> Dictionary:
	var ar := base.duplicate(true)
	ar.erase("spawns")
	ar.raio = 1.0e9
	var places := []
	for pid in _cities:
		var cr: Dictionary = _cities[pid]
		if cr.has("lugar"):
			places.append((cr.lugar as Dictionary).duplicate(true))
	ar.planeta = {"seed": terrain.seed_value, "spec": terrain.spec.to_dict(), "frame": frame.to_dict(), "cidades": places, "loja": store.dir}
	return ar


## Explosão perto de uma cidade: os prédios levam o dano (e o que caiu fica caído — gravado).
func _on_city_fx(kind: String, pos: Vector3, scale: float, _color: Color, extra: Dictionary) -> void:
	if kind != "explosao" or _cities.is_empty():
		return
	var energy := float(extra.get("energia", scale * 40.0))
	for pid in _cities:
		var cr: Dictionary = _cities[pid]
		var v: CityView = cr.view
		var local := v.transform.affine_inverse() * pos
		if Vector2(local.x, local.z).length() > (cr.plano as CityPlan).raio + scale * 2.0:
			continue
		var arq: Dictionary = session.architecture_at(str(pid)) if session != null else {}
		var changed := v.state.apply_blast(cr.plano, local, scale * 1.5, energy, Materials.get_def(Forja.registry, str(arq.get("material", ""))), str(extra.get("tipo_dano", "explosao")))
		if not changed.is_empty():
			v.state.save()
			v.refresh_buildings(changed)
			var fallen := changed.filter(func(bid: String) -> bool: return str(v.state.state_of(bid).get("estado", "")) == "destruido").size()
			if fallen > 0 and session != null and session.civs != null:
				var pid2 := session.civs.id_at(PlanetMath.of(cr.dir))
				session.civs.incident(session.state.data, pid2, "destruicao", float(fallen), session.now())
				session.civs.incident(session.state.data, pid2, "super", 1.0, session.now())
			if fallen > 0:
				world.bus.record("cidade", (cr.plano as CityPlan).nome, ("1 prédio desabou em %s" % (cr.plano as CityPlan).nome) if fallen == 1 else ("%d prédios desabaram em %s" % [fallen, (cr.plano as CityPlan).nome]), {})


## Explosão perto das construções do criador (CN-04): peças de obras físicas e habitáveis levam
## dano pela dureza do material; quebradas viram ruína e ficam gravadas. Obra que passa da metade
## em ruínas vai para a crônica do universo.
func _on_build_fx(kind: String, pos: Vector3, scale: float, _color: Color, extra: Dictionary) -> void:
	if kind != "explosao" or store == null or build_view == null:
		return
	var b := store.builds()
	if b.is_empty():
		return
	var energy := float(extra.get("energia", scale * 40.0))
	var res := b.damage_at(frame.to_global(pos), scale * 1.5, energy, func(mat: String) -> float: return Materials.prop(Materials.get_def(Forja.registry, mat), "dureza"))
	if (res.obras as Array).is_empty():
		return
	store.save_builds()
	for id in res.obras:
		build_view.changed(str(id))
	for id2 in res.arruinadas:
		var o := b.get_obra(str(id2))
		var text := session.record_ruin(str(o.get("nome", "Uma construção")), PlanetMath.of(o.dir)) if session != null else ""
		if not text.is_empty():
			world.bus.record("cidade", str(o.get("nome", "")), text, {})
			if hud != null:
				hud.toast(text, Style.TEXT_DIM, 3.0)


func cities_debug() -> String:
	var out := []
	for pid in _cities:
		var cp: CityPlan = _cities[pid].plano
		var cv: CityView = _cities[pid].view
		out.append("%s (%s, %.1f km, %d ladrilhos, último %.0f ms)" % [cp.nome, cp.tipo, cp.raio / 1000.0, cv.built_tiles, cv.last_tile_ms])
	return ", ".join(out)


## Alcance da câmera e neblina pela altitude: no chão, quilômetros; em órbita, o planeta
## inteiro. O plano de corte próximo cresce junto (precisão de profundidade).
func _scale_view(e: EntityState) -> void:
	if cam == null:
		return
	var R := terrain.spec.radius()
	var h := maxf(frame.altitude_at(e.position), 0.0) + 2.0
	var horizon_m := sqrt(2.0 * R * h + h * h) + sqrt(2.0 * R * 12000.0)
	var near := clampf(alt_ground / 4000.0, 0.05, 50.0)
	var far := clampf(horizon_m * 1.15, 6000.0, R * 3.0)
	# Vulkan (Mobile/Forward+) usa profundidade invertida: aguenta a razão longe/perto do
	# planeta inteiro. O renderizador de compatibilidade (OpenGL) não: lá a razão fica limitada
	# (o horizonte vai até onde a precisão de profundidade permite).
	if _compat:
		far = minf(far, near * 2.0e5)
	cam.near = near
	cam.far = far
	if env != null:
		if _fog_base < 0.0:
			_fog_base = env.fog_density
		# Mais alto, ar mais rarefeito entre o olho e o chão: menos neblina.
		# O tempo (WeatherView) multiplica isto pela neblina, chuva e nuvens do lugar.
		env.set_meta("neblina_base", _fog_base / (1.0 + maxf(alt_ground, 0.0) / 400.0) * 0.35)


func speed_text(e: EntityState) -> String:
	var v := e.velocity.length()
	var mach := v / 343.0
	var kmh := v * 3.6
	var regime := "caminhada"
	if e.flying:
		regime = "voo"
		if mach >= 25.0:
			regime = "velocidade orbital"
		elif mach >= 5.0:
			regime = "hipersônico"
		elif mach >= 1.0:
			regime = "supersônico"
	return "%s • %s km/h (Mach %.1f) • %s acima do chão" % [regime, PlanetSpec._thousands(roundi(kmh)), mach,
		("%.1f km" % (alt_ground / 1000.0)) if alt_ground >= 1000.0 else ("%.0f m" % alt_ground)]


## Painel de depuração planetária (§212): o custo real de cada parte.
func debug_text(e: EntityState) -> String:
	var spec := terrain.spec
	var g := frame.to_global(e.position)
	var c := PlanetCoord.from_global(spec, g)
	var ll := c.lat_lon(spec)
	var st := view.stats
	var n_edit := 0
	for k in terrain.edits:
		n_edit += 1
	return "Planeta: raio %s km • face %s • chunk %s, %s (+%.1f, %.1f m)\n%.6f°, %.6f° • altitude %.1f m (chão %.1f m)\nLocal: %.1f, %.1f, %.1f • distância da origem física %.0f m • trocas de origem %d\nNível da quadtree do chunk: %d • chunks possíveis: %s • alterados: %d\nCarregados: %d físicos, %d visuais, %d intermediários • fila %d • tarefas %d\nGeração: %.0f ms por chunk (thread) • plano dos anéis %.1f ms • primeiro anel %.0f ms\nGrades físicas no chão: %d • consultas ao chão: %d\nHorizonte: %d nós (nível até %d, %d além do horizonte) • fila %d • %s\nEntidades ativas: %d • RAM estática %.0f MB • %d FPS (%.1f ms)" % [
		PlanetSpec._thousands(roundi(spec.radius() / 1000.0)), PlanetMath.FACE_ROTULO[c.face], PlanetSpec._thousands(c.i), PlanetSpec._thousands(c.j), c.x, c.z,
		ll[0], ll[1], c.h, ground.altitude_at(e.position.x, e.position.z),
		e.position.x, e.position.y, e.position.z, e.position.length(), rebases,
		spec.chunk_level(), PlanetSpec._thousands(spec.chunk_capacity()), n_edit,
		int(st.fisico), int(st.visual), int(st.intermediario), int(st.fila), view._tasks.size(),
		float(st.ms_ultimo), float(st.plano_ms), _gen_ms, ground.grid_count(), ground.queries,
		int(horizon.stats.nos), int(horizon.stats.nivel_max), int(horizon.stats.descartados_horizonte), int(horizon.stats.pendentes), speed_text(e),
		world.entities.size(), OS.get_static_memory_usage() / 1048576.0, Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)] + "\n" + universe_debug() + ("\nCidades: " + cities_debug() if not _cities.is_empty() else "")


func toggle_debug() -> void:
	if _debug != null:
		_debug.visible = not _debug.visible


func save_position(e: EntityState) -> Error:
	if e == null:
		return ERR_INVALID_DATA
	if uw != null and uw.player != null:
		e = uw.player                     # a posição salva é a sua (mesmo controlando outro com Tab)
	if uw != null:
		var err := uw.save_all()
		if err != OK:
			return err
	var c := PlanetCoord.from_global(terrain.spec, frame.to_global(e.position))
	return store.save_planet_position(who, c, frame.ex, frame.dir_to_global(e.facing), {"universo": universe_id})


## Cratera pedida pela simulação (explosão de confronto, poder com `crateras`): grava no mundo.
## No máximo uma a cada 0,4 s de jogo, e só a partir de 1 m de raio.
var _last_impact := -10.0


func _on_terrain_impact(pos: Vector3, radius: float, depth: float, _cause: String) -> void:
	if radius < 1.0 or world.clock.time - _last_impact < 0.4:
		return
	_last_impact = world.clock.time
	edit_terrain_at(pos, "cratera", radius, depth)


## Alteração do terreno pelo jogo (cratera etc.): grava, refaz o chão e os chunks tocados.
func edit_terrain_at(local: Vector3, tipo: String, raio: float, valor: float) -> Error:
	var d := PlanetMath.normalized(frame.to_global(local))
	var err := store.edit_terrain({"tipo": tipo, "centro": PlanetMath.to_array(d), "raio": raio, "valor": valor})
	var keys: Array = store.meta.get("ultimas_chaves", [])
	ground.invalidate(keys)
	view.refresh(keys)
	return err


# ------------------------------------------------------------------ universo vivo

func _on_universe_event(ev: Dictionary) -> void:
	if hud == null:
		return
	match str(ev.get("tipo", "")):
		"encarnado_morreu":
			hud.toast("%s morreu%s. A história segue — você volta a ser o criador." % [ev.nome, (" pelas mãos de %s" % ev.por) if not str(ev.por).is_empty() else ""], Style.WARN, 6.0)
			_death_t = 4.0
			_id_t = 99.0
		"encarnado_caiu":
			hud.toast("%s caiu%s, mas foi socorrido (regra do universo: ferido e resgatado)." % [ev.nome, (" diante de %s" % ev.por) if not str(ev.por).is_empty() else ""], Style.WARN, 4.0)
		"morreu":
			hud.toast("%s morreu%s. Está na crônica." % [ev.nome, (" pelas mãos de %s" % ev.por) if not str(ev.por).is_empty() else ""], Style.WARN, 4.0)
		"derrota":
			hud.toast("%s caiu diante de %s%s." % [ev.nome, ev.por, " — vingança cumprida" if str(ev.get("subtipo", "")) == "vinganca" else ""], Style.GOLD, 3.0)
		"chegada":
			hud.toast("%s chegou a %s" % [ev.nome, ev.nome_regiao], Style.GOLD, 2.5)
		"regiao":
			var rid := str(ev.regiao)
			var pop: Dictionary = Multiscale.ensure_population(session).get(rid, {})
			hud.toast("%s — %s habitantes, %s • %d personagem(ns) do universo vivendo aqui" % [session.region(rid).get("nome", rid), PlanetSpec._thousands(int(pop.get("populacao", 0))), pop.get("estado", ""), int(ev.quantos)], Style.GOLD, 3.5)
		"populacao":
			hud.toast("%s agora está %s" % [session.region(str(ev.regiao)).get("nome", ev.regiao), ev.agora], Style.GOLD, 3.0)
		"retomou":
			hud.toast("%s retomou a viagem de onde você o deixou (caminho refeito)" % ev.nome, TRAVEL_COLOR, 2.5)
		"partiu":
			hud.toast("%s partiu para %s" % [ev.nome, session.region(str(ev.para)).get("nome", ev.para)], TRAVEL_COLOR, 3.0)
		"tecnica":
			hud.toast("%s descobriu \"%s\" — %s para aprovar" % [ev.nome, ev.tecnica, Forja.key_of("painel_universo")], Style.GOLD, 4.0)
		"regiao_avancou":
			hud.toast("Um dia se passou em %s" % session.region(str(ev.regiao)).get("nome", ev.regiao), Style.TEXT_DIM, 2.0)
		"viajante":
			var rec: Dictionary = session.instances().get(str(ev.inst), {})
			var v: Dictionary = rec.get("viagem", {})
			hud.toast("%s passa por aqui %s, a caminho de %s" % [ev.nome, v.get("meio_nome", "viajando"), session.region(str(v.get("para", ""))).get("nome", "?")], TRAVEL_COLOR, 3.0)


## Nome de cada região de corpo inteiro, no lugar dela (as construções vêm com as civilizações).
func _update_labels() -> void:
	for rid in _labels.keys():
		if not presence.live.has(rid):
			(_labels[rid] as Node).queue_free()
			_labels.erase(rid)
	for rid in presence.live:
		var lb: Label3D = _labels.get(rid)
		if lb == null:
			lb = Label3D.new()
			lb.text = "%s\n%s" % [session.region(str(rid)).get("nome", rid), session.region_planet(str(rid)).get("tipo", "")]
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.font_size = 72
			lb.pixel_size = 0.02
			lb.modulate = Style.GOLD
			lb.outline_size = 12
			lb.no_depth_test = false
			get_parent().add_child(lb)
			_labels[rid] = lb
		lb.position = (presence.live[rid] as Vector3) + Vector3(0.0, 9.0, 0.0)


## Violência perto de um lugar de corpo inteiro assusta a população dele (consequência que fica).
func _on_world_sound(ev: Dictionary) -> void:
	if not str(ev.natureza) in ["explosao", "derrota", "confronto"]:
		return
	for rid in presence.live:
		if (presence.live[rid] as Vector3).distance_to(ev.pos) < 400.0:
			Multiscale.note_violence(session, str(rid), 0.05 if str(ev.natureza) != "derrota" else 0.03)


## Nível 1: quem está a até alguns km aparece de longe (marcador simples, sem física), no lugar
## onde o universo diz que está — inclusive quem viaja, andando.
func _update_far(e: EntityState) -> void:
	var keep := {}
	for iid in multiscale.levels:
		if int(multiscale.levels[iid]) != 1:
			continue
		var d := session.planet_dir(str(iid))
		if d.is_empty():
			continue
		var rec: Dictionary = session.instances()[iid]
		var p := presence.local_of(d)
		if not rec.has("viagem") and not rec.has("parado"):
			var off: Array = rec.get("pos", [0.0, 0.0, 0.0])
			p = presence.local_of(d) + Vector3(float(off[0]), 0.0, float(off[2]))
			p.y = world.ground_at(p.x, p.z)
		var flying := rec.has("viagem") and str(rec.viagem.get("tipo_meio", "")) == "ar"
		if flying:
			p.y += PlanetPresence.FLY_ALT
		var mk: Node3D = _far.get(iid)
		if mk == null:
			mk = _far_marker(str(rec.get("def", {}).get("nome", "?")), rec.has("viagem"))
			_far[iid] = mk
		mk.position = p
		var dist := Vector2(p.x - e.position.x, p.z - e.position.z).length()
		mk.scale = Vector3.ONE * clampf(dist / 400.0, 1.0, 6.0)
		(mk.get_child(1) as Label3D).visible = dist < 2500.0
		keep[iid] = true
	for iid in _far.keys():
		if not keep.has(iid):
			(_far[iid] as Node).queue_free()
			_far.erase(iid)


func _far_marker(nome: String, traveling: bool) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.8
	mi.mesh = cap
	mi.position = Vector3(0, 0.9, 0)
	mi.material_override = Style.glow_mat(TRAVEL_COLOR if traveling else Style.GOLD, 1.2)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var lb := Label3D.new()
	lb.text = nome
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 48
	lb.pixel_size = 0.02
	lb.position = Vector3(0, 2.6, 0)
	lb.modulate = TRAVEL_COLOR if traveling else Style.GOLD
	lb.outline_size = 10
	root.add_child(lb)
	get_parent().add_child(root)
	return root


func universe_debug() -> String:
	if session == null:
		return "Universo: nenhum (mundo sem universo)"
	var trav := session.travelers()
	var stuck := 0
	for iid in session.instances():
		if session.instances()[iid].has("parado"):
			stuck += 1
	var ind: Dictionary = session.state.data.get("indicadores", {})
	return "Universo: dia %d, %s • %d regiões (%d de corpo inteiro) • %d viajando (%d de corpo inteiro), %d parados\nEscalas: nível 0 %d • nível 1 (vistos de longe) %d • nível 2 (distantes) %d • regiões que avançaram %d • população %s, %d região(ões) em crise" % [
		session.day(), UniverseSession.duration_text(fmod(session.now(), 86400.0) / 3600.0), session.regions().size(), presence.live.size(), trav.size(), presence.bodies.size(), stuck,
		int(multiscale.stats.nivel0), int(multiscale.stats.nivel1), int(multiscale.stats.nivel2), int(multiscale.stats.regioes_simuladas), PlanetSpec._thousands(int(ind.get("populacao", 0))), int(ind.get("regioes_em_crise", 0))]


# ------------------------------------------------------------------ globo (M)

func toggle_map(e: EntityState) -> void:
	if _map == null:
		_map = PanelContainer.new()
		_map.add_theme_stylebox_override("panel", Style.box(Color(0.03, 0.025, 0.05, 0.94), Style.LINE, 1, 8, 6))
		_map.set_anchors_preset(Control.PRESET_CENTER)
		_map.custom_minimum_size = Vector2(900, 600)
		_map.position = Vector2(-450, -300)
		var hb := HBoxContainer.new()
		_map.add_child(hb)
		var vb := VBoxContainer.new()
		vb.custom_minimum_size = Vector2(540, 0)
		hb.add_child(vb)
		var top := HBoxContainer.new()
		top.add_child(Style.label("Você (vermelho) • regiões (dourado) • lugares (branco) • viajantes (azul) • roda: zoom", 13, Style.TEXT))
		top.add_child(Style.button("+", func() -> void: _map_zoom(0.6), 26))
		top.add_child(Style.button("−", func() -> void: _map_zoom(1.0 / 0.6), 26))
		top.add_child(Style.button("planeta", func() -> void:
			_map_alt = terrain.spec.radius() * 0.9
			_map_t = 99.0, 26))
		vb.add_child(top)
		var svc := SubViewportContainer.new()
		svc.stretch = true
		svc.custom_minimum_size = Vector2(540, 400)
		svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		svc.gui_input.connect(_on_map_input)
		vb.add_child(svc)
		_map_vp = SubViewport.new()
		_map_vp.own_world_3d = true
		svc.add_child(_map_vp)
		var env := WorldEnvironment.new()
		var en := Environment.new()
		en.background_mode = Environment.BG_COLOR
		en.background_color = Color("#06050a")
		en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		en.ambient_light_color = Color(0.55, 0.55, 0.62)
		en.ambient_light_energy = 0.9
		env.environment = en
		_map_vp.add_child(env)
		_map_cam = Camera3D.new()
		_map_cam.fov = 45.0
		_map_cam.far = 20000.0
		_map_vp.add_child(_map_cam)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-30, -35, 0)
		_map_cam.add_child(sun)
		_map_globe = GlobeView.new()
		_map_vp.add_child(_map_globe)
		_map_globe.setup(terrain.gen)
		_map_globe.max_level = 9
		_map_marker = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		_map_marker.mesh = sm
		_map_marker.material_override = Style.glow_mat(Style.ACCENT, 3.0)
		_map_vp.add_child(_map_marker)
		_map_marks = Node3D.new()
		_map_vp.add_child(_map_marks)
		_map_list = Style.label("", 12, Style.TEXT)
		_map_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_map_list.custom_minimum_size = Vector2(540, 0)
		vb.add_child(_map_list)
		# À direita: o que está escolhido e os lugares para ir (clicar no globo ou na lista).
		var right := VBoxContainer.new()
		right.custom_minimum_size = Vector2(330, 0)
		hb.add_child(right)
		right.add_child(Style.label("Ir até (clique no globo ou na lista)", 14, Style.GOLD))
		_map_sel = Style.label("Nada escolhido.", 13, Style.TEXT)
		_map_sel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(_map_sel)
		var go := HBoxContainer.new()
		_map_go_direct = Style.button("Ir direto (criador)", func() -> void: _map_go(false), 30)
		_map_go_travel = Style.accent_button("Viajar até lá", func() -> void: _map_go(true), 30)
		_map_go_direct.disabled = true
		_map_go_travel.disabled = true
		go.add_child(_map_go_direct)
		go.add_child(_map_go_travel)
		right.add_child(go)
		# Quem mora na região escolhida: dá para encarnar daqui (GP-01, pelo mapa).
		_map_people = VBoxContainer.new()
		right.add_child(_map_people)
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		right.add_child(sc)
		_map_rows = VBoxContainer.new()
		_map_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(_map_rows)
		_ui_layer.add_child(_map)
		_fill_map_rows(e)
		_map_fit()
		_update_map(e)
		return
	_map.visible = not _map.visible
	if _map.visible:
		_fill_map_rows(e)
		_map_fit()


var _map_sel: Label
var _map_go_direct: Button
var _map_go_travel: Button
var _map_rows: VBoxContainer
var _map_targets: Array = []          # {pos (globo), nome, tipo: regiao|lugar, rid, dir}
var _map_pick: Dictionary = {}


func map_open() -> bool:
	return _map != null and _map.visible


## Regiões do universo e lugares do planeta perto de você (os mais perto primeiro) — a conta é do
## `UniverseWorld.map_destinations` (runtime), aqui só se mostra.
func map_destinations(e: EntityState, max_places: int = 10) -> Array:
	if uw == null:
		return []
	return uw.map_destinations(e.position, max_places)


func _fill_map_rows(e: EntityState) -> void:
	if _map_rows == null or e == null:
		return
	for c in _map_rows.get_children():
		c.queue_free()
	_map_targets.clear()
	for t in map_destinations(e):
		var tt: Dictionary = t
		_map_targets.append(tt)
		var b := Style.button("%s%s — %s, %.0f km" % ["◆ " if str(tt.tipo) == "regiao" else "", tt.nome, tt.rotulo, float(tt.km)], func() -> void: _map_select(tt), 28)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_map_rows.add_child(b)


func _map_select(t: Dictionary) -> void:
	_map_pick = t
	var where := "região do universo" if str(t.tipo) == "regiao" else "lugar do planeta"
	var extra := ""
	if uw != null and uw.player != null:
		var tr := uw.trip_to(t.dir, uw.player.position)
		extra = ("\nViajando: %s (%s, %.0f km)." % [UniverseSession.duration_text(float(tr.horas)), tr.meio, float(tr.km)]) if bool(tr.get("ok", false)) else "\nViajando: %s." % str(tr.get("motivo", "sem caminho"))
	_map_sel.text = "%s — %s, %s, a %.0f km.%s" % [t.nome, t.rotulo, where, float(t.km), extra]
	_map_go_direct.disabled = uw == null
	_map_go_travel.disabled = uw == null or uw.is_creator()
	_fill_map_people(t)


var _map_people: VBoxContainer


## As pessoas da região escolhida no mapa que você pode encarnar (as mais notáveis primeiro).
func map_people(rid: String, limit: int = 5) -> Array:
	if uw == null or rid.is_empty():
		return []
	var rows := []
	for iid in session.instances_in(rid):
		if not uw.can_incarnate(str(iid)).is_empty():
			continue
		var rec: Dictionary = session.instances()[iid]
		rows.append({"iid": str(iid), "nome": str(rec.get("def", {}).get("nome", "?")),
			"peso": (2 if session.instance_origin(str(iid)) == "autoral" else 0) + (1 if bool(rec.get("importante", false)) else 0)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.peso) > int(b.peso) if int(a.peso) != int(b.peso) else str(a.nome) < str(b.nome))
	return rows.slice(0, limit)


func _fill_map_people(t: Dictionary) -> void:
	if _map_people == null:
		return
	for c in _map_people.get_children():
		c.queue_free()
	if str(t.get("tipo", "")) != "regiao":
		return
	var rows := map_people(str(t.rid))
	if rows.is_empty():
		return
	_map_people.add_child(Style.label("Encarnar alguém de %s:" % str(t.nome), 12, Style.TEXT_DIM))
	for r in rows:
		var iid := str(r.iid)
		var b := Style.button("Encarnar %s" % str(r.nome), func() -> void:
			var res := incarnate(iid)
			if not bool(res.get("ok", false)):
				_map_sel.text += "\nNão deu: %s" % str(res.get("erro", "")), 26)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_map_people.add_child(b)


var _map_alt := -1.0


## Começa perto o bastante para os destinos mais próximos se separarem no globo (clique funciona).
func _map_fit() -> void:
	var far := 3.0
	for t in _map_targets.slice(0, 8):
		far = maxf(far, float(t.km))
	_map_alt = clampf(far * 1000.0 * 2.6, 4000.0, terrain.spec.radius() * 0.9)
	_map_t = 99.0


func _map_zoom(f: float) -> void:
	_map_alt = clampf((_map_alt if _map_alt > 0.0 else terrain.spec.radius() * 0.9) * f, 2000.0, terrain.spec.radius() * 0.9)
	_map_t = 99.0


## Marcadores do mesmo tamanho na tela em qualquer zoom (fração da distância da câmera ao chão).
func _mark_size(f: float) -> float:
	var alt := _map_alt if _map_alt > 0.0 else terrain.spec.radius() * 0.9
	return GlobeView.VIEW_R * alt / terrain.spec.radius() * f


## Altura dos marcadores sobre o globo: uma fração da altura da câmera (nunca acima dela).
func _lift(f: float) -> float:
	var alt := _map_alt if _map_alt > 0.0 else terrain.spec.radius() * 0.9
	return 1.0 + alt / terrain.spec.radius() * f


func _mark_k() -> float:
	var alt := _map_alt if _map_alt > 0.0 else terrain.spec.radius() * 0.9
	return clampf(alt / (terrain.spec.radius() * 0.9), 0.00002, 1.0)


## Clique no globo: o marcador mais perto do clique (até 22 px) é escolhido; a roda aproxima.
func _on_map_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var bi := (ev as InputEventMouseButton).button_index
		if bi == MOUSE_BUTTON_WHEEL_UP:
			_map_zoom(0.8)
			return
		if bi == MOUSE_BUTTON_WHEEL_DOWN:
			_map_zoom(1.25)
			return
	if not (ev is InputEventMouseButton) or not (ev as InputEventMouseButton).pressed or (ev as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	var p := (ev as InputEventMouseButton).position
	var best := {}
	var bd := 22.0
	for t in _map_targets:
		var gp := _globe_point(t.dir, _lift(0.03))
		if _map_cam.is_position_behind(gp):
			continue
		var sp := _map_cam.unproject_position(gp)
		if sp.distance_to(p) < bd:
			bd = sp.distance_to(p)
			best = t
	if not best.is_empty():
		_map_select(best)


func _map_go(travel: bool) -> void:
	if _map_pick.is_empty() or uw == null:
		return
	var r := go_region(str(_map_pick.rid), travel) if str(_map_pick.tipo) == "regiao" else go_dir(_map_pick.dir, str(_map_pick.nome), travel)
	if not bool(r.get("ok", false)):
		_map_sel.text += "\nNão deu: %s" % str(r.get("motivo", r.get("erro", "")))


## Onde você está: o seu corpo, ou o olhar do criador.
func focus_pos() -> Vector3:
	if uw != null and uw.player != null:
		return uw.player.position
	return _last_e.position if _last_e != null else Vector3.ZERO


func focus_entity() -> EntityState:
	return uw.player if uw != null and uw.player != null else _last_e


## Ir até uma região / um ponto do planeta (painel e mapa): grava, e o mundo recarrega lá.
## Sem corpo (criador), vai direto: é um olhar, não uma viagem.
## FM-09: muda o lugar da região para onde você está; os lugares do planeta e as estradas refazem.
func move_region_here(rid: String) -> Dictionary:
	if session == null:
		return {"ok": false, "erro": "este mundo não está ligado a um universo"}
	var r := session.move_place(rid, PlanetMath.normalized(frame.to_global(focus_pos())), presence.live if presence != null else {})
	if bool(r.get("ok", false)):
		var map: Dictionary = store.meta.get("regioes_planeta", {})
		if _places != null:
			_places.set_fixed(map)
		if road_view != null:
			road_view.anchors = map
			road_view.changed()
		refresh_places()
	return r


func go_region(rid: String, travel: bool) -> Dictionary:
	if uw == null:
		return {"ok": false, "motivo": "sem universo"}
	var r := uw.go_to(rid, focus_pos(), store, who, travel)
	if bool(r.get("ok", false)):
		nav.erase("ir")
		Forja.goto("res://scenes/arena.tscn", {"mundo": nav})
	return r


func go_dir(d: PackedFloat64Array, nome: String, travel: bool) -> Dictionary:
	if uw == null:
		return {"ok": false, "motivo": "sem universo"}
	var r := uw.go_to_dir(d, nome, focus_pos(), store, who, travel)
	if bool(r.get("ok", false)):
		nav.erase("ir")
		Forja.goto("res://scenes/arena.tscn", {"mundo": nav})
	return r


# ------------------------------------------------------------------ encarnar e papel de criador (Etapa 2)

var _last_e: EntityState = null
var _death_t := -1.0
var _id_lbl: Label
var _id_t := 99.0


## Encarnar alguém do universo (GP-01): grava tudo e o mundo recarrega no corpo novo. Com
## `go_rid`, depois de entrar você viaja até lá (o tempo da viagem passa).
func incarnate(iid: String, go_rid: String = "") -> Dictionary:
	if uw == null:
		return {"ok": false, "erro": "sem universo"}
	var r := uw.incarnate(iid)
	if not bool(r.ok):
		return r
	(store.meta.get("posicoes", {}) as Dictionary).erase("inst:" + iid)   # entra onde a pessoa está AGORA
	store.save_meta()
	var nv := nav.duplicate(true)
	nv.inst = iid
	nv.erase("criador")
	nv.erase("olhar_novo")
	nv.erase("ir")
	if not go_rid.is_empty() and Ambitions.where_rid(session, iid) != go_rid:
		nv.ir = go_rid
	Forja.goto("res://scenes/arena.tscn", {"mundo": nv})
	return r


## Sair do corpo: você volta a ser o criador (um olhar no mesmo lugar) e a pessoa segue a vida.
## Com `watch_rid`, o olhar vai para essa região (assistir um fio, GP-13).
func leave_body(watch_rid: String = "") -> Dictionary:
	if uw == null:
		return {"ok": false, "erro": "sem universo"}
	var pos := focus_pos()
	if not uw.is_creator():
		var r := uw.leave_body()
		if not bool(r.ok):
			return r
	_enter_as_creator(pos, watch_rid)
	return {"ok": true}


func _enter_as_creator(pos: Vector3, watch_rid: String = "") -> void:
	var d := PlanetMath.normalized(frame.to_global(pos))
	if not watch_rid.is_empty():
		var wd := uw.arrival_dir(watch_rid)
		if not wd.is_empty():
			d = wd
	if uw.is_creator():
		uw.save_all()                    # quem está de corpo inteiro por perto volta para o universo
	session.state.data.olhar = {"dir": PlanetMath.to_array(d)}
	session.save()
	var c := PlanetCoord.from_global(terrain.spec, PlanetMath.scale(d, terrain.spec.radius()))
	(store.meta.posicoes as Dictionary)["olhar"] = {"planeta": c.to_dict(), "salvo_em": DefTypes.now_iso(), "universo": universe_id}
	store.save_meta()
	var nv := nav.duplicate(true)
	nv.inst = ""
	nv.criador = true
	nv.erase("ir")
	Forja.goto("res://scenes/arena.tscn", {"mundo": nv})


## Quem você encarnava morreu: o mundo fica um instante como está e você volta a ser o criador.
func _become_creator(e: EntityState) -> void:
	_enter_as_creator(e.position if e != null else focus_pos())


## Quem está mais perto e pode ser encarnado (tecla "encarnar"): [iid, nome] ou [].
func nearest_person(from: Vector3, max_m: float) -> Array:
	if uw == null:
		return []
	var best := ""
	var bd := max_m
	var bn := ""
	for o in world.entities:
		var iid := str(o.memory.get("inst_id", ""))
		if iid.is_empty() or iid == uw.player_iid or not o.is_active():
			continue
		var dd := o.position.distance_to(from)
		if dd < bd and uw.can_incarnate(iid).is_empty():
			bd = dd
			best = iid
			bn = o.nome
	return [best, bn] if not best.is_empty() else []


## HUD de quem você é (GP-02): nome, onde está e até 3 ambições da pessoa. Atualiza a cada 2 s.
func _tick_identity(dt: float) -> void:
	if _id_lbl == null or session == null:
		return
	_id_t += dt
	if _id_t < 2.0:
		return
	_id_t = 0.0
	_id_lbl.visible = true
	var where := where_text()
	if uw.is_creator():
		_id_lbl.text = "Criador (sem corpo) — %s\n%s: encarnar quem está perto • %s: painel" % [where, Forja.key_of("encarnar"), Forja.key_of("painel_universo")]
		return
	var amb := Ambitions.texts(session, uw.player_iid)
	var t := "%s — %s" % [uw.player.nome, where]
	for a in amb:
		t += "\n• " + str(a)
	if amb.is_empty():
		t += "\n(sem ambição forte agora)"
	_id_lbl.text = t


## "em Varn (Estado de X)" / "no mundo, perto de Varn".
func where_text() -> String:
	var f := focus_pos()
	var rows := uw.region_rows(f)
	var st := ""
	if session.civs != null:
		st = str(session.civs.at(uw.dir_of(f)).get("nome", ""))
	var place := ""
	if not rows.is_empty() and float(rows[0].km) >= 0.0:
		place = ("em %s" % rows[0].nome) if float(rows[0].km) < 1.5 else "a %.0f km de %s" % [float(rows[0].km), rows[0].nome]
	if place.is_empty():
		place = "no mundo"
	# A hierarquia do mundo: sub-região e região (ou o nome do mar).
	var hz := ""
	if session.planet != null and session.planet.planet != null:
		var hd := uw.dir_of(f)
		var hy: WorldHierarchy = session.planet.planet.hierarchy
		hz = str(hy.continent_of(hd).mar) if session.planet.planet.gen.elevation(hd) < 0.0 else "%s, %s" % [str(hy.subregion_of(hd).nome), str(hy.region_of(hd).nome)]
	return place + ((" (%s)" % st) if not st.is_empty() else "") + ((" — " + hz) if not hz.is_empty() else "")


func _update_map(e: EntityState) -> void:
	var d := PlanetMath.normalized(frame.to_global(e.position))
	var up := Vector3(d[0], d[1], d[2])
	var alt := _map_alt if _map_alt > 0.0 else terrain.spec.radius() * 0.9
	_map_cam.position = up * GlobeView.VIEW_R * (1.0 + alt / terrain.spec.radius())
	_map_cam.look_at(Vector3.ZERO, Vector3.UP if absf(up.y) < 0.98 else Vector3.FORWARD)
	# De perto, o relevo exagerado (bom para ver o planeta inteiro) passaria da câmera: achata.
	var k := _mark_k()
	var ex := clampf(30.0 * sqrt(k), 0.2, 30.0)
	if absf(_map_globe.exaggeration - ex) > 0.05 * ex:
		_map_globe.set_exaggeration(ex)
	_map_globe.max_level = 9 if k > 0.05 else (12 if k > 0.002 else 14)
	_map_globe.update_view(d, alt)
	_map_marker.position = up * GlobeView.VIEW_R * _lift(0.04)
	_map_marker.scale = Vector3.ONE * _mark_size(0.024)
	_map_t += get_physics_process_delta_time()
	if _map_t >= 1.0:
		_map_t = 0.0
		_draw_universe_on_map()


## Regiões e viajantes no globo, com a rota de quem viaja (posições reais, do universo).
func _draw_universe_on_map() -> void:
	for c in _map_marks.get_children():
		c.queue_free()
	if session == null:
		_map_list.text = "Este mundo não está ligado a um universo."
		return
	var gold := Style.glow_mat(Style.GOLD, 2.0)
	var blue := Style.glow_mat(TRAVEL_COLOR, 2.5)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	for r in session.regions():
		var pl := session.region_planet(str(r.id))
		if pl.is_empty():
			continue
		var mk := MeshInstance3D.new()
		mk.mesh = sm
		mk.material_override = gold
		mk.position = _globe_point(PlanetMath.of(pl.dir), _lift(0.03))
		mk.scale = Vector3.ONE * _mark_size(0.018)
		_map_marks.add_child(mk)
	# FM-09: as ligações entre lugares (do criador), em linha dourada.
	var seen := {}
	for r2 in session.regions():
		for o in r2.get("ligacoes", []):
			var key := "|".join([str(r2.id), str(o)] if str(r2.id) < str(o) else [str(o), str(r2.id)])
			var pa := session.region_planet(str(r2.id))
			var pb := session.region_planet(str(o))
			if seen.has(key) or pa.is_empty() or pb.is_empty():
				continue
			seen[key] = true
			var iml := ImmediateMesh.new()
			iml.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, gold)
			for q in 25:
				iml.surface_add_vertex(_globe_point(PlanetMath.slerp(PlanetMath.of(pa.dir), PlanetMath.of(pb.dir), q / 24.0), _lift(0.02)))
			iml.surface_end()
			var mil := MeshInstance3D.new()
			mil.mesh = iml
			_map_marks.add_child(mil)
	var white := Style.glow_mat(Color(0.9, 0.9, 0.95), 1.2)
	for t in _map_targets:
		if str(t.tipo) != "lugar":
			continue
		var mp := MeshInstance3D.new()
		mp.mesh = sm
		mp.material_override = white
		mp.position = _globe_point(t.dir, _lift(0.03))
		mp.scale = Vector3.ONE * _mark_size(0.011)
		_map_marks.add_child(mp)
	var lines := []
	for iid in session.travelers():
		var rec: Dictionary = session.instances()[iid]
		var v: Dictionary = rec.viagem
		if not bool(v.get("planeta", false)):
			continue
		var mk2 := MeshInstance3D.new()
		mk2.mesh = sm
		mk2.material_override = blue
		mk2.position = _globe_point(session.planet_dir(str(iid)), _lift(0.05))
		mk2.scale = Vector3.ONE * _mark_size(0.02)
		_map_marks.add_child(mk2)
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, blue)
		var L := float(v.comprimento)
		var n := clampi(int(L / 400000.0), 8, 160)
		for k in n + 1:
			im.surface_add_vertex(_globe_point(PlanetRoute.point_at(terrain.spec, v.rota, L * k / n).dir, _lift(0.02)))
		im.surface_end()
		var mi := MeshInstance3D.new()
		mi.mesh = im
		_map_marks.add_child(mi)
		var left_h := (L - float(v.progresso)) / maxf(float(v.velocidade), 0.1) / 3600.0
		lines.append("%s: %s → %s, %s, %.0f%% (faltam ~%s)" % [rec.def.get("nome", "?"), session.region(str(v.de)).get("nome", "?") if not str(v.de).is_empty() else "estrada",
			session.region(str(v.para)).get("nome", v.para), v.get("meio_nome", ""), 100.0 * float(v.progresso) / maxf(L, 1.0), UniverseSession.duration_text(left_h)])
	_map_list.text = ("Viajando:\n" + "\n".join(lines.slice(0, 6))) if not lines.is_empty() else "Ninguém viajando agora (dá para mandar alguém viajar no painel do universo, aba Personagens)."
	if session.civs != null and is_instance_valid(get_parent()) and get_parent().get("controlled") != null:
		var ce: EntityState = get_parent().get("controlled")
		var pid := session.civs.id_at(PlanetMath.normalized(frame.to_global(ce.position)))
		var here := "Aqui: " + session.civs.describe(session.state.data, pid)
		var orgs_here := Organizations.in_territory(session.state.data, pid)
		if not orgs_here.is_empty():
			orgs_here.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.prestigio) > float(b.prestigio))
			here += "\norganizações (%d): " % orgs_here.size() + ", ".join(orgs_here.slice(0, 5).map(func(o: Dictionary) -> String: return "%s (%s)" % [o.nome, o.rotulo]))
		_map_list.text = here + "\n\n" + _map_list.text


func _globe_point(d: PackedFloat64Array, lift: float) -> Vector3:
	return Vector3(d[0], d[1], d[2]) * GlobeView.VIEW_R * lift
