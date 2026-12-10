extends ForjaTest
## Projeto Júpiter, etapa 4 (parte 2) — viagens autônomas no PLANETA (Anexo VI §205, §213 item 19).
## Lugares habitados na esfera, regiões do universo ancoradas neles (inclusive em outro continente),
## rotas geodésicas que desviam do que o meio não atravessa, escolha do meio pela duração, posição
## persistente em qualquer momento da viagem, obstáculos que mudam o percurso, fracasso registrado
## e o tempo grande (dias de uma vez) andando igual ao tempo picado.

const ROOT := "user://teste_planeta_viagens"


func _session(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	var store := WorldStore.open("base:universo.exemplos", ROOT, 2026, "epico", "planeta")
	store.save_meta()
	return UniverseSession.open(reg, "base:universo.exemplos", ROOT)


func _chron(s: UniverseSession, kind: String) -> Array:
	return (s.state.data.cronologia as Array).filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == kind)


func test_lugares_no_planeta() -> void:
	var t := PlanetTerrain.new(PlanetSpec.jupiter(), 2026)
	var c := t.find_spawn(t.start_direction()).direction(t.spec)
	var a := PlanetPlaces.new(t).near(c, 12000.0)
	var b := PlanetPlaces.new(PlanetTerrain.new(PlanetSpec.jupiter(), 2026)).near(c, 12000.0)
	check(a.size() >= 5, "há lugares perto do começo (%d)" % a.size())
	eq(a.map(func(s: Dictionary) -> String: return str(s.id) + str(s.nome)), b.map(func(s: Dictionary) -> String: return str(s.id) + str(s.nome)), "mesma seed, mesmos lugares e nomes")
	var bad := 0
	for s in a:
		var d := PlanetMath.of(s.dir)
		if t.height_dir(d) < 3.0 or str(s.bioma) in PlanetPlaces.SEM_LUGAR:
			bad += 1
		check(PlanetMath.angle(d, c) * t.spec.radius() <= 12000.0 + 1.0, "%s dentro do raio" % s.nome)
	eq(bad, 0, "todos em terra firme e em bioma habitável")
	var other := PlanetPlaces.new(PlanetTerrain.new(PlanetSpec.jupiter(), 77)).near(c, 12000.0)
	check(other.is_empty() or str(other[0].get("id", "")) + str(other[0].nome) != str(a[0].id) + str(a[0].nome), "outra seed, outro mundo")


func test_regioes_ancoradas_no_planeta() -> void:
	var reg := make_registry()
	var s := _session(reg)
	check(s.planet != null and s.world == null, "universo no planeta: lugares na esfera")
	var R := s.planet.planet.spec.radius()
	var c := PlanetMath.of(s.planet.meta.centro_planeta.dir)
	for r in s.regions():
		var pl := s.region_planet(str(r.id))
		check(not pl.is_empty(), "%s tem lugar no planeta" % r.nome)
		eq(str(pl.get("nome", "")), str(r.nome), "o lugar leva o nome da região")
	var varn := s.region_planet("varn")
	check(PlanetMath.angle(PlanetMath.of(varn.dir), c) * R < 24000.0, "Varn perto do começo")
	var ice := s.region_planet("geleira_ossa")
	check(str(ice.bioma) == "geleira", "a Geleira de Ossa está numa geleira de verdade (%s)" % ice.bioma)
	var km := PlanetMath.angle(PlanetMath.of(ice.dir), c) * R / 1000.0
	check(km > 1000.0, "longe: outro continente (%.0f km)" % km)
	print("    Geleira de Ossa a %.0f km do começo" % km)
	var again := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	eq(again.region_planet("geleira_ossa").get("id", ""), ice.id, "ao reabrir, o mesmo lugar (gravado, não recalcula)")
	eq(again.region_planet("varn").get("id", ""), varn.id, "Varn também")


func test_rota_a_pe_nao_entra_no_mar() -> void:
	var t := PlanetTerrain.new(PlanetSpec.jupiter(), 2026)
	var c := t.find_spawn(t.start_direction()).direction(t.spec)
	var R := t.spec.radius()
	# O ponto em terra mais longe que se alcança a pé (pelas células grandes do continente).
	var lvl := 8
	var start := PlanetQuadtree.node_at(c, lvl)
	var seen := {PlanetQuadtree.key(int(start.face), lvl, int(start.x), int(start.y)): true}
	var queue := [start]
	var far := c
	var far_d := 0.0
	var pr0 := PlanetRoute.new(t, "terra")
	while not queue.is_empty() and seen.size() < 6000:
		var nd: Dictionary = queue.pop_front()
		var cd := PlanetQuadtree.center_dir(nd)
		var dd := PlanetMath.angle(cd, c) * R
		if dd > far_d and t.gen.elevation(cd) > 50.0:
			far_d = dd
			far = cd
		for k in 4:
			var nb := PlanetQuadtree.neighbor(nd, k)
			var key := PlanetQuadtree.key(int(nb.face), lvl, int(nb.x), int(nb.y))
			if not seen.has(key) and pr0.passable(nb):
				seen[key] = true
				queue.append(nb)
	check(far_d > 300000.0, "o continente tem chão para uma viagem longa (%.0f km)" % (far_d / 1000.0))
	var pr := PlanetRoute.new(t, "terra")
	var t0 := Time.get_ticks_msec()
	var r := pr.plan(c, far)
	var ms := Time.get_ticks_msec() - t0
	check(bool(r.ok), "achou caminho a pé (%s)" % r.get("motivo", ""))
	if not bool(r.ok):
		return
	var L := float(r.comprimento)
	check(L >= far_d - 1.0, "rota (%.0f km) não é menor que o arco (%.0f km)" % [L / 1000.0, far_d / 1000.0])
	check(L <= far_d * 3.0, "nem dá voltas absurdas")
	var wet := 0
	var n := 600
	for k in n + 1:
		if t.gen.elevation(PlanetRoute.point_at(t.spec, r.pontos, L * k / n).dir) < 0.0:
			wet += 1
	check(wet <= n * 0.02, "praticamente nada no mar (%d de %d amostras; células de %.0f km)" % [wet, n, PlanetQuadtree.edge_m(t.spec, PlanetQuadtree.node_at(c, int(r.nivel))) / 1000.0 if int(r.nivel) >= 0 else 0.0])
	check(ms < 8000, "planejado em %d ms" % ms)
	print("    a pé: %.0f km (arco %.0f km), %d pontos, nível %d, %d células, %d ms" % [L / 1000.0, far_d / 1000.0, (r.pontos as Array).size(), int(r.nivel), int(r.expandidos), ms])
	# Pelo ar o mesmo trecho é o arco direto.
	var ra := PlanetRoute.new(t, "ar").plan(c, far)
	near(float(ra.comprimento), far_d, 1.0, "voando: o arco de círculo máximo")


func test_meios_e_voo_intercontinental() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var spec := s.planet.planet.spec
	var walker := s.add_instance("base:entidade.aprendiz", "varn")
	var flyer := s.add_instance("base:entidade.cometa", "varn")
	eq(s.travel_means(s.instances()[walker]).map(func(m: Dictionary) -> String: return str(m.id)), ["a_pe"], "sem voo: só a pé")
	eq(s.travel_means(s.instances()[flyer]).map(func(m: Dictionary) -> String: return str(m.id)), ["a_pe", "voo"], "com voo: a pé ou voando")
	var rw := s.start_travel(walker, "geleira_ossa", "teste")
	if not bool(rw.ok):
		check("sem caminho" in str(rw.erro), "a pé não chega a outro continente — erro honesto: %s" % rw.erro)
	var a := s.planet_dir(flyer)
	var b := PlanetMath.of(s.region_planet("geleira_ossa").dir)
	var r := s.start_travel(flyer, "geleira_ossa", "procura o gelo")
	check(bool(r.ok), "partiu (%s)" % r.get("erro", ""))
	if not bool(r.ok):
		return
	eq(str(r.meio), "voo", "escolheu voar (mais rápido)")
	eq((r.avaliados as Array).size(), 2, "avaliou os dois meios")
	var arc := PlanetMath.angle(a, b) * spec.radius()
	near(float(r.km) * 1000.0, arc, 1.0, "voando, a rota é o arco direto (%.0f km)" % (arc / 1000.0))
	var spd := float(s.instances()[flyer].viagem.velocidade)
	near(float(r.horas), arc / spd / 3600.0, 0.001, "duração = distância ÷ velocidade de cruzeiro")
	check(_chron(s, "viagem").size() >= 1, "partida na crônica")
	eq(str(s.instances()[flyer].regiao), "", "no ar, fora de qualquer região")
	s.advance(float(r.horas) * 0.5, 5)
	var mid := s.planet_dir(flyer)
	near(PlanetMath.angle(a, mid) / PlanetMath.angle(a, b), 0.5, 0.01, "na metade do tempo, na metade do arco")
	near(PlanetMath.dot(PlanetMath.cross(a, b), mid), 0.0, 1e-9, "sobre o círculo máximo")
	eq(s.save(), OK, "salvo no meio do oceano")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(s2.instances()[flyer].has("viagem"), "ao reabrir, continua voando")
	near(PlanetMath.angle(s2.planet_dir(flyer), mid) * spec.radius(), 0.0, 0.01, "exatamente no mesmo ponto")
	s2.advance(float(r.horas) * 0.6, 6)
	eq(str(s2.instances()[flyer].regiao), "geleira_ossa", "chegou à geleira")
	check(not s2.instances()[flyer].has("viagem"), "viagem encerrada")
	near(PlanetMath.angle(s2.planet_dir(flyer), b) * spec.radius(), 0.0, 1.0, "e a posição é a do lugar")
	print("    Varn → Geleira de Ossa voando: %.0f km em %s" % [float(r.km), UniverseSession.duration_text(float(r.horas))])


func test_bloqueio_desvia_e_fracassa() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var spec := s.planet.planet.spec
	var R := spec.radius()
	var who := s.add_instance("base:entidade.aprendiz", "varn")
	var r := s.start_travel(who, "bosque_antigo", "visita")
	check(bool(r.ok), "partiu a pé (%s)" % r.get("erro", ""))
	if not bool(r.ok):
		return
	eq(str(r.meio), "a_pe", "a pé")
	var v: Dictionary = s.instances()[who].viagem
	var L := float(v.comprimento)
	s.advance(float(r.horas) * 0.3, 1)
	# Uma área intransitável no meio do caminho, depois que ele já saiu.
	var block_c: PackedFloat64Array = PlanetRoute.point_at(spec, v.rota, L * 0.6).dir
	var rad := clampf(L * 0.08, 300.0, 1500.0)
	s.add_blockade(block_c, rad, "desabamento na estrada")
	s.advance(float(r.horas) * 0.5, 2)
	var v2: Dictionary = s.instances()[who].get("viagem", {})
	check(not v2.is_empty(), "continua viajando")
	if v2.is_empty():
		return
	eq(int(v2.replanos), 1, "mudou o percurso uma vez")
	eq(_chron(s, "desvio").size(), 1, "desvio na crônica, com o motivo")
	var inside := 0
	var L2 := float(v2.comprimento)
	for k in 401:
		if PlanetMath.angle(PlanetRoute.point_at(spec, v2.rota, L2 * k / 400.0).dir, block_c) * R < rad:
			inside += 1
	eq(inside, 0, "o caminho novo contorna a área")
	s.advance(float(r.horas) * 3.0, 3)
	eq(str(s.instances()[who].regiao), "bosque_antigo", "e chegou mesmo assim")
	# Sem caminho nenhum: destino e casa fechados → fica onde está (posição persistente).
	var r2 := s.start_travel(who, "varn", "volta")
	check(bool(r2.ok), "partiu de volta")
	s.advance(float(r2.horas) * 0.3, 4)
	var here := s.planet_dir(who)
	s.add_blockade(PlanetMath.of(s.region_planet("varn").dir), 4000.0, "cerco")
	s.add_blockade(PlanetMath.of(s.region_planet("bosque_antigo").dir), 4000.0, "incêndio")
	s.advance(float(r2.horas), 5)
	var rec: Dictionary = s.instances()[who]
	check(rec.has("parado") and not rec.has("viagem"), "ficou preso no caminho (sem teletransporte para lugar nenhum)")
	eq(str(rec.regiao), "", "fora de qualquer região")
	check(_chron(s, "fracasso").size() >= 1, "fracasso na crônica")
	var stuck := s.planet_dir(who)
	check(PlanetMath.angle(stuck, here) * R < float(r2.km) * 1000.0, "parado entre a origem e o destino")
	eq(s.save(), OK, "salvo")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	near(PlanetMath.angle(s2.planet_dir(who), stuck) * R, 0.0, 0.01, "a posição de quem parou persiste")
	# Liberado o caminho, ele tenta de novo sozinho.
	for bl in s2.blockades().duplicate():
		s2.remove_blockade(str(bl.id))
	s2.advance(24.0 * 20.0, 6)
	var rec2: Dictionary = s2.instances()[who]
	check(rec2.has("viagem") or str(rec2.regiao) == "varn", "voltou a viajar para onde queria")


func test_tempo_grande_igual_ao_picado() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var a := s.add_instance("base:entidade.cometa", "varn")
	var b := s.add_instance("base:entidade.cometa", "varn")
	var ra := s.start_travel(a, "geleira_ossa")
	var rb := s.start_travel(b, "geleira_ossa")
	check(bool(ra.ok) and bool(rb.ok), "os dois partiram")
	var total := float(ra.horas) * 3600.0 * 0.7
	s.advance_travel(total, {b: true})
	for k in 70:
		s.advance_travel(total / 70.0, {a: true})
	near(float(s.instances()[a].viagem.progresso), float(s.instances()[b].viagem.progresso), 1.0, "um passo de dias = muitos passos pequenos")
	s.add_blockade(PlanetRoute.point_at(s.planet.planet.spec, s.instances()[a].viagem.rota, float(s.instances()[a].viagem.comprimento) * 0.85).dir, 2000.0, "tempestade", ["ar"])
	s.advance_travel(total, {b: true})
	for k in 70:
		s.advance_travel(total / 70.0, {a: true})
	eq(str(s.instances()[a].regiao), "geleira_ossa", "chegou (com desvio no ar)")
	eq(str(s.instances()[b].regiao), "geleira_ossa", "o outro também")
	check(_chron(s, "desvio").size() == 2, "um desvio para cada um (%d)" % _chron(s, "desvio").size())


## §213 item 19: quem viaja aparece de corpo inteiro perto de você, no ponto certo da rota, anda
## pela física seguindo o caminho e, longe de você, volta a ser dado sem perder o progresso.
func test_viajante_de_corpo_inteiro_no_planeta() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var spec := s.planet.planet.spec
	var local := s.add_instance("base:entidade.habitante", "varn", Vector3(4, 0, 3))
	var who := s.add_instance("base:entidade.aprendiz", "varn")
	var r := s.start_travel(who, "bosque_antigo", "visita")
	check(bool(r.ok), "partiu (%s)" % r.get("erro", ""))
	if not bool(r.ok):
		return
	s.advance(float(r.horas) * 0.25, 1)
	var here := s.planet_dir(who)
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(here, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg)
	w.set_terrain(g, Vector2.ZERO)
	var pres := PlanetPresence.new(s, w, fr)
	pres.stream(Vector3.ZERO)
	check(pres.bodies.has(who), "apareceu de corpo inteiro")
	if not pres.bodies.has(who):
		w.dispose()
		return
	var e: EntityState = pres.bodies[who]
	near(Vector2(e.position.x, e.position.z).length(), 0.0, 1.0, "no ponto da rota onde a viagem diz que está")
	near(e.position.y, g.surface_at(e.position.x, e.position.z), 0.2, "em pé no chão")
	eq(e.controller, "rota", "segue a rota sozinho")
	var p0 := float(s.instances()[who].viagem.progresso)
	var dt := 1.0 / 30.0
	for k in 60 * 30:
		w.step(w.clock.step(dt))
		pres.tick(dt, e.position)
	var v: Dictionary = s.instances()[who].viagem
	var p1 := float(v.progresso)
	check(p1 - p0 > 40.0 and p1 - p0 < 200.0, "andou o caminho pela física (%.0f m em 60 s)" % (p1 - p0))
	var on_route: PackedFloat64Array = PlanetRoute.point_at(spec, v.rota, p1).dir
	var body_dir := PlanetMath.normalized(fr.to_global(e.position))
	check(PlanetMath.angle(on_route, body_dir) * spec.radius() < 6.0, "em cima da rota (%.1f m)" % (PlanetMath.angle(on_route, body_dir) * spec.radius()))
	# Assumir o controle no meio do caminho (§205): a rota espera; ao soltar, refaz dali.
	e.controller = "jogador"
	for k in 8 * 30:
		e.intent.move_basis_yaw = 0.0
		e.intent.move = Vector2(1.0, 0.0)
		w.step(w.clock.step(dt))
		pres.tick(dt, e.position)
	near(float(s.instances()[who].viagem.progresso), p1, 0.01, "controlado por você, a viagem não anda sozinha")
	var reps := int(s.instances()[who].viagem.replanos)
	e.controller = "ia"
	w.step(w.clock.step(dt))
	pres.tick(dt, e.position)
	eq(e.controller, "rota", "solto, volta a seguir a rota")
	eq(int(s.instances()[who].viagem.replanos), reps + 1, "com o caminho refeito de onde ficou")
	var start_new: PackedFloat64Array = PlanetMath.of(s.instances()[who].viagem.rota[0])
	check(PlanetMath.angle(start_new, PlanetMath.normalized(fr.to_global(e.position))) * spec.radius() < 2.0, "o caminho novo começa onde ele está")
	v = s.instances()[who].viagem
	p1 = float(v.progresso)
	# Longe de você, volta a ser dado e a viagem continua pelo relógio.
	pres.stream(Vector3(5000.0, 0.0, 0.0))
	check(not pres.bodies.has(who) and not e in w.entities, "saiu do mundo físico")
	near(float(s.instances()[who].viagem.progresso), p1, 0.5, "com o progresso de corpo inteiro")
	s.advance_travel(600.0)
	near(float(s.instances()[who].viagem.progresso), p1 + float(v.velocidade) * 600.0, 1.0, "e segue nos dados")
	# A região: quem mora em Varn aparece quando você chega perto do lugar.
	var varn := pres.local_of(PlanetMath.of(s.region_planet("varn").dir))
	pres.stream(varn)
	check(pres.live.has("varn"), "Varn de corpo inteiro perto do lugar")
	var found := w.entities.filter(func(x: EntityState) -> bool: return str(x.memory.get("inst_id", "")) == local)
	eq(found.size(), 1, "o habitante está lá (uma vez só)")
	if found.size() == 1:
		near(Vector2((found[0] as EntityState).position.x - varn.x - 4.0, (found[0] as EntityState).position.z - varn.z - 3.0).length(), 0.0, 0.5, "na posição dele dentro do lugar")
	pres.stream(varn + Vector3(3000.0, 0.0, 0.0))
	check(not pres.live.has("varn"), "longe, a região volta a ser dado")
	eq(str(s.instances()[local].regiao), "varn", "o habitante continua morando em Varn")
	eq(pres.save(), OK, "universo gravado")
	w.dispose()
