class_name WorldEffects
extends RefCounted
## Fenômenos persistentes do mundo, todos genéricos e com dono:
##   campos (atrair, repelir, direcional, tempo), portais em pares, telecinese (segurar/arremessar),
##   impactos de corpos arremessados, investidas, invocações vinculadas e histórico para retorno no tempo.
## Limites técnicos (orçamentos) ficam aqui e são separados das regras narrativas.

const MAX_FIELDS := 32
const MAX_PORTAL_PAIRS := 8
const PORTAL_COOLDOWN := 0.35
const HISTORY_STEP := 0.1

var w: SimWorld
var fields: Array[Dictionary] = []
var portals: Array[Dictionary] = []
var pending_portal: Dictionary = {}     # dono uid -> extremidade aberta
var holds: Dictionary = {}              # alvo uid -> {dono, distancia}
var _uid := 0
var _hist_t := 0.0


func _init(world: SimWorld) -> void:
	w = world


func _next() -> int:
	_uid += 1
	return _uid


# ------------------------------------------------------------------ campos

func create_field(owner: EntityState, power: PowerInstance, center: Vector3, raio: float, forca: float, duracao: float, opts: Dictionary) -> int:
	if fields.size() >= MAX_FIELDS:
		fields.pop_front()
	var f := {
		"uid": _next(), "dono": owner, "poder": power, "centro": center, "raio": clampf(raio, 0.5, 200.0), "forca": forca,
		"restante": duracao, "modo": str(opts.get("modo", "atrair")), "filtro": str(opts.get("filtro", "outros")),
		"afeta_massas": bool(opts.get("afeta_massas", true)), "seguir": str(opts.get("seguir", "")),
		"direcao": opts.get("direcao", Vector3.DOWN), "escala_tempo": float(opts.get("escala_tempo", 0.4)),
		"estado": str(opts.get("estado", "")), "estado_t": 0.0,
		"cor": power.color() if power != null else Color(0.6, 0.4, 1.0),
	}
	fields.append(f)
	w.bus.fx.emit("campo", center, f.raio, f.cor, {"campo": f.uid, "modo": f.modo})
	w.bus.record("poder", owner.nome, "%s criou um campo (%s, raio %.1f m)" % [owner.nome, f.modo, f.raio], {})
	return f.uid


func remove_fields_of(owner: EntityState) -> int:
	var kept: Array[Dictionary] = []
	var n := 0
	for f in fields:
		if f.dono == owner:
			n += 1
			w.bus.fx.emit("campo_fim", f.centro, f.raio, f.cor, {"campo": f.uid})
		else:
			kept.append(f)
	fields = kept
	return n


func _affects(f: Dictionary, e: EntityState) -> bool:
	var owner: EntityState = f.dono
	match str(f.filtro):
		"outros": return e != owner
		"inimigos": return owner == null or w.hostile(e.team, owner.team)
		"aliados": return owner != null and w.allied(e.team, owner.team)
		"proprio": return e == owner
	return true


func entity_time_scale(e: EntityState) -> float:
	var s := e.props.num("escala_tempo", 1.0) if e.props.has("escala_tempo") else 1.0
	for f in fields:
		if f.modo == "tempo" and _affects(f, e) and e.center().distance_to(f.centro) <= float(f.raio):
			s *= float(f.escala_tempo)
	return clampf(s, 0.02, 8.0)


func mass_time_scale(m: EnergyMass) -> float:
	var s := 1.0
	for f in fields:
		if f.modo == "tempo" and f.afeta_massas and m.owner != f.dono and m.position.distance_to(f.centro) <= float(f.raio):
			s *= float(f.escala_tempo)
	return clampf(s, 0.02, 8.0)


func apply_entity_forces(e: EntityState, dt: float) -> void:
	for f in fields:
		if f.modo == "tempo" or f.modo == "estado" or not _affects(f, e):
			continue
		var to: Vector3 = f.centro - e.center()
		var d := to.length()
		if d > float(f.raio):
			continue
		var fall := clampf(1.0 - d / float(f.raio), 0.15, 1.0)
		var mass := maxf(0.1, e.props.num("massa", 1.0)) if e.props.has("massa") else 1.0
		var acc := Vector3.ZERO
		match str(f.modo):
			"atrair": acc = to.normalized() * float(f.forca) * fall if d > 0.3 else -e.velocity * 4.0
			"repelir": acc = -to.normalized() * float(f.forca) * fall if d > 0.05 else Vector3.UP * float(f.forca)
			"direcional": acc = (f.direcao as Vector3).normalized() * float(f.forca)
		e.velocity += acc / mass * dt
		if acc.y > 1.0:
			e.on_ground = false


func apply_mass_forces(m: EnergyMass, dt: float) -> void:
	for f in fields:
		if f.modo == "tempo" or f.modo == "estado" or not f.afeta_massas or m.owner == f.dono:
			continue
		var to: Vector3 = f.centro - m.position
		var d := to.length()
		if d > float(f.raio) or d < 0.05:
			continue
		var fall := clampf(1.0 - d / float(f.raio), 0.15, 1.0)
		match str(f.modo):
			"atrair": m.velocity += to.normalized() * float(f.forca) * fall * dt * 1.5
			"repelir": m.velocity -= to.normalized() * float(f.forca) * fall * dt * 1.5
			"direcional": m.velocity += (f.direcao as Vector3).normalized() * float(f.forca) * dt


# ------------------------------------------------------------------ portais

## Origem flutuante: campos, portais e extremidades pendentes vão junto (SimWorld.rebase).
func rebase(t: Transform3D) -> void:
	for f in fields:
		if f.get("centro") is Vector3:
			f.centro = t * (f.centro as Vector3)
		if f.get("direcao") is Vector3:
			f.direcao = t.basis * (f.direcao as Vector3)
	for p in portals:
		for side in ["a", "b"]:
			var end: Dictionary = p[side]
			end.pos = t * (end.pos as Vector3)
			end.n = (t.basis * (end.n as Vector3)).normalized()
	for k in pending_portal:
		var end2: Dictionary = pending_portal[k]
		end2.pos = t * (end2.pos as Vector3)
		end2.n = (t.basis * (end2.n as Vector3)).normalized()


func open_portal(owner: EntityState, pos: Vector3, normal: Vector3, raio: float, duracao: float) -> bool:
	var n := Vector3(normal.x, 0.0, normal.z)
	n = n.normalized() if n.length_squared() > 0.001 else Vector3.FORWARD
	var end := {"pos": Vector3(pos.x, maxf(pos.y, raio + 0.05), pos.z), "n": n, "raio": raio}
	w.bus.fx.emit("portal", end.pos, raio, Color(0.5, 0.35, 1.0), {"normal": n})
	var key := owner.uid
	if pending_portal.has(key):
		var a: Dictionary = pending_portal[key]
		pending_portal.erase(key)
		var pair_count := 0
		for p in portals:
			if p.dono == owner:
				pair_count += 1
		if pair_count >= MAX_PORTAL_PAIRS:
			for i in portals.size():
				if portals[i].dono == owner:
					portals.remove_at(i)
					break
		portals.append({"uid": _next(), "dono": owner, "a": a, "b": end, "restante": duracao, "cd": {}})
		w.bus.record("poder", owner.nome, "%s ligou dois portais" % owner.nome, {})
		return true
	pending_portal[key] = end
	return false


func close_portals_of(owner: EntityState) -> int:
	var kept: Array[Dictionary] = []
	var n := 0
	for p in portals:
		if p.dono == owner:
			n += 1
		else:
			kept.append(p)
	portals = kept
	pending_portal.erase(owner.uid)
	return n


## Travessia: de frente para trás do disco A sai pela frente de B (e vice-versa).
func try_portal(key: String, p0: Vector3, p1: Vector3, vel: Vector3) -> Dictionary:
	for pr in portals:
		if pr.cd.get(key, 0.0) > w.clock.time:
			continue
		for pair in [[pr.a, pr.b], [pr.b, pr.a]]:
			var a: Dictionary = pair[0]
			var b: Dictionary = pair[1]
			var n: Vector3 = a.n
			var a_pos: Vector3 = a.pos
			var d0 := (p0 - a_pos).dot(n)
			var d1 := (p1 - a_pos).dot(n)
			if d0 < 0.0 or d1 >= 0.0:
				continue
			var t := d0 / (d0 - d1)
			var hit := p0.lerp(p1, t)
			if hit.distance_to(a_pos) > float(a.raio):
				continue
			var ba := _frame(n)
			var bb := _frame(b.n)
			var lp: Vector3 = ba.inverse() * (hit - a_pos)
			var lv: Vector3 = ba.inverse() * vel
			var out_p: Vector3 = b.pos + bb * Vector3(-lp.x, lp.y, 0.45)
			var out_v: Vector3 = bb * Vector3(-lv.x, lv.y, -lv.z)
			pr.cd[key] = w.clock.time + PORTAL_COOLDOWN
			w.bus.fx.emit("portal_travessia", out_p, 1.0, Color(0.6, 0.45, 1.0), {})
			return {"ok": true, "pos": out_p, "vel": out_v}
	return {"ok": false}


func _frame(n: Vector3) -> Basis:
	var z := n.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Basis(x, y, z)


# ------------------------------------------------------------------ telecinese e arremesso

func grab(owner: EntityState, target: EntityState, distancia: float) -> void:
	holds[target.uid] = {"dono": owner, "distancia": distancia}
	target.held_by_uid = owner.uid
	w.bus.fx.emit("agarrar", target.center(), 1.0, owner.power().color() if owner.power() else Color.WHITE, {"alvo": target.uid, "dono": owner.uid})


func release(target: EntityState) -> void:
	holds.erase(target.uid)
	target.held_by_uid = 0
	target.memory.erase("suspenso")


func held_by(owner: EntityState) -> Array:
	var out := []
	for uid in holds:
		if holds[uid].dono == owner:
			var t := w.find(int(uid))
			if t != null:
				out.append(t)
	return out


## aim_point (opcional): cada corpo segue do lugar onde está até o ponto mirado,
## e não paralelo à mira (o objeto sustentado fica à frente, não na mão).
func throw_held(owner: EntityState, dir: Vector3, speed: float, coef: float, aim_point: Variant = null) -> int:
	var n := 0
	for t in held_by(owner):
		release(t)
		var mass := maxf(0.2, t.props.num("massa", 1.0)) if t.props.has("massa") else 1.0
		var d := dir
		if aim_point is Vector3 and (aim_point as Vector3).distance_to(t.center()) > 0.5:
			d = (aim_point as Vector3) - t.center()
		t.velocity = d.normalized() * speed / sqrt(mass)
		t.on_ground = false
		t.thrown = {"por": owner.uid, "coef": coef, "t": 2.0, "hit": {}}
		t.memory["vel_anterior"] = t.velocity.length()
		n += 1
	return n


func _tick_holds() -> void:
	for uid in holds.keys():
		var h: Dictionary = holds[uid]
		var t := w.find(int(uid))
		var owner: EntityState = h.dono
		if t == null or t.state == "morto" or owner == null or not owner.is_active():
			if t != null:
				release(t)
			else:
				holds.erase(uid)
			continue
		var point := owner.socket("peito") + owner.aim_dir.normalized() * float(h.distancia)
		point.y = maxf(point.y, t.height * 0.5 + 0.3)
		var desired := (point - t.center()) * 9.0
		t.velocity = t.velocity.lerp(desired.limit_length(28.0), 0.4)
		t.memory["suspenso"] = true
		t.on_ground = false


func _tick_thrown(e: EntityState, dt: float) -> void:
	if e.thrown.is_empty():
		return
	e.thrown.t = float(e.thrown.t) - dt
	var speed := e.velocity.length()
	var prev := float(e.memory.get("vel_anterior", speed))
	var mass := maxf(0.2, e.props.num("massa", 1.0)) if e.props.has("massa") else 1.0
	var thrower := w.find(int(e.thrown.por))
	if speed > 5.0:
		for o in w.select_sphere(e.center(), e.radius + 1.2, "outros", e):
			if o.uid == int(e.thrown.por) or e.thrown.hit.has(o.uid):
				continue
			e.thrown.hit[o.uid] = true
			var dmg := mass * speed * float(e.thrown.coef)
			w.combat.damage(o, dmg, thrower, "impacto", "arremesso")
			w.combat.damage(e, dmg * 0.4, thrower, "impacto", "arremesso")
			w.combat.push(o, e.velocity.normalized() * mass * speed * 0.5)
			w.bus.fx.emit("impacto", o.center(), 1.6, Color(1, 0.9, 0.7), {})
	# Parada brusca (parede, chão) machuca o próprio corpo arremessado.
	if prev > 10.0 and speed < prev * 0.3:
		w.combat.damage(e, mass * prev * float(e.thrown.coef) * 0.5, thrower, "impacto", "colisao")
		w.bus.fx.emit("impacto", e.center(), 1.4, Color(0.9, 0.85, 0.8), {"chao": true})
		e.thrown = {}
	elif float(e.thrown.get("t", 0.0)) <= 0.0:
		e.thrown = {}
	e.memory["vel_anterior"] = speed


# ------------------------------------------------------------------ investida

func start_charge(e: EntityState, dir: Vector3, speed: float, dist: float, dano: float, empurrao: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d.length_squared() < 0.01:
		d = e.facing
	e.charge = {"dir": d, "vel": speed, "t": clampf(dist / maxf(speed, 1.0), 0.05, 3.0), "dano": dano, "empurrao": empurrao, "hit": {}}
	w.bus.fx.emit("dash", e.center(), 1.6, e.power().color() if e.power() else Color.WHITE, {"dono": e.uid})


func _tick_charge(e: EntityState, dt: float) -> void:
	if e.charge.is_empty():
		return
	e.charge.t = float(e.charge.t) - dt
	# Varredura contínua do trajeto do corpo (não atravessa ninguém em alta velocidade).
	for o in w.entities:
		if o == e or o.state == "morto" or e.charge.hit.has(o.uid):
			continue
		var cap: Array = o.capsule()
		var r := Sweep.closest_segments(e.prev_position + Vector3.UP * e.height * 0.5, e.position + Vector3.UP * e.height * 0.5, cap[0], cap[1])
		if float(r.dist) <= e.radius + float(cap[2]) + 0.2:
			e.charge.hit[o.uid] = true
			w.combat.damage(o, float(e.charge.dano), e, "impacto", "investida")
			w.combat.push(o, (e.charge.dir + Vector3.UP * 0.3) * float(e.charge.empurrao))
			w.bus.fx.emit("golpe", o.center(), 2.0, e.power().color() if e.power() else Color.WHITE, {"dono": e.uid})
			w.clock.hitstop(0.05)
	if float(e.charge.t) <= 0.0:
		e.charge = {}


# ------------------------------------------------------------------ invocações e histórico

func summons_of(owner: EntityState) -> Array:
	var out := []
	for e in w.entities:
		if e.summoner_uid == owner.uid and e.state != "morto":
			out.append(e)
	return out


func dismiss(e: EntityState, explode: bool, potencia: float) -> void:
	if explode:
		var owner := w.find(e.summoner_uid)
		var R := 2.5 + e.height
		for t in w.select_sphere(e.center(), R, "todos", e):
			if owner != null and w.allied(t.team, owner.team):
				continue
			w.combat.damage(t, potencia, owner, "explosao", "invocacao")
			w.combat.push(t, (t.center() - e.center()).normalized() * potencia * 0.2)
		w.bus.fx.emit("explosao", e.center(), R, Color(0.7, 0.4, 1.0), {"chao": true})
	else:
		w.bus.fx.emit("dissipar", e.center(), 1.5, Color(0.7, 0.5, 1.0), {})
	w.bus.record("invocacao", e.nome, "%s foi dispensado" % e.nome, {})
	w.remove_entity(e)


func _tick_summons(dt: float) -> void:
	for e in w.entities.duplicate():
		if e.summoner_uid == 0:
			continue
		var owner := w.find(e.summoner_uid)
		if e.summon_timer > 0.0:
			e.summon_timer -= dt
		if owner == null or not owner.is_active() or (e.summon_timer <= 0.0 and e.summon_timer > -0.5) or e.state != "ativo":
			dismiss(e, false, 0.0)


func _tick_history(dt: float) -> void:
	_hist_t += dt
	if _hist_t < HISTORY_STEP:
		return
	_hist_t = 0.0
	for e in w.entities:
		var keep := float(e.memory.get("historico_s", 0.0))
		if keep <= 0.0:
			continue
		var snap := {"t": w.clock.time, "pos": e.position, "vel": e.velocity, "props": {}}
		for k in e.props.keys():
			var d: Dictionary = e.props.get_def(k)
			if d.has("max_de") or d.get("barra", false):
				snap.props[k] = e.props.base[k]
		e.history.append(snap)
		while not e.history.is_empty() and w.clock.time - float(e.history[0].t) > keep + 0.2:
			e.history.pop_front()


func rewind(e: EntityState, seconds: float) -> bool:
	if e.history.is_empty():
		return false
	var target_t := w.clock.time - seconds
	var best: Dictionary = e.history[0]
	for s in e.history:
		if float(s.t) <= target_t:
			best = s
	e.position = best.pos
	e.velocity = Vector3.ZERO
	for k in best.props:
		if e.props.has(k):
			e.props.set_base(k, best.props[k])
	if e.body != null and is_instance_valid(e.body):
		(e.body as Node3D).global_position = e.position
	e.history.clear()
	w.bus.fx.emit("retorno", e.center(), 1.2, Color(0.5, 0.9, 1.0), {"dono": e.uid})
	w.bus.record("poder", e.nome, "%s voltou %.1f s no tempo" % [e.nome, seconds], {})
	return true


# ------------------------------------------------------------------ tick

func tick_before_motion(_dt: float) -> void:
	_tick_holds()


func tick_after_motion(dt: float) -> void:
	for e in w.entities:
		var key := "e%d" % e.uid
		var r := try_portal(key, e.prev_position + Vector3.UP * 0.9, e.position + Vector3.UP * 0.9, e.velocity)
		if r.ok:
			e.position = (r.pos as Vector3) - Vector3.UP * 0.9
			e.velocity = r.vel
			if e.body != null and is_instance_valid(e.body):
				(e.body as Node3D).global_position = e.position
		_tick_thrown(e, dt)
		_tick_charge(e, dt)
	for f in fields:
		f.restante = float(f.restante) - dt
		if f.modo == "estado" and not str(f.estado).is_empty():
			f.estado_t = float(f.estado_t) + dt
			if f.estado_t >= 0.5:
				f.estado_t = 0.0
				for e in w.entities:
					if _affects(f, e) and e.center().distance_to(f.centro) <= float(f.raio) + e.radius:
						w.status.apply(e, str(f.estado), 1.2, 1.0, f.dono)
		var s := str(f.seguir)
		if s == "conjurador" and f.dono != null:
			f.centro = (f.dono as EntityState).center()
	var kept: Array[Dictionary] = []
	for f in fields:
		if float(f.restante) > 0.0:
			kept.append(f)
		else:
			w.bus.fx.emit("campo_fim", f.centro, f.raio, f.cor, {"campo": f.uid})
	fields = kept
	var kp: Array[Dictionary] = []
	for p in portals:
		p.restante = float(p.restante) - dt
		if float(p.restante) > 0.0:
			kp.append(p)
	portals = kp
	_tick_summons(dt)
	_tick_history(dt)


func clear() -> void:
	fields.clear()
	portals.clear()
	pending_portal.clear()
	holds.clear()
