extends ForjaTest
## Pedido de mundos (docs/PEDIDO_MUNDOS.md), fatia M1: perfil do mundo (identidade e densidades),
## hierarquia (continente → região → sub-região) e perfis iniciais.

const ROOT := "user://teste_mundos_universos"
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


func _places(s: WorldStore, d: PackedFloat64Array, km: float = 30.0) -> Array:
	return PlanetPlaces.new(s.planet).near(d, km * 1000.0, 1400)


func _trees(s: WorldStore, d: PackedFloat64Array, tipo_rocha: bool) -> int:
	var v := PlanetSurfaceView.new()
	v.terrain = s.planet
	var n := 0
	var pc := PlanetCoord.from_global(s.planet.spec, PlanetMath.scale(d, s.planet.spec.radius()))
	for a in range(-2, 3):
		for b in range(-2, 3):
			var job := v._job(1000 + a * 7 + b, {"f": pc.face, "i": pc.i + a, "j": pc.j + b}, 0)
			v._build(job)
			for t in job.out.trees:
				if (str(t.tipo) == "rocha") == tipo_rocha:
					n += 1
	v.free()
	return n


## Critério 11 (compatibilidade): mundo sem perfil gera exatamente o que gerava.
func test_mundos_sem_perfil_continua_igual() -> void:
	wipe(ROOT)
	var s := _store("teste:m_padrao")
	check(s.profile().is_default(), "mundo novo sem perfil: padrão")
	check(not s.meta.has("perfil"), "nada novo gravado no mundo.json")
	var old := PlanetTerrain.new(PlanetSpec.new(s.meta.planeta), SEED)      # o caminho de antes do perfil
	var d := _land(s.planet)
	var same := true
	for k in 40:
		var q := PlanetGenerator.fibonacci_dir(k * 37 + 5, 4000)
		if s.planet.height_dir(q) != old.height_dir(q) or s.planet.gen.biome(q) != old.gen.biome(q) or s.planet.gen.humidity(q) != old.gen.humidity(q):
			same = false
	check(same, "relevo, bioma e umidade idênticos em 40 pontos")
	eq(s.planet.density_at(d, "construcoes"), 1.0, "densidade 1 em tudo")
	eq(s.planet.hierarchy.modifier(d, "construcoes"), 1.0, "a região não mexe na densidade")
	var a := _places(s, d)
	var b := PlanetPlaces.new(old).near(d, 30000.0, 1400)
	eq(JSON.stringify(a), JSON.stringify(b), "os mesmos lugares, com os mesmos nomes e a mesma gente")
	check(a.size() >= 3, "e há lugares para comparar (%d)" % a.size())


## Critério 6 (controle real de densidade): cada categoria com efeito muda o que é gerado.
func test_mundos_densidade_muda_o_que_nasce() -> void:
	wipe(ROOT)
	var base := _store("teste:m_d1")
	var d := _land(base.planet)
	var counts := []
	var pops := []
	for f in [0.0, 0.3, 1.0, 2.4]:
		var p := WorldProfile.new()
		p.set_density("construcoes", f)
		var s := _store("teste:m_c%d" % int(f * 10), p)
		var pl := _places(s, d)
		counts.append(pl.size())
	check(int(counts[0]) == 0, "construções em 'nada': nenhum lugar habitado (%s)" % str(counts))
	check(int(counts[1]) < int(counts[2]) and int(counts[2]) < int(counts[3]), "raro < normal < denso (%s)" % str(counts))
	for f in [0.3, 1.0, 2.4]:
		var p2 := WorldProfile.new()
		p2.set_density("habitantes", f)
		var s2 := _store("teste:m_h%d" % int(f * 10), p2)
		var tot := 0
		var pl2 := _places(s2, d)
		for x in pl2:
			tot += int(x.populacao)
		pops.append(tot)
		eq(pl2.size(), int(counts[2]), "habitantes não muda QUANTOS lugares existem")
	check(int(pops[0]) < int(pops[1]) and int(pops[1]) < int(pops[2]), "mais habitantes, mais gente nos mesmos lugares (%s)" % str(pops))
	# Vegetação e rochas: o que a superfície planta de verdade.
	var forest := base.planet.gen.biome(d)
	var tv := []
	var rk := []
	for f in [0.0, 1.0, 2.4]:
		var p3 := WorldProfile.new()
		p3.set_density("vegetacao", f)
		p3.set_density("rochas", f)
		var s3 := _store("teste:m_v%d" % int(f * 10), p3)
		tv.append(_trees(s3, d, false))
		rk.append(_trees(s3, d, true))
	check(int(tv[0]) == 0 and int(rk[0]) == 0, "vegetação e rochas em 'nada': chão limpo (%s %s)" % [str(tv), str(rk)])
	check(int(tv[1]) < int(tv[2]), "mais vegetação, mais árvores no mesmo chão (%s, bioma %s)" % [str(tv), forest])
	check(int(rk[1]) < int(rk[2]), "mais rochas, mais pedras (%s)" % str(rk))
	# Modo simples: "civilização" mexe em construções e habitantes de uma vez; "densidade" em tudo.
	var p4 := WorldProfile.new()
	p4.set_simple("civilizacao", 2.0)
	eq(p4.density("construcoes"), 2.0, "civilização ×2 → construções ×2")
	eq(p4.density("habitantes"), 2.0, "e habitantes ×2")
	eq(p4.density("vegetacao"), 1.0, "sem tocar na natureza")
	p4.set_simple("densidade", 0.5)
	eq(p4.density("construcoes"), 1.0, "densidade geral ×0,5 por cima")
	eq(p4.density("vegetacao"), 0.5, "e vale para tudo")
	check(not p4.is_default(), "perfil mexido não é o padrão")


## Seção 3: a hierarquia tem nomes, é determinística e cada nível pesa no de baixo.
func test_mundos_hierarquia_influencia_o_que_vem_abaixo() -> void:
	wipe(ROOT)
	var p := WorldProfile.preset("medieval")
	check(p.varied(), "perfil medieval varia por região")
	var s := _store("teste:m_hier", p)
	var t := s.planet
	var d := _land(t)
	var a := t.hierarchy.at(d)
	check(not str(a.continente.nome).is_empty() and not str(a.regiao.nome).is_empty() and not str(a.subregiao.nome).is_empty(), "continente, região e sub-região têm nome (%s)" % t.hierarchy.describe(d))
	check(not t.hierarchy.describe(d).contains("{"), "sem molde sobrando no nome")
	var s2 := WorldStore.open("teste:m_hier", ROOT)
	eq(s2.planet.hierarchy.describe(d), t.hierarchy.describe(d), "mesma seed, mesmos nomes ao reabrir")
	check(t.hierarchy.lv_cont < t.hierarchy.lv_reg and t.hierarchy.lv_reg < t.hierarchy.lv_sub, "três níveis de tamanhos diferentes")
	# Regiões diferentes pelo mundo, com caracteres diferentes.
	var by_car := {}
	var names := {}
	var conts := {}
	var regs := []
	for k in 400:
		var q := PlanetGenerator.fibonacci_dir(k, 400)
		if t.gen.elevation(q) < 5.0:
			continue
		var r := t.hierarchy.region_of(q)
		names[str(r.nome)] = true
		conts[str(t.hierarchy.continent_of(q).id)] = true
		by_car[str(r.carater)] = int(by_car.get(str(r.carater), 0)) + 1
		regs.append([q, r])
	check(by_car.size() >= 4, "pelo menos quatro caracteres de região aparecem (%s)" % str(by_car))
	check(names.size() > regs.size() / 2, "nomes variados (%d nomes em %d regiões)" % [names.size(), regs.size()])
	check(conts.size() >= 5, "vários continentes (%d)" % conts.size())
	# O caráter da região muda de verdade a densidade: coração povoado × ermo.
	var sum := {"coracao": 0, "ermo": 0}
	var n := {"coracao": 0, "ermo": 0}
	var places := PlanetPlaces.new(t)
	for it in regs:
		var car := str(it[1].carater)
		if not sum.has(car) or int(n[car]) >= 12:
			continue
		var q2: PackedFloat64Array = it[0]
		if t.gen.biome(q2) in PlanetPlaces.SEM_LUGAR:
			continue
		n[car] = int(n[car]) + 1
		sum[car] = int(sum[car]) + places.near(q2, 12000.0, 400).size()
	check(int(n.coracao) >= 4 and int(n.ermo) >= 4, "amostra dos dois caracteres (%s)" % str(n))
	var avg_c := float(sum.coracao) / maxf(1.0, float(n.coracao))
	var avg_e := float(sum.ermo) / maxf(1.0, float(n.ermo))
	check(avg_c > avg_e * 2.0, "coração povoado tem bem mais lugares que ermo (%.1f × %.1f por amostra)" % [avg_c, avg_e])
	# A índole do continente pesa no caráter das regiões.
	var h: Dictionary = WorldProfile.cfg().hierarquia
	check(float(h.indoles.bravio.carateres.selvagem) > float(h.indoles.antigo.carateres.selvagem), "terras bravias puxam para o selvagem")
	# A feição da sub-região ajusta o mato.
	var seen_f := {}
	for k2 in 300:
		var q3 := PlanetGenerator.fibonacci_dir(k2, 300)
		seen_f[str(t.hierarchy.subregion_of(q3).feicao)] = true
	check(seen_f.size() >= 3, "sub-regiões com feições diferentes (%s)" % str(seen_f.keys()))
	# No mar, o nome é o do mar.
	var sea := PackedFloat64Array()
	for k3 in 400:
		var q4 := PlanetGenerator.fibonacci_dir(k3, 400)
		if t.gen.elevation(q4) < -500.0:
			sea = q4
			break
	check(not sea.is_empty() and t.hierarchy.describe(sea) == str(t.hierarchy.continent_of(sea).mar), "no mar aparece o nome do mar (%s)" % (t.hierarchy.describe(sea) if not sea.is_empty() else "—"))


## Seções 4 e 20, critérios 1 e 8: identidades diferentes de verdade; o que é feito à mão fica.
func test_mundos_identidade_perfis_e_conteudo_manual() -> void:
	wipe(ROOT)
	var ids := []
	for pr in WorldProfile.presets():
		ids.append(str(pr.id))
	for need in ["padrao", "urbano", "medieval", "selvagem", "devastado", "alienigena", "sobrenatural", "cosmico", "fantasia", "herois"]:
		check(need in ids, "perfil inicial '%s' existe" % need)
	check(WorldProfile.preset("padrao").is_default(), "o perfil padrão é o de sempre")
	var base := _store("teste:m_i0")
	var stats := {}
	for id in ["padrao", "selvagem", "devastado", "cosmico", "urbano"]:
		var p := WorldProfile.preset(id)
		check(id == "padrao" or not p.is_default(), "perfil %s muda alguma coisa" % id)
		var s := _store("teste:m_i_" + id, p)
		var forest := 0
		var cold := 0
		var land := 0
		var high := 0.0
		for k in 600:
			var q := PlanetGenerator.fibonacci_dir(k, 600)
			var e := s.planet.gen.elevation(q)
			if e < 0.0:
				continue
			land += 1
			high = maxf(high, e)
			var b := s.planet.gen.biome(q, e)
			if b in ["floresta", "pantano"]:
				forest += 1
			if b in ["neve", "geleira"]:
				cold += 1
		stats[id] = {"mata": float(forest) / maxf(1.0, float(land)), "frio": float(cold) / maxf(1.0, float(land)), "terra": float(land) / 600.0, "alto": high,
			"lugares": _places(s, _land(base.planet)).size()}
	check(float(stats.selvagem.mata) > float(stats.padrao.mata) and float(stats.devastado.mata) < float(stats.padrao.mata), "selvagem tem mais mata, devastado tem menos (%.2f / %.2f / %.2f)" % [float(stats.selvagem.mata), float(stats.padrao.mata), float(stats.devastado.mata)])
	check(float(stats.cosmico.frio) > float(stats.padrao.frio) + 0.15, "cósmico é gelado (%.2f × %.2f)" % [float(stats.cosmico.frio), float(stats.padrao.frio)])
	check(float(stats.cosmico.terra) > float(stats.padrao.terra) + 0.15, "e tem menos mar (%.2f × %.2f de terra)" % [float(stats.cosmico.terra), float(stats.padrao.terra)])
	check(float(stats.cosmico.alto) > float(stats.padrao.alto) * 1.3, "relevo extremo sobe mais alto (%.0f × %.0f m)" % [float(stats.cosmico.alto), float(stats.padrao.alto)])
	near(WorldStore.open("teste:m_i_cosmico", ROOT).planet.spec.gravity(), 3.7, 0.001, "a gravidade do perfil vale no planeta")
	# Exportar e importar um perfil: é só o dicionário.
	var custom := WorldProfile.preset("fantasia")
	custom.data.nome = "Meu mundo"
	custom.set_density("criaturas", 2.2)
	custom.set_ident("cor_vegetacao", "aa3355")
	var back := WorldProfile.new(JSON.parse_string(JSON.stringify(custom.to_dict())))
	eq(JSON.stringify(back.to_dict()), JSON.stringify(custom.to_dict()), "perfil exportado e importado volta igual")
	# Conteúdo manual sobrevive à troca de perfil (critério 8).
	var s0 := _store("teste:m_manual")
	var d := _land(s0.planet)
	var far := PlanetCoord.from_lat_lon(s0.planet.spec, 12.0, 40.0).direction(s0.planet.spec)
	eq(s0.edit_terrain({"tipo": "elevar", "centro": PlanetMath.to_array(d), "raio": 120.0, "valor": 25.0}), OK, "morro feito à mão")
	s0.meta.regioes_planeta = {"r1": {"nome": "Minha Vila", "dir": PlanetMath.to_array(far)}}
	s0.save_meta()
	var p2 := WorldProfile.new()
	p2.set_density("construcoes", 0.3)
	p2.set_density("vegetacao", 2.0)
	eq(s0.set_profile(p2), OK, "perfil trocado")
	var s1 := WorldStore.open("teste:m_manual", ROOT)
	eq(s1.profile().density("construcoes"), 0.3, "o perfil ficou gravado")
	var plain := PlanetTerrain.new(PlanetSpec.new(s1.meta.planeta), SEED)
	near(s1.planet.height_dir(d) - plain.height_dir(d), 25.0, 0.01, "o morro feito à mão continua lá")
	eq(str(s1.meta.regioes_planeta.r1.nome), "Minha Vila", "a região ancorada à mão também")
	check(not s1.can_resize(), "mundo já mexido não troca de tamanho")
	# Nem de geografia: o relevo e o mar do perfil novo não valem num mundo já pisado.
	var p5 := WorldProfile.preset("cosmico")
	eq(s1.set_profile(p5), OK, "perfil cósmico num mundo já pisado")
	var s5 := WorldStore.open("teste:m_manual", ROOT)
	eq(float(s5.planet.spec.data.get("relevo", 1.0)), 1.0, "o relevo ficou o de antes")
	near(s5.planet.height_dir(d) - plain.height_dir(d), 25.0, 0.01, "e o morro continua no mesmo chão")
	eq(float(s5.profile().density("vegetacao")), 0.05, "mas as densidades do perfil novo valem")
	near(float(s5.planet.spec.data.temperatura_media_c), -12.0, 0.001, "e o clima também")
	# Lugar ancorado por uma região não some quando as construções vão a zero.
	var s6 := _store("teste:m_ancora")
	var pls := PlanetPlaces.new(s6.planet)
	var first: Dictionary = pls.near(_land(s6.planet), 20000.0)[0]
	var anchored: Dictionary = first.duplicate(true)
	anchored.nome = "Minha Capital"
	anchored.nome_lugar = str(first.nome)
	s6.meta.regioes_planeta = {"r1": anchored}
	s6.save_meta()
	var p6 := WorldProfile.new()
	p6.set_density("construcoes", 0.0)
	s6.set_profile(p6)
	var s7 := WorldStore.open("teste:m_ancora", ROOT)
	var pls7 := PlanetPlaces.new(s7.planet)
	eq(pls7.near(PlanetMath.of(first.dir), 20000.0).size(), 0, "sem a âncora, o lugar sumiria")
	pls7.set_fixed(s7.meta.regioes_planeta)
	var kept := pls7.near(PlanetMath.of(first.dir), 20000.0)
	check(kept.size() == 1 and str(kept[0].id) == str(first.id) and str(kept[0].tipo) == str(first.tipo) and str(kept[0].nome) == str(first.nome), "com a âncora, ele continua lá, do mesmo tipo")
	check(_store("teste:m_novo").can_resize(), "mundo novo pode")
	# Cor própria de vegetação chega ao chão.
	var p3 := WorldProfile.preset("alienigena")
	var s3 := _store("teste:m_cor", p3)
	check(s3.planet.tint_veg is Color and s3.planet.tint_ground is Color, "cores do perfil carregadas")
	var c_std := base.planet.color_at(d, base.planet.height_dir(d), 0.0)
	var c_ali := s3.planet.color_at(d, base.planet.height_dir(d), 0.0, base.planet.gen.climate(d))
	check(not c_std.is_equal_approx(c_ali), "o chão do mundo alienígena tem outra cor")


## Criaturas: a densidade multiplica a chance de um ninho nascer sozinho.
func test_mundos_criaturas_seguem_a_densidade() -> void:
	wipe(ROOT)
	var reg := make_registry("mundos_cri")
	var born := []
	for f in [0.0, 1.0]:
		ForjaUUID.set_test_seed(731)
		var r := UniverseSession.create_empty(reg, "Mundo %d" % int(f), "user://teste_mundos_lib", "Vila do Vale", "cidade", {"ninhos": "frequente"})
		var s := UniverseSession.open(reg, str(r.id), ROOT)
		s.add_region("Mata Velha", "bosque")
		for i in 6:
			s.add_instance("base:entidade.habitante", str(s.regions()[0].id), Vector3(i * 2.0, 0, 0))
		var ws := WorldStore.open(str(r.id), ROOT, 0, "epico", "planeta")
		var p := WorldProfile.new()
		p.set_density("criaturas", f)
		ws.set_profile(p)
		s.planet = WorldStore.open(str(r.id), ROOT)       # só o perfil importa aqui (sem ancorar regiões)
		var sw := s.social()
		sw.set_rule("titas", "nunca")
		sw.set_rule("fios_por_regiao", 0)
		sw.set_rule("surgimento", "nunca")
		s.loaded_region = ""
		var n := 0
		for q in 20:
			s.advance(24.0 * 90.0, 7320 + q)
			n = maxi(n, sw.monsters.nests().size() + (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "ninho").size())
		born.append(n)
	eq(int(born[0]), 0, "criaturas em 'nada': nenhum ninho em 5 anos, mesmo com a regra em frequente")
	check(int(born[1]) >= 1, "no normal, aparece (%s)" % str(born))


## Seção 19: a prévia da Forja de Mundos mostra o que o perfil faz, sem gravar nada.
func test_mundos_previa_da_forja() -> void:
	wipe(ROOT)
	var s := _store("teste:m_previa")
	var meta: Dictionary = s.meta.duplicate(true)
	var t0 := WorldPreview.terrain_for(meta, WorldProfile.new())
	var c := WorldPreview.sample_center(t0, meta, 0)
	var st0 := WorldPreview.sample_stats(t0, c, 60.0)
	check(int(st0.lugares) > 20 and int(st0.gente) > 0, "amostra padrão tem lugares e gente (%d, %d)" % [int(st0.lugares), int(st0.gente)])
	check(not str(st0.onde).is_empty() and (st0.nomes as Array).size() > 0, "com os nomes da hierarquia e dos lugares")
	var p := WorldProfile.preset("selvagem")
	var t1 := WorldPreview.terrain_for(meta, p)
	var st1 := WorldPreview.sample_stats(t1, c, 60.0)
	check(int(st1.lugares) < int(st0.lugares) / 3, "o perfil selvagem esvazia a mesma amostra (%d → %d)" % [int(st0.lugares), int(st1.lugares)])
	check(float(st1.vegetacao_media) > float(st0.vegetacao_media), "e enche de mato")
	check(not WorldStore.open("teste:m_previa", ROOT).meta.has("perfil"), "a prévia não grava nada no mundo")
	var views := {}
	for v in WorldPreview.VIEWS:
		var img := WorldPreview.sample_map(t1, c, 60.0, 24, str(v[0]))
		eq(img.get_width(), 24, "imagem da vista %s" % str(v[0]))
		views[str(v[0])] = img.get_data().hex_encode().md5_text()
	check(views.biomas != views.construcoes and views.construcoes != views.regioes, "cada vista desenha uma coisa diferente")
	var wm := WorldPreview.world_map(t1, 48, 24)
	var sea := 0
	for y in 24:
		for x in 48:
			if wm.get_pixel(x, y).b > wm.get_pixel(x, y).g + 0.05:
				sea += 1
	check(sea > 100 and sea < 48 * 24 - 100, "o mapa do mundo tem mar e terra (%d de %d)" % [sea, 48 * 24])
	check(WorldPreview.sample_center(t0, meta, 3) != WorldPreview.sample_center(t0, meta, 0), "\"Outra amostra\" olha outro canto")
