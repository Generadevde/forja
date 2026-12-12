extends ForjaTest
## Parte 3, fatia 2 (0.9.1): heróis e vilões que surgem da gente comum (D), família e gerações (F)
## e a mão invisível do criador (J) — com os critérios de aceite do herói/vilão novo que se
## encontra andando no planeta e da arma com poder largada na vila.

const ROOT := "user://teste_drama_surge"
const U := "base:universo.exemplos"


func _vila(reg: ContentRegistry, nome: String = "Vila", regions: int = 1) -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	for i in regions - 1:
		s.add_region("Porto %d" % (i + 1), "cidade")
	return s


func test_heroi_e_vilao_pela_historia() -> void:
	wipe(ROOT)
	var reg := make_registry("surge_hv")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var p := SocialWeb.populate(s, rid, 8, 4)
	var sw := s.social()
	var people: Array = (p.instancias as Array).filter(func(x: Variant) -> bool: return sw.rise.commoner(str(x)))
	check(people.size() >= 4, "gente comum para o teste (%d)" % people.size())
	sw.begin_now()
	var bad := str(people[0])
	var good := str(people[1])
	var victim := str(people[2])
	var loved := str(people[3])
	var before_def := str(s.instances()[bad].def_id)
	var before_raw := reg.get_raw(before_def)
	sw.change(bad, victim, {"ressentimento": 95.0})
	sw.d.juras[bad] = {"alvo": victim, "dia": s.day(), "motivo": "", "origem": ""}
	sw.change(good, loved, {"afeto": 90.0, "confianca": 80.0})
	sw.d.protecoes[loved] = {"por": good, "ate": s.day() + 90}
	check(sw.rise.commoner(bad) and sw.rise.commoner(good), "gente comum")
	var rb := sw.rise.awaken(bad, {"origem": "dom", "emocao": "odio", "alvo": victim})
	var rg := sw.rise.awaken(good, {"origem": "acidente"})
	sw.end_now()
	check(bool(rb.ok) and bool(rb.vilao), "quem jurou vingança vira vilão (%s)" % rb)
	check(bool(rg.ok) and not bool(rg.vilao), "quem protege vira herói (%s)" % rg)
	var rec: Dictionary = s.instances()[bad]
	check(str(rec.def_id) != before_def, "ficha nova")
	eq(reg.origem_de(str(rec.def_id)), "gerado", "nasce GERADO")
	eq(JSON.stringify(reg.get_raw(before_def)), JSON.stringify(before_raw), "a ficha de antes não mudou")
	check(reg.has(str(rb.poder)) and reg.origem_de(str(rb.poder)) == "gerado", "poder gerado na biblioteca")
	check("vilao" in rec.def.tags and int(rec.equipe) == 2, "vilão de verdade (etiqueta e lado)")
	check((rec.def.vida.objetivos as Array).any(func(g: Dictionary) -> bool: return str(g.tipo) == "dominar_poder"), "objetivos novos")
	var w := make_world(reg)
	var e := w.restore_entity(rec)
	check(e != null and e.powers.size() == 1, "o corpo tem o poder")
	check(e != null and e.props.has("energia_max"), "e energia para usar")
	w.dispose()
	var sur := (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "surgimento")
	eq(sur.size(), 2, "dois surgimentos na crônica")
	check(str(sur[0].texto).contains(sw.nome(bad)) and str(sur[0].texto).contains("ódio"), "origem explicada: %s" % sur[0].texto)
	check(sw.deeds(bad).any(func(f: Dictionary) -> bool: return str(f.tipo) == "ganhou_poder"), "feito: ganhou poder")
	check(not sw.rise.commoner(bad), "já não é gente comum")
	# Promover, apagar.
	check(bool(sw.rise.promote(good).ok), "promover")
	eq(reg.origem_de(str(s.instances()[good].def_id)), "autoral", "agora é autoral")
	var did := str(rec.def_id)
	var pid := str(rb.poder)
	check(bool(sw.rise.erase(bad).ok), "apagar")
	check(not s.instances().has(bad) and not reg.has(did) and not reg.has(pid), "pessoa, ficha e poder gerados saíram")
	check(not sw.d.sent.has(bad), "e a rede esqueceu")
	check(not bool(sw.rise.erase(good).ok), "promovido não se apaga por aqui")
	wipe(ROOT)


func test_surgimento_proibido() -> void:
	wipe(ROOT)
	var reg := make_registry("surge_off")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	SocialWeb.populate(s, rid, 16, 8)
	var sw := s.social()
	sw.set_rule("surgimento", false)
	sw.set_rule("frequencia", "novela")
	s.loaded_region = ""
	for m in 12:
		s.advance(24.0 * 30, 20 + m)
	eq(int(sw.counts().get("surgimento", 0)), 0, "proibido nas regras: ninguém ganha poder sozinho")
	wipe(ROOT)


func test_filhos_heranca_e_crescimento() -> void:
	wipe(ROOT)
	var reg := make_registry("surge_fam")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var a := s.add_instance("base:entidade.habitante", rid)
	var b := s.add_instance("base:entidade.aprendiz", rid)
	var enemy := s.add_instance("base:entidade.habitante", rid, Vector3(5, 0, 0))
	var sw := s.social()
	sw.begin_now()
	sw.d.idade[a] = 30.0
	sw.d.idade[b] = 28.0
	sw._set_bond(a, b, "casal")
	sw.fam(a).conjuge = b
	sw.fam(b).conjuge = a
	sw.change(a, enemy, {"ressentimento": 90.0})
	var kid := sw.family.birth(a, b)
	check(not kid.is_empty(), "nasceu")
	var kid2 := sw.family.birth(a, b)
	sw.end_now()
	var f := sw.fam(kid)
	check(a in f.pais and b in f.pais, "pais na família")
	check(kid in sw.fam(a).filhos, "filho dos pais")
	check(kid2 in f.irmaos, "irmãos se conhecem")
	check(sw.value(kid, enemy, "ressentimento") >= 30.0, "o rancor da família passou para a criança (%.0f)" % sw.value(kid, enemy, "ressentimento"))
	check(sw.value(a, kid, "afeto") >= 70.0, "os pais amam")
	check(not sw.adult(kid) and not sw.romance_ok(kid, enemy), "criança fora do romance")
	check(not sw.can_fight(kid), "criança não luta")
	sw.begin_now()
	sw.change(enemy, kid, {"ressentimento": 99.0})
	var res := sw._confront(enemy, kid, "vinganca")
	sw.end_now()
	eq(str(res.vencedor), "", "nem é alvo de vingança")
	eq(str(s.instances()[kid].get("estado", "ativo")), "ativo", "e continua bem")
	var rec: Dictionary = s.instances()[kid]
	check(float(rec.def.corpo.altura) < 0.8, "nasce pequeno (%.2f)" % float(rec.def.corpo.altura))
	eq(reg.origem_de(str(rec.def_id)), "populacao", "nasce POPULAÇÃO")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "nascimento" and kid in c.get("envolvidos", [])), "nascimento na crônica")
	check(not (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("texto", "")).contains("passou a existir") and str(c.texto).contains(sw.nome(kid))), "sem 'passou a existir' para quem nasceu")
	# Cresce: aos 10 anos, maior.
	sw.d.idade[kid] = 10.2
	sw.begin_now()
	sw.family._grow()
	sw.end_now()
	check(float(s.instances()[kid].def.corpo.altura) > 1.0, "cresceu (%.2f)" % float(s.instances()[kid].def.corpo.altura))
	# Dom herdado acorda na adolescência.
	sw.d.heranca[kid] = "base:poder.telecinese"
	sw.d.idade[kid] = 14.1
	sw.begin_now()
	sw.rise.step(1)
	sw.end_now()
	check(sw.d.surgidos.has(kid), "o dom herdado despertou aos 14")
	check(str(s.instances()[kid].def.poderes[0]) == "base:poder.telecinese", "com o mesmo poder do pai/mãe")
	wipe(ROOT)


func test_morte_e_legado() -> void:
	wipe(ROOT)
	var reg := make_registry("surge_morte")
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var v := s.add_instance("base:entidade.habitante", rid)
	var spouse := s.add_instance("base:entidade.habitante", rid, Vector3(2, 0, 0))
	var k := s.add_instance("base:entidade.cacador_rubro", rid, Vector3(-3, 0, 0))
	var uid := s.place_item("base:item.martelo_trovao", rid, Vector3.ZERO)
	s.items()[uid].portador_inst = v
	s.items()[uid].estado = "mao"
	s.items()[uid].mao = "mao_d"
	var sw := s.social()
	sw.begin_now()
	sw._set_bond(v, spouse, "casal")
	sw.fam(v).conjuge = spouse
	sw.fam(spouse).conjuge = v
	sw.change(spouse, v, {"afeto": 90.0})
	sw.kill(v, k, " por ódio antigo")
	sw.end_now()
	eq(str(s.instances()[v].estado), "morto", "morreu")
	eq(str(s.instances()[v].regiao), "", "saiu da região (o corpo não fica de pé na cidade)")
	eq(str(s.instances()[v].regiao_morte), rid, "mas sabe-se onde foi")
	eq(str(s.items()[uid].portador_inst), spouse, "o martelo ficou com o herdeiro")
	check(sw.value(spouse, k, "ressentimento") >= 80.0, "quem amava passa a odiar quem matou")
	var tipos := (s.state.data.cronologia as Array).map(func(c: Dictionary) -> String: return str(c.get("tipo", "")))
	check("morte" in tipos and "heranca" in tipos, "morte e herança na crônica (%s)" % [tipos])
	check(sw.deeds(spouse).any(func(f: Dictionary) -> bool: return str(f.tipo) == "perdeu"), "feito do luto")
	wipe(ROOT)


## Critério de aceite (J / Etapa 5): "largo uma arma com poder numa vila, passo 1 ano e a crônica
## mostra quem achou, quem disputou, como o portador mudou e quem veio de longe por causa dela."
## A crônica nunca mostra a mão do criador; o filtro "minhas intervenções" liga tudo.
func test_aceite_arma_largada_na_vila() -> void:
	wipe(ROOT)
	ForjaUUID.set_test_seed(41)               # seed fixa (pedido de direção, revisão final)
	var reg := make_registry("surge_mao")
	var s := _vila(reg, "Mão", 2)
	var vila := str(s.regions()[0].id)
	var porto := str(s.regions()[1].id)
	check(bool(SocialWeb.populate(s, vila, 12, 3).ok) and bool(SocialWeb.populate(s, porto, 12, 53).ok), "duas cidades com gente")
	s.loaded_region = ""
	s.advance(24.0, 1)
	var sw := s.social()
	var r := sw.hand.place_item("base:item.cajado_chamas", vila)
	check(bool(r.ok), "a arma está na vila")
	var uid := str(r.uid)
	var mid := str(r.id)
	check(not (s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.get("texto", "")).contains("Cajado")), "largar não entra na crônica")
	for m in 12:
		s.advance(24.0 * 30, 90 + m)
	var mine := (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("causa", "")) == mid)
	var by := func(t: String) -> Array: return mine.filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == t)
	var found: Array = by.call("artefato")
	check(not found.is_empty() and str(found[0].texto).contains("Cajado"), "quem achou: %s" % (found[0].texto if not found.is_empty() else "—"))
	var disp: Array = by.call("disputa_item")
	check(not disp.is_empty(), "quem disputou: %s" % (disp[0].texto if not disp.is_empty() else "—"))
	var changed: Array = by.call("mudanca") + by.call("surgimento")
	check(not changed.is_empty(), "como o portador mudou: %s" % (changed[0].texto if not changed.is_empty() else "—"))
	var far: Array = mine.filter(func(c: Dictionary) -> bool: return bool(c.get("de_longe", false)))
	check(not far.is_empty(), "quem veio de longe: %s" % (far[0].texto if not far.is_empty() else "—"))
	for c in s.state.data.cronologia:
		check(not str(c.get("texto", "")).to_lower().contains("você deixou"), "a mão não aparece na crônica")
	var hist := sw.hand.history()
	eq(hist.size(), 1, "uma intervenção sua")
	eq((hist[0].consequencias as Array).size(), mine.size(), "e as consequências dela, pelo filtro")
	check(str(hist[0].texto).contains("Cajado"), "só você vê: %s" % hist[0].texto)
	print("    arma na vila: %d consequências — %s / %s / %s / %s" % [mine.size(), found[0].texto if not found.is_empty() else "", disp[0].texto if not disp.is_empty() else "", changed[0].texto if not changed.is_empty() else "", far[0].texto if not far.is_empty() else ""])
	wipe(ROOT)


func test_mao_rumor_segredo_encontro_e_dom() -> void:
	wipe(ROOT)
	var reg := make_registry("surge_mao2")
	ForjaUUID.set_test_seed(2202)       # sem semente o teste falhava de vez em quando (quem ouve o rumor é sorteado)
	var s := _vila(reg, "Mão 2", 2)
	var vila := str(s.regions()[0].id)
	var porto := str(s.regions()[1].id)
	var p := SocialWeb.populate(s, vila, 6, 5)
	var a := str(p.instancias[0])
	var b := s.add_instance("base:entidade.habitante", porto)
	var sw := s.social()
	s.loaded_region = ""
	s.advance(24.0, 2)
	var r1 := sw.hand.spread_rumor(a, "traicao", vila)
	check(bool(r1.ok), "rumor espalhado")
	var rum: Dictionary = (sw.d.rumores as Array).back()
	check((rum.conhecem as Dictionary).size() >= 2 and not (rum.conhecem as Dictionary).has(a), "algumas pessoas ouviram (e não o assunto)")
	var r2 := sw.hand.provoke_meeting(a, b)
	check(bool(r2.ok), "encontro provocado")
	eq(str(s.instances()[b].regiao), vila, "quem estava longe foi até lá")
	check(sw.d.sent.get(a, {}).has(b), "agora se conhecem")
	var sc := sw.secret("traicao", [a], b, "traiu %s" % sw.nome(b))
	var r3 := sw.hand.reveal_secret(str(sc.id), b)
	check(bool(r3.ok) and (sc.conhecem as Dictionary).has(b), "segredo revelado")
	check(sw.value(b, a, "confianca") < 30.0, "e a confiança caiu")
	var commons := (p.instancias as Array).filter(func(x: Variant) -> bool: return sw.rise.commoner(str(x)) and str(x) != a and sw.can_fight(str(x)))
	var c := str(commons[0])
	var r4 := sw.hand.awaken(c)
	check(bool(r4.ok) and sw.d.surgidos.has(c), "dom despertado")
	var sur := (s.state.data.cronologia as Array).filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "surgimento" and c in e.get("envolvidos", []))
	check(not sur.is_empty() and str(sur[0].get("causa", "")) == str(r4.id), "a consequência aponta para a intervenção (só no filtro)")
	check(not str(sur[0].texto).to_lower().contains("você"), "sem a mão no texto: %s" % sur[0].texto)
	eq(sw.hand.history().size(), 4, "quatro intervenções no filtro")
	wipe(ROOT)


## Critério de aceite (D): cidade de gente comum e heróis, 1 ano: um herói ou vilão novo com
## origem explicada, que dá para encontrar andando no planeta (aparece de corpo inteiro na cidade).
func test_aceite_surgido_encontrado_no_planeta() -> void:
	wipe(ROOT)
	ForjaUUID.set_test_seed(51)               # seed fixa (pedido de direção, revisão final)
	var reg := make_registry("surge_planeta")
	check(bool(UniverseWorld.ensure_planet(U, ROOT).ok), "planeta")
	var s := UniverseSession.open(reg, U, ROOT)
	check(bool(SocialWeb.populate(s, "varn", 20, 11).ok), "Varn com gente comum")
	s.add_instance("base:entidade.jhon_black", "varn", Vector3(4, 0, 4))
	s.loaded_region = ""
	s.advance(24.0, 1)
	check(bool(s.social().hand.place_item("base:item.cajado_chamas", "varn").ok), "uma arma com poder largada em Varn")
	var t0 := Time.get_ticks_msec()
	for m in 12:
		s.advance(24.0 * 30, 500 + m)
	var sw := s.social()
	var risen := sw.rise.list().filter(func(e: Dictionary) -> bool: return not bool(e.morto) and not str(s.instances()[e.iid].get("regiao", "")).is_empty())
	check(not risen.is_empty(), "em um ano surgiu alguém (%s) — %d ms" % [sw.counts(), Time.get_ticks_msec() - t0])
	if risen.is_empty():
		wipe(ROOT)
		return
	var e: Dictionary = risen[0]
	var iid := str(e.iid)
	var rid := str(s.instances()[iid].regiao)
	var entry := (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == "surgimento" and iid in c.get("envolvidos", []))
	check(not entry.is_empty() and (str(entry[0].texto).contains("—")), "origem explicada: %s" % (entry[0].texto if not entry.is_empty() else ""))
	# Ir até a cidade dele no planeta e encontrá-lo de corpo inteiro.
	var spec := s.planet.planet.spec
	var dd := PlanetMath.of(s.region_planet(rid).dir)
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(dd, spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	var uw := UniverseWorld.new(s, w, fr)
	var me := s.add_instance("base:entidade.aprendiz", rid, Vector3(2, 0, 2))
	var pl := w.restore_entity(s.instances()[me], true)
	pl.position = Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0)
	pl.controller = "jogador"
	uw.attach_player(pl, me)
	var dt := 1.0 / 30.0
	for k in 60:
		w.step(w.clock.step(dt))
		uw.tick(dt, pl.position)
	var found := w.entities.filter(func(x: EntityState) -> bool: return str(x.memory.get("inst_id", "")) == iid)
	eq(found.size(), 1, "%s está lá, de corpo inteiro (%s)" % [sw.nome(iid), rid])
	if not found.is_empty():
		var body: EntityState = found[0]
		check(body.powers.size() >= 1, "com o poder que ganhou")
		check(body.nome == sw.nome(iid), "é a mesma pessoa")
	w.dispose()
	wipe(ROOT)
