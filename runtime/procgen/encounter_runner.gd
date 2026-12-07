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
	player = _spawn(enc.jogador, 0, player_controller)
	for a in enc.get("aliados", []):
		_spawn(a, 0, "ia")
	for e in enc.get("inimigos", []):
		var st := _spawn(e, 1, "ia")
		if st != null:
			enemies.append(st)
	for o in enc.get("objetos", []):
		var st := _spawn(o, int(o.get("equipe", -1)), "nenhum")
		if st != null:
			objects.append(st)
	world.bus.defeated.connect(_on_defeated)
	if str(enc.get("modo", "")) == "sobrevivencia":
		waves_total = int(enc.get("objetivo", {}).get("ondas", 10))
		_gen = EncounterGenerator.new(world.registry)
		_spawn_wave()
	world.bus.record("encontro", "FORJA", "%s: %s" % [enc.get("titulo", "Encontro"), enc.get("premissa", "")], {"seed": enc.get("seed", 0)})


func _spawn(entry: Dictionary, team: int, controller: String) -> EntityState:
	var d: Dictionary = entry.get("def", {})
	var p: Array = entry.get("pos", [0, 0, 0])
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
			enemies.append(st)
	world.bus.record("onda", "FORJA", "Onda %d chegou" % wave_index, {"onda": wave_index})


func _on_defeated(t: EntityState, _src: EntityState) -> void:
	if t.team == 1:
		defeated_count += 1


func tick(dt: float) -> void:
	if status != "em_andamento" or dt <= 0.0:
		return
	elapsed += dt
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
		if e.is_active():
			alive += 1
	var objects_alive := 0
	for o in objects:
		if o.state != "morto" and o.team == 1:
			objects_alive += 1
	match str(enc.get("objetivo", {}).get("tipo", "derrotar_todos")):
		"derrotar_todos":
			if alive == 0 and objects_alive == 0 and not enemies.is_empty():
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
func summary() -> Dictionary:
	var dealt := 0.0
	var taken := 0.0
	var defeats := []
	for entry in world.bus.log:
		if entry.tipo == "dano" and player != null:
			if entry.quem == player.nome:
				dealt += float(entry.get("valor", 0.0))
			elif entry.get("alvo", "") == player.nome:
				taken += float(entry.get("valor", 0.0))
		elif entry.tipo == "derrota":
			defeats.append(entry.texto)
	return {"resultado": status, "tempo": elapsed, "onda": wave_index, "dano_causado": dealt, "dano_recebido": taken, "derrotas": defeats}


func dispose() -> void:
	enemies.clear()
	objects.clear()
	player = null
	world = null
