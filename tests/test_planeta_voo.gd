extends ForjaTest
## Projeto Júpiter — Etapa 4, primeira parte (Anexo VI §203–204, §213 itens 11, 14 e 15): voo
## sem gravidade com subida, pairar e descida; velocidades extremas sem atravessar o chão; a
## origem flutuante que sobe com quem voa alto; viagem intercontinental; anéis de chunks que
## saem com a altitude e o horizonte distante (nós além do horizonte não são montados).

var spec := PlanetSpec.jupiter()


func _flyer(w: SimWorld, pos: Vector3, speed: float, turbo: float = 8.0) -> EntityState:
	var e := w.spawn(w.registry.get_def("base:entidade.jhon_black"), pos, 0, "nenhum")
	e.props.define("voo", {"tipo": "float", "base": 1.0})
	e.props.define("velocidade_voo", {"tipo": "float", "base": speed})
	e.props.define("voo_turbo", {"tipo": "float", "base": turbo})
	return e


func _planet_world(reg: ContentRegistry) -> Dictionary:
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, start)
	var g := PlanetGround.new(t, fr)
	var w := SimWorld.new(reg)
	w.set_terrain(g, Vector2.ZERO)
	w.arena_radius = 1.0e9
	return {"w": w, "g": g, "fr": fr, "t": t}


func _rebase(r: Dictionary, e: EntityState, limit: float = 1536.0) -> bool:
	var fr: LocalFrame = r.fr
	var nf := fr.maybe_rebase(e.position, limit)
	if nf == null:
		return false
	(r.w as SimWorld).rebase(fr.rebase_transform(nf))
	(r.g as PlanetGround).set_frame(nf)
	r.fr = nf
	return true


func test_voo_sobe_paira_desce_e_cai() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var walker := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(5, 0, 0), 0, "nenhum")
	walker.intent.fly_toggle = true
	w.step(w.clock.step(1.0 / 60.0))
	check(not walker.flying, "sem a propriedade de voo, V não faz nada")
	var e := _flyer(w, Vector3.ZERO, 20.0)
	e.intent.fly_toggle = true
	w.step(w.clock.step(1.0 / 60.0))
	check(e.flying, "ligou o voo")
	run_for(w, 1.2, func(_i): e.intent.jump_held = true)
	check(e.position.y > 12.0, "subiu (%.1f m)" % e.position.y)
	e.intent.jump_held = false
	run_for(w, 0.8)
	var y := e.position.y
	run_for(w, 1.0)
	near(e.position.y, y, 0.05, "parado no ar: sem gravidade")
	e.intent.look_dir = Vector3(0, 0, -1)
	e.intent.aim_dir = Vector3(0, 0, -1)
	run_for(w, 1.0, func(_i): e.intent.move = Vector2(0, 1))
	check(e.position.z < -12.0, "voa para onde olha (%.1f)" % e.position.z)
	e.intent.move = Vector2.ZERO
	run_for(w, 3.0, func(_i): e.intent.descend_held = true)
	e.intent.descend_held = false
	check(e.position.y < 0.2 and e.position.y >= 0.0, "desceu até o chão sem atravessar (%.2f)" % e.position.y)
	run_for(w, 1.2, func(_i): e.intent.jump_held = true)
	e.intent.jump_held = false
	var high := e.position.y
	e.intent.fly_toggle = true
	run_for(w, 2.0)
	check(not e.flying and e.position.y < high - 1.0, "desligou o voo e caiu (%.1f → %.1f)" % [high, e.position.y])
	w.dispose()


func test_hipersonico_nao_atravessa_o_chao() -> void:
	var reg := make_registry()
	var r := _planet_world(reg)
	var w: SimWorld = r.w
	var g: PlanetGround = r.g
	var e := _flyer(w, Vector3(0, g.surface_at(0, 0) + 30.0, 0), 3000.0)
	e.flying = true
	var dive := Vector3(1, -0.35, 0.2).normalized()
	var worst := 0.0
	var path := 0.0
	var prev: PackedFloat64Array = (r.fr as LocalFrame).to_global(e.position)
	for i in 150:
		e.intent.look_dir = dive
		e.intent.aim_dir = dive
		e.intent.move = Vector2(0, 1)
		w.step(1.0 / 60.0)
		worst = minf(worst, e.position.y - g.surface_at(e.position.x, e.position.z))
		var cur: PackedFloat64Array = (r.fr as LocalFrame).to_global(e.position)
		path += PlanetMath.distance(cur, prev)
		prev = cur
		_rebase(r, e)
		g = r.g
	print("    rasante a 3 km/s mergulhando: %.1f km de caminho, pior folga do chão %.3f m" % [path / 1000.0, worst])
	check(path > 3000.0, "voou mais de 3 km (%.1f km)" % (path / 1000.0))
	check(worst > -0.05, "nunca atravessou o chão (%.3f m)" % worst)
	w.dispose()


func test_origem_sobe_com_quem_voa_alto() -> void:
	var reg := make_registry()
	var r := _planet_world(reg)
	var w: SimWorld = r.w
	var g: PlanetGround = r.g
	var e := _flyer(w, Vector3(0, g.surface_at(0, 0) + 1.0, 0), 2000.0)
	e.flying = true
	var biggest := 0.0
	for i in 600:
		e.intent.jump_held = true
		w.step(1.0 / 60.0)
		_rebase(r, e)
		biggest = maxf(biggest, e.position.length())
	var fr: LocalFrame = r.fr
	var alt := fr.altitude_at(e.position)
	print("    subida: %.1f km de altitude; origem física a %.1f km; maior distância do zero %.0f m" % [alt / 1000.0, (PlanetMath.length(fr.origin) - spec.radius()) / 1000.0, biggest])
	check(alt > 15000.0, "chegou a mais de 15 km (%.1f km)" % (alt / 1000.0))
	check(PlanetMath.length(fr.origin) - spec.radius() > 10000.0, "a origem física subiu junto")
	check(biggest < 7000.0, "o corpo nunca ficou longe do zero (%.0f m)" % biggest)
	e.intent.jump_held = false
	for i in 900:
		e.intent.descend_held = true
		w.step(1.0 / 60.0)
		_rebase(r, e)
		if e.on_ground:
			break
	fr = r.fr
	var g2: PlanetGround = r.g
	check(e.on_ground, "desceu até o chão")
	near(e.position.y, g2.surface_at(e.position.x, e.position.z) + 0.08, 0.1, "pousou em cima do chão")
	check(absf(PlanetMath.length(fr.origin) - spec.radius()) < 1.0, "e a origem voltou ao nível do chão")
	w.dispose()


func test_viagem_intercontinental_em_voo() -> void:
	var reg := make_registry()
	var r := _planet_world(reg)
	var w: SimWorld = r.w
	var e := _flyer(w, Vector3(0, 120000.0, 0), 1000.0, 100.0)
	e.flying = true
	_rebase(r, e)
	var g0 := PlanetMath.normalized((r.fr as LocalFrame).to_global(e.position))
	var c0 := PlanetCoord.from_global(spec, (r.fr as LocalFrame).to_global(e.position))
	var rebases := 0
	var alt_min := INF
	var alt_max := 0.0
	var t0 := Time.get_ticks_msec()
	for i in 3600:
		e.intent.look_dir = Vector3(1, 0, 0)
		e.intent.aim_dir = Vector3(1, 0, 0)
		e.intent.move = Vector2(0, 1)
		e.intent.sprint = true
		w.step(1.0 / 60.0)
		if _rebase(r, e):
			rebases += 1
		if i > 120:
			var a := (r.fr as LocalFrame).altitude_at(e.position)
			alt_min = minf(alt_min, a)
			alt_max = maxf(alt_max, a)
	var fr: LocalFrame = r.fr
	var g1 := PlanetMath.normalized(fr.to_global(e.position))
	var d := spec.radius() * PlanetMath.angle(g0, g1)
	var c1 := PlanetCoord.from_global(spec, fr.to_global(e.position))
	var ll0 := c0.lat_lon(spec)
	var ll1 := c1.lat_lon(spec)
	print("    voo a 100 km/s por 60 s: %.0f km pela superfície (%.2f°, %.2f° → %.2f°, %.2f°), %d trocas de origem, altitude %.0f–%.0f km, %d ms" % [
		d / 1000.0, ll0[0], ll0[1], ll1[0], ll1[1], rebases, alt_min / 1000.0, alt_max / 1000.0, Time.get_ticks_msec() - t0])
	check(d > 5500000.0, "cruzou mais de 5.500 km do planeta (%.0f km)" % (d / 1000.0))
	check(alt_max - alt_min < 20000.0, "seguindo a curvatura, sem fugir para o espaço (%.0f–%.0f km)" % [alt_min / 1000.0, alt_max / 1000.0])
	check(e.position.length() < 7000.0, "o corpo segue perto do zero")
	w.dispose()


func test_aneis_saem_com_a_altitude() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, start)
	var g := PlanetGround.new(t, fr)
	var v := PlanetSurfaceView.new()
	v.setup(t, g, fr)
	v.min_ring = 2
	v.update(Vector3.ZERO)
	var rings := {}
	for k in v._want:
		rings[int(v._want[k].anel)] = true
	eq(rings.keys(), [2], "alto: só o anel grosso (sem física)")
	v.enabled = false
	v.update(Vector3.ZERO)
	eq(v._want.size(), 0, "bem alto: nenhum chunk")
	for k in v._tasks:
		WorkerThreadPool.wait_for_task_completion(int(v._tasks[k].id))
	v._tasks.clear()
	v.free()


func test_horizonte_por_altitude() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, start)
	var hv := HorizonView.new()
	hv.setup(t, fr)
	var up := PlanetMath.normalized(fr.to_global(Vector3.ZERO))
	var R := spec.radius()
	var results := {}
	for alt in [2.0, 10000.0, 1.0e6, 5.0e7]:
		var h := t.height_dir(up) + float(alt)
		var eye := PlanetMath.scale(up, R + h)
		var sel := hv.selection(eye, h)
		var deepest := 0
		var far_ang := 0.0
		for nd in sel:
			deepest = maxi(deepest, int(nd.nivel))
			far_ang = maxf(far_ang, PlanetMath.angle(up, PlanetQuadtree.center_dir(nd)))
		results[alt] = [sel.size(), deepest, rad_to_deg(far_ang), int(hv.stats.descartados_horizonte)]
		check(sel.size() < 900, "orçamento de nós respeitado a %s m (%d)" % [str(alt), sel.size()])
	print("    horizonte (nós, nível mais fundo, ângulo mais longe, descartados): %s" % [results])
	check(int(results[2.0][1]) >= 14, "no chão, nós finos perto do olho (nível %d)" % int(results[2.0][1]))
	check(int(results[2.0][3]) > 0, "no chão, o resto do planeta além do horizonte não é montado")
	check(float(results[2.0][2]) < float(results[5.0e7][2]), "mais alto, mais longe se vê")
	check(int(results[5.0e7][1]) < int(results[2.0][1]), "de longe, nós grossos")
	# O horizonte fica sempre abaixo do terreno detalhado (os chunks cobrem por cima).
	var c := PlanetCoord.from_global(spec, fr.to_global(Vector3.ZERO))
	var worst := INF
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 150:
		var s := clampf(PlanetTerrain.lerp_edge(t.chunk_bounds(c.i, c.j)[0], t.chunk_bounds(c.i, c.j)[2], 0, 1) + rng.randf_range(-0.0004, 0.0004), -1.0, 1.0)
		var tt := clampf(PlanetTerrain.lerp_edge(t.chunk_bounds(c.i, c.j)[1], t.chunk_bounds(c.i, c.j)[3], 0, 1) + rng.randf_range(-0.0004, 0.0004), -1.0, 1.0)
		var detailed := t.height_st(c.face, s, tt, 0)
		var macro := maxf(t.macro_at(c.face, s, tt), 0.0)
		worst = minf(worst, detailed - (macro - HorizonView.SINK))
	check(worst > 0.0, "relevo detalhado sempre acima do horizonte (folga mínima %.1f m)" % worst)
	hv.free()
