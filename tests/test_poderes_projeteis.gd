extends ForjaTest
## Anexo VII, §226–228: projéteis que ricocheteiam, caem pela gravidade, perseguem, voltam ao
## dono, se dividem (energia conservada), orbitam (escudo de orbes que bate e bloqueia) e mudam
## de elemento no caminho — por nós de grafo, sem código por personagem.


func _setup() -> Dictionary:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(0, 0, 0), 0, "nenhum")
	var t := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(0, 0, 14), 1, "nenhum")
	for e in [a, t]:
		e.props.add_modifier({"chave": "energia@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	a.powers[0].def = a.powers[0].def.duplicate(true)
	return {"w": w, "a": a, "t": t, "p": a.powers[0]}


func _proj(w: SimWorld, e: EntityState, p: PowerInstance, amount: float, pos: Vector3, vel: Vector3) -> EnergyMass:
	var m := w.create_mass(e, p, pos, amount, "esfera", false)
	m.state = "projetil"
	m.velocity = vel
	m.life = 6.0
	return m


func _graph_power(w: SimWorld, e: EntityState, nodes: Array) -> PowerInstance:
	var d := {"id": "teste:poder.g%d" % e.uid, "nome": "Teste", "reserva": "energia", "verbos": [{"id": "v", "nome": "V", "grafo_embutido": {"nos": nodes}}]}
	var pi := PowerInstance.build(d, w.registry, e)
	pi.world = w
	e.powers.append(pi)
	check(pi.report.is_empty(), "grafo compila: %s" % [pi.report])
	return pi


func test_ricochete_na_parede() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	w.add_static_box(AABB(Vector3(9, 0, -3), Vector3(1, 4, 6)))
	var m := _proj(w, s.a, s.p, 60.0, Vector3(2, 1.5, 0), Vector3(30, 0, 0))
	m.behavior = {"ricochetes": 1, "perda": 0.2}
	run_for(w, 0.4)
	check(not m.removed, "não sumiu na parede")
	check(m.velocity.x < 0.0, "voltou (vx %.1f)" % m.velocity.x)
	near(m.amount, 48.0, 0.5, "perdeu 20% da energia no ricochete")
	m.velocity = Vector3(30, 0, 0)
	run_for(w, 0.6)
	check(m.removed, "sem ricochetes sobrando, a próxima batida encerra")
	w.dispose()


func test_comportamento_pelo_no() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var pi := _graph_power(w, s.a, [
		{"id": "p", "tipo": "evento.pressionar", "proximo": "c"},
		{"id": "ms", "tipo": "ctx.massas_proprias", "params": {"estados": "projetil"}},
		{"id": "alvo", "tipo": "ctx.conjurador"},
		{"id": "c", "tipo": "op.comportamento_projetil", "entradas": {"massas": "ms.saida", "alvo": "alvo.saida"},
			"params": {"ricochetes": 2, "gravidade": 0.5, "retornar_apos": 1.5, "perseguir": true}}])
	var m := _proj(w, s.a, pi, 30.0, Vector3(0, 2, 0), Vector3(10, 0, 0))
	var res := pi.run("v", "pressionar", {})
	check(bool(res.ok), "rodou")
	eq(int(m.behavior.ricochetes), 2, "ricochetes")
	eq(float(m.behavior.gravidade), 0.5, "gravidade")
	eq(float(m.behavior.retornar_apos), 1.5, "retorno")
	eq(int(m.behavior.perseguir), (s.a as EntityState).uid, "alvo a perseguir")
	w.dispose()


func test_gravidade_curva_e_cai() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var m := _proj(w, s.a, s.p, 40.0, Vector3(0, 2.0, 0), Vector3(20, 0, 0))
	m.behavior = {"gravidade": 1.0}
	var reta := _proj(w, s.a, s.p, 40.0, Vector3(0, 2.0, 5), Vector3(20, 0, 0))
	run_for(w, 0.2)
	check(m.position.y < 2.0 - 0.2, "caiu (%.2f)" % m.position.y)
	near(reta.position.y, 2.0, 0.01, "sem gravidade segue reto")
	run_for(w, 1.0)
	check(m.removed, "bateu no chão")
	check(not reta.removed, "o reto segue voando")
	w.dispose()


func test_retorno_ao_dono_devolve_energia() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var a: EntityState = s.a
	a.props.set_base("energia", 10.0)
	var m := _proj(w, a, s.p, 50.0, a.center() + Vector3(1, 0, 0), Vector3(25, 0, 0))
	m.behavior = {"retornar_apos": 0.3, "restituicao": 0.8}
	run_for(w, 0.3)
	check(m.position.x > 5.0, "foi")
	run_for(w, 2.0)
	check(m.removed, "voltou e foi recolhido")
	near(a.props.num("energia"), 50.0, 1.0, "80% da energia voltou à reserva (10 + 40)")
	w.dispose()


func test_perseguir_alvo_que_se_move() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var t: EntityState = s.t
	t.position = Vector3(10, 0, 10)
	var hp := t.props.num("integridade")
	var pi := _graph_power(w, s.a, [
		{"id": "p", "tipo": "evento.pressionar", "proximo": "c"},
		{"id": "ms", "tipo": "ctx.massas_proprias", "params": {"estados": "projetil"}},
		{"id": "c", "tipo": "op.comportamento_projetil", "entradas": {"massas": "ms.saida", "alvo": {"valor": null}}, "params": {"perseguir": true, "taxa": 6.0}}])
	var m := _proj(w, s.a, pi, 40.0, Vector3(0, 1.5, 0), Vector3(0, 0, 25))
	m.behavior = {"perseguir": t.uid, "taxa": 6.0}
	m.handler_verb = ""
	run_for(w, 1.5)
	check(m.removed, "a massa perseguidora acertou")
	check(m.hit_set.has(t.uid) or t.props.num("integridade") <= hp, "no alvo que estava de lado")
	w.dispose()


func test_dividir_conserva_energia() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var m := _proj(w, s.a, s.p, 90.0, Vector3(0, 1.5, 0), Vector3(0, 0, 20))
	var parts := w.split_masses([m], 3, 60.0, 1.5, "leque")
	eq(parts.size(), 3, "três pedaços")
	var total := 0.0
	var dirs: Array[Vector3] = []
	for p in parts:
		total += (p as EnergyMass).amount
		dirs.append((p as EnergyMass).velocity.normalized())
	near(total, 90.0, 0.001, "energia conservada")
	check(m.removed, "a original saiu")
	check(dirs[0].angle_to(dirs[2]) > deg_to_rad(55.0), "em leque (%.0f°)" % rad_to_deg(dirs[0].angle_to(dirs[2])))
	var still := w.create_mass(s.a, s.p, Vector3(0, 1, 5), 80.0, "esfera", false)
	var ring := w.split_masses([still], 4, 0.0, 2.0, "anel")
	eq(ring.size(), 4, "anel de quatro")
	for p in ring:
		near((p as EnergyMass).position.distance_to(Vector3(0, 1, 5)), 2.0, 0.01, "no raio do anel")
	w.dispose()


func test_orbitar_bate_e_bloqueia() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var a: EntityState = s.a
	var t: EntityState = s.t
	# Seis orbes de 60 a 1 m: cobrem a volta inteira (escudo).
	var orbs := []
	for i in 6:
		orbs.append(w.create_mass(a, s.p, a.center(), 60.0, "esfera", false))
	eq(w.orbit_masses(orbs, a, 1.0, 4.0, 10.0, 1.1, ""), 6, "seis orbitando")
	run_for(w, 0.5)
	for o in orbs:
		var flat := Vector2(o.position.x - a.position.x, o.position.z - a.position.z).length()
		near(flat, 1.0, 0.05, "em volta, a 1 m")
	# Um projétil inimigo vindo na direção do dono bate num orbe antes.
	var hp := a.props.num("integridade")
	var shot := _proj(w, t, t.powers[0], 20.0, Vector3(0, 1.1, 8), Vector3(0, 0, -30))
	run_for(w, 0.6)
	check(shot.removed, "o projétil inimigo foi parado")
	near(a.props.num("integridade"), hp, 0.01, "o dono não foi atingido")
	# Quem encosta na órbita é atingido.
	var alive_before := 0
	for o in orbs:
		alive_before += 0 if o.removed else 1
	t.position = Vector3(1.3, 0, 0)
	run_for(w, 0.6)
	var alive_after := 0
	for o in orbs:
		alive_after += 0 if o.removed else 1
	check(alive_after < alive_before, "um orbe bateu em quem encostou (%d → %d)" % [alive_before, alive_after])
	# Guiar lança os orbes de novo.
	var left := []
	for o in orbs:
		if not o.removed:
			left.append(o)
	if not left.is_empty():
		check(w.steer_masses(left, Vector3(0, 1, -20), 6.0, 25.0, "") == left.size(), "guiar relança os orbes")
		eq(str((left[0] as EnergyMass).state), "projetil", "voltam a ser projéteis")
	w.dispose()


func test_alterar_elemento_no_caminho() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	w.rules["reacoes"] = [{"a": {"elemento": "agua"}, "b": {"elemento": "fogo"}, "resultado": "anular"}]
	var tp: PowerInstance = s.t.powers[0]
	tp.def = tp.def.duplicate(true)
	tp.def["elemento"] = "fogo"
	var fire := _proj(w, s.t, tp, 200.0, Vector3(0, 1.5, 10), Vector3(0, 0, -20))
	var pi := _graph_power(w, s.a, [
		{"id": "p", "tipo": "evento.pressionar", "proximo": "alt"},
		{"id": "ms", "tipo": "ctx.massas_proprias", "params": {"estados": "projetil"}},
		{"id": "alt", "tipo": "op.alterar_massa", "entradas": {"massas": "ms.saida"}, "params": {"elemento": "agua"}}])
	var mine := _proj(w, s.a, pi, 10.0, Vector3(0, 1.5, 2), Vector3(0, 0, 20))
	pi.run("v", "pressionar", {})
	eq(str(mine.override.get("elemento", "")), "agua", "virou água")
	run_for(w, 0.4)
	check(fire.removed and not mine.removed, "a gota d'água apagou a bola de fogo (reação do universo)")
	w.dispose()
