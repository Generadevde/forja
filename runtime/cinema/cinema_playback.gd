class_name CinemaPlayback
extends RefCounted
## Uma cena do Cinema rodando (§144): mundo de LABORATÓRIO próprio (cópias congeladas dos
## personagens; nada do universo é tocado), diretor de atores e relógio da timeline.
##
## Tempo: a timeline anda em passos fixos de 1/60 s, independente de quantos quadros a tela
## desenha — a prévia, a reprodução e a exportação veem a mesma simulação.
## Buscar para trás = reconstruir do começo da cena e simular até lá (nada é executado duas
## vezes no mesmo mundo: o mundo antigo é descartado). Arrastar o cursor por um trecho já
## simulado usa as AMOSTRAS gravadas (só poses, nenhuma lógica roda).

const STEP := 1.0 / 60.0
const SAMPLE_DT := 1.0 / 30.0

var registry: ContentRegistry
var project: Dictionary
var scene: Dictionary
var world: SimWorld
var director: CinemaDirector
var actors: Dictionary = {}          # id do ator -> EntityState
var arena: Dictionary = {}
var t := 0.0                         # tempo da cena já simulado
var samples: Array = []              # [{t, a: {ator: [px,py,pz, fx,fz, vx,vy,vz, chão, oculto, carregando, integridade]}}]
var moments: Array = []              # acontecimentos da cena gravada (§152, §154): {t, tipo, ator, pos, peso}
var world_created: Callable          # apresentação liga sinais do mundo novo (CinemaStage)
var world_disposing: Callable
var _acc := 0.0
## Cena de REPLAY (§165–167): nada é simulado; os corpos, massas, feixes e campos repetem a
## gravação e os efeitos gravados são reemitidos. A IA e os poderes não rodam.
var replay: ReplayPlayer = null
var replay_warnings := PackedStringArray()
var _puppets: Dictionary = {}        # uid gravado -> EntityState (boneco)
var _pmass: Dictionary = {}          # uid gravado -> EnergyMass (boneco)
var _pbeam: Dictionary = {}          # uid gravado -> PowerBeam (boneco)


func _init(reg: ContentRegistry, p_project: Dictionary, scene_index: int = 0) -> void:
	registry = reg
	project = p_project
	var scs: Array = project.get("cenas", [])
	scene = scs[clampi(scene_index, 0, scs.size() - 1)] if not scs.is_empty() else CinemaModel.new_scene("vazia")
	director = CinemaDirector.new(self)


func duration() -> float:
	return float(scene.get("duracao", 10.0))


func is_replay() -> bool:
	return str((scene.get("fonte", {}) as Dictionary).get("tipo", "")) == "replay"


## Monta (ou remonta) a cena no instante zero.
func reset() -> void:
	if world != null:
		if world_disposing.is_valid():
			world_disposing.call(world)
		world.dispose()
	if is_replay():
		_reset_replay()
		return
	var uid := str(project.get("universo", "base:universo.exemplos"))
	world = SimWorld.new(registry, uid)
	if world.universe.is_empty():
		world = SimWorld.new(registry)
	world.rng.seed = absi(hash(str(scene.get("id", "")))) + 1
	var cen: Dictionary = scene.get("cenario", {})
	arena = ArenaGenerator.new().generate(ProcRng.from_text(str(cen.get("seed", scene.get("id", "cena")))), {"bioma": str(cen.get("bioma", "cidade"))})
	# A cena precisa de espaço livre no centro: obstáculos perto dos atores saem.
	arena.obstaculos = (arena.get("obstaculos", []) as Array).filter(func(o: Dictionary) -> bool: return _clear_of_actors(o))
	world.arena_radius = float(arena.get("raio", 30.0)) - 0.8
	for c in ArenaGenerator.colliders(arena):
		world.statics.append(c)
	if world_created.is_valid():
		world_created.call(world)
	if director == null:
		director = CinemaDirector.new(self)
	moments.clear()
	world.sound.emitted.connect(_on_sound_moment)
	world.bus.defeated.connect(_on_defeated_moment)
	actors.clear()
	for a in scene.get("atores", []):
		var d := CinemaModel.cast_def(project, registry, str(a.def))
		if d.is_empty():
			actors[str(a.id)] = null
			continue
		var p := CinemaTimeline.v3(a.get("pos"), Vector3.ZERO)
		p.y = world.ground_at(p.x, p.z) + 0.02
		var e := world.spawn(d, p, int(a.get("equipe", 0)), "cinema")
		if e == null:
			actors[str(a.id)] = null
			continue
		var ang := deg_to_rad(float(a.get("frente_graus", 0.0)))
		e.facing = Vector3(-sin(ang), 0.0, -cos(ang))
		e.memory.cinema_ator = str(a.id)
		actors[str(a.id)] = e
	director.reset()
	t = 0.0
	_acc = 0.0
	samples.clear()
	_sample()


func _clear_of_actors(o: Dictionary) -> bool:
	var op := CinemaTimeline.v3(o.get("pos"), Vector3.ZERO)
	for a in scene.get("atores", []):
		var p := CinemaTimeline.v3(a.get("pos"), Vector3.ZERO)
		if Vector2(op.x - p.x, op.z - p.z).length() < 6.0:
			return false
	return true


## Um passo fixo da timeline (diretor → simulação → fecha clipes → amostra).
func step_once() -> void:
	var t1 := t + STEP
	if replay != null:
		world.clock.step(STEP)
		_apply_replay(t, t1)
		t = t1
		if t - float(samples[-1].t) >= SAMPLE_DT - 0.0001:
			_sample()
		return
	director.before_step(t, t1)
	var dt := world.clock.step(STEP)
	world.step(dt)
	director.after_step(t, t1)
	t = t1
	if t - float(samples[-1].t) >= SAMPLE_DT - 0.0001:
		_sample()


## Anda `dt` de tempo real em passos fixos (reprodução e exportação).
func advance(dt: float) -> void:
	if world == null:
		reset()
	_acc += dt
	while _acc >= STEP - 0.000001 and t < duration() - 0.000001:
		_acc -= STEP
		step_once()


## Simula até `target` (para trás = remonta do começo). Devolve quantos passos rodou.
func simulate_to(target: float) -> int:
	var goal := clampf(target, 0.0, duration())
	if world == null or goal < t - 0.000001:
		reset()
	var n := 0
	while t < goal - STEP * 0.5:
		step_once()
		n += 1
	_acc = 0.0
	return n


# ------------------------------------------------------------------ replay (§165–167)

func _replay_start() -> float:
	return float((scene.get("fonte", {}) as Dictionary).get("inicio", 0.0))


func _reset_replay() -> void:
	var src: Dictionary = scene.fonte
	replay = ReplayStore.player(str(src.get("replay", "")))
	var uid := str(project.get("universo", "base:universo.exemplos"))
	if replay != null and not str(replay.header.get("universo", "")).is_empty():
		uid = str(replay.header.universo)
	world = SimWorld.new(registry, uid)
	if world.universe.is_empty():
		world = SimWorld.new(registry)
	world.sound.enabled = false
	arena = replay.arena().duplicate(true) if replay != null else {}
	world.arena_radius = float(arena.get("raio", 1.0e9)) - 0.8 if arena.has("raio") else 1.0e9
	if PlanetReplayGround.has_planet(arena):
		world.set_terrain(PlanetReplayGround.ground_of(arena), Vector2.ZERO)     # gravada no planeta: o mesmo chão
	if arena.has("obstaculos"):
		for c in ArenaGenerator.colliders(arena):
			world.statics.append(c)
	if world_created.is_valid():
		world_created.call(world)
	moments.clear()
	actors.clear()
	_puppets.clear()
	_pmass.clear()
	_pbeam.clear()
	replay_warnings = PackedStringArray()
	t = 0.0
	_acc = 0.0
	samples.clear()
	if replay == null:
		replay_warnings.append("a gravação desta cena não foi encontrada")
		_sample()
		return
	replay_warnings = replay.compat(registry, ReplayRecorder._forja_version())
	var by_uid := {}
	for a in scene.get("atores", []):
		by_uid[int(a.get("replay_uid", 0))] = str(a.id)
	for ruid in replay.entity_ids():
		var aid := str(by_uid.get(ruid, ""))
		var e := _spawn_puppet(ruid)
		if e != null and not aid.is_empty():
			e.memory.cinema_ator = aid
			actors[aid] = e
	for a in scene.get("atores", []):
		if not actors.has(str(a.id)):
			actors[str(a.id)] = null
	_collect_replay_moments()
	_apply_replay(-1.0, 0.0)
	_sample()


func _spawn_puppet(ruid: int) -> EntityState:
	var d := replay.def_of(ruid).duplicate(true)
	if d.is_empty():
		return null
	d.erase("itens_iniciais")              # itens ainda não são gravados (PROBLEMAS)
	var info := replay.entity(ruid)
	var row := replay.first_pose(ruid)
	var p := Vector3(float(row[0]), float(row[1]), float(row[2])) if row.size() >= 3 else Vector3.ZERO
	var e := world.spawn(d, p, int(info.get("equipe", 0)), "nenhum")
	if e == null:
		return null
	e.nome = str(info.get("nome", e.nome))
	e.memory.replay_uid = ruid
	_puppets[ruid] = e
	return e


## Os acontecimentos gravados viram os momentos do diretor automático (mesmos pesos).
func _collect_replay_moments() -> void:
	var t0 := _replay_start()
	var t1 := t0 + duration()
	for ev in replay.events_between(t0 - 0.0001, t1):
		var who := ""
		match str(ev.k):
			"som":
				var kind := str(ev.natureza)
				if not PESO_MOMENTO.has(kind):
					continue
				var a: EntityState = _puppets.get(int(ev.get("autor", 0)))
				if a != null:
					who = str(a.memory.get("cinema_ator", ""))
				moments.append({"t": float(ev.t) - t0, "tipo": kind, "ator": who, "pos": _v3(ev.pos),
					"peso": float(PESO_MOMENTO[kind]) + maxf(float(ev.db) - 90.0, 0.0) / 20.0})
			"derrota":
				var d: EntityState = _puppets.get(int(ev.get("u", 0)))
				if d != null:
					who = str(d.memory.get("cinema_ator", ""))
				moments.append({"t": float(ev.t) - t0, "tipo": "derrota", "ator": who, "pos": _v3(ev.pos), "peso": 5.0})
	moments.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))


static func _v3(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and (a as Array).size() >= 3 else Vector3.ZERO


## Põe o mundo no estado gravado em `t1` (tempo da cena) e reemite os efeitos de (t0, t1].
func _apply_replay(t0: float, t1: float) -> void:
	var base := _replay_start()
	var ta := base + t1
	for ruid in _puppets:
		var e: EntityState = _puppets[ruid]
		var r := replay.pose(int(ruid), ta)
		if r.is_empty():
			e.memory.cinema_oculto = true
			continue
		if int(r[9]) == 0:
			e.memory.erase("cinema_oculto")
		else:
			e.memory.cinema_oculto = true
		e.position = Vector3(float(r[0]), float(r[1]), float(r[2]))
		var f := Vector3(float(r[3]), 0.0, float(r[4]))
		if f.length() > 0.01:
			e.facing = f.normalized()
		e.velocity = Vector3(float(r[5]), float(r[6]), float(r[7]))
		e.on_ground = int(r[8]) == 1
		if e.props.has("integridade"):
			e.props.set_base("integridade", float(r[11]) * e.props.max_value("integridade"))
		var st := "ativo"
		for k in ReplayRecorder.ESTADO_COD:
			if int(ReplayRecorder.ESTADO_COD[k]) == int(r[12]):
				st = k
		if e.state != st:
			e.state = st
			world.entity_changed.emit(e)
		e.flying = int(r[13]) == 1
		e.strike_timer = float(r[14])
		e.strike_combo = int(r[15])
		e.hurt_timer = float(r[16])
		e.dash_timer = float(r[17])
		var pw := e.power()
		if pw != null:
			pw.channel = {"replay": true} if r.size() > 18 and int(r[18]) == 1 else {}
			pw.held_mass = null
	_replay_masses(ta)
	_replay_beams(ta)
	_replay_fields(ta)
	if t0 >= 0.0:
		for ev in replay.events_between(base + t0, ta):
			if str(ev.k) == "fx":
				_replay_fx(ev)


func _replay_masses(ta: float) -> void:
	var live := replay.masses_at(ta)
	for k in live:
		var rec: Dictionary = live[k]
		var row: Array = rec.linha
		var m: EnergyMass = _pmass.get(k)
		if m == null:
			m = EnergyMass.new()
			m.uid = int(k)
			m.shape = str(rec.forma)
			m.color = Color.html(str(rec.cor))
			m.amount = 1.0
			m.replay_attrs = {"visual": str(rec.visual), "raio_base": float(row[9]), "raio_mult": 1.0, "energia_referencia": 1.0}
			m.owner = _puppets.get(int(rec.dono))
			_pmass[k] = m
			world.masses.append(m)
			world.mass_added.emit(m)
		m.position = Vector3(float(row[0]), float(row[1]), float(row[2]))
		m.velocity = Vector3(float(row[3]), float(row[4]), float(row[5]))
		var o := Vector3(float(row[6]), float(row[7]), float(row[8]))
		if o.length() > 0.01:
			m.orient = o.normalized()
		m.replay_attrs.raio_base = float(row[9])
		m.state = ReplayRecorder.MASSA_ESTADOS[clampi(int(row[10]), 0, ReplayRecorder.MASSA_ESTADOS.size() - 1)]
		if m.state == "na_mao" and m.owner != null and m.owner.power() != null:
			m.owner.power().held_mass = m          # a pose de segurar vem da massa na mão
	for k in _pmass.keys():
		if not live.has(k):
			var gone: EnergyMass = _pmass[k]
			_pmass.erase(k)
			gone.removed = true
			world.masses.erase(gone)
			world.mass_removed.emit(gone, "replay")


func _replay_beams(ta: float) -> void:
	var seen := {}
	for b in replay.beams_at(ta):
		var u := int(b.u)
		seen[u] = true
		var pb: PowerBeam = _pbeam.get(u)
		if pb == null:
			pb = PowerBeam.new()
			pb.uid = u
			pb.color = Color.html(str(b.cor))
			pb.owner = _puppets.get(int(b.dono))
			_pbeam[u] = pb
			world.beams.list.append(pb)
		var path: Array[Vector3] = []
		var flat: Array = b.p
		for i in range(0, flat.size() - 2, 3):
			path.append(Vector3(float(flat[i]), float(flat[i + 1]), float(flat[i + 2])))
		pb.path = path
		if not path.is_empty():
			pb.origin = path[0]
			pb.end = path[-1]
		pb.width = float(b.w)
		pb.hit_kind = str(b.get("h", ""))
		pb.alive = true
	for u in _pbeam.keys():
		if not seen.has(u):
			var gone: PowerBeam = _pbeam[u]
			gone.alive = false
			world.beams.list.erase(gone)
			_pbeam.erase(u)


func _replay_fields(ta: float) -> void:
	world.effects.fields.clear()
	for f in replay.fields_at(ta):
		world.effects.fields.append({"uid": int(f.u), "dono": _puppets.get(int(f.get("dono", 0))), "poder": null, "centro": _v3(f.c), "raio": float(f.r),
			"forca": 0.0, "restante": 1.0, "modo": str(f.modo), "estado": str(f.get("estado", "")), "cor": Color.html(str(f.cor)),
			"filtro": "nenhum", "afeta_massas": false, "seguir": "", "direcao": Vector3.DOWN, "escala_tempo": 1.0, "estado_t": 0.0})


## Reemite um efeito gravado com os ids traduzidos para os bonecos.
func _replay_fx(ev: Dictionary) -> void:
	var ex: Dictionary = (ev.get("x", {}) as Dictionary).duplicate()
	for key in ["dono", "alvo", "a", "b"]:
		if ex.has(key):
			var p: EntityState = _puppets.get(int(ex[key]))
			ex[key] = p.uid if p != null else 0
	world.bus.fx.emit(str(ev.tipo), _v3(ev.pos), float(ev.esc), Color.html(str(ev.cor)), ex)


func _sample() -> void:
	var a := {}
	for aid in actors:
		var e: EntityState = actors[aid]
		if e == null:
			continue
		var pw := e.power()
		var charging := pw != null and ((pw.held_mass != null and not pw.held_mass.removed) or not pw.channel.is_empty())
		var integ := 1.0
		if e.props.has("integridade"):
			integ = e.props.num("integridade") / maxf(e.props.max_value("integridade"), 1.0)
		a[aid] = [e.position.x, e.position.y, e.position.z, e.facing.x, e.facing.z, e.velocity.x, e.velocity.y, e.velocity.z,
			1.0 if e.on_ground else 0.0, 1.0 if bool(e.memory.get("cinema_oculto", false)) else 0.0,
			1.0 if charging else 0.0, integ]
	samples.append({"t": t, "a": a})


## Os sons da cena viram momentos (quem, o quê, onde, quanto pesa) — passos não contam.
const PESO_MOMENTO := {"explosao": 4.0, "confronto": 4.5, "feixe": 3.2, "transformacao": 4.0, "teleporte": 3.0, "impacto_energia": 2.6,
	"golpe": 1.6, "lancamento": 1.8, "investida": 1.5, "retorno": 3.5, "invocacao": 3.0, "campo": 2.2, "cura": 1.5, "queda": 1.2}


func _on_sound_moment(ev: Dictionary) -> void:
	var kind := str(ev.natureza)
	if not PESO_MOMENTO.has(kind):
		return
	var who := ""
	var e := world.find(int(ev.get("autor", 0)))
	if e != null:
		who = str(e.memory.get("cinema_ator", ""))
	moments.append({"t": t, "tipo": kind, "ator": who, "pos": ev.pos, "peso": float(PESO_MOMENTO[kind]) + maxf(float(ev.db) - 90.0, 0.0) / 20.0})


## Pose amostrada (interpolada) de cada ator em `at`, se esse trecho já foi simulado.
func pose_at(at: float) -> Dictionary:
	if samples.is_empty() or at > float(samples[-1].t) + 0.0001:
		return {}
	var lo := 0
	var hi := samples.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(samples[mid].t) <= at:
			lo = mid
		else:
			hi = mid
	var s0: Dictionary = samples[lo]
	var s1: Dictionary = samples[hi]
	var span := float(s1.t) - float(s0.t)
	var u := clampf((at - float(s0.t)) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var out := {}
	for aid in s0.a:
		var a0: Array = s0.a[aid]
		var a1: Array = s1.a.get(aid, a0)
		var r := []
		for i in a0.size():
			r.append(lerpf(float(a0[i]), float(a1[i]), u))
		out[aid] = r
	return out


## Posição e altura do ator agora (para a câmera mirar).
func actor_info(aid: String) -> Dictionary:
	var e: EntityState = actors.get(aid)
	if e == null:
		return {}
	return {"pos": e.position, "altura": e.height}


func _on_defeated_moment(target: EntityState, _src: EntityState) -> void:
	moments.append({"t": t, "tipo": "derrota", "ator": str(target.memory.get("cinema_ator", "")), "pos": target.position, "peso": 5.0})


## Solta o mundo e quebra a referência circular com o diretor de atores (sem isso, cada
## reprodução descartada ficava presa na memória até o programa fechar).
func dispose() -> void:
	_puppets.clear()
	_pmass.clear()
	_pbeam.clear()
	if world != null:
		if world_disposing.is_valid():
			world_disposing.call(world)
		if world.sound.emitted.is_connected(_on_sound_moment):
			world.sound.emitted.disconnect(_on_sound_moment)
		if world.bus.defeated.is_connected(_on_defeated_moment):
			world.bus.defeated.disconnect(_on_defeated_moment)
		world.dispose()
		world = null
	actors.clear()
	if director != null:
		director.pb = null
		director = null
