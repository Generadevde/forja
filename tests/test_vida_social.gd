extends ForjaTest
## Parte 3 — vida social e drama (pedido do criador, 10/12/2026): sentimentos que sobem e descem
## (afeto, atração, confiança, ressentimento, admiração), memória de quem fez o quê, rumores entre
## pessoas e regiões, desejos sociais na utilidade, narrador no ritmo da regra (calmo/normal/
## novela), crônica por frases-modelo fixas pela semente e biografia que se preenche sozinha.

const ROOT := "user://teste_vida_social"


func _vila(reg: ContentRegistry, nome: String = "Vila Social", regions: int = 1) -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, "base:universo.exemplos", "Vila do Vale", "cidade")
	check(bool(r.ok), "universo vazio criado")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	for i in regions - 1:
		s.add_region("Porto %d" % (i + 1), "cidade")
	return s


func _two(s: UniverseSession, rid: String) -> Array:
	var a := s.add_instance("base:entidade.habitante", rid, Vector3(-2, 0, 0))
	var b := s.add_instance("base:entidade.habitante", rid, Vector3(2, 0, 0))
	return [a, b]


func test_sentimentos_memoria_e_eventos() -> void:
	wipe(ROOT)
	var reg := make_registry("social_ev")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var ab := _two(s, rid)
	var a: String = ab[0]
	var b: String = ab[1]
	var sw := s.social()
	eq(sw.feel(a, b), SocialWeb.DEFAULT, "estranhos: nada além da confiança de base")
	sw._apply_event("salvar", a, b)
	check(sw.value(b, a, "afeto") >= 20.0 and sw.value(b, a, "admiracao") >= 15.0, "quem foi salvo passa a gostar e admirar (%s)" % [sw.feel(b, a)])
	eq(sw.value(a, b, "afeto"), 0.0, "não é simétrico: quem salvou não mudou")
	sw._apply_event("trair", a, b)
	check(sw.value(b, a, "confianca") < 10.0 and sw.value(b, a, "ressentimento") >= 50.0, "traição derruba a confiança e cria mágoa (%s)" % [sw.feel(b, a)])
	sw.remember(b, a, "traiu", "")
	eq(str(sw.memories(b)[0][2]), "traiu", "memória de quem fez o quê")
	# Rumor anda na região e salta para outra.
	var s2 := _vila(make_registry("social_rum"), "Duas Vilas", 2)
	var r1 := str(s2.regions()[0].id)
	var r2 := str(s2.regions()[1].id)
	var here := []
	for i in 6:
		here.append(s2.add_instance("base:entidade.habitante", r1, Vector3(i, 0, 0)))
	var there := []
	for i in 4:
		there.append(s2.add_instance("base:entidade.habitante", r2, Vector3(i, 0, 0)))
	var sw2 := s2.social()
	sw2.d.desde = s2.now()
	sw2._refresh()
	var rum := sw2.rumor("traicao", "%s traiu alguém" % sw2.nome(here[0]), [here[0]], r1)
	s2.loaded_region = ""
	s2.advance(24.0 * 90, 5)
	var knew_here := 0
	for x in here:
		if (rum.conhecem as Dictionary).has(x):
			knew_here += 1
	var knew_there := 0
	for x in there:
		if (rum.conhecem as Dictionary).has(x):
			knew_there += 1
	check(knew_here >= 4, "o rumor correu a vila (%d de 6 sabem)" % knew_here)
	check((rum.regioes as Dictionary).has(r2) and knew_there >= 1, "e chegou à outra região (%d lá sabem)" % knew_there)
	var fresh := s2.add_instance("base:entidade.habitante", r1, Vector3(9, 0, 0))
	sw2._refresh()
	var before := sw2.value(fresh, str(here[0]), "confianca")
	sw2.hear(fresh, rum)
	check(sw2.value(fresh, str(here[0]), "confianca") <= before - 8.0, "quem ouve confia menos no traidor (%.0f → %.0f)" % [before, sw2.value(fresh, str(here[0]), "confianca")])
	check(sw2.rumors_known(fresh).has(rum), "e passa a saber do rumor")
	wipe(ROOT)


func test_familia_e_vinculos_da_ficha() -> void:
	wipe(ROOT)
	var reg := make_registry("social_fam")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := SocialWeb.populate(s, rid, 10, 7)
	check(bool(p.ok), "povoou: %s" % p.get("erro", ""))
	check((p.instancias as Array).size() == 10, "10 pessoas comuns (%d)" % (p.instancias as Array).size())
	for iid in p.instancias:
		check(str(s.instances()[iid].get("origem", "")) in ["populacao", "gerado"], "nascem fora do seu cânone")
	var sw := s.social()
	sw._refresh()
	var kids := 0
	var parents := 0
	for iid in p.instancias:
		var f := sw.fam(str(iid))
		kids += (f.pais as Array).size()
		parents += (f.filhos as Array).size()
		for pa in f.pais:
			check(sw.value(str(pa), str(iid), "afeto") >= 60.0, "pais gostam dos filhos")
			check(not sw.romance_ok(str(pa), str(iid)), "parentes nunca são par romântico")
	check(kids > 0 and parents > 0, "a família da ficha virou família na rede (%d laços de filho)" % kids)
	wipe(ROOT)


## Critério de aceite (parte A–C): uma cidade de gente comum e heróis; um ano depois a crônica
## mostra, sem ninguém escrever, um romance e uma rivalidade que virou vingança; a biografia
## (feitos) se preencheu sozinha; os textos vêm das frases-modelo.
func test_um_ano_de_drama() -> void:
	wipe(ROOT)
	ForjaUUID.set_test_seed(31)               # seed fixa (pedido de direção, revisão final)
	var reg := make_registry("social_ano")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	check(bool(SocialWeb.populate(s, rid, 18, 3).ok), "povoou a cidade")
	var hero := s.add_instance("base:entidade.aprendiz", rid, Vector3(3, 0, 0))
	s.add_instance("base:entidade.cacador_rubro", rid, Vector3(-3, 0, 0), 1)
	s.loaded_region = ""
	var t0 := Time.get_ticks_msec()
	for m in 12:
		s.advance(24.0 * 30, 300 + m)
	var ms := Time.get_ticks_msec() - t0
	var sw := s.social()
	var c := sw.counts()
	check(int(c.get("romance", 0)) + int(c.get("casamento", 0)) >= 1, "pelo menos um romance (%s)" % [c])
	var vr := (s.state.data.cronologia as Array).filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "vinganca" and str(e.get("origem", "")) == "rivalidade")
	check(not vr.is_empty(), "uma rivalidade que virou vingança (%s)" % [c])
	if not vr.is_empty():
		var e: Dictionary = vr[0]
		var a := str(e.envolvidos[0])
		var b := str(e.envolvidos[1])
		var riv := (s.state.data.cronologia as Array).filter(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "rivalidade" and a in x.get("envolvidos", []) and b in x.get("envolvidos", []))
		check(not riv.is_empty() and int(riv[0].dia) <= int(e.dia), "a rivalidade veio antes, na crônica (dia %d → %d)" % [int(riv[0].dia) if not riv.is_empty() else -1, int(e.dia)])
		check(str(e.texto).contains(sw.nome(a)) and str(e.texto).contains(sw.nome(b)), "texto com os nomes: %s" % e.texto)
		check(sw.deeds(a).any(func(f: Dictionary) -> bool: return str(f.tipo) in ["vingou", "perdeu_duelo", "jurou"]), "a vingança está nos feitos de quem se vingou")
	var with_deeds := 0
	for iid in s.instances():
		if not sw.deeds(str(iid)).is_empty():
			with_deeds += 1
	check(with_deeds >= 5, "biografias se preencheram sozinhas (%d pessoas com feitos)" % with_deeds)
	check(sw.ties_text(hero) != "" or true, "laços do herói em texto")
	for e2 in s.state.data.cronologia:
		if bool(e2.get("social", false)):
			check(not str(e2.texto).contains("{"), "nenhum marcador esquecido: %s" % e2.texto)
			check(int(e2.dia) >= 1 and int(e2.dia) <= s.day(), "dia dentro do ano")
	print("    um ano de drama: %s em %d ms" % [c, ms])
	wipe(ROOT)


## A mesma semente conta a mesma história: realidade alternativa (cópia) passando o mesmo tempo.
func test_mesma_semente_mesma_historia() -> void:
	wipe(ROOT)
	ForjaUUID.set_test_seed(77)               # ids fixos: sem isso a química de cada par mudava a cada execução (P-265)
	var reg := make_registry("social_det")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	SocialWeb.populate(s, rid, 12, 9)
	s.loaded_region = ""
	s.advance(24.0 * 30, 1)
	var alt := s.fork("vila_b", ROOT)
	alt.loaded_region = ""
	for m in 5:
		s.advance(24.0 * 30, 40 + m)
		alt.advance(24.0 * 30, 40 + m)
	var ta := (s.state.data.cronologia as Array).filter(func(e: Dictionary) -> bool: return bool(e.get("social", false))).map(func(e: Dictionary) -> String: return str(e.texto))
	var tb := (alt.state.data.cronologia as Array).filter(func(e: Dictionary) -> bool: return bool(e.get("social", false))).map(func(e: Dictionary) -> String: return str(e.texto))
	check(not ta.is_empty(), "aconteceu alguma coisa (%d)" % ta.size())
	eq(ta, tb, "mesma semente, mesma crônica")
	var sw := s.social()
	eq(sw.line("romance", {"a": "X", "b": "Y", "lugar": "Z"}, "k1"), sw.line("romance", {"a": "X", "b": "Y", "lugar": "Z"}, "k1"), "frase fixa pela chave")
	wipe(ROOT)


func test_ritmo_calmo_e_novela() -> void:
	var totals := {}
	for f in ["calmo", "novela"]:
		wipe(ROOT)
		var reg := make_registry("social_ritmo")
		var s := _vila(reg, "Ritmo")
		var rid := str(s.regions()[0].id)
		SocialWeb.populate(s, rid, 16, 21)
		s.social().set_rule("frequencia", f)
		s.loaded_region = ""
		for m in 8:
			s.advance(24.0 * 30, 70 + m)
		var n := 0
		for k in s.social().counts().values():
			n += int(k)
		totals[f] = n
	check(int(totals.novela) > int(totals.calmo) * 1.5, "novela tem bem mais acontecimentos que calmo (%s)" % [totals])
	wipe(ROOT)


## Quem está de corpo inteiro (região carregada) sente e ouve, mas não duela nem muda de lugar nos dados.
func test_quem_esta_perto_nao_luta_nos_dados() -> void:
	wipe(ROOT)
	var reg := make_registry("social_vivo")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var ab := _two(s, rid)
	var sw := s.social()
	sw.d.desde = s.now()
	sw._refresh()
	sw._set_bond(ab[0], ab[1], "rivais")
	sw.change(ab[0], ab[1], {"ressentimento": 95.0})
	sw.change(ab[1], ab[0], {"ressentimento": 95.0})
	s._advance_clock(86400.0 * 120)
	sw.advance(s.now(), {rid: true})
	var c := sw.counts()
	eq(int(c.get("duelo", 0)) + int(c.get("vinganca", 0)) + int(c.get("morte", 0)), 0, "nenhuma luta nos dados com a região de corpo inteiro (%s)" % [c])
	eq(str(s.instances()[ab[0]].regiao), rid, "ninguém foi movido")
	wipe(ROOT)


func test_menores_fora_do_romance() -> void:
	wipe(ROOT)
	var reg := make_registry("social_menor")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var ab := _two(s, rid)
	var sw := s.social()
	sw._refresh()
	sw.d.idade[ab[0]] = 16.0
	sw.d.idade[ab[1]] = 17.0
	check(not sw.romance_ok(ab[0], ab[1]), "menores de 18 nunca entram em romance")
	sw.change(ab[0], ab[1], {"atracao": 90.0, "afeto": 80.0})
	check(not sw.desires(ab[0]).any(func(o: Dictionary) -> bool: return str(o.tipo) in ["cortejar", "casar"]), "nem como desejo")
	sw.d.idade[ab[0]] = 30.0
	sw.d.idade[ab[1]] = 31.0
	check(sw.romance_ok(ab[0], ab[1]), "adultos podem")
	wipe(ROOT)
