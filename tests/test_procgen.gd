extends ForjaTest


func test_determinism_same_seed_same_content() -> void:
	var reg := make_registry("lib_pg1")
	var g := EncounterGenerator.new(reg)
	var a := g.generate(12345, {"modo": "batalha", "fonte": "gerado"})
	var b := g.generate(12345, {"modo": "batalha", "fonte": "gerado"})
	check(a.ok and b.ok, "gera com sucesso")
	eq(JSON.stringify(a.encontro, "", true), JSON.stringify(b.encontro, "", true), "mesma seed → mesmo encontro, byte a byte")
	var c := g.generate(54321, {"modo": "batalha", "fonte": "gerado"})
	check(JSON.stringify(c.encontro) != JSON.stringify(a.encontro), "seeds diferentes → encontros diferentes")
	eq(EncounterGenerator.seed_from("Ruínas do Norte"), EncounterGenerator.seed_from("  ruínas do norte "), "seed por texto estável")


func test_generated_powers_use_existing_verbs_and_compile() -> void:
	var reg := make_registry("lib_pg2")
	var pg := PowerGenerator.new()
	var themes := {}
	for i in 60:
		var d := pg.generate(ProcRng.new(i * 7919), {"escala": ["humano", "super", "lendario", "cosmico"][i % 4]})
		var probs := pg.validate(d, reg)
		check(probs.is_empty(), "poder %d (%s) válido: %s" % [i, d.nome, probs])
		themes[d.gerado_por.tema] = true
		for v in d.verbos:
			check(str(v.grafo).begins_with("base:grafo."), "verbo gerado reutiliza grafo existente")
	check(themes.size() >= 5, "variedade de temas (%d)" % themes.size())


func test_arenas_validate_and_have_identity() -> void:
	var ag := ArenaGenerator.new()
	var biomes := {}
	var ok := 0
	for i in 40:
		var a := ag.generate(ProcRng.new(1000 + i))
		biomes[a.bioma] = true
		if ag.validate(a).is_empty():
			ok += 1
	check(ok >= 30, "maioria das arenas válidas de primeira (%d/40)" % ok)
	check(biomes.size() >= 4, "biomas variados (%d)" % biomes.size())
	# Arena impossível é rejeitada.
	var bad := ag.generate(ProcRng.new(5))
	bad.obstaculos.append({"tipo": "bloco", "forma": "caixa", "tamanho": [80, 3, 80], "pos": [0, 0, 0], "rot": 0})
	check(not ag.validate(bad).is_empty(), "arena bloqueada é reprovada")


func test_encounters_valid_across_seeds_and_modes() -> void:
	var reg := make_registry("lib_pg3")
	var g := EncounterGenerator.new(reg)
	var structures := {}
	var fails := PackedStringArray()
	for i in 24:
		var opts := {"modo": "batalha", "fonte": ["gerado", "minhas", "mistura"][i % 3], "dificuldade": ["tranquila", "justa", "dificil", "epica"][i % 4],
			"escala": ["super", "lendario", "humano"][i % 3], "leis": i % 2 == 0}
		var r := g.generate(777 + i * 31, opts)
		if not r.ok:
			fails.append("%d: %s" % [i, r.problemas])
			continue
		structures[r.encontro.estrutura] = true
		check(not r.encontro.inimigos.is_empty(), "batalha tem inimigos")
	check(fails.is_empty(), "todas as seeds geram encontros válidos: %s" % [fails])
	check(structures.size() >= 3, "estruturas variadas (%s)" % [structures.keys()])
	var s := g.generate(4242, {"modo": "sobrevivencia", "fonte": "gerado"})
	check(s.ok, "sobrevivência válida")
	var w1 := g.wave(s.encontro, 0)
	var w6 := g.wave(s.encontro, 6)
	check(w6.size() > w1.size(), "ondas crescem (%d → %d)" % [w1.size(), w6.size()])
	eq(JSON.stringify(g.wave(s.encontro, 3)), JSON.stringify(g.wave(s.encontro, 3)), "onda reproduzível")


func test_boss_artifact_completion_condition() -> void:
	var reg := make_registry("lib_pg4")
	var g := EncounterGenerator.new(reg)
	var found := false
	for i in 80:
		var r := g.generate(9000 + i, {"modo": "batalha", "fonte": "gerado"})
		if r.ok and r.encontro.estrutura == "chefe_artefato":
			found = true
			var enc: Dictionary = r.encontro
			check(enc.objetos.size() == 1, "artefato presente")
			# Remover o artefato torna o encontro impossível → validação reprova.
			var broken := enc.duplicate(true)
			broken.objetos = []
			check(not g.validate(broken).is_empty(), "sem artefato: vitória impossível é detectada")
			# Na simulação: chefe só fica de vez no chão depois do artefato destruído.
			var w := SimWorld.new(reg)
			var run := EncounterRunner.new()
			run.setup(w, enc, "nenhum")
			var boss := run.enemies[0]
			for e in run.enemies:
				w.combat.damage(e, 1.0e9, run.player, "teste", "teste")
			for i2 in 60 * 7:
				w.step(w.clock.step(1.0 / 60.0))
				run.tick(1.0 / 60.0)
			eq(boss.state, "ativo", "chefe volta enquanto o artefato existe")
			eq(run.status, "em_andamento", "sem vitória ainda")
			w.combat.damage(run.objects[0], 1.0e9, run.player, "teste", "teste")
			for e in run.enemies:
				w.combat.damage(e, 1.0e9, run.player, "teste", "teste")
			for i2 in 60 * 2:
				w.step(w.clock.step(1.0 / 60.0))
				run.tick(1.0 / 60.0)
			eq(run.status, "vitoria", "artefato destruído + chefe no chão = vitória")
			break
	check(found, "estrutura chefe_artefato aparece nas seeds")


func test_simulated_engagement() -> void:
	var reg := make_registry("lib_pg5")
	var g := EncounterGenerator.new(reg)
	var engaged := 0
	for i in 4:
		var r := g.generate(31337 + i, {"modo": "batalha", "fonte": "gerado", "dificuldade": "justa"})
		check(r.ok, "gera %d" % i)
		var sim := g.simulate(r.encontro, 25.0)
		if sim.engajou:
			engaged += 1
	check(engaged >= 3, "IA x IA engaja de verdade na arena gerada (%d/4)" % engaged)


func test_generated_saved_to_library_and_editable() -> void:
	var reg := make_registry("lib_pg6")
	var g := EncounterGenerator.new(reg)
	var r := g.generate(2024, {"modo": "batalha", "fonte": "gerado"})
	var foe: Dictionary = r.encontro.inimigos[0].def
	var saved := GeneratedContent.save_entity(reg, foe)
	check(saved.ok, "salva o gerado na biblioteca: %s" % saved.get("erro", ""))
	var reg2 := ContentRegistry.new("res://content/base", reg.user_dir)
	reg2.load_all()
	var ent := reg2.get_def(saved.entidade_id)
	check(not ent.is_empty() and ent.tipo == "entidade", "entidade gerada persiste")
	if not foe.poderes.is_empty():
		check(typeof(ent.poderes[0]) == TYPE_STRING and reg2.has(ent.poderes[0]), "poder embutido virou item próprio da biblioteca")
	var w := SimWorld.new(reg2)
	var e := w.spawn(saved.entidade_id, Vector3.ZERO, 0)
	check(e != null and e.nome == foe.nome, "gerado salvo é jogável")
	check(ent.has("gerado_por") and int(ent.gerado_por.seed) != 0, "origem procedural registrada")


## Fase 2: arquétipos gerados a partir dos moldes, cada um com ≥3 aplicações e compilando.
func test_fase2_arquetipos_gerados() -> void:
	var reg := make_registry("lib_pg_arq")
	var pg := PowerGenerator.new()
	pg.registry = reg
	var arqs := ProcLibrary.shared().section("arquetipos").keys()
	arqs.sort()
	var seen := {}
	var grafts := 0
	for i in 40:
		var arq := str(arqs[i % arqs.size()])
		var d := pg.generate(ProcRng.new(31337 + i * 101), {"arquetipo": arq, "escala": ["humano", "super", "lendario"][i % 3]})
		var probs := pg.validate(d, reg)
		check(probs.is_empty(), "arquétipo gerado %d (%s/%s) válido: %s" % [i, arq, d.nome, probs])
		check((d.aplicacoes as Array).size() >= 3, "%s tem ≥3 aplicações" % d.nome)
		check(str(d.id).begins_with("gen:poder."), "id de conteúdo gerado")
		seen[str(d.gerado_por.get("arquetipo", ""))] = true
		if not str(d.gerado_por.get("enxerto", "")).is_empty():
			grafts += 1
	eq(seen.size(), arqs.size(), "todos os moldes produzem poderes")
	check(grafts >= 5, "enxertos entre arquétipos acontecem (%d/40)" % grafts)
	# Mesma seed → mesmo poder (inclusive o enxerto).
	var a := pg.generate(ProcRng.new(77), {"arquetipo": "elemental"})
	var b := pg.generate(ProcRng.new(77), {"arquetipo": "elemental"})
	eq(JSON.stringify(a), JSON.stringify(b), "arquétipo gerado é reproduzível")


## Critério de validação da Fase 2: dez seeds consecutivas válidas, com estruturas novas
## (emboscada, torneio, chefe em fases), aliados por papel e engajamento real simulado.
func test_fase2_dez_seeds_consecutivas() -> void:
	var reg := make_registry("lib_pg_f2")
	var g := EncounterGenerator.new(reg)
	var estruturas := ["emboscada", "torneio", "chefe_fases", "duelo", "chefe", "bando", "emboscada", "torneio", "chefe_fases", "chefe_artefato"]
	var report := PackedStringArray()
	var arq_count := 0
	for i in 10:
		var r := g.generate(5000 + i, {"modo": "batalha", "fonte": "gerado", "estrutura": estruturas[i], "aliados": 2, "dificuldade": "justa"})
		check(r.ok, "seed %d válida: %s" % [5000 + i, r.problemas])
		if not r.ok:
			continue
		var enc: Dictionary = r.encontro
		eq(str(enc.estrutura), estruturas[i] if estruturas[i] != "chefe_artefato" or true else "", "estrutura pedida %s" % estruturas[i])
		check((enc.aliados as Array).size() == 2 and not str(enc.aliados[0].get("papel_aliado", "")).is_empty(), "aliados com papel (%s)" % [enc.aliados.map(func(a: Dictionary) -> String: return str(a.get("papel_aliado", "")))])
		for e in enc.inimigos + enc.aliados:
			if "arquetipo" in e.def.get("tags", []):
				arq_count += 1
		match str(enc.estrutura):
			"emboscada":
				check(enc.inimigos.any(func(e: Dictionary) -> bool: return e.has("atraso")), "emboscada tem chegadas atrasadas")
			"torneio":
				check(enc.inimigos.all(func(e: Dictionary) -> bool: return e.has("ordem")), "torneio em sequência")
			"chefe_fases":
				check((enc.eventos as Array).size() == 1, "chefe em fases usa o motor de eventos")
		var sim := g.simulate(enc, 20.0)
		check(bool(sim.engajou), "seed %d: os dois lados causam dano (%s)" % [5000 + i, sim])
		report.append("%d %s %s" % [5000 + i, enc.estrutura, sim.status])
	check(arq_count >= 6, "arquétipos gerados aparecem nos encontros (%d)" % arq_count)
	print("    fase 2, dez seeds: " + " | ".join(report))


func test_torneio_chama_o_proximo_e_fases_do_chefe() -> void:
	var reg := make_registry("lib_pg_tor")
	var g := EncounterGenerator.new(reg)
	var r := g.generate(808, {"modo": "batalha", "fonte": "gerado", "estrutura": "torneio"})
	check(r.ok, "torneio gerado")
	var w := SimWorld.new(reg)
	var run := EncounterRunner.new()
	run.setup(w, r.encontro, "nenhum")
	eq(run.enemies.size(), 0, "nenhum rival em campo antes do início")
	run_for(w, 1.2, func(_i: int) -> void: run.tick(1.0 / 60.0))
	eq(run.enemies.size(), 1, "primeiro rival entra")
	w.combat.damage(run.enemies[0], 1.0e7, run.player, "energia", "teste")
	run_for(w, 0.5, func(_i: int) -> void: run.tick(1.0 / 60.0))
	eq(run.enemies.size(), 2, "derrotar um chama o próximo")
	check(run.status == "em_andamento", "torneio continua até o último")
	run.dispose()
	w.dispose()
	# Chefe em fases: a 60% ele muda de forma e chama reforços (EventDirector).
	var r2 := g.generate(909, {"modo": "batalha", "fonte": "gerado", "estrutura": "chefe_fases"})
	var w2 := SimWorld.new(reg)
	var run2 := EncounterRunner.new()
	run2.setup(w2, r2.encontro, "nenhum")
	var boss: EntityState = run2.enemies[0]
	var n0 := run2.enemies.size()
	var h0 := boss.height
	boss.props.set_base("integridade", boss.props.max_value("integridade") * 0.5)
	run_for(w2, 0.5, func(_i: int) -> void: run2.tick(1.0 / 60.0))
	check(boss.height > h0 * 1.1, "chefe assumiu a segunda forma (%.2f → %.2f)" % [h0, boss.height])
	eq(run2.enemies.size(), n0 + 2, "reforços contam como inimigos")
	run2.dispose()
	w2.dispose()
