extends ForjaTest
## Anexo VII, §221–223: fontes de poder compartilhadas (um poço para um grupo, por equipe ou
## para o mundo), novos nós de matemática/consulta/seleção e a defesa temporária por domínio
## como operação de grafo — tudo por dados, sem código por personagem.


func _grant(w: SimWorld, e: EntityState, def: Dictionary) -> PowerInstance:
	var pi := PowerInstance.build(def, w.registry, e)
	pi.world = w
	e.powers.append(pi)
	e.active_power = e.powers.size() - 1
	check(pi.report.is_empty(), "grafo de teste compila: %s" % [pi.report])
	return pi


func _graph(nodes: Array) -> Dictionary:
	return {"nos": nodes}


func _pool_power(cfg: Dictionary) -> Dictionary:
	return {"id": "teste:poder.ritual", "nome": "Ritual", "reserva": "fe", "reserva_compartilhada": cfg,
		"verbos": [{"id": "criar", "nome": "Criar", "grafo_embutido": _graph([
			{"id": "p", "tipo": "evento.pressionar", "proximo": "c"},
			{"id": "c", "tipo": "op.criar_massa", "entradas": {"quantidade": 60}, "params": {"minimo": 1}}])}]}


func test_reserva_compartilhada_do_grupo() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(-2, 0, 0), 0, "nenhum")
	var b := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(2, 0, 0), 1, "nenhum")
	var cfg := {"escopo": "grupo", "grupo": "culto", "max": 100, "inicial": 100}
	var pa := _grant(w, a, _pool_power(cfg))
	var pb := _grant(w, b, _pool_power(cfg))
	check(pa.reserve_props(a) == pb.reserve_props(b), "os dois gastam do mesmo poço")
	var own := a.props.num("energia")
	pa.run("criar", "pressionar", {})
	near(pa.reserve_props(a).num("fe"), 40.0, 0.01, "A tirou 60 do poço")
	pb.run("criar", "pressionar", {})
	near(pb.reserve_props(b).num("fe"), 0.0, 0.01, "B só conseguiu o que sobrou")
	var got := 0.0
	for m in w.masses:
		if m.owner == b:
			got = m.amount
	near(got, 40.0, 0.01, "a massa de B tem 40")
	near(a.props.num("energia"), own, 0.01, "a energia pessoal não foi tocada")
	# Escopo por equipe: equipes diferentes, poços diferentes.
	var cfg2 := {"escopo": "equipe", "max": 100, "inicial": 100, "regen": 10}
	var qa := _grant(w, a, _pool_power(cfg2))
	var qb := _grant(w, b, _pool_power(cfg2))
	check(qa.reserve_props(a) != qb.reserve_props(b), "equipes diferentes não dividem")
	qa.run("criar", "pressionar", {})
	near(qb.reserve_props(b).num("fe"), 100.0, 0.01, "o poço da outra equipe segue cheio")
	# Regeneração do poço com o mundo, e o poço volta do snapshot.
	run_for(w, 1.0)
	w.masses.clear()  # massas de poderes concedidos só no teste (fora da definição) não entram no snapshot
	near(qa.reserve_props(a).num("fe"), 50.0, 0.5, "poço regenera 10/s (40 → 50)")
	var snap := w.to_snapshot()
	var w2 := make_world(reg)
	var problems := w2.from_snapshot(snap)
	check(problems.is_empty(), "snapshot volta: %s" % [problems])
	eq(w2.shared_pools.size(), w.shared_pools.size(), "os poços voltaram")
	near((w2.shared_pools["grupo:culto:fe"] as PropertySet).num("fe"), 0.0, 0.01, "com o valor")
	w.dispose()
	w2.dispose()


func test_nos_matematicos_consulta_e_filtro() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	w.rules["escala_teste"] = 7.5
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(0, 0, 0), 0, "nenhum")
	var weak := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(3, 0, 0), 1, "nenhum")
	var strong := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(-3, 0, 0), 1, "nenhum")
	weak.props.set_base("integridade", weak.props.max_value("integridade") * 0.2)
	var def := {"id": "teste:poder.contas", "nome": "Contas", "verbos": [{"id": "v", "nome": "V", "grafo_embutido": _graph([
		{"id": "p", "tipo": "evento.pressionar", "proximo": "s1"},
		{"id": "pot", "tipo": "mat.potencia", "entradas": {"a": 3, "b": 2}},
		{"id": "mn", "tipo": "mat.minimo", "entradas": {"a": 4, "b": -2}},
		{"id": "mx", "tipo": "mat.maximo", "entradas": {"a": 4, "b": -2}},
		{"id": "ab", "tipo": "mat.absoluto", "entradas": {"a": -5}},
		{"id": "lp", "tipo": "mat.interpolar", "entradas": {"a": 10, "b": 20, "t": 0.25}},
		{"id": "rd", "tipo": "mat.aleatorio", "entradas": {"min": 2, "max": 3}},
		{"id": "rg", "tipo": "consulta.regra", "params": {"chave": "escala_teste", "padrao": 1}},
		{"id": "rs", "tipo": "consulta.reserva"},
		{"id": "eu", "tipo": "ctx.conjurador"},
		{"id": "pos", "tipo": "ctx.posicao", "entradas": {"entidade": "eu.saida"}},
		{"id": "todos", "tipo": "selecao.esfera", "entradas": {"centro": "pos.saida", "raio": 10}, "params": {"filtro": "inimigos"}},
		{"id": "fracos", "tipo": "selecao.filtrar", "entradas": {"conjunto": "todos.saida", "valor": 0.5}, "params": {"chave": "integridade", "op": "<", "fracao": true}},
		{"id": "n", "tipo": "consulta.contar", "entradas": {"conjunto": "fracos.saida"}},
		{"id": "s1", "tipo": "estado.definir", "entradas": {"valor": "pot.saida"}, "params": {"nome": "pot"}, "proximo": "s2"},
		{"id": "s2", "tipo": "estado.definir", "entradas": {"valor": "mn.saida"}, "params": {"nome": "mn"}, "proximo": "s3"},
		{"id": "s3", "tipo": "estado.definir", "entradas": {"valor": "mx.saida"}, "params": {"nome": "mx"}, "proximo": "s4"},
		{"id": "s4", "tipo": "estado.definir", "entradas": {"valor": "ab.saida"}, "params": {"nome": "ab"}, "proximo": "s5"},
		{"id": "s5", "tipo": "estado.definir", "entradas": {"valor": "lp.saida"}, "params": {"nome": "lp"}, "proximo": "s6"},
		{"id": "s6", "tipo": "estado.definir", "entradas": {"valor": "rd.saida"}, "params": {"nome": "rd"}, "proximo": "s7"},
		{"id": "s7", "tipo": "estado.definir", "entradas": {"valor": "rg.saida"}, "params": {"nome": "rg"}, "proximo": "s8"},
		{"id": "s8", "tipo": "estado.definir", "entradas": {"valor": "rs.saida"}, "params": {"nome": "rs"}, "proximo": "s9"},
		{"id": "s9", "tipo": "estado.definir", "entradas": {"valor": "n.saida"}, "params": {"nome": "fracos"}}])}]}
	var pi := _grant(w, a, def)
	w.step(1.0 / 60.0)  # a seleção espacial usa o índice que o passo do mundo monta
	var res := pi.run("v", "pressionar", {})
	check(bool(res.ok), "grafo rodou: %s" % [res])
	eq(float(pi.vars.pot), 9.0, "3² = 9")
	eq(float(pi.vars.mn), -2.0, "mínimo")
	eq(float(pi.vars.mx), 4.0, "máximo")
	eq(float(pi.vars.ab), 5.0, "absoluto")
	near(float(pi.vars.lp), 12.5, 0.001, "interpolar")
	check(float(pi.vars.rd) >= 2.0 and float(pi.vars.rd) <= 3.0, "aleatório no intervalo (%.3f)" % float(pi.vars.rd))
	eq(float(pi.vars.rg), 7.5, "regra do universo lida")
	near(float(pi.vars.rs), a.props.num("energia"), 0.01, "reserva lida")
	eq(float(pi.vars.fracos), 1.0, "filtro: só o inimigo com menos de 50% de integridade")
	check(strong != null, "o forte ficou de fora")
	w.dispose()


func test_defesa_temporaria_por_no() -> void:
	var reg := make_registry()
	var w := make_world(reg)
	var a := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(0, 0, 0), 0, "nenhum")
	var foe := w.spawn(reg.get_def("base:entidade.jhon_black"), Vector3(3, 0, 0), 1, "nenhum")
	var def := {"id": "teste:poder.brasa", "nome": "Pele de brasa", "verbos": [{"id": "v", "nome": "V", "grafo_embutido": _graph([
		{"id": "p", "tipo": "evento.pressionar", "proximo": "d"},
		{"id": "eu", "tipo": "ctx.conjurador"},
		{"id": "d", "tipo": "op.defesa", "entradas": {"alvos": "eu.saida", "duracao": 2, "fator": 1},
			"params": {"dominio": "tipo_dano", "valor": "fogo", "efeito": "imune"}}])}]}
	var pi := _grant(w, a, def)
	check(w.combat.damage(a, 20.0, foe, "fogo", "t") > 0.0, "antes, o fogo queima")
	pi.run("v", "pressionar", {})
	pi.run("v", "pressionar", {})
	eq((a.memory.get("defesas_temp", []) as Array).size(), 1, "renovar não empilha")
	eq(w.combat.damage(a, 20.0, foe, "fogo", "t"), 0.0, "com a defesa, imune ao fogo")
	check(w.combat.damage(a, 20.0, foe, "impacto", "t") > 0.0, "mas não ao impacto")
	run_for(w, 2.2)
	check(not a.memory.has("defesas_temp"), "a defesa acabou")
	check(w.combat.damage(a, 20.0, foe, "fogo", "t") > 0.0, "e o fogo volta a queimar")
	w.dispose()
