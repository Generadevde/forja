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


func _init(reg: ContentRegistry, p_project: Dictionary, scene_index: int = 0) -> void:
	registry = reg
	project = p_project
	var scs: Array = project.get("cenas", [])
	scene = scs[clampi(scene_index, 0, scs.size() - 1)] if not scs.is_empty() else CinemaModel.new_scene("vazia")
	director = CinemaDirector.new(self)


func duration() -> float:
	return float(scene.get("duracao", 10.0))


## Monta (ou remonta) a cena no instante zero.
func reset() -> void:
	if world != null:
		if world_disposing.is_valid():
			world_disposing.call(world)
		world.dispose()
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
