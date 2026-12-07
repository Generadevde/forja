extends ForjaTest
## Fase 2 — portão do cap. 11: dez arquétipos feitos só de dados (nenhum script por personagem),
## cada um com pelo menos três aplicações, e cada aplicação testada por EFEITO real na simulação.

const ARQUETIPOS := ["gravitar", "brasa_geada", "rajada", "mente_de_ferro", "chamador",
	"muda", "espelho", "limiar", "raiz_viva", "ampulheta"]


func _w() -> SimWorld:
	return make_world()


func _hero(w: SimWorld, id: String, pos: Vector3 = Vector3.ZERO, team: int = 0) -> EntityState:
	var e := w.spawn("base:entidade." + id, pos, team, "nenhum")
	# Energia farta e estável: o teste mede o efeito do verbo, não a economia.
	e.props.set_base("energia_max", 5000.0)
	e.props.set_base("energia", 5000.0)
	e.facing = Vector3.FORWARD
	e.intent.aim_dir = Vector3.FORWARD
	return e


func _dummy(w: SimWorld, pos: Vector3, team: int = 1, id: String = "base:entidade.jhon_black") -> EntityState:
	var t := w.spawn(id, pos, team, "nenhum")
	t.facing = Vector3.BACK
	return t


func _aim(e: EntityState, p: Vector3) -> void:
	e.intent.aim_point = p
	var from := e.socket("mao_d")
	e.intent.aim_dir = (p - from).normalized() if p.distance_to(from) > 0.01 else Vector3.FORWARD


## Executa a aplicação favorita 'slot' como um jogador faria (pressiona, segura, solta).
func _app(w: SimWorld, e: EntityState, slot: int, hold: float = 0.0) -> void:
	e.intent.app_slot = slot
	e.intent.app_pressed = true
	var holding := hold > 0.0
	run_for(w, maxf(hold, 1.0 / 60.0), func(_i: int) -> void: e.intent.app_held = holding)
	e.intent.app_held = false
	e.intent.app_released = true
	run_for(w, 1.0 / 60.0)
	e.intent.app_released = false


func _app_index(e: EntityState, id: String) -> int:
	var p := e.power()
	for i in p.apps.size():
		if str(p.apps[i].get("id", "")) == id:
			return i
	return -1


func test_portao_dez_arquetipos_so_dados() -> void:
	var reg := make_registry()
	var n := 0
	for id in ARQUETIPOS:
		var d := reg.get_def("base:entidade." + id)
		check(not d.is_empty(), "arquétipo %s existe" % id)
		if d.is_empty():
			continue
		n += 1
		check(not d.has("script") and not d.has("codigo"), "%s não tem script próprio" % id)
		var w := SimWorld.new(reg)
		var e := w.spawn(d, Vector3.ZERO, 0)
		check(e.power() != null, "%s tem poder" % id)
		if e.power() == null:
			continue
		check(e.power().report.is_empty(), "%s compila sem problemas: %s" % [id, e.power().report])
		check(e.power().apps.size() >= 3, "%s tem ≥3 aplicações (%d)" % [id, e.power().apps.size()])
		w.dispose()
	eq(n, 10, "dez arquétipos presentes")


func test_gravitacional() -> void:
	var w := _w()
	var g := _hero(w, "gravitar")
	var t := _dummy(w, Vector3(0, 0, -8))
	# Poço: campo de atração 3 m ao lado do alvo puxa-o para lá.
	_aim(g, Vector3(3, 1, -8))
	_app(w, g, _app_index(g, "poco"))
	run_for(w, 1.0)
	check(t.position.x > 0.8, "poço puxa o alvo (x = %.2f)" % t.position.x)
	# Onda: repulsão em volta de si afasta quem está perto.
	var w2 := _w()
	var g2 := _hero(w2, "gravitar")
	var t2 := _dummy(w2, Vector3(0, 0, -2.5))
	var d0 := g2.position.distance_to(t2.position)
	_app(w2, g2, _app_index(g2, "onda"))
	run_for(w2, 0.6)
	check(g2.position.distance_to(t2.position) > d0 + 1.0, "onda afasta (%.1f → %.1f)" % [d0, g2.position.distance_to(t2.position)])
	# Esmagar: campo de estado aplica 'esmagado'.
	var w3 := _w()
	var g3 := _hero(w3, "gravitar")
	var t3 := _dummy(w3, Vector3(0, 0, -7))
	_aim(g3, t3.center())
	_app(w3, g3, _app_index(g3, "esmagar"))
	run_for(w3, 0.6)
	check(t3.statuses.has("esmagado"), "esmagar aplica o estado esmagado")
	check(t3.props.num("velocidade") < float(t3.props.base["velocidade"]), "esmagado reduz velocidade")
	# Elevar: gravidade direcional para cima tira o alvo do chão.
	var w4 := _w()
	var g4 := _hero(w4, "gravitar")
	var t4 := _dummy(w4, Vector3(0, 0, -7))
	_aim(g4, t4.center())
	_app(w4, g4, _app_index(g4, "elevar"))
	var top := [0.0]
	run_for(w4, 1.0, func(_i: int) -> void: top[0] = maxf(top[0], t4.position.y))
	check(top[0] > 0.5, "elevar levanta o alvo (altura máx. %.2f)" % top[0])
	# Levitar: a própria gravidade cai.
	_app(w4, g4, _app_index(g4, "levitar"))
	check(g4.props.num("gravidade_mult") < 0.5, "levitar reduz a própria gravidade")
	for x in [w, w2, w3, w4]:
		(x as SimWorld).dispose()


func test_elemental_estados_e_interacoes() -> void:
	var w := _w()
	var h := _hero(w, "brasa_geada")
	var t := _dummy(w, Vector3(0, 0, -7))
	var i0 := t.props.num("integridade")
	_aim(h, t.center())
	_app(w, h, _app_index(h, "bola"), 0.3)
	run_for(w, 0.8)
	check(t.statuses.has("queimando"), "bola de fogo deixa queimando")
	var i1 := t.props.num("integridade")
	check(i1 < i0, "bola de fogo causa dano")
	run_for(w, 1.0)
	check(t.props.num("integridade") < i1, "queimando causa dano ao longo do tempo")
	# Gelo: três acertos de resfriado → congelado (ao_atingir_pilhas), e fogo cancela o gelo.
	var w2 := _w()
	var h2 := _hero(w2, "brasa_geada")
	var t2 := _dummy(w2, Vector3(0, 0, -6))
	_aim(h2, t2.center())
	for k in 3:
		_app(w2, h2, _app_index(h2, "lanca_gelo"), 0.2)
		run_for(w2, 0.6)
	check(t2.statuses.has("congelado"), "três lanças de gelo congelam (estados: %s)" % [t2.statuses.keys()])
	check(w2.status.blocks(t2, "mover"), "congelado impede mover")
	_app(w2, h2, _app_index(h2, "bola"), 0.2)
	run_for(w2, 0.6)
	check(not t2.statuses.has("congelado") and t2.statuses.has("queimando"), "fogo derrete o gelo (estados: %s)" % [t2.statuses.keys()])
	# Muralha de gelo e chão em chamas.
	_app(w2, h2, _app_index(h2, "muralha"), 0.3)
	var walls := w2.masses_of(h2.power(), ["ancorada"])
	check(walls.size() == 1 and walls[0].blocks(), "muralha de gelo ancorada que bloqueia")
	var w3 := _w()
	var h3 := _hero(w3, "brasa_geada")
	var t3 := _dummy(w3, Vector3(0, 0, -6))
	_aim(h3, t3.center())
	_app(w3, h3, _app_index(h3, "chamas"))
	run_for(w3, 0.7)
	check(t3.statuses.has("queimando"), "chão em chamas aplica queimando a quem está na área")
	for x in [w, w2, w3]:
		(x as SimWorld).dispose()


func test_velocista() -> void:
	var w := _w()
	var v := _hero(w, "rajada")
	var s0 := v.props.num("velocidade")
	_app(w, v, _app_index(v, "disparada"))
	check(v.props.num("velocidade") > s0 * 2.0, "disparada multiplica a velocidade")
	# Investida: atravessa a distância e acerta quem está no caminho, sem atravessar por túnel.
	var w2 := _w()
	var v2 := _hero(w2, "rajada")
	var t := _dummy(w2, Vector3(0, 0, -6))
	var i0 := t.props.num("integridade")
	_aim(v2, t.center())
	_app(w2, v2, _app_index(v2, "investida"))
	run_for(w2, 0.5)
	check(t.props.num("integridade") < i0, "investida causa dano no caminho")
	check(v2.position.distance_to(Vector3.ZERO) > 3.0, "investida desloca o corpo (%.1f m)" % v2.position.length())
	# Passo relâmpago: teleporte até o ponto, parando antes de obstáculos.
	var w3 := _w()
	var v3 := _hero(w3, "rajada")
	_aim(v3, Vector3(0, 1, -10))
	_app(w3, v3, _app_index(v3, "passo"))
	check(v3.position.z < -7.0, "passo leva ao ponto (z = %.1f)" % v3.position.z)
	# Reflexos: o próprio tempo corre mais rápido (mesmo relógio, escala local).
	_app(w3, v3, _app_index(v3, "reflexos"))
	run_for(w3, 1.0 / 60.0)
	check(v3.time_scale > 1.5, "reflexos aceleram o tempo próprio (%.2f)" % v3.time_scale)
	for x in [w, w2, w3]:
		(x as SimWorld).dispose()


func test_telecinetico() -> void:
	var w := _w()
	var m := _hero(w, "mente_de_ferro")
	var rock := w.spawn("base:entidade.rocha", Vector3(0, 0, -5), 2)
	var t := _dummy(w, Vector3(6, 0, -3))
	var i0 := t.props.num("integridade")
	_aim(m, rock.center())
	# Segura: agarra; ao soltar, arremessa na direção da mira (agora o alvo).
	m.intent.app_slot = _app_index(m, "arremesso")
	m.intent.app_pressed = true
	run_for(w, 0.5, func(_i: int) -> void: m.intent.app_held = true)
	check(rock.held_by_uid == m.uid, "agarrar prende a rocha")
	var held_pos := rock.position
	check(held_pos.distance_to(m.position) < 4.5, "rocha sustentada à frente (%.1f m)" % held_pos.distance_to(m.position))
	_aim(m, t.center())
	m.intent.app_held = false
	m.intent.app_released = true
	run_for(w, 1.0)
	check(rock.held_by_uid == 0, "soltar libera a rocha")
	check(t.props.num("integridade") < i0, "rocha arremessada causa dano ao colidir")
	# Pessoas pesadas demais não são agarradas (massa máxima é parâmetro).
	var w2 := _w()
	var m2 := _hero(w2, "mente_de_ferro")
	var heavy := _dummy(w2, Vector3(0, 0, -4))
	heavy.props.set_base("massa", 50.0)
	_aim(m2, heavy.center())
	_app(w2, m2, _app_index(m2, "arremesso"), 0.3)
	check(heavy.held_by_uid == 0, "massa acima do limite não é agarrada")
	# Empurrão mental: repulsão no ponto mirado.
	var t3 := _dummy(w2, Vector3(4, 0, -6))
	var p0 := t3.position
	_aim(m2, t3.center() + Vector3(-1.0, 0, 0))
	_app(w2, m2, _app_index(m2, "empurrao"))
	run_for(w2, 0.5)
	check(t3.position.distance_to(p0) > 1.0, "empurrão mental desloca o alvo")
	# Escudo cinético: desvia projéteis que chegam.
	var w3 := _w()
	var m3 := _hero(w3, "mente_de_ferro")
	_app(w3, m3, _app_index(m3, "escudo"))
	check(w3.effects.fields.size() == 1 and str(w3.effects.fields[0].seguir) == "conjurador", "escudo cinético segue o conjurador")
	for x in [w, w2, w3]:
		(x as SimWorld).dispose()


func test_invocador() -> void:
	var w := _w()
	var c := _hero(w, "chamador")
	_app(w, c, _app_index(c, "guerreiros"))
	var s := w.effects.summons_of(c)
	eq(s.size(), 2, "invoca dois guerreiros")
	check(s.size() > 0 and s[0].controller == "ia" and s[0].team == c.team, "invocações lutam pela IA, do lado do conjurador")
	_app(w, c, _app_index(c, "guerreiros"))
	_app(w, c, _app_index(c, "guerreiros"))
	check(w.effects.summons_of(c).size() <= 4, "limite de invocações ativas respeitado (%d)" % w.effects.summons_of(c).size())
	_app(w, c, _app_index(c, "torre"))
	var towers := 0
	for e in w.effects.summons_of(c):
		if e.def_id == "base:entidade.torre_arcana":
			towers += 1
	eq(towers, 1, "torre arcana invocada")
	# Sacrifício: as invocações explodem e ferem inimigos próximos.
	var enemy := _dummy(w, c.socket("frente") + Vector3(0, 0, -1.0))
	var i0 := enemy.props.num("integridade")
	_app(w, c, _app_index(c, "sacrificio"))
	run_for(w, 0.1)
	eq(w.effects.summons_of(c).size(), 0, "sacrifício desfaz as invocações")
	check(enemy.props.num("integridade") < i0, "explosão do sacrifício causa dano")
	# Invocações somem quando o conjurador cai.
	_app(w, c, _app_index(c, "guerreiros"))
	check(w.effects.summons_of(c).size() > 0, "invocou de novo")
	w.combat.damage(c, 1.0e6, enemy, "energia", "teste")
	run_for(w, 0.2)
	eq(w.effects.summons_of(c).size(), 0, "conjurador derrotado → invocações somem")
	w.dispose()


func test_metamorfo() -> void:
	var w := _w()
	var m := _hero(w, "muda")
	m.props.set_base("integridade", m.props.max_value("integridade") * 0.5)
	var frac := m.props.num("integridade") / m.props.max_value("integridade")
	_app(w, m, _app_index(m, "colosso"))
	eq(m.form, "colosso", "assumiu a forma colosso")
	check(m.height > 2.5, "corpo do colosso maior (%.1f m)" % m.height)
	near(m.props.num("integridade") / m.props.max_value("integridade"), frac, 0.02, "fração de integridade preservada")
	check(m.props.max_value("integridade") > 900.0, "integridade máxima do colosso")
	check(m.power() != null and m.power().def.id == "base:poder.metamorfose", "identidade e poder preservados")
	_app(w, m, _app_index(m, "fera"))
	eq(m.form, "fera", "troca direta colosso → fera")
	check(m.props.num("velocidade") > 10.0, "fera é veloz")
	_app(w, m, _app_index(m, "fera"))
	eq(m.form, "", "repetir a forma volta ao normal")
	near(m.height, 1.78, 0.01, "altura original restaurada")
	_app(w, m, _app_index(m, "miudo"))
	check(m.height < 1.0 and m.radius < 0.42, "forma miúda menor")
	w.dispose()


func test_copiador() -> void:
	var w := _w()
	var c := _hero(w, "espelho")
	var g := _dummy(w, Vector3(0, 0, -6), 1, "base:entidade.gravitar")
	_aim(c, g.center())
	_app(w, c, _app_index(c, "copiar"))
	eq(c.powers.size(), 2, "ganhou a cópia")
	check(c.power().def.get("copia_de", "") == "base:poder.gravidade", "poder ativo é a cópia da gravidade")
	# A cópia funciona com os mesmos verbos do original.
	var t := _dummy(w, Vector3(0, 0, -3))
	_app(w, c, _app_index(c, "onda"))
	run_for(w, 0.5)
	check(t.position.distance_to(c.position) > 4.0, "a onda copiada empurra")
	# Trocar volta ao próprio poder; a cópia expira sozinha.
	w.switch_power(c)
	eq(c.power().def.id, "base:poder.copia", "trocar volta ao poder original")
	# Copiar um copiador não traz o verbo de cópia (sem recursão) e cópias não são copiáveis.
	var c2 := _dummy(w, Vector3(5, 0, 0), 1, "base:entidade.espelho")
	_aim(c, c2.center())
	_app(w, c, _app_index(c, "copiar"))
	eq(c.powers.size(), 2, "poder marcado como não copiável é recusado (mantém só a cópia anterior)")
	var w2 := _w()
	var a := _hero(w2, "espelho")
	var b := _dummy(w2, Vector3(0, 0, -5), 1, "base:entidade.jhon_black")
	_aim(a, b.center())
	_app(w2, a, _app_index(a, "copiar"))
	var cp := a.power()
	cp.expires_in = 0.2
	run_for(w2, 0.4)
	eq(a.powers.size(), 1, "a cópia expira")
	for x in [w, w2]:
		(x as SimWorld).dispose()


func test_portalista() -> void:
	var w := _w()
	var l := _hero(w, "limiar")
	_aim(l, Vector3(10, 1, -10))
	_app(w, l, _app_index(l, "atalho"))
	eq(w.effects.portals.size(), 1, "atalho liga um par de portais")
	if w.effects.portals.is_empty():
		w.dispose()
		return
	# Quem atravessa a primeira extremidade sai pela segunda.
	var a: Dictionary = w.effects.portals[0].a
	var b: Dictionary = w.effects.portals[0].b
	var start: Vector3 = (a.pos as Vector3) + (a.n as Vector3) * 2.5
	var walker := _dummy(w, Vector3(start.x, 0, start.z), 1)
	var crossed := [false]
	run_for(w, 1.0, func(_i: int) -> void:
		if not crossed[0]:
			walker.velocity = -(a.n as Vector3) * 8.0
		if Vector2(walker.position.x, walker.position.z).distance_to(Vector2(b.pos.x, b.pos.z)) < 2.5:
			crossed[0] = true)
	check(crossed[0], "atravessou o portal e saiu no outro lado (posição %s, B em %s)" % [walker.position, b.pos])
	# Disparo e fechar.
	_app(w, l, _app_index(l, "fechar"))
	eq(w.effects.portals.size(), 0, "fechar desfaz os portais")
	w.dispose()


func test_regenerador() -> void:
	var w := _w()
	var r := _hero(w, "raiz_viva")
	var mx := r.props.max_value("integridade")
	r.props.set_base("integridade", mx * 0.3)
	var i0 := r.props.num("integridade")
	_app(w, r, _app_index(r, "cura"))
	check(r.props.num("integridade") > i0 + 100.0, "cura rápida recupera")
	var i1 := r.props.num("integridade")
	_app(w, r, _app_index(r, "regenerar"), 1.0)
	check(r.props.num("integridade") > i1 + 40.0, "regenerar converte energia em integridade")
	# Fator de cura passivo: só depois de alguns segundos sem dano.
	r.props.set_base("integridade", mx * 0.3)
	r.last_damage_time = w.clock.time
	var i2 := r.props.num("integridade")
	run_for(w, 1.0)
	near(r.props.num("integridade"), i2, 4.0, "sem cura passiva logo após o dano (só a regeneração natural)")
	run_for(w, 3.0)
	check(r.props.num("integridade") > i2 + 15.0, "fator de cura age após 3 s sem dano")
	# Drenar: dano no alvo, cura em si.
	var t := _dummy(w, Vector3(0, 0, -1.8))
	var ti := t.props.num("integridade")
	r.props.set_base("integridade", mx * 0.3)
	var i3 := r.props.num("integridade")
	_aim(r, t.center())
	_app(w, r, _app_index(r, "dreno"))
	check(t.props.num("integridade") < ti, "drenar causa dano")
	check(r.props.num("integridade") > i3, "drenar devolve integridade")
	# Último recurso: evita a derrota uma vez por luta.
	w.combat.damage(r, 1.0e5, t, "energia", "teste")
	run_for(w, 1.0 / 60.0)
	check(r.is_active(), "último recurso evita a primeira derrota (estado %s)" % r.state)
	w.combat.damage(r, 1.0e5, t, "energia", "teste")
	run_for(w, 1.0 / 60.0)
	check(not r.is_active(), "segunda derrota acontece")
	w.dispose()


func test_temporal() -> void:
	var w := _w()
	var a := _hero(w, "ampulheta")
	var t := _dummy(w, Vector3(0, 0, -7))
	_aim(a, t.center())
	_app(w, a, _app_index(a, "bolha"))
	run_for(w, 1.0 / 60.0)
	near(t.time_scale, 0.25, 0.01, "bolha lenta: alvo a 25%")
	near(a.time_scale, 1.0, 0.01, "conjurador fora da bolha segue normal")
	# Um projétil entrando na bolha desacelera (mesmo relógio, escala local).
	_app(w, a, _app_index(a, "acelerar"))
	run_for(w, 1.0 / 60.0)
	check(a.time_scale > 1.5, "acelerar o próprio tempo (%.2f)" % a.time_scale)
	# Instante parado.
	var w2 := _w()
	var a2 := _hero(w2, "ampulheta")
	var t2 := _dummy(w2, Vector3(0, 0, -6))
	_aim(a2, t2.center())
	_app(w2, a2, _app_index(a2, "instante"))
	run_for(w2, 1.0 / 60.0)
	check(t2.time_scale < 0.05, "instante quase parado (%.3f)" % t2.time_scale)
	# Retorno: volta posição e integridade de ~3 s atrás (só o próprio corpo).
	var w3 := _w()
	var a3 := _hero(w3, "ampulheta")
	var other := _dummy(w3, Vector3(5, 0, 0))
	run_for(w3, 0.5)
	var p0 := a3.position
	var i0 := a3.props.num("integridade")
	run_for(w3, 2.5, func(_i: int) -> void: a3.intent.move = Vector2(0, 1))
	a3.intent.move = Vector2.ZERO
	w3.combat.damage(a3, 200.0, other, "energia", "teste")
	other.position = Vector3(9, 0, 0)
	check(a3.position.distance_to(p0) > 3.0, "andou antes do retorno")
	_app(w3, a3, _app_index(a3, "retorno"))
	check(a3.position.distance_to(p0) < 1.5, "retorno volta à posição de 3 s atrás (%.2f m)" % a3.position.distance_to(p0))
	check(a3.props.num("integridade") > i0 - 60.0, "retorno restaura a integridade")
	near(other.position.x, 9.0, 0.01, "retorno não mexe nos outros (escopo restrito)")
	for x in [w, w2, w3]:
		(x as SimWorld).dispose()


## A IA joga cada arquétipo pelas dicas dos dados (mesmos verbos e aplicações do jogador).
func test_ia_usa_os_arquetipos() -> void:
	var reg := make_registry()
	var report := PackedStringArray()
	for id in ARQUETIPOS:
		var w := SimWorld.new(reg)
		w.ai = CombatAI.new(7)
		w.rules = ContentRegistry.deep_merge(w.rules, {"evolucao": {"ativa": false}})  # isola a IA da maestria do oponente
		var a := w.spawn("base:entidade." + id, Vector3(-7, 0, 0), 0, "ia")
		var b := w.spawn("base:entidade.jhon_black", Vector3(7, 0, 0), 1, "ia")
		w.spawn("base:entidade.rocha", Vector3(-3, 0, 3), 2)
		w.spawn("base:entidade.caixote", Vector3(-2, 0, -4), 2)
		var dealt := [0.0]
		w.bus.damaged.connect(func(_t: EntityState, amount: float, src: EntityState, _c: String) -> void:
			if src == a or (src != null and src.summoner_uid == a.uid):
				dealt[0] += amount)
		for i in 30 * 25:
			w.step(w.clock.step(1.0 / 30.0))
			if not b.is_active() or not a.is_active():
				break
		var used := {}
		for p in a.powers:
			for v in p.uses:
				used[v] = int(p.uses[v])
		report.append("%s: %s, dano %.0f" % [id, used, dealt[0]])
		check(used.size() >= 2, "IA usa ≥2 verbos de %s (%s)" % [id, used])
		check(dealt[0] > 0.0, "IA com %s causa dano (%s)" % [id, used])
		w.dispose()
	print("    IA × arquétipos: " + " | ".join(report))
