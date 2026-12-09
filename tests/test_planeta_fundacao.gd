extends ForjaTest
## Projeto Júpiter — Etapa 1 (Anexo VI, §192–196, §213): números do planeta, esfera cúbica
## equiangular, coordenadas de alta precisão, quadtree com vizinhos entre faces, distâncias
## geodésicas, volta ao redor do planeta, travessia dos polos, referencial local com gravidade
## radial e origem flutuante.

var spec := PlanetSpec.jupiter()


func _rand_dir(rng: RandomNumberGenerator) -> PackedFloat64Array:
	while true:
		var p := PlanetMath.v(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		var l := PlanetMath.length(p)
		if l > 0.05 and l <= 1.0:
			return PlanetMath.scale(p, 1.0 / l)
	return PlanetMath.v(0, 1, 0)


func test_dimensoes_de_jupiter() -> void:
	near(spec.radius() / 1000.0, 69911.0, 0.001, "raio médio 69.911 km")
	near(spec.diameter() / 1000.0, 139822.0, 0.001, "diâmetro 139.822 km")
	near(spec.circumference() / 1000.0, 439264.0, 1.0, "circunferência ~439.264 km")
	near(spec.area_m2() / 1e15, 61.42, 0.05, "área ~61,4 bilhões de km²")
	var cap := spec.chunk_capacity()
	check(cap > 930_000_000_000 and cap < 945_000_000_000, "~937 bilhões de chunks de capacidade (%d)" % cap)
	check(spec.chunk_level() >= 18 and spec.chunk_level() <= 20, "nível da quadtree do chunk: %d" % spec.chunk_level())
	print("    ", spec.summary())
	var small := PlanetSpec.new({"raio_m": 1_000_000.0})
	check(small.chunk_capacity() < cap, "outros mundos podem ter outro tamanho")
	eq(PlanetSpec.new({"gravidade": 3.7}).gravity(), 3.7, "gravidade é regra do universo, não massa de Júpiter")


func test_esfera_cubica_ida_e_volta() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	var faces := {}
	for k in 3000:
		var d := _rand_dir(rng)
		var fst := PlanetMath.dir_to_face(d)
		faces[int(fst[0])] = true
		if k % 500 == 0:
			check(absf(float(fst[1])) <= 1.0 and absf(float(fst[2])) <= 1.0, "s, t dentro da face")
		var back := PlanetMath.face_to_dir(int(fst[0]), float(fst[1]), float(fst[2]))
		worst = maxf(worst, PlanetMath.angle(d, back))
	check(worst < 1e-12, "direção → face → direção (pior " + str(worst) + " rad)")
	print("    esfera cúbica: pior erro de ida e volta ", worst, " rad (", worst * spec.radius() * 1000.0, " mm na superfície)")
	eq(faces.size(), 6, "as seis faces aparecem")
	# Arestas e cantos exatos.
	for f in 6:
		for st in [[-1.0, -1.0], [1.0, 1.0], [1.0, -1.0], [0.0, 1.0]]:
			var d2 := PlanetMath.face_to_dir(f, float(st[0]), float(st[1]))
			check(absf(PlanetMath.length(d2) - 1.0) < 1e-14, "canto/aresta da face %d unitário" % f)


func test_coordenadas_milimetricas_em_qualquer_lugar() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var worst := 0.0
	var worst_local := 0.0
	for k in 2000:
		var d := _rand_dir(rng)
		var alt := rng.randf_range(-12000.0, 60000.0)
		var p := PlanetMath.scale(d, spec.radius() + alt)
		var c := PlanetCoord.from_global(spec, p)
		worst = maxf(worst, PlanetMath.distance(p, c.to_global(spec)))
		worst_local = maxf(worst_local, maxf(absf(c.x), absf(c.z)))
		var c2 := PlanetCoord.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
		if k % 400 == 0:
			check(PlanetMath.distance(p, c2.to_global(spec)) < 0.001, "salvar/carregar (JSON) mantém o milímetro")
	check(worst < 0.001, "global → coordenada → global: pior " + str(worst) + " m")
	print("    coordenadas: pior erro em 2000 pontos de −12 km a +60 km de altitude: ", worst * 1000.0, " mm")
	check(worst_local < 200.0, "posição local sempre dentro do chunk (até %.1f m do centro)" % worst_local)
	# Lat/lon de volta.
	var ll := PlanetCoord.from_lat_lon(spec, -33.456789, 151.123456, 120.0).lat_lon(spec)
	near(ll[0], -33.456789, 1e-9, "latitude")
	near(ll[1], 151.123456, 1e-9, "longitude")
	# Chave do chunk: única e inversível, inclusive no último chunk da última face.
	var n := spec.chunks_per_face_edge()
	var last := PlanetCoord.make(5, n - 1, n - 1)
	var kk := last.chunk_key(spec)
	eq(kk, spec.chunk_capacity() - 1, "última chave = capacidade − 1 (64 bits)")
	eq(PlanetCoord.key_to_chunk(spec, kk), [5, n - 1, n - 1], "chave volta ao chunk")


func test_tamanho_dos_chunks_na_esfera() -> void:
	# Equiangular: o chunk varia pouco do centro ao canto da face (registrar, não esconder).
	var n := spec.chunks_per_face_edge()
	var sizes := []
	for pos in [[n / 2, n / 2], [0, n / 2], [0, 0], [n / 4, n / 3], [n - 1, n - 1]]:
		var a := PlanetCoord.chunk_center_dir(spec, 4, int(pos[0]), int(pos[1]))
		var b := PlanetCoord.chunk_center_dir(spec, 4, int(pos[0]) + (1 if int(pos[0]) < n - 1 else -1), int(pos[1]))
		sizes.append(spec.radius() * PlanetMath.angle(a, b))
	var mn: float = sizes.min()
	var mx: float = sizes.max()
	print("    lado do chunk de %.1f m (canto) a %.1f m (centro); nominal %.0f m" % [mn, mx, spec.chunk_m()])
	check(mn > 256.0 * 0.6 and mx < 256.0 * 1.4, "lado entre 60%% e 140%% do nominal")


func test_volta_ao_redor_do_planeta() -> void:
	# Ida e volta pelo equador em passos de 10 km, andando sempre "para frente" no plano
	# tangente: atravessa quatro faces e volta ao ponto de partida (§213).
	var start := PlanetCoord.from_lat_lon(spec, 0.0, 0.0)
	var p := start.to_global(spec)
	var heading := PlanetMath.v(1, 0, 0)          # leste no equador em lon 0
	var step := 10000.0
	var faces := {}
	var walked := 0.0
	var steps := int(ceil(spec.circumference() / step))
	for k in steps:
		var up := PlanetMath.normalized(p)
		heading = PlanetMath.normalized(PlanetMath.mad(heading, up, -PlanetMath.dot(heading, up)))
		var ang := step / spec.radius()
		var nd := PlanetMath.add(PlanetMath.scale(up, cos(ang)), PlanetMath.scale(heading, sin(ang)))
		var axis := PlanetMath.cross(up, heading)
		heading = PlanetMath.cross(axis, nd)
		p = PlanetMath.scale(nd, spec.radius())
		walked += step
		faces[PlanetMath.face_of(nd)] = true
	var back := PlanetCoord.from_global(spec, p)
	var miss := back.surface_distance(spec, start)
	var expected_miss := walked - spec.circumference()
	near(miss, absf(expected_miss), 1.0, "voltou ao ponto de partida (sobra %.1f m do último passo)" % miss)
	eq(faces.size(), 4, "atravessou as quatro faces do equador")
	near(start.surface_distance(spec, PlanetCoord.from_lat_lon(spec, 0.0, 180.0)), spec.circumference() * 0.5, 1.0, "antípoda a meia volta")
	near(start.surface_distance(spec, PlanetCoord.from_lat_lon(spec, 90.0, 0.0)), spec.circumference() * 0.25, 1.0, "polo a um quarto de volta")


func test_travessia_dos_polos() -> void:
	# Andar de 85°S até 85°N passando pelo polo norte pelo outro lado (meridiano 0 → 180).
	var a := PlanetCoord.from_lat_lon(spec, 60.0, 0.0)
	var b := PlanetCoord.from_lat_lon(spec, 60.0, 180.0)
	var da := a.direction(spec)
	var db := b.direction(spec)
	var faces := []
	var prev := PlanetCoord.from_global(spec, PlanetMath.scale(da, spec.radius()))
	var max_jump := 0.0
	var n := 2000
	for k in range(1, n + 1):
		var d := PlanetMath.slerp(da, db, float(k) / n)
		var c := PlanetCoord.from_global(spec, PlanetMath.scale(d, spec.radius()))
		if faces.is_empty() or faces[-1] != c.face:
			faces.append(c.face)
		max_jump = maxf(max_jump, c.surface_distance(spec, prev))
		prev = c
	check(2 in faces, "passou pela face do polo norte (+Y): %s" % str(faces))
	near(max_jump, a.surface_distance(spec, b) / n, 1.0, "sem saltos ao trocar de face (passos iguais)")
	near(a.surface_distance(spec, b), spec.radius() * deg_to_rad(60.0), 1.0, "60° de arco pelo polo")
	# No polo exato nada vira NaN.
	var pole := PlanetCoord.from_lat_lon(spec, 90.0, 0.0)
	var fr := LocalFrame.at_coord(spec, pole)
	check(not is_nan(fr.ex[0]) and absf(PlanetMath.dot(fr.ex, fr.ey)) < 1e-12, "referencial no polo bem definido")
	eq(fr.north_at(Vector3.ZERO), Vector3.ZERO, "no polo não há norte (sem inventar direção)")


func test_quadtree_e_vizinhos_entre_faces() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 200:
		var d := _rand_dir(rng)
		var lvl := rng.randi_range(0, 22)
		var nd := PlanetQuadtree.node_at(d, lvl)
		if k % 40 == 0:
			check(PlanetQuadtree.contains(nd, d), "o nó contém o ponto")
		var k2 := PlanetQuadtree.key(int(nd.face), int(nd.nivel), int(nd.x), int(nd.y))
		if JSON.stringify(PlanetQuadtree.unkey(k2)) != JSON.stringify(nd):
			check(false, "chave do nó volta igual")
		if lvl > 0:
			var par := PlanetQuadtree.parent(nd)
			if k % 40 == 0:
				check(nd in PlanetQuadtree.children(par), "filho do pai")
	# Vizinhos atravessando arestas: cada vizinho está a um lado de distância e o vizinho do
	# vizinho na direção oposta volta (ou é adjacente) — testado nas bordas de todas as faces.
	var bad := 0
	for f in 6:
		for lvl in [3, 10, 19]:
			var n: int = 1 << int(lvl)
			for edge in [[n - 1, n / 2, 0], [0, n / 2, 1], [n / 2, n - 1, 2], [n / 2, 0, 3]]:
				var nd := PlanetQuadtree.node(f, lvl, int(edge[0]), int(edge[1]))
				var nb := PlanetQuadtree.neighbor(nd, int(edge[2]))
				var dist := spec.radius() * PlanetMath.angle(PlanetQuadtree.center_dir(nd), PlanetQuadtree.center_dir(nb))
				var side := PlanetQuadtree.edge_m(spec, nd)
				if int(nb.face) == f or dist > side * 1.6 or dist < side * 0.5:
					bad += 1
	eq(bad, 0, "vizinhos do outro lado das arestas: outra face, a um lado de distância")
	# Seleção por distância: detalhe só perto do olho, e não cresce com o tamanho do planeta.
	var eye := PlanetMath.scale(PlanetMath.dir_from_lat_lon(10.0, 20.0), spec.radius() + 300.0)
	var leaves := PlanetQuadtree.select(spec, eye, spec.chunk_level(), 1.2)
	var deepest := 0
	for lf in leaves:
		deepest = maxi(deepest, int(lf.nivel))
	print("    quadtree: %d nós para o planeta inteiro com detalhe de chunk sob o olho (nível %d)" % [leaves.size(), deepest])
	check(leaves.size() < 1500, "poucas folhas (%d) para ver de perto e de longe" % leaves.size())
	check(deepest >= spec.chunk_level() - 1, "detalhe de chunk sob o olho")


func test_referencial_local_e_gravidade_radial() -> void:
	var c := PlanetCoord.from_lat_lon(spec, 37.5, -122.25, 0.0)
	var fr := LocalFrame.at_coord(spec, c)
	near(fr.altitude_at(Vector3.ZERO), 0.0, 0.001, "origem no chão")
	var worst := 0.0
	for p in [Vector3(3000, 12, -2500), Vector3(-1500, 800, 900), Vector3(0.25, 0, -0.25)]:
		var g := fr.to_global(p)
		worst = maxf(worst, (fr.to_local(g) - p).length())
	check(worst < 0.002, "local → global → local (pior %.4f m)" % worst)
	check(fr.up_at(Vector3.ZERO).distance_to(Vector3.UP) < 1e-6, "na origem, para cima = y")
	# A 10 km dali, o "para cima" já se inclina com a curvatura (sem vertical global fixa).
	var far := Vector3(10000, 0, 0)
	var up_far := fr.up_at(far)
	near(Vector3.UP.angle_to(up_far), 10000.0 / spec.radius(), 2e-6, "a 10 km a vertical inclina 10 km/raio rad")
	var gp := fr.gravity_at(far, 9.8)
	var to_center := (fr.to_local(PlanetMath.v(0, 0, 0)) - far).normalized()
	check(gp.normalized().dot(to_center) > 0.9999999, "gravidade aponta para o centro do planeta")
	near(gp.length(), 9.8, 0.0001, "com a intensidade das regras")
	# A curvatura faz o chão "cair": 10 km adiante na tangente já estão ~0,7 m acima da esfera.
	near(fr.altitude_at(far), 10000.0 * 10000.0 / (2.0 * spec.radius()), 0.01, "queda da curvatura a 10 km")


func test_origem_flutuante_preserva_tudo() -> void:
	var fr := LocalFrame.at_coord(spec, PlanetCoord.from_lat_lon(spec, 44.9, 89.9))
	# Corpos espalhados, com velocidades; o jogador se afasta 3 km e a origem muda.
	var bodies := [Vector3(2950, 3, 40), Vector3(3010, 1.2, -25), Vector3(-80, 0, 0), Vector3(2990, 250, 10)]
	var vels := [Vector3(12, 0, -3), Vector3(0, 9.5, 0), Vector3(-1, 0, 1), Vector3(330, 0, 0)]
	var player := Vector3(3000, 2, 0)
	var nf := fr.maybe_rebase(player)
	check(nf != null, "longe da origem: muda")
	check(fr.maybe_rebase(Vector3(100, 0, 100)) == null, "perto: não muda")
	var t := fr.rebase_transform(nf)
	var worst := 0.0
	var worst_v := 0.0
	for k in bodies.size():
		var before_g := fr.to_global(bodies[k])
		var after_l: Vector3 = t * bodies[k]
		worst = maxf(worst, PlanetMath.distance(before_g, nf.to_global(after_l)))
		var vg := fr.dir_to_global(vels[k])
		var vl: Vector3 = t.basis * vels[k]
		worst_v = maxf(worst_v, PlanetMath.distance(vg, nf.dir_to_global(vl)))
	check(worst < 0.003, "posição verdadeira no planeta igual depois da troca (pior %.4f m)" % worst)
	check(worst_v < 0.0005, "velocidades iguais no espaço (pior %.5f m/s)" % worst_v)
	check((t * player).length() < 300.0, "o jogador volta para perto da origem física (%.1f m)" % (t * player).length())
	# Mil trocas seguidas numa viagem de 3.000 km: o erro não cresce sem limite.
	var p := Vector3.ZERO
	var g0 := fr.to_global(p)
	var cur := fr
	var heading := Vector3(1, 0, 0)
	var moved := 0.0
	for k in 1000:
		p += heading * 3000.0
		moved += 3000.0
		var nxt := cur.maybe_rebase(p)
		if nxt != null:
			var tt := cur.rebase_transform(nxt)
			p = tt * p
			heading = (tt.basis * heading)
			heading = (heading - nxt.up_at(p) * heading.dot(nxt.up_at(p))).normalized()
			cur = nxt
	var travelled := spec.radius() * PlanetMath.angle(PlanetMath.normalized(g0), PlanetMath.normalized(cur.to_global(p)))
	near(travelled / moved, 1.0, 0.001, "3.000 km depois, a distância percorrida confere (%.1f km)" % (travelled / 1000.0))
	check(p.length() < 4000.0, "e o corpo continua perto da origem física")
