extends ForjaTest
## Anexo mestre, seção 09: reprodução do relato de teste com as MESMAS intenções do teclado/mouse.
## Cada caso diz o que aconteceu; falha = defeito real confirmado.

func _w() -> Array:
	var w := make_world()
	var j := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "jogador")
	var d := w.spawn("base:entidade.boneco", Vector3(0, 0, -10), 1, "nenhum")
	j.facing = Vector3.FORWARD
	return [w, j, d]


## Um quadro com as intenções dadas (como o arena._gather_input faria).
func _frame(w: SimWorld, j: EntityState, f: Callable) -> void:
	j.intent.aim_dir = Vector3.FORWARD
	j.intent.aim_point = j.center() + Vector3.FORWARD * 20.0
	f.call(j.intent)
	w.step(w.clock.step(1.0 / 60.0))


func _hold_rmb(w: SimWorld, j: EntityState, seconds: float) -> void:
	_frame(w, j, func(it: ControlIntent) -> void:
		it.channel_pressed = true
		it.channel_held = true)
	for k in int(seconds * 60.0):
		_frame(w, j, func(it: ControlIntent) -> void: it.channel_held = true)
	_frame(w, j, func(it: ControlIntent) -> void:
		it.channel_held = false
		it.channel_released = true)


func _tap_rmb(w: SimWorld, j: EntityState) -> void:
	_hold_rmb(w, j, 0.0)


func _held_mass(j: EntityState) -> EnergyMass:
	var p := j.power()
	return p.held_mass if p != null and p.held_mass != null and not p.held_mass.removed else null


## "Tentei moldar uma lança sem resultado": modo livre, verbo a verbo, como na roda (Q).
func test_moldar_lanca_no_modo_livre() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var j: EntityState = x[1]
	var d: EntityState = x[2]
	_frame(w, j, func(it: ControlIntent) -> void: it.select_verb = "condensar")
	_hold_rmb(w, j, 1.0)
	var m := _held_mass(j)
	check(m != null, "condensar (segurar o direito) deixa uma massa na mão")
	_frame(w, j, func(it: ControlIntent) -> void: it.select_verb = "moldar")
	_tap_rmb(w, j)
	m = _held_mass(j)
	check(m != null, "depois de moldar, a massa continua na mão")
	var shape := m.shape if m != null else ""
	print("    moldar sem forma escolhida → forma '%s'" % shape)
	# O relato: escolher "moldar" querendo lança. Sem dizer a forma, moldar alterna; a 1ª troca
	# precisa dar uma forma visível diferente de esfera, e repetir precisa chegar na lança.
	var tries := 0
	while m != null and m.shape != "lanca" and tries < 6:
		_tap_rmb(w, j)
		m = _held_mass(j)
		tries += 1
	check(m != null and m.shape == "lanca", "apertar moldar de novo chega na lança (%d toques)" % (tries + 1))
	_frame(w, j, func(it: ControlIntent) -> void: it.select_verb = "projetar")
	var hp0 := d.props.num("integridade")
	_tap_rmb(w, j)
	run_for(w, 1.5)
	check(d.props.num("integridade") < hp0, "a lança projetada acerta o boneco a 10 m")
	w.dispose()


## A aplicação pronta (tecla 2 = Lança) do começo ao fim.
func test_aplicacao_lanca() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var j: EntityState = x[1]
	var d: EntityState = x[2]
	var slot := -1
	for i in j.power().apps.size():
		if str(j.power().apps[i].id) == "lanca":
			slot = i
	check(slot >= 0, "a aplicação Lança existe")
	var hp0 := d.props.num("integridade")
	_frame(w, j, func(it: ControlIntent) -> void:
		it.app_slot = slot
		it.app_pressed = true
		it.app_held = true)
	for k in 70:
		_frame(w, j, func(it: ControlIntent) -> void:
			it.app_slot = slot
			it.app_held = true)
	_frame(w, j, func(it: ControlIntent) -> void:
		it.app_slot = slot
		it.app_released = true)
	run_for(w, 1.5)
	check(d.props.num("integridade") < hp0, "segurar e soltar a tecla da Lança acerta o boneco")
	w.dispose()


## "Um poder prende o personagem": depois de cada verbo (segurar, soltar, cancelar, levar dano,
## esquivar), o personagem precisa voltar a andar.
func test_nenhum_verbo_prende() -> void:
	for v in ["condensar", "projetar", "revestir", "moldar", "sustentar", "redirecionar", "dissipar", "detonar"]:
		for ending in ["soltar", "cancelar", "dano", "esquiva"]:
			var x := _w()
			var w: SimWorld = x[0]
			var j: EntityState = x[1]
			var vv: String = v
			_frame(w, j, func(it: ControlIntent) -> void: it.select_verb = vv)
			_frame(w, j, func(it: ControlIntent) -> void:
				it.channel_pressed = true
				it.channel_held = true)
			for k in 40:
				_frame(w, j, func(it: ControlIntent) -> void: it.channel_held = true)
			match ending:
				"soltar":
					_frame(w, j, func(it: ControlIntent) -> void: it.channel_released = true)
				"cancelar":
					_frame(w, j, func(it: ControlIntent) -> void: it.cancel = true)
				"dano":
					w.combat.damage(j, 60.0, x[2], "impacto", "teste")
					_frame(w, j, func(it: ControlIntent) -> void: it.channel_released = true)
				"esquiva":
					_frame(w, j, func(it: ControlIntent) -> void:
						it.dash_pressed = true
						it.channel_released = true)
			run_for(w, 0.3)
			var p0 := j.position
			for k in 45:
				_frame(w, j, func(it: ControlIntent) -> void: it.move = Vector2(1, 0))
			var moved := Vector2(j.position.x - p0.x, j.position.z - p0.z).length()
			check(moved > 1.0, "%s + %s: anda depois (%.2f m em 0,75 s)%s" % [v, ending, moved, "" if moved > 1.0 else " — PRESO: canal=%s estados=%s" % [j.power().channel, j.statuses.keys()]])
			check(j.power().channel.is_empty(), "%s + %s: canal limpo" % [v, ending])
			w.dispose()


## Tocar a tecla da Lança rapidinho (sem segurar): o que acontece?
func test_aplicacao_lanca_tocada() -> void:
	var x := _w()
	var w: SimWorld = x[0]
	var j: EntityState = x[1]
	var d: EntityState = x[2]
	var slot := 1
	var hits := [0.0]
	w.bus.damaged.connect(func(t: EntityState, a: float, _s: EntityState, _c: String) -> void:
		if t == d:
			hits[0] += a)
	_frame(w, j, func(it: ControlIntent) -> void:
		it.app_slot = slot
		it.app_pressed = true
		it.app_held = true)
	_frame(w, j, func(it: ControlIntent) -> void:
		it.app_slot = slot
		it.app_released = true)
	run_for(w, 1.5)
	var hit: bool = hits[0] > 5.0
	print("    lança com a tecla só tocada: %s" % ("acertou (%.0f de dano)" % hits[0] if hit else "quase nada (%.1f de dano)" % hits[0]))
	check(hits[0] >= 20.0, "tocar a tecla da Lança produz uma lança de carga mínima que faz efeito (antes: 8 de dano; agora %.0f)" % hits[0])
	w.dispose()
