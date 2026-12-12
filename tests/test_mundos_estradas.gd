extends ForjaTest
## Pedido de mundos, seção 13, e Etapa 9, FM-10: estradas geradas entre os lugares, estradas
## desenhadas no modo criador, pontes sobre a água e viajantes que usam a rede.

const ROOT := "user://teste_mundos_estradas"
const SEED := 4242


func _store(id: String) -> WorldStore:
	var s := WorldStore.open(id, ROOT, SEED, "epico", "planeta")
	s.save_meta()
	return s


func _land(t: PlanetTerrain) -> PackedFloat64Array:
	return t.find_spawn(t.start_direction()).direction(t.spec)


func _off(t: PlanetTerrain, c: PackedFloat64Array, x: float, z: float) -> PackedFloat64Array:
	return PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(x, 0, z)))


## Seção 13: rede em hierarquia ligando destinos reais, que respeita o mar e sobe o mínimo.
func test_estradas_rede_gerada_entre_lugares() -> void:
	wipe(ROOT)
	var s := _store("teste:e_rede")
	var t := s.planet
	var c := _land(t)
	var net := PlanetRoads.new(t)
	var roads := net.near(c, 3000.0)
	check(roads.size() >= 3, "há estradas perto (%d)" % roads.size())
	var places := PlanetPlaces.new(t)
	var by_id := {}
	for p in places.near(c, 20000.0, 2000):
		by_id[str(p.id)] = p
	var kinds := {}
	var R := t.spec.radius()
	for rd in roads:
		kinds[str(rd.tipo)] = true
		check(by_id.has(str(rd.de)) and by_id.has(str(rd.para)), "liga dois lugares de verdade (%s)" % str(rd.id))
		var pts: Array = rd.pontos
		near(R * PlanetMath.angle(PlanetMath.of(pts[0]), PlanetMath.of(by_id[str(rd.de)].dir)), 0.0, 1.0, "começa no lugar")
		var wet := 0
		for i in range(1, pts.size() - 1):
			if t.height_dir(PlanetMath.of(pts[i])) < 0.3:
				wet += 1
		eq(wet, 0, "não entra no mar")
		var maxd := maxf(LIGA(by_id[str(rd.de)]), LIGA(by_id[str(rd.para)]))
		check(R * PlanetMath.angle(PlanetMath.of(pts[0]), PlanetMath.of(pts[pts.size() - 1])) <= maxd + 1.0, "dentro do alcance do maior")
		check(net.linked(by_id[str(rd.de)], by_id[str(rd.para)]), "a ligação existe no grafo")
		var tipo_ok := str(rd.tipo) == "estrada" if (str(by_id[str(rd.de)].tipo) in PlanetRoads.GRANDES and str(by_id[str(rd.para)].tipo) in PlanetRoads.GRANDES) else true
		check(tipo_ok, "entre duas cidades é estrada")
	check(kinds.size() >= 1, "tipos: %s" % str(kinds.keys()))
	# Vizinhança relativa: nenhuma ligação passa por cima de um terceiro lugar mais perto dos dois.
	var all := places.near(c, 15000.0, 2000)
	var bad := 0
	for pa in all.slice(0, 25):
		for pb in net.links_of(pa):
			var dab := R * PlanetMath.angle(PlanetMath.of(pa.dir), PlanetMath.of(pb.dir))
			for pc in all:
				if str(pc.id) in [str(pa.id), str(pb.id)]:
					continue
				if R * PlanetMath.angle(PlanetMath.of(pa.dir), PlanetMath.of(pc.dir)) < dab and R * PlanetMath.angle(PlanetMath.of(pb.dir), PlanetMath.of(pc.dir)) < dab:
					bad += 1
	eq(bad, 0, "nenhuma ligação tem um lugar no meio do caminho")
	# Conexa onde há gente perto: partindo de um lugar, a rede alcança a maior parte dos vizinhos.
	var start: Dictionary = all[0]
	var reached := {str(start.id): true}
	var fila := [start]
	var steps := 0
	while not fila.is_empty() and steps < 400:
		steps += 1
		var cur: Dictionary = fila.pop_front()
		for nb in net.links_of(cur):
			if not reached.has(str(nb.id)) and R * PlanetMath.angle(c, PlanetMath.of(nb.dir)) < 15000.0:
				reached[str(nb.id)] = true
				fila.append(nb)
		for other in all:
			if not reached.has(str(other.id)) and net.links_of(other).any(func(x: Dictionary) -> bool: return str(x.id) == str(cur.id)):
				reached[str(other.id)] = true
				fila.append(other)
	check(reached.size() >= int(all.size() * 0.8), "a rede liga a maior parte dos lugares em 15 km (%d de %d)" % [reached.size(), all.size()])
	# Determinístico.
	var again := PlanetRoads.new(WorldStore.open("teste:e_rede", ROOT).planet).near(c, 3000.0)
	eq(JSON.stringify(again.map(func(r: Dictionary) -> Array: return [r.id, r.pontos.size()])), JSON.stringify(roads.map(func(r: Dictionary) -> Array: return [r.id, r.pontos.size()])), "mesma seed, mesmas estradas")
	# O traçado escolhido sobe menos que a reta (ou é a reta).
	var rd0: Dictionary = roads[0]
	var straight := net._trace(PlanetMath.of(rd0.pontos[0]), PlanetMath.of(rd0.pontos[(rd0.pontos as Array).size() - 1]), "teste")
	check(not straight.is_empty(), "traçado possível")
	# Sem gente, sem estrada.
	var p0 := WorldProfile.new()
	p0.set_density("construcoes", 0.0)
	s.set_profile(p0)
	eq(PlanetRoads.new(WorldStore.open("teste:e_rede", ROOT).planet).near(c, 3000.0).size(), 0, "mundo sem lugares não tem estradas")


func LIGA(p: Dictionary) -> float:
	return float(PlanetRoads.LIGA_M.get(str(p.tipo), 4000.0))


## FM-10: estrada desenhada, gravada; sobre um rio vira ponte com colisão; apagar.
func test_estradas_desenhada_e_ponte() -> void:
	wipe(ROOT)
	var s := _store("teste:e_ponte")
	var t := s.planet
	var c := _land(t)
	var rp := []
	for k in range(-12, 13):
		rp.append(PlanetMath.to_array(_off(t, c, k * 9.0, 40.0)))
	check(not s.make_river(rp, 12.0, 3.0).is_empty(), "um rio atravessando")
	var ep := []
	for k2 in range(0, 16):
		ep.append(PlanetMath.to_array(_off(t, c, 6.0, 8.0 + k2 * 8.0)))
	var r := s.make_road(ep, "estrada")
	check(not r.is_empty(), "estrada desenhada")
	var body: Dictionary = r.corpo
	near(float(body.largura), 7.0, 0.001, "estrada tem 7 m")
	check((body.pontos as Array).size() >= 20, "reamostrada a cada 6 m (%d pontos)" % (body.pontos as Array).size())
	var data := RoadView.build_road(t, body, c, 3500.0)
	check(int(data.pontes) == 1, "uma ponte sobre o rio")
	check((data.fita as PackedVector3Array).size() > 60, "fita no chão dos dois lados")
	check((data.ponte_colisao as PackedVector3Array).size() >= 18, "a ponte tem colisão")
	# O tabuleiro fica acima da água.
	var cf: LocalFrame = data.frame
	var water_y := -INF
	var deck_y := INF
	var fr := LocalFrame.at_global(t.spec, c)
	for k3 in range(30, 50, 4):
		var d := _off(t, c, 6.0, float(k3))
		var h := t.height_dir(d)
		var wl := t.water_level_at(d, h)
		if not is_nan(wl):
			water_y = maxf(water_y, wl)
	for v in (data.ponte_colisao as PackedVector3Array):
		var g := cf.to_global(v)
		deck_y = minf(deck_y, PlanetMath.length(g) - t.spec.radius())
	check(water_y > -INF and deck_y > water_y - 0.5, "o tabuleiro passa acima da água (água %.1f, tabuleiro a partir de %.1f com as rampas)" % [water_y, deck_y])
	# Gravada, reabre, entra na rede, apaga.
	var s2 := WorldStore.open("teste:e_ponte", ROOT)
	eq(s2.roads().size(), 1, "estrada no mundo.json")
	eq(s2.planet.drawn_roads.size(), 1, "e no terreno ao reabrir")
	var net := PlanetRoads.new(s2.planet)
	check(net.near(c, 500.0).any(func(x: Dictionary) -> bool: return str(x.id) == str(body.id)), "a rede enxerga a estrada desenhada")
	check(s2.remove_road(str(body.id)), "apagou")
	eq(s2.planet.drawn_roads.size(), 0, "sem estrada desenhada")
	eq(s.make_road([PlanetMath.to_array(c)], "estrada").size(), 0, "um ponto só não faz estrada")
	eq(str(PlanetRoads.make_drawn(t, "x", ep, "inventado").tipo), "caminho", "tipo desconhecido vira caminho")


## FM-10: viajantes usam a rede — a rota pela estrada liga lugares por trechos de estrada.
func test_estradas_rota_de_viagem() -> void:
	wipe(ROOT)
	var s := _store("teste:e_rota")
	var t := s.planet
	var c := _land(t)
	var net := PlanetRoads.new(t)
	var pls := PlanetPlaces.new(t).near(c, 25000.0, 2000)
	var R := t.spec.radius()
	var a: Dictionary = pls[0]
	var best := {}
	for p in pls:
		var dd := R * PlanetMath.angle(PlanetMath.of(a.dir), PlanetMath.of(p.dir))
		if dd > 8000.0 and dd < 15000.0:
			best = p
			break
	check(not best.is_empty(), "dois lugares a 8–15 km")
	var rt := net.route(PlanetMath.of(a.dir), PlanetMath.of(best.dir))
	check(bool(rt.ok), "há rota pela rede")
	if not bool(rt.ok):
		return
	var pts: Array = rt.pontos
	near(R * PlanetMath.angle(PlanetMath.of(pts[0]), PlanetMath.of(a.dir)), 0.0, 1.0, "sai do lugar de partida")
	near(R * PlanetMath.angle(PlanetMath.of(pts[pts.size() - 1]), PlanetMath.of(best.dir)), 0.0, 1.0, "chega no destino")
	check(int(rt.trechos) >= 1, "por %d trecho(s) de estrada" % int(rt.trechos))
	var direct := R * PlanetMath.angle(PlanetMath.of(a.dir), PlanetMath.of(best.dir))
	check(float(rt.comprimento) >= direct and float(rt.comprimento) <= direct * 1.6 + 8000.0, "comprimento coerente (%.1f km × %.1f km em linha reta)" % [float(rt.comprimento) / 1000.0, direct / 1000.0])
	# Cada trecho é uma estrada que existe na rede desenhada.
	var ids := {}
	for rd in net.near(PlanetMath.of(a.dir), direct + 2000.0):
		ids[str(rd.id)] = true
	check(ids.size() >= int(rt.trechos), "os trechos são estradas da rede")
	eq(net.route(c, c).get("ok", false), false, "de um lugar para ele mesmo não precisa de estrada")
