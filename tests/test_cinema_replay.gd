extends ForjaTest
## FORJA Cinema — Etapa 4 (anexo V §165–167): gravar um acontecimento de verdade, guardar, tocar
## de novo no Cinema SEM simular (estados gravados, não comandos), dirigir a mesma gravação de
## dois jeitos, avisar quando o conteúdo mudou, limite de espaço e buffer circular.

const DIR := "user://_testes/replays"


## Uma luta de verdade numa arena (IA dos dois lados), gravada; devolve o recorder e as posições
## de verdade em alguns instantes, para comparar com o replay.
func _fight(reg: ContentRegistry, seconds: float, opts: Dictionary = {}) -> Dictionary:
	var arena := ArenaGenerator.new().generate(ProcRng.from_text("replay-teste"), {"bioma": "cidade"})
	arena.obstaculos = []
	var w := SimWorld.new(reg)
	w.arena_radius = float(arena.raio) - 0.8
	var a := w.spawn(reg.get_def("base:entidade.rajada"), Vector3(0, 0, 6), 0, "ia")
	var b := w.spawn(reg.get_def("base:entidade.cacador_rubro"), Vector3(0, 0, -6), 1, "ia")
	var rec := ReplayRecorder.new()
	var o := {"qualidade": "equilibrada", "titulo": "Luta de teste", "arena": arena}
	o.merge(opts, true)
	rec.start(w, o)
	var truth := {}
	var t := 0.0
	var marks := [3.0, 6.05, 9.0, 11.5]
	while t < seconds - 0.0001:
		var dt := w.clock.step(1.0 / 60.0)
		w.step(dt)
		rec.tick(dt)
		t += dt
		for m in marks:
			if absf(t - m) < 0.5 / 60.0:
				truth[m] = {a.uid: a.position, b.uid: b.position}
	return {"w": w, "rec": rec, "truth": truth, "a": a, "b": b, "arena": arena}


func _store_clean() -> void:
	wipe(DIR)
	ReplayStore.base_dir = DIR
	ReplayStore.clear_cache()


func test_gravacao_registra_estados_e_acontecimentos() -> void:
	var reg := make_registry()
	var f := _fight(reg, 12.0)
	var data: Dictionary = (f.rec as ReplayRecorder).stop()
	var h: Dictionary = data.cabecalho
	eq(str(h.formato), "forja_replay", "formato identificado")
	check(not str(h.versao_forja).is_empty() and str(h.versao_forja) != "?", "guarda a versão da FORJA (%s)" % h.versao_forja)
	near(float(h.duracao), 12.0, 0.05, "duração")
	check(not (h.arena as Dictionary).is_empty(), "guarda o cenário")
	var frames: Array = data.quadros
	check(frames.size() >= 230 and frames.size() <= 250, "equilibrada ≈ 20 amostras/s (%d em 12 s)" % frames.size())
	var keys := frames.filter(func(x: Dictionary) -> bool: return x.has("k")).size()
	check(keys >= 12 and keys <= 14, "uma amostra-chave por segundo (%d)" % keys)
	var rows := 0
	for fr in frames:
		rows += (fr.e as Dictionary).size()
	check(rows < frames.size() * 2, "incremental: parado não é regravado (%d linhas de %d possíveis)" % [rows, frames.size() * 2])
	eq((data.entidades as Dictionary).size(), 2, "dois participantes")
	for k in data.entidades:
		check((data.defs as Dictionary).has(str(data.entidades[k].def)), "cópia da definição de %s guardada" % data.entidades[k].nome)
	var kinds := {}
	for e in data.eventos:
		kinds[str(e.k)] = true
	check(kinds.has("fx") and kinds.has("som"), "efeitos e sons gravados (%s)" % str(kinds.keys()))
	check((data.checkpoints as Array).size() >= 1, "instantâneo completo do começo")
	check((data.checkpoints[0].snap as Dictionary).has("entidades"), "o instantâneo é o mesmo do salvar instante")
	(f.w as SimWorld).dispose()


func test_replay_no_cinema_repete_sem_simular() -> void:
	var reg := make_registry()
	_store_clean()
	var f := _fight(reg, 12.0)
	var data: Dictionary = (f.rec as ReplayRecorder).stop()
	# Prova de que é ESTADO e não comando: tirar os poderes das cópias não muda o que se vê.
	for k in data.defs:
		data.defs[k].poderes = []
	var id := ReplayStore.save(data)
	check(not id.is_empty(), "guardado")
	var p := CinemaModel.new_project("Replay")
	var sc := CinemaModel.replay_scene(p, id, ReplayStore.player(id))
	eq((sc.atores as Array).size(), 2, "elenco = participantes da gravação")
	near(float(sc.duracao), 12.0, 0.05, "cena do tamanho da gravação")
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "cena de replay válida")
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	check(pb.is_replay() and pb.replay != null, "modo replay")
	pb.simulate_to(pb.duration())
	var worst := 0.0
	for m in f.truth:
		var pose := pb.pose_at(float(m))
		for a in sc.atores:
			var src: Vector3 = f.truth[m][int(a.replay_uid)]
			var r: Array = pose[str(a.id)]
			worst = maxf(worst, src.distance_to(Vector3(float(r[0]), float(r[1]), float(r[2]))))
	check(worst < 0.15, "posições do replay = posições da luta (pior diferença %.3f m)" % worst)
	var ai_ran := false
	for aid in pb.actors:
		var e: EntityState = pb.actors[aid]
		ai_ran = ai_ran or e.controller != "nenhum" or not e.ai_state.is_empty() or not e.powers.is_empty()
	check(not ai_ran, "nenhuma IA, nenhum poder: só os estados gravados")
	check(pb.world.masses.all(func(m: EnergyMass) -> bool: return not m.replay_attrs.is_empty()), "massas no palco são as gravadas")
	check(not pb.moments.is_empty(), "os acontecimentos gravados viram momentos para o diretor")
	eq(pb.replay_warnings.size(), 0, "nada a avisar (mesma versão, mesmas definições)")
	pb.dispose()
	(f.w as SimWorld).dispose()


func test_mesmo_acontecimento_duas_montagens() -> void:
	var reg := make_registry()
	_store_clean()
	var f := _fight(reg, 10.0)
	var id := ReplayStore.save((f.rec as ReplayRecorder).stop())
	var bytes_before := FileAccess.get_file_as_bytes(ReplayStore.path_of(id))
	var p := CinemaModel.new_project("Duas montagens")
	CinemaModel.replay_scene(p, id, ReplayStore.player(id))
	var r1 := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.anime, 1)
	var pb1 := CinemaPlayback.new(reg, p, 0)
	pb1.reset()
	pb1.simulate_to(pb1.duration())
	var end1: Dictionary = pb1.samples[-1].a.duplicate(true)
	var ms1 := pb1.moments.size()
	pb1.dispose()
	var r2 := AutoDirector.direct_scene(reg, p, 0, AutoDirector.ESTILOS.epico, 1)
	var pb2 := CinemaPlayback.new(reg, p, 0)
	pb2.reset()
	pb2.simulate_to(pb2.duration())
	eq(pb2.samples[-1].a, end1, "o mesmo acontecimento nas duas montagens")
	eq(pb2.moments.size(), ms1, "os mesmos momentos")
	check((r1.planos as Array).size() > (r2.planos as Array).size(), "montagens diferentes (%d × %d planos)" % [r1.planos.size(), r2.planos.size()])
	eq(FileAccess.get_file_as_bytes(ReplayStore.path_of(id)), bytes_before, "editar não muda a gravação original")
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "montagem válida")
	pb2.dispose()
	(f.w as SimWorld).dispose()


func test_avisa_quando_o_conteudo_mudou() -> void:
	var reg := make_registry()
	_store_clean()
	var f := _fight(reg, 4.0)
	var data: Dictionary = (f.rec as ReplayRecorder).stop()
	var ks: Array = data.entidades.keys()
	data.entidades[ks[0]].def_id = "base:entidade.nao_existe_mais"
	data.entidades[ks[1]].revisao = 999
	data.cabecalho.versao_forja = "0.1.0"
	var rp := ReplayPlayer.new(data)
	var warn := rp.compat(reg, "0.7.9")
	check(warn.size() == 3, "três avisos: versão, definição que sumiu, definição que mudou (%s)" % "; ".join(warn))
	var id := ReplayStore.save(data)
	var p := CinemaModel.new_project("Antigo")
	CinemaModel.replay_scene(p, id, ReplayStore.player(id))
	var pb := CinemaPlayback.new(reg, p, 0)
	pb.reset()
	eq(pb.actors.values().filter(func(e: Variant) -> bool: return e != null).size(), 2, "toca mesmo assim, com as cópias gravadas")
	check(pb.replay_warnings.size() >= 2, "os avisos chegam ao Cinema")
	pb.dispose()
	var bad := data.duplicate(true)
	bad.cabecalho.versao_formato = 99
	check(not ReplayPlayer.new(bad).ok(), "formato mais novo é recusado, não lido pela metade")
	(f.w as SimWorld).dispose()


func test_guardar_comprimido_limite_e_protecao() -> void:
	var reg := make_registry()
	_store_clean()
	var f := _fight(reg, 6.0)
	var data: Dictionary = (f.rec as ReplayRecorder).stop()
	var raw := JSON.stringify(data).length()
	var ids := []
	for i in 3:
		data.cabecalho.titulo = "Gravação %d" % i
		ids.append(ReplayStore.save(data))
		OS.delay_msec(1100)              # ids em ordem de tempo
	var size := int(ReplayStore.list()[0].bytes)
	check(size < raw / 3, "comprimido (%d bytes de %d)" % [size, raw])
	var lst := ReplayStore.list()
	eq(lst.size(), 3, "três no índice")
	eq(str(lst[0].titulo), "Gravação 2", "mais recente primeiro")
	check(ReplayStore.set_protected(ids[0], true), "proteger a mais antiga")
	var gone := ReplayStore.enforce_limit(float(size) * 2.5 / (1024.0 * 1024.0))
	eq(gone, [ids[1]], "o limite apaga a mais antiga NÃO protegida")
	check(ReplayStore.has(ids[0]) and ReplayStore.has(ids[2]) and not ReplayStore.has(ids[1]), "a protegida ficou")
	ReplayStore.clear_cache()
	eq(ReplayStore.load_data(ids[2]).cabecalho.titulo, "Gravação 2", "lê de volta do disco")
	check(ReplayStore.delete(ids[2]) and ReplayStore.list().size() == 1, "apagar a pedido")
	(f.w as SimWorld).dispose()


func test_buffer_circular_guarda_antes_e_depois() -> void:
	var reg := make_registry()
	var arena := ArenaGenerator.new().generate(ProcRng.from_text("anel"), {"bioma": "cidade"})
	var w := SimWorld.new(reg)
	w.spawn(reg.get_def("base:entidade.rajada"), Vector3(0, 0, 6), 0, "ia")
	w.spawn(reg.get_def("base:entidade.cacador_rubro"), Vector3(0, 0, -6), 1, "ia")
	var rec := ReplayRecorder.new()
	rec.start(w, {"qualidade": "economica", "anel_s": 5.0, "arena": arena,
		"gatilhos": {"derrota": false, "transformacao": false, "confronto": false, "explosao_min": 1.0e9, "antes_s": 3.0, "depois_s": 2.0}})
	var clips := []
	rec.moment_captured.connect(func(d: Dictionary) -> void: clips.append(d))
	var t := 0.0
	var marked := false
	while t < 20.0:
		var dt := w.clock.step(1.0 / 60.0)
		w.step(dt)
		rec.tick(dt)
		t += dt
		if not marked and t >= 12.0:
			rec.mark("momento de teste")
			marked = true
	var span := float(rec.frames[-1].t) - float(rec.frames[0].t)
	check(span <= 6.1, "buffer guarda só os últimos ~5 s (%.1f s)" % span)
	eq(clips.size(), 1, "um trecho entregue")
	if clips.size() == 1:
		var c: Dictionary = clips[0]
		check(float(c.cabecalho.duracao) >= 4.9 and float(c.cabecalho.duracao) <= 6.1, "3 s antes + 2 s depois (começa numa amostra-chave): %.2f s" % float(c.cabecalho.duracao))
		eq(str(c.cabecalho.motivo), "momento de teste", "motivo do trecho")
		near(float(c.quadros[0].t), 0.0, 0.0001, "o trecho começa no zero")
		check(c.quadros[0].has("k"), "e numa amostra-chave")
		check(ReplayPlayer.new(c).pose(int(c.entidades.keys()[0]), 1.0).size() >= 18, "o trecho toca sozinho")
	rec.stop()
	w.dispose()


func test_qualidades() -> void:
	var reg := make_registry()
	var counts := {}
	for q in ["economica", "cinematografica"]:
		var f := _fight(reg, 3.0, {"qualidade": q})
		counts[q] = ((f.rec as ReplayRecorder).stop().quadros as Array).size()
		(f.w as SimWorld).dispose()
	check(int(counts.cinematografica) >= int(counts.economica) * 5, "cinematográfica ≈ 6× mais amostras que a econômica (%d × %d)" % [counts.cinematografica, counts.economica])


func test_validacao_da_cena_de_replay() -> void:
	var reg := make_registry()
	_store_clean()
	var f := _fight(reg, 3.0)
	var id := ReplayStore.save((f.rec as ReplayRecorder).stop())
	var p := CinemaModel.new_project("Validação")
	var sc := CinemaModel.replay_scene(p, id, ReplayStore.player(id))
	var tr := CinemaModel.add_track(sc, "ator", "Ações")
	var aid := str(sc.atores[0].id)
	CinemaModel.add_clip(tr, {"inicio": 0.5, "duracao": 1.0, "ator": aid, "acao": "expressao", "emocao": "raiva"})
	eq(CinemaModel.validate(p, reg), PackedStringArray(), "expressão vale numa cena de replay")
	CinemaModel.add_clip(tr, {"inicio": 1.6, "duracao": 1.0, "ator": aid, "acao": "caminhar_ate", "destino": [3, 0, 0]})
	var errs := CinemaModel.validate(p, reg)
	check(errs.size() == 1 and "já está gravado" in errs[0], "ação de ator recusada com o porquê (%s)" % str(errs))
	ReplayStore.delete(id)
	check(CinemaModel.validate(p, reg).size() == 2, "gravação apagada aparece na validação")
	(f.w as SimWorld).dispose()
