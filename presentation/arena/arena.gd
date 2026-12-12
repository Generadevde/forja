extends Node3D
## Cena de jogo: monta cenário, simulação, atores, efeitos, câmera e HUD a partir de
## um encontro (gerado ou do Laboratório). O relógio de simulação avança aqui, num lugar só.
##
## Forja.nav aceita:
##   {"encontro": {...}}                         — Batalha épica / Sobrevivência (gerados)
##   {"modo": "laboratorio", "jogador": id, "oponentes": [ids], "teste_poder": def}
##   {"modo": "laboratorio", "teste_item": def, "voltar": {"cena": path, "nav": {...}}}  (Oficina de Objetos)
##   {"modo": "laboratorio", "teste_entidade": def, "voltar": {...}}  (Gerador de personagens: ficha não aprovada)
##   {"evento": def | id, "assistir": bool}      — Acontecimento (Forja de Eventos)
##   {"captura": true, ...}                      — usado pela ferramenta de capturas

const ARENA_SCENE := "res://scenes/arena.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const UNIVERSE_SCENE := "res://scenes/universo.tscn"
const QUICK_PATH := "user://forja/snapshots/rapido.json"

var world: SimWorld
var runner: EncounterRunner
var enc: Dictionary = {}
var rig: CameraRig
var vfx: VfxRuntime
var hud: ForjaHUD
var actors: Dictionary = {}      # uid -> {body, visual}
var controlled: EntityState
var paused := false
var _ui_layer: CanvasLayer
var _pause_panel: Control
var _inv_panel: InventoryPanel
var enc_nav_cache: Dictionary = {}      # nav do laboratório (item em teste, para onde voltar)
var session: UniverseSession            # universo vivo (nav "universo"): a região carregada
var _universe_nav: Dictionary = {}
var world_mode: WorldMode = null        # Mundo Principal plano (terreno contínuo, chunks)
var planet_mode: PlanetMode = null      # Mundo Principal no planeta (Projeto Júpiter)
var audio: AudioRuntime                  # toca o que o SoundWorld da simulação emite (Anexo VIII)
var weather_view: WeatherView            # o tempo na tela (chuva, neve, céu, neblina, relâmpago)
var _world_store: WorldStore = null
var _result_panel: Control
var _prev_rmb := false
var _prev_app := [false, false, false, false, false]
var _radial_was_open := false
var _result_shown := false
var capture_mode := false
var wfx: WorldEffectsView
var presenter: EventPresenter
var _env: Environment
## Replays (Cinema, anexo V §165–167): F7 grava a partida; com "momentos importantes" ligado,
## um buffer circular guarda sozinho o antes e o depois de derrotas, grandes impactos etc.
var _story: Dictionary = {}             # Nova história: o capítulo que está sendo vivido aqui
var _story_inst: Dictionary = {}
var _story_wait := -1.0
var _rec: ReplayRecorder = null
var _ring: ReplayRecorder = null
var _rec_label: Label


func _ready() -> void:
	var nav: Dictionary = Forja.nav.duplicate(true)
	capture_mode = bool(nav.get("captura", false))
	enc = nav.get("encontro", {})
	if enc.is_empty() and nav.has("universo"):
		_universe_nav = nav.universo
		enc = _universe_encounter(_universe_nav)
	if enc.is_empty() and nav.get("mundo") is Dictionary:
		var mn: Dictionary = nav.mundo
		_world_store = WorldStore.open(str(mn.get("universo", "base:universo.exemplos")), "user://forja/universos", int(mn.get("seed", 0)), str(mn.get("tamanho", "epico")), str(mn.get("formato", "plano")))
		enc = PlanetMode.encounter(_world_store, mn, Forja.registry) if _world_store.is_planet() else WorldMode.encounter(_world_store, mn, Forja.registry)
	if enc.is_empty() and nav.has("evento"):
		var ev: Variant = nav.evento
		var def: Dictionary = ev if typeof(ev) == TYPE_DICTIONARY else Forja.registry.get_def(str(ev))
		enc = EncounterGenerator.new(Forja.registry).event_encounter(def, {"papel_jogador": str(nav.get("papel_jogador", "herois"))})
	if enc.is_empty():
		enc = _lab_encounter(nav)
	# No universo vivo valem as regras DELE (um universo seu pode ter regras próprias).
	var rules_id := str(_universe_nav.get("id", "")) if not _universe_nav.is_empty() else str(Forja.settings.get("universo_ativo", "base:universo.exemplos"))
	if _world_store != null:
		rules_id = str(enc.mundo.universo)
	world = SimWorld.new(Forja.registry, rules_id)
	if world.universe.is_empty():
		world = SimWorld.new(Forja.registry)
	world.trace_powers = true
	world.entity_added.connect(_on_entity_added)
	world.entity_removed.connect(_on_entity_removed)
	world.entity_changed.connect(_on_entity_changed)
	# Estilo visual do universo das regras (apresentação apenas).
	var uni_def := Forja.registry.get_def(rules_id)
	var est := Forja.registry.get_def(str(uni_def.get("estilo_visual", "")))
	if not est.is_empty():
		var ar: Dictionary = enc.get("arena", {})
		ar.estilo = est
	var built: Dictionary
	if _world_store != null:
		if not _world_store.is_planet():
			var o: Array = enc.mundo.origem
			world.set_terrain(_world_store.terrain, Vector2(float(o[0]), float(o[1])))
		built = ArenaBuilder.environment(self, enc.get("arena", {}), true)
	else:
		built = ArenaBuilder.build(self, enc.get("arena", {}))
	_env = built.get("ambiente")
	wfx = WorldEffectsView.new()
	add_child(wfx)
	wfx.setup(world)
	rig = CameraRig.new()
	add_child(rig)
	rig.sensitivity = float(Forja.settings.get("sensibilidade_mouse", 0.0025))
	rig.invert_y = bool(Forja.settings.get("inverter_y", false))
	rig.shake_mult = float(Forja.settings.get("tremor_camera", 1.0))
	vfx = VfxRuntime.new()
	add_child(vfx)
	vfx.setup(world, rig.cam)
	audio = AudioRuntime.new()
	audio.name = "Audio"
	add_child(audio)
	vfx.reduce_flashes = bool(Forja.settings.get("reduzir_flashes", false))
	vfx.shake_cb = rig.add_shake
	runner = EncounterRunner.new()
	var watch := bool(nav.get("assistir", false))
	if _world_store != null and _world_store.is_planet():
		# Planeta: chão da simulação e anel físico prontos antes do primeiro corpo.
		planet_mode = PlanetMode.new()
		planet_mode.registry = Forja.registry
		add_child(planet_mode)
		world.arena_radius = 1.0e9
		planet_mode.prepare(_world_store, world, enc)
	elif _world_store != null:
		# O terreno do núcleo físico existe antes do primeiro corpo cair nele.
		world_mode = WorldMode.new()
		add_child(world_mode)
	runner.setup(world, enc, "nenhum" if capture_mode else ("ia" if watch else "jogador"))
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	if world_mode != null:
		world.arena_radius = 1.0e9
		world_mode.setup(_world_store, world, enc, _ui_layer, Forja.registry)
	hud = ForjaHUD.new()
	hud.theme = Style.theme()
	_ui_layer.add_child(hud)
	audio.setup(world, rig.cam, _ui_layer)
	weather_view = WeatherView.new()
	weather_view.name = "Tempo"
	add_child(weather_view)
	weather_view.setup(world, rig.cam, _env, built.get("sol"), _ui_layer)
	hud.world = world
	hud.runner = runner
	hud.cam = rig.cam
	if world_mode != null:
		world_mode.hud = hud
	if planet_mode != null:
		planet_mode.setup_ui(_ui_layer, hud)
		hud.universe_mode = planet_mode.uw != null
		planet_mode.cam = rig.cam
		planet_mode.env = _env
		planet_mode.rebased.connect(_on_rebased)
	presenter = EventPresenter.new()
	add_child(presenter)
	presenter.setup(world, hud, rig, _env, self)
	var evgen := EventGenerator.new(Forja.registry)
	world.events.generator = func(s: int) -> Dictionary: return evgen.generate(s)
	world.events.auto_scheduled = str(enc.get("modo", "")) != "evento" and bool(Forja.settings.get("eventos_surpresa", false))
	if str(enc.get("modo", "")) != "evento" and bool(Forja.settings.get("eventos_surpresa", false)):
		world.events.surprise.ativo = true
		world.events.surprise.intervalo = float(Forja.settings.get("eventos_surpresa_intervalo", 120.0))
	if not _universe_nav.is_empty():
		_enter_universe_region()
	# Tutoriais: marcas do que acontece de verdade nesta partida.
	world.items.changed.connect(func(it: ItemInstance, from: String, to: String) -> void:
		if from == "mundo" and to in ["mao", "inventario"] and it.portador == controlled and it.props.has("dano"):
			Forja.tutorial_mark("pegou_arma"))
	world.bus.struck.connect(func(a: EntityState, _t: EntityState, _f: float) -> void:
		var wpn := world.items.in_hand(a, "mao_d")
		if a == controlled and wpn != null and wpn.props.has("dano"):
			Forja.tutorial_mark("golpe_com_arma"))
	if runner.player == null:
		for e in world.entities:
			if e.is_active() and not "civil" in e.tags:
				runner.player = e
				break
	_set_controlled(runner.player)
	if _is_eye():
		# O criador sem corpo: câmera livre; nada no mundo responde a você.
		controlled.controller = "nenhum"
		rig.free_mode = true
		hud.spectator = true
	if planet_mode != null and runner.player != null:
		planet_mode.attach_player(runner.player, str(enc.get("mundo", {}).get("inst", "")))
		if planet_mode.session != null and not capture_mode:
			if planet_mode.nav.has("ir"):
				_go_after = 1.0            # encarnou para seguir um fio: viaja até o lugar dele
			elif not planet_mode.nav.has("historia") and not Headlines.since(planet_mode.session).is_empty():   # vivendo um capítulo: as manchetes esperam
				_headlines_wait = 1.2      # "Enquanto você estava fora" (GP-06)
		if planet_mode.nav.has("historia") and planet_mode.session != null:
			_story_wait = 1.5             # o lugar e quem mora nele aparecem antes do capítulo começar
	if watch:
		runner.player.controller = "ia"
		hud.toast("Simulação automática: todos pela IA • Tab assume o controle de alguém", Color.WHITE, 5.0)
	if capture_mode:
		for e in world.entities:
			if e.controller == "nenhum" and not "objeto" in e.tags and not "alvo" in e.tags:
				e.controller = "ia"
	var p := runner.player
	rig.yaw = atan2(p.position.x, p.position.z)
	rig.global_position = p.position + Vector3.UP * 1.5
	if _is_eye():
		rig.pitch = -0.35
	if not capture_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.toast(str(enc.get("premissa", "")), Color.WHITE, 5.0)
	Forja.save_session({"ultimo": {"tipo": "arena", "nav": _nav_for_restart()}})
	_rec_label = Style.label("", 15, Color(1, 0.35, 0.35))
	_rec_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rec_label.position.y = 58
	_rec_label.visible = false
	_ui_layer.add_child(_rec_label)
	if bool(Forja.settings.get("replay_momentos", false)) and _can_record() and not capture_mode:
		_ring = ReplayRecorder.new()
		_ring.start(world, _replay_opts({"anel_s": 12.0, "motivo": "momento"}))
		_ring.moment_captured.connect(_on_moment_captured)


func _lab_encounter(nav: Dictionary) -> Dictionary:
	enc_nav_cache = nav
	var reg := Forja.registry
	var arena := ArenaGenerator.new().generate(ProcRng.from_text("laboratorio-forja"), {"bioma": str(nav.get("bioma", "ruinas"))})
	arena.nome = "Laboratório da Forja"
	var hero_id := str(nav.get("jogador", "base:entidade.jhon_black"))
	var hero: Dictionary = reg.get_def(hero_id)
	if nav.get("teste_entidade") is Dictionary:
		hero = (nav.teste_entidade as Dictionary).duplicate(true)   # ficha ainda não aprovada: cópia descartável
	if nav.has("teste_poder"):
		hero = hero.duplicate(true)
		hero.poderes = [nav.teste_poder]
	var foes := []
	var ids: Array = nav.get("oponentes", ["base:entidade.vilg_bronze"])
	for i in ids.size():
		# Um id da biblioteca, uma ficha pronta, ou uma ESPÉCIE (Etapa 7): nesse caso entra um bicho dela.
		var d: Dictionary = (ids[i] as Dictionary) if ids[i] is Dictionary else reg.get_def(str(ids[i]))
		if str(d.get("tipo", "")) == "especie":
			d = Species.creature_def(d, 100 + i)
		if d.is_empty():
			continue
		var sp: Array = arena.spawns[1 + i % (arena.spawns.size() - 1)]
		foes.append({"def": d, "pos": sp, "equipe": 1})
	return {
		"forja_encontro": 1, "seed": 0, "modo": "laboratorio", "titulo": "Laboratório — teste livre",
		"premissa": "Teste em cópia descartável: nada aqui altera o mundo canônico.",
		"arena": arena, "lei": {}, "jogador": {"def": hero, "pos": arena.spawns[0], "equipe": 0},
		"aliados": _lab_allies(nav, arena), "inimigos": foes, "objetos": [], "itens": _lab_items(arena), "objetivo": {"tipo": "livre", "texto": "Teste à vontade • F8 reinicia • Tab troca de personagem"},
		"escala": "super", "fonte": "minhas", "opcoes": nav,
	}


## Universo vivo: a região é um lugar do universo; quem está nela vem das instâncias vivas.
func _universe_encounter(u: Dictionary) -> Dictionary:
	var s := UniverseSession.open(Forja.registry, str(u.get("id", "base:universo.exemplos")), "user://forja/universos")
	var rid := str(u.get("regiao", ""))
	var r := s.region(rid)
	var arena := ArenaGenerator.new().generate(ProcRng.from_text("regiao-" + rid), {"bioma": str(r.get("bioma", "ruinas"))})
	arena.nome = str(r.get("nome", rid))
	return {"forja_encontro": 1, "seed": 0, "modo": "universo", "titulo": str(r.get("nome", rid)),
		"premissa": "%s — dia %d. Laboratório: nada aqui muda o universo (a vida dele é no Meu Universo)." % [r.get("nome", rid), s.day()],
		"arena": arena, "lei": {}, "aliados": [], "inimigos": [], "objetos": [], "itens": [], "objetivo": {"tipo": "livre", "texto": "Laboratório da região • Esc: voltar (nada aqui muda o universo)"},
		"escala": "super", "opcoes": {}}


func _enter_universe_region() -> void:
	session = UniverseSession.open(Forja.registry, str(_universe_nav.get("id", "base:universo.exemplos")), "user://forja/universos")
	var by_iid := session.load_region(world, str(_universe_nav.get("regiao", "")))
	for iid in by_iid:
		var e: EntityState = by_iid[iid]
		if e.position.length() > world.arena_radius - 2.0:
			e.position = e.position.normalized() * (world.arena_radius - 3.0)
		e.controller = "ia"
	var want := str(_universe_nav.get("controlar", ""))
	if by_iid.has(want):
		runner.player = by_iid[want]
	elif not by_iid.is_empty():
		runner.player = by_iid.values()[0]
	if bool(_universe_nav.get("observar", false)) and runner.player != null:
		runner.player.controller = "ia"


## Grava a região no universo e salva em disco (só quando o jogador escolhe).
func _save_universe() -> bool:
	if session == null:
		return false
	session.save_region(world)
	session.add_played_time(runner.elapsed * float(world.rules.get("vida", {}).get("minutos_por_segundo", 1.0)) * 60.0)
	runner.elapsed = 0.0
	var err := session.save()
	hud.toast("Universo salvo (dia %d)" % session.day() if err == OK else "Falha ao salvar o universo: %s" % error_string(err), Style.OK if err == OK else Style.WARN, 2.0)
	return err == OK


## Companhia do Laboratório: personagens com vida própria (mesma equipe, IA).
func _lab_allies(nav: Dictionary, arena: Dictionary) -> Array:
	var out := []
	var sp: Array = arena.get("spawns", [[0, 0, 0]])[0]
	for i in (nav.get("aliados", []) as Array).size():
		var d := Forja.registry.get_def(str(nav.aliados[i]))
		if not d.is_empty():
			out.append({"def": d, "pos": [float(sp[0]) + 3.0 + i * 1.5, 0.0, float(sp[2]) + 2.0], "equipe": 0})
	return out


## Itens de exemplo perto de onde o jogador começa (pegar com E).
func _lab_items(arena: Dictionary) -> Array:
	var sp: Array = arena.get("spawns", [[0, 0, 0]])[0]
	var base := Vector3(float(sp[0]), 0.0, float(sp[2]))
	var toward := -base.normalized() if base.length() > 0.1 else Vector3.FORWARD
	var side := toward.cross(Vector3.UP)
	var out := []
	var test_item: Variant = enc_nav_cache.get("teste_item")
	if test_item != null:
		# O item em teste fica logo à frente de quem começa (E pega).
		var tp := base + toward * 1.6
		out.append({"def": test_item, "pos": [tp.x, 0.0, tp.z]})
	# Forja de Materiais: as amostras do material (espada, escudo, armadura) lado a lado, à frente.
	var tests: Array = enc_nav_cache.get("teste_itens", []) if enc_nav_cache.get("teste_itens") is Array else []
	for ti in tests.size():
		var tq := base + toward * 1.6 + side * (float(ti) - float(tests.size() - 1) * 0.5) * 1.2
		out.append({"def": tests[ti], "pos": [tq.x, 0.0, tq.z]})
	var ids := ["base:item.espada_simples", "base:item.pocao_vital", "base:item.cristal_vermelho", "base:item.escudo_redondo", "base:item.mochila_couro", "base:item.bau_madeira", "base:item.cajado_chamas", "base:item.martelo_trovao", "base:item.escudo_espelho", "base:item.amuleto_fenix", "base:item.lamina_sombria", "base:item.saco_pancadas", "base:item.pedra_meditacao", "base:item.lamina_faminta"]
	for i in ids.size():
		# Duas fileiras: itens comuns na primeira, artefatos na segunda.
		var row := 0 if i < 6 else 1
		var col := float(i if row == 0 else i - 6)
		var p := base + toward * (3.0 + row * 2.2) + side * (col - 2.5) * 1.3
		out.append({"def": ids[i], "pos": [p.x, 0.0, p.z]})
	return out


func _nav_for_restart() -> Dictionary:
	if planet_mode != null and not planet_mode.nav.is_empty():
		return {"mundo": planet_mode.nav}       # continuar = voltar ao mundo (onde salvou)
	if str(enc.get("modo", "")) == "laboratorio":
		return enc.get("opcoes", {})
	if str(enc.get("modo", "")) == "evento":
		return {"evento": enc.get("evento", {})}
	return {"encontro": enc}


# ------------------------------------------------------------------ atores

## Origem flutuante (planeta): a câmera, os visuais e os efeitos soltos vão junto, sem salto.
func _on_rebased(t: Transform3D) -> void:
	if _rec != null:
		_finish_record(" — você foi longe demais do começo da gravação")   # as posições gravadas são do referencial antigo
	if _ring != null:
		_ring.stop()
		_ring = null
	rig.global_transform = t * rig.global_transform
	if audio != null:
		audio.rebase(t)
	for a in actors.values():
		var vis: Node3D = a.visual
		if is_instance_valid(vis):
			vis.global_transform = t * vis.global_transform
	for root in [vfx, wfx]:
		for c in (root as Node).get_children():
			if c is Node3D:
				(c as Node3D).global_transform = t * (c as Node3D).global_transform


func _on_entity_added(e: EntityState) -> void:
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = e.radius
	cap.height = maxf(e.height, e.radius * 2.0 + 0.01)
	cs.shape = cap
	cs.position = Vector3(0, e.height * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	body.global_position = e.position
	body.floor_snap_length = 0.3
	e.body = body
	var vis := VisualRegistry.create_actor(e, e.def.get("corpo", {}))
	add_child(vis)
	actors[e.uid] = {"body": body, "visual": vis}


## Transformação ou troca de poder: refaz o visual a partir do corpo atual e ajusta a cápsula.
func _on_entity_changed(e: EntityState) -> void:
	var a: Dictionary = actors.get(e.uid, {})
	if a.is_empty():
		return
	a.visual.queue_free()
	var vis := VisualRegistry.create_actor(e, e.def.get("corpo", {}))
	add_child(vis)
	a.visual = vis
	for c in (a.body as Node).get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
			var cap := (c as CollisionShape3D).shape as CapsuleShape3D
			cap.radius = e.radius
			cap.height = maxf(e.height, e.radius * 2.0 + 0.01)
			(c as CollisionShape3D).position = Vector3(0, e.height * 0.5, 0)
	if e == controlled:
		_set_controlled(e)


func _on_entity_removed(e: EntityState) -> void:
	var a: Dictionary = actors.get(e.uid, {})
	if a.is_empty():
		return
	a.body.queue_free()
	a.visual.queue_free()
	actors.erase(e.uid)


func _set_controlled(e: EntityState) -> void:
	if controlled != null and controlled != e and controlled.controller == "jogador":
		controlled.controller = "ia" if controlled.team >= 0 else "nenhum"
	controlled = e
	if e != null and not capture_mode:
		e.controller = "jogador"
		if runner != null and runner.player != e:
			pass
	rig.target = e
	hud.controlled = e
	if e != null and e.power() != null:
		hud.radial_items.assign(e.power().verb_order.filter(func(v): return e.power().has_verb(v)))
	else:
		hud.radial_items.clear()


# ------------------------------------------------------------------ entrada

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not paused:
		if hud.radial_open:
			hud.radial_vec += event.relative
			if hud.radial_vec.length() > 120.0:
				hud.radial_vec = hud.radial_vec.normalized() * 120.0
		else:
			rig.look(event.relative)
	if event.is_action_pressed("pausar"):
		_toggle_pause()
	if paused or _result_shown:
		return
	if planet_mode != null and planet_mode.creator_active() and planet_mode.creator.handle_input(event):
		return
	if planet_mode != null and planet_mode.creator != null and event.is_action_pressed("modo_criador"):
		planet_mode.toggle_creator(controlled)
		return
	if event.is_action_pressed("ajuda"):
		hud.show_help = not hud.show_help
	elif event.is_action_pressed("trace"):
		hud.show_trace = not hud.show_trace
	elif event.is_action_pressed("inventario"):
		_open_inventory()
	elif event.is_action_pressed("cronica"):
		_open_chronicle()
	elif event.is_action_pressed("trocar_personagem"):
		_cycle_character()
	elif event.is_action_pressed("travar_alvo"):
		_toggle_lock()
	elif event.is_action_pressed("modo_espectador"):
		_toggle_spectator()
	elif event.is_action_pressed("salvar_rapido"):
		_quick_save()
	elif world_mode != null and event.is_action_pressed("mapa"):
		world_mode.toggle_map(controlled)
	elif world_mode != null and event.is_action_pressed("depuracao_mundo"):
		world_mode.toggle_debug()
	elif planet_mode != null and event.is_action_pressed("mapa"):
		planet_mode.toggle_map(controlled)
		if planet_mode.map_open():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif planet_mode != null and planet_mode.uw != null and event.is_action_pressed("descansar"):
		_open_rest()
	elif planet_mode != null and event.is_action_pressed("depuracao_mundo"):
		planet_mode.toggle_debug()
	elif planet_mode != null and planet_mode.uw != null and event.is_action_pressed("painel_universo"):
		_open_universe_panel()
	elif _in_my_universe() and event.is_action_pressed("encarnar"):
		_incarnate_near()
	elif _in_my_universe() and event.is_action_pressed("conversar"):
		_talk_near()
	elif event.is_action_pressed("carregar_rapido"):
		if _in_my_universe():
			hud.toast("No Meu Universo não há instante para carregar: tudo o que acontece vale (%s salva o universo)." % Forja.key_of("salvar_rapido"), Style.TEXT_DIM, 3.0)
		else:
			_quick_load()
	elif event.is_action_pressed("reiniciar"):
		if _in_my_universe():
			hud.toast("No Meu Universo não se reinicia: o universo é contínuo.", Style.TEXT_DIM, 3.0)
		else:
			Forja.goto(ARENA_SCENE, _nav_for_restart())
	elif event.is_action_pressed("gravar_replay"):
		_toggle_record()
	elif event.is_action_pressed("evento_surpresa"):
		if world.events.active.is_empty() and world.events.generator.is_valid():
			var ev: Dictionary = world.events.generator.call(randi())
			# O acontecimento acontece AQUI: centro no seu personagem, participantes reais surgem ao redor.
			if controlled != null:
				ev.local.centro = [controlled.position.x, 0.0, controlled.position.z]
			world.events.start(ev)
		else:
			hud.toast("Já há um acontecimento em andamento.", Style.TEXT_DIM, 2.0)
	if event is InputEventMouseButton and event.pressed and controlled != null:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			controlled.intent.intensity_steps += 1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			controlled.intent.intensity_steps -= 1
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _talk_panel == null:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _gather_input() -> void:
	var e := controlled
	if e == null or e.controller != "jogador":
		return
	var it := e.intent
	if _talk_panel != null:
		# Conversando: você fica parado (o mundo segue, 1:1).
		it.move = Vector2.ZERO
		it.sprint = false
		it.channel_held = false
		it.app_held = false
		return
	var mv := Vector2(
		Input.get_action_strength("mover_direita") - Input.get_action_strength("mover_esquerda"),
		Input.get_action_strength("mover_frente") - Input.get_action_strength("mover_tras"))
	it.move = mv
	it.move_basis_yaw = rig.yaw
	it.sprint = Input.is_action_pressed("correr")
	if Input.is_action_just_pressed("saltar"):
		it.jump_pressed = true
	it.jump_held = Input.is_action_pressed("saltar")
	if Input.is_action_just_pressed("voar"):
		it.fly_toggle = true
	it.descend_held = Input.is_action_pressed("esquivar") and (e.flying or e.memory.get("nadando", false) == true)
	if Input.is_action_just_pressed("esquivar") and not e.flying and e.memory.get("nadando", false) != true:
		it.dash_pressed = true
	if Input.is_action_just_pressed("cancelar_poder"):
		it.cancel = true
	if Input.is_action_just_pressed("pegar"):
		it.pick_pressed = true
	if Input.is_action_just_pressed("soltar"):
		it.drop_pressed = true
	if Input.is_action_just_pressed("arremessar_item"):
		it.throw_item_pressed = true
	if Input.is_action_just_pressed("usar_item"):
		it.use_item_pressed = true
	if Input.is_action_just_pressed("proximo_poder") and e.powers.size() > 1:
		it.next_power = true
		var nxt := e.powers[(e.active_power + 1) % e.powers.size()]
		hud.toast("Poder ativo: %s" % nxt.def.get("nome", "?"), nxt.color(), 1.5)
	# Mira: raio do centro da tela contra o mundo simulado.
	var ray := rig.center_ray()
	it.look_dir = ray[1]
	var hit := world.raycast(ray[0], ray[1], 120.0, e)
	var aim_pt: Vector3 = hit.pos
	if rig.lock_target != null:
		aim_pt = rig.lock_target.center()
	it.aim_point = aim_pt
	var dir: Vector3 = (aim_pt - e.socket("mao_d"))
	it.aim_dir = dir.normalized() if dir.length() > 0.5 else ray[1]
	# Menu radial (Q): escolhe o verbo ativo ao soltar.
	var radial := Input.is_action_pressed("menu_radial") and e.power() != null
	if radial and not _radial_was_open:
		hud.radial_vec = Vector2.ZERO
	if not radial and _radial_was_open:
		var sel := hud.radial_selection()
		if not sel.is_empty():
			it.select_verb = sel
			hud.toast("Verbo ativo: %s" % e.power().verbs[sel].nome, e.power().color(), 1.2)
	hud.radial_open = radial
	_radial_was_open = radial
	world.clock.menu_slow = 0.25 if radial and bool(Forja.settings.get("camera_lenta_radial", true)) else 1.0
	if radial:
		return
	if planet_mode != null and planet_mode.map_open():
		return                           # com o mapa aberto, o clique é do mapa (não golpe nem poder)
	if planet_mode != null and planet_mode.creator_active():
		# Modo criador: o clique é do pincel, não golpe nem poder.
		planet_mode.creator.gather(ray[0], ray[1], Input.is_action_pressed("acao_primaria"), 1.0 / 60.0, e)
		it.channel_held = false
		it.app_held = false
		return
	if Input.is_action_just_pressed("acao_primaria"):
		it.primary_pressed = true
	var rmb := Input.is_action_pressed("canal_poder")
	it.channel_pressed = rmb and not _prev_rmb
	it.channel_held = rmb
	it.channel_released = not rmb and _prev_rmb
	_prev_rmb = rmb
	for i in 5:
		var down := Input.is_action_pressed("favorito_%d" % (i + 1))
		if down and not _prev_app[i]:
			it.app_slot = i
			it.app_pressed = true
		if it.app_slot == i:
			it.app_held = down
			if not down and _prev_app[i]:
				it.app_released = true
		_prev_app[i] = down


# ------------------------------------------------------------------ laço

func _physics_process(delta: float) -> void:
	if paused:
		return
	if Engine.get_physics_frames() % 60 == 0:
		for e in world.entities:
			if e != controlled and not e.life.is_empty() and str(e.life.get("atividade", {}).get("tipo", "")) == "treinar" and float(e.life.atividade.get("minutos", 0.0)) >= 30.0:
				Forja.tutorial_mark("companhia_treinou")
	_gather_input()
	var dt := world.clock.step(delta)
	world.step(dt)
	runner.tick(dt)
	_tick_record(dt)
	if world_mode != null:
		world_mode.tick(controlled)
	if planet_mode != null:
		if _is_eye():
			controlled.position = rig.global_position      # o olhar é a câmera
			controlled.velocity = Vector3.ZERO
		planet_mode.tick(controlled, dt)
		if _headlines_wait > 0.0:
			_headlines_wait -= dt
			if _headlines_wait <= 0.0 and _inv_panel == null and not paused:
				_open_universe_panel("manchetes")
		if _go_after > 0.0:
			_go_after -= dt
			if _go_after <= 0.0:
				_ask_trip(str(planet_mode.nav.get("ir", "")))
				planet_mode.nav.erase("ir")
		if _story_wait > 0.0:
			_story_wait -= dt
			if _story_wait <= 0.0:
				_story_begin()
		elif not _story.is_empty() and bool(_story_inst.get("fim", false)):
			_story_end()
	if runner.status != "em_andamento" and not _result_shown and not capture_mode and not _in_my_universe():
		_show_result()                 # no Meu Universo não há "derrota": a história segue (GP-05)
	hud.lock_target = rig.lock_target
	if audio != null and controlled != null:
		audio.listener_speed = controlled.velocity.length()
		audio.listener_alt = maxf(controlled.position.y - world.ground_at(controlled.position.x, controlled.position.z), 0.0)
	_update_item_line()
	_mind_control_notice()


## Controle da vontade sobre o personagem do jogador (resposta 6.2): aviso claro com quem tomou
## e por quanto tempo; a IA joga até acabar e o controle volta sozinho.
var _mind_shown := false


func _mind_control_notice() -> void:
	var e := controlled
	if e == null:
		return
	var cm: Dictionary = e.memory.get("controle_mental", {})
	if cm.is_empty():
		if _mind_shown:
			_mind_shown = false
			hud.toast("Você recobrou a própria vontade.", Style.TEXT, 2.5)
		return
	if not _mind_shown:
		_mind_shown = true
		var by := world.find(int(cm.get("fonte", 0)))
		hud.toast("Sua vontade foi tomada%s — a IA controla %s por %.0f s." % [
			(" por " + by.nome) if by != null else "", e.nome, float(cm.get("restante", 0.0))], Color(0.83, 0.42, 1.0), 4.0)


## Linha de itens da HUD: o que está nas mãos, o item ao alcance e a última resposta.
func _update_item_line() -> void:
	var e := controlled
	if e == null or capture_mode:
		hud.item_line = ""
		return
	var state := PackedStringArray()
	var keys := PackedStringArray()
	for h in ["mao_d", "mao_e"]:
		var it := world.items.in_hand(e, h)
		if it != null:
			state.append("%s: %s" % ["mão dir." if h == "mao_d" else "mão esq.", it.nome()])
	var bag := world.items.bag_items(e).size()
	if bag > 0:
		state.append("bolsa: %d" % bag)
	var near := world.items.nearest_reachable(e)
	if near != null:
		keys.append("[E] pegar %s" % near.nome())
	if world.items.in_hand(e) != null:
		keys.append("[Z] soltar  [T] arremessar  [U] usar")
	if not world.items.carried_by(e).is_empty():
		keys.append("[I] inventário")
	var msg := str(e.memory.get("item_msg", ""))
	if not msg.is_empty():
		state.append("— " + msg)
	hud.item_line = "   ".join(state) + ("\n" if not state.is_empty() and not keys.is_empty() else "") + "   ".join(keys)
	hud.state_line = _state_line(e)


## Anexo 09.2: quando algo segura ou impede o personagem, diz o quê e como sair.
func _state_line(e: EntityState) -> String:
	var p := e.power()
	if p != null and not p.channel.is_empty():
		var vn := str(p.verbs.get(str(p.channel.verbo), {}).get("nome", p.channel.verbo))
		return "Segurando %s (%.1fs) — solte o botão para terminar • X cancela" % [vn, float(p.channel.get("tempo", 0.0))]
	if e.held_by_uid != 0:
		return "Agarrado — esquive (Ctrl) ou espere soltar"
	for st in e.statuses:
		var info: Dictionary = world.status.def_of(str(st)) if world.status.has_method("def_of") else {}
		if str(st) in ["congelado", "atordoado", "lento", "silenciado", "esmagado"]:
			return "%s por %.1fs" % [str(info.get("rotulo", st)).capitalize(), float(e.statuses[st].get("restante", 0.0))]
	if not e.is_active():
		return "Fora de combate%s" % ((" — volta em %.0fs" % e.revive_timer) if e.state == "incapacitado" else "")
	return ""

func _cycle_character() -> void:
	if _in_my_universe():
		hud.toast("No Meu Universo você troca de pessoa encarnando: %s perto de alguém, ou pelo painel (%s)." % [Forja.key_of("encarnar"), Forja.key_of("painel_universo")], Style.TEXT_DIM, 3.5)
		return
	var list: Array[EntityState] = []
	for e in world.entities:
		if e.is_active() and not "objeto" in e.tags and not "alvo" in e.tags:
			list.append(e)
	if list.size() < 2:
		return
	var i := list.find(controlled)
	var nxt := list[(i + 1) % list.size()]
	_set_controlled(nxt)
	hud.toast("Controlando %s" % nxt.nome, Color.WHITE, 1.5)


func _toggle_lock() -> void:
	if rig.lock_target != null:
		rig.lock_target = null
		return
	var best: EntityState = null
	var bd := 1e9
	for e in world.entities:
		if e == controlled or not e.is_active() or e.team == controlled.team:
			continue
		var d := e.position.distance_to(controlled.position)
		if d < bd:
			bd = d
			best = e
	rig.lock_target = best


func _toggle_spectator() -> void:
	if _is_eye():
		hud.toast("Você é o criador (sem corpo): a câmera já é livre.", Style.TEXT_DIM, 2.0)
		return
	rig.free_mode = not rig.free_mode
	hud.spectator = rig.free_mode
	if controlled != null:
		controlled.controller = "ia" if rig.free_mode else "jogador"
	hud.toast("Modo espectador" if rig.free_mode else "Modo jogador", Color.WHITE, 1.2)


func _quick_save() -> void:
	if planet_mode != null:
		var e3 := planet_mode.save_position(controlled)
		var what := "Universo salvo (dia %d)" % planet_mode.session.day() if planet_mode.uw != null else "Posição salva no planeta"
		hud.toast(what if e3 == OK else "Falha ao salvar: %s" % error_string(e3), Style.OK if e3 == OK else Style.WARN, 1.8)
		return
	if world_mode != null:
		var e2 := world_mode.save_position(controlled)
		hud.toast("Posição salva no Mundo Principal" if e2 == OK else "Falha ao salvar a posição: %s" % error_string(e2), Style.OK if e2 == OK else Style.WARN, 1.8)
		return
	var snap := world.to_snapshot()
	snap.encontro_titulo = enc.get("titulo", "")
	var err := AtomicFile.write_json(QUICK_PATH, {"encontro": enc, "snapshot": snap, "controlado": controlled.uid if controlled else 0})
	hud.toast("Instante salvo" if err == OK else "Falha ao salvar: %s" % error_string(err), Style.OK if err == OK else Style.WARN, 1.5)


func _quick_load() -> void:
	var r := AtomicFile.read_json(QUICK_PATH)
	if not r.ok:
		hud.toast("Nada salvo ainda (%s)" % r.erro, Style.WARN, 2.0)
		return
	vfx.clear_all()
	var probs := world.from_snapshot(r.data.snapshot)
	runner.player = world.entities[0] if not world.entities.is_empty() else null
	_set_controlled(runner.player)
	hud.toast("Instante carregado" + ("" if probs.is_empty() else " (com avisos)"), Style.OK, 1.5)


# ------------------------------------------------------------------ pausa e resultado

## Inventário (I): o mundo para enquanto a tela está aberta; tudo que se faz nela passa pelo ItemSystem.
func _open_inventory() -> void:
	if controlled == null or _inv_panel != null or world.items == null or _is_eye():
		return
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_inv_panel = InventoryPanel.open(_ui_layer, world, controlled)
	_inv_panel.closed.connect(func() -> void:
		_inv_panel = null
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)


## Painel do universo (J, Meu Universo): o mundo para enquanto está aberto.
## O criador sem corpo (Meu Universo): quem você "controla" é só um ponto de vista.
func _is_eye() -> bool:
	return controlled != null and "olhar" in controlled.tags


var _headlines_wait := -1.0
var _go_after := -1.0
var _inc_ask := ""
var _inc_until := 0.0


## Encarnou para seguir um fio: antes de viajar, diz quanto tempo a viagem leva e pergunta.
func _ask_trip(to: String) -> void:
	if to.is_empty() or planet_mode == null or planet_mode.uw == null or controlled == null:
		return
	var nome := str(planet_mode.session.region(to).get("nome", to))
	var tr := planet_mode.uw.trip(to, controlled.position)
	if not bool(tr.get("ok", false)):
		hud.toast("Não há caminho até %s: %s" % [nome, str(tr.get("motivo", "?"))], Style.WARN, 5.0)
		return
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var resume := func() -> void:
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var dlg := Style.confirm(_ui_layer, "Ir até %s agora? A viagem leva %s (%s, %.0f km) — esse tempo passa para todo mundo. Se preferir, fique aqui e vá depois pelo mapa (%s)." % [
		nome, UniverseSession.duration_text(float(tr.horas)), tr.meio, float(tr.get("km", 0.0)), Forja.key_of("mapa")], "Viajar", func() -> void:
			resume.call()
			var gr := planet_mode.go_region(to, true)
			if not bool(gr.get("ok", false)):
				hud.toast("Não deu para ir até lá: %s" % str(gr.get("motivo", gr.get("erro", "?"))), Style.WARN, 4.0))
	dlg.theme = Style.theme()
	dlg.cancel_button_text = "Ficar aqui"
	dlg.canceled.connect(func() -> void:
		resume.call()
		if not Headlines.since(planet_mode.session).is_empty():
			_headlines_wait = 0.4)


var _talk_panel: TalkPanel


## Conversar com quem está perto (Etapa 4): abre as falas prontas; o tempo corre 1:1 enquanto dura.
func _talk_near(iid: String = "") -> void:
	if _talk_panel != null or _inv_panel != null or paused or controlled == null:
		return
	if _is_eye():
		hud.toast("Sem corpo você só observa. Encarne alguém (%s) para conversar." % Forja.key_of("encarnar"), Style.TEXT_DIM, 3.5)
		return
	var uw := planet_mode.uw
	if iid.is_empty():
		var bd := 6.0
		for o in world.entities:
			var oi := str(o.memory.get("inst_id", ""))
			if oi.is_empty() or o == controlled or not o.is_active():
				continue
			var dd := o.position.distance_to(controlled.position)
			if dd < bd:
				bd = dd
				iid = oi
	if iid.is_empty():
		hud.toast("Ninguém perto o bastante para conversar (chegue a uns 5 passos).", Style.TEXT_DIM, 3.0)
		return
	_talk_panel = TalkPanel.open(_ui_layer, uw, iid)
	if _talk_panel == null:
		hud.toast("Não dá para conversar: %s." % uw.can_talk(iid), Style.WARN, 3.5)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_talk_panel.closed.connect(func() -> void:
		_talk_panel = null
		if not capture_mode and not paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)


## Encarnar quem está perto (GP-01): a primeira vez pergunta, a segunda confirma.
func _incarnate_near() -> void:
	var from := controlled.position if controlled != null else Vector3.ZERO
	var near := planet_mode.nearest_person(from, 40.0 if _is_eye() else 8.0)
	if near.is_empty():
		hud.toast("Ninguém do universo perto o bastante para encarnar. Pelo painel (%s) dá para escolher qualquer pessoa viva." % Forja.key_of("painel_universo"), Style.TEXT_DIM, 3.5)
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _inc_ask == str(near[0]) and now <= _inc_until:
		_inc_ask = ""
		var r := planet_mode.incarnate(str(near[0]))
		if not bool(r.ok):
			hud.toast("Não deu: %s" % str(r.get("erro", "")), Style.WARN, 3.0)
		return
	_inc_ask = str(near[0])
	_inc_until = now + 5.0
	hud.toast("Encarnar %s? Aperte %s de novo para confirmar.%s" % [near[1], Forja.key_of("encarnar"),
		"" if _is_eye() else " Quem você é agora segue a vida por conta própria."], Style.GOLD, 5.0)


func _open_universe_panel(tab: String = "") -> void:
	if _inv_panel != null or planet_mode == null or planet_mode.uw == null:
		return
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var up := UniversePanel.open(_ui_layer, planet_mode, tab)
	up.closed.connect(func() -> void:
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	up.shortcut.connect(_on_panel_shortcut)


## Atalhos do painel do universo: mapa (M), crônica (K), descansar (B).
func _on_panel_shortcut(kind: String) -> void:
	if kind == "mapa":
		if not planet_mode.map_open():
			planet_mode.toggle_map(controlled)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif kind == "cronica":
		_open_chronicle()
	elif kind == "descansar":
		_open_rest()


## Descansar (B, MU-06): o mundo para enquanto você escolhe quanto tempo; sob um teto é dormir,
## fora é acampar. Com perigo por perto não dá.
func _open_rest() -> void:
	if _inv_panel != null or planet_mode == null or planet_mode.uw == null:
		return
	if _is_eye():
		hud.toast("O criador não descansa: passe o tempo pelo painel (%s)." % Forja.key_of("painel_universo"), Style.TEXT_DIM, 3.0)
		return
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Style.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := Style.panel(18)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(420, 0)
	p.position = Vector2(-210, -120)
	root.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var inside := planet_mode.indoors()
	v.add_child(Style.title("Dormir" if inside else "Acampar", 20))
	var info := Style.label("O tempo passa para todo mundo; você acorda inteiro depois de 8 h ou mais.", 12, Style.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var close := func() -> void:
		root.queue_free()
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var secs := float(world.weather.get("hora", fmod(planet_mode.session.now(), 86400.0) / 3600.0))   # hora do lugar
	var dawn := fmod(30.0 - secs, 24.0)
	if dawn < 1.0:
		dawn += 24.0
	for opt in [["Descansar 1 h", 1.0], ["%s 8 h" % ("Dormir" if inside else "Acampar"), 8.0], ["Até amanhecer (%s)" % UniverseSession.duration_text(dawn), dawn]]:
		var hours: float = opt[1]
		v.add_child(Style.button(str(opt[0]), func() -> void:
			var r := planet_mode.rest(hours)
			close.call()
			if bool(r.get("ok", false)):
				hud.toast("%s. Agora é dia %d — %d acontecimento(s) na crônica (%s para ver)." % ["Dormiu" if str(r.tipo) == "dormiu" else "Acampou", planet_mode.session.day(), (r.get("novos", []) as Array).size(), Forja.key_of("painel_universo")], Style.GOLD, 4.0)
			else:
				hud.toast(str(r.get("erro", "não deu")), Style.WARN, 2.5), 34))
	v.add_child(Style.button("Cancelar", close, 30))
	_ui_layer.add_child(root)


## Meu Universo (planeta com universo): F8 e F9 não valem — instante salvo e reinício são da arena.
func _in_my_universe() -> bool:
	return planet_mode != null and planet_mode.uw != null


## Fechar o jogo no Meu Universo salva sozinho (MU-09).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and planet_mode != null and planet_mode.uw != null and controlled != null:
		planet_mode.save_position(planet_mode.uw.player if planet_mode.uw.player != null else controlled)


## Crônica (K): o mundo para; só leitura.
func _open_chronicle() -> void:
	if _inv_panel != null:
		return
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cp := ChroniclePanel.open(_ui_layer, world, controlled)
	cp.closed.connect(func() -> void:
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)


func _toggle_pause() -> void:
	if _result_shown:
		return
	paused = not paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_pause_panel = _make_pause()
		_ui_layer.add_child(_pause_panel)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if _pause_panel:
			_pause_panel.queue_free()


func _make_pause() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Style.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := Style.panel(22)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(380, 0)
	p.position = Vector2(-190, -210)
	root.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(Style.title("Pausa"))
	v.add_child(Style.label(str(enc.get("titulo", "")), 13, Style.TEXT_DIM))
	if int(enc.get("seed", 0)) != 0:
		v.add_child(Style.label("Seed %d" % int(enc.seed), 12, Style.TEXT_DIM))
	v.add_child(Style.accent_button("Continuar", _toggle_pause))
	if planet_mode != null and planet_mode.creator != null:
		v.add_child(Style.button("Sair do modo criador" if planet_mode.creator_active() else "Modo criador: voar e mexer no terreno (%s)" % Forja.key_of("modo_criador"), func():
			planet_mode.toggle_creator(controlled)
			_toggle_pause()))
	if planet_mode != null and planet_mode.uw != null:
		v.add_child(Style.button("Painel do universo (%s)" % Forja.key_of("painel_universo"), func() -> void:
			_toggle_pause()
			_open_universe_panel()))
	if world_mode != null or planet_mode != null:
		v.add_child(Style.button(("Salvar posição (%s)" if planet_mode == null or planet_mode.uw == null else "Salvar o universo (%s)") % Forja.key_of("salvar_rapido"), _quick_save))
		v.add_child(Style.button("Salvar e voltar ao menu", func():
			if planet_mode != null:
				planet_mode.save_position(controlled)
			else:
				world_mode.save_position(controlled)
			Forja.goto(MENU_SCENE)))
	else:
		v.add_child(Style.button("Reiniciar (mesma seed)", func(): Forja.goto(ARENA_SCENE, _nav_for_restart())))
		v.add_child(Style.button("Salvar este instante (F5)", _quick_save))
	var cb := CheckBox.new()
	cb.text = "Reduzir flashes"
	cb.button_pressed = vfx.reduce_flashes
	cb.toggled.connect(_on_reduce_flashes)
	v.add_child(cb)
	var cb2 := CheckBox.new()
	cb2.text = "Câmera lenta no menu radial"
	cb2.button_pressed = bool(Forja.settings.get("camera_lenta_radial", true))
	cb2.toggled.connect(_on_slow_radial)
	v.add_child(cb2)
	var hs := HSlider.new()
	hs.min_value = 0.0
	hs.max_value = 1.5
	hs.step = 0.1
	hs.value = rig.shake_mult
	hs.value_changed.connect(_on_shake)
	v.add_child(Style.label("Tremor de câmera", 13, Style.TEXT_DIM))
	v.add_child(hs)
	# Treino (cap. 32, seção 19): sessão acelerada para o personagem controlado, neste mundo.
	var acts: Dictionary = world.evolution.activities()
	if controlled != null and not acts.is_empty():
		var tr := HBoxContainer.new()
		var ob := OptionButton.new()
		var ids := acts.keys()
		for a in ids:
			ob.add_item(str(acts[a].get("nome", a)))
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.add_child(ob)
		var res := Style.label("", 12, Style.TEXT_DIM)
		res.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tr.add_child(Style.button("Treinar 1 h", func() -> void:
			var r := world.evolution.train(controlled, str(ids[ob.selected]), 1.0)
			var parts := []
			for k in r.ganhos:
				parts.append("%s %+.2f" % [k, float(r.ganhos[k])])
			for pid in r.maestria:
				parts.append("maestria %+.2f" % float(r.maestria[pid]))
			res.text = (", ".join(parts) if not parts.is_empty() else str(r.motivo if not str(r.motivo).is_empty() else "nada mudou")) + "  • fadiga %.0f" % float(r.fadiga), 32))
		v.add_child(Style.label("Treinar (sessão acelerada)", 13, Style.TEXT_DIM))
		v.add_child(tr)
		v.add_child(res)
	if session != null:
		# MU-04: a arena da região é laboratório — a vida do universo é no Meu Universo (planeta).
		var lab := Style.label("Laboratório da região: nada aqui muda o universo.", 12, Style.TEXT_DIM)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(lab)
		v.add_child(Style.accent_button("Voltar ao Universo", func(): Forja.goto(UNIVERSE_SCENE, {})))
		var evs := OptionButton.new()
		var ev_ids := []
		for d in Forja.registry.list("evento"):
			evs.add_item(str(d.nome))
			ev_ids.append(str(d.id))
		if not ev_ids.is_empty():
			var he := HBoxContainer.new()
			evs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			he.add_child(evs)
			he.add_child(Style.button("Começar aqui", func():
				var ed := Forja.registry.get_def(str(ev_ids[evs.selected]))
				ed = ed.duplicate(true)
				ed.local = ed.get("local", {}).duplicate()
				if controlled != null:
					ed.local.centro = [controlled.position.x, 0.0, controlled.position.z]
				world.events.start(ed)
				_toggle_pause(), 32))
			v.add_child(Style.label("Acontecimento com quem está aqui (as instâncias vivas participam):", 12, Style.TEXT_DIM))
			v.add_child(he)
		return root
	var back: Dictionary = enc.get("opcoes", {}).get("voltar", {}) if typeof(enc.get("opcoes", {})) == TYPE_DICTIONARY else {}
	if not back.is_empty():
		v.add_child(Style.accent_button("Voltar à %s" % str(back.get("rotulo", "oficina")), func(): Forja.goto(str(back.cena), back.get("nav", {}))))
	v.add_child(Style.button("Voltar ao menu", func(): Forja.goto(MENU_SCENE)))
	return root


func _show_result() -> void:
	_result_shown = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var sumr := runner.summary()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Style.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := Style.panel(24)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(560, 0)
	p.position = Vector2(-280, -250)
	root.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var win: bool = sumr.resultado == "vitoria"
	var t := Style.title("VITÓRIA" if win else "DERROTA", 34)
	t.add_theme_color_override("font_color", Style.ACCENT_2 if win else Style.TEXT_DIM)
	v.add_child(t)
	v.add_child(Style.label(str(enc.get("titulo", "")), 14, Style.TEXT_DIM))
	var stats := "Tempo %02d:%02d  •  Dano causado %s  •  Dano recebido %s" % [int(sumr.tempo) / 60, int(sumr.tempo) % 60, PropertySet.fmt(sumr.dano_causado), PropertySet.fmt(sumr.dano_recebido)]
	if str(enc.get("modo", "")) == "sobrevivencia":
		stats += "  •  Onda %d" % sumr.onda
	v.add_child(Style.label(stats, 14))
	var ev: Dictionary = sumr.get("evento", {})
	if not ev.is_empty():
		t.text = str(ev.get("desfecho_nome", "FIM")).to_upper()
		v.add_child(Style.label(str(ev.get("texto", "")), 15))
		var roles := PackedStringArray()
		for r in ev.get("papeis", {}):
			roles.append("%s: %d/%d de pé" % [r, ev.papeis[r].vivos, ev.papeis[r].total])
		v.add_child(Style.label("  •  ".join(roles), 13, Style.TEXT_DIM))
		var objs: Array = ev.get("objetivos", [])
		v.add_child(Style.label("Objetivos cumpridos: %s" % (", ".join(PackedStringArray(objs)) if not objs.is_empty() else "nenhum"), 13, Style.TEXT_DIM))
		v.add_child(Style.label("Gravado na cronologia do universo (memórias, mortes, locais e próximos acontecimentos).", 13, Style.ACCENT_2))
	v.add_child(Style.label("Registro (só o que aconteceu):", 13, Style.TEXT_DIM))
	for d in sumr.derrotas.slice(0, 6):
		v.add_child(Style.label("• " + str(d), 13))
	# Salvar gerados na biblioteca (viram itens editáveis na Forja).
	var row := HFlowContainer.new()
	for e in enc.get("inimigos", []) + [enc.get("jogador", {})]:
		if e.is_empty() or str(e.def.get("canon", "")) != "gerado":
			continue
		var d: Dictionary = e.def
		var b := Style.button("Salvar %s na biblioteca" % d.nome, Callable())
		b.pressed.connect(_save_generated.bind(d, b))
		row.add_child(b)
	if row.get_child_count() > 0:
		v.add_child(Style.label("Gostou de alguém? Salve e edite depois na Forja:", 13, Style.TEXT_DIM))
		v.add_child(row)
	var h := HBoxContainer.new()
	v.add_child(h)
	h.add_child(Style.accent_button("Jogar de novo", func(): Forja.goto(ARENA_SCENE, _nav_for_restart())))
	if int(enc.get("seed", 0)) != 0:
		h.add_child(Style.button("Nova seed", _new_seed))
		h.add_child(Style.button("Guardar seed", _keep_seed))
	h.add_child(Style.button("Menu", func(): Forja.goto(MENU_SCENE)))
	_ui_layer.add_child(root)


func _on_reduce_flashes(on: bool) -> void:
	vfx.reduce_flashes = on
	Forja.settings.reduzir_flashes = on
	Forja.save_settings()


func _on_slow_radial(on: bool) -> void:
	Forja.settings.camera_lenta_radial = on
	Forja.save_settings()


func _on_shake(x: float) -> void:
	rig.shake_mult = x
	Forja.settings.tremor_camera = x
	Forja.save_settings()


func _save_generated(d: Dictionary, b: Button) -> void:
	var r := GeneratedContent.save_entity(Forja.registry, d)
	b.disabled = true
	b.text = ("%s salvo ✓" % d.nome) if r.ok else ("Erro: %s" % r.erro)


func _new_seed() -> void:
	var g := EncounterGenerator.new(Forja.registry)
	var r := g.generate(randi() & 0x7FFFFFFF, enc.get("opcoes", {}))
	if r.ok:
		Forja.goto(ARENA_SCENE, {"encontro": r.encontro})


func _keep_seed() -> void:
	GeneratedContent.save_encounter_seed(enc)
	hud.toast("Seed guardada", Style.OK)


# ------------------------------------------------------------------ Nova história

## O capítulo começa onde você está (o acontecimento da história, com você no papel do herói) e o
## Cinema grava.
func _story_begin() -> void:
	var s := planet_mode.session
	var h := StoryPath.find(s, str(planet_mode.nav.get("historia", "")))
	var p := planet_mode.uw.player if planet_mode.uw != null and planet_mode.uw.player != null else controlled
	if h.is_empty() or p == null:
		return
	var ed := Forja.registry.get_def(str(h.get("evento", "")))
	if ed.is_empty():
		hud.toast("O acontecimento desta história não está na biblioteca.", Style.WARN, 3.0)
		return
	ed = ed.duplicate(true)
	ed.local = (ed.get("local", {}) as Dictionary).duplicate()
	ed.local.centro = [p.position.x, 0.0, p.position.z]
	_story = h
	# Você é quem escolheu ser no capítulo (herói, vilão) — ou ninguém, se só assiste como criador.
	var binds := {}
	if not _is_eye():
		binds = {"vilao": [p]} if str(h.get("papel_jogador", "heroi")) == "vilao" else {"herois": [p]}
	_story_inst = world.events.start(ed, binds)
	if _rec == null:
		_rec = ReplayRecorder.new()
		_rec.start(world, _replay_opts({"titulo": "Capítulo — %s" % str(h.titulo), "motivo": "historia", "max_s": float(h.get("duracao", 300.0)) + 60.0}))
	hud.toast("Capítulo: %s • o Cinema está gravando" % str(h.titulo), Style.GOLD, 4.0)


## Terminou: guarda a gravação, o capítulo vai para a crônica e o universo é salvo.
func _story_end() -> void:
	var h := _story
	_story = {}
	var rid := ""
	if _rec != null:
		var data := _rec.stop() if _rec.recording else _rec.build(0.0, _rec.t)
		_rec = null
		_rec_label.visible = false
		if not data.is_empty():
			rid = ReplayStore.save(data, "", float(Forja.settings.get("replay_limite_mb", 300.0)))
	var oid := str(_story_inst.get("desfecho", ""))
	var txt := oid
	for o in (_story_inst.get("def", {}) as Dictionary).get("desfechos", []):
		if str(o.get("id", "")) == oid:
			txt = str(o.get("texto", oid))
	StoryPath.played(planet_mode.session, h, oid, txt, rid)
	var err := planet_mode.save_position(controlled)
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Style.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var pn := Style.panel(22)
	pn.set_anchors_preset(Control.PRESET_CENTER)
	pn.custom_minimum_size = Vector2(520, 0)
	pn.position = Vector2(-260, -140)
	root.add_child(pn)
	var v := VBoxContainer.new()
	pn.add_child(v)
	v.add_child(Style.title("Capítulo %d — %s" % [int(h.get("capitulo", 0)), h.titulo], 20))
	var l := Style.label(txt + ("
Gravado para o Cinema." if not rid.is_empty() else "
(sem gravação)") + ("" if err == OK else "
Falha ao salvar o universo: %s" % error_string(err)), 14, Style.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(Style.accent_button("🎬 Filmar o capítulo", func() -> void:
		Forja.goto("res://scenes/nova_historia.tscn", {"historia": str(h.id), "etapa": "filmar"})))
	v.add_child(Style.button("Continuar no universo", func() -> void:
		root.queue_free()
		paused = false
		if not capture_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		planet_mode.nav.erase("historia")
		if not Headlines.since(planet_mode.session).is_empty():
			_headlines_wait = 0.8))            # o capítulo acabou: agora sim, as manchetes
	_ui_layer.add_child(root)


# ------------------------------------------------------------------ replays

## Arenas e planeta (Meu Universo: o Cinema remonta o pedaço do planeta e as cidades de perto);
## o mundo plano antigo ainda não.
func _can_record() -> bool:
	return world_mode == null


func _replay_opts(extra: Dictionary) -> Dictionary:
	var o := {"qualidade": str(Forja.settings.get("replay_qualidade", "equilibrada")), "origem": "arena",
		"titulo": "%s — %s" % [str(enc.get("titulo", "Arena")), Time.get_datetime_string_from_system(false, true).substr(0, 16).replace("T", " ")],
		"arena": enc.get("arena", {}), "max_s": float(Forja.settings.get("replay_max_min", 10.0)) * 60.0}
	if planet_mode != null:
		o.arena = planet_mode.replay_arena(enc.get("arena", {}))
		o.origem = "planeta"
	o.merge(extra, true)
	return o


func _toggle_record() -> void:
	if not _can_record():
		hud.toast("Gravação de replay só nas arenas e no planeta (no mundo plano antigo ainda não).", Style.WARN, 3.0)
		return
	if _rec == null:
		_rec = ReplayRecorder.new()
		_rec.start(world, _replay_opts({}))
		hud.toast("Gravando replay (F7 para parar). Depois, abra no Cinema e escolha os ângulos.", Style.OK, 2.5)
	else:
		_finish_record("")


func _finish_record(why: String) -> void:
	if _rec == null:
		return
	var data := _rec.stop() if _rec.recording else _rec.build(0.0, _rec.t)
	_rec = null
	_rec_label.visible = false
	if data.is_empty():
		return
	var id := ReplayStore.save(data, "", float(Forja.settings.get("replay_limite_mb", 300.0)))
	if hud == null or not hud.is_inside_tree():
		return                           # saindo da arena: guardou, sem aviso
	if id.is_empty():
		hud.toast("Falha ao guardar o replay.", Style.WARN, 3.0)
	else:
		hud.toast("Replay guardado (%.0f s)%s. Abra no Cinema → Replays." % [float(data.cabecalho.duracao), why], Style.OK, 3.5)


func _on_moment_captured(data: Dictionary) -> void:
	data.cabecalho.titulo = "%s: %s" % [str(enc.get("titulo", "Arena")), str(data.cabecalho.motivo)]
	var id := ReplayStore.save(data, "", float(Forja.settings.get("replay_limite_mb", 300.0)))
	if not id.is_empty():
		hud.toast("Momento guardado: %s" % data.cabecalho.motivo, Style.GOLD, 2.5)


func _tick_record(dt: float) -> void:
	if _ring != null:
		_ring.tick(dt)
	if _rec == null:
		return
	_rec.tick(dt)
	if not _rec.recording:
		_finish_record(" — chegou ao limite de duração")
		return
	if Engine.get_physics_frames() % 15 == 0:
		_rec_label.visible = true
		var secs := int(_rec.t)
		_rec_label.text = "● REC %d:%02d" % [secs / 60, secs % 60]


func _exit_tree() -> void:
	if _rec != null:
		_finish_record("")               # sair da arena não perde a gravação
	if _ring != null:
		_ring.stop()
	if runner:
		runner.dispose()
	if world:
		world.dispose()
