extends ForjaTest
## Cidades hierárquicas (anexo II §47–48, Júpiter §200, resposta 8.5): território, distritos,
## vias, quadras, lotes, edifícios, pavimentos e moradores; determinismo; geração por ladrilho.


func _metro(pop: int = 1200000, ground: Callable = Callable(), water: Callable = Callable()) -> CityPlan:
	return CityPlan.new({"id": "pl_teste", "nome": "Nova Teste", "tipo": "metropole", "populacao": pop}, ground, water)


func _all_buildings(cp: CityPlan) -> Array:
	var out := []
	var r := cp.tile_range()
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			out.append_array(cp.tile(Vector2i(x, y)).edificios)
	return out


func test_hierarquia_da_metropole() -> void:
	var cp := _metro()
	var s := cp.summary()
	check(cp.raio > 2000.0, "metrópole tem quilômetros de raio (%.0f m)" % cp.raio)
	check((s.distritos as Dictionary).size() >= 4, "vários tipos de distrito (%s)" % str(s.distritos))
	check((s.distritos as Dictionary).has("centro") and (s.distritos as Dictionary).has("historico"), "centro e centro histórico")
	for k in ["sede_governo", "hospital", "escola", "delegacia", "estacao", "universidade", "estadio", "monumento"]:
		check((s.marcos as Dictionary).has(k), "tem %s" % k)
	check(int(s.marcos.escola) >= 50, "escolas pela população (%d)" % int(s.marcos.escola))
	var bs := _all_buildings(cp)
	check(bs.size() > 3000, "milhares de edifícios (%d)" % bs.size())
	var towers := bs.filter(func(b: Dictionary) -> bool: return int(b.andares) >= 25)
	check(towers.size() >= 30, "arranha-céus (%d com 25+ andares)" % towers.size())
	var tallest := bs.duplicate()
	tallest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.andares) > int(b.andares))
	tallest = tallest.slice(0, 40)
	var near_c := tallest.filter(func(b: Dictionary) -> bool: return Vector2(float(b.x), float(b.z)).length() < cp.raio * 0.45).size()
	check(near_c >= 28, "os 40 mais altos ficam perto do centro (%d)" % near_c)
	var low_edge := bs.filter(func(b: Dictionary) -> bool: return Vector2(float(b.x), float(b.z)).length() > cp.raio * 0.8)
	var avg := 0.0
	for b in low_edge:
		avg += float(b.andares)
	check(not low_edge.is_empty() and avg / low_edge.size() < 4.0, "na borda, prédios baixos (média %.1f andares)" % (avg / maxf(low_edge.size(), 1)))
	var people := 0
	for b in bs:
		people += int(b.moradores)
	check(people > 100000, "moradia para muita gente (%d)" % people)
	var kinds := {}
	for b in bs:
		kinds[str(b.tipo)] = true
	for k in ["torre_escritorios", "residencial_alto", "comercio", "casa", "fabrica", "sobrado"]:
		check(kinds.has(k), "existe %s" % k)


func test_deterministico_e_ids_estaveis() -> void:
	var a := _metro()
	var b := _metro()
	var t := Vector2i(1, -2)
	eq(JSON.stringify(a.tile(t)), JSON.stringify(b.tile(t)), "mesmo lugar = mesma cidade")
	var c := CityPlan.new({"id": "pl_outra", "tipo": "metropole", "populacao": 1200000})
	check(JSON.stringify(c.tile(t)) != JSON.stringify(a.tile(t)), "outro lugar = outra cidade")
	var ids := {}
	var dup := 0
	for bd in _all_buildings(a):
		if ids.has(bd.id):
			dup += 1
		ids[bd.id] = true
	eq(dup, 0, "cada edifício tem identidade única")
	check(str(a.tile(t).edificios[0].id).begins_with("pl_teste:"), "id = lugar:quadra:lote")


func test_nada_em_cima_de_rua_nem_de_outro() -> void:
	var cp := _metro()
	var t := Vector2i(0, 0)
	var bs: Array = []
	for tt in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(3, 2)]:
		bs.append_array(cp.tile(tt).edificios)
	check(bs.size() > 10, "o centro e um bairro têm prédios (%d)" % bs.size())
	var clash := 0
	for i in bs.size():
		var ri := _rect(bs[i])
		for j in range(i + 1, bs.size()):
			if ri.intersects(_rect(bs[j])):
				clash += 1
	eq(clash, 0, "nenhum edifício invade outro")
	var on_street := 0
	for b in bs:
		var r := _rect(b)
		for k in range(floori(r.position.x / cp.passo), floori(r.end.x / cp.passo) + 1):
			var x := k * cp.passo
			if x > r.position.x and x < r.end.x:
				on_street += 1
		for k in range(floori(r.position.y / cp.passo), floori(r.end.y / cp.passo) + 1):
			var z := k * cp.passo
			if z > r.position.y and z < r.end.y:
				on_street += 1
	eq(on_street, 0, "nenhum edifício em cima de uma rua da malha")
	var roads := cp.roads_in_tile(t)
	check(roads.size() > 20, "ruas no ladrilho (%d trechos)" % roads.size())
	check(roads.any(func(r: Dictionary) -> bool: return float(r.largura) >= CityPlan.AVENIDA), "avenidas")


func _rect(b: Dictionary) -> Rect2:
	var w := float(b.tam[0])
	var d := float(b.tam[2])
	return Rect2(float(b.x) - w * 0.5, float(b.z) - d * 0.5, w, d)


func test_chao_agua_e_encosta() -> void:
	# Mar a leste (x > 1200) e um morro íngreme ao norte.
	var ground := func(x: float, z: float) -> float: return maxf(0.0, (-z - 900.0) * 0.6)
	var water := func(x: float, _z: float) -> bool: return x > 1200.0
	var cp := _metro(900000, ground, water)
	var bs := _all_buildings(cp)
	eq(bs.filter(func(b: Dictionary) -> bool: return float(b.x) > 1200.0).size(), 0, "nada construído no mar")
	var steep := bs.filter(func(b: Dictionary) -> bool: return float(b.z) < -1000.0 and float(b.tam[2]) > 20.0)
	eq(steep.size(), 0, "nada grande na encosta forte")
	var sloped := bs.filter(func(b: Dictionary) -> bool: return float(b.chao_alto) - float(b.base) > 0.7)
	check(sloped.all(func(b: Dictionary) -> bool: return float(b.base) <= float(ground.call(float(b.x), float(b.z)))), "a base desce até o chão mais baixo (sem prédio flutuando)")
	check(cp.summary().distritos.has("porto"), "cidade à beira d'água ganha porto (%s)" % str(cp.summary().distritos))


func test_tamanhos_de_lugar() -> void:
	var counts := {}
	for k in ["aldeia", "vila", "cidade", "metropole"]:
		var pop: int = {"aldeia": 90, "vila": 700, "cidade": 6000, "metropole": 1500000}[k]
		var cp := CityPlan.new({"id": "pl_" + k, "tipo": k, "populacao": pop})
		var bs := _all_buildings(cp)
		var maxf_ := 0
		for b in bs:
			maxf_ = maxi(maxf_, int(b.andares))
		counts[k] = [bs.size(), maxf_]
	check(int(counts.aldeia[0]) < int(counts.vila[0]) and int(counts.vila[0]) < int(counts.cidade[0]) and int(counts.cidade[0]) < int(counts.metropole[0]),
		"aldeia < vila < cidade < metrópole (%s)" % str(counts))
	check(int(counts.aldeia[1]) <= 2 and int(counts.metropole[1]) >= 40, "aldeia baixa, metrópole alta (%s)" % str(counts))


func test_gera_por_ladrilho_rapido() -> void:
	var cp := _metro()
	var t0 := Time.get_ticks_usec()
	var tl := cp.tile(Vector2i(0, 0))
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(ms < 250.0, "um ladrilho do centro em %.1f ms (headless)" % ms)
	check(not tl.quadras.is_empty(), "quadras no ladrilho")
	var t1 := Time.get_ticks_usec()
	var sk := cp.skyline()
	var ms2 := (Time.get_ticks_usec() - t1) / 1000.0
	check(sk.size() > 500, "silhueta da cidade inteira por quadra (%d massas, %.0f ms)" % [sk.size(), ms2])
