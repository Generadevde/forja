extends ForjaTest
## Pedido de mundos, seção 22: análise de qualidade do mundo, correções automáticas e marcas de
## "é de propósito".

const ROOT := "user://teste_mundos_qualidade"
const SEED := 4242


func _store(id: String, perfil: WorldProfile = null) -> WorldStore:
	var s := WorldStore.open(id, ROOT, SEED, "epico", "planeta")
	s.save_meta()
	if perfil != null:
		s.set_profile(perfil)
		s = WorldStore.open(id, ROOT)
	return s


func _land(t: PlanetTerrain) -> PackedFloat64Array:
	return t.find_spawn(t.start_direction()).direction(t.spec)


func _of(res: Dictionary, tipo: String) -> Array:
	return (res.achados as Array).filter(func(x: Dictionary) -> bool: return str(x.tipo) == tipo)


## Todo achado tem tipo conhecido, lugar, texto e dica; a análise é determinística.
func test_qualidade_achados_bem_formados() -> void:
	wipe(ROOT)
	var s := _store("teste:q_base")
	var c := _land(s.planet)
	var q := WorldQuality.new(s)
	var r := q.analyze(c, 12.0)
	check((r.achados as Array).size() >= 1, "a análise acha alguma coisa num mundo comum (%s)" % str(r.resumo))
	for it in r.achados:
		check(WorldQuality.TIPOS.has(str(it.tipo)), "tipo conhecido (%s)" % str(it.tipo))
		check(not str(it.texto).is_empty() and not str(it.dica).is_empty() and (it.dir as Array).size() == 3, "com texto, dica e lugar")
		check(not str(it.onde).contains("{"), "nome do lugar sem molde")
	var r2 := WorldQuality.new(WorldStore.open("teste:q_base", ROOT)).analyze(c, 12.0)
	eq(JSON.stringify(r2.resumo), JSON.stringify(r.resumo), "mesma área, mesmo resultado")
	# Cada par de pontos sobrepostos de verdade aparece.
	var big := q.points.near(c, 6000.0 * 1.42, ["medio", "grande", "extraordinario"], 60000)     # já em memória: a análise gerou
	var R := s.planet.spec.radius()
	var pairs := 0
	var fr := LocalFrame.at_global(s.planet.spec, c)
	for i in big.size():
		for j in range(i + 1, big.size()):
			var lp := fr.to_local(PlanetMath.scale(PlanetMath.of(big[i].dir), R))
			if absf(lp.x) > 6000.0 or absf(lp.z) > 6000.0:
				continue
			if R * PlanetMath.angle(PlanetMath.of(big[i].dir), PlanetMath.of(big[j].dir)) < (float(big[i].raio) + float(big[j].raio)) * 0.8:
				pairs += 1
	check(_of(r, "sobreposto").size() >= pairs, "nenhum par sobreposto escapa (%d pares, %d achados)" % [pairs, _of(r, "sobreposto").size()])


## Vazio e congestionado seguem a densidade; marcar como intencional faz sumir.
func test_qualidade_vazio_congestionado_e_intencional() -> void:
	wipe(ROOT)
	var p0 := WorldProfile.new()
	for cat in ["construcoes", "pontos_interesse", "recursos", "decoracao", "anomalias"]:
		p0.set_density(cat, 0.0)
	var s := _store("teste:q_vazio", p0)
	var c := _land(s.planet)
	var q := WorldQuality.new(s)
	var r := q.analyze(c, 10.0)
	var empties := _of(r, "vazio")
	check(empties.size() >= 10, "mundo sem nada: muitas regiões vazias (%d)" % empties.size())
	eq(_of(r, "congestionado").size(), 0, "e nenhuma congestionada")
	q.mark_intentional({"tipo": "vazio", "dir": PlanetMath.to_array(c), "raio": 9000.0})
	var r2 := WorldQuality.new(WorldStore.open("teste:q_vazio", ROOT)).analyze(c, 10.0)
	check(_of(r2, "vazio").size() < empties.size() / 3, "marcado como intencional, o vazio some (%d → %d)" % [empties.size(), _of(r2, "vazio").size()])
	var p2 := WorldProfile.new()
	p2.set_density("construcoes", 2.4)
	p2.set_density("pontos_interesse", 2.4)
	var s3 := _store("teste:q_cheio", p2)
	var r3 := WorldQuality.new(s3).analyze(c, 10.0)
	check(_of(r3, "congestionado").size() > _of(WorldQuality.new(_store("teste:q_normal")).analyze(c, 10.0), "congestionado").size(), "densidade alta: mais regiões congestionadas (%d)" % _of(r3, "congestionado").size())
	var pv := WorldProfile.new()
	pv.set_density("vegetacao", 3.0)
	pv.set_density("rochas", 3.0)
	var r4 := WorldQuality.new(_store("teste:q_mata", pv)).analyze(c, 10.0)
	check(_of(r4, "pesado").size() >= 1, "vegetação e rochas no máximo: região pesada (%d)" % _of(r4, "pesado").size())


## Correções: lugar dentro d'água, ponto em chão torto, lugar sem estrada, pontos escondidos.
func test_qualidade_correcoes_automaticas() -> void:
	wipe(ROOT)
	var s := _store("teste:q_fix")
	var t := s.planet
	var c := _land(t)
	var R := t.spec.radius()
	var pl: Dictionary = PlanetPlaces.new(t).near(c, 6000.0)[0]
	var pd := PlanetMath.of(pl.dir)
	s.make_lake(pd, 200.0, t.height_dir(pd) + 6.0)
	var q := WorldQuality.new(s)
	var r := q.analyze(pd, 6.0)
	var wet := _of(r, "alagado")
	check(wet.size() >= 1 and str(wet[0].gravidade) == "alta", "lugar debaixo d'água é achado grave")
	check(not q.fix(wet[0]).is_empty(), "correção: apagar a água")
	eq(s.waters().size(), 0, "a água saiu")
	eq(_of(WorldQuality.new(s).analyze(pd, 6.0), "alagado").size(), 0, "e o achado sumiu")
	# Chão torto sob um ponto grande (o gerador só confere o chão até 30 m do centro; a
	# composição vai além — é aí que o pincel pode deixar peça flutuando).
	var bigs := q.points.near(c, 12000.0, ["grande", "extraordinario"], 4000).filter(func(x: Dictionary) -> bool: return float(x.raio) >= 30.0)
	check(not bigs.is_empty(), "há um ponto grande com composição larga perto")
	var pt: Dictionary = bigs[0] if not bigs.is_empty() else q.points.near(c, 4000.0, ["medio"])[0]
	var ptd := PlanetMath.of(pt.dir)
	var e1 := PlanetMath.normalized(PlanetMath.cross(ptd, PlanetMath.perpendicular(ptd)))
	var e2 := PlanetMath.cross(ptd, e1)
	# Na diagonal, perto da borda: fora das quatro amostras do gerador, dentro da composição.
	var edge := PlanetMath.normalized(PlanetMath.mad(PlanetMath.mad(ptd, e1, float(pt.raio) * 0.67 / R), e2, float(pt.raio) * 0.67 / R))
	for k in 5:
		s.brush_terrain("levantar", edge, 7.0, 8.0)
	var r2 := WorldQuality.new(s).analyze(ptd, 3.0)
	var bent := _of(r2, "torto").filter(func(x: Dictionary) -> bool: return R * PlanetMath.angle(PlanetMath.of(x.dir), ptd) < 1.0)
	check(bent.size() == 1, "o ponto em chão torto aparece (%s)" % str(r2.resumo))
	if bent.size() == 1:
		var before := WorldQuality.new(s)._relief(ptd, float(pt.raio))
		check(not q.fix(bent[0]).is_empty(), "correção: aplainar")
		var after := WorldQuality.new(s)._relief(ptd, float(pt.raio))
		check(after < before * 0.6, "o chão ficou mais plano (%.1f → %.1f m)" % [before, after])
	# Esconder um ponto.
	q.fix({"corrigir": {"acao": "esconder_ponto", "id": str(pt.id)}})
	var q2 := WorldQuality.new(WorldStore.open("teste:q_fix", ROOT))
	check(not q2.points.near(ptd, 50.0, ["medio"]).any(func(x: Dictionary) -> bool: return str(x.id) == str(pt.id)), "ponto escondido não nasce mais")
	# Lugar sem estrada: num mundo ralo, algum lugar fica isolado; a correção desenha um caminho.
	var pr := WorldProfile.new()
	pr.set_density("construcoes", 0.15)
	var s4 := _store("teste:q_isolado", pr)
	var q4 := WorldQuality.new(s4)
	var iso := []
	for k2 in 4:
		var r4 := q4.analyze(WorldPreview.sample_center(s4.planet, {}, k2), 14.0)
		iso = _of(r4, "isolado").filter(func(x: Dictionary) -> bool: return x.has("corrigir"))
		if not iso.is_empty():
			break
	check(not iso.is_empty(), "num mundo ralo há lugar sem estrada com correção")
	if not iso.is_empty():
		var msg := q4.fix(iso[0])
		check(msg.begins_with("Caminho desenhado"), "correção: caminho até o lugar ligado mais perto (%s)" % msg)
		eq(s4.roads().size(), 1, "o caminho foi gravado")
		var again := WorldQuality.new(s4).analyze(PlanetMath.of(iso[0].dir), 4.0)
		check(not _of(again, "isolado").any(func(x: Dictionary) -> bool: return R * PlanetMath.angle(PlanetMath.of(x.dir), PlanetMath.of(iso[0].dir)) < 1.0), "o lugar deixou de ser isolado")
	# Perfil sem construções com lugar ancorado: aviso.
	var s5 := _store("teste:q_conflito")
	s5.meta.regioes_planeta = {"r1": pl.duplicate(true)}
	s5.save_meta()
	var p5 := WorldProfile.new()
	p5.set_density("construcoes", 0.0)
	s5.set_profile(p5)
	check(_of(WorldQuality.new(WorldStore.open("teste:q_conflito", ROOT)).analyze(pd, 4.0), "conflito_perfil").size() == 1, "perfil sem construções com cidade ancorada vira aviso")
