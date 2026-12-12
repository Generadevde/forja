class_name BeamSystem
extends RefCounted
## Feixes contínuos e confrontos prolongados entre feixes (Anexo VII, §230). Lógica pura,
## passo fixo; a apresentação (VfxRuntime) só lê `list`.
##
## A cada passo: cada feixe paga a energia do passo (fluxo × dt) da reserva do poder; acha o
## que está à frente (chão, cenário, muralha, entidade); feixes de lados opostos que se
## encontram frente a frente abrem um CONFRONTO. No confronto, o ponto de encontro anda para o
## lado mais fraco conforme a pressão de cada um (energia por segundo × densidade × (0,5 +
## estabilidade) + aliados que somam o feixe ao seu), a energia presa ali vira carga e o quase
## empate acumula instabilidade. Termina por:
##   superioridade (o ponto chega a um dos lados: a carga explode nele), exaustão (a reserva
##   acaba), perda de concentração (atordoado, incapacitado, poder bloqueado), soltou,
##   falha de estabilidade (ruptura: explosão no ponto e os dois feixes cortados por um
##   instante), desvio (alguém virou o feixe), ou por REGRA (do poder ou do universo: anular,
##   absorver, refletir, desviar, fundir, amplificar, dissipar).
## Terceiros interferem: projéteis que passam pelo ponto somam ao lado do dono (reforço) ou
## desestabilizam (interferência externa); um feixe aliado que mira o ponto soma pressão.
## Consequências configuráveis: onda de choque e cratera (`crateras` no poder ou nas regras).

const CLASH_RADIUS := 0.9
const DAMAGE_PERIOD := 0.1        # o dano contínuo é aplicado a 10 Hz (menos eventos e números)
const MAX_LOG := 48

var w: SimWorld
var list: Array[PowerBeam] = []
var clashes: Array[BeamClash] = []
var log: Array = []
var _ignored_pairs: Dictionary = {}   # "uidA:uidB" -> motivo (atravessar, registrado uma vez)
var _acc: Dictionary = {}             # uid do feixe -> {t, alvos: {uid: energia}}


func _init(p_world: SimWorld) -> void:
	w = p_world


# ------------------------------------------------------------------ criar / renovar

## Cria ou renova o feixe deste poder+verbo. `p`: fluxo, alcance, largura, dano, empurrao,
## tipo_dano, duracao (tempo de vida sem renovar), socket, direcao (Vector3 ou null = mira).
func sustain(power: PowerInstance, owner: EntityState, verb: String, p: Dictionary) -> PowerBeam:
	var b: PowerBeam = null
	for x in list:
		if x.alive and x.power == power and x.verb == verb:
			b = x
			break
	var fresh := b == null
	if fresh:
		b = PowerBeam.new()
		b.uid = w.next_uid()
		b.owner = owner
		b.power = power
		b.verb = verb
		b.color = power.color()
		list.append(b)
	b.flux = maxf(0.0, float(p.get("fluxo", 40.0)))
	b.reach = clampf(float(p.get("alcance", 30.0)), 1.0, 400.0)
	b.width = clampf(float(p.get("largura", 0.35)), 0.05, 6.0)
	b.damage_mult = maxf(0.0, float(p.get("dano", 1.0)))
	b.push = float(p.get("empurrao", 0.0))
	b.damage_type = str(p.get("tipo_dano", ""))
	b.socket = str(p.get("socket", "mao_d"))
	b.ttl = maxf(b.ttl, float(p.get("duracao", 0.15)))
	var d: Variant = p.get("direcao", null)
	b.follow_aim = d == null
	if d is Vector3 and (d as Vector3).length_squared() > 0.0001:
		b.dir = (d as Vector3).normalized()
	elif b.follow_aim:
		b.dir = _aim(owner)
	b.origin = owner.socket(b.socket) + b.dir * 0.35
	if fresh:
		b.end = b.origin
		w.bus.fx.emit("feixe_inicio", b.origin, b.width, b.color, {"feixe": b.uid, "dono": owner.uid})
		w.bus.record("poder", owner.nome, "%s disparou um feixe (%s/s)" % [owner.nome, PropertySet.fmt(b.flux)], {})
	return b


func beams_of(power: PowerInstance) -> Array[PowerBeam]:
	var out: Array[PowerBeam] = []
	for b in list:
		if b.alive and b.power == power:
			out.append(b)
	return out


func stop(b: PowerBeam, reason: String) -> void:
	if b == null or not b.alive:
		return
	b.alive = false
	b.end_reason = reason
	b.path.clear()
	_flush(b, true)
	w.bus.fx.emit("feixe_fim", b.end, b.width, b.color, {"feixe": b.uid, "motivo": reason})


func clear() -> void:
	list.clear()
	clashes.clear()
	_acc.clear()
	_ignored_pairs.clear()


# ------------------------------------------------------------------ passo

func tick(dt: float) -> void:
	if list.is_empty() or dt <= 0.0:
		return
	for b in list.duplicate():
		_prepare(b, dt)
	for c in clashes:
		c.bonus_a = 0.0
		c.bonus_b = 0.0
	_joins(dt)
	for c in clashes.duplicate():
		_update_clash(c, dt)
	_new_clashes()
	for b in list:
		_apply(b, dt)
		if b.alive:
			_flush(b, false, dt)
	var kept: Array[PowerBeam] = []
	for b in list:
		if b.alive:
			kept.append(b)
		else:
			_acc.erase(b.uid)
	list = kept


func _aim(o: EntityState) -> Vector3:
	return o.aim_dir.normalized() if o.aim_dir.length_squared() > 0.0001 else o.facing


func _prepare(b: PowerBeam, dt: float) -> void:
	if not b.alive:
		return
	b.age += dt
	b.ttl -= dt
	b.cut_at = null
	b.redirect = {}
	b.reflected_to = null
	b.joined = null
	b.hit_uid = 0
	b.hit_kind = ""
	var o := b.owner
	if o == null or not o.is_active() or w.status.blocks(o, "poder"):
		stop(b, "perda de concentração")
		return
	if b.ttl <= 0.0:
		stop(b, "soltou")
		return
	if b.follow_aim:
		b.dir = _aim(o)
	b.origin = o.socket(b.socket) + b.dir * 0.35
	if b.pause > 0.0:
		b.pause -= dt
		b.paid = 0.0
		b.end = b.origin
		b.raw = {"pos": b.origin, "tipo": "pausa"}
		return
	var rp := b.power.reserve_props(o)
	var key := b.power.reserve_key()
	var need := b.flux * dt
	var have := rp.num(key) if rp.has(key) else 0.0
	var take := clampf(have, 0.0, need)
	if need > 0.0 and take < need * 0.2:
		stop(b, "exaustão")
		return
	rp.add_base(key, -take)
	b.paid = take / dt
	b.raw = trace(b.origin, b.dir, b.reach, b.width * 0.5, o, _info(b))
	b.end = b.raw.pos


func _info(b: PowerBeam) -> Dictionary:
	var info := b.traits()
	info.tipo_dano = b.damage_type if not b.damage_type.is_empty() else str(b.power.def.get("tipo_dano", "energia"))
	return info


## Intangível para este feixe (defesa "atravessar" no domínio dele): o feixe segue reto.
func _passes(e: EntityState, info: Dictionary, src: EntityState) -> bool:
	if info.is_empty() or DefenseRules.of(e).is_empty():
		return false
	for d in DefenseRules.applicable(e, info, src, w.rules).defesas:
		if str(d.get("efeito", "")) == "atravessar":
			return true
	return false


## O que o feixe encontra primeiro: chão, cenário, muralha (massa que bloqueia) ou entidade.
func trace(from: Vector3, dir: Vector3, reach: float, r: float, ignore: EntityState, info: Dictionary = {}) -> Dictionary:
	var to := from + dir * reach
	var best_t := 2.0
	var best := {"tipo": "nada"}
	var tg := w.ground_hit(from, to, 0.0)
	if tg >= 0.0 and tg < best_t:
		best_t = tg
		best = {"tipo": "cenario", "chao": true}
	for s in w.statics_on_segment(from, to, r):
		var ts := Sweep.vs_aabb(from, to, r, s.aabb) if s.tipo == "caixa" else Sweep.vs_cylinder(from, to, r, s.base, s.raio, s.altura)
		if ts >= 0.0 and ts < best_t:
			best_t = ts
			best = {"tipo": "cenario"}
	for o in w.masses:
		if o.removed or not o.blocks() or (ignore != null and o.owner == ignore):
			continue
		var basis := Basis.looking_at(o.orient if o.orient.length_squared() > 0.01 else Vector3.FORWARD, Vector3.UP)
		var tw := Sweep.vs_obb(from, to, r, o.position, basis, w.wall_half(o))
		if tw >= 0.0 and tw < best_t:
			best_t = tw
			best = {"tipo": "muralha", "massa": o}
	var mid := (from + to) * 0.5
	for e in w.spatial.query(mid, reach * 0.5 + r + 3.0):
		if e == ignore or e.state == "morto":
			continue
		var cap: Array = e.capsule()
		var te := Sweep.vs_capsule(from, to, r, cap[0], cap[1], cap[2])
		if te >= 0.0 and te < best_t and not _passes(e, info, ignore):
			best_t = te
			best = {"tipo": "entidade", "entidade": e}
	best.pos = from.lerp(to, minf(best_t, 1.0))
	return best


# ------------------------------------------------------------------ confrontos

## Feixes que não estão num confronto mas passam pelo ponto de um: aliados somam pressão;
## estranhos desestabilizam. Os dois casos terminam ali.
func _joins(dt: float) -> void:
	if clashes.is_empty():
		return
	for h in list:
		if not h.alive or h.pause > 0.0 or h.clash != null:
			continue
		for c in clashes:
			if c.mode != "empurrar" or h == c.a or h == c.b:
				continue
			var q := Geometry3D.get_closest_point_to_segment(c.point, h.origin, h.end)
			if q.distance_to(c.point) > CLASH_RADIUS + h.width * 0.5:
				continue
			var ph := PowerInteraction.pressure(h.traits())
			h.joined = c
			if h.owner == c.a.owner or w.allied(h.owner.team, c.a.owner.team):
				c.bonus_a += ph
				_note(c, "%s reforçou %s" % [h.name_str(), c.a.name_str()])
			elif h.owner == c.b.owner or w.allied(h.owner.team, c.b.owner.team):
				c.bonus_b += ph
				_note(c, "%s reforçou %s" % [h.name_str(), c.b.name_str()])
			else:
				c.instab += ph / maxf(c.pa + c.pb, 1.0) * dt * 2.0
				_note(c, "interferência externa: %s" % h.name_str())
			break


func _note(c: BeamClash, s: String) -> void:
	if c.events.is_empty() or c.events[-1] != s:
		c.events.append(s)
		w.bus.record("poder", "confronto", s, {})
	while c.events.size() > 12:
		c.events.pop_front()


func _new_clashes() -> void:
	var free: Array[PowerBeam] = []
	for b in list:
		if b.alive and b.pause <= 0.0 and b.clash == null and b.joined == null and b.paid > 0.0:
			free.append(b)
	for i in free.size():
		var a := free[i]
		if a.clash != null:
			continue
		for j in range(i + 1, free.size()):
			var b := free[j]
			if b.clash != null or a.clash != null:
				continue
			if a.owner == b.owner or w.allied(a.owner.team, b.owner.team):
				continue
			if a.dir.dot(b.dir) > -0.5:
				continue          # só frente a frente; feixes que se cruzam de lado não se empurram
			var cp := Geometry3D.get_closest_points_between_segments(a.origin, a.end, b.origin, b.end)
			if (cp[0] as Vector3).distance_to(cp[1]) > (a.width + b.width) * 0.5 + 0.25:
				continue
			# Ponto inicial: o meio do trecho em que os dois feixes se sobrepõem no eixo entre os
			# dois lados (disparos simultâneos se encontram no meio; um feixe curto, no alcance dele).
			var point: Vector3 = ((cp[0] as Vector3) + (cp[1] as Vector3)) * 0.5
			var axis := b.origin - a.origin
			var L := axis.length()
			if L > 0.01:
				axis /= L
				var la := (a.end - a.origin).dot(axis)
				var lb := (b.end - b.origin).dot(-axis)
				var lo := maxf(0.0, L - lb)
				var hi := minf(L, la)
				if hi > lo:
					point = a.origin + axis * (lo + hi) * 0.5
			var ta := a.traits()
			var tb := b.traits()
			var rule := w.interactions.rule_between(a.power.def, ta, b.power.def, tb)
			var res := str(rule.get("regra", {}).get("resultado", "")) if not rule.is_empty() else ""
			if res == "atravessar":
				var key := "%d:%d" % [mini(a.uid, b.uid), maxi(a.uid, b.uid)]
				if not _ignored_pairs.has(key):
					_ignored_pairs[key] = true
					_log({"resultado": "atravessar", "vencedor": "", "motivo": "%s: %s e %s se atravessam" % [rule.fonte, a.name_str(), b.name_str()]}, point)
				continue
			var c := BeamClash.new()
			c.a = a
			c.b = b
			c.point = point
			if not rule.is_empty():
				c.mode = "regra"
				c.rule = rule
			a.clash = c
			b.clash = c
			clashes.append(c)
			w.bus.fx.emit("confronto_inicio", point, (a.width + b.width), a.color.lerp(b.color, 0.5), {"a": a.uid, "b": b.uid})
			var why := "%s × %s" % [a.name_str(), b.name_str()]
			if c.mode == "regra":
				why += " (%s: %s)" % [rule.fonte, res]
			w.bus.record("poder", a.owner.nome, "Confronto de feixes: " + why, {})


func _update_clash(c: BeamClash, dt: float) -> void:
	var a := c.a
	var b := c.b
	c.age += dt
	for x in [a, b]:
		var bx: PowerBeam = x
		if not bx.alive or bx.pause > 0.0:
			var other := c.other(bx)
			var why := bx.end_reason if not bx.end_reason.is_empty() else "interrupção"
			_finish(c, why, other if other.alive else null, c.point, c.carga * 0.5,
				"%s parou (%s); %s segue" % [bx.name_str(), why, other.name_str()])
			return
	if a.dir.dot(b.dir) > -0.2:
		_finish(c, "desvio", null, c.point, c.carga * 0.25, "os feixes deixaram de estar frente a frente")
		return
	if c.mode == "regra":
		_rule_tick(c, dt)
		return
	var axis := b.origin - a.origin
	var L := axis.length()
	if L < 1.0:
		_finish(c, "contato", null, c.point, c.carga, "os dois lados se encontraram corpo a corpo")
		return
	axis /= L
	var ta := a.traits()
	var tb := b.traits()
	c.pa = PowerInteraction.pressure(ta) + c.bonus_a
	c.pb = PowerInteraction.pressure(tb) + c.bonus_b
	var tot := maxf(c.pa + c.pb, 0.001)
	var speed := float(w.rules.get("feixe_velocidade_confronto", 5.0))
	var s := clampf((c.point - a.origin).dot(axis), 0.0, L)
	s += speed * (c.pa - c.pb) / tot * dt
	s += _mass_interference(c, axis, dt)
	c.point = a.origin + axis * clampf(s, 0.0, L)
	c.carga += (a.paid + b.paid) * dt * 0.5
	var est := minf(float(ta.estabilidade), float(tb.estabilidade))
	var tie := 1.0 - absf(c.pa - c.pb) / tot
	c.instab += dt * (1.0 - est) * tie * 0.5
	var lim := float(w.rules.get("feixe_limite_instabilidade", 2.0))
	if s <= 1.0:
		_overpower(c, b, a)
	elif s >= L - 1.0:
		_overpower(c, a, b)
	elif c.instab >= lim:
		var src := a if c.pa >= c.pb else b
		_finish(c, "falha de estabilidade", null, c.point, c.carga, "o confronto ficou instável e rompeu (instabilidade %.1f; estabilidades %.2f/%.2f)" % [c.instab, ta.estabilidade, tb.estabilidade], src)
		var pause := float(w.rules.get("feixe_pausa_ruptura", 0.6))
		a.pause = pause
		b.pause = pause


## Projéteis que passam pelo ponto de encontro: do lado de A ou B empurram (reforço); de
## terceiros, desestabilizam. A energia deles fica presa na carga.
func _mass_interference(c: BeamClash, axis: Vector3, dt: float) -> float:
	var shift := 0.0
	for m in w.masses:
		if m.removed or m.state != "projetil" or m.owner == null:
			continue
		var reach := CLASH_RADIUS + m.radius() + m.velocity.length() * dt
		if m.position.distance_to(c.point) > reach:
			continue
		var tot := maxf(c.pa + c.pb, 1.0)
		var k := m.amount * float(PowerInteraction.traits(m).densidade) / tot * 2.0
		if m.owner == c.a.owner or w.allied(m.owner.team, c.a.owner.team):
			shift += k
			_note(c, "reforço: %s jogou %s no confronto" % [m.owner.nome, PropertySet.fmt(m.amount)])
		elif m.owner == c.b.owner or w.allied(m.owner.team, c.b.owner.team):
			shift -= k
			_note(c, "reforço: %s jogou %s no confronto" % [m.owner.nome, PropertySet.fmt(m.amount)])
		else:
			c.instab += m.amount / tot
			_note(c, "interferência externa: %s acertou o ponto do confronto" % m.owner.nome)
		c.carga += m.amount
		w.remove_mass(m, "presa no confronto")
	return shift


func _overpower(c: BeamClash, win: PowerBeam, lose: PowerBeam) -> void:
	var at := lose.owner.center()
	_finish(c, "superioridade", win, at, c.carga,
		"%s venceu o confronto (pressão %.0f × %.0f) e a energia presa explodiu em %s" % [win.name_str(), maxf(c.pa, c.pb), minf(c.pa, c.pb), lose.owner.nome], win)
	stop(lose, "superado")


## Regra explícita entre dois feixes (§229 aplicado a manifestações contínuas).
func _rule_tick(c: BeamClash, dt: float) -> void:
	var cp := Geometry3D.get_closest_points_between_segments(c.a.origin, c.a.raw.pos, c.b.origin, c.b.raw.pos)
	if (cp[0] as Vector3).distance_to(cp[1]) > (c.a.width + c.b.width) * 0.5 + 0.6:
		_finish(c, "separados", null, c.point, 0.0, "os feixes se separaram")
		return
	c.point = ((cp[0] as Vector3) + (cp[1] as Vector3)) * 0.5
	var r: Dictionary = c.rule.regra
	var act: PowerBeam = c.a if int(c.rule.lado) == 0 else c.b
	var oth := c.other(act)
	var f := float(r.get("fator", 1.0))
	var res := str(r.get("resultado", "anular"))
	match res:
		"absorver":
			oth.cut_at = c.point
			var key := act.power.reserve_key()
			act.power.reserve_props(act.owner).add_base(key, oth.paid * dt * f)
		"refletir":
			oth.cut_at = c.point
			oth.reflected_to = oth.owner
		"desviar":
			var ang := deg_to_rad(float(r.get("angulo", 60.0)))
			oth.redirect = {"ponto": c.point, "dir": oth.dir.rotated(Vector3.UP, ang)}
		"fundir", "converter":
			oth.cut_at = c.point
			act.paid += oth.paid * f
		"amplificar":
			oth.paid *= maxf(f, 1.0)
		"dissipar":
			oth.cut_at = c.point
			act.cut_at = c.point
		_:
			oth.cut_at = c.point
	if c.age <= dt * 1.5:
		_log({"resultado": res, "vencedor": act.name_str(), "motivo": "%s: %s %s %s" % [c.rule.fonte, act.name_str(), _verb(res), oth.name_str()]}, c.point)


static func _verb(res: String) -> String:
	match res:
		"absorver": return "absorve"
		"refletir": return "reflete"
		"desviar": return "desvia"
		"fundir", "converter": return "toma para si"
		"amplificar": return "amplifica"
		"dissipar": return "se dissipa com"
	return "anula"


func _finish(c: BeamClash, reason: String, winner: PowerBeam, burst_at: Vector3, burst: float, why: String, src: PowerBeam = null) -> void:
	clashes.erase(c)
	if c.a.clash == c:
		c.a.clash = null
	if c.b.clash == c:
		c.b.clash = null
	var source := src if src != null else (winner if winner != null else c.a)
	if burst > 1.0 and source.owner != null:
		_burst(burst_at, burst, source, "confronto de feixes: " + reason)
	_log({"resultado": reason, "vencedor": winner.name_str() if winner != null else "", "motivo": why,
		"duracao": c.age, "carga": c.carga, "eventos": c.events.duplicate()}, c.point)
	w.bus.fx.emit("confronto_fim", c.point, c.a.width + c.b.width, source.color, {"motivo": reason})


func _log(entry: Dictionary, point: Vector3) -> void:
	entry.t = w.clock.time
	entry.ponto = point
	log.append(entry)
	while log.size() > MAX_LOG:
		log.pop_front()
	w.interactions.log.append(entry)
	while w.interactions.log.size() > PowerInteraction.MAX_LOG:
		w.interactions.log.pop_front()
	w.bus.record("poder", "confronto", "Feixes: %s" % entry.motivo, {"resultado": entry.resultado})


## Energia presa que se solta: dano e empurrão em área; onda de choque e cratera quando o
## poder ou o universo pedem (`crateras`).
func _burst(pos: Vector3, amount: float, src: PowerBeam, cause: String) -> void:
	var R := clampf(1.0 + sqrt(amount) * 0.25, 1.0, 14.0)
	var pdef: Dictionary = src.power.def
	var tipo := "explosao" if (pdef.get("componentes_dano", {}) as Dictionary).is_empty() else ""
	var ff := w.friendly_fire(pdef)
	for t in w.select_sphere(pos, R, "todos", null):
		if not ff and src.owner != null and t != src.owner and w.allied(t.team, src.owner.team):
			continue
		var d: float = maxf(0.0, t.center_for(pos).distance_to(pos) - (t.radius if t.is_big() else 0.0))
		var fall := clampf(1.0 - d / R * 0.6, 0.35, 1.0)
		if t.is_big() and src.owner != null:
			src.owner.memory["ultimo_impacto"] = pos
		w.combat.damage_from_power(t, amount * 0.5 * fall, src.owner, pdef, tipo, cause)
		var dir: Vector3 = t.center() - pos
		dir.y = absf(dir.y) + dir.length() * 0.45 + 0.4
		w.combat.push(t, dir.normalized() * amount * 0.05 * fall)
	for o in w.masses:
		if not o.removed and o.position.distance_to(pos) < R:
			o.amount -= amount * 0.5
			if o.amount <= 1.0:
				w.remove_mass(o, "anulada")
	var gy := w.ground_at(pos.x, pos.z)
	var near_ground := pos.y - gy < R * 0.6
	w.bus.fx.emit("explosao", pos, R, src.color, {"energia": amount, "chao": near_ground})
	w.clock.hitstop(clampf(0.04 + amount / 3000.0, 0.04, 0.12))
	if near_ground and bool(pdef.get("crateras", w.rules.get("crateras", false))):
		w.terrain_impact.emit(Vector3(pos.x, gy, pos.z), R * 0.6, clampf(amount * 0.004, 0.3, R * 0.5), cause)


# ------------------------------------------------------------------ efeito do feixe

func _apply(b: PowerBeam, dt: float) -> void:
	if not b.alive:
		return
	b.path.clear()
	if b.pause > 0.0:
		return
	var c := b.clash
	if c != null and c.mode == "empurrar":
		b.end = c.point
		b.path.append_array([b.origin, c.point])
		b.hit_kind = "confronto"
		return
	if b.joined != null:
		b.end = b.joined.point
		b.path.append_array([b.origin, b.end])
		b.hit_kind = "confronto"
		return
	var energy := b.paid * dt
	if b.cut_at != null:
		b.end = b.cut_at
		b.path.append_array([b.origin, b.end])
		b.hit_kind = "anulado"
		if b.reflected_to != null:
			b.path.append(b.reflected_to.center())
			_accumulate(b, b.reflected_to, energy, dt)
		return
	var hit := b.raw
	var start := b.origin
	if not b.redirect.is_empty():
		start = b.redirect.ponto
		var left := maxf(b.reach - b.origin.distance_to(start), 0.5)
		hit = trace(start, b.redirect.dir, left, b.width * 0.5, b.owner, _info(b))
		b.path.append(b.origin)
	b.end = hit.pos
	b.path.append_array([start, hit.pos])
	b.hit_kind = str(hit.tipo)
	_erode_masses(b, start, hit.pos, energy)
	match b.hit_kind:
		"entidade":
			var t: EntityState = hit.entidade
			b.hit_uid = t.uid
			_accumulate(b, t, energy, dt)
			if b.push != 0.0:
				var d: Vector3 = ((hit.pos as Vector3) - start).normalized()
				w.combat.push(t, d * b.paid * b.push * dt)
		"muralha":
			var m: EnergyMass = hit.massa
			m.amount -= energy * float(m.shape_attr("absorcao", 0.6))
			if m.amount <= 1.0:
				w.dissipate_mass(m, 0.0)


## Massas (orbes, projéteis, campos) atravessadas pelo feixe perdem energia.
func _erode_masses(b: PowerBeam, from: Vector3, to: Vector3, energy: float) -> void:
	for m in w.masses:
		if m.removed or m.owner == b.owner or m.blocks():
			continue
		var q := Geometry3D.get_closest_point_to_segment(m.position, from, to)
		if q.distance_to(m.position) > m.radius() + b.width * 0.5:
			continue
		m.amount -= energy
		if m.amount <= 1.0:
			w.bus.fx.emit("dissipar", m.position, m.radius(), m.color, {"massa": m.uid})
			w.remove_mass(m, "consumida pelo feixe")


func _accumulate(b: PowerBeam, t: EntityState, energy: float, _dt: float) -> void:
	var a: Dictionary = _acc.get(b.uid, {"t": 0.0, "alvos": {}})
	a.alvos[t.uid] = float(a.alvos.get(t.uid, 0.0)) + energy
	_acc[b.uid] = a


func _flush(b: PowerBeam, force: bool, dt: float = 0.0) -> void:
	var a: Dictionary = _acc.get(b.uid, {})
	if a.is_empty():
		return
	a.t = float(a.t) + dt
	if not force and float(a.t) < DAMAGE_PERIOD:
		return
	for uid in a.alvos:
		var t := w.find(int(uid))
		if t == null:
			continue
		var amount := float(a.alvos[uid]) * b.damage_mult
		b.dealt += w.combat.damage_from_power(t, amount, b.owner, b.power.def, b.damage_type, "poder:%s/feixe" % b.power.def.get("nome", "?"))
	_acc.erase(b.uid)
