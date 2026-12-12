extends ForjaTest
## Etapa 9, FM-05 (fatia M4 dos mundos): lagos, rios que descem do alto para o baixo, cachoeiras,
## mar, e nadar/afundar pelas leis do universo.

const ROOT := "user://teste_mundos_agua"
const SEED := 4242
const U := "base:universo.exemplos"


func _store(id: String) -> WorldStore:
	var s := WorldStore.open(id, ROOT, SEED, "epico", "planeta")
	s.save_meta()
	return s


func _land(t: PlanetTerrain) -> PackedFloat64Array:
	return t.find_spawn(t.start_direction()).direction(t.spec)


func _off(t: PlanetTerrain, c: PackedFloat64Array, x: float, z: float) -> PackedFloat64Array:
	return PlanetMath.normalized(LocalFrame.at_global(t.spec, c).to_global(Vector3(x, 0, z)))


func _lv(t: PlanetTerrain, d: PackedFloat64Array) -> float:
	return t.water_level_at(d, t.height_dir(d))


## Lago: encher uma área até um nível; a borda baixa vira represa.
func test_agua_lago_enche_ate_o_nivel() -> void:
	wipe(ROOT)
	var s := _store("teste:a_lago")
	var t := s.planet
	var c := _land(t)
	# Uma bacia: cava 10 m no meio.
	for q in 4:
		s.brush_terrain("abaixar", c, 50.0, 3.0)
	var h0 := t.height_dir(c)
	var nivel := h0 + 6.0
	var r := s.make_lake(c, 60.0, nivel, "Lago Azul")
	check(not r.is_empty() and str(r.corpo.tipo) == "lago", "lago criado")
	near(_lv(t, c), nivel, 0.001, "no fundo da bacia a água está no nível pedido")
	check(is_nan(_lv(t, _off(t, c, 200, 0))), "longe do lago, seco")
	var hi := _off(t, c, 0, 30)
	check(t.height_dir(hi) > nivel or not is_nan(_lv(t, hi)), "dentro do círculo, água onde o chão está abaixo do nível")
	# Represa: nenhum ponto da borda do círculo fica abaixo do nível.
	var low := 0
	for k in 24:
		var a := TAU * k / 24.0
		var p := _off(t, c, cos(a) * 60.0, sin(a) * 60.0)
		if t.height_dir(p) < nivel:
			low += 1
	eq(low, 0, "a borda do lago ficou acima da água (represa)")
	# Grava e reabre.
	var s2 := WorldStore.open("teste:a_lago", ROOT)
	eq(s2.waters().size(), 1, "o lago está no mundo.json")
	near(_lv(s2.planet, c), nivel, 0.001, "reabrindo, o lago continua")
	check(not s2.can_resize(), "mundo com água conta como mexido")
	# Apagar.
	check(s2.remove_water(str(r.corpo.id)), "apagou o lago")
	check(is_nan(_lv(s2.planet, c)), "sem lago, a bacia fica seca")
	check(not s2.remove_water("nao_existe"), "apagar o que não existe não quebra")


## Rio: a água sempre desce; o leito é cavado onde o chão sobe; cachoeira onde cai de uma vez.
func test_agua_rio_desce_do_alto_para_o_baixo() -> void:
	wipe(ROOT)
	var s := _store("teste:a_rio")
	var t := s.planet
	var c := _land(t)
	# Uma rampa: alto em z = -150, baixo em z = +150, com um degrau (penhasco) no meio e um morrinho.
	var top := _off(t, c, 0, -120)
	for q in 6:
		s.brush_terrain("levantar", top, 110.0, 5.0)
	var bump := _off(t, c, 0, 80)
	s.brush_terrain("levantar", bump, 25.0, 6.0)
	var path := []
	for z in range(150, -151, -15):           # desenhado de baixo para cima de propósito
		path.append(PlanetMath.to_array(_off(t, c, 0, float(z))))
	var r := s.make_river(path, 10.0, 2.0, "Rio Claro")
	check(not r.is_empty(), "rio criado")
	var body: Dictionary = r.corpo
	var lv: Array = body.niveis
	var down := true
	for i in range(1, lv.size()):
		if float(lv[i]) > float(lv[i - 1]) + 0.0001:
			down = false
	check(down, "o nível nunca sobe ao longo do rio (%d pontos)" % lv.size())
	var first := PlanetMath.of(body.pontos[0])
	var last := PlanetMath.of(body.pontos[(body.pontos as Array).size() - 1])
	check(PlanetMath.angle(first, top) < PlanetMath.angle(last, top), "começa no alto, mesmo desenhado de baixo para cima")
	check(int(body.quedas) >= 1, "a encosta forte vira cachoeira (%d)" % int(body.quedas))
	# Água ao longo do caminho e leito abaixo dela.
	var wet := 0
	var under := 0
	for z2 in range(-140, 141, 20):
		var p := _off(t, c, 0, float(z2))
		var w := _lv(t, p)
		if not is_nan(w):
			wet += 1
			if t.height_dir(p) < w - 0.5:
				under += 1
	check(wet >= 12, "há água ao longo do caminho (%d de 15)" % wet)
	check(under >= 12, "e o leito ficou abaixo dela (%d)" % under)
	check(is_nan(_lv(t, _off(t, c, 40, 0))), "fora da largura, seco")
	# O morrinho no caminho foi cortado: o leito passa por baixo do nível de antes.
	var bw := _lv(t, bump)
	check(not is_nan(bw) and t.height_dir(bump) < bw, "onde o chão subia, o leito foi cavado (canal)")
	# Reabrir.
	var s2 := WorldStore.open("teste:a_rio", ROOT)
	near(_lv(s2.planet, _off(t, c, 0, 0)), _lv(t, _off(t, c, 0, 0)), 0.001, "reabrindo, o rio continua")
	eq(s.make_river([PlanetMath.to_array(c)], 10.0, 2.0).size(), 0, "caminho de um ponto só não faz rio")


## Mar: abaixar o chão abaixo de 0 faz mar (o de sempre).
func test_agua_mar_e_chao_da_fisica() -> void:
	wipe(ROOT)
	var s := _store("teste:a_mar")
	var t := s.planet
	var c := _land(t)
	var h := t.height_dir(c)
	check(is_nan(_lv(t, c)), "terra firme, seco")
	for q in int(ceil((h + 6.0) / 10.0)) + 1:
		s.brush_terrain("abaixar", c, 60.0, 10.0)
	check(t.height_dir(c) < 0.0, "chão abaixo de zero")
	near(_lv(t, c), 0.0, 0.0001, "o mar entra (nível 0)")
	# O chão da física sabe onde está a água.
	var fr := LocalFrame.at_global(t.spec, c)
	var g := PlanetGround.new(t, fr)
	var wy := g.water_at(0.0, 0.0)
	check(wy > g.surface_at(0.0, 0.0), "superfície da água acima do fundo no referencial local")
	near(wy, fr.to_local(PlanetMath.scale(c, t.spec.radius())).y, 0.01, "na altura do nível do mar")
	var dry := PlanetGround.new(t, LocalFrame.at_global(t.spec, _off(t, c, 600, 0)))
	check(dry.water_at(0.0, 0.0) < -1.0e30, "longe, seco")


## Nadar e afundar seguem as leis do universo.
func test_agua_nadar_e_afundar() -> void:
	wipe(ROOT)
	var reg := make_registry("mundos_agua")
	var s := _store("teste:a_nado")
	var t := s.planet
	var c := _land(t)
	for q in 5:
		s.brush_terrain("abaixar", c, 60.0, 4.0)
	var lake := s.make_lake(c, 70.0, t.height_dir(c) + 8.0)
	check(not lake.is_empty(), "um lago de 8 m de fundo")
	var results := {}
	for regra in [[2.0, 0.0, "todos"], [0.0, 0.0, "ninguem"], [2.0, 0.5, "pesado"]]:
		var fr := LocalFrame.at_global(t.spec, c)
		var g := PlanetGround.new(t, fr)
		var w := SimWorld.new(reg, U)
		w.arena_radius = 1.0e9
		w.set_terrain(g, Vector2.ZERO)
		w.rules["agua"] = {"nado": regra[0], "afunda_massa": regra[1]}
		var e := w.spawn("base:entidade.habitante", Vector3(0, g.water_at(0.0, 0.0) - 1.0, 0), 0)
		if not e.props.has("massa"):
			e.props.define("massa", {"tipo": "float", "base": 1.0})
		e.controller = "nenhum"
		var y0 := e.position.y
		for i in 240:
			w.step(w.clock.step(1.0 / 60.0))
		results[str(regra[2])] = {"dy": e.position.y - y0, "nada": e.memory.get("nadando", false) == true, "afunda": e.memory.get("afundando", false) == true,
			"agua": g.water_at(0.0, 0.0), "y": e.position.y, "chao": g.surface_at(e.position.x, e.position.z)}
		w.dispose()
	var a: Dictionary = results.todos
	check(bool(a.nada) and not bool(a.afunda), "todos nadam: está nadando")
	check(float(a.y) > float(a.agua) - 1.8 and float(a.y) < float(a.agua), "boia com a cabeça fora (pés %.1f m abaixo da superfície)" % (float(a.agua) - float(a.y)))
	var b: Dictionary = results.ninguem
	check(bool(b.afunda) or float(b.y) < float(b.chao) + 0.3, "ninguém nada: afunda")
	check(float(b.y) < float(a.y) - 2.0, "e fica bem mais fundo que quem nada (%.1f × %.1f)" % [float(b.y), float(a.y)])
	var p: Dictionary = results.pesado
	check(float(p.y) < float(a.y) - 2.0, "massa acima do limite afunda mesmo podendo nadar")


## O desenho da água: o lago só onde o chão está abaixo do nível; o rio com espuma na cachoeira.
func test_agua_desenho_do_lago_e_do_rio() -> void:
	wipe(ROOT)
	var s := _store("teste:a_desenho")
	var t := s.planet
	var c := _land(t)
	for q in 4:
		s.brush_terrain("abaixar", c, 40.0, 3.0)
	var lk: Dictionary = s.make_lake(c, 50.0, t.height_dir(c) + 5.0).corpo
	var cf := LocalFrame.at_global(t.spec, PlanetMath.of(lk.dir))
	var lm := WaterView.lake_mesh(t, lk, cf)
	check(lm != null and lm.get_surface_count() == 1, "o lago tem malha")
	var vs: PackedVector3Array = lm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var far := 0.0
	for v in vs:
		far = maxf(far, Vector2(v.x, v.z).length())
	check(vs.size() > 30 and far < 50.0 + 10.0, "a água fica dentro do círculo (%d vértices, até %.0f m)" % [vs.size(), far])
	var dry := PlanetWater.make_lake("x", _off(t, c, 2000, 0), 30.0, -500.0)
	check(WaterView.lake_mesh(t, dry, LocalFrame.at_global(t.spec, PlanetMath.of(dry.dir))) == null, "lago com nível abaixo do chão não desenha nada")
	var top := _off(t, c, 0, -100)
	for q2 in 5:
		s.brush_terrain("levantar", top, 70.0, 6.0)
	var path := []
	for z in range(-150, 151, 15):
		path.append(PlanetMath.to_array(_off(t, c, 30, float(z))))
	var rv: Dictionary = s.make_river(path, 10.0, 2.0).corpo
	var rm := WaterView.river_mesh(t, rv, LocalFrame.at_global(t.spec, PlanetMath.of(rv.pontos[(rv.pontos as Array).size() / 2])))
	var cols: PackedColorArray = rm.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var foam := 0
	for col in cols:
		if col.r > 0.8:
			foam += 1
	check(cols.size() > 100, "o rio tem fita (%d vértices)" % cols.size())
	check(int(rv.quedas) == 0 or foam > 0, "cachoeira desenhada em espuma (%d quedas, %d vértices brancos)" % [int(rv.quedas), foam])
