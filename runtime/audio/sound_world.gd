class_name SoundWorld
extends RefCounted
## Audio World — eventos sonoros do universo (Anexo VIII §289, §296, §299, §321). Um som é um
## ACONTECIMENTO da simulação, com causa, autor, lugar, nível (dB a 1 m), frequência e duração; ele
## existe mesmo sem ninguém tocando áudio. Os NPCs ouvem por aqui (sem onisciência: nível no ouvido
## acima do limiar de audição); a apresentação (AudioRuntime) só toca o que sai daqui — uma fonte de
## verdade, nenhum som tocado duas vezes. Sons derivam dos sinais da simulação (golpes, efeitos de
## poder, derrotas) e do movimento dos corpos (passos e quedas, pelo material do chão).

signal emitted(ev: Dictionary)

const LOG_MAX := 256
const HEAR_DB := 22.0          # limiar de audição padrão de um NPC (dB no ouvido)
const LOUD_DB := 55.0          # acima disso no ouvido, chama a atenção (investigar, sair da rotina)
const MEMORY_S := 10.0         # quanto tempo um NPC lembra do que ouviu

var world: SimWorld
var log: Array[Dictionary] = []
var stats := {"emitidos": 0, "ouvidos": 0}
var enabled := true
var _seq := 0
var _steps := {}               # uid -> metros andados desde o último passo
var _fall := {}                # uid -> maior velocidade de queda desde que saiu do chão
var _mat := {}                 # célula de 16 m -> material do chão (o bioma não muda passo a passo)


func _init(w: SimWorld) -> void:
	world = w
	w.bus.fx.connect(_on_fx)
	w.bus.defeated.connect(_on_defeated)


## Nível no ponto a `dist` metros (dB): esfera (−6 dB por dobro da distância) e o ar que come os
## agudos aos poucos.
static func level_at(ev: Dictionary, dist: float) -> float:
	var d := maxf(dist, 1.0)
	var air := 0.0009 * float(ev.get("freq", 500.0)) / 1000.0 * d
	return float(ev.db) - 20.0 * log(d) / log(10.0) - air


## Até onde se ouve (m) com o limiar dado (sem contar o ar).
static func range_of(ev: Dictionary, threshold: float = HEAR_DB) -> float:
	return pow(10.0, (float(ev.db) - threshold) / 20.0)


## Emite um som no mundo. `author` pode ser nulo (ambiente, clima).
func emit(natureza: String, pos: Vector3, profile: Dictionary, author: EntityState = null, extra: Dictionary = {}) -> Dictionary:
	if not enabled:
		return {}
	_seq += 1
	var ev := {"id": _seq, "natureza": natureza, "pos": pos, "t": world.clock.time,
		"autor": author.uid if author != null else 0, "equipe": author.team if author != null else -1,
		"db": float(profile.get("db", 60.0)), "freq": float(profile.get("freq", 500.0)), "dur": float(profile.get("dur", 0.3)),
		"canal": str(profile.get("canal", "mundo")), "prio": int(profile.get("prio", 1)), "preset": str(profile.get("preset", natureza)),
		"meio": "ar"}
	ev.merge(extra, true)
	ev.alcance = range_of(ev)
	if world.terrain is PlanetGround:
		ev.planeta = PlanetMath.to_array(PlanetMath.normalized((world.terrain as PlanetGround).frame.to_global(pos)))
	log.append(ev)
	if log.size() > LOG_MAX:
		log.pop_front()
	stats.emitidos = int(stats.emitidos) + 1
	_hear(ev)
	emitted.emit(ev)
	return ev


## Quem ouve: NPCs (controlados pela IA ou com vida própria), sem onisciência. Sons da natureza
## (trovão) não chamam ninguém: só mascaram.
func _hear(ev: Dictionary) -> void:
	if str(ev.get("causa", "")) == "clima":
		return
	var reach := minf(range_of(ev, HEAR_DB - 20.0), 20000.0)
	for e in world.entities:
		if e.uid == int(ev.autor) or not e.is_active() or e.controller != "ia" or "objeto" in e.tags:
			continue
		var d := e.position.distance_to(ev.pos)
		if d > reach:
			continue
		var lvl := level_at(ev, d)
		# Chuva e vento escondem os sons mais baixos que o ruído de fundo (mascaramento).
		var floor_db := float(world.weather.get("ruido_db", 0.0)) - 6.0
		var thr := maxf(HEAR_DB, floor_db) - (e.props.num("audicao") if e.props.has("audicao") else 0.0)
		if lvl < thr:
			continue
		var prev: Dictionary = e.memory.get("ouviu", {})
		# guarda o mais alto dos últimos instantes (uma explosão não é apagada por um passo)
		if not prev.is_empty() and world.clock.time - float(prev.get("t", -99.0)) < 1.0 and float(prev.get("nivel", 0.0)) > lvl:
			continue
		e.memory.ouviu = {"pos": ev.pos, "t": ev.t, "natureza": ev.natureza, "nivel": lvl, "autor": ev.autor, "equipe": ev.equipe}
		stats.ouvidos = int(stats.ouvidos) + 1


## O que `e` ouviu há pouco (ou vazio).
func heard(e: EntityState, min_level: float = HEAR_DB) -> Dictionary:
	var h: Dictionary = e.memory.get("ouviu", {})
	if h.is_empty() or world.clock.time - float(h.get("t", -99.0)) > MEMORY_S or float(h.get("nivel", 0.0)) < min_level:
		return {}
	return h


# ------------------------------------------------------------------ fontes

func _on_fx(kind: String, pos: Vector3, scale: float, _color: Color, extra: Dictionary) -> void:
	if kind == "material":
		# O material reagiu: soa conforme a família (metal range, vidro estilhaça, pano rasga).
		var mk := "conserto" if str(extra.get("som", "")) == "conserto" else str(extra.get("familia", "metal"))
		var mb: Dictionary = SoundProfiles.MATERIAL.get(mk, SoundProfiles.MATERIAL.metal)
		var mp := SoundProfiles.profile(str(mb.natureza), mb, world.rules)
		mp.db = float(mp.db) + 6.0 * clampf(scale, 0.0, 1.0)
		emit(str(mb.natureza), pos, mp, null, {"causa": kind, "estado": str(extra.get("estado", ""))})
		return
	if not SoundProfiles.DE_FX.has(kind):
		return
	var base: Dictionary = SoundProfiles.DE_FX[kind]
	var nat := str(base.natureza)
	var p := SoundProfiles.profile(nat, base, world.rules)
	p.db = float(p.db) + 10.0 * log(clampf(scale, 0.05, 1000.0)) / log(10.0)
	var who: EntityState = world.find(int(extra.get("dono", 0))) if extra.has("dono") else null
	emit(nat, pos, p, who, {"causa": kind})


func _on_defeated(target: EntityState, src: EntityState) -> void:
	emit("derrota", target.position, SoundProfiles.profile("derrota", SoundProfiles.CORPO.derrota, world.rules), target, {"causa": "derrota", "por": src.uid if src != null else 0})


## Passos e quedas, pelo movimento de cada corpo (chamado a cada passo da simulação); trovões na
## tempestade (o clima também faz barulho, e os NPCs ouvem).
func step(_dt: float) -> void:
	if not enabled:
		return
	if bool(world.weather.get("trovoes", false)) and world.rng.randf() < _dt / 18.0:
		var a := world.rng.randf() * TAU
		var r := world.rng.randf_range(400.0, 3500.0)
		var pt := SoundProfiles.profile("trovao", SoundProfiles.CORPO.trovao, world.rules)
		emit("trovao", Vector3(cos(a) * r, 600.0, sin(a) * r), pt, null, {"causa": "clima"})
	for e in world.entities:
		if not e.is_active() or "objeto" in e.tags or e.flying:
			_steps.erase(e.uid)
			_fall.erase(e.uid)
			continue
		var moved := Vector2(e.position.x - e.prev_position.x, e.position.z - e.prev_position.z).length()
		if not e.on_ground:
			_fall[e.uid] = maxf(float(_fall.get(e.uid, 0.0)), -e.velocity.y)
			continue
		var fall := float(_fall.get(e.uid, 0.0))
		_fall.erase(e.uid)
		var mass := e.props.num("massa") if e.props.has("massa") else 70.0
		if fall > 4.0:
			var pq := SoundProfiles.profile("queda", SoundProfiles.CORPO.queda, world.rules)
			pq.db = float(pq.db) + 20.0 * log(fall / 4.0) / log(10.0) + 10.0 * log(maxf(mass, 1.0) / 70.0) / log(10.0)
			emit("queda", e.position, pq, e, {"material": _material(e.position), "velocidade": fall})
			_steps[e.uid] = 0.0
			continue
		if moved < 0.0005 or moved > 6.0:
			continue
		var acc := float(_steps.get(e.uid, 0.0)) + moved
		var spd := moved / maxf(_dt, 1e-4)
		if acc >= SoundProfiles.stride(e.height, spd):
			acc = 0.0
			var mat := _material(e.position)
			var pp := SoundProfiles.profile("passo", SoundProfiles.CORPO.passo, world.rules)
			pp.db = SoundProfiles.footstep_db(mass, spd, mat)
			pp.preset = "passo_" + mat
			emit("passo", e.position, pp, e, {"material": mat})
		_steps[e.uid] = acc


func _material(p: Vector3) -> String:
	var k := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
	if not _mat.has(k):
		if _mat.size() > 4096:
			_mat.clear()
		_mat[k] = world.ground_material(p.x, p.z)
	return _mat[k]


## A origem física mudou (ou o chão foi trocado): as células guardadas não valem mais.
func clear_cache() -> void:
	_mat.clear()

