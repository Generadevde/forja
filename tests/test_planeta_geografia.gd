extends ForjaTest
## Projeto Júpiter — Etapa 2 (Anexo VI, §197–198, §207): geografia macro determinística na
## esfera — oceanos na proporção pedida, dezenas a centenas de continentes, cordilheiras,
## clima por latitude e altitude, biomas — sem costura entre faces e sem memória por área.

var spec := PlanetSpec.jupiter()


func _grid(level: int) -> Array:
	var out := []
	var n := 1 << level
	for f in 6:
		for y in n:
			for x in n:
				out.append(PlanetQuadtree.node(f, level, x, y))
	return out


func test_deterministico_e_sem_costura() -> void:
	var a := PlanetGenerator.new(spec, 2026)
	var b := PlanetGenerator.new(spec, 2026)
	var c := PlanetGenerator.new(spec, 99)
	var same := true
	var diff := 0
	# Ordem de visita diferente, mesmo resultado.
	var dirs := []
	for k in 400:
		dirs.append(PlanetGenerator.fibonacci_dir(k, 400))
	var first := []
	for d in dirs:
		first.append(a.elevation(d))
	dirs.reverse()
	first.reverse()
	for k in dirs.size():
		if absf(b.elevation(dirs[k]) - float(first[k])) > 1e-6:
			same = false
		if absf(c.elevation(dirs[k]) - float(first[k])) > 50.0:
			diff += 1
	check(same, "mesma seed, mesma geografia em qualquer ordem")
	check(diff > 300, "outra seed, outro planeta (%d de 400 pontos diferentes)" % diff)
	# Arestas: o mesmo ponto visto pelas duas faces dá o mesmo valor.
	var worst := 0.0
	for f in 6:
		for t in [-0.9, -0.3, 0.2, 0.75]:
			var d1 := PlanetMath.face_to_dir(f, 1.0, t)
			var fst := PlanetMath.dir_to_face(PlanetMath.face_to_dir(f, 1.0 + 1e-12, t))
			var d2 := PlanetMath.face_to_dir(int(fst[0]), float(fst[1]), float(fst[2]))
			worst = maxf(worst, absf(a.elevation(d1) - a.elevation(d2)))
	check(worst < 0.5, "sem degrau nas arestas entre faces (%.3f m)" % worst)


func test_oceanos_continentes_e_relevo() -> void:
	var g := PlanetGenerator.new(spec, 2026)
	var cells := _grid(6)
	var land := {}
	var n_land := 0
	var hmax := -INF
	var hmin := INF
	var biomes := {}
	for nd in cells:
		var d := PlanetQuadtree.center_dir(nd)
		var e := g.elevation(d)
		hmax = maxf(hmax, e)
		hmin = minf(hmin, e)
		biomes[g.biome(d, e)] = true
		if e >= 0.0:
			land[PlanetQuadtree.key(int(nd.face), 6, int(nd.x), int(nd.y))] = nd
			n_land += 1
	# A proporção é por área; as células equiangulares variam um pouco — tolerância de 5 pontos.
	var ocean := 1.0 - float(n_land) / cells.size()
	near(ocean, 0.62, 0.05, "oceanos ~62%% da superfície (%.1f%%)" % (ocean * 100.0))
	var g2 := PlanetGenerator.new(PlanetSpec.new({"oceanos": 0.3}), 2026)
	var land2 := 0
	for k in 2000:
		if g2.elevation(PlanetGenerator.fibonacci_dir(k, 2000)) >= 0.0:
			land2 += 1
	near(1.0 - land2 / 2000.0, 0.3, 0.03, "a proporção de oceanos é configurável")
	# Continentes = componentes de terra ligados (vizinhos atravessam as faces).
	var parent := {}
	for k in land:
		parent[k] = k
	var roots := {}
	for k in land:
		var nd: Dictionary = land[k]
		for dir in 4:
			var nb := PlanetQuadtree.neighbor(nd, dir)
			var kb := PlanetQuadtree.key(int(nb.face), 6, int(nb.x), int(nb.y))
			if parent.has(kb):
				_union(parent, k, kb)
	for k in land:
		var r := _find(parent, k)
		roots[r] = int(roots.get(r, 0)) + 1
	var big := 0
	for r in roots:
		if int(roots[r]) >= 3:
			big += 1
	print("    terra em %d de %d células de ~1.700 km: %d massas de terra, %d com 3+ células; relevo de %.0f m a %.0f m; biomas: %s" % [n_land, cells.size(), roots.size(), big, hmin, hmax, ", ".join(PackedStringArray(biomes.keys()))])
	check(big >= 10 and big <= 1000, "dezenas a centenas de continentes (%d)" % big)
	check(hmax > 5000.0, "cordilheiras altas (%.0f m)" % hmax)
	check(hmin < -5000.0, "fossas oceânicas (%.0f m)" % hmin)
	check(biomes.size() >= 8, "diversidade de biomas (%d)" % biomes.size())


func _find(parent: Dictionary, x: int) -> int:
	var r := x
	while int(parent[r]) != r:
		r = int(parent[r])
	var c := x
	while int(parent[c]) != r:
		var nx := int(parent[c])
		parent[c] = r
		c = nx
	return r


func _union(parent: Dictionary, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


func test_clima_por_latitude_e_altitude() -> void:
	var g := PlanetGenerator.new(spec, 7)
	var eq_t := 0.0
	var pole_t := 0.0
	for k in 60:
		var lon := k * 6.0
		eq_t += g.temperature(PlanetMath.dir_from_lat_lon(0.0, lon), 0.0)
		pole_t += g.temperature(PlanetMath.dir_from_lat_lon(85.0, lon), 0.0)
	eq_t /= 60.0
	pole_t /= 60.0
	check(eq_t > 25.0 and pole_t < -10.0, "equador quente (%.1f °C), polos frios (%.1f °C)" % [eq_t, pole_t])
	var d := PlanetMath.dir_from_lat_lon(10.0, 10.0)
	near(g.temperature(d, 0.0) - g.temperature(d, 3000.0), 19.5, 0.01, "3 km acima, 19,5 °C mais frio")
	var hot := PlanetGenerator.new(PlanetSpec.new({"temperatura_media_c": 40.0}), 7)
	check(hot.temperature(d, 0.0) > g.temperature(d, 0.0) + 20.0, "temperatura média configurável")


func test_memoria_nao_cresce_com_a_area() -> void:
	# O gerador guarda só os ruídos: o mesmo custo para um planeta de 1.000 km e um de Júpiter.
	var small := PlanetGenerator.new(PlanetSpec.new({"raio_m": 1000000.0}), 3)
	var big := PlanetGenerator.new(spec, 3)
	eq(small.get_property_list().size(), big.get_property_list().size(), "mesmos campos")
	var t0 := Time.get_ticks_usec()
	for k in 2000:
		big.sample(PlanetGenerator.fibonacci_dir(k, 2000))
	var us := (Time.get_ticks_usec() - t0) / 2000.0
	print("    amostra completa (elevação, bioma, clima): %.1f µs por ponto nesta CPU" % us)
	check(us < 2000.0, "amostrar um ponto é barato")


func test_malhas_do_globo_sem_frestas() -> void:
	# Duas malhas vizinhas do outro lado de uma aresta de face: os vértices da borda coincidem
	# (sem rachaduras), triângulos de frente para fora (horário, regra do Godot) e normais para fora.
	var g := PlanetGenerator.new(spec, 2026)
	var gv := GlobeView.new()
	gv.setup(g)
	var a := PlanetQuadtree.node(4, 3, 7, 3)
	var b := PlanetQuadtree.neighbor(a, 0)
	check(int(b.face) != 4, "o vizinho está em outra face")
	var ja := {"nd": a, "out": {}, "gid": 0}
	var jb := {"nd": b, "out": {}, "gid": 0}
	gv._build(ja)
	gv._build(jb)
	var n := GlobeView.RES + 1
	var va: PackedVector3Array = ja.out.v
	var vb: PackedVector3Array = jb.out.v
	var pa: Vector3 = ja.out.pos
	var pb: Vector3 = jb.out.pos
	var worst := 0.0
	for jy in n:
		var p := pa + va[jy * n + GlobeView.RES]
		var best := INF
		for q in n * n:
			best = minf(best, p.distance_to(pb + vb[q]))
		worst = maxf(worst, best)
	check(worst < 0.002, "borda comum sem fresta (%.5f unidades de %d)" % [worst, int(GlobeView.VIEW_R)])
	var idx: PackedInt32Array = ja.out.i
	var v0 := va[idx[0]]
	var v1 := va[idx[1]]
	var v2 := va[idx[2]]
	var radial := (pa + v0).normalized()
	check((v1 - v0).cross(v2 - v0).dot(radial) < 0.0, "triângulo horário visto de fora (frente no Godot)")
	var norms: PackedVector3Array = ja.out.n
	var outward := 0
	for q in n * n:
		if norms[q].dot((pa + va[q]).normalized()) > 0.0:
			outward += 1
	eq(outward, n * n, "normais para fora")
	gv.free()
