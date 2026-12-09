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


func setup(s: WorldStore, w: SimWorld, enc: Dictionary, ui_layer: CanvasLayer) -> void:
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
	return store.save_position(who, world.to_global(e.position), {"universo": universe_id})
