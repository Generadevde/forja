extends ForjaTest
## Pedido de mundos, fatia M2: pontos de interesse em quatro escalas, composições ambientais,
## zonas de influência dos lugares habitados e ritmo de exploração (seções 6, 9, 10 e 11).

const ROOT := "user://teste_mundos_pontos"
const SEED := 4242


func _terrain(perfil: WorldProfile = null) -> PlanetTerrain:
	return WorldPreview.terrain_for({"seed": SEED, "planeta": PlanetSpec.jupiter().to_dict()}, perfil if perfil != null else WorldProfile.new())


func _center(t: PlanetTerrain, k: int = 0) -> PackedFloat64Array:
	return WorldPreview.sample_center(t, {}, k)


func _ids(list: Array) -> Dictionary:
	var out := {}
	for p in list:
		out[str(p.id)] = p
	return out


## Seção 9: quatro escalas, sempre os mesmos pela seed; todo tipo tem composição e toda peça existe.
func test_pontos_quatro_escalas_e_dados_completos() -> void:
	var cfg := WorldPoints.cfg()
	var per_scale := {}
	for id in cfg.tipos:
		var tp: Dictionary = cfg.tipos[id]
		per_scale[str(tp.escala)] = int(per_scale.get(str(tp.escala), 0)) + 1
		check(WorldCompositions.has(str(tp.composicao)), "tipo %s tem composição (%s)" % [id, str(tp.composicao)])
		check(str(tp.categoria) in WorldProfile.categories(), "tipo %s usa uma categoria de densidade que existe" % id)
	for e in WorldPoints.ESCALAS:
		check(int(per_scale.get(e, 0)) >= 4, "escala %s tem pelo menos quatro tipos (%d)" % [e, int(per_scale.get(e, 0))])
	var missing := []
	for cid in WorldCompositions.all():
		for el in WorldCompositions.all()[cid]:
			if not PieceMeshes.has(str(el.peca)) and not str(el.peca) in missing:
				missing.append(str(el.peca))
	check(missing.is_empty(), "toda peça usada nas composições existe (%s)" % str(missing))
	var t := _terrain()
	var c := _center(t)
	var a := WorldPoints.new(t).near(c, 2500.0)
	var b := WorldPoints.new(_terrain()).near(c, 2500.0)
	eq(JSON.stringify(a), JSON.stringify(b), "mesma seed, mesmos pontos")
	var seen := {}
	for p in a:
		seen[str(p.escala)] = int(seen.get(str(p.escala), 0)) + 1
	check(int(seen.get("pequeno", 0)) > int(seen.get("medio", 0)) and int(seen.get("medio", 0)) > int(seen.get("grande", 0)) and int(seen.get("grande", 0)) >= 1,
		"muitos pequenos, menos médios, poucos grandes (%s)" % str(seen))
	var far := WorldPoints.new(t).near(c, 60000.0, ["extraordinario"])
	check(far.size() >= 1 and far.size() < 20, "extraordinários existem e são raros (%d em 60 km)" % far.size())
	var other := WorldPoints.new(WorldPreview.terrain_for({"seed": SEED + 1, "planeta": PlanetSpec.jupiter().to_dict()}, WorldProfile.new())).near(c, 2500.0)
	check(JSON.stringify(other) != JSON.stringify(a), "outra seed, outro mundo")
	for p2 in a:
		check(float(p2.altura) >= 1.5, "nenhum ponto nasce na água")
		if float(p2.altura) < 1.5:
			break


## Seção 5 e critério 6: cada categoria de densidade muda de verdade o que há para achar.
func test_pontos_seguem_as_densidades() -> void:
	var c := _center(_terrain())
	var base := WorldPoints.new(_terrain()).near(c, 2000.0)
	var cats := {}
	for p in base:
		cats[str(p.categoria)] = int(cats.get(str(p.categoria), 0)) + 1
	for cat in ["pontos_interesse", "recursos", "decoracao", "anomalias"]:
		check(int(cats.get(cat, 0)) > 0, "no mundo padrão há %s para achar (%d)" % [cat, int(cats.get(cat, 0))])
		var p0 := WorldProfile.new()
		p0.set_density(cat, 0.0)
		var none := WorldPoints.new(_terrain(p0)).near(c, 2000.0).filter(func(x: Dictionary) -> bool: return str(x.categoria) == cat)
		eq(none.size(), 0, "%s em 'nada': nenhum" % cat)
		var p2 := WorldProfile.new()
		p2.set_density(cat, 2.4)
		var more := WorldPoints.new(_terrain(p2)).near(c, 2000.0).filter(func(x: Dictionary) -> bool: return str(x.categoria) == cat)
		check(more.size() > int(cats[cat]), "%s em 'denso': mais (%d → %d)" % [cat, int(cats[cat]), more.size()])
	# Menos de tudo: o que sobra já existia (ninguém troca de lugar quando a densidade muda).
	var plow := WorldProfile.new()
	plow.set_simple("densidade", 0.3)
	var low := WorldPoints.new(_terrain(plow)).near(c, 2000.0)
	check(low.size() < base.size() / 2, "densidade geral em 'raro' esvazia (%d → %d)" % [base.size(), low.size()])
	var base_ids := _ids(base)
	var same_place := 0
	for q in low:
		if base_ids.has(str(q.id)):
			same_place += 1
	check(same_place >= int(low.size() * 0.9), "os pontos que ficam estão nos mesmos lugares (%d de %d)" % [same_place, low.size()])
	var pall := WorldProfile.new()
	for cat2 in ["pontos_interesse", "recursos", "decoracao", "anomalias"]:
		pall.set_density(cat2, 0.0)
	eq(WorldPoints.new(_terrain(pall)).near(c, 2000.0).size(), 0, "tudo em 'nada': vazio de propósito")


## Seção 6: zonas de influência. Fazenda, moinho, torre e marco nascem em volta dos lugares e
## rareiam com a distância; ruínas e acampamentos nascem longe; nada nasce em cima de uma cidade.
func test_pontos_zonas_de_influencia() -> void:
	var t := _terrain(WorldProfile.preset("medieval"))
	var pts := WorldPoints.new(t)
	var cfg := WorldPoints.cfg()
	var R := t.spec.radius()
	var dentro_perto := 0
	var dentro_longe := 0
	var fora_perto := 0
	var fora_longe := 0
	var em_cima := 0
	var perto_total := 0
	var longe_total := 0
	var forcas := []
	for k in 5:
		var c := _center(t, k)
		var pls := pts.places.near(c, 9000.0)
		for p in pts.near(c, 4000.0, ["medio", "grande"]):
			var inf := str(cfg.tipos[str(p.tipo)].get("influencia", ""))
			var near_place := not str(p.perto_de).is_empty()
			perto_total += 1 if near_place else 0
			longe_total += 0 if near_place else 1
			if inf == "dentro":
				dentro_perto += 1 if near_place else 0
				dentro_longe += 0 if near_place else 1
			elif inf == "fora":
				fora_perto += 1 if pts.influence_at(PlanetMath.of(p.dir)).forca > 0.6 else 0
				fora_longe += 1 if pts.influence_at(PlanetMath.of(p.dir)).forca <= 0.6 else 0
			for pl in pls:
				if PlanetMath.angle(PlanetMath.of(pl.dir), PlanetMath.of(p.dir)) * R < float(CityPlan.PERFIS.get(str(pl.tipo), CityPlan.PERFIS.cidade).raio):
					em_cima += 1
		if not pls.is_empty():
			var pd := PlanetMath.of(pls[0].dir)
			var fr := LocalFrame.at_global(t.spec, pd)
			var reach := float(cfg.influencia.get(str(pls[0].tipo), 700.0)) + float(CityPlan.PERFIS.get(str(pls[0].tipo), CityPlan.PERFIS.cidade).raio)
			forcas.append([pts.influence_at(PlanetMath.normalized(fr.to_global(Vector3(reach * 0.35, 0, 0)))).forca, pts.influence_at(PlanetMath.normalized(fr.to_global(Vector3(reach * 3.0 + 9000.0, 0, 0)))).forca])
	check(dentro_perto >= 5, "há fazendas, moinhos e torres em volta dos lugares (%d)" % dentro_perto)
	var share_near := float(dentro_perto) / maxf(1.0, float(perto_total))
	var share_far := float(dentro_longe) / maxf(1.0, float(longe_total))
	check(share_near > share_far * 5.0 and share_far < 0.05, "e quase nenhum longe deles (%.0f%% dos pontos perto × %.1f%% dos pontos longe)" % [share_near * 100.0, share_far * 100.0])
	check(fora_longe > fora_perto * 2, "ruínas e acampamentos ficam longe do centro (%d longe × %d colados)" % [fora_longe, fora_perto])
	eq(em_cima, 0, "nenhum ponto nasce em cima de um lugar habitado")
	var fades := 0
	for f in forcas:
		if float(f[0]) > 0.3:
			fades += 1
	check(fades >= 1, "a influência é forte perto do lugar (%s)" % str(forcas))


## Seção 10: ritmo de exploração dentro das referências do pedido (15–45 s, 1–3 min, 4–10 min),
## medido andando em linha reta, sem cronômetro e sem nada nascer na frente de quem anda.
func test_pontos_ritmo_de_exploracao() -> void:
	var ref: Dictionary = WorldPoints.cfg().ritmo
	for perfil in ["padrao", "medieval"]:
		var t := _terrain(WorldProfile.preset(perfil))
		var pts := WorldPoints.new(t)
		var meds := {"pequeno": [], "medio": [], "grande": []}
		for k in 4:
			var r := pts.travel_rhythm(_center(t, k), 0.7 + k * 1.3, 20000.0)
			for e in meds:
				if float(r[e].mediana_s) > 0.0:
					(meds[e] as Array).append(float(r[e].mediana_s))
		for e2 in meds:
			var arr: Array = meds[e2]
			arr.sort()
			check(arr.size() >= 3, "%s: há achados %s nas amostras" % [perfil, e2])
			if arr.is_empty():
				continue
			var mid := float(arr[arr.size() / 2])
			var lo := float(ref[e2 + "_s"][0])
			var hi := float(ref[e2 + "_s"][1])
			check(mid >= lo * 0.8 and mid <= hi * 1.2, "%s: achado %s a cada %.0f s (referência %d a %d s)" % [perfil, e2, mid, int(lo), int(hi)])
	# Menos exploração, mais tempo entre achados.
	var pl := WorldProfile.new()
	pl.set_simple("exploracao", 0.3)
	pl.set_density("decoracao", 0.3)
	pl.set_density("recursos", 0.3)
	var t2 := _terrain(pl)
	var slow := WorldPoints.new(t2).travel_rhythm(_center(t2), 0.7, 20000.0)
	var norm := WorldPoints.new(_terrain()).travel_rhythm(_center(t2), 0.7, 20000.0)
	check(int(slow.pequeno.achados) < int(norm.pequeno.achados) and float(slow.pequeno.mediana_s) > float(norm.pequeno.mediana_s), "com menos para achar, o intervalo cresce (%.0f s → %.0f s)" % [float(norm.pequeno.mediana_s), float(slow.pequeno.mediana_s)])


## Seção 11: composições reutilizáveis, parametrizadas e determinísticas.
func test_composicoes_ambientais() -> void:
	var a := WorldCompositions.expand("fazenda", 77)
	var b := WorldCompositions.expand("fazenda", 77)
	eq(JSON.stringify(a), JSON.stringify(b), "mesma semente, mesma fazenda")
	check(JSON.stringify(WorldCompositions.expand("fazenda", 78)) != JSON.stringify(a), "outra semente, outra fazenda")
	var kinds := {}
	for pc in a:
		kinds[str(pc.peca)] = int(kinds.get(str(pc.peca), 0)) + 1
	eq(int(kinds.get("celeiro", 0)), 1, "um celeiro no centro")
	check(int(kinds.get("plantacao", 0)) >= 2 and int(kinds.get("cerca", 0)) >= 5, "com plantações e cerca (%s)" % str(kinds))
	var ext := WorldCompositions.extent("fazenda")
	var far := 0.0
	for pc2 in a:
		far = maxf(far, Vector2(float(pc2.x), float(pc2.z)).length())
	check(far <= ext * 1.1, "nada fora do alcance declarado (%.1f ≤ %.1f)" % [far, ext])
	var big := WorldCompositions.expand("fazenda", 77, 2.0)
	near(float(big[2].x), float(a[2].x) * 2.0, 0.001, "a mesma composição em escala dobrada")
	near(float(big[2].s), float(a[2].s) * 2.0, 0.001, "peças também dobram")
	var ring := WorldCompositions.expand("circulo_pedras", 5).filter(func(x: Dictionary) -> bool: return str(x.peca) == "rocha_alta")
	var rmin := INF
	var rmax := 0.0
	for st in ring:
		var rr := Vector2(float(st.x), float(st.z)).length()
		rmin = minf(rmin, rr)
		rmax = maxf(rmax, rr)
	check(ring.size() >= 6 and rmax - rmin < 1.5, "círculo de pedras é um anel (%d pedras entre %.1f e %.1f m)" % [ring.size(), rmin, rmax])
	eq(WorldCompositions.expand("nao_existe", 1).size(), 0, "composição desconhecida não quebra")
	for cid in WorldCompositions.all():
		check(WorldCompositions.expand(str(cid), 3).size() > 0, "composição %s gera peças" % cid)


## Achados ficam gravados; os grandes vão para a crônica; o desenho monta e desmonta por distância.
func test_pontos_achados_e_desenho() -> void:
	wipe(ROOT)
	var reg := make_registry("mundos_pontos")
	ForjaUUID.set_test_seed(41)
	var r := UniverseSession.create_empty(reg, "Mundo dos achados", "user://teste_mundos_pontos_lib", "Vila", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	var ws := WorldStore.open(str(r.id), ROOT, SEED, "epico", "planeta")
	ws.save_meta()
	s.attach_planet(ws)
	check(s.points != null, "o universo no planeta tem pontos de interesse")
	var c := _center(ws.planet)
	var big: Dictionary = s.points.near(c, 6000.0, ["grande"])[0]
	var small: Dictionary = s.points.near(c, 6000.0, ["medio"])[0]
	var d1 := s.discover(big, "Ana")
	check(bool(d1.novo) and not str(d1.texto).contains("{") and str(d1.texto).contains(str(big.rotulo)), "achado grande vira frase (%s)" % str(d1.texto))
	check(not str(d1.texto).contains("em perto") and (str(d1.texto).contains(" perto de ") or str(d1.texto).contains(" em ")), "com o lugar dito direito")
	check(not bool(s.discover(big, "Ana").novo), "achar de novo não conta duas vezes")
	s.discover(small, "Ana")
	eq((s.state.data.achados as Dictionary).size(), 2, "dois achados gravados")
	var cron := (s.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "descoberta")
	eq(cron.size(), 1, "só o grande foi para a crônica")
	s.save()
	var s2 := UniverseSession.open(reg, str(r.id), ROOT)
	check((s2.state.data.get("achados", {}) as Dictionary).has(str(big.id)), "o achado continua depois de salvar e reabrir")
	# Desenho.
	var fr := LocalFrame.at_global(ws.planet.spec, c)
	var v := PointsView.new()
	v.setup(ws.planet, s.points, fr)
	v.update(Vector3.ZERO, 1.0)
	check(int(v.stats.fila) > 0 or int(v.stats.visiveis) > 0, "há pontos para montar em volta")
	v.flush()
	check(int(v.stats.visiveis) > 10 and int(v.stats.triangulos) > 100, "pontos montados (%d, %d triângulos)" % [int(v.stats.visiveis), int(v.stats.triangulos)])
	var n0 := int(v.stats.visiveis)
	var nf := LocalFrame.at_global(ws.planet.spec, PlanetMath.normalized(fr.to_global(Vector3(900, 0, 0))))
	v.rebase(nf)
	eq(int(v.stats.visiveis), n0, "trocar a origem não perde nenhum")
	v._t = 99.0
	v.update(Vector3(60000, 0, 0), 1.0)
	v.flush()
	var still := 0
	for id in v._nodes:
		if str(v._nodes[id].ponto.escala) == "pequeno" and PlanetMath.angle(PlanetMath.of(v._nodes[id].ponto.dir), c) * ws.planet.spec.radius() < 400.0:
			still += 1
	eq(still, 0, "longe dali, os pontos pequenos de antes saem")
	v._t = 99.0
	v.update(Vector3.ZERO, 1.0, false)
	eq(int(v.stats.visiveis), 0, "desligado (bem alto), nada fica montado")
	v.free()
