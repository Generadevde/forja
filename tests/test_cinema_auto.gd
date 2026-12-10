extends ForjaTest
## FORJA Cinema — Etapa 3 (anexo V §152–154): diretor automático. A batalha é de verdade (CombatAI,
## PowerVM, CombatResolver); o diretor lê a cena gravada (momentos e poses), escolhe planos por
## pontos (clareza, estilo, composição, eixo, repetição, obstáculos), mantém cada plano o bastante,
## registra o porquê e gera versões diferentes da MESMA luta — sem mudar o resultado.


func _battle(reg: ContentRegistry) -> Dictionary:
	var p := CinemaModel.new_project("Batalha dirigida")
	var sc := CinemaModel.template_scene("batalha", p, [reg.get_def("base:entidade.rajada"), reg.get_def("base:entidade.cacador_rubro")], "cidade")
	sc.id = "teste_direcao"           # mesma luta…
	sc.cenario.seed = "teste_direcao"  # …na mesma arena em toda execução
	return p


func _record(reg: ContentRegistry, p: Dictionary) -> CinemaPlayback:
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	pb.simulate_to(pb.duration())
	return pb


func test_momentos_da_batalha_gravada() -> void:
	var reg := make_registry()
	var pb := _record(reg, _battle(reg))
	var ms := AutoDirector.moments(pb)
	var kinds := {}
	for m in ms:
		kinds[str(m.tipo)] = true
	check(kinds.has("abertura") and kinds.has("primeiro_contato"), "abertura e primeiro contato (%s)" % str(kinds.keys()))
	check(kinds.has("golpe") or kinds.has("impacto_energia") or kinds.has("explosao"), "ataques de verdade viraram momentos")
	var sorted := true
	for i in range(1, ms.size()):
		sorted = sorted and float(ms[i].t) >= float(ms[i - 1].t)
	check(sorted, "em ordem no tempo")
	check(ms.filter(func(m: Dictionary) -> bool: return str(m.tipo) != "abertura" and not str(m.ator).is_empty()).size() >= 2, "cada momento sabe de quem é")
	pb.dispose()


func test_direcao_cobre_a_cena_e_respeita_o_estilo() -> void:
	var reg := make_registry()
	var counts := {}
	for st in ["anime", "epico", "tecnico"]:
		var pb := _record(reg, _battle(reg))
		var style: Dictionary = AutoDirector.ESTILOS[st]
		var res := AutoDirector.direct(pb, style, 3)
		var shots: Array = res.planos
		counts[st] = shots.size()
		near(float(shots[0].t0), 0.0, 0.001, "%s: começa no zero" % st)
		near(float(shots[-1].t1), pb.duration(), 0.001, "%s: vai até o fim" % st)
		var gaps := 0
		var short := 0
		var axis := 0
		var blocked := 0
		for i in shots.size():
			if i > 0 and absf(float(shots[i].t0) - float(shots[i - 1].t1)) > 0.001:
				gaps += 1
			if i < shots.size() - 1 and float(shots[i].t1) - float(shots[i].t0) < float(style.min) - 0.001:
				short += 1
			if bool(shots[i].get("cruza_eixo", false)):
				axis += 1
				check("cruza o eixo" in str(res.registro[i].motivo), "%s: quem cruza o eixo diz por quê" % st)
			if AutoDirector._blocked(pb, shots[i].cam, shots[i].alvo):
				blocked += 1
		eq(gaps, 0, "%s: sem buracos entre planos" % st)
		eq(short, 0, "%s: nenhum plano curto demais para entender" % st)
		eq(blocked, 0, "%s: nenhuma câmera atrás de obstáculo" % st)
		var cov := 0.0
		for sh in shots:
			cov += float(sh.get("cobertura", 0.0)) * (float(sh.t1) - float(sh.t0))
		check(cov / pb.duration() >= 0.75, "%s: o assunto fica à vista (no quadro, perto o bastante, sem nada nem ninguém na frente) em %.0f%% do tempo" % [st, 100.0 * cov / pb.duration()])
		# Os rígidos só cruzam o eixo quando o lado de cá não serve (luta encostada na borda).
		if st != "anime":
			check(axis <= 1, "%s: quase nunca cruza o eixo (%d)" % [st, axis])
		eq((res.registro as Array).size(), shots.size(), "%s: uma decisão registrada por plano" % st)
		check((res.registro as Array).all(func(l: Dictionary) -> bool: return not str(l.motivo).is_empty() and (l.alternativas as Array).size() >= 1), "%s: com motivo e alternativas" % st)
		pb.dispose()
	check(int(counts.anime) > int(counts.epico), "anime corta mais que o épico (%d × %d)" % [counts.anime, counts.epico])


func test_a_luta_nao_muda_com_a_direcao() -> void:
	var reg := make_registry()
	var p := _battle(reg)
	var pb := _record(reg, p)
	var before: Dictionary = pb.samples[-1].a.duplicate(true)
	var ms_before := pb.moments.size()
	pb.dispose()
	var r1 := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.anime, 1)
	var n_tracks := (p.cenas[0].trilhas as Array).size()
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "cena dirigida é válida")
	var pb2 := _record(reg, p)
	eq(pb2.samples[-1].a, before, "mesma luta, com ou sem direção (posições, integridade no fim)")
	eq(pb2.moments.size(), ms_before, "os mesmos momentos")
	# A câmera da cena agora é a da direção automática.
	var cam := CinemaTimeline.active_camera(p.cenas[0], 5.0)
	check(bool(cam.get("auto", false)), "a câmera ativa vem da direção automática")
	pb2.dispose()
	# Outra versão da mesma cena registrada: troca a direção, não acumula trilhas.
	var r2 := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.epico, 1)
	var autos := (p.cenas[0].trilhas as Array).filter(func(tr: Dictionary) -> bool: return bool(tr.get("auto", false))).size()
	eq(autos, (r2.planos as Array).size() + 1, "só a direção nova fica (planos + uma trilha de cortes)")
	check(str(p.cenas[0].direcao_auto.estilo) == "Cinema épico", "a cena guarda qual direção está aplicada")
	check((r1.planos as Array).size() != (r2.planos as Array).size() or JSON.stringify(r1.registro) != JSON.stringify(r2.registro), "versões diferentes")
	check(n_tracks > 0, "trilhas criadas")


func test_mistura_de_estilos() -> void:
	var m := AutoDirector.mix({"anime": 0.5, "epico": 0.5})
	near(float(m.min), (1.1 + 3.0) * 0.5, 0.001, "duração mínima no meio")
	near(float(m.pesos.geral), (0.6 + 1.5) * 0.5, 0.001, "pesos misturados")
	check("Anime" in str(m.rotulo) and "épico" in str(m.rotulo), "rótulo da mistura (%s)" % m.rotulo)
	eq(str(AutoDirector.mix({"drama": 1.0}).rotulo), "Drama", "um estilo só")
	for st in AutoDirector.ESTILOS:
		var s: Dictionary = AutoDirector.ESTILOS[st]
		check(float(s.min) < float(s.max) and s.pesos.size() == AutoDirector.PLANOS.size(), "%s completo" % st)


func test_rochas_da_borda_e_decoracao_tapam_a_camera() -> void:
	var reg := make_registry()
	var pb := _record(reg, _battle(reg))
	var rim: Array = pb.arena.get("borda", [])
	check(rim.size() > 10, "a arena tem borda de rochas")
	var r0: Dictionary = rim[0]
	var c := Vector3(float(r0.pos[0]), 0.0, float(r0.pos[2]))
	var out := c + c.normalized() * (float(r0.escala) + 3.0) + Vector3.UP * 0.4
	var inn := c - c.normalized() * (float(r0.escala) + 3.0) + Vector3.UP * 0.4
	check(AutoDirector._blocked(pb, out, inn), "uma rocha da borda entre a câmera e o assunto tapa a visão")
	check(AutoDirector._inside(pb, c + Vector3.UP * 0.3), "câmera dentro da rocha é recusada")
	var invade := 0
	for r in rim:
		if Vector2(float(r.pos[0]), float(r.pos[2])).length() - float(r.escala) < float(pb.arena.raio):
			invade += 1
	eq(invade, 0, "nenhuma rocha da borda entra na área de luta")
	check(AutoDirector._segment_hits_ellipsoid(Vector3(-5, 1, 0), Vector3(5, 1, 0), Vector3.ZERO, 2.0, 1.5), "elipsoide no caminho")
	check(not AutoDirector._segment_hits_ellipsoid(Vector3(-5, 2, 0), Vector3(5, 2, 0), Vector3.ZERO, 2.0, 1.5), "passa por cima")
	pb.dispose()
