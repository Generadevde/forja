extends ForjaTest
## Era dos Universos Vivos — Etapa 2 (segunda parte): viagens de verdade. Rota a pé pelo
## terreno (sem atravessar água), viagem com duração e posição, chegada com crônica, partidas
## pelos objetivos (com o motivo registrado) e o viajante de corpo inteiro seguindo a rota.

const ROOT := "user://teste_viagens_universos"


func test_rota_evita_agua_e_e_continua() -> void:
	var t := TerrainGenerator.new(2026, 512)
	var places := SettlementGenerator.new(t)
	var rp := RoutePlanner.new(t)
	var ps := places.near(0.0, 0.0, 12000.0)
	check(ps.size() >= 3, "há lugares para ligar (%d)" % ps.size())
	var a: Dictionary = ps[0]
	var tested := 0
	for b in ps.slice(1, 4):
		var t0 := Time.get_ticks_msec()
		var r := rp.route(Vector2(float(a.x), float(a.z)), Vector2(float(b.x), float(b.z)))
		var ms := Time.get_ticks_msec() - t0
		if r.is_empty():
			continue                          # pode não haver caminho a pé (ilha): vazio é a resposta honesta
		tested += 1
		var straight := Vector2(float(a.x), float(a.z)).distance_to(Vector2(float(b.x), float(b.z)))
		var length := RoutePlanner.length(r)
		check(length >= straight - 1.0, "%s → %s: rota (%.1f km) não é menor que a reta (%.1f km)" % [a.nome, b.nome, length / 1000.0, straight / 1000.0])
		check(length <= straight * 3.0 + 2000.0, "e não dá voltas absurdas")
		var wet := 0
		var d := 0.0
		while d < length:
			var p: Vector2 = RoutePlanner.point_at(r, d).pos
			if t.surface_at(p.x, p.y) < 0.0:
				wet += 1
			d += 40.0
		eq(wet, 0, "%s → %s: nenhum trecho dentro da água" % [a.nome, b.nome])
		near(RoutePlanner.progress_of(r, RoutePlanner.point_at(r, length * 0.5).pos), length * 0.5, 1.0, "progresso de um ponto da rota")
		print("    rota %s → %s: %.1f km em %d ms" % [a.nome, b.nome, length / 1000.0, ms])
	check(tested >= 1, "pelo menos uma rota testada")


func test_viagem_sem_mundo_leva_tempo_e_chega() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(s.world == null, "universo sem Mundo Principal")
	var tavi := s.add_instance("base:entidade.aprendiz", "varn", Vector3(3, 0, 2))
	var blade := s.place_item("base:item.espada_simples", "varn", Vector3(6, 0, -3))
	s.items()[blade].portador_inst = tavi
	var n0 := s.instances().size()
	var r := s.start_travel(tavi, "ruinas_kael", "teste")
	check(r.ok, "partiu")
	check(float(r.horas) > 0.5, "viagem leva horas (%.1f h)" % float(r.horas))
	eq(str(s.instances()[tavi].regiao), "", "na estrada: não está em região nenhuma")
	eq(str(s.items()[blade].regiao), "", "a espada vai com ele")
	check(s.instances_in("varn").is_empty(), "saiu de Varn")
	eq(s.travelers(), [tavi], "está na lista de viajantes")
	check(not s.start_travel(tavi, "varn").ok, "não parte duas vezes")
	var p0 := s.travel_position(tavi)
	s.advance(float(r.horas) * 0.5, 7)
	var v: Dictionary = s.instances()[tavi].get("viagem", {})
	check(not v.is_empty(), "no meio do caminho ainda viaja")
	near(float(v.progresso) / float(v.comprimento), 0.5, 0.02, "metade do tempo, metade do caminho")
	check(s.travel_position(tavi).distance_to(p0) > 100.0, "a posição na rota anda")
	var report := s.advance(float(r.horas) * 0.6, 8)
	check(tavi in report.chegadas, "chegou (no relatório)")
	eq(str(s.instances()[tavi].regiao), "ruinas_kael", "está nas Ruínas")
	check(not s.instances()[tavi].has("viagem"), "viagem encerrada")
	eq(str(s.items()[blade].regiao), "ruinas_kael", "a espada chegou junto")
	eq(s.instances().size(), n0, "ninguém duplicado")
	var txt := ""
	for c in s.state.data.get("cronologia", []):
		txt += str(c.get("texto", "")) + "\n"
	check("partiu de" in txt and "chegou a" in txt, "partida e chegada na crônica")
	var vida_txt := JSON.stringify(s.instances()[tavi].get("vida", {}).get("cronica", []))
	check("chegou a" in vida_txt, "e na história dele")


func test_viagem_pelo_mundo_e_persistencia() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var store := WorldStore.open("base:universo.exemplos", ROOT, 2026, "epico")
	eq(store.save_meta(), OK, "mundo criado")
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(s.world != null, "universo com Mundo Principal: rotas de verdade")
	var a := s.region_place("varn")
	var b := s.region_place("bosque_antigo")
	check(not a.is_empty() and not b.is_empty(), "as duas regiões têm lugar no mapa")
	var vilg := s.add_instance("base:entidade.vilg_bronze", "varn")
	var r := s.start_travel(vilg, "bosque_antigo", "teste")
	if not r.ok:
		# Sem caminho a pé entre os dois lugares (pode acontecer com ilhas): o erro diz isso.
		check("caminho" in str(r.erro), "erro honesto: %s" % r.erro)
		return
	var v: Dictionary = s.instances()[vilg].viagem
	check(not bool(v.estimada), "rota calculada pelo terreno")
	var straight := Vector2(float(a.x), float(a.z)).distance_to(Vector2(float(b.x), float(b.z)))
	check(float(v.comprimento) >= straight - 1.0, "rota pelo chão (%.1f km ≥ %.1f km em linha reta)" % [float(v.comprimento) / 1000.0, straight / 1000.0])
	near(s.travel_position(vilg).distance_to(Vector2(float(a.x), float(a.z))), 0.0, 170.0, "começa no lugar de origem")
	check(WorldStore.open("base:universo.exemplos", ROOT).meta.get("rotas", {}).has("varn|bosque_antigo"), "rota guardada no mundo (não recalcula)")
	s.advance(float(r.horas) * 0.4, 3)
	var prog := float(s.instances()[vilg].viagem.progresso)
	eq(s.save(), OK, "salvo no meio da viagem")
	var s2 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	check(s2.instances()[vilg].has("viagem"), "ao reabrir continua viajando")
	near(float(s2.instances()[vilg].viagem.progresso), prog, 0.01, "do mesmo ponto")
	print("    viagem Varn → Bosque Antigo: %.1f km, %.1f h a pé" % [float(r.km), float(r.horas)])
	s2.advance(float(r.horas) * 0.7, 4)
	eq(str(s2.instances()[vilg].regiao), "bosque_antigo", "chegou ao Bosque")


func test_aprendiz_parte_atras_de_mestre() -> void:
	wipe(ROOT)
	var reg := make_registry()
	var s := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var tavi := s.add_instance("base:entidade.aprendiz", "varn")
	var jhon := s.add_instance("base:entidade.jhon_black", "geleira_ossa")
	var left := false
	for day in 20:
		s.advance(24.0, 100 + day)
		if s.instances()[tavi].has("viagem") or str(s.instances()[tavi].regiao) != "varn":
			left = true
			break
	check(left, "o aprendiz (objetivo: encontrar mentor) parte em algum momento")
	if not left:
		return
	var rec: Dictionary = s.instances()[tavi]
	var dest := str(rec.viagem.para) if rec.has("viagem") else str(rec.regiao)
	eq(dest, "geleira_ossa", "vai para onde está quem tem técnica para ensinar")
	var motive := ""
	for c in s.state.data.get("cronologia", []):
		if str(c.get("quem", "")) == tavi and str(c.get("tipo", "")) == "viagem":
			motive = str(c.texto)
	check("mestre" in motive and "Jhon" in motive, "motivo registrado: %s" % motive)
	# Sem ninguém melhor longe, ninguém parte atrás de mestre.
	wipe(ROOT)
	var s3 := UniverseSession.open(reg, "base:universo.exemplos", ROOT)
	var t2 := s3.add_instance("base:entidade.aprendiz", "varn")
	s3.add_instance("base:entidade.jhon_black", "varn")
	for day in 10:
		s3.advance(24.0, 200 + day)
	var motives: Array = s3.state.data.get("cronologia", []).filter(func(c: Dictionary) -> bool: return str(c.get("quem", "")) == t2 and "mestre" in str(c.get("texto", "")))
	eq(motives.size(), 0, "com o mestre na mesma região, não viaja atrás de outro")


func test_viajante_de_corpo_inteiro_segue_a_rota() -> void:
	var reg := make_registry()
	var t := TerrainGenerator.new(2026, 512)
	var places := SettlementGenerator.new(t)
	var rp := RoutePlanner.new(t)
	var ps := places.near(0.0, 0.0, 12000.0)
	var rota := []
	for b in ps.slice(1, 6):
		rota = rp.route(Vector2(float(ps[0].x), float(ps[0].z)), Vector2(float(b.x), float(b.z)))
		if not rota.is_empty():
			break
	check(not rota.is_empty(), "há uma rota para testar")
	if rota.is_empty():
		return
	var w := SimWorld.new(reg)
	var start: Vector2 = RoutePlanner.point_at(rota, 300.0).pos
	var c := WorldCoords.chunk_of(start.x, start.y)
	w.set_terrain(t, Vector2((c.x + 0.5) * WorldCoords.CHUNK, (c.y + 0.5) * WorldCoords.CHUNK))
	var lp := w.to_local(Vector3(start.x, 0.0, start.y))
	lp.y = w.ground_at(lp.x, lp.z) + 0.05
	var e := w.spawn(reg.get_def("base:entidade.aprendiz"), lp, 1, "rota")
	var prog := 300.0
	var low := prog
	var secs := 40.0
	var n := int(secs * 30.0)
	for k in n:
		prog = RoutePlanner.steer(e, w, rota, prog, 1.35)
		if prog < low - 0.001:
			check(false, "progresso nunca volta (%.2f < %.2f)" % [prog, low])
		low = prog
		w.step(1.0 / 30.0)
	var walked := prog - 300.0
	check(walked > secs * 1.0 and walked < secs * 1.9, "andou pela rota no passo da viagem (%.0f m em %.0f s ≈ 1,35 m/s)" % [walked, secs])
	var eg := w.to_global(e.position)
	var on: Vector2 = RoutePlanner.point_at(rota, RoutePlanner.progress_of(rota, Vector2(eg.x, eg.z))).pos
	check(on.distance_to(Vector2(eg.x, eg.z)) < 40.0, "continua perto do caminho (%.1f m)" % on.distance_to(Vector2(eg.x, eg.z)))
	near(e.position.y, w.ground_at(e.position.x, e.position.z), 1.5, "andando no chão")
	w.dispose()


func test_texto_de_duracao() -> void:
	eq(UniverseSession.duration_text(0.2), "12 min", "minutos")
	eq(UniverseSession.duration_text(1.33), "1 h 20 min", "hora e minutos")
	eq(UniverseSession.duration_text(7.1), "7 h", "horas redondas")
	eq(UniverseSession.duration_text(24.0), "1 dia", "um dia")
	eq(UniverseSession.duration_text(52.0), "2 dias e 4 h", "dias e horas")
