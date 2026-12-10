extends ForjaTest
## Projeto Júpiter — Etapa 3 (Anexo VI, §195–197, §202, §206, §213): ruído em precisão dupla
## sem degraus em qualquer ponto do planeta, grades de chunk que casam na borda (inclusive entre
## faces), chão da simulação igual à malha, caminhada de quilômetros com troca de origem e
## alterações de terreno que valem em chunks nunca carregados.

var spec := PlanetSpec.jupiter()


func test_ruido_preciso_em_qualquer_lugar() -> void:
	var nz := PreciseNoise.new(5)
	var nz2 := PreciseNoise.new(5)
	eq(nz.noise(123.4, -55.1, 9.9, 100.0), nz2.noise(123.4, -55.1, 9.9, 100.0), "determinístico")
	# No outro lado do planeta (coordenadas de 70 milhões de metros), passo de 1 m: suave, sem
	# degraus de 8 m (o que o float de 32 bits faria).
	var worst := 0.0
	var vmax := 0.0
	for base in [PlanetMath.v(-6.99e7, 1234.5, -50.25), PlanetMath.v(4.9e7, 4.9e7, 1.0e3)]:
		var prev2 := 0.0
		var prev := 0.0
		for k in 200:
			var h := nz.fbm(PlanetMath.v(base[0] + k, base[1], base[2] + k * 0.5), 140.0, 3) * 30.0
			vmax = maxf(vmax, absf(h))
			if k >= 2:
				worst = maxf(worst, absf(h - 2.0 * prev + prev2))
			prev2 = prev
			prev = h
	check(worst < 0.25, "curvatura do relevo suave a cada metro (máx. %.3f m)" % worst)
	check(vmax > 1.0, "e o relevo existe (%.1f m)" % vmax)


func test_grades_casam_na_borda() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var c := PlanetCoord.from_lat_lon(spec, 12.0, 20.0)
	var res := 8
	var a := t.chunk_heights(c.face, c.i, c.j, res)
	var b := t.chunk_heights(c.face, c.i + 1, c.j, res)
	var worst := 0.0
	for iy in res + 1:
		worst = maxf(worst, absf(a[iy * (res + 1) + res] - b[iy * (res + 1)]))
	check(worst < 1e-6, "vizinho na mesma face: borda idêntica (" + str(worst) + " m)")
	# Entre faces: chunk na aresta da face +Z (i = N−1) e o vizinho do outro lado.
	var nn := spec.chunks_per_face_edge()
	var e := PlanetCoord.make(4, nn - 1, nn / 2)
	var pa := []
	for iy in res + 1:
		pa.append(t.vertex_global(4, nn - 1, nn / 2, res, res, iy, 0.0))
	var other := PlanetCoord.from_global(spec, PlanetMath.scale(PlanetMath.face_to_dir(4, 1.0 + 1e-9, -1.0 + 2.0 * (nn / 2 + 0.5) / nn), spec.radius()))
	check(other.face != 4, "o vizinho está em outra face (%d)" % other.face)
	var hb := t.chunk_heights(other.face, other.i, other.j, res)
	var ha := t.chunk_heights(4, nn - 1, nn / 2, res)
	var worst2 := 0.0
	var matched := 0
	for iy in res + 1:
		var pga: PackedFloat64Array = pa[iy]
		for q in (res + 1) * (res + 1):
			var pgb := t.vertex_global(other.face, other.i, other.j, res, q % (res + 1), q / (res + 1), 0.0)
			if PlanetMath.distance(pga, pgb) < 0.01:
				matched += 1
				worst2 = maxf(worst2, absf(ha[iy * (res + 1) + res] - hb[q]))
	eq(matched, res + 1, "todos os vértices da aresta têm par do outro lado")
	check(worst2 < 0.01, "e a mesma altura (%.4f m)" % worst2)


func _walk_world(reg: ContentRegistry, t: PlanetTerrain, start: PlanetCoord) -> Dictionary:
	var fr := LocalFrame.at_coord(spec, start)
	var ground := PlanetGround.new(t, fr)
	var w := SimWorld.new(reg)
	w.set_terrain(ground, Vector2.ZERO)
	return {"w": w, "g": ground, "fr": fr}


func test_chao_igual_a_malha() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, start)
	var g := PlanetGround.new(t, fr)
	# Nos vértices da grade física, o chão é o próprio vértice.
	var c := PlanetCoord.from_global(spec, fr.to_global(Vector3.ZERO))
	var worst := 0.0
	for q in 20:
		var ix := (q * 7) % (PlanetTerrain.PHYS_RES + 1)
		var iy := (q * 13) % (PlanetTerrain.PHYS_RES + 1)
		var h := t.height_st(c.face, PlanetTerrain.lerp_edge(t.chunk_bounds(c.i, c.j)[0], t.chunk_bounds(c.i, c.j)[2], ix, PlanetTerrain.PHYS_RES), PlanetTerrain.lerp_edge(t.chunk_bounds(c.i, c.j)[1], t.chunk_bounds(c.i, c.j)[3], iy, PlanetTerrain.PHYS_RES))
		var v := fr.to_local(t.vertex_global(c.face, c.i, c.j, PlanetTerrain.PHYS_RES, ix, iy, h))
		worst = maxf(worst, absf(g.surface_at(v.x, v.z) - v.y))
	check(worst < 0.01, "chão = vértice da malha (%.4f m)" % worst)
	# Sem degrau ao cruzar a borda entre chunks.
	var jump := 0.0
	for k in 400:
		var p := Vector3(-300.0 + k * 1.5, 0, 37.0)
		var a := g.surface_at(p.x, p.z)
		var b := g.surface_at(p.x + 0.05, p.z)
		jump = maxf(jump, absf(a - b))
	check(jump < 0.2, "sem degraus em 600 m de caminho (maior diferença em 5 cm: %.3f m)" % jump)
	near(g.altitude_at(0.0, 0.0), start.h, 0.5, "altitude sob a origem = altitude do ponto de entrada")


func test_caminhada_longa_com_troca_de_origem() -> void:
	var reg := make_registry()
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var r := _walk_world(reg, t, start)
	var w: SimWorld = r.w
	var g: PlanetGround = r.g
	var fr: LocalFrame = r.fr
	var e := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(0, g.surface_at(0, 0) + 0.1, 0), 0, "nenhum")
	e.props.set_base("velocidade", 40.0)          # supervelocidade: 10 km em ~4 min de simulação
	var g0 := fr.to_global(e.position)
	var rebases := 0
	var worst_ground := 0.0
	var steps := 0
	var dt := 1.0 / 30.0
	var path := 0.0
	var prev_g := g0
	while path < 10000.0 and steps < 30000:
		e.intent.move = Vector2(0.0, 1.0)
		e.intent.move_basis_yaw = 0.0
		w.step(dt)
		steps += 1
		var cur_g := fr.to_global(e.position)
		path += PlanetMath.distance(cur_g, prev_g)
		prev_g = cur_g
		if e.on_ground and steps % 15 == 0:
			worst_ground = maxf(worst_ground, absf(e.position.y - g.surface_at(e.position.x, e.position.z)))
		var nf := fr.maybe_rebase(e.position, 2048.0)
		if nf != null:
			w.rebase(fr.rebase_transform(nf))
			g.set_frame(nf)
			fr = nf
			rebases += 1
	var straight := spec.radius() * PlanetMath.angle(PlanetMath.normalized(g0), PlanetMath.normalized(fr.to_global(e.position)))
	print("    caminhada: %.1f km em %d passos, %d trocas de origem, distância em linha pela superfície %.1f km, consultas ao chão %d" % [path / 1000.0, steps, rebases, straight / 1000.0, g.queries])
	check(rebases >= 4, "a origem foi trocada várias vezes (%d)" % rebases)
	check(e.position.length() < 2600.0, "o corpo continua perto da origem física (%.0f m)" % e.position.length())
	check(worst_ground < 0.3, "sempre em pé no chão (pior %.3f m)" % worst_ground)
	check(straight > path * 0.6, "andou para a frente de verdade (%.1f km de %.1f km)" % [straight / 1000.0, path / 1000.0])
	w.dispose()


func test_cratera_em_chunk_nunca_carregado() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var target := PlanetCoord.from_lat_lon(spec, -40.0, 133.0)
	var d := target.direction(spec)
	var before := t.height_dir(d)
	var far_d := PlanetCoord.from_lat_lon(spec, -40.0, 133.05).direction(spec)
	var far_before := t.height_dir(far_d)
	var keys := t.add_edit({"tipo": "cratera", "centro": PlanetMath.to_array(d), "raio": 300.0, "valor": 40.0})
	check(keys.size() >= 4 and keys.size() <= 24, "registrada só nos chunks que toca (%d)" % keys.size())
	near(t.height_dir(d), before - 40.0 * 0.7, 0.01, "o fundo da cratera baixou")
	eq(t.height_dir(far_d), far_before, "longe dela nada mudou")
	# Salvar e reabrir: as alterações voltam pelo JSON e valem do mesmo jeito.
	var saved := JSON.stringify(t.edits)
	var t2 := PlanetTerrain.new(spec, 2026)
	var back: Dictionary = JSON.parse_string(saved)
	for k in back:
		t2.edits[int(k)] = back[k]
	near(t2.height_dir(d), before - 40.0 * 0.7, 0.01, "depois de reabrir, a cratera continua lá")


func test_entrada_em_terra_firme() -> void:
	var t := PlanetTerrain.new(spec, 77)
	var d := t.start_direction()
	var c := t.find_spawn(d)
	check(c.h >= 4.0 and c.h <= 1500.0, "entrada acima do mar e abaixo das montanhas (%.1f m)" % c.h)
	var b := t.gen.biome(c.direction(spec), c.h)
	check(b != "oceano", "não começa no mar (%s)" % b)


func test_mundo_planeta_salva_e_reabre() -> void:
	var root := "user://teste_planeta_universos"
	wipe(root)
	var reg := make_registry()
	var s := WorldStore.open("teste:planeta", root, 4242, "epico", "planeta")
	check(s.is_planet() and s.planet != null, "mundo novo no formato planeta")
	eq(s.save_meta(), OK, "metadados gravados")
	var enc := PlanetMode.encounter(s, {"universo": "teste:planeta", "jogador": "base:entidade.jhon_black"}, reg)
	eq(str(enc.mundo.formato), "planeta", "encontro planetário")
	var fr := LocalFrame.from_dict(s.planet.spec, enc.mundo.frame)
	# Anda 5 km (trocando de origem) e salva a posição.
	var p := Vector3(1200, 0, -800)
	var cur := fr
	for k in 4:
		p += Vector3(1100, 0, 300)
		var nf := cur.maybe_rebase(p, 1536.0)
		if nf != null:
			p = cur.rebase_transform(nf) * p
			cur = nf
	var here := PlanetCoord.from_global(s.planet.spec, cur.to_global(p))
	eq(s.save_planet_position(str(enc.mundo.quem), here, cur.ex, cur.dir_to_global(Vector3.FORWARD)), OK, "posição salva")
	# Uma cratera longe, num chunk nunca visto.
	var far := PlanetCoord.from_lat_lon(s.planet.spec, 33.0, -71.0)
	var h0 := s.planet.height_dir(far.direction(s.planet.spec))
	eq(s.edit_terrain({"tipo": "cratera", "centro": PlanetMath.to_array(far.direction(s.planet.spec)), "raio": 200.0, "valor": 30.0}), OK, "cratera gravada")
	# Fechar e reabrir.
	var s2 := WorldStore.open("teste:planeta", root)
	check(s2.is_planet(), "reabre como planeta")
	eq(int(s2.meta.seed), 4242, "mesma seed")
	near(s2.planet.height_dir(far.direction(s2.planet.spec)), h0 - 30.0 * 0.7, 0.01, "a cratera continua (chunk nunca carregado)")
	var enc2 := PlanetMode.encounter(s2, {"universo": "teste:planeta", "jogador": "base:entidade.jhon_black"}, reg)
	var fr2 := LocalFrame.from_dict(s2.planet.spec, enc2.mundo.frame)
	var back := PlanetCoord.from_global(s2.planet.spec, fr2.to_global(Vector3.ZERO))
	check(back.surface_distance(s2.planet.spec, here) < 0.01, "volta exatamente onde parou (%.4f m)" % back.surface_distance(s2.planet.spec, here))
	check(PlanetMath.angle(fr2.ex, cur.ex) < 1e-4, "com a mesma orientação do referencial (a câmera não gira)")
	# Mundos planos antigos continuam planos.
	var flat := WorldStore.open("teste:plano", root, 7, "pequeno")
	check(not flat.is_planet(), "sem formato = plano (nada migra sozinho)")


func test_streaming_nao_cresce_com_a_viagem() -> void:
	var t := PlanetTerrain.new(spec, 2026)
	var start := t.find_spawn(t.start_direction())
	var fr := LocalFrame.at_coord(spec, start)
	var g := PlanetGround.new(t, fr)
	var v := PlanetSurfaceView.new()
	v.setup(t, g, fr)
	var counts := []
	var p := Vector3.ZERO
	for k in 25:
		p += Vector3(800, 0, 0)
		var nf := fr.maybe_rebase(p, 1536.0)
		if nf != null:
			p = fr.rebase_transform(nf) * p
			fr = nf
			v.rebase(nf)
		var plan := v.plan(p)
		var keep := 0
		for key in plan:
			if PlanetSurfaceView.ring_for(float(plan[key].d)) >= 0:
				keep += 1
		counts.append(keep)
	var mn: int = counts.min()
	var mx: int = counts.max()
	print("    chunks mantidos em 20 km de viagem: entre %d e %d" % [mn, mx])
	check(mx < 160 and mx - mn < 40, "número de chunks limitado e estável (%d–%d)" % [mn, mx])
	v.free()
