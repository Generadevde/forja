extends ForjaTest
## UV 3 — simulação em várias escalas (Anexo VI §201): cada instância em UM nível (corpo inteiro,
## vista de longe, distante); a vida distante avança enquanto se joga, uma região por vez, sem tocar
## em quem está de corpo inteiro; população agregada por lugar (comida, segurança, humor) com
## consequências que ficam (cerco, violência); indicadores do mundo; tudo salvo e recarregado.

const ROOT := "user://teste_multiescala"


func _session(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	var store := WorldStore.open("base:universo.exemplos", ROOT, 2026, "epico", "planeta")
	store.save_meta()
	return UniverseSession.open(reg, "base:universo.exemplos", ROOT)


func test_um_nivel_por_instancia() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var near_home := s.add_instance("base:entidade.aprendiz", "varn")
	var far_away := s.add_instance("base:entidade.aprendiz", "geleira_ossa")
	var walker := s.add_instance("base:entidade.aprendiz", "varn")
	var r := s.start_travel(walker, "bosque_antigo")
	check(bool(r.ok), "partiu")
	var ms := Multiscale.new(s)
	var focus := PlanetMath.of(s.region_planet("varn").dir)
	var lv := ms.classify(focus, {}, {})
	eq(int(lv[near_home]), 1, "quem mora perto: visto de longe (nível 1)")
	eq(int(lv[far_away]), 2, "quem mora em outro continente: distante (nível 2)")
	eq(int(lv[walker]), 1, "quem viaja perto: nível 1")
	lv = ms.classify(focus, {walker: true}, {"varn": true})
	eq(int(lv[walker]), 0, "de corpo inteiro: nível 0")
	eq(int(lv[near_home]), 0, "região de corpo inteiro: nível 0")
	eq(lv.size(), s.instances().size(), "cada instância em exatamente um nível")
	eq(int(ms.stats.nivel0) + int(ms.stats.nivel1) + int(ms.stats.nivel2), s.instances().size(), "contagem fecha")


func test_vida_distante_anda_enquanto_se_joga() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var far_away := s.add_instance("base:entidade.aprendiz", "geleira_ossa")
	var home := s.add_instance("base:entidade.aprendiz", "varn")
	s._advance_clock(3.0 * 86400.0)           # três dias se passaram (jogando, sem "passar o tempo")
	var ms := Multiscale.new(s)
	var focus := PlanetMath.of(s.region_planet("varn").dir)
	var t_home := float(s.instances()[home].get("sim_ate", 0.0))
	var events := []
	for k in 3:
		events.append_array(ms.tick(5.0, focus, {}, {"varn": true}))
	near(float(s.instances()[far_away].sim_ate), s.now(), 1.0, "a geleira viveu os três dias (sozinha, uma região por vez)")
	near(float(s.instances()[home].get("sim_ate", 0.0)), t_home, 0.001, "Varn está de corpo inteiro: a simulação distante não a toca")
	check(events.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "regiao_avancou" and str(e.regiao) == "geleira_ossa"), "registrado que a região avançou")
	var again := ms.tick(5.0, focus, {}, {"varn": true}).filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "regiao_avancou")
	eq(again.size(), 0, "sem dia pendente, nada roda de novo")


func test_populacao_agregada_e_consequencias() -> void:
	var reg := make_registry()
	var s := _session(reg)
	var pop := Multiscale.ensure_population(s)
	eq(pop.size(), s.regions().size(), "toda região tem população agregada")
	var varn: Dictionary = pop.varn
	eq(int(varn.populacao), int(s.region_planet("varn").populacao), "a população vem do lugar no planeta")
	eq(str(varn.estado), "tranquila", "começa tranquila")
	# Um cerco: comida acaba aos poucos, a cidade fica sitiada e depois com fome.
	var bl := s.add_blockade(PlanetMath.of(s.region_planet("varn").dir), 1500.0, "cerco")
	s.advance(24.0 * 2.0, 1)
	eq(str(pop.varn.estado).begins_with("sitiada"), true, "dois dias de cerco: sitiada (%s)" % pop.varn.estado)
	s.advance(24.0 * 12.0, 2)
	eq(str(pop.varn.estado), "sitiada e com fome", "duas semanas: com fome (comida %.2f)" % float(pop.varn.comida))
	var n_siege := int(pop.varn.populacao)
	s.remove_blockade(bl)
	s.advance(24.0 * 30.0, 3)
	check(not str(pop.varn.estado).begins_with("sitiada"), "cerco levantado: deixa de ser sitiada (%s)" % pop.varn.estado)
	check(float(pop.varn.comida) > 0.5, "a comida volta (%.2f)" % float(pop.varn.comida))
	check(n_siege <= int(pop.ruinas_kael.populacao) * 1000, "população é número inteiro (%d)" % n_siege)
	check(s.state.data.cronologia.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "populacao"), "mudanças de estado na crônica")
	# Violência perto de um lugar assusta; o susto passa.
	Multiscale.note_violence(s, "bosque_antigo", 0.7)
	eq(str(pop.bosque_antigo.estado), "assustada", "explosões perto: assustada")
	s.advance(24.0 * 10.0, 4)
	check(str(pop.bosque_antigo.estado) != "assustada", "o susto passa (%s)" % pop.bosque_antigo.estado)
	# Indicadores do mundo, e tudo volta igual ao reabrir.
	var ind: Dictionary = s.state.data.indicadores
	check(int(ind.populacao) > 0 and int(ind.personagens) == s.instances().size(), "indicadores do mundo (%s habitantes)" % ind.populacao)
	eq(s.save(), OK, "salvo")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var back: Dictionary = Multiscale.ensure_population(s2).varn
	var same := true
	for k in pop.varn:
		var a: Variant = pop.varn[k]
		var b: Variant = back.get(k)
		if typeof(a) in [TYPE_INT, TYPE_FLOAT]:
			same = same and absf(float(a) - float(b)) < 1e-9
		else:
			same = same and a == b
	check(same, "população agregada salva e reaberta igual")


func test_tempo_grande_igual_ao_picado_na_populacao() -> void:
	var reg := make_registry()
	var s := _session(reg)
	s.add_blockade(PlanetMath.of(s.region_planet("varn").dir), 1500.0, "cerco")
	var a: Dictionary = Multiscale.ensure_population(s).varn.duplicate()
	s._advance_clock(5.0 * 86400.0)
	Multiscale.advance_aggregates(s)
	var once: Dictionary = Multiscale.ensure_population(s).varn.duplicate()
	var s2 := _session(reg)
	s2.add_blockade(PlanetMath.of(s2.region_planet("varn").dir), 1500.0, "cerco")
	Multiscale.ensure_population(s2)
	for k in 40:
		s2._advance_clock(5.0 * 86400.0 / 40.0)
		Multiscale.advance_aggregates(s2)
	var many: Dictionary = Multiscale.ensure_population(s2).varn
	near(float(once.comida), float(many.comida), 0.0001, "comida igual em um passo ou em 40")
	eq(int(once.populacao), int(many.populacao), "população igual")
	check(float(once.comida) < float(a.comida), "e mudou de fato")
