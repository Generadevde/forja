extends ForjaTest
## Anexo VII, §229 e §224: o resolvedor de interação entre poderes. Projétil contra projétil
## (inclusive a 400 m/s), vencedor pela pressão (magnitude × densidade × estabilidade) e não só
## pelo tamanho, regras explícitas do poder (absorver energia mas não o físico), reações do
## universo (água anula fogo), reflexão, e a defesa de uma entidade contra o que chega — sempre
## com o motivo registrado.


func _setup() -> Dictionary:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(-10, 0, 0), 0, "nenhum")
	var b := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(10, 0, 0), 1, "nenhum")
	for e in [a, b]:
		e.powers[0].def = e.powers[0].def.duplicate(true)
	return {"w": w, "a": a, "b": b}


func _shot(w: SimWorld, e: EntityState, amount: float, pos: Vector3, vel: Vector3, extra: Dictionary = {}) -> EnergyMass:
	var p: PowerInstance = e.powers[0]
	if not extra.is_empty():
		# Cada tiro com o seu "poder" (cópia): natureza, elemento, densidade, regras…
		var pi := PowerInstance.new()
		pi.def = p.def.duplicate(true)
		for k in extra:
			pi.def[k] = extra[k]
		pi.owner = e
		p = pi
	var m := w.create_mass(e, p, pos, amount, "esfera", false)
	m.state = "projetil"
	m.velocity = vel
	m.life = 5.0
	return m


func _run(w: SimWorld, secs: float) -> void:
	for k in int(secs * 60.0):
		w.step(1.0 / 60.0)


func test_choque_generico_pela_pressao() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var m1 := _shot(w, s.a, 60.0, Vector3(-3, 1.5, 0), Vector3(20, 0, 0))
	var m2 := _shot(w, s.b, 60.0, Vector3(3, 1.5, 0), Vector3(-20, 0, 0))
	_run(w, 0.3)
	check(m1.removed and m2.removed, "energias iguais se anulam")
	eq(str(w.interactions.log[-1].resultado), "anulacao_mutua", "anulação mútua registrada")
	check("pressões quase iguais" in str(w.interactions.log[-1].motivo), "com o motivo: %s" % w.interactions.log[-1].motivo)
	var big := _shot(w, s.a, 100.0, Vector3(-3, 1.5, 2), Vector3(20, 0, 0))
	var small := _shot(w, s.b, 40.0, Vector3(3, 1.5, 2), Vector3(-20, 0, 0))
	_run(w, 0.3)
	check(small.removed and not big.removed, "a mais forte segue")
	near(big.amount, 60.0, 1.0, "gasta: 100 × (1 − 40/100)")
	w.dispose()


func test_tecnica_pequena_vence_a_grande() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	# 40 de energia densa e estável contra 100 instável e rala: a pequena vence.
	var small := _shot(w, s.a, 40.0, Vector3(-3, 1.5, 0), Vector3(25, 0, 0), {"densidade": 3.0, "estabilidade": 1.0, "nome": "Agulha"})
	var big := _shot(w, s.b, 100.0, Vector3(3, 1.5, 0), Vector3(-25, 0, 0), {"densidade": 1.0, "estabilidade": 0.0, "nome": "Bola instável"})
	_run(w, 0.3)
	check(big.removed and not small.removed, "a agulha densa venceu a bola instável")
	check("Agulha" in str(w.interactions.log[-1].vencedor), "vencedor registrado: %s" % w.interactions.log[-1].vencedor)
	w.dispose()


func test_alta_velocidade_nao_atravessa() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var m1 := _shot(w, s.a, 50.0, Vector3(-8, 1.5, 0), Vector3(400, 0, 0))
	var m2 := _shot(w, s.b, 80.0, Vector3(8, 1.5, 0), Vector3(-400, 0, 0))
	# 16 m de distância a 800 m/s relativos: 13 m por passo — no segundo passo eles se cruzam
	# DENTRO do passo, e a varredura do movimento relativo tem de pegar.
	w.step(1.0 / 60.0)
	w.step(1.0 / 60.0)
	check(m1.removed, "a 800 m/s relativos não se atravessam")
	check(not m2.removed and m2.amount < 80.0, "e a mais forte segue gasta (%.1f)" % m2.amount)
	w.dispose()


func test_campo_de_absorcao_seletivo() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var field := _shot(w, s.a, 30.0, Vector3(0, 1.5, 0), Vector3.ZERO, {"nome": "Campo de absorção",
		"interacoes": [{"com": {"natureza": "energia"}, "resultado": "absorver", "fator": 1.0}, {"com": {"natureza": "fisica"}, "resultado": "atravessar"}]})
	field.state = "ancorada"
	field.life = 10.0
	var ray := _shot(w, s.b, 200.0, Vector3(4, 1.5, 0), Vector3(-30, 0, 0), {"natureza": "energia", "nome": "Raio"})
	_run(w, 0.3)
	check(ray.removed, "o raio de energia (200) foi absorvido pelo campo pequeno (30)")
	near(field.amount, 230.0, 1.0, "e o campo cresceu com ele")
	var rock := _shot(w, s.b, 50.0, Vector3(4, 1.5, 0), Vector3(-30, 0, 0), {"natureza": "fisica", "nome": "Pedra"})
	_run(w, 0.2)
	check(not rock.removed or rock.position.x < -0.5, "o ataque físico atravessou o campo")
	near(field.amount, 230.0, 1.0, "sem ser absorvido")
	check("regra do poder" in str(w.interactions.log[0].motivo), "motivo cita a regra: %s" % w.interactions.log[0].motivo)
	w.dispose()


func test_reacao_do_universo_agua_anula_fogo() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	w.rules["reacoes"] = [{"a": {"elemento": "agua"}, "b": {"elemento": "fogo"}, "resultado": "anular"}]
	var water := _shot(w, s.a, 20.0, Vector3(-3, 1.5, 0), Vector3(20, 0, 0), {"elemento": "agua", "nome": "Jato d'água"})
	var fire := _shot(w, s.b, 150.0, Vector3(3, 1.5, 0), Vector3(-20, 0, 0), {"elemento": "fogo", "nome": "Bola de fogo"})
	_run(w, 0.3)
	check(fire.removed and not water.removed, "água pequena apaga fogo grande (lei deste universo)")
	check("reação do universo" in str(w.interactions.log[-1].motivo), "motivo: %s" % w.interactions.log[-1].motivo)
	# Noutro universo, sem a reação, vale a pressão.
	w.rules["reacoes"] = []
	var water2 := _shot(w, s.a, 20.0, Vector3(-3, 1.5, 3), Vector3(20, 0, 0), {"elemento": "agua"})
	var fire2 := _shot(w, s.b, 150.0, Vector3(3, 1.5, 3), Vector3(-20, 0, 0), {"elemento": "fogo"})
	_run(w, 0.3)
	check(water2.removed and not fire2.removed, "sem a lei, o fogo maior passa")
	w.dispose()


func test_reflexao_volta_para_quem_atirou() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var a: EntityState = s.a
	var mirror := _shot(w, s.b, 10.0, Vector3(4, 1.5, 0), Vector3.ZERO, {"nome": "Espelho", "interacoes": [{"com": {}, "resultado": "refletir"}]})
	mirror.state = "ancorada"
	mirror.life = 10.0
	var shot := _shot(w, a, 60.0, Vector3(-6, 1.5, 0), Vector3(30, 0, 0))
	_run(w, 0.4)
	check(shot.velocity.x < 0.0, "o tiro voltou")
	check(shot.owner == s.b, "e agora é de quem refletiu")
	var hp0 := a.props.num("integridade")
	_run(w, 1.0)
	check(a.props.num("integridade") < hp0 or shot.removed, "volta contra quem atirou")
	w.dispose()


func test_entidade_absorve_energia_que_chega() -> void:
	var s := _setup()
	var w: SimWorld = s.w
	var b: EntityState = s.b
	b.def = b.def.duplicate(true)
	b.def.defesas = [{"dominio": {"natureza": "energia"}, "efeito": "absorver", "recurso": "energia", "fator": 0.5, "nome": "Pele esponja"}]
	b.props.set_base("energia", 50.0)
	var hp0 := b.props.num("integridade")
	var shot := _shot(w, s.a, 80.0, Vector3(5, 1.5, 0), Vector3(30, 0, 0), {"natureza": "energia"})
	_run(w, 0.5)
	check(shot.removed, "o tiro sumiu nele")
	near(b.props.num("integridade"), hp0, 0.01, "sem dano")
	check(b.props.num("energia") >= 89.0, "ganhou metade da energia (%.1f)" % b.props.num("energia"))
	check("absorveu" in str(w.interactions.log[-1].motivo), "motivo: %s" % w.interactions.log[-1].motivo)
	w.dispose()
