extends ForjaTest
## Etapa 7 do pedido de direção — Espécies (ES-01 a ES-05), corpos não humanoides (CO-01 a CO-04),
## monstros (MO-01 a MO-04) e titãs (TI-01 a TI-04).

const ROOT := "user://teste_especies7"
const U := "base:universo.exemplos"
const LOBO := "base:especie.lobo_cinza"


func _vila(reg: ContentRegistry, nome: String = "Vale das Espécies", bioma2: String = "bosque") -> UniverseSession:
	var r := UniverseSession.create_empty(reg, nome, U, "Vila do Vale", "cidade")
	var s := UniverseSession.open(reg, str(r.id), ROOT)
	s.add_region("Mata Velha", bioma2)
	return s


func _folk(s: UniverseSession, rid: String, n: int) -> Array:
	var out := []
	for i in n:
		out.append(s.add_instance("base:entidade.habitante", rid, Vector3(i * 2.0, 0, 0)))
	return out


func _cron(s: UniverseSession, kind: String) -> Array:
	return (s.state.data.cronologia as Array).filter(func(c: Dictionary) -> bool: return str(c.get("tipo", "")) == kind)


func _povo(reg: ContentRegistry, nome: String = "Pedrenses") -> Dictionary:
	var sp := Species.blank(nome, "civilizada", "humanoide")
	sp.plural = "pedrenses"
	sp.tamanho = {"altura": [2.0, 2.3], "largura": 1.3}
	sp.vida = {"maxima": 200, "maturidade": 16}
	sp.cores = {"pele": ["#7a8a9a", "#6a7a8a"], "detalhe": ["#d8d4c8"], "olhos": ["#3ad8ff"]}
	sp.cultura = {"nomes": {"inicio": ["Gru", "Bol", "Tar"], "meio": ["mo", "da"], "fim": ["rok", "dum"]}, "arquitetura": "pedra", "valores": ["paciência"]}
	sp.propriedades = {"resistencia": {"mult": 1.5}}
	var r := reg.save_def(sp)
	check(bool(r.ok), "espécie civilizada gravada na biblioteca (%s)" % str(r.get("erro", "")))
	return r.def


## ES-01: o tipo "especie" existe na biblioteca, com tudo o que o pedido lista; a validação recusa o que não existe.
func test_tipo_especie_na_biblioteca() -> void:
	var reg := make_registry("es_tipo")
	check("especie" in DefTypes.TIPOS, "tipo especie existe")
	var h := reg.get_def(Species.HUMANO)
	eq(str(h.get("tipo", "")), "especie", "humano é uma espécie da biblioteca")
	var lobo := reg.get_def(LOBO)
	for k in ["nome", "anatomia", "tamanho", "vida", "reproducao", "dieta", "habitat", "nivel", "tracos", "propriedades", "poderes"]:
		check(lobo.has(k), "espécie tem o campo '%s'" % k)
	check(Species.is_beast(lobo) and not Species.civilized(lobo), "lobo é fera")
	check(Species.civilized(h), "humano é civilizado")
	var sp := _povo(reg)
	check(sp.has("cultura"), "espécie civilizada tem cultura padrão")
	eq(Species.all(reg, "civilizada").filter(func(d: Dictionary) -> bool: return str(d.id) == str(sp.id)).size(), 1, "aparece na lista das civilizadas")
	var bad := Species.blank("Torta", "fera", "quadrupede")
	bad.anatomia = "centauro"
	check(not bool(reg.save_def(bad).ok), "anatomia inventada é recusada")
	bad.anatomia = "quadrupede"
	bad.nivel = "divina"
	check(not bool(reg.save_def(bad).ok), "nível inventado é recusado")
	for a in Species.ANATOMIAS:
		check(not Species.anatomy(a).is_empty(), "anatomia '%s' tem regras em dados" % a)
	check(Species.ANATOMIAS.size() == 7, "humanoide + as 6 anatomias do pedido")


## ES-02: toda ficha tem espécie (padrão humano); gerador de personagens e de população usam a espécie.
func test_ficha_tem_especie_e_geradores_usam() -> void:
	wipe(ROOT)
	var reg := make_registry("es_ger")
	ForjaUUID.set_test_seed(701)
	eq(Species.id_in(reg.get_def("base:entidade.habitante")), Species.HUMANO, "ficha antiga sem o campo: humano")
	var sp := _povo(reg)
	var g := HeroSheetGenerator.new(reg)
	var sheets := g.generate(77, {"tipo": "populacao", "quantidade": 6, "especie": str(sp.id), "lugar": "Rocha Alta"})
	eq(sheets.size(), 6, "seis fichas")
	for sh in sheets:
		var d: Dictionary = g.to_def(sh, {}, sheets)
		eq(str(d.get("especie", "")), str(sp.id), "ficha gerada guarda a espécie")
		var first := str(d.nome).split(" ")[0]
		check(first.begins_with("Gru") or first.begins_with("Bol") or first.begins_with("Tar"), "nome pelas sílabas da espécie (%s)" % first)
		check(float(d.corpo.altura) >= 1.7 and float(d.corpo.altura) <= 2.31, "altura da espécie (%.2f)" % float(d.corpo.altura))
		check(str(d.corpo.cores.pele) in ["#7a8a9a", "#6a7a8a"], "pele da espécie")
		check(int(sh.campos.idade) <= 200, "idade dentro da vida da espécie")
	var hum := g.generate(78, {"tipo": "populacao", "quantidade": 3})
	for sh in hum:
		check(str(g.to_def(sh, {}, hum).especie).begins_with("base:especie."), "sem pedir espécie: uma das da biblioteca (%s)" % str(g.to_def(sh, {}, hum).especie))
	# População de um lugar: todos da espécie, com família.
	var s := _vila(reg)
	var rid := str(s.regions()[1].id)
	var pr := SocialWeb.populate(s, rid, 10, 700, true, str(sp.id))
	check(bool(pr.ok), "povoou com a espécie (%s)" % str(pr.get("erro", "")))
	eq(int(s.species_in(rid).get(str(sp.id), 0)), 10, "os dez são da espécie")
	var r2 := SocialWeb.populate(s, rid, 3, 701, true, LOBO)
	check(not bool(r2.ok), "fera não forma povoado")
	# Espécie do lugar: quem povoar depois, sem dizer espécie, nasce dela.
	check(s.set_region_species(rid, str(sp.id)), "o lugar passa a ser da espécie")
	SocialWeb.populate(s, rid, 4, 702)
	eq(int(s.species_in(rid).get(str(sp.id), 0)), 14, "povoar o lugar da espécie traz gente dela")
	# Propriedades padrão da espécie entram no corpo (resistência ×1,5) e a ficha ainda ganha.
	var w := SimWorld.new(reg, U)
	var base := w.spawn("base:entidade.habitante", Vector3.ZERO, 0)
	var d2 := reg.get_def("base:entidade.habitante").duplicate(true)
	d2.erase("propriedades")
	var a := w.spawn(d2, Vector3(3, 0, 0), 0)
	d2.especie = str(sp.id)
	var b := w.spawn(d2, Vector3(6, 0, 0), 0)
	near(b.props.num("resistencia"), a.props.num("resistencia") * 1.5, 0.01, "resistência padrão da espécie")
	check(base.props.num("resistencia") < a.props.num("resistencia"), "a ficha (12) ganha do padrão do universo")
	w.dispose()
	reg.delete_def(s.universe_id, true)


## ES-03: vínculo de item por espécie e por linhagem (fecha P-079).
func test_vinculo_por_especie_e_linhagem() -> void:
	var reg := make_registry("es_vinc")
	var sp := _povo(reg)
	var w := SimWorld.new(reg, U)
	var hd := reg.get_def("base:entidade.habitante").duplicate(true)
	hd.identidade = {"linhagem": "Vornakoth"}
	var humano := w.spawn(hd, Vector3.ZERO, 0)
	var pd := hd.duplicate(true)
	pd.especie = str(sp.id)
	pd.identidade = {"linhagem": "Outra"}
	var pedrense := w.spawn(pd, Vector3(2, 0, 0), 0)
	var item := {"id": ForjaUUID.v4(), "tipo": "item", "schema_version": 1, "revision": 1, "nome": "Martelo do Povo de Pedra", "tags": [],
		"corpo": {"forma": "item"}, "propriedades": {}, "regras": {"vinculo": {"especie": str(sp.id)}, "rejeicao": "recusar"}}
	var it := w.items.create(item, Vector3(1, 0, 0))
	check(not w.items.allowed(humano, it), "humano não pode: vínculo por espécie")
	check(w.items.allowed(pedrense, it), "quem é da espécie pode")
	var item2 := item.duplicate(true)
	item2.id = ForjaUUID.v4()
	item2.nome = "Anel dos Vornakoth"
	item2.regras = {"vinculo": {"linhagem": "vornakoth"}, "rejeicao": "recusar"}
	var it2 := w.items.create(item2, Vector3(1, 0, 1))
	check(w.items.allowed(humano, it2), "quem é da linhagem pode (sem diferença de maiúsculas)")
	check(not w.items.allowed(pedrense, it2), "outra linhagem não pode")
	check(not w.items.pick_up(pedrense, it2).is_empty(), "pegar é recusado com motivo")
	w.dispose()


## ES-04: relações entre espécies nas regras do universo alimentam os sentimentos e o narrador.
func test_relacoes_entre_especies_sentimentos_e_narrador() -> void:
	wipe(ROOT)
	var reg := make_registry("es_rel")
	ForjaUUID.set_test_seed(704)
	var sp := _povo(reg)
	var s := _vila(reg)
	var rid := str(s.regions()[0].id)
	var hum := _folk(s, rid, 2)
	var pr := SocialWeb.populate(s, rid, 2, 704, true, str(sp.id))
	var ped: Array = pr.instancias
	var sw := s.social()
	eq(Species.relation(sw.species_relations(), Species.HUMANO, str(sp.id)), "neutra", "sem regra: neutra")
	sw.begin_now()
	near(sw.value(hum[0], ped[0], "ressentimento"), SocialWeb.DEFAULT[SocialWeb.KEYS.find("ressentimento")], 0.01, "neutra não muda a primeira impressão")
	sw.end_now()
	sw.set_species_relation(Species.HUMANO, str(sp.id), "odio")
	eq(Species.relation(sw.species_relations(), str(sp.id), Species.HUMANO), "odio", "a relação vale nos dois sentidos")
	sw.begin_now()
	sw.d.idade[hum[1]] = 30.0
	sw.d.idade[ped[1]] = 30.0
	var base_r := float(SocialWeb.DEFAULT[SocialWeb.KEYS.find("ressentimento")])
	sw.change(hum[1], ped[1], {})
	sw.change(ped[1], hum[1], {})
	check(sw.value(hum[1], ped[1], "ressentimento") >= base_r + 20.0, "ódio antigo: quem ainda não se conhecia já começa com ressentimento (%.0f)" % sw.value(hum[1], ped[1], "ressentimento"))
	check(sw.value(hum[1], ped[1], "confianca") < float(SocialWeb.DEFAULT[SocialWeb.KEYS.find("confianca")]), "e com menos confiança")
	sw.change(hum[1], hum[0], {})
	near(sw.value(hum[1], hum[0], "ressentimento"), base_r, 0.01, "mesma espécie: nada muda")
	# Narrador: o padrão "ódio antigo" encontra o par.
	var pat := sw.narrator.pattern("odio_antigo")
	check(not pat.is_empty(), "padrão de situação 'ódio antigo' existe")
	var cands := sw.narrator.candidates(pat)
	check(cands.any(func(c: Dictionary) -> bool: return [str(c.a), str(c.b)].has(hum[1]) and [str(c.a), str(c.b)].has(ped[1])), "o narrador acha o par de espécies inimigas (%d)" % cands.size())
	var sit: Dictionary = sw.narrator.open(pat, cands[0], true)
	check(not sit.is_empty() and sw.narrator.still_valid(sit), "a situação abre e vale")
	sw.set_species_relation(Species.HUMANO, str(sp.id), "alianca")
	check(not sw.narrator.still_valid(sit), "feita a aliança, a situação deixa de valer")
	check(sw.narrator.candidates(pat).is_empty(), "e o narrador não acha mais nada")
	sw.end_now()
	reg.delete_def(s.universe_id, true)


## CO-01, CO-02: cada anatomia tem colisão, movimento e golpes próprios; a mesma IA luta com qualquer corpo.
func test_anatomias_colisao_movimento_golpes_e_ia() -> void:
	var reg := make_registry("co_anat")
	var w := SimWorld.new(reg, U)
	var hum := w.spawn("base:entidade.habitante", Vector3(40, 0, 40), 0)
	eq(hum.anatomy, "humanoide", "gente é humanoide")
	check(hum.natural.is_empty(), "humanoide usa o golpe comum")
	near(hum.radius, 0.42 * 0.95 * 1.7 / 1.8, 0.001, "colisão de gente igual à de sempre")
	var seen := {}
	var x := 0.0
	for id in ["lobo_cinza", "harpia_cume", "serpe_brejo", "aranha_gruta", "limo_fundo", "gigante_pedra"]:
		var sp := reg.get_def("base:especie." + id)
		var e := w.spawn(Species.creature_def(sp, 5), Vector3(x, 0, 60), 1)
		x += 12.0
		eq(e.anatomy, str(sp.anatomia), "%s: anatomia %s" % [id, str(sp.anatomia)])
		check(not e.natural.is_empty(), "%s tem golpes naturais" % id)
		for g in e.natural:
			seen[str(g.id)] = true
		near(e.radius, float(Species.anatomy(e.anatomy).raio) * float(e.def.corpo.largura) * e.height, 0.001, "%s: colisão pela anatomia" % id)
		near(e.props.num("integridade_max"), float(sp.propriedades.integridade_max.base), 0.01, "%s: vida da espécie" % id)
	for g in ["mordida", "garra", "cauda", "investida"]:
		check(seen.has(g), "existe o golpe '%s'" % g)
	# Movimento próprio.
	var lobo := w.spawn(Species.creature_def(reg.get_def(LOBO), 9), Vector3(0, 0, 0), 1)
	check(lobo.props.num("velocidade") > hum.props.num("velocidade") * 1.2, "quadrúpede corre mais (%.1f)" % lobo.props.num("velocidade"))
	var harpia := w.spawn(Species.creature_def(reg.get_def("base:especie.harpia_cume"), 9), Vector3(0, 0, 80), 1)
	check(harpia.props.num("voo") > 0.5, "alado voa")
	var serpe := w.spawn(Species.creature_def(reg.get_def("base:especie.serpe_brejo"), 9), Vector3(20, 0, 80), 1)
	near(serpe.props.num("salto"), 0.0, 0.001, "serpente não pula")
	var gig := w.spawn(Species.creature_def(reg.get_def("base:especie.gigante_pedra"), 9), Vector3(40, 0, 80), 1)
	check(gig.height >= 4.5 and gig.props.num("massa") >= 5.0, "colosso é alto e pesado (%.1f m)" % gig.height)
	# Golpe por parte do corpo: o lobo morde, dá patada e investe, nessa ordem do combo.
	var w3 := SimWorld.new(reg, U)
	var lobo3 := w3.spawn(Species.creature_def(reg.get_def(LOBO), 9), Vector3.ZERO, 1)
	var alvo := w3.spawn("base:entidade.habitante", Vector3(0, 0, -1.3), 0)
	var serpe3 := w3.spawn(Species.creature_def(reg.get_def("base:especie.serpe_brejo"), 9), Vector3(15, 0, 0), 1)
	var atras := w3.spawn("base:entidade.habitante", Vector3(15, 0, 1.4), 0)
	var frente := w3.spawn("base:entidade.habitante", Vector3(15, 0, -1.4), 0)
	run_for(w3, 1.0 / 60.0)             # o índice espacial se monta no passo do mundo
	lobo3.facing = Vector3(0, 0, -1)
	var used := []
	var hp0 := alvo.props.num("integridade")
	for i in 3:
		lobo3.strike_combo = i
		lobo3.velocity = Vector3.ZERO
		w3.combat.resolve_strike(lobo3)
		used.append(str(lobo3.memory.get("ultimo_golpe", "")))
	eq(used, ["mordida", "garra", "investida"], "combo natural do quadrúpede")
	check(alvo.props.num("integridade") < hp0, "os golpes naturais ferem")
	check(lobo3.velocity.length() > 5.0, "a investida joga o corpo para a frente")
	# Cauda varre: acerta quem está atrás; a mordida (em cone) só quem está na frente.
	serpe3.facing = Vector3(0, 0, -1)
	var hp1 := atras.props.num("integridade")
	var hp2 := frente.props.num("integridade")
	serpe3.strike_combo = 0
	w3.combat.resolve_strike(serpe3)
	eq(str(serpe3.memory.get("ultimo_golpe", "")), "mordida", "primeiro golpe da serpente: bote")
	check(frente.props.num("integridade") < hp2, "o bote acerta quem está na frente")
	near(atras.props.num("integridade"), hp1, 0.01, "e não quem está atrás")
	serpe3.strike_combo = 1
	w3.combat.resolve_strike(serpe3)
	eq(str(serpe3.memory.get("ultimo_golpe", "")), "cauda", "segundo golpe da serpente: cauda")
	check(atras.props.num("integridade") < hp1, "a cauda acerta quem está atrás")
	w3.dispose()
	# A mesma IA de combate: um lobo e um boneco de equipes opostas — o lobo chega e fere sem script.
	var w2 := SimWorld.new(reg, U)
	var l2 := w2.spawn(Species.creature_def(reg.get_def(LOBO), 3), Vector3(0, 0, 6), 1, "ia")
	var t2 := w2.spawn("base:entidade.habitante", Vector3(0, 0, 0), 0)
	var h2 := t2.props.num("integridade")
	run_for(w2, 6.0)
	check(t2.props.num("integridade") < h2 or not t2.is_active(), "IA com corpo de quadrúpede alcança e fere o alvo")
	check(str(l2.memory.get("ultimo_golpe", "")) in ["mordida", "garra", "investida"], "usando golpe natural (%s)" % str(l2.memory.get("ultimo_golpe", "")))
	w.dispose()
	w2.dispose()


## CO-03, CO-04: formas do metamorfo usam as anatomias; equipar respeita a anatomia.
func test_metamorfo_e_equipar_por_anatomia() -> void:
	var reg := make_registry("co_meta")
	var formas: Dictionary = reg.get_def("base:poder.metamorfose").formas_corpo
	eq(str(formas.fera.corpo.forma), "quadrupede", "Fera é quadrúpede")
	eq(str(formas.colosso.corpo.forma), "colosso", "Colosso é colosso")
	eq(str(formas.miudo.corpo.forma), "quadrupede", "Miúdo é um quadrúpede pequeno")
	var w := SimWorld.new(reg, U)
	var m := w.spawn("base:entidade.muda", Vector3.ZERO, 0)
	eq(m.anatomy, "humanoide", "a Muda começa humanoide")
	check(w.transform_entity(m, "fera", formas.fera, -1.0), "vira Fera")
	eq(m.anatomy, "quadrupede", "na forma Fera o corpo é de quadrúpede")
	check(not m.natural.is_empty(), "e ganha mordida e garra")
	check(m.radius > 0.5, "colisão de quadrúpede (raio %.2f)" % m.radius)
	w.revert_form(m)
	eq(m.anatomy, "humanoide", "volta a ser humanoide")
	check(m.natural.is_empty(), "e ao golpe comum")
	# Equipar: sela no dorso do quadrúpede; capacete não entra em quem não tem cabeça de gente.
	var sela := {"id": ForjaUUID.v4(), "tipo": "item", "schema_version": 1, "revision": 1, "nome": "Sela", "tags": [], "corpo": {"forma": "item"}, "propriedades": {},
		"equipavel": {"regioes": ["dorso"], "modificadores": []}}
	var elmo := sela.duplicate(true)
	elmo.id = ForjaUUID.v4()
	elmo.nome = "Capacete"
	elmo.equipavel = {"regioes": ["cabeca"], "modificadores": []}
	var lobo := w.spawn(Species.creature_def(reg.get_def(LOBO), 4), Vector3(5, 0, 0), 0)
	var gente := w.spawn("base:entidade.habitante", Vector3(8, 0, 0), 0)
	var limo := w.spawn(Species.creature_def(reg.get_def("base:especie.limo_fundo"), 4), Vector3(11, 0, 0), 0)
	check("dorso" in w.items.regions_of(lobo) and not "cabeca" in w.items.regions_of(lobo), "quadrúpede tem dorso, não cabeça de capacete")
	check(w.items.regions_of(limo).is_empty(), "amorfo não tem onde equipar")
	var s1 := w.items.create(sela, lobo.position)
	var e1 := w.items.create(elmo, lobo.position)
	eq(w.items.pick_up(lobo, s1), "", "o lobo carrega a sela")
	eq(w.items.pick_up(lobo, e1), "", "e o capacete")
	eq(w.items.equip(lobo, s1), "", "sela no quadrúpede: equipa")
	check(not w.items.equip(lobo, e1).is_empty(), "capacete no quadrúpede: recusado (%s)" % w.items.equip(lobo, e1))
	var s2 := w.items.create(sela, gente.position)
	var e2 := w.items.create(elmo, gente.position)
	eq(w.items.pick_up(gente, s2), "", "gente pega a sela")
	check(not w.items.equip(gente, s2).is_empty(), "sela em gente: recusada")
	w.items.drop(gente, s2)
	eq(w.items.pick_up(gente, e2), "", "e pega o capacete")
	eq(w.items.equip(gente, e2), "", "capacete em gente: equipa")
	w.dispose()


## MO-01 a MO-04: ninho que cresce, passa fome, ataca a vila, migra; bestiário; caçar, domar, servir a vilão.
func test_monstros_ninho_ataque_migracao_bestiario_domar() -> void:
	wipe(ROOT)
	var reg := make_registry("mo_ninho")
	ForjaUUID.set_test_seed(710)
	var s := _vila(reg)
	var vila := str(s.regions()[0].id)
	var mata := str(s.regions()[1].id)
	var p := _folk(s, vila, 8)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("titas", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	check(not bool(sw.hand.place_nest(Species.HUMANO, vila).ok), "gente não faz ninho")
	var r := sw.hand.place_nest(LOBO, vila)
	check(bool(r.ok), "ninho posto (%s)" % str(r.get("erro", "")))
	var nid := str(r.id)
	eq(_cron(s, "ninho").size(), 1, "o ninho entra na crônica")
	check((sw.hand.history() as Array).any(func(h: Dictionary) -> bool: return str(h.tipo) == "ninho"), "e nas suas intervenções")
	var n0 := float(sw.monsters.nest(nid).n)
	check(sw.monsters.danger(vila) > 0.0 and sw.monsters.danger(mata) == 0.0, "perigo só onde há ninho")
	# O tempo passa: o bando cresce, passa fome e ataca.
	for q in 8:
		s.advance(24.0 * 30.0, 7100 + q)
		if not _cron(s, "ataque_monstros").is_empty():
			break
	var atk := _cron(s, "ataque_monstros")
	check(not atk.is_empty(), "o ninho atacou a vila (em até 8 meses)")
	if not atk.is_empty():
		check(str(atk[0].texto).contains("Vila do Vale") and str(atk[0].texto).to_lower().contains("lobos-cinza"), "a crônica diz quem e onde: %s" % str(atk[0].texto))
		check(not str(atk[0].texto).contains("{") and not str(atk[0].texto).contains("%"), "sem marcador sobrando")
	# Bestiário (MO-03): abriu com o primeiro NPC que viu.
	var best := sw.monsters.bestiary()
	eq(best.size(), 1, "uma página no bestiário")
	if not best.is_empty():
		check(not str(best[0].por).is_empty(), "preenchido por um NPC: %s" % str(best[0].por))
		check(str(best[0].texto).contains("Lobo-cinza"), "texto da página: %s" % str(best[0].texto))
	# Fios (MO-02): o ninho que atacou vira fio.
	var fios := s.threads().derive().filter(func(t: Dictionary) -> bool: return str(t.tipo) == "ninho")
	check(fios.size() >= 1, "o ninho virou fio de história")
	if not fios.is_empty():
		check(str(fios[0].titulo).contains("Vila do Vale"), "título do fio: %s" % str(fios[0].titulo))
	# Crianças nunca são vítimas; ninguém morto continua no lugar.
	for c in _cron(s, "morte"):
		for v in c.envolvidos:
			check(sw.age(str(v)) >= 16.0 or not s.instances().has(str(v)), "vítima de monstro é adulta")
	# Migração: um ninho lotado manda parte do bando para outro lugar.
	if sw.monsters.nest(nid).is_empty():
		nid = str(sw.hand.place_nest(LOBO, vila).id)
	sw.begin_now()
	var nest: Dictionary = sw.monsters.nest(nid)
	nest.n = maxf(sw.monsters.capacity(nest) * 2.5, 9.0)
	var lotado := float(nest.n)
	nest.fome = 0.0
	nest.ultimo_ataque = sw._dia
	sw.monsters.step(1)
	sw.end_now()
	check(sw.monsters.in_region(mata).size() >= 1, "parte do bando migrou para a mata")
	check(_cron(s, "monstros").any(func(c: Dictionary) -> bool: return str(c.texto).contains("migrou") or str(c.texto).contains("Mata Velha")), "a migração está na crônica")
	check(float(sw.monsters.nest(nid).n) < lotado, "o ninho de origem diminuiu")
	# Domar (MO-04): gente paciente doma; o bicho vira companheiro ligado ao dono e não tem vida social.
	sw.begin_now()
	var dono := str(p[0])
	sw.d.idade[dono] = 30.0
	s.instances()[dono].def = (s.instances()[dono].def as Dictionary).duplicate(true)
	s.instances()[dono].def.personalidade = {"agressividade": 0.0, "cautela": 0.5, "paciencia": 1.0}
	sw._tr_cache = {}
	check(sw.monsters.tame_chance(dono, nid) > 0.3, "paciente tem boa chance (%.2f)" % sw.monsters.tame_chance(dono, nid))
	sw.end_now()
	var before := float(sw.monsters.nest(nid).n)
	var tr := {}
	for k in 12:
		tr = sw.hand.tame(dono, nid)
		if bool(tr.ok):
			break
		s.advance(24.0, 7200 + k)
	check(bool(tr.get("ok", false)), "domou em até 12 tentativas (%s)" % str(tr.get("erro", "")))
	if bool(tr.get("ok", false)):
		var cid := str(tr.bicho)
		check(bool(s.instances()[cid].get("bicho", false)) and str(s.instances()[cid].dono) == dono, "o bicho é uma instância ligada ao dono")
		eq(sw.monsters.companions_of(dono), [cid], "aparece como companheiro")
		check(float(sw.monsters.nest(nid).get("n", 0.0)) <= before - 1.0 or sw.monsters.nest(nid).is_empty(), "saiu do ninho")
		sw.begin_now()
		check(not sw._alive_set.has(cid), "bicho não entra na vida social (não namora, não conspira)")
		sw.end_now()
		eq(Species.id_in(s.instances()[cid].def), LOBO, "a ficha do bicho é da espécie")
		check(not _cron(s, "domou").is_empty(), "está na crônica")
	check(not bool(sw.hand.tame(str(p[1]), "ninho_que_nao_existe").ok), "ninho inexistente: recusa")
	# Vilão: põe o bando a seu serviço e os ataques passam a ser a mando dele.
	sw.begin_now()
	var v := str(p[2])
	sw.d.idade[v] = 35.0
	sw.d.surgidos[v] = {"papel": "vilao", "dia": sw._dia}
	sw._str[v] = 1.0e7
	sw._mark_full()
	if sw.monsters.nest(nid).is_empty():
		nid = str(sw.monsters.place(LOBO, vila, 6, "natural").id)
	var guard := 0
	while str(sw.monsters.nest(nid).get("senhor", "")).is_empty() and guard < 200:
		sw._str[v] = 1.0e7
		sw.monsters._week(sw.monsters.nest(nid), 7)
		guard += 1
	eq(str(sw.monsters.nest(nid).get("senhor", "")), v, "o vilão dobrou o bando")
	sw.monsters.nest(nid).ultimo_ataque = -9999
	sw.monsters.nest(nid).n = 6.0
	sw.monsters.step(1)
	sw.end_now()
	check(_cron(s, "ataque_monstros").any(func(c: Dictionary) -> bool: return str(c.texto).contains("A mando de")), "ataque a mando do vilão na crônica")
	# Salvar e reabrir: ninhos e bestiário continuam.
	s.save()
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	eq(s2.social().monsters.nests().size(), sw.monsters.nests().size(), "ninhos gravados")
	eq(s2.social().monsters.bestiary().size(), 1, "bestiário gravado")
	reg.delete_def(s.universe_id, true)


## TI-01 a TI-04: titã com nome e história; desperta (mão, vilão, regra); anda; a cidade evacua; o Estado reage; o herói enfrenta por partes.
func test_tita_desperta_anda_evacua_e_e_enfrentado() -> void:
	wipe(ROOT)
	var reg := make_registry("ti_tita")
	ForjaUUID.set_test_seed(720)
	var s := _vila(reg, "Vale do Titã", "geleira")
	var vila := str(s.regions()[0].id)
	var serra := str(s.regions()[1].id)
	s.add_region("Refúgio", "bosque")
	var p := _folk(s, vila, 8)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("titas", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	var cr := sw.hand.bury_titan(serra)
	check(bool(cr.ok), "titã criado")
	var tid := str(cr.id)
	var t: Dictionary = sw.titans.get_titan(tid)
	check(not str(t.nome).is_empty() and not str(t.epiteto).is_empty() and str(t.historia).contains(str(t.nome)), "tem nome, epíteto e história: %s" % str(t.historia))
	check(float(t.altura) >= 30.0 and float(t.altura) <= 250.0, "dezenas a centenas de metros (%d m)" % int(t.altura))
	var def := reg.get_def(str(t.def_id))
	eq(reg.origem_de(str(t.def_id)), "gerado", "a ficha do titã é GERADA (você pode promover)")
	check((def.tita.partes as Array).size() >= 4 and (def.tita.partes as Array).any(func(x: Dictionary) -> bool: return bool(x.fraco)), "tem partes e pontos fracos")
	check((def.tita.fases as Array).size() >= 2, "tem fases")
	check(s.threads().derive().any(func(f: Dictionary) -> bool: return str(f.tipo) == "tita_dorme"), "titã adormecido é um fio")
	# Regra "nunca": um ano e nada acorda.
	s.advance(24.0 * 200.0, 7201)
	eq(str(sw.titans.get_titan(tid).estado), "dormindo", "com a regra 'nunca' ele não acorda sozinho")
	# Herói forte e corajoso na vila.
	sw.begin_now()
	var h := str(p[0])
	sw.d.idade[h] = 30.0
	s.instances()[h].def = (s.instances()[h].def as Dictionary).duplicate(true)
	s.instances()[h].def.tags = ["heroi"]
	s.instances()[h].def.personalidade = {"agressividade": 0.6, "cautela": 0.0, "paciencia": 0.5}
	for k in p.size():
		sw.d.idade[p[k]] = 25.0 + k
	sw.d.idade[p[7]] = 8.0
	sw.end_now()
	# Você desperta.
	var aw := sw.hand.awaken_titan(tid)
	check(bool(aw.ok), "despertou pela mão")
	eq(_cron(s, "tita_desperta").size(), 1, "o despertar entra na crônica")
	var heads := Headlines.since(s, s.now() - 86400.0 * 3.0)
	check(heads.any(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "tita_desperta" or str(x.get("texto", "")).contains(str(t.nome))), "e nas manchetes (%d)" % heads.size())
	check(bool(sw.titans.get_titan(tid).andando), "ele se põe a caminho da cidade")
	eq(str(sw.titans.get_titan(tid).destino), vila, "rumo ao lugar com gente")
	check(not bool(sw.hand.awaken_titan(tid).ok), "já desperto: não desperta de novo")
	# A cidade evacua antes de ele chegar; a criança vai junto; o herói fica.
	var ev := _cron(s, "evacuacao")
	check(not ev.is_empty(), "a cidade foi evacuada: %s" % (str(ev[0].texto) if not ev.is_empty() else "—"))
	check(str(s.instances()[p[7]].regiao) != vila, "a criança saiu da cidade")
	eq(str(s.instances()[h].regiao), vila, "o herói ficou")
	check(s.threads().derive().any(func(f: Dictionary) -> bool: return str(f.tipo) == "tita" and str(f.lugar) == vila), "o titã a caminho é um fio com urgência")
	# Chega, destrói, o herói enfrenta por partes.
	sw.begin_now()
	sw._str[h] = sw.titans.strength(sw.titans.get_titan(tid)) * 0.8
	sw.end_now()
	var st0 := sw.strength(h)
	for q in 30:
		s.advance(24.0, 7300 + q)
		sw._str[h] = st0
		if str(sw.titans.get_titan(tid).estado) != "desperto" or not (sw.titans.get_titan(tid).enfrentou as Array).is_empty():
			break
	var t2: Dictionary = sw.titans.get_titan(tid)
	check(_cron(s, "tita").any(func(c: Dictionary) -> bool: return str(c.texto).contains("chegou a Vila do Vale")), "andou até a cidade")
	check(h in t2.enfrentou, "o herói decidiu enfrentar")
	var broken := (t2.partes as Dictionary).values().filter(func(x: float) -> bool: return x <= 0.0).size()
	check(broken >= 1 and float(t2.vida) < 1.0, "quebrou ao menos uma parte (%d) e tirou vida (%.2f)" % [broken, float(t2.vida)])
	check(not sw.deeds(h).filter(func(f: Dictionary) -> bool: return str(f.tipo) == "enfrentou_tita").is_empty(), "o feito está na biografia do herói")
	for c in _cron(s, "tita") + _cron(s, "evacuacao") + _cron(s, "tita_desperta"):
		check(not str(c.texto).contains("{") and not str(c.texto).contains("%s"), "sem marcador sobrando: %s" % str(c.texto))
	# Luta por partes até cair: ponto fraco dói mais.
	sw.begin_now()
	var t3: Dictionary = sw.titans.get_titan(tid)
	if str(t3.estado) == "desperto":
		t3.vida = 0.05
		sw._str[h] = sw.titans.strength(t3) * 3.0
		if not sw._alive_set.has(h):
			h = str(p[1])
			sw._str[h] = sw.titans.strength(t3) * 3.0
		t3.regiao = str(sw._region_of.get(h, vila))
		t3.andando = false
		var rf := sw.titans.face(t3, h)
		check(bool(rf.caiu), "com a vida no fim, o golpe derruba")
	sw.end_now()
	eq(str(sw.titans.get_titan(tid).estado), "derrubado", "titã derrubado")
	check(not _cron(s, "tita_caiu").is_empty(), "a queda entra na crônica")
	check(sw.titles(h).any(func(x: String) -> bool: return x.contains(str(t.nome))), "quem derrubou ganha o título")
	# Passado o perigo, os moradores voltam.
	check(str(s.instances()[p[7]].regiao) == vila or str(s.instances()[p[7]].get("estado", "")) == "morto", "a criança voltou para casa")
	# Estado reage: com um exército no território, ele fere o titã ao chegar.
	var c2 := sw.hand.bury_titan(vila, {"nome": "Segundo"})
	var orgs := s.organizations()
	var out := []
	orgs.found(s.state.data, {"tipo": "exercito", "territorio": "reg:" + vila, "nome": "Guarda do Vale", "fundador": str(p[2])}, s.now(), ProcRng.new(5), out)
	sw.hand.awaken_titan(str(c2.id))
	s.advance(24.0 * 2.0, 7400)
	check(_cron(s, "tita").any(func(c: Dictionary) -> bool: return str(c.texto).contains("Guarda do Vale")), "as forças do lugar enfrentaram o titã")
	check(float(sw.titans.get_titan(str(c2.id)).vida) < 1.0 or str(sw.titans.get_titan(str(c2.id)).estado) != "desperto", "e o feriram")
	# Regra do universo: "frequente" acorda um sozinho; vilão também pode.
	sw.begin_now()
	sw.titans.get_titan(str(c2.id)).estado = "derrubado"
	sw.end_now()
	sw.set_rule("titas", "frequente")
	var c3 := sw.hand.bury_titan(serra, {"nome": "Terceiro"})
	for q in 40:
		s.advance(24.0 * 30.0, 7500 + q)
		if str(sw.titans.get_titan(str(c3.id)).estado) != "dormindo":
			break
	check(str(sw.titans.get_titan(str(c3.id)).estado) != "dormindo", "pela regra do universo o titã acordou sozinho")
	check(_cron(s, "tita_desperta").any(func(c: Dictionary) -> bool: return str(c.texto).contains("Terceiro")), "com manchete")
	sw.set_rule("titas", "nunca")
	sw.begin_now()
	sw.titans.get_titan(str(c3.id)).estado = "derrubado"
	var c4 := sw.titans.create(vila, {"nome": "Quarto"})
	var vil := ""
	for x in p:
		if sw._alive_set.has(str(x)) and sw.can_fight(str(x)) and str(sw._region_of.get(str(x), "")) == vila:
			vil = str(x)
	if vil.is_empty():
		vil = str(s.add_instance("base:entidade.habitante", vila))
		sw._refresh()
		sw.d.idade[vil] = 30.0
	sw.d.surgidos[vil] = {"papel": "vilao", "dia": sw._dia}
	sw.d.tracos[vil] = {"ambicao": 1.0}
	sw._tr_cache = {}
	var guard := 0
	while str(sw.titans.get_titan(str(c4.id)).estado) == "dormindo" and guard < 400:
		sw.titans._villains(7)
		guard += 1
	sw.end_now()
	eq(str(sw.titans.get_titan(str(c4.id)).get("por", "")), vil, "um vilão despertou o titã")
	check(_cron(s, "tita_desperta").any(func(c: Dictionary) -> bool: return str(c.texto).contains("Quarto") and str(c.texto).contains(sw.nome(vil))), "a crônica diz quem acordou")
	s.save()
	var s2 := UniverseSession.open(reg, s.universe_id, ROOT)
	eq(s2.social().titans.all().size(), 4, "titãs gravados")
	reg.delete_def(s.universe_id, true)


# ------------------------------------------------------------------ de corpo inteiro

## Conferência final (0.9.15), achado N4: herói de OUTRA cidade que vai enfrentar o titã volta para casa
## quando o titã parte ou cai (antes ficava lá para sempre e perdia o grupo de casa).
func test_revisao_heroi_de_fora_volta_para_casa_depois_do_tita() -> void:
	wipe(ROOT)
	var reg := make_registry("ti_volta")
	ForjaUUID.set_test_seed(721)
	var s := _vila(reg, "Vale da Volta", "geleira")
	var vila := str(s.regions()[0].id)
	var serra := str(s.regions()[1].id)
	var p := _folk(s, vila, 6)
	var fora := _folk(s, serra, 2)
	var sw := s.social()
	sw.set_rule("fios_por_regiao", 0)
	sw.set_rule("surgimento", "nunca")
	sw.set_rule("titas", "nunca")
	s.loaded_region = ""
	s.advance(1.0, 1)
	sw.begin_now()
	for k in p.size():
		sw.d.idade[p[k]] = 25.0 + k
	var h := str(fora[0])
	for x in fora:
		sw.d.idade[x] = 30.0
	s.instances()[h].def = (s.instances()[h].def as Dictionary).duplicate(true)
	s.instances()[h].def.tags = ["heroi"]
	s.instances()[h].def.personalidade = {"agressividade": 0.6, "cautela": 0.0, "paciencia": 0.5}
	var cr := sw.titans.create(vila, {"nome": "Visitado"})
	var t: Dictionary = sw.titans.get_titan(str(cr.id))
	t.estado = "desperto"
	t.regiao = vila
	t.andando = false
	# A vila foi evacuada para a serra, onde mora o herói.
	t.evacuados[vila] = {"para": serra, "quem": [str(p[0]), str(p[1])]}
	sw._relocate(str(p[0]), serra, vila)
	sw._relocate(str(p[1]), serra, vila)
	sw._str[h] = sw.titans.strength(t) * 0.2
	sw.titans._heroes_decide(t)
	check(h in t.enfrentou, "o herói da serra decidiu (enfrentar ou recuar)")
	if str(sw._region_of.get(h, "")) == vila:
		eq(str(t.get("vieram", {}).get(vila, {}).get(h, "")), serra, "foi enfrentar: fica anotado de onde veio")
	if sw._alive_set.has(h) and str(sw._region_of.get(h, "")) == vila:
		sw.titans._return_people(t, vila)
		eq(str(sw._region_of.get(h, "")), serra, "titã foi embora: o herói de fora volta para casa")
		eq(str(sw._region_of.get(str(p[0]), "")), vila, "e os evacuados voltam para a vila")
		check((t.get("vieram", {}) as Dictionary).is_empty(), "sem anotação sobrando")
	else:
		check(not sw._alive_set.has(h) or str(sw._region_of.get(h, "")) == serra, "recuou ou caiu: não ficou perdido na vila")
	check(sw._alive_set.has(h) and h in t.enfrentou and not sw.deeds(h).is_empty(), "o caso exercitado foi o de quem foi e sobreviveu (senão este teste não prova a volta)")
	sw.end_now()


func _session_planeta(reg: ContentRegistry) -> UniverseSession:
	wipe(ROOT)
	UniverseWorld.ensure_planet(U, ROOT)
	return UniverseSession.open(reg, U, ROOT)


func _enter(s: UniverseSession, reg: ContentRegistry, iid: String) -> Dictionary:
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(s.planet_dir(iid), spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, U)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	var uw := UniverseWorld.new(s, w, fr)
	var e := w.restore_entity(s.instances()[iid], true)
	e.position = Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0)
	e.controller = "jogador"
	e.memory.inst_id = iid
	uw.attach_player(e, iid)
	return {"w": w, "uw": uw, "p": e}


func _run(uw: UniverseWorld, w: SimWorld, focus: Vector3, seconds: float) -> Array:
	var out := []
	var dt := 1.0 / 30.0
	for k in int(seconds * 30.0):
		w.step(w.clock.step(dt))
		out += uw.tick(dt, focus)
	return out


## MO-02/03/04 e o fim do aceite: encarnado em alguém da espécie nova, o bando aparece de corpo inteiro,
## eu luto com o monstro, o bestiário abre e cada bicho que cai sai do ninho de verdade.
func test_ao_vivo_encarno_a_especie_nova_e_luto_com_o_monstro() -> void:
	var reg := make_registry("mo_vivo")
	ForjaUUID.set_test_seed(730)
	var s := _session_planeta(reg)
	var sp := _povo(reg)
	var pr := SocialWeb.populate(s, "varn", 4, 730, true, str(sp.id))
	check(bool(pr.ok), "gente da espécie nova em Varn")
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	var me := ""
	sw.begin_now()
	for x in pr.instancias:
		if sw.can_fight(str(x)) and sw.age(str(x)) >= 18.0:
			me = str(x)
	sw.end_now()
	check(not me.is_empty(), "há um adulto da espécie nova para encarnar")
	var nr := sw.hand.place_nest(LOBO, "varn", 4)
	var nid := str(nr.id)
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	eq(Species.id_in(p.def), str(sp.id), "o corpo que eu controlo é da espécie nova")
	near(p.props.num("resistencia") / maxf(0.01, float(p.def.propriedades.resistencia.base)), 1.0, 0.01, "com as propriedades da ficha")
	_run(uw, w, p.position, 2.5)
	var pack: Array = uw._packs.get(nid, [])
	eq(pack.size(), 4, "o bando do ninho está no mundo (4 bichos)")
	if pack.is_empty():
		return
	var lobo: EntityState = pack[0]
	eq(lobo.anatomy, "quadrupede", "com corpo de quadrúpede")
	check(w.hostile(lobo.team, p.team), "e é hostil a mim")
	check(lobo.memory.has("casa"), "ronda o ninho")
	check(not lobo.memory.has("inst_id"), "bicho de ninho não é pessoa do universo")
	# Chego perto: o bestiário abre (MO-03) e a luta acontece — ele me morde, eu bato nele.
	p.position = lobo.position + Vector3(2.0, 0.0, 0.0)
	var hp_me := p.props.num("integridade")
	var evs := _run(uw, w, p.position, 1.5)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "bestiario" and bool(e.get("novo", false))), "ver a criatura abre o bestiário")
	var best := sw.monsters.bestiary()
	check(best.size() == 1 and str(best[0].por_inst) == me, "a página diz que fui eu quem viu primeiro")
	check(uw.in_action(), "bicho hostil por perto: o tempo volta a 1:1")
	var bitten := false
	for k in 12:
		_run(uw, w, p.position, 0.5)
		if p.props.num("integridade") < hp_me:
			bitten = true
			break
	check(bitten, "o monstro me atacou com o corpo dele (%s)" % str(lobo.memory.get("ultimo_golpe", "")))
	var n_before := float(sw.monsters.nest(nid).n)
	for k in 200:
		if not lobo.is_active():
			break
		p.facing = (lobo.position - p.position).normalized()
		p.position = lobo.position - p.facing * (lobo.radius + 0.8)
		p.strike_timer = 0.0
		p.strike_combo = 0
		w.step(w.clock.step(1.0 / 30.0))
		w.combat.resolve_strike(p)
	check(not lobo.is_active(), "derrubei o monstro no braço")
	evs = _run(uw, w, p.position, 1.2)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "monstro_abatido"), "o jogo avisa que o bicho caiu")
	var caidos := pack.filter(func(x: EntityState) -> bool: return not x.is_active()).size()
	near(float(sw.monsters.nest(nid).n), n_before - float(caidos), 0.01, "o ninho perdeu de verdade cada bicho que caiu (%d)" % caidos)
	check(not sw.deeds(me).filter(func(f: Dictionary) -> bool: return str(f.tipo) == "cacou_monstros").is_empty(), "o feito entra na biografia de quem eu encarno")
	eq(int(sw.monsters.bestiary()[0].abatidos), caidos, "e o bestiário conta os abates")
	# Fome: o bando desce sobre o povoado na minha frente.
	sw.monsters.nest(nid).fome = 1.0
	sw.monsters.nest(nid).ultimo_ataque = -9999
	evs = _run(uw, w, p.position, 1.5)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "ataque_monstros"), "com fome, o bando ataca o povoado ao vivo")
	check((uw._packs[nid] as Array).any(func(e: EntityState) -> bool: return e.memory.has("rumo")), "e vai na direção das casas")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.tipo) == "ataque_monstros" and bool(c.get("ao_vivo", false))), "o ataque entra na crônica")
	# Limpo o ninho: os outros caem e o ninho acaba.
	for e in (uw._packs[nid] as Array).duplicate():
		w.combat.damage(e, 1.0e6, p, "impacto", "golpe")
	_run(uw, w, p.position, 1.5)
	check(sw.monsters.nest(nid).is_empty(), "sem bichos, o ninho acaba")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.tipo) == "monstros" and str(c.texto).contains(sw.nome(me))), "e a crônica diz quem limpou")
	# Bicho domado: aparece de corpo inteiro ligado ao dono (vínculo de invocador) e do lado dele.
	var n2 := str(sw.hand.place_nest(LOBO, "varn", 3).id)
	sw.begin_now()
	var def := Species.creature_def(reg.get_def(LOBO), 5, {"nome": "Lobo de teste", "tags": ["domado"]})
	def.id = ForjaUUID.v4()
	var cid := s.add_instance(def, "varn", Vector3(3, 0, 3), int(s.instances()[me].get("equipe", 0)), true)
	s.instances()[cid].bicho = true
	s.instances()[cid].dono = me
	sw.monsters.d.domados[cid] = {"dono": me, "especie": LOBO, "dia": s.day()}
	sw.end_now()
	uw.save_all()
	var g2 := _enter(s, reg, me)
	var uw2: UniverseWorld = g2.uw
	_run(uw2, g2.w, (g2.p as EntityState).position, 2.5)
	var pet := uw2.live_entity(cid)
	check(pet != null, "o bicho domado está no mundo")
	if pet != null:
		eq(pet.summoner_uid, (g2.p as EntityState).uid, "ligado ao dono como uma invocação")
		eq(pet.team, (g2.p as EntityState).team, "na equipe do dono")
		check(pet.memory.has("segue_uid"), "e o segue")
		check(not uw2._packs.get(n2, []).is_empty() and g2.w.hostile((uw2._packs[n2][0] as EntityState).team, pet.team), "os selvagens são hostis a ele também")
	g.w.dispose()
	g2.w.dispose()


## TI-02/TI-03: o titã desperto no lugar aparece de corpo inteiro; a luta é por partes e por fases.
func test_ao_vivo_tita_partes_pontos_fracos_e_fases() -> void:
	var reg := make_registry("ti_vivo")
	ForjaUUID.set_test_seed(740)
	var s := _session_planeta(reg)
	var me := s.add_instance("base:entidade.jhon_black", "varn")
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	var cr := sw.hand.bury_titan("varn", {"altura": 40.0, "nome": "Colosso de Teste"})
	var tid := str(cr.id)
	check(bool(sw.hand.awaken_titan(tid).ok), "titã desperto em Varn")
	var g := _enter(s, reg, me)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	var evs := _run(uw, w, p.position, 2.5)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "tita_aqui"), "o jogo avisa: o titã está aqui")
	var th := uw.titan_here()
	check(not th.is_empty(), "o titã está no mundo de corpo inteiro")
	if th.is_empty():
		return
	var e: EntityState = th.e
	near(e.height, 40.0, 0.5, "com 40 metros")
	eq(e.anatomy, "colosso", "anatomia de colosso")
	check(e.radius > 5.0, "colisão colossal (raio %.1f m)" % e.radius)
	check(w.events != null and w.events.active.any(func(i: Dictionary) -> bool: return str(i.id) == "tita:" + tid), "as fases rodam como acontecimento (o mesmo motor do chefe em fases)")
	check(uw.in_action(), "com o titã aqui o tempo é 1:1")
	var parts: Dictionary = e.memory.tita_partes
	check(parts.size() >= 4, "o corpo tem partes com vida própria")
	var def := reg.get_def(str(th.tita.def_id))
	var head := {}
	var arm := {}
	for q in def.tita.partes:
		if str(q.id) == "cabeca":
			head = q
		if str(q.id) == "braco_d":
			arm = q
	e.intent.move = Vector2.ZERO
	e.controller = "nenhum"
	var ik := w.combat.integrity_key()
	var f0 := e.props.num("forca")
	# Casca: mirar longe de qualquer parte quase não fere.
	var hp := e.props.num(ik)
	p.aim_point = e.position + Vector3(0, e.height * 0.42, 0) + e.facing.cross(Vector3.UP).normalized() * e.height * 0.02
	var d_casca := w.combat.damage(e, 1000.0, p, "energia", "poder:teste")
	# Parte comum: dano normal.
	p.aim_point = CombatResolver.titan_part_position(e, arm)
	var d_braco := w.combat.damage(e, 1000.0, p, "energia", "poder:teste")
	# Ponto fraco: o triplo.
	p.aim_point = CombatResolver.titan_part_position(e, head)
	var d_cabeca := w.combat.damage(e, 1000.0, p, "energia", "poder:teste")
	check(d_casca < d_braco * 0.5, "a casca absorve (%.0f contra %.0f no braço)" % [d_casca, d_braco])
	near(d_cabeca, d_braco * 3.0, d_braco * 0.05, "ponto fraco dói o triplo (%.0f)" % d_cabeca)
	check(e.props.num(ik) < hp, "a vida do titã caiu")
	# Quebrar a parte: ele cambaleia, a parte quebrada passa para os dados do universo.
	var guard := 0
	while float(parts.cabeca) > 0.0 and guard < 400:
		w.combat.damage(e, 3000.0, p, "energia", "poder:teste")
		guard += 1
	near(float(parts.cabeca), 0.0, 0.001, "a cabeça quebrou")
	check(e.stagger > 0.5, "o titã cambaleia")
	evs = _run(uw, w, p.position, 1.5)
	check(evs.any(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "tita_parte" and str(x.get("parte", "")) == "cabeca"), "o jogo avisa a parte quebrada")
	var t: Dictionary = sw.titans.get_titan(tid)
	near(float(t.partes.cabeca), 0.0, 0.001, "a parte quebrada fica gravada no universo")
	check(float(t.vida) < 1.0 and me in t.enfrentou, "a vida dele no universo caiu e eu constei como quem enfrentou (%.2f)" % float(t.vida))
	# Fases: abaixo de 66% e de 33% ele fica mais forte.
	p.aim_point = CombatResolver.titan_part_position(e, arm)
	guard = 0
	while e.props.num(ik) / e.props.max_value(ik) > 0.6 and guard < 2000:
		w.combat.damage(e, 2000.0, p, "energia", "poder:teste")
		guard += 1
	_run(uw, w, p.position, 1.0)
	check(e.props.num("forca") > f0 * 1.2, "na segunda fase a força sobe (%.0f → %.0f)" % [f0, e.props.num("forca")])
	# Cai: o universo registra quem derrubou.
	guard = 0
	while e.is_active() and guard < 5000:
		w.combat.damage(e, 5000.0, p, "energia", "poder:teste")
		guard += 1
	check(not e.is_active(), "o titã caiu")
	evs = _run(uw, w, p.position, 1.5)
	check(evs.any(func(x: Dictionary) -> bool: return str(x.get("tipo", "")) == "tita_caiu"), "o jogo avisa a queda")
	eq(str(sw.titans.get_titan(tid).estado), "derrubado", "no universo ele está derrubado")
	eq(str(sw.titans.get_titan(tid).caiu.por), me, "por quem eu encarno")
	check((s.state.data.cronologia as Array).any(func(c: Dictionary) -> bool: return str(c.tipo) == "tita_caiu" and str(c.texto).contains(sw.nome(me))), "e a crônica conta")
	check(uw.titan_here().is_empty(), "não há mais titã de pé aqui")
	# Um titã que anda pelo povoado derruba o que está no caminho (o estrago é o de sempre: explosão).
	var c2 := sw.hand.bury_titan("varn", {"altura": 35.0, "nome": "Segundo de Teste"})
	sw.hand.awaken_titan(str(c2.id))
	var boom := [0]
	w.bus.fx.connect(func(kind: String, _pos: Vector3, _sc: float, _c: Color, extra: Dictionary) -> void:
		if kind == "explosao" and bool(extra.get("sem_dano", false)):
			boom[0] += 1)
	_run(uw, w, p.position, 8.0)
	check(not uw.titan_here().is_empty(), "o segundo titã também aparece")
	check(boom[0] >= 1, "andando pelo povoado ele causa estrago nas construções (%d)" % boom[0])
	g.w.dispose()


## Critério de aceite da Etapa 7. O que a Forja de Espécies faz com os botões ("+ Povo", "+ Monstro",
## Salvar, "Fundar povoado desta espécie", "Pôr um ninho aqui") é feito aqui pelas mesmas chamadas.
## Montagem declarada: o titã é posto para dormir e despertado pela mão (TI-04) no dia 30, e há um
## herói na vila humana; a regra de titãs fica em "nunca" para o ano ter um só despertar.
func test_aceite_etapa7_povo_novo_monstro_tita_e_luta() -> void:
	wipe(ROOT)
	var reg := make_registry("aceite7")
	ForjaUUID.set_test_seed(777)
	var r0 := UniverseSession.create_empty(reg, "Terra das Espécies", U, "Vila do Vale", "cidade")
	var uid := str(r0.id)
	var pl := UniverseWorld.ensure_planet(uid, ROOT)
	check(bool(pl.ok), "o universo tem planeta (%s)" % str(pl.get("erro", "")))
	var s := UniverseSession.open(reg, uid, ROOT)
	s.add_region("Serra Fria", "geleira")
	var vila := str(s.regions()[0].id)
	var serra := str(s.regions()[1].id)
	# --- Forja de Espécies: um povo não humano e um monstro quadrúpede, sem JSON.
	var povo := Species.blank("Pedrense", "civilizada", "humanoide")
	povo.plural = "pedrenses"
	povo.tamanho = {"altura": [2.0, 2.3], "largura": 1.3}
	povo.cores = {"pele": ["#7a8a9a"], "detalhe": ["#d8d4c8"], "olhos": ["#3ad8ff"]}
	povo.cultura = {"nomes": {"inicio": ["Gru", "Bol", "Tar"], "meio": ["mo", "da"], "fim": ["rok", "dum"]}, "arquitetura": "pedra", "valores": ["paciência"]}
	var rp := reg.save_def(povo)
	check(bool(rp.ok), "espécie civilizada não humana salva")
	var fera := Species.blank("Javali-de-ferro", "fera", "quadrupede")
	fera.plural = "javalis-de-ferro"
	fera.habitat = ["bosque"]
	var rf := reg.save_def(fera)
	check(bool(rf.ok), "monstro quadrúpede salvo")
	eq(str(rf.def.anatomia), "quadrupede", "o monstro é quadrúpede")
	check(str(rp.def.id) != Species.HUMANO and Species.civilized(rp.def), "o povo é civilizado e não é humano")
	var sw := s.social()
	sw.set_rule("titas", "nunca")
	# --- pôr os dois no universo.
	SocialWeb.populate(s, vila, 10, 777)
	var heroi := s.add_instance("base:entidade.cometa", vila, Vector3(6, 0, 0))
	var ft := sw.hand.found_town(str(rp.def.id), "Forte de Grumorok", "bosque", 12, 778)
	check(bool(ft.ok), "povoado da espécie fundado (%s)" % str(ft.get("erro", "")))
	var forte := str(ft.regiao)
	var nr := sw.hand.place_nest(str(rf.def.id), forte)
	check(bool(nr.ok), "ninho do monstro posto perto do povoado")
	var bt := sw.hand.bury_titan(serra)
	var tid := str(bt.id)
	s.loaded_region = ""
	s.advance(24.0 * 30.0, 7770)
	check(bool(sw.hand.awaken_titan(tid).ok), "o titã desperta (pela mão, no dia 30)")
	for m in 11:
		s.advance(24.0 * 30.5, 7771 + m)
	var cron: Array = s.state.data.cronologia
	# --- uma cidade da espécie nova.
	var vivos := int(s.species_in(forte).get(str(rp.def.id), 0))
	check(vivos >= 6, "depois de 1 ano há uma cidade da espécie nova (%d pedrenses em Forte de Grumorok)" % vivos)
	eq(s.region_species(forte), str(rp.def.id), "o lugar é dela (arquitetura e cultura seguem a espécie)")
	eq(str(Species.rules().arquiteturas[str(rp.def.cultura.arquitetura)].rotulo), "Pedra pesada", "construções da cultura da espécie")
	# --- um ninho de monstros que atacou uma vila.
	var atk := cron.filter(func(c: Dictionary) -> bool: return str(c.tipo) == "ataque_monstros")
	check(not atk.is_empty(), "o ninho atacou o povoado (%d vez(es))" % atk.size())
	if not atk.is_empty():
		check(str(atk[0].texto).to_lower().contains("javalis-de-ferro") and str(atk[0].texto).contains("Forte de Grumorok"), "a crônica conta: %s" % str(atk[0].texto))
	check(sw.monsters.bestiary().any(func(b: Dictionary) -> bool: return str(b.especie) == str(rf.def.id)), "o monstro novo entrou no bestiário por quem o viu")
	# --- um titã que despertou, andou até uma cidade e foi enfrentado.
	var t: Dictionary = sw.titans.get_titan(tid)
	check(cron.any(func(c: Dictionary) -> bool: return str(c.tipo) == "tita_desperta"), "o titã despertou (manchete)")
	check(cron.any(func(c: Dictionary) -> bool: return str(c.tipo) == "tita" and str(c.texto).contains("chegou a")), "andou até uma cidade")
	check(cron.any(func(c: Dictionary) -> bool: return str(c.tipo) == "evacuacao"), "a cidade evacuou")
	check(not (t.enfrentou as Array).is_empty(), "e foi enfrentado (%s; vida %.0f%%, estado %s)" % [", ".join(PackedStringArray((t.enfrentou as Array).map(func(x: String) -> String: return sw.nome(x)))), float(t.vida) * 100.0, str(t.estado)])
	check(cron.any(func(c: Dictionary) -> bool: return str(c.tipo) in ["tita", "tita_caiu"] and (str(c.texto).contains("enfrent") or str(c.texto).contains("derrubou") or str(c.texto).contains("acertou"))), "a crônica conta o enfrentamento")
	for c in cron:
		if str(c.tipo) in ["ataque_monstros", "monstros", "ninho", "tita", "tita_desperta", "tita_caiu", "evacuacao", "domou", "bestiario"]:
			check(not str(c.texto).contains("{") and not str(c.texto).contains("%s") and not str(c.texto).contains("%d"), "sem marcador sobrando: %s" % str(c.texto))
	# Ninguém morto continua em lugar nenhum; criança nunca foi vítima.
	for iid in s.instances():
		var rec: Dictionary = s.instances()[iid]
		if str(rec.get("estado", "")) == "morto":
			eq(str(rec.get("regiao", "")), "", "morto não mora em lugar nenhum")
			check(sw.age(str(iid)) >= 16.0 or str(rec.get("morte", {}).get("motivo", "")) == "velhice", "criança não morre por monstro nem titã")
	# Manchetes mostram.
	var heads := Headlines.since(s, 0.0)
	check(heads.any(func(h: Dictionary) -> bool: return str(h.get("tipo", "")) in ["tita_desperta", "tita", "tita_caiu", "ataque_monstros", "evacuacao"]), "está nas manchetes")
	eq(s.save(), OK, "o universo salva")
	# --- encarno alguém da espécie nova e luto com o monstro.
	if sw.monsters.in_region(forte).is_empty():
		sw.hand.place_nest(str(rf.def.id), forte, 3)      # o primeiro bando foi extinto no ano: outro se instala
	var me := ""
	sw.begin_now()
	for x in s.instances_in(forte):
		if Species.id_in(s.instances()[x].get("def", {})) == str(rp.def.id) and sw.adult(str(x)) and sw.age(str(x)) < 60.0:
			me = str(x)
	sw.end_now()
	check(not me.is_empty(), "há um adulto da espécie nova para encarnar")
	if me.is_empty():
		return
	s.set_player(me)
	s.save()
	var s2 := UniverseSession.open(reg, uid, ROOT)
	var g := _enter_u(s2, reg, me, uid)
	var uw: UniverseWorld = g.uw
	var w: SimWorld = g.w
	var p: EntityState = g.p
	eq(Species.id_in(p.def), str(rp.def.id), "estou no corpo de alguém da espécie nova")
	_run(uw, w, p.position, 2.5)
	var nid := str(s2.social().monsters.in_region(forte)[0].id)
	var pack: Array = uw._packs.get(nid, [])
	check(not pack.is_empty(), "o bando do monstro novo está no mundo (%d)" % pack.size())
	if pack.is_empty():
		return
	var bicho: EntityState = pack[0]
	eq(bicho.anatomy, "quadrupede", "o monstro tem corpo de quadrúpede")
	eq(Species.id_in(bicho.def), str(rf.def.id), "e é da espécie que eu criei")
	p.position = bicho.position + Vector3(2.0, 0.0, 0.0)
	var hp := p.props.num("integridade")
	var hit_me := false
	for k in 16:
		_run(uw, w, p.position, 0.5)
		if p.props.num("integridade") < hp:
			hit_me = true
			break
	check(hit_me, "o monstro me ataca (%s)" % str(bicho.memory.get("ultimo_golpe", "")))
	var hp_b := bicho.props.num("integridade")
	for k in 300:
		if not bicho.is_active():
			break
		p.facing = (bicho.position - p.position).normalized()
		p.position = bicho.position - p.facing * (bicho.radius + 0.8)
		p.strike_timer = 0.0
		p.strike_combo = 0
		w.step(w.clock.step(1.0 / 30.0))
		w.combat.resolve_strike(p)
	check(bicho.props.num("integridade") < hp_b, "eu firo o monstro")
	check(not bicho.is_active(), "e o derrubo")
	var evs := _run(uw, w, p.position, 1.2)
	check(evs.any(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == "monstro_abatido"), "o universo registra a luta")
	check(not s2.social().deeds(me).filter(func(f: Dictionary) -> bool: return str(f.tipo) == "cacou_monstros").is_empty(), "e ela entra na biografia de quem eu encarno")
	w.dispose()
	reg.delete_def(uid, true)


func _enter_u(s: UniverseSession, reg: ContentRegistry, iid: String, uid: String) -> Dictionary:
	var spec := s.planet.planet.spec
	var fr := LocalFrame.at_global(spec, PlanetMath.scale(s.planet_dir(iid), spec.radius()))
	var g := PlanetGround.new(s.planet.planet, fr)
	var w := SimWorld.new(reg, uid)
	w.arena_radius = 1.0e9
	w.set_terrain(g, Vector2.ZERO)
	var uw := UniverseWorld.new(s, w, fr)
	var e := w.restore_entity(s.instances()[iid], true)
	e.position = Vector3(0, g.surface_at(0.0, 0.0) + 0.2, 0)
	e.controller = "jogador"
	e.memory.inst_id = iid
	uw.attach_player(e, iid)
	return {"w": w, "uw": uw, "p": e}
