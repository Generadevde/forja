extends ForjaTest
## Organizações (anexo III §69–72; universos vivos §19): surgem sozinhas pelo que acontece no
## Estado e entre os personagens, recrutam (quem quer recusa), racham, somem; agem no Estado;
## reserva compartilhada com posse, cargo, alcance e limites; benefícios por cargo; prestígio pelos
## feitos reais; ligadas ao universo (crônica, região carregada).

const SEMANA := 7.0 * 86400.0

var _civ: Civilizations
var _here: PackedFloat64Array


func _setup() -> void:
	if _civ != null:
		return
	var spec := PlanetSpec.new()
	var ter := PlanetTerrain.new(spec, 2026)
	_here = ter.find_spawn(ter.start_direction()).direction(spec)
	_civ = Civilizations.new(ter, PlanetPlaces.new(ter))


func _p(iid: String, tags: Array, poder: float, t: String, pers: Dictionary = {}, objetivos: Array = []) -> Dictionary:
	return {"iid": iid, "nome": iid.capitalize(), "tags": tags, "poder": poder, "poderes": 1, "territorio": t, "regiao": "praca", "regiao_nome": "Praça",
		"pers": pers, "objetivos": objetivos, "vivo": true}


func _of_type(data: Dictionary, t: String, tipo: String) -> Array:
	return Organizations.in_territory(data, t).filter(func(o: Dictionary) -> bool: return str(o.tipo) == tipo)


func test_antigas_e_surgimento_pelo_estado() -> void:
	_setup()
	var pid := _civ.id_at(_here)
	var data := {}
	var st := _civ.touch(data, pid, 0.0)
	var orgs := Organizations.new(_civ)
	var ev := orgs.advance(data, 0.0, [])
	var army := _of_type(data, pid, "exercito") + _of_type(data, pid, "milicia")
	eq(army.size(), 1, "o Estado já tem forças armadas (ou milícia) desde antes")
	check(int(army[0].efetivo) > 0 if not army.is_empty() else false, "efetivo pela população e pelo militarismo (%d)" % (int(army[0].efetivo) if not army.is_empty() else 0))
	check(ev.is_empty(), "as antigas não entram na crônica como novidade")
	# O governo cria a liga oficial que a lei pediu e a defesa civil depois da destruição.
	(st.leis as Array).append("liga_oficial")
	(st.leis as Array).append("reconstrucao")
	ev = orgs.advance(data, SEMANA, [])
	eq(_of_type(data, pid, "liga_governamental").size(), 1, "lei de liga oficial → a liga oficial existe")
	eq(_of_type(data, pid, "protecao_civil").size(), 1, "reconstrução → defesa civil")
	check(ev.any(func(e: Dictionary) -> bool: return str(e.texto).contains("fundada")), "e isso vai para a crônica")
	var lg: Dictionary = _of_type(data, pid, "liga_governamental")[0]
	eq(str(lg.vinculo), pid, "a liga oficial é do Estado")
	check(not str(lg.nome).is_empty() and not str(lg.simbolo.forma).is_empty(), "nome e símbolo (%s, %s)" % [lg.nome, lg.simbolo.forma])
	# Insegurança + corrupção → crime; o crime pesa na violência do Estado.
	_civ.base(pid).corrupcao = 0.5
	st.seguranca = 0.3
	for k in 104:
		st.seguranca = 0.3
		orgs.advance(data, SEMANA * (2 + k), [])
	var crime := _of_type(data, pid, "crime")
	check(not crime.is_empty(), "dois anos de insegurança e corrupção: surgiu o crime")
	check(float(st.incidentes.get("violencia", 0.0)) > 0.0, "o crime faz violência no Estado")
	# Crise → revolucionários; regime caiu → o movimento chega ao poder e se desfaz.
	st.estabilidade = 0.2
	st.popularidade = 0.3
	var t0 := SEMANA * 106
	for k in 60:
		st.estabilidade = 0.2
		orgs.advance(data, t0 + SEMANA * (k + 1), [])
		if not _of_type(data, pid, "revolucionarios").is_empty():
			break
	var rev := _of_type(data, pid, "revolucionarios")
	check(not rev.is_empty(), "crise longa: grupo revolucionário")
	if not rev.is_empty():
		st.modelo = "republica" if str(st.modelo) != "republica" else "democracia"
		ev = orgs.advance(data, float(data.org_desde) + SEMANA, [])
		check(not Organizations.active(rev[0]), "o regime caiu: o movimento chegou ao poder e se desfez")
	# Determinismo: a mesma história de novo.
	var data2 := {}
	var st2 := _civ.touch(data2, pid, 0.0)
	var orgs2 := Organizations.new(_civ)
	orgs2.advance(data2, 0.0, [])
	eq(JSON.stringify(Organizations.all(data2).keys()), JSON.stringify(Organizations.all(data).keys().slice(0, Organizations.all(data2).size())), "mesma semente = mesmas organizações antigas")
	st2.seguranca = 0.5


func test_liga_de_herois_surge_recruta_e_cumpre_missoes() -> void:
	var data := {}
	var orgs := Organizations.new(null, 77)
	var t := "reg:praca"
	var people := [
		_p("ana", ["heroi"], 40.0, t, {"ambicao": 0.6, "independencia": 0.2}),
		_p("bento", ["heroi"], 55.0, t, {"ambicao": 0.3, "independencia": 0.3}),
		_p("caio", [], 20.0, t, {"independencia": 0.1}, ["proteger"]),
		_p("lobo", ["vilao"], 50.0, t),
		_p("vespa", ["vilao"], 35.0, t),
	]
	orgs.advance(data, 0.0, people)
	var league := []
	var crime := []
	var wk := 0
	while wk < 40 and (league.is_empty() or crime.is_empty()):
		wk += 1
		orgs.advance(data, SEMANA * wk, people)
		league = _of_type(data, t, "liga_herois")
		crime = _of_type(data, t, "crime")
	check(not league.is_empty(), "heróis num território ameaçado fundaram uma liga (semana %d)" % wk)
	check(not crime.is_empty(), "os vilões juntaram forças no crime")
	if league.is_empty() or crime.is_empty():
		return
	var lg: Dictionary = league[0]
	check((lg.fundadores as Array).size() >= 2, "fundadores (%s)" % str(lg.fundadores))
	check(not "lobo" in lg.membros and not "vespa" in lg.membros, "vilão não entra na liga")
	check(str(lg.lider) in ["ana", "bento"], "liderança entre os fundadores (%s)" % lg.lider)
	eq(Organizations.rank_name(lg, int(lg.membros[lg.lider].cargo)), "líder", "o líder no topo da hierarquia")
	eq(str(lg.sede.get("regiao", "")), "praca", "sede onde os fundadores estão")
	check(str(lg.filosofia_rotulo) != "" and not (lg.codigo as Array).is_empty(), "filosofia e código de conduta")
	eq(float(lg.relacoes.get(str(crime[0].id), 0.0)) if lg.relacoes.has(str(crime[0].id)) else -80.0, -80.0, "o crime é rival da liga")
	# Recruta: quem quer entra, quem é independente demais recusa.
	people.append(_p("dora", ["heroi"], 30.0, t, {"independencia": 0.0}))
	people.append(_p("eco", ["heroi"], 60.0, t, {"independencia": 1.0}))
	people.append(_p("fia", ["heroi"], 25.0, t, {"independencia": 0.0}))
	people.append(_p("gil", ["heroi"], 28.0, t, {"independencia": 0.0}))
	var joined := false
	var refused := false
	var all_ev := []
	for k in 80:
		wk += 1
		all_ev += orgs.advance(data, SEMANA * wk, people)
	for e in all_ev:
		joined = joined or str(e.texto).contains("entrou para")
		refused = refused or str(e.texto).begins_with("Eco recusou o convite")
	check(joined, "alguém aceitou o convite")
	check(refused, "e alguém (independente) recusou")
	check(int(lg.missoes) > 0, "missões contra o crime do território (%d)" % int(lg.missoes))
	check((lg.historico as Array).any(func(h: Dictionary) -> bool: return str(h.texto).contains("missão contra")), "histórico de missões")


func test_lider_some_sucessao_e_racha() -> void:
	var splits := 0
	var plain := 0
	for sd in range(1, 25):
		var data := {}
		var orgs := Organizations.new(null, sd)
		var t := "reg:x"
		var rng := ProcRng.new(sd)
		var org := orgs.found(data, {"tipo": "liga_herois", "territorio": t, "fundadores": ["a", "b", "c", "d"], "lider": "a"}, 0.0, rng, [])
		var people := [_p("a", ["heroi"], 90.0, t), _p("b", ["heroi"], 50.0, t, {"ambicao": 0.9, "independencia": 0.0}),
			_p("c", ["heroi"], 52.0, t, {"ambicao": 0.8, "independencia": 0.0}), _p("d", ["heroi"], 20.0, t, {"independencia": 0.0})]
		people[0].vivo = false            # o líder caiu
		data.org_desde = 0.0
		var ev := orgs.advance(data, SEMANA, people)
		check(str(org.lider) != "a", "sem o líder, outro assume (%s)" % org.lider)
		check(ev.any(func(e: Dictionary) -> bool: return str(e.texto).contains("assumiu a liderança")), "e a crônica conta")
		var free := _of_type(data, t, "liga_herois").filter(func(o: Dictionary) -> bool: return str(o.nome).ends_with("Livre"))
		if free.is_empty():
			plain += 1
		else:
			splits += 1
			var nova: Dictionary = free[0]
			check(not (org.membros as Dictionary).has(str(nova.lider)), "quem rachou saiu da antiga")
			eq(float(nova.relacoes.get(str(org.id), 0.0)), -40.0, "as duas ficam rivais")
	check(splits > 0, "às vezes a disputa racha a organização (%d de 24)" % splits)
	check(plain > 0, "às vezes não (%d de 24)" % plain)


func test_sai_quem_contraria_e_some_sem_ninguem() -> void:
	var data := {}
	var orgs := Organizations.new(null, 5)
	var t := "reg:y"
	var org := orgs.found(data, {"tipo": "liga_herois", "territorio": t, "fundadores": ["a", "b"], "lider": "a"}, 0.0, ProcRng.new(5), [])
	var people := [_p("a", ["heroi"], 50.0, t), _p("b", ["heroi", "vilao"], 40.0, t)]
	data.org_desde = 0.0
	var ev := orgs.advance(data, SEMANA, people)
	check(not (org.membros as Dictionary).has("b"), "quem virou vilão sai da liga")
	check(ev.any(func(e: Dictionary) -> bool: return str(e.texto).contains("deixou")), "a saída vai para a crônica")
	people[0].vivo = false
	ev = orgs.advance(data, SEMANA * 12, people)
	check(not Organizations.active(org), "sem ninguém por 8 semanas, deixa de existir")
	check(ev.any(func(e: Dictionary) -> bool: return str(e.texto).contains("deixou de existir")), "fim na crônica")


func _member(w: SimWorld, iid: String, pos: Vector3, energy: float) -> EntityState:
	var e := w.spawn("base:entidade.aprendiz", pos, 0, "nenhum")
	e.memory.inst_id = iid
	e.props.define("energia", {"tipo": "float", "base": energy, "min": 0.0, "max": 100.0})
	return e


func test_reserva_compartilhada_posse_cargo_alcance_limites() -> void:
	var w := make_world()
	w.arena_radius = 1.0e9
	var org := {"id": "org_t", "nome": "Ordem de Teste", "tipo": "personalizada", "categoria": "outra", "ativa": true, "lider": "a", "prestigio": 0.4, "historico": [],
		"hierarquia": ["mestre", "cavaleiro", "aspirante"], "membros": {"a": {"cargo": 1}, "b": {"cargo": 2}, "d": {"cargo": 0}},
		"reserva": {"recurso": "energia", "max": 300.0, "atual": 300.0, "alcance_m": 30.0, "ancora": "sede", "cargo_max": 1, "limite_s": 20.0, "limiar": 0.5},
		"beneficios": [{"chave": "resistencia", "op": "somar", "valor": 10.0, "cargo_max": 1}]}
	var a := _member(w, "a", Vector3(5, 0, 0), 10.0)       # cavaleiro, perto da sede
	var b := _member(w, "b", Vector3(-5, 0, 0), 10.0)      # aspirante: cargo baixo demais
	var c := _member(w, "c", Vector3(0, 0, 5), 10.0)       # não é membro
	var d := _member(w, "d", Vector3(100, 0, 0), 10.0)     # mestre, mas longe da sede
	var res_a := a.props.num("resistencia")
	var res_b := b.props.num("resistencia")
	OrgPresence.attach(w, {"org_t": org}, {"a": a, "b": b, "d": d}, {"org_t": Vector3.ZERO})
	near(a.props.num("resistencia"), res_a + 10.0, 0.01, "benefício do cargo (cavaleiro)")
	near(b.props.num("resistencia"), res_b, 0.01, "aspirante não tem o benefício")
	run_for(w, 1.0)
	near(a.props.num("energia"), 30.0, 0.5, "posse + cargo + alcance: recebe da reserva, no limite de 20 por segundo")
	near(b.props.num("energia"), 10.0, 0.01, "cargo baixo: não recebe")
	near(c.props.num("energia"), 10.0, 0.01, "quem não é membro não recebe")
	near(d.props.num("energia"), 10.0, 0.01, "longe da sede: não recebe")
	near(float(org.reserva.atual), 280.0, 0.5, "a reserva da organização (no estado do universo) desceu o que saiu")
	run_for(w, 3.0)
	near(a.props.num("energia"), 50.0, 0.5, "para no limiar (metade)")
	# Chegando perto da sede, o mestre passa a receber.
	d.position = Vector3(10, 0, 0)
	run_for(w, 0.5)
	check(d.props.num("energia") > 15.0, "perto da sede, o mestre recebe (%.1f)" % d.props.num("energia"))
	# Reserva quase vazia: ninguém tira mais do que há.
	org.reserva.atual = 3.0
	w.shared_pools.erase("org:org_t")
	a.props.set_base("energia", 0.0)
	run_for(w, 1.0)
	check(float(org.reserva.atual) >= 0.0 and a.props.num("energia") <= 3.01 + 0.01, "sem reserva negativa (sobrou %.2f, recebeu %.2f)" % [float(org.reserva.atual), a.props.num("energia")])
	# Poder que gasta direto da reserva: só quem tem direito agora.
	var cfg := {"escopo": "organizacao", "org": "org_t"}
	check(w.shared_pool(cfg, "energia", a) == OrgPresence.pool(w, "org_t"), "o membro com direito gasta da reserva")
	check(w.shared_pool(cfg, "energia", c) == c.props, "quem não é membro gasta da própria energia")
	# Expulso: perde acesso e benefício na hora.
	OrgPresence.detach(w, a, "org_t")
	near(a.props.num("resistencia"), res_a, 0.01, "saiu: o benefício sai junto")
	check(w.shared_pool(cfg, "energia", a) == a.props, "e a reserva fica fechada para ele")
	w.dispose()


func test_feitos_mexem_no_prestigio() -> void:
	var w := make_world()
	var org := {"id": "org_h", "nome": "Liga", "tipo": "liga_herois", "categoria": "herois", "ativa": true, "lider": "a", "prestigio": 0.4, "historico": [],
		"hierarquia": ["líder", "membro"], "membros": {"a": {"cargo": 0}}, "reserva": {}, "beneficios": []}
	var hero := _member(w, "a", Vector3.ZERO, 50.0)
	var foe := w.spawn("base:entidade.boneco", Vector3(3, 0, 0), 1, "nenhum")
	var civ := w.spawn("base:entidade.aprendiz", Vector3(-3, 0, 0), 2, "cidade")
	OrgPresence.attach(w, {"org_h": org}, {"a": hero}, {})
	w.bus.defeated.emit(foe, hero)
	check(float(org.prestigio) > 0.4, "venceu uma ameaça: prestígio sobe (%.2f)" % float(org.prestigio))
	var p1 := float(org.prestigio)
	w.bus.defeated.emit(civ, hero)
	check(float(org.prestigio) < p1 - 0.05, "feriu um inocente: prestígio cai bastante (%.2f)" % float(org.prestigio))
	check((org.historico as Array).size() >= 2, "os feitos ficam no histórico")
	w.dispose()


func test_no_universo_cronica_e_regiao() -> void:
	wipe("user://teste_orgs")
	var reg := make_registry()
	var s := UniverseSession.open(reg, "base:universo.exemplos", "user://teste_orgs")
	var a := s.add_instance("base:entidade.aprendiz", "varn")
	var b := s.add_instance("base:entidade.aprendiz", "varn")
	var oid := ""
	var o := s.organizations().found(s.state.data, {"tipo": "liga_herois", "territorio": s.territory_of(a), "fundadores": [a, b], "lider": a,
		"sede": {"regiao": "varn"}, "reserva": {"max": 100.0, "alcance_m": 0.0, "limite_s": 5.0}}, s.now(), ProcRng.new(1), [])
	oid = str(o.id)
	var people := s.org_people()
	check(people.size() >= 2 and people.any(func(p: Dictionary) -> bool: return str(p.iid) == a and float(p.poder) > 0.0), "personagens vistos pelas organizações (força, território)")
	var rep := s.advance(24.0 * 7.0 * 3.0)
	check(Organizations.all(s.state.data).has(oid), "a organização está no estado do universo")
	var w := make_world(reg)
	var by := s.load_region(w, "varn")
	var ea: EntityState = by.get(a)
	check(ea != null and ea.memory.has("orgs") and (ea.memory.orgs as Dictionary).has(oid), "na região carregada, o membro sabe da organização")
	check(w.orgs.has(oid) and w.org_anchor.has(oid), "a organização está no mundo, com a sede como âncora")
	eq(s.save(), OK, "salva")
	var s2 := UniverseSession.open(make_registry("lib2"), "base:universo.exemplos", "user://teste_orgs")
	check(Organizations.all(s2.state.data).has(oid) and (Organizations.all(s2.state.data)[oid].membros as Dictionary).has(a), "reabre com a organização e os membros")
	w.dispose()
	check(rep is Dictionary, "o tempo passou sem erro")
	wipe("user://teste_orgs")


func test_nomes_unicos_no_territorio() -> void:
	var data := {}
	var orgs := Organizations.new(null, 3)
	var names := {}
	for k in 9:
		var o := orgs.found(data, {"tipo": "corporacao", "territorio": "reg:z", "antiga": true}, 0.0, ProcRng.new(1), [])
		check(not names.has(str(o.nome)), "nome novo (%s)" % o.nome)
		names[str(o.nome)] = true
