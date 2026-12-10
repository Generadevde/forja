class_name CinemaDirector
extends RefCounted
## Direção de atores por comandos de alto nível (§145–146): cada clipe da trilha de ator vira,
## a cada passo, a MESMA intenção que o jogador ou a IA produziriam (ControlIntent). Nada de
## movimento paralelo: andar é andar, poder é o PowerVM, golpe é o CombatResolver.
##
## Canais (um dono por vez): "movimento" (posicionar, caminhar, correr, virar, saltar, aguardar),
## "poder" (usar poder, golpear) e "controle" (IA de combate assume tudo enquanto durar).
## Executa só para a frente: um clipe começa uma vez e termina uma vez (com resultado no registro).

const WALK_MS := 1.5
const CANAL := {"posicionar": "movimento", "caminhar_ate": "movimento", "correr_ate": "movimento", "virar_para": "movimento",
	"saltar": "movimento", "aguardar": "movimento", "voar_ate": "movimento", "usar_poder": "poder", "golpear": "poder",
	"ia_combate": "controle", "desaparecer": "visual", "expressao": "rosto", "pose": "pose",
	"pegar_item": "objeto", "soltar_item": "objeto", "entregar_item": "objeto"}

var pb: CinemaPlayback
var log: Array = []          # {t, ator, acao, evento: inicio|fim, resultado, detalhe}
var _st: Dictionary = {}     # clip id -> {inicio: bool, fim: bool, energia, massas, perto}


func _init(p: CinemaPlayback) -> void:
	pb = p


func reset() -> void:
	log.clear()
	_st.clear()


## Clipes de ator que tocam, agrupados por ator e canal: o de início mais recente vence.
func _active(t: float) -> Dictionary:
	var by := {}
	for tr in CinemaModel.audible_tracks(pb.scene):
		if str(tr.tipo) != "ator":
			continue
		for c in tr.get("clipes", []):
			if t < float(c.inicio) or t >= CinemaModel.clip_end(c):
				continue
			var aid := str(c.get("ator", ""))
			var ch := str(CANAL.get(str(c.get("acao", "")), "movimento"))
			if not by.has(aid):
				by[aid] = {}
			if not by[aid].has(ch) or float(c.inicio) >= float(by[aid][ch].inicio):
				by[aid][ch] = c
	return by


## Antes do passo [t0, t1): escreve as intenções. Depois do passo: fecha clipes que acabaram.
func before_step(t0: float, t1: float) -> void:
	var act := _active(t0)
	for aid in pb.actors:
		var e: EntityState = pb.actors[aid]
		if e == null or not e in pb.world.entities:
			continue
		var it := e.intent
		var chans: Dictionary = act.get(aid, {})
		e.memory.cinema_oculto = chans.has("visual")
		if chans.has("controle"):
			_begin(chans.controle, e, t0)
			e.controller = "ia"
			continue
		if e.controller == "ia":
			e.controller = "cinema"        # o diretor reassume: posição, energia e estados ficam
			it.channel_held = false
			it.app_held = false
		it.move = Vector2.ZERO
		it.move_basis_yaw = 0.0
		it.sprint = false
		it.jump_held = false
		it.app_held = false
		it.channel_held = false
		it.aim_dir = e.facing
		it.aim_point = Vector3.ZERO
		var face_to := Vector3.INF
		if chans.has("movimento"):
			face_to = _movement(chans.movimento, e, t0)
		if chans.has("objeto"):
			_object(chans.objeto, e, t0)
		if chans.has("poder"):
			var ft := _power(chans.poder, e, t0, t1)
			if ft != Vector3.INF:
				face_to = ft
		if face_to == Vector3.INF and not chans.has("movimento"):
			face_to = _listener_of(aid, t0)
		if face_to != Vector3.INF:
			_turn_to(e, face_to, t1 - t0)


func after_step(t0: float, t1: float) -> void:
	for tr in CinemaModel.audible_tracks(pb.scene):
		if str(tr.tipo) != "ator":
			continue
		for c in tr.get("clipes", []):
			var end := CinemaModel.clip_end(c)
			if end > t0 and end <= t1:
				_finish(c, end)


func _state(c: Dictionary) -> Dictionary:
	var k := str(c.get("id", ""))
	if not _st.has(k):
		_st[k] = {"inicio": false, "fim": false}
	return _st[k]


func _begin(c: Dictionary, e: EntityState, t: float) -> bool:
	var s := _state(c)
	if s.inicio:
		return false
	s.inicio = true
	s.energia = e.props.num("energia") if e.props.has("energia") else 0.0
	s.gasto = 0.0
	s.massas = pb.world.masses.size()
	s.golpes = int(e.memory.get("cinema_golpes", 0))
	log.append({"t": t, "ator": str(c.get("ator", "")), "acao": str(c.get("acao", "")), "evento": "inicio", "clipe": str(c.get("id", ""))})
	return true


func _finish(c: Dictionary, t: float) -> void:
	var s := _state(c)
	if s.fim or not s.inicio:
		return
	s.fim = true
	var aid := str(c.get("ator", ""))
	var e: EntityState = pb.actors.get(aid)
	var ok := true
	var why := ""
	match str(c.get("acao", "")):
		"caminhar_ate", "correr_ate":
			var tgt := _goal(c, e)
			var d := Vector2(tgt.x - e.position.x, tgt.z - e.position.z).length() if e != null else INF
			ok = d <= _stop_dist(c) + 0.35
			why = "chegou" if ok else "não chegou (faltaram %.1f m)" % d
		"usar_poder":
			var spent := float(s.get("gasto", 0.0))
			ok = e != null and spent > 0.01
			why = "manifestou (%.0f de energia)" % spent if ok else _power_failure(e, c)
		"posicionar":
			why = "posicionado"
		"pegar_item", "soltar_item", "entregar_item":
			var r := str(s.get("resultado", ""))
			ok = r.is_empty()
			why = "feito" if ok else r
		"voar_ate":
			var tgt2 := _goal(c, e) + Vector3.UP * float(c.get("altura", 3.0))
			var d2 := e.position.distance_to(tgt2) if e != null else INF
			ok = d2 <= _stop_dist(c) + 1.5
			why = "chegou voando" if ok else ("não voa" if e != null and not e.props.has(str(pb.world.rules.get("propriedade_voo", "voo"))) else "não chegou (faltaram %.1f m)" % d2)
		_:
			why = "feito"
	log.append({"t": t, "ator": aid, "acao": str(c.get("acao", "")), "evento": "fim", "resultado": "sucesso" if ok else "falha", "detalhe": why, "clipe": str(c.get("id", ""))})


func _power_failure(e: EntityState, c: Dictionary) -> String:
	if e == null:
		return "ator fora de cena"
	var p := e.power()
	if p == null:
		return "o personagem não tem poder"
	if pb.world.status.blocks(e, "poder"):
		return "um estado impede o poder"
	if e.props.has("energia") and e.props.num("energia") < 1.0:
		return "sem energia"
	return "o poder não respondeu (aplicação %d)" % int(c.get("aplicacao", 0))


func _goal(c: Dictionary, e: EntityState) -> Vector3:
	var aid := str(c.get("alvo_ator", ""))
	if not aid.is_empty() and pb.actors.has(aid) and pb.actors[aid] != null:
		return (pb.actors[aid] as EntityState).position
	var d: Variant = c.get("destino")
	if d is Array and (d as Array).size() >= 2:
		var arr: Array = d
		return Vector3(float(arr[0]), float(arr[1]) if arr.size() >= 3 else 0.0, float(arr[arr.size() - 1]))
	return e.position if e != null else Vector3.ZERO


func _stop_dist(c: Dictionary) -> float:
	if c.has("parar_a"):
		return float(c.parar_a)
	return 1.3 if not str(c.get("alvo_ator", "")).is_empty() else 0.4


func _movement(c: Dictionary, e: EntityState, t: float) -> Vector3:
	var started := _begin(c, e, t)
	var it := e.intent
	match str(c.get("acao", "")):
		"posicionar":
			if started:
				var p := CinemaTimeline.v3(c.get("pos"), e.position)
				p.y = pb.world.ground_at(p.x, p.z) + 0.02
				e.position = p
				e.velocity = Vector3.ZERO
				if c.has("frente_graus"):
					var a := deg_to_rad(float(c.frente_graus))
					e.facing = Vector3(-sin(a), 0.0, -cos(a))
				if e.body != null and is_instance_valid(e.body):
					(e.body as Node3D).global_position = e.position
			return Vector3.INF
		"caminhar_ate", "correr_ate":
			var g := _goal(c, e)
			var d := Vector3(g.x - e.position.x, 0.0, g.z - e.position.z)
			if d.length() > _stop_dist(c):
				var dir := d.normalized()
				var run := str(c.acao) == "correr_ate"
				var mag := 1.0 if run else clampf(WALK_MS / maxf(e.props.num("velocidade", 6.0), 0.1), 0.15, 1.0)
				mag *= float(c.get("velocidade", 1.0))
				it.move = Vector2(dir.x, -dir.z) * clampf(mag, 0.05, 1.0)
				it.aim_dir = dir
				return Vector3.INF            # andando, o corpo vira para onde anda
			return g if not str(c.get("alvo_ator", "")).is_empty() else Vector3.INF
		"virar_para":
			return _goal(c, e)
		"saltar":
			if started:
				it.jump_pressed = true
			it.jump_held = t - float(c.inicio) < 0.35
			return Vector3.INF
		"voar_ate":
			# Voo de verdade (a mesma capacidade do jogo): liga o voo, olha para o destino no ar e vai.
			if not e.props.has(str(pb.world.rules.get("propriedade_voo", "voo"))):
				return Vector3.INF
			if started and not e.flying:
				it.fly_toggle = true
			var g2 := _goal(c, e) + Vector3.UP * float(c.get("altura", 3.0))
			var d2 := g2 - e.position
			if d2.length() > _stop_dist(c):
				it.look_dir = d2.normalized()
				it.aim_dir = it.look_dir
				it.move = Vector2(0.0, clampf(d2.length() / 6.0, 0.25, 1.0))
				it.sprint = d2.length() > 60.0
			return Vector3.INF
	return Vector3.INF


## Objetos (§145): os mesmos atos do jogador, pelo ItemSystem — pegar o mais perto, soltar, entregar.
func _object(c: Dictionary, e: EntityState, t: float) -> void:
	if not _begin(c, e, t):
		return
	var s := _state(c)
	var items := pb.world.items
	match str(c.get("acao", "")):
		"pegar_item":
			var near_it := items.nearest_reachable(e)
			s.resultado = items.pick_up(e, near_it) if near_it != null else "nenhum objeto ao alcance"
		"soltar_item":
			var held := items.in_hand(e)
			s.resultado = items.drop(e, held) if held != null else "mãos vazias"
		"entregar_item":
			var held2 := items.in_hand(e)
			var aid := str(c.get("alvo_ator", ""))
			var to: EntityState = pb.actors.get(aid)
			if held2 == null:
				s.resultado = "mãos vazias"
			elif to == null:
				s.resultado = "ninguém para receber"
			else:
				s.resultado = items.give(e, held2, to)


func _power(c: Dictionary, e: EntityState, t0: float, t1: float) -> Vector3:
	var started := _begin(c, e, t0)
	var s := _state(c)
	# Energia gasta de verdade = soma das quedas a cada passo (a regeneração não esconde o gasto).
	var en := e.props.num("energia") if e.props.has("energia") else 0.0
	if s.has("ultima_energia") and en < float(s.ultima_energia):
		s.gasto = float(s.get("gasto", 0.0)) + float(s.ultima_energia) - en
	s.ultima_energia = en
	var it := e.intent
	var tgt := Vector3.INF
	var aid := str(c.get("alvo_ator", ""))
	if not aid.is_empty() and pb.actors.has(aid) and pb.actors[aid] != null:
		tgt = (pb.actors[aid] as EntityState).center()
	elif c.get("destino") is Array:
		tgt = CinemaTimeline.v3(c.destino, Vector3.INF)
	if tgt != Vector3.INF:
		var dir := (tgt - e.center()).normalized()
		it.aim_dir = dir
		it.aim_point = tgt
	match str(c.get("acao", "")):
		"usar_poder":
			var slot := int(c.get("aplicacao", 0))
			var hold := float(c.get("segurar", 0.4))
			it.app_slot = slot
			if started:
				it.app_pressed = true
			var rel := float(c.inicio) + hold
			if t0 < rel:
				it.app_held = true
			elif t0 >= rel and t0 - (t1 - t0) < rel:
				it.app_released = true
		"golpear":
			if started:
				it.primary_pressed = true
				e.memory.cinema_golpes = int(e.memory.get("cinema_golpes", 0)) + 1
	return tgt


## Quem fala sem ação de movimento olha para quem ouve (e quem ouve olha para quem fala).
func _listener_of(aid: String, t: float) -> Vector3:
	for c in CinemaTimeline.speaking_at(pb.scene, t):
		var other := ""
		if str(c.get("ator", "")) == aid:
			other = str(c.get("para", ""))
		elif str(c.get("para", "")) == aid:
			other = str(c.get("ator", ""))
		if not other.is_empty() and pb.actors.has(other) and pb.actors[other] != null:
			return (pb.actors[other] as EntityState).position
	return Vector3.INF


func _turn_to(e: EntityState, p: Vector3, dt: float) -> void:
	var want := Vector3(p.x - e.position.x, 0.0, p.z - e.position.z)
	if want.length_squared() < 0.0004:
		return
	want = want.normalized()
	var cur := Vector3(e.facing.x, 0.0, e.facing.z).normalized()
	var ang := cur.signed_angle_to(want, Vector3.UP)
	e.facing = cur.rotated(Vector3.UP, clampf(ang, -8.0 * dt, 8.0 * dt))
	e.intent.aim_dir = e.facing if e.intent.aim_point == Vector3.ZERO else e.intent.aim_dir
