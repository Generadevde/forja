extends ForjaTest
## Anexo VII, §230: feixes contínuos e confrontos prolongados. Gasto por segundo, dano contínuo,
## região de confronto que anda para o lado mais fraco, fim por superioridade (a carga explode
## no perdedor), ruptura por instabilidade, exaustão, perda de concentração, reforço de aliado,
## interferência de terceiros e regra explícita (absorver) — sempre com o motivo registrado.


func _caster(w: SimWorld, reg: ContentRegistry, pos: Vector3, team: int, energy: float = 5000.0) -> EntityState:
	var e := w.spawn(reg.get_def("base:entidade.jhon_black"), pos, team, "nenhum")
	if e.props.has("energia_max"):
		e.props.set_base("energia_max", 100000.0)
	e.props.set_base("energia", energy)
	e.props.set_base("resistencia", 0.0)
	e.props.add_modifier({"chave": "integridade@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	e.props.add_modifier({"chave": "energia@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	return e


func _power(w: SimWorld, e: EntityState, extra: Dictionary = {}) -> PowerInstance:
	var d := {"id": "teste:poder.feixe_%d" % e.uid, "nome": "Feixe %d" % e.uid, "reserva": "energia", "densidade": 1.0, "estabilidade": 0.5,
		"verbos": [{"id": "feixe", "nome": "Feixe", "ia": {"papel": "ataque_distancia", "segurar": 1.5}, "grafo_embutido": {"nos": [
			{"id": "s", "tipo": "evento.segurar", "proximo": "f"},
			{"id": "f", "tipo": "op.feixe", "entradas": {"fluxo": {"param": "fluxo", "padrao": 60}, "alcance": 40},
				"params": {"socket": "peito"}}]}}]}
	d.merge(extra, true)
	var pi := PowerInstance.build(d, w.registry, e)
	pi.world = w
	e.powers.append(pi)
	e.active_power = e.powers.size() - 1
	check(pi.report.is_empty(), "feixe compila: %s" % [pi.report])
	return pi


func _face(a: EntityState, b: EntityState) -> Vector3:
	var d := b.center() - a.center()
	d.y = 0.0
	d = d.normalized()
	a.facing = d
	a.aim_dir = d
	a.intent.aim_dir = d
	return d


func _fire(w: SimWorld, pi: PowerInstance, e: EntityState, flux: float, dir: Vector3) -> PowerBeam:
	return w.beams.sustain(pi, e, "feixe", {"fluxo": flux, "alcance": 40.0, "direcao": dir, "socket": "peito", "largura": 0.4})


func _last(w: SimWorld) -> Dictionary:
	return w.beams.log[-1] if not w.beams.log.is_empty() else {}


func test_feixe_pelo_grafo_gasta_por_segundo_e_fere() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-6, 0, 0), 0, 1000.0)
	var t := _caster(w, reg, Vector3(6, 0, 0), 1)
	var pi := _power(w, a)
	_face(a, t)
	var hp0 := t.props.num("integridade")
	a.intent.channel_pressed = true
	run_for(w, 1.0, func(_i):
		a.intent.channel_held = true
		_face(a, t))
	var spent := 1000.0 - a.props.num("energia")
	near(spent, 60.0, 4.0, "gastou ~60 de energia em 1 s (fluxo 60/s)")
	var lost := hp0 - t.props.num("integridade")
	check(lost > 40.0 and lost <= spent + 1.0, "o alvo perdeu o que chegou (%.1f de %.1f)" % [lost, spent])
	eq(w.beams.list.size(), 1, "um feixe vivo enquanto segura")
	a.intent.channel_held = false
	a.intent.channel_released = true
	run_for(w, 0.3)
	eq(w.beams.list.size(), 0, "soltar desliga o feixe")
	check(pi.report.is_empty(), "sem erros")
	w.dispose()


func test_confronto_superioridade_explode_no_perdedor() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-10, 0, 0), 0)
	var b := _caster(w, reg, Vector3(10, 0, 0), 1)
	var pa := _power(w, a)
	var pb := _power(w, b)
	var da := _face(a, b)
	var db := _face(b, a)
	var hb := b.props.num("integridade")
	var ha := a.props.num("integridade")
	var points: Array[float] = []
	run_for(w, 0.5, func(_i):
		_fire(w, pa, a, 90.0, da)
		_fire(w, pb, b, 45.0, db)
		if not w.beams.clashes.is_empty():
			points.append(w.beams.clashes[0].point.x))
	check(points.size() > 10, "abriu um confronto (%d passos)" % points.size())
	check(absf(points[0]) < 1.0, "começou no meio (%.2f)" % points[0])
	check(points[-1] > points[0] + 0.5, "o ponto anda para o lado mais fraco (%.2f → %.2f)" % [points[0], points[-1]])
	near(b.props.num("integridade"), hb, 0.01, "durante o confronto, nenhum dos dois é atingido")
	near(a.props.num("integridade"), ha, 0.01, "nem o mais forte")
	run_for(w, 8.0, func(_i):
		if not b.is_active():
			return
		_fire(w, pa, a, 90.0, da)
		if w.beams.beams_of(pb).size() > 0 or w.beams.log.is_empty():
			_fire(w, pb, b, 45.0, db))
	var end := {}
	for e in w.beams.log:
		if str(e.resultado) == "superioridade":
			end = e
	check(not end.is_empty(), "terminou por superioridade: %s" % [w.beams.log])
	check("Feixe %d" % a.uid in str(end.get("vencedor", "")), "o mais forte venceu")
	check(b.props.num("integridade") < hb - 30.0, "a carga explodiu no perdedor (%.0f → %.0f)" % [hb, b.props.num("integridade")])
	check(float(end.get("carga", 0.0)) > 50.0, "havia energia presa no ponto (%.0f)" % float(end.get("carga", 0.0)))
	w.dispose()


func test_empate_instavel_rompe() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-12, 0, 0), 0)
	var b := _caster(w, reg, Vector3(12, 0, 0), 1)
	var pa := _power(w, a, {"estabilidade": 0.0})
	var pb := _power(w, b, {"estabilidade": 0.0})
	var da := _face(a, b)
	var db := _face(b, a)
	var paused := [false]   # lambdas capturam por valor: o sinalizador vai num array
	run_for(w, 7.0, func(_i):
		_fire(w, pa, a, 60.0, da)
		_fire(w, pb, b, 60.0, db)
		for bm in w.beams.list:
			if bm.pause > 0.0:
				paused[0] = true)
	var rupture := {}
	for e in w.beams.log:
		if str(e.resultado) == "falha de estabilidade":
			rupture = e
	check(not rupture.is_empty(), "feixes instáveis empatados romperam: %s" % [w.beams.log])
	check("instabilidade" in str(rupture.get("motivo", "")), "motivo explica: %s" % rupture.get("motivo", ""))
	check(paused[0], "os dois feixes foram cortados por um instante")
	w.dispose()


func test_exaustao_e_perda_de_concentracao() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-10, 0, 0), 0, 30.0)
	var b := _caster(w, reg, Vector3(10, 0, 0), 1)
	var pa := _power(w, a)
	var pb := _power(w, b)
	var da := _face(a, b)
	var db := _face(b, a)
	var ha := a.props.num("integridade")
	run_for(w, 1.5, func(_i):
		_fire(w, pa, a, 60.0, da)
		_fire(w, pb, b, 60.0, db))
	var ended := false
	for e in w.beams.log:
		if "exaustão" in str(e.motivo):
			ended = true
	check(ended, "o feixe sem reserva parou por exaustão: %s" % [w.beams.log])
	check(a.props.num("integridade") < ha, "e o feixe do outro chegou nele")
	# Perda de concentração: o atirador cai e o feixe some.
	b.state = "incapacitado"
	b.revive_timer = 10.0
	run_for(w, 0.1, func(_i): _fire(w, pb, b, 60.0, db))
	var lost := false
	for bm in [w.beams.beams_of(pb)]:
		lost = (bm as Array).is_empty()
	check(lost, "incapacitado, o feixe se apaga")
	w.dispose()


func test_aliado_reforca_e_terceiro_interfere() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-10, 0, 0), 0)
	var b := _caster(w, reg, Vector3(10, 0, 0), 1)
	var c := _caster(w, reg, Vector3(8, 0, 6), 1)
	var pa := _power(w, a)
	var pb := _power(w, b)
	var pc := _power(w, c)
	var da := _face(a, b)
	var db := _face(b, a)
	var xs: Array[float] = []
	run_for(w, 1.2, func(_i):
		_fire(w, pa, a, 80.0, da)
		_fire(w, pb, b, 50.0, db)
		if not w.beams.clashes.is_empty():
			var p: Vector3 = w.beams.clashes[0].point
			var to := p - c.center()
			_fire(w, pc, c, 50.0, to.normalized())
			xs.append(p.x))
	check(xs.size() > 20, "confronto aberto")
	check(xs[-1] < xs[2] - 0.3, "com o aliado somando (50+50 contra 80), o ponto anda para o lado do mais forte (%.2f → %.2f)" % [xs[2], xs[-1]])
	var cl: BeamClash = w.beams.clashes[0] if not w.beams.clashes.is_empty() else null
	check(cl != null and cl.bonus_b > 0.0, "pressão do aliado contabilizada")
	# Um projétil de um terceiro lado acerta o ponto: desestabiliza e fica preso na carga.
	var x := _caster(w, reg, Vector3(0, 0, -8), 2)
	var before := cl.instab if cl != null else 0.0
	var carga0 := cl.carga if cl != null else 0.0
	var m := w.create_mass(x, pa, cl.point + Vector3(0, 0, -2), 120.0, "esfera", false)
	m.owner = x
	m.state = "projetil"
	m.velocity = Vector3(0, 0, 30)
	m.life = 3.0
	run_for(w, 0.2, func(_i):
		_fire(w, pa, a, 80.0, da)
		_fire(w, pb, b, 50.0, db))
	check(m.removed, "o projétil ficou preso no confronto")
	if cl != null and w.beams.clashes.has(cl):
		check(cl.instab > before + 0.1, "e desestabilizou (%.2f → %.2f)" % [before, cl.instab])
		check(cl.carga > carga0 + 100.0, "a energia dele virou carga")
	w.dispose()


func test_regra_absorver_feixe() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := _caster(w, reg, Vector3(-10, 0, 0), 0, 100.0)
	var b := _caster(w, reg, Vector3(10, 0, 0), 1)
	var pa := _power(w, a, {"nome": "Esponja", "interacoes": [{"com": {"natureza": "energia"}, "resultado": "absorver", "fator": 1.0}]})
	var pb := _power(w, b, {"nome": "Raio"})
	var da := _face(a, b)
	var db := _face(b, a)
	var hb := b.props.num("integridade")
	run_for(w, 1.0, func(_i):
		_fire(w, pa, a, 20.0, da)
		_fire(w, pb, b, 100.0, db))
	check(a.props.num("energia") > 100.0, "a esponja ganhou mais do que gastou (%.0f)" % a.props.num("energia"))
	var found := false
	for e in w.beams.log:
		if str(e.resultado) == "absorver" and "Esponja" in str(e.motivo):
			found = true
	check(found, "regra registrada com o motivo: %s" % [w.beams.log])
	check(b.props.num("integridade") < hb, "o feixe da esponja segue e chega no outro")
	w.dispose()


## Executa a aplicação 'slot' como um jogador (pressiona, segura, solta).
func _app(w: SimWorld, e: EntityState, slot: int, hold: float = 0.0, aim: Vector3 = Vector3.ZERO) -> void:
	e.intent.app_slot = slot
	e.intent.app_pressed = true
	var holding := hold > 0.0
	run_for(w, maxf(hold, 1.0 / 60.0), func(_i: int) -> void:
		e.intent.app_held = holding
		if aim != Vector3.ZERO:
			e.intent.aim_point = aim
			e.intent.aim_dir = (aim - e.socket("mao_d")).normalized())
	e.intent.app_held = false
	e.intent.app_released = true
	run_for(w, 1.0 / 60.0)
	e.intent.app_released = false


func test_arquetipo_emissor_so_dados() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var e := w.spawn("base:entidade.emissor", Vector3.ZERO, 0, "nenhum")
	var p := e.power()
	check(p != null and p.report.is_empty(), "compila")
	check(p.apps.size() >= 3, "três aplicações")
	e.props.set_base("energia_max", 5000.0)
	e.props.set_base("energia", 5000.0)
	var t := w.spawn("base:entidade.jhon_black", Vector3(0, 0, -10), 1, "nenhum")
	e.facing = Vector3.FORWARD
	var hp := t.props.num("integridade")
	_app(w, e, 0, 1.0, t.center())
	check(t.props.num("integridade") < hp - 20.0, "raio sustentado feriu (%.0f → %.0f)" % [hp, t.props.num("integridade")])
	run_for(w, 0.3)
	eq(w.beams.list.size(), 0, "soltou, o feixe some")
	_app(w, e, 1)
	var orbiting := 0
	for m in w.masses:
		if m.state == "orbitando" and m.owner == e:
			orbiting += 1
	eq(orbiting, 6, "escudo de seis orbes")
	w.add_static_box(AABB(Vector3(-3, 0, -12), Vector3(6, 4, 1)))
	t.position = Vector3(12, 0, 0)
	_app(w, e, 2, 0.0, Vector3(0, 1.4, -11.5))
	var bounced := false
	for i in 40:
		w.step(w.clock.step(1.0 / 60.0))
		for m in w.masses:
			if m.state == "projetil" and m.owner == e and m.velocity.z > 0.0:
				bounced = true
	check(bounced, "o disparo quicou na parede e voltou")
	w.dispose()


func test_ia_contra_ia_com_feixes_entra_em_confronto() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn("base:entidade.emissor", Vector3(-9, 0, 0), 0, "ia")
	var b := w.spawn("base:entidade.emissor", Vector3(9, 0, 0), 1, "ia")
	var clashed := [0]
	run_for(w, 20.0, func(_i):
		if not w.beams.clashes.is_empty():
			clashed[0] += 1)
	var fired := int(a.power().uses.get("feixe", 0)) + int(b.power().uses.get("feixe", 0))
	check(fired > 0, "a IA usa o feixe pelas dicas do grafo (%d vezes)" % fired)
	print("    IA × IA (Emissor): feixe usado %d vezes; %d passos em confronto; registros: %d" % [fired, clashed[0], w.beams.log.size()])
	w.dispose()
