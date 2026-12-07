class_name CombatAI
extends RefCounted
## IA de combate por utilidade. Não tem lista própria de golpes: lê os verbos do poder
## (papel declarado no grafo: carregar, ataque_distancia, fortalecer, defesa_area, explosao…)
## e produz o MESMO ControlIntent que o teclado. Pensa em intervalos escalonados.
## Sem onisciência: só "vê" alvos dentro do alcance de percepção.

var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value


func update(e: EntityState, w: SimWorld, dt: float) -> void:
	var it := e.intent
	var st := e.ai_state
	if not e.is_active():
		it.channel_held = false
		it.app_held = false
		it.move = Vector2.ZERO
		st.erase("plano")
		return
	var pers: Dictionary = e.def.get("personalidade", {})
	var aggr := float(pers.get("agressividade", 0.6))
	var caut := float(pers.get("cautela", 0.4))
	var pac := float(pers.get("paciencia", 0.5))
	var target := _pick_target(e, w, float(pers.get("percepcao", 45.0)))
	if target == null:
		it.move = Vector2.ZERO
		it.channel_held = false
		return
	var to := target.center() - e.center()
	var dist := Vector2(to.x, to.z).length()
	# --- mira com antecipação simples (erra um pouco de propósito)
	var p := e.power()
	var spd := 34.0
	if p != null:
		spd = float(p.param("projetar", {}, "velocidade", 34.0))
	var lead := target.velocity * clampf(dist / maxf(spd, 1.0), 0.0, 0.8) * float(st.get("precisao", 0.7))
	var noise := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)) * (1.0 - float(st.get("precisao", 0.7))) * 0.9
	var aim_pt := target.center() + lead + noise
	it.aim_point = aim_pt
	it.aim_dir = (aim_pt - e.socket("mao_d")).normalized()
	it.move_basis_yaw = 0.0
	if not st.has("precisao"):
		st.precisao = clampf(0.55 + pac * 0.35 + rng.randf_range(-0.1, 0.1), 0.3, 0.95)
	# --- decide de tempos em tempos
	st.pensar = float(st.get("pensar", 0.0)) - dt
	var plan: Dictionary = st.get("plano", {})
	if st.pensar <= 0.0 or plan.is_empty():
		st.pensar = rng.randf_range(0.16, 0.32)
		plan = _decide(e, w, target, dist, aggr, caut, pac, plan)
		st.plano = plan
	_execute(e, w, target, dist, plan, dt)


## Desvio local de pilares e blocos (sem malha de navegação na arena).
func _avoid_statics(e: EntityState, w: SimWorld, want: Vector3) -> Vector3:
	if want.length_squared() < 0.0001:
		return want
	var dir := want.normalized()
	var out := want
	for c in w.statics:
		var center: Vector3
		var r := 0.0
		if c.tipo == "cilindro":
			center = c.base
			r = float(c.raio)
		else:
			center = c.aabb.get_center()
			r = maxf(c.aabb.size.x, c.aabb.size.z) * 0.5
		var d := Vector3(e.position.x - center.x, 0.0, e.position.z - center.z)
		var gap := d.length() - r - e.radius
		if gap > 2.2 or d.length() < 0.001:
			continue
		var toward := -d.normalized()
		if dir.dot(toward) <= 0.1:
			continue
		var tangent := Vector3(-toward.z, 0.0, toward.x)
		if tangent.dot(dir) < 0.0:
			tangent = -tangent
		var k := clampf(1.0 - gap / 2.2, 0.0, 1.0)
		out += tangent * 1.4 * k - toward * 0.6 * k
	return out


func _pick_target(e: EntityState, w: SimWorld, perception: float) -> EntityState:
	var best: EntityState = null
	var bd := INF
	for o in w.entities:
		if o == e or o.team == e.team or o.team < 0 or not o.is_active() or "objeto" in o.tags:
			continue
		var d := o.position.distance_to(e.position)
		if d < bd and d <= perception:
			bd = d
			best = o
	return best


func _app_with_role(p: PowerInstance, role: String) -> int:
	for i in p.apps.size():
		for s in p.apps[i].get("passos", []):
			var v := str(s.get("verbo", ""))
			if p.verbs.has(v) and str(p.verbs[v].ia.get("papel", "")) == role and p.has_verb(v):
				return i
	return -1


func _reserve_frac(e: EntityState, p: PowerInstance) -> float:
	var k := p.reserve_key()
	return e.props.num(k) / maxf(1.0, e.props.max_value(k)) if e.props.has(k) else 0.0


func _incoming(e: EntityState, w: SimWorld) -> EnergyMass:
	for m in w.masses:
		if m.removed or m.state != "projetil" or m.owner == e or m.owner.team == e.team:
			continue
		var to := e.center() - m.position
		if to.length() < 9.0 and m.velocity.normalized().dot(to.normalized()) > 0.85:
			return m
	return null


func _decide(e: EntityState, w: SimWorld, target: EntityState, dist: float, aggr: float, caut: float, pac: float, prev: Dictionary) -> Dictionary:
	var p := e.power()
	var integ_frac := e.props.num("integridade") / maxf(1.0, e.props.max_value("integridade"))
	# Canal em andamento continua até o tempo planejado.
	if prev.get("acao", "") in ["carregar", "revestir", "defender"] and float(prev.get("t", 0.0)) > 0.0 and p != null and not p.channel.is_empty():
		return prev
	var threat := _incoming(e, w)
	var options: Array[Dictionary] = []
	if threat != null:
		options.append({"acao": "esquivar", "u": 0.5 + caut * 0.6 + rng.randf() * 0.2})
	if p != null:
		var reserve := _reserve_frac(e, p)
		var held := p.held_mass != null and not p.held_mass.removed
		var carregar := p.verbs_with_role("carregar")
		var fortalecer := p.verbs_with_role("fortalecer")
		var defesa := p.verbs_with_role("defesa_area")
		var explosao := p.verbs_with_role("explosao")
		var has_primary := not str(p.def.get("verbo_primario", "")).is_empty()
		if held and has_primary and dist < 40.0:
			var want := lerpf(15.0, 90.0, pac) * p.intensity
			var ready := p.held_mass.amount >= want or reserve < 0.08
			options.append({"acao": "disparar", "u": (0.95 if ready else 0.25) + aggr * 0.2})
		var ranged_cap := not p.verbs_with_role("ataque_distancia").is_empty() and has_primary
		if not held and not carregar.is_empty() and reserve > 0.2 and ((ranged_cap and dist > 3.5) or (not explosao.is_empty() and dist < 7.0)):
			options.append({"acao": "carregar", "verbo": carregar[0], "t": lerpf(0.35, 1.3, pac) * rng.randf_range(0.7, 1.2), "u": 0.55 + aggr * 0.25 + reserve * 0.2})
		if not fortalecer.is_empty() and dist < 7.0 and e.props.num("revestimento") < 25.0 and reserve > 0.35:
			options.append({"acao": "revestir", "verbo": fortalecer[0], "t": rng.randf_range(0.4, 0.8), "u": 0.45 + aggr * 0.35})
		var def_app := _app_with_role(p, "defesa_area")
		if def_app >= 0 and threat != null and caut > 0.4 and reserve > 0.25:
			options.append({"acao": "defender", "slot": def_app, "t": rng.randf_range(0.2, 0.4), "u": 0.62 + caut * 0.4})
		if not explosao.is_empty():
			var near := 0
			for m in w.masses_of(p, ["ancorada", "projetil", "na_mao"]):
				if m.position.distance_to(target.center()) < 3.5:
					near += 1
			if near > 0 or (e.props.num("revestimento") > 40.0 and dist < 3.5):
				options.append({"acao": "detonar", "verbo": explosao[0], "u": 0.8 + aggr * 0.2})
	if dist < 2.6:
		options.append({"acao": "golpear", "u": 0.6 + aggr * 0.5})
	options.append({"acao": "posicionar", "u": 0.3})
	if integ_frac < 0.25 and caut > 0.5:
		options.append({"acao": "recuar", "u": 0.7 + caut * 0.3})
	var best: Dictionary = options[0]
	for o in options:
		if float(o.u) > float(best.u):
			best = o
	best = best.duplicate()
	best.inicio = true
	if not best.has("t"):
		best.t = 0.25
	# Distância preferida: corpo a corpo sem poder de distância (ou revestido), média com ele.
	var ranged := p != null and not p.verbs_with_role("ataque_distancia").is_empty() and not str(p.def.get("verbo_primario", "")).is_empty()
	best.dist_pref = 1.6 if (not ranged or e.props.num("revestimento") > 30.0) else lerpf(6.0, 13.0, caut)
	best.lado = -1.0 if rng.randf() < 0.5 else 1.0
	return best


func _execute(e: EntityState, w: SimWorld, target: EntityState, dist: float, plan: Dictionary, dt: float) -> void:
	var it := e.intent
	var p := e.power()
	var to := target.position - e.position
	to.y = 0.0
	var fwd := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP) * float(plan.get("lado", 1.0))
	var want := Vector3.ZERO
	var pref := float(plan.get("dist_pref", 8.0))
	if dist > pref + 1.0:
		want = fwd
	elif dist < pref - 1.5:
		want = -fwd * 0.8
	want += side * 0.45
	it.sprint = dist > pref + 8.0
	var first := bool(plan.get("inicio", false))
	plan.inicio = false
	plan.t = float(plan.get("t", 0.0)) - dt
	it.channel_held = false
	it.app_held = false
	match str(plan.get("acao", "")):
		"esquivar":
			if first:
				it.dash_pressed = true
			want = side * 1.0
		"carregar", "revestir":
			if first and p != null:
				it.select_verb = str(plan.verbo)
				it.channel_pressed = true
			it.channel_held = float(plan.t) > 0.0
			if not it.channel_held:
				plan.t = 0.0
		"disparar":
			if first:
				it.primary_pressed = true
		"defender":
			if first and p != null:
				it.app_slot = int(plan.slot)
				it.app_pressed = true
			it.app_held = float(plan.t) > 0.0
			it.aim_point = e.center() + fwd * 3.5
		"detonar":
			if first and p != null:
				it.select_verb = str(plan.verbo)
				it.channel_pressed = true
		"golpear":
			if first or e.strike_timer < CombatResolver.STRIKE_TIME * 0.35:
				it.primary_pressed = true
			want = fwd * 0.4
		"recuar":
			want = -fwd + side * 0.5
			it.sprint = true
		_:
			pass
	want = _avoid_statics(e, w, want)
	if e.strike_timer > 0.0:
		want *= 0.3
	it.move = Vector2(want.x, -want.z).limit_length(1.0)
	# Pula às vezes quando o alvo está no ar ou para variar.
	if target.position.y - e.position.y > 1.5 and e.on_ground and rng.randf() < 0.05:
		it.jump_pressed = true
		it.jump_held = true
	else:
		it.jump_held = false
