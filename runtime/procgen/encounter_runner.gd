class_name EncounterRunner
extends RefCounted
## Coloca um encontro gerado (ou montado à mão) dentro de uma SimWorld e acompanha
## o objetivo: vitória, derrota, ondas da Sobrevivência e resumo SEM inventar nada
## que não esteja no registro de eventos.

var world: SimWorld
var enc: Dictionary = {}
var player: EntityState = null
var status := "em_andamento"     # em_andamento | vitoria | derrota
var wave_index := 0
var waves_total := 0
var elapsed := 0.0
var defeated_count := 0
var _down_time := 0.0
var _wave_cooldown := 0.0
var _gen: EncounterGenerator = null
var enemies: Array[EntityState] = []
var objects: Array[EntityState] = []
var pending: Array[Dictionary] = []        # inimigos que chegam depois (emboscada) ou em sequência (torneio)
var event_inst: Dictionary = {}            # modo "evento": a instância conduzida pelo EventDirector
var dealt := 0.0                           # dano do personagem do jogador (pelo sinal: o log tem limite)
var taken := 0.0


func setup(w: SimWorld, p_enc: Dictionary, player_controller: String = "jogador") -> void:
	world = w
	enc = p_enc
	var arena: Dictionary = enc.get("arena", {})
	world.arena_radius = float(arena.get("raio", 30.0)) - 0.8
	for c in ArenaGenerator.colliders(arena):
		world.statics.append(c)
	var law: Dictionary = enc.get("lei", {})
	if not law.is_empty():
		world.rules = ContentRegistry.deep_merge(world.rules, law.get("regras", {}))
	world.shelters = EncounterGenerator.shelters_for(arena)
	world.bus.damaged.connect(_on_damaged)
	if str(enc.get("modo", "")) == "evento":
		_setup_event(player_controller)
		return
	if str(enc.get("modo", "")) == "universo":
		return                         # quem está na região vem do universo (UniverseSession.load_region)
	player = _spawn(enc.jogador, 0, player_controller)
	for a in enc.get("aliados", []):
		_spawn(a, 0, "ia")
	for e in enc.get("inimigos", []):
		if e.has("atraso") or e.has("ordem"):
			pending.append(e)
			continue
		var st := _spawn(e, 1, "ia")
		if st != null:
			if not st in enemies:
				enemies.append(st)
	for itd in enc.get("itens", []):
		var p: Array = itd.get("pos", [0, 0, 0])
		world.items.create(itd.get("def", ""), Vector3(float(p[0]), float(p[1]), float(p[2])))
	pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("ordem", 0)) < int(b.get("ordem", 0)))
	# Acontecimentos embutidos no encontro (ex.: fases do chefe) usam o mesmo motor de eventos.
	for ev in enc.get("eventos", []):
		var binds := {}
		for role in ev.get("vinculos", {}):
			var idx := int(ev.vinculos[role])
			if idx >= 0 and idx < enemies.size():
				binds[role] = [enemies[idx]]
		binds["jogador"] = [player]
		world.events.start(ev, binds)
	for o in enc.get("objetos", []):
		var st := _spawn(o, int(o.get("equipe", -1)), "nenhum")
		if st != null:
			objects.append(st)
	world.bus.defeated.connect(_on_defeated)
	world.entity_added.connect(_on_added)
	if str(enc.get("modo", "")) == "sobrevivencia":
		waves_total = int(enc.get("objetivo", {}).get("ondas", 10))
		_gen = EncounterGenerator.new(world.registry)
		_spawn_wave()
	world.bus.record("encontro", "FORJA", "%s: %s" % [enc.get("titulo", "Encontro"), enc.get("premissa", "")], {"seed": enc.get("seed", 0)})


func _spawn(entry: Dictionary, team: int, controller: String) -> EntityState:
	var d: Dictionary = entry.get("def", {})
	var p: Array = entry.get("pos", [0, 0, 0])
	if bool(entry.get("olhar", false)):
		# O criador sem corpo (Meu Universo): só um ponto de vista. Não entra no mundo — não é alvo,
		# não luta, não colide e não é salvo como pessoa.
		var eye := EntityState.new()
		eye.nome = "Criador"
		eye.tags = PackedStringArray(["olhar"])
		eye.team = -1
		eye.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		eye.flying = true
		eye.controller = "nenhum"
		return eye
	if entry.has("registro"):
		# Uma instância do universo (Meu Universo): o mesmo registro, com tudo o que ela viveu.
		var ei := world.restore_entity(entry.registro, true)
		if ei == null:
			return null
		ei.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		ei.velocity = Vector3.ZERO
		ei.controller = controller
		ei.memory.inst_id = str(entry.get("inst", ""))
		if ei.body != null and is_instance_valid(ei.body):
			(ei.body as Node3D).global_position = ei.position
		return ei
	var e := world.spawn(d, Vector3(float(p[0]), float(p[1]), float(p[2])), int(entry.get("equipe", team)), controller)
	if e == null:
		return null
	for c in d.get("acompanhantes", []):
		var off: Array = c.get("deslocamento", [2, 0, 0])
		var cd := world.registry.get_def(str(c.get("entidade", "")))
		if not cd.is_empty():
			var ce := world.spawn(cd, e.position + Vector3(float(off[0]), float(off[1]), float(off[2])), -1, "nenhum")
			if ce != null and team == 1:
				objects.append(ce)
	return e


func _spawn_wave() -> void:
	wave_index += 1
	for entry in _gen.wave(enc, wave_index - 1):
		var st := _spawn(entry, 1, "ia")
		if st != null:
			if not st in enemies:
				enemies.append(st)
	world.bus.record("onda", "FORJA", "Onda %d chegou" % wave_index, {"onda": wave_index})


## Reforços que surgem no meio da luta (fases do chefe, eventos) também contam como inimigos.
func _on_added(e: EntityState) -> void:
	if e.team == 1 and e.controller == "ia" and e.summoner_uid == 0 and not e in enemies and not "objeto" in e.tags:
		enemies.append(e)


func _on_damaged(t: EntityState, amount: float, src: EntityState, _cause: String) -> void:
	if player == null:
		return
	if src == player:
		dealt += amount
	elif t == player:
		taken += amount


func _on_defeated(t: EntityState, _src: EntityState) -> void:
	if t.team == 1:
		defeated_count += 1


func tick(dt: float) -> void:
	if status != "em_andamento" or dt <= 0.0:
		return
	elapsed += dt
	if str(enc.get("modo", "")) == "evento":
		_tick_event()
		return
	if str(enc.get("modo", "")) == "universo":
		return                         # o universo não "termina": salvar e voltar é escolha do jogador
	_tick_pending()
	# Derrota: o personagem do jogador está fora de combate e não vai voltar.
	if player != null and not player.is_active():
		_down_time += dt
		var pol: Dictionary = player.def.get("derrota", {})
		var permanent := player.state == "morto" or (str(pol.get("politica", "")) == "retorno" and _down_time > 10.0)
		if permanent:
			_finish("derrota")
			return
	else:
		_down_time = 0.0
	var alive := 0
	for e in enemies:
		if e.is_active() and e in world.entities:
			alive += 1
	var objects_alive := 0
	for o in objects:
		if o.state != "morto" and o.team == 1:
			objects_alive += 1
	match str(enc.get("objetivo", {}).get("tipo", "derrotar_todos")):
		"derrotar_todos":
			if alive == 0 and objects_alive == 0 and not enemies.is_empty() and pending.is_empty():
				_finish("vitoria")
		"sobreviver":
			if alive == 0:
				if wave_index >= waves_total:
					_finish("vitoria")
					return
				_wave_cooldown += dt
				if _wave_cooldown > 2.5:
					_wave_cooldown = 0.0
					_clear_fallen()
					_spawn_wave()


## Remove inimigos caídos de ondas anteriores (orçamento de entidades ativas).
func _clear_fallen() -> void:
	var kept: Array[EntityState] = []
	for e in enemies:
		if e.state == "morto":
			world.remove_entity(e)
		else:
			kept.append(e)
	enemies = kept


func _finish(result: String) -> void:
	status = result
	world.bus.record("fim", "FORJA", "Vitória" if result == "vitoria" else "Derrota", {"resultado": result, "tempo": elapsed})


func objective_text() -> String:
	var o: Dictionary = enc.get("objetivo", {})
	if str(o.get("tipo", "")) == "sobreviver":
		return "Onda %d de %d" % [wave_index, waves_total]
	return str(o.get("texto", ""))


## Resumo a partir do registro de eventos (nada inventado).
func _tick_pending() -> void:
	if pending.is_empty():
		return
	var alive := 0
	for e in enemies:
		if e.is_active():
			alive += 1
	var next: Dictionary = pending[0]
	var go := false
	if next.has("atraso"):
		go = elapsed >= float(next.atraso)
	elif next.has("ordem"):
		go = alive == 0 and elapsed > 1.0
	if not go:
		return
	pending.pop_front()
	var st := _spawn(next, 1, "ia")
	if st != null:
		if not st in enemies:
			enemies.append(st)
		var msg := "%s chega pelo flanco!" % st.nome if next.has("atraso") else "Próximo rival: %s" % st.nome
		world.bus.record("chegada", st.nome, msg, {"uid": st.uid})
		world.bus.narrative.emit("anuncio", {"texto": msg, "estilo": "legenda", "duracao": 3.0})


## Modo evento: o palco é do EventDirector; o jogador assume um participante (ou só assiste).
func _setup_event(player_controller: String) -> void:
	var def: Dictionary = enc.get("evento", {})
	var opts: Dictionary = enc.get("opcoes", {})
	var path := str(opts.get("estado_path", UniverseState.dir_for(str(def.get("universo", "base:universo.exemplos"))).path_join("estado.json")))
	world.events.state = UniverseState.new(path).load_or_new()
	# A realidade que um acontecimento anterior mudou neste lugar continua mudada.
	var place := str(def.get("local", {}).get("nome", ""))
	var laws: Dictionary = world.events.state.data.leis.get(place, {})
	if not laws.is_empty():
		world.rules = ContentRegistry.deep_merge(world.rules, laws)
		world.bus.record("lei", "FORJA", "%s ainda vive sob leis alteradas: %s" % [place, laws], {})
	event_inst = world.events.start(def)
	var role := str(opts.get("papel_jogador", "herois"))
	var cands: Array = world.events.members(event_inst, role) if not event_inst.is_empty() else []
	if cands.is_empty():
		for e in world.entities:
			if e.is_active() and not "civil" in e.tags:
				cands.append(e)
	player = cands[0] if not cands.is_empty() else null
	if player != null and player_controller == "jogador":
		player.controller = "jogador"
	world.bus.record("encontro", "FORJA", "%s: %s" % [enc.get("titulo", "Acontecimento"), enc.get("premissa", "")], {})


func _tick_event() -> void:
	if event_inst.is_empty() or event_inst.get("fim", false):
		var outcome: Dictionary = {}
		for o in enc.get("evento", {}).get("desfechos", []):
			if str(o.get("id", "")) == str(event_inst.get("desfecho", "")):
				outcome = o
		_finish(str(outcome.get("resultado_jogador", "concluido")))


func summary() -> Dictionary:
	var defeats := []
	for entry in world.bus.log:
		if entry.tipo == "derrota":
			defeats.append(entry.texto)
	var ev: Dictionary = world.events.finished.back() if world.events != null and not world.events.finished.is_empty() else {}
	return {"resultado": status, "tempo": elapsed, "onda": wave_index, "dano_causado": dealt, "dano_recebido": taken, "derrotas": defeats, "evento": ev}


func dispose() -> void:
	pending.clear()
	event_inst = {}
	enemies.clear()
	objects.clear()
	player = null
	world = null
