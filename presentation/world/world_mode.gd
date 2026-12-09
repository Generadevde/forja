class_name WorldMode
extends Node
## Modo "Mundo Principal" da arena (Era dos Universos Vivos, Etapa 1): o mesmo SimWorld, combate,
## poderes, itens e HUD da arena, mas sobre o terreno contínuo do universo, com streaming de
## chunks, mapa macro (M), painel de chunks (F4) e posição salva em coordenadas persistentes.

var store: WorldStore
var view: TerrainView
var world: SimWorld
var who := ""                       # chave da posição salva (def:<id>)
var universe_id := ""
var _map: Control
var _map_tex: ImageTexture
var _map_task := -1
var _map_img: Image
var _debug: Label
var _hud_layer: CanvasLayer
var _last_save_ms := 0
var hud: ForjaHUD
var session: UniverseSession        # o universo vivo: regiões moram em lugares do mapa
var anchors := {}                   # região -> id do lugar
var _live := {}                     # região materializada -> offset local
var _region_t := 0.0
var _here := ""                     # lugar onde o personagem está (para avisar ao chegar)
var _check_t := 0.0


## Encontro de dados (nada de objetos dentro: o encontro também vai para o instante salvo).
static func encounter(s: WorldStore, nav: Dictionary, registry: ContentRegistry) -> Dictionary:
	var hero_id := str(nav.get("jogador", "base:entidade.jhon_black"))
	var hero := registry.get_def(hero_id)
	if hero.is_empty():
		hero = registry.get_def("base:entidade.jhon_black")
	var key := "def:" + str(hero.get("id", ""))
	var g: Vector3
	if s.has_position(key):
		g = s.position_of(key)
	else:
		# Primeira vez: começa perto do lugar da primeira região do universo (se houver).
		var places := SettlementGenerator.new(s.terrain)
		var uni := UniverseSession.open(registry, str(nav.get("universo", "base:universo.exemplos")), "user://forja/universos")
		var anchors := WorldRegions.assign(s, places, uni.regions())
		var first := places.by_id(str(anchors.get(str(uni.regions()[0].get("id", "")), ""))) if not uni.regions().is_empty() else {}
		if not first.is_empty():
			g = s.terrain.find_spawn(Vector2(float(first.x) + float(first.raio) + 25.0, float(first.z)))
		else:
			g = s.terrain.find_spawn(Vector2.ZERO)
	var c := WorldCoords.chunk_of(g.x, g.z)
	var origin := Vector2((c.x + 0.5) * WorldCoords.CHUNK, (c.y + 0.5) * WorldCoords.CHUNK)
	var local := Vector3(g.x - origin.x, maxf(g.y, s.terrain.surface_at(g.x, g.z)) + 0.3, g.z - origin.y)
	return {"forja_encontro": 1, "seed": 0, "modo": "mundo", "titulo": "Mundo Principal",
		"premissa": "Chunk %d, %d. M: mapa • F4: chunks • Esc: salvar posição" % [c.x, c.y],
		"arena": {"raio": 1.0e9, "spawns": [[local.x, local.y, local.z]], "cores": {"ceu_topo": "#3d78c6", "ceu_horizonte": "#cfe0ea", "neblina": "#c8d8e2", "sol": "#fff1dc"},
			"sol": {"altura": 48.0, "azimute": 35.0}},
		"jogador": {"def": hero, "pos": [local.x, local.y, local.z], "equipe": 0},
		"aliados": [], "inimigos": [], "objetos": [], "itens": [], "objetivo": {"tipo": "livre", "texto": "Mundo Principal • M mapa • F4 chunks"},
		"escala": "super", "mundo": {"origem": [origin.x, origin.y], "quem": key, "universo": str(nav.get("universo", ""))}, "opcoes": nav}


func setup(s: WorldStore, w: SimWorld, enc: Dictionary, ui_layer: CanvasLayer, registry: ContentRegistry) -> void:
	store = s
	world = w
	_hud_layer = ui_layer
	who = str(enc.mundo.quem)
	universe_id = str(enc.mundo.universo)
	if not FileAccess.file_exists(store.dir.path_join("mundo.json")):
		store.save_meta()          # mundo novo: os metadados (seed, tamanho) ficam desde já
	view = TerrainView.new()
	view.name = "Terreno"
	get_parent().add_child(view)
	view.setup(store.terrain, world)
	var sp: Array = enc.jogador.pos
	session = UniverseSession.open(registry, universe_id, "user://forja/universos")
	anchors = WorldRegions.assign(store, view.places, session.regions())
	for rid in anchors:
		view.places.rename(str(anchors[rid]), str(session.region(str(rid)).get("nome", rid)))
	view.prime(Vector3(float(sp[0]), float(sp[1]), float(sp[2])))
	_debug = Style.label("", 12, Style.TEXT)
	_debug.position = Vector2(214, 152)
	_debug.visible = false
	_debug.add_theme_color_override("font_shadow_color", Color.BLACK)
	_debug.add_theme_constant_override("shadow_offset_x", 1)
	_debug.add_theme_constant_override("shadow_offset_y", 1)
	ui_layer.add_child(_debug)


func tick(e: EntityState) -> void:
	if e == null:
		return
	view.update(e.position, e.velocity)
	# Fora do mundo não se anda: a borda é o oceano do fim do mundo, mas o limite é duro.
	var g := world.to_global(e.position)
	var h := store.terrain.half - 2.0
	if absf(g.x) > h or absf(g.z) > h:
		var cl := Vector3(clampf(g.x, -h, h), g.y, clampf(g.z, -h, h))
		e.position = world.to_local(cl)
		if e.body != null and is_instance_valid(e.body):
			(e.body as Node3D).global_position = e.position
	if _debug.visible:
		_debug.text = debug_text(e)
	_check_t += get_physics_process_delta_time()
	if _check_t > 0.5:
		_check_t = 0.0
		_arrive(g)
	_region_t += get_physics_process_delta_time()
	if _region_t > 1.0:
		_region_t = 0.0
		_stream_regions(g)
	if _map != null and _map.visible:
		_map.queue_redraw()
	if _map_task >= 0 and WorkerThreadPool.is_task_completed(_map_task):
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1
		_map_tex = ImageTexture.create_from_image(_map_img)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store.dir))
		_map_img.save_png(ProjectSettings.globalize_path(store.dir.path_join("mapa.png")))
		if _map != null:
			_map.queue_redraw()


## Nível A ↔ C: quem mora numa região aparece de corpo inteiro quando você chega perto do lugar
## dela, e volta a ser só dado (com tudo o que fez guardado) quando você se afasta.
func _stream_regions(g: Vector3) -> void:
	for rid in anchors:
		var pl := view.places.by_id(str(anchors[rid]))
		if pl.is_empty():
			continue
		var d := Vector2(g.x - float(pl.x), g.z - float(pl.z)).length()
		if not _live.has(rid) and d < 650.0 and not session.instances_in(str(rid)).is_empty():
			var off := world.to_local(Vector3(float(pl.x), float(pl.y), float(pl.z)))
			session.load_region_at(world, str(rid), off)
			_live[rid] = off
		elif _live.has(rid) and d > 1000.0:
			var r := session.save_region_world(world, str(rid), _live[rid])
			for e in r.entidades:
				world.remove_entity(e)
			world.items.forget(r.itens)
			_live.erase(rid)
			session.save()


## Grava as regiões que estão de corpo inteiro (sem tirá-las do mundo) e o universo.
func save_regions() -> Error:
	for rid in _live:
		session.save_region_world(world, str(rid), _live[rid])
	return session.save()


## Chegou num lugar habitado: avisa uma vez (nome, tipo, população estimada).
func _arrive(g: Vector3) -> void:
	var inside := ""
	var info := {}
	for s in view.places.near(g.x, g.z, 0.0):
		if Vector2(g.x - float(s.x), g.z - float(s.z)).length() <= float(s.raio):
			inside = str(s.id)
			info = s
			break
	if inside != _here and not inside.is_empty() and hud != null:
		var reg_name := ""
		for rid in anchors:
			if str(anchors[rid]) == inside:
				var n := session.instances_in(str(rid)).size()
				reg_name = " • região do universo, %d personagem(ns) vivendo aqui" % n
		hud.toast("%s — %s, cerca de %d habitantes%s" % [info.nome, SettlementGenerator.TIPOS[str(info.tipo)].rotulo, int(info.populacao), reg_name], Style.GOLD, 3.0)
	_here = inside


func debug_text(e: EntityState) -> String:
	var g := world.to_global(e.position)
	var c := WorldCoords.chunk_of(g.x, g.z)
	var st := view.stats()
	var gh := store.terrain.surface_at(g.x, g.z)
	return "Chunk %d, %d  •  global %.0f, %.0f m  •  altitude %.1f m (chão %.1f)\nBioma: %s  •  mundo %s, seed %d\nChunks: %d físicos, %d visuais, %d intermediários  •  fila %d  •  %.1f ms/chunk (%d neste quadro)\nTotal: %d carregados, %d descarregados  •  %d FPS" % [
		c.x, c.y, g.x, g.z, g.y, gh, store.terrain.biome_at(g.x, g.z, gh), str(store.meta.get("tamanho", "")), int(store.meta.seed),
		st.fisico, st.visual, st.intermediario, st.fila, st.ms_por_chunk, st.montados_quadro, st.carregados_total, st.descarregados_total, Engine.get_frames_per_second()]


func toggle_debug() -> void:
	_debug.visible = not _debug.visible


## Mapa macro do mundo (bioma com relevo); gerado numa thread na primeira vez e guardado.
func toggle_map(e: EntityState) -> void:
	if _map == null:
		_map = Control.new()
		_map.set_anchors_preset(Control.PRESET_FULL_RECT)
		_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map.draw.connect(func() -> void: _draw_map(e))
		_hud_layer.add_child(_map)
		var cached := store.dir.path_join("mapa.png")
		if FileAccess.file_exists(cached):
			var img := Image.load_from_file(ProjectSettings.globalize_path(cached))
			if img != null:
				_map_tex = ImageTexture.create_from_image(img)
		if _map_tex == null and _map_task < 0:
			var t := store.terrain
			_map_task = WorkerThreadPool.add_task(func() -> void: _map_img = t.macro_image(160))
		return
	_map.visible = not _map.visible


func _draw_map(e: EntityState) -> void:
	var vp := _map.get_viewport_rect().size
	var side := minf(vp.x, vp.y) * 0.78
	var r := Rect2((vp - Vector2(side, side)) * 0.5, Vector2(side, side))
	_map.draw_rect(r.grow(10), Color(0.06, 0.05, 0.08, 0.92))
	if _map_tex == null:
		_map.draw_string(ThemeDB.fallback_font, r.position + Vector2(20, 40), "Desenhando o mapa do mundo…", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Style.TEXT)
		return
	_map.draw_texture_rect(_map_tex, r, false)
	var size0 := store.terrain.world_size_m()
	for s in view.places.all():
		var sp := r.position + Vector2((float(s.x) / size0 + 0.5) * side, (float(s.z) / size0 + 0.5) * side)
		var rad := 2.0 if str(s.tipo) == "aldeia" else (3.0 if str(s.tipo) == "vila" else 4.5)
		_map.draw_circle(sp, rad + 1.0, Color(0, 0, 0, 0.7))
		_map.draw_circle(sp, rad, Style.GOLD if str(s.tipo) == "cidade" else Color("#fff0f5"))
		if str(s.tipo) == "cidade":
			_map.draw_string(ThemeDB.fallback_font, sp + Vector2(6, 4), str(s.nome), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.TEXT)
	if e != null:
		var g := world.to_global(e.position)
		var size := store.terrain.world_size_m()
		var p := r.position + Vector2((g.x / size + 0.5) * side, (g.z / size + 0.5) * side)
		_map.draw_circle(p, 6.0, Color.BLACK)
		_map.draw_circle(p, 4.5, Style.ACCENT)
		var f := Vector2(e.facing.x, e.facing.z).normalized() * 14.0
		_map.draw_line(p, p + f, Style.ACCENT, 2.0)
	_map.draw_string(ThemeDB.fallback_font, r.position + Vector2(0, side + 30), "Mundo Principal — %s (%.1f km de lado)  •  M fecha" % [WorldCoords.PRESET_ROTULO.get(str(store.meta.get("tamanho", "")), ""), store.terrain.world_size_m() / 1000.0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Style.TEXT)


func save_position(e: EntityState) -> Error:
	if e == null:
		return ERR_INVALID_DATA
	_last_save_ms = Time.get_ticks_msec()
	var err := save_regions()
	if err != OK:
		return err
	return store.save_position(who, world.to_global(e.position), {"universo": universe_id})
