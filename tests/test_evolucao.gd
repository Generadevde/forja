extends ForjaTest
## Etapa D (cap. 32, parte III): evolução individual e configurável. Nada é imposto; curvas
## finitas; treino acelerado; maestria por aspectos; regras sobre as ações dos acontecimentos;
## casos B (Jhon), C (espada evolutiva), D (aprendiz) e E (entidade adaptativa).

func _actor(w: SimWorld, id: String, pos: Vector3 = Vector3.ZERO, team: int = 0) -> EntityState:
	return w.spawn(id, pos, team, "nenhum")


func _evo_mods(e: EntityState, key: String) -> int:
	var n := 0
	for m in e.props.modifiers:
		if str(m.get("fonte", "")) == "evolucao:" + key:
			n += 1
	return n


func test_curvas_finitas() -> void:
	for t in EvolutionCurves.TYPES:
		var c := {"tipo": t, "estagios": [{"em": 10, "valor": 5}, {"em": 50, "valor": 20}], "pontos": [[0, 0], [10, 5], [100, 40]]}
		for p in [0.0, 1.0, 50.0, 1.0e6, 1.0e12]:
			var g := EvolutionCurves.eval(c, p)
			check(not is_nan(g) and not is_inf(g) and absf(g) <= EvolutionCurves.SAFE_MAX, "%s(%s) finito: %s" % [t, p, g])
	near(EvolutionCurves.eval({"tipo": "pontos", "pontos": [[0, 0], [10, 10]]}, 5.0), 5.0, 0.001, "pontos interpola")
	near(EvolutionCurves.eval({"tipo": "estagios", "estagios": [{"em": 10, "valor": 5}]}, 9.0), 0.0, 0.001, "estágio antes do marco")
	near(EvolutionCurves.eval({"tipo": "estagios", "estagios": [{"em": 10, "valor": 5}]}, 10.0), 5.0, 0.001, "estágio no marco")
	check(EvolutionCurves.eval({"tipo": "retornos_decrescentes", "maximo": 100, "escala": 10}, 1000.0) <= 100.0, "retornos decrescentes não passa do máximo")
	var dec := {"tipo": "decadencia", "maximo": 10, "pico": 50}
	check(EvolutionCurves.eval(dec, 50.0) > EvolutionCurves.eval(dec, 200.0), "decadência cai depois do pico")
	check(not EvolutionCurves.validate({"tipo": "pontos", "pontos": [[5, 1], [2, 3]]}).is_empty(), "pontos fora de ordem são apontados")
	eq(EvolutionCurves.sample({"tipo": "linear", "taxa": 2}, 10.0, 10).size(), 11, "prévia tem os pontos pedidos")


func test_nada_imposto() -> void:
	var w := make_world()
	var c := _actor(w, "base:entidade.habitante")
	var f0 := c.props.num("forca")
	var r := w.evolution.train(c, "musculacao", 8.0)
	check(r.ok and str(r.motivo).contains("não evolui"), "habitante sem evolução: treino explica e não muda nada (%s)" % r.motivo)
	near(c.props.num("forca"), f0, 0.001, "força do habitante igual")
	# Caso B: força sem teto do Jhon não segue progressão.
	var j := _actor(w, "base:entidade.jhon_black", Vector3(3, 0, 0))
	var jf := j.props.num("forca")
	for k in 5:
		w.evolution.train(j, "musculacao", 8.0)
		w.evolution.train(j, "descanso", 8.0)
	near(j.props.num("forca"), jf, 0.001, "Jhon: força é identidade, não treino")
	eq(str(j.def.derrota.politica), "incapacitar", "imortalidade não depende de nível")
	w.dispose()


func test_treino_do_aprendiz() -> void:
	var w := make_world()
	var a := _actor(w, "base:entidade.aprendiz")
	var f0 := a.props.num("forca")
	var r1 := w.evolution.train(a, "musculacao", 2.0)
	check(float(r1.ganhos.get("forca", 0.0)) > 0.0, "treino aumenta a força (%s)" % [r1.ganhos])
	var r2 := w.evolution.train(a, "musculacao", 2.0)
	check(float(r2.ganhos.forca) < float(r1.ganhos.forca), "cansado rende menos (%.2f < %.2f)" % [r2.ganhos.forca, r1.ganhos.forca])
	var fat := a.props.num("fadiga")
	w.evolution.train(a, "descanso", 4.0)
	check(a.props.num("fadiga") < fat, "descansar tira a fadiga")
	# Lugar de treino rende mais.
	var a2 := _actor(w, "base:entidade.aprendiz", Vector3(20, 0, 0))
	var a3 := _actor(w, "base:entidade.aprendiz", Vector3(40, 0, 0))
	w.items.create("base:item.saco_pancadas", Vector3(21, 0, 0))
	var g_place := float(w.evolution.train(a2, "musculacao", 2.0).ganhos.forca)
	var g_free := float(w.evolution.train(a3, "musculacao", 2.0).ganhos.forca)
	near(g_place / g_free, 1.5, 0.05, "saco de pancadas: +50%")
	# Potencial: nunca passa, e o bônus é UM modificador só, por mais treino que haja.
	for k in 400:
		w.evolution.train(a, "musculacao", 8.0)
		w.evolution.train(a, "descanso", 8.0)
	check(a.props.num("forca") <= 220.0 + 0.001, "potencial 220 respeitado (%.1f)" % a.props.num("forca"))
	check(a.props.num("forca") > f0 * 5.0, "mas cresceu muito (%.1f)" % a.props.num("forca"))
	eq(_evo_mods(a, "forca"), 1, "um modificador de evolução, não 800")
	check(w.evolution.history(a).size() > 0, "histórico registrado")
	w.dispose()


func test_maestria_por_aspectos_e_tecnica() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	var p := j.power()
	var c0 := float(p.param("condensar", {}, "custo", 10.0))
	var raw := float(p._param_raw("condensar", {}, "custo", 10.0))
	var i0 := p.max_intensity()
	for k in 700:
		p.press_verb("condensar")
		p.release()
	var m := w.evolution.mastery(j, "base:poder.energia_vermelha")
	check(m > 40.0, "uso real dá maestria (%.1f)" % m)
	check(float(p.param("condensar", {}, "custo", 10.0)) < c0, "maestria baixa o custo")
	near(float(p._param_raw("condensar", {}, "custo", 10.0)), raw, 0.0001, "o grafo e o poder não mudaram (só o multiplicador)")
	check(p.max_intensity() > i0, "maestria sobe o teto de intensidade")
	# Aspecto não escolhido não muda.
	eq(float(p.param("projetar", {}, "velocidade", 7.0)), float(p._param_raw("projetar", {}, "velocidade", 7.0)), "velocidade não está nos aspectos do Jhon: igual")
	# Técnica descoberta com maestria 50.
	for k in 3000:
		if w.evolution.mastery(j, "base:poder.energia_vermelha") > 50.0:
			break
		p.press_verb("condensar")
		p.release()
	p.press_verb("condensar")
	p.release()
	check(p.apps.any(func(a: Dictionary) -> bool: return str(a.id) == "lanca_dupla"), "Lança dupla desbloqueada")
	var count := 0
	for a in p.apps:
		if str(a.id) == "lanca_dupla":
			count += 1
	eq(count, 1, "desbloqueia uma vez só")
	# Persistência
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	check(w2.from_snapshot(snap).is_empty(), "carrega")
	var j2: EntityState = w2.entities[0]
	near(w2.evolution.mastery(j2, "base:poder.energia_vermelha"), w.evolution.mastery(j, "base:poder.energia_vermelha"), 0.001, "maestria preservada")
	check(j2.power().apps.any(func(a: Dictionary) -> bool: return str(a.id) == "lanca_dupla"), "técnica preservada")
	near(float(j2.power().param("condensar", {}, "custo", 10.0)), float(p.param("condensar", {}, "custo", 10.0)), 0.0001, "efeito da maestria preservado")
	w.dispose()
	w2.dispose()


func test_caso_e_entidade_adaptativa() -> void:
	var w := make_world()
	var a := _actor(w, "base:entidade.adaptavel")
	var hits := 0
	for k in 10:
		w.combat.damage(a, 60.0, null, "fogo", "teste")
		hits += 1
		w.clock.time += 0.5
	var rf := a.props.num("resistencia_fogo")
	check(rf > 0.0, "fogo: resistência ao fogo cresceu (%.1f)" % rf)
	eq(a.props.has("resistencia_gelo"), false, "gelo: ainda não adaptou")
	var adapt := w.evolution.history(a).filter(func(h: Dictionary) -> bool: return str(h.get("chave", "")) == "adaptar").size()
	eq(adapt, hits, "um impacto = uma adaptação (sem contar duas vezes)")
	var hp0 := a.props.num("integridade")
	w.combat.damage(a, 60.0, null, "fogo", "teste")
	var took_fire := hp0 - a.props.num("integridade")
	var hp1 := a.props.num("integridade")
	w.combat.damage(a, 60.0, null, "gelo", "teste")
	var took_ice := hp1 - a.props.num("integridade")
	check(took_fire < took_ice, "fogo machuca menos que gelo agora (%.1f < %.1f)" % [took_fire, took_ice])
	for k in 400:
		w.combat.damage(a, 30.0, null, "fogo", "teste")
		a.props.set_base("integridade", a.props.max_value("integridade"))
	check(a.props.num("resistencia_fogo") <= 300.0 + 0.001, "limite 300 respeitado (%.1f)" % a.props.num("resistencia_fogo"))
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	w2.from_snapshot(snap)
	var a2: EntityState = w2.entities[0]
	near(a2.props.num("resistencia_fogo"), a.props.num("resistencia_fogo"), 0.01, "adaptação persiste")
	eq(_evo_mods(a2, "resistencia_fogo"), 1, "carregar não duplica o bônus")
	w.dispose()
	w2.dispose()


func test_caso_c_espada_evolutiva() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	var blade := w.items.create("base:item.lamina_faminta", Vector3(0.4, 0, 0.4))
	eq(w.items.pick_up(j, blade), "", "herói pega")
	blade.mao = "mao_d"
	var cap0 := blade.props.num("energia_max")
	var n0 := j.powers.size()
	# Derruba vítimas com energia: a lâmina absorve 10% da energia máxima delas.
	for k in 12:
		var v := _actor(w, "base:entidade.gravitar", Vector3(0, 0, -1.6), 1)
		v.props.set_base("integridade", 1.0)
		run_for(w, 1.0 / 60.0)
		j.facing = Vector3.FORWARD
		w.combat.resolve_strike(j)
		w.remove_entity(v)
		run_for(w, 0.1)
		if blade.props.num("desperta") > 0.5:
			break
	check(blade.props.num("energia_max") > cap0, "capacidade cresceu (%.0f → %.0f)" % [cap0, blade.props.num("energia_max")])
	eq(blade.props.num("desperta"), 1.0, "passou de 300: despertou")
	check(j.powers.size() == n0 + 1 and w.items.power_of(blade) in j.powers, "despertada, dá a Metamorfose a quem empunha (%d→%d, %s, %s)" % [n0, j.powers.size(), w.items.power_of(blade), blade.mao])
	# Troca de dono preserva a evolução (é do exemplar).
	var h := _actor(w, "base:entidade.rajada", Vector3(1, 0, 0))
	h.props.set_base("forca", 100.0)
	var cap := blade.props.num("energia_max")
	eq(w.items.give(j, blade, h), "", "entrega a outro herói (NPC)")
	near(blade.props.num("energia_max"), cap, 0.001, "evolução foi junto")
	check(w.items.power_of(blade) in h.powers and not w.items.power_of(blade) in j.powers, "o poder despertado foi junto")
	# Portador incompatível: escorrega.
	var vil := _actor(w, "base:entidade.vilg_bronze", Vector3(-1, 0, 0), 1)
	w.items.drop(h, blade)
	vil.position = blade.entidade.position + Vector3(0.5, 0, 0)
	vil.props.set_base("forca", 200.0)
	eq(w.items.pick_up(vil, blade), "", "vilão consegue agarrar…")
	run_for(w, 0.7)
	eq(blade.estado, "mundo", "…mas a lâmina escorrega das mãos dele")
	w.dispose()


func test_regras_acontecimentos_e_dias() -> void:
	var w := make_world()
	var a := _actor(w, "base:entidade.aprendiz")
	# Evolução narrativa: um acontecimento concede poder e evolui (mesmas ações).
	var inst := {"id": "t", "nome": "Marco", "papeis": {"heroi": [a]}, "def": {}, "vars": {}, "centro": Vector3.ZERO, "t": 0.0}
	var f0 := a.props.num("forca")
	w.events.act(inst, {"acao": "evoluir", "papel": "heroi", "chave": "forca", "quantidade": 50})
	check(a.props.num("forca") > f0, "ação evoluir num acontecimento")
	w.events.act(inst, {"acao": "ganhar_poder", "papel": "heroi", "poder": "base:poder.regeneracao"})
	check(a.powers.any(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.regeneracao"), "ganhou poder")
	w.events.act(inst, {"acao": "ganhar_poder", "papel": "heroi", "poder": "base:poder.regeneracao"})
	eq(a.powers.filter(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.regeneracao").size(), 1, "não duplica poder")
	w.events.act(inst, {"acao": "perder_poder", "papel": "heroi", "poder": "base:poder.telecinese"})
	check(not a.powers.any(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.telecinese"), "perdeu o poder de nascença")
	w.events.act(inst, {"acao": "mudar_potencial", "papel": "heroi", "chave": "forca", "valor": 40})
	check(a.props.num("forca") <= 40.0 + 0.001, "potencial menor limita na hora")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	w2.from_snapshot(snap)
	var a2: EntityState = w2.entities[0]
	check(a2.powers.any(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.regeneracao"), "poder ganho persiste")
	check(not a2.powers.any(func(p: PowerInstance) -> bool: return str(p.def.id) == "base:poder.telecinese"), "poder perdido continua perdido")
	near(a2.props.num("forca"), a.props.num("forca"), 0.01, "força igual depois de carregar")
	w2.dispose()
	# Dias: rotina treina; sem treino, regride.
	var b := _actor(w, "base:entidade.aprendiz", Vector3(10, 0, 0))
	w.evolution.advance_days(b, 60, [{"atividade": "musculacao", "horas": 2.0}, {"atividade": "descanso", "horas": 8.0}])
	var trained := b.props.num("forca")
	check(trained > 12.0, "dois meses de rotina: mais forte (%.1f)" % trained)
	w.evolution.advance_days(b, 200, [])
	check(b.props.num("forca") < trained, "sem treino, regride (%.1f < %.1f)" % [b.props.num("forca"), trained])
	check(b.props.num("idade") > 16.5, "envelheceu")
	# Universo sem evolução: nada muda.
	w.rules = ContentRegistry.deep_merge(w.rules, {"evolucao": {"ativa": false}})
	var f1 := b.props.num("forca")
	w.evolution.train(b, "musculacao", 8.0)
	near(b.props.num("forca"), f1, 0.0001, "universo com evolução desligada")
	w.dispose()


func test_vencer_e_atingir_propriedade() -> void:
	var w := make_world()
	var a := _actor(w, "base:entidade.aprendiz")
	var f0 := a.props.num("forca")
	var dummy := _actor(w, "base:entidade.boneco", Vector3(0, 0, -1.4), 1)
	dummy.props.set_base("integridade", 1.0)
	run_for(w, 1.0 / 60.0)
	a.facing = Vector3.FORWARD
	w.combat.resolve_strike(a)
	check(a.props.num("forca") > f0, "vencer evolui a força (regra ao_vencer)")
	var d := {"evolucao": {"regras": [{"id": "marco", "gatilho": "ao_atingir_propriedade", "propriedade": {"chave": "forca", "acima": 30},
		"resultados": [{"acao": "evoluir", "papel": "eu", "chave": "velocidade", "quantidade": 1}]}], "propriedades": {"velocidade": {}}}}
	var e := w.spawn(ContentRegistry.deep_merge(w.registry.get_def("base:entidade.habitante"), d), Vector3(5, 0, 0), 0, "nenhum")
	var v0 := e.props.num("velocidade")
	run_for(w, 0.2)
	near(e.props.num("velocidade"), v0, 0.0001, "abaixo do marco: nada")
	e.props.set_base("forca", 40.0)
	run_for(w, 0.5)
	near(e.props.num("velocidade"), v0 + 1.0, 0.0001, "passou do marco: dispara uma vez")
	run_for(w, 0.5)
	near(e.props.num("velocidade"), v0 + 1.0, 0.0001, "continua acima: não repete")
	w.dispose()
