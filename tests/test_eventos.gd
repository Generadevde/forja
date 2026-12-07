extends ForjaTest
## Forja de Eventos (cap. 30) — fundações: dados, gatilhos, etapas e ramos, reações autônomas,
## desfechos, consequências persistentes, nível resumido e o cenário de validação.

func _state(name: String) -> UniverseState:
	var dir := tmp_dir.path_join("universos_" + name)
	wipe(dir)
	return UniverseState.new(dir.path_join("estado.json"))


func _victim_def() -> Dictionary:
	return {"id": "base:entidade.teste_unico", "tipo": "entidade", "schema_version": 1, "revision": 1, "nome": "Teste Único",
		"universo": "base:universo.exemplos", "corpo": {"altura": 1.8}, "poderes": [], "tags": [],
		"propriedades": {"integridade_max": {"base": 50}, "integridade": {"base": 50}, "resistencia": {"base": 0}}, "derrota": {"politica": "morrer"}}


func test_evento_base_valido_e_na_biblioteca() -> void:
	var reg := make_registry("ev1")
	var d := reg.get_def("base:evento.chegada_do_devorador")
	check(not d.is_empty(), "evento de validação existe na biblioteca")
	check(DefTypes.validate(d).is_empty(), "evento válido: %s" % [DefTypes.validate(d)])
	check(reg.list("evento").size() >= 1, "biblioteca lista eventos")
	# Evento é conteúdo comum: duplica, edita e salva pelo mesmo registro.
	var dup := reg.duplicate_def("base:evento.chegada_do_devorador", "Cópia da chegada")
	var saved := reg.save_def(dup)
	check(bool(saved.get("ok", false)) and reg.has(str(dup.id)), "evento duplicado e salvo na biblioteca do usuário (%s)" % saved.get("erro", ""))


func test_etapas_ramos_acoes_e_desfecho() -> void:
	var w := make_world()
	w.events.state = _state("ramos")
	var ev := {"id": "teste:ramos", "nome": "Ramos", "escala": "local",
		"participantes": [{"papel": "alvo", "entidade": _victim_def(), "equipe": 1, "controle": "nenhum", "posicao": {"tipo": "ponto", "valor": [0, 0, 0]}}],
		"inicio": ["a"],
		"etapas": [
			{"id": "a", "acoes": [{"acao": "variavel", "nome": "rota", "valor": "norte"}, {"acao": "anunciar", "texto": "começou"}],
				"saidas": [{"quando": {"tipo": "variavel", "nome": "rota", "igual": "sul"}, "para": "sul"},
					{"quando": {"tipo": "variavel", "nome": "rota", "igual": "norte"}, "para": ["norte", "paralela"]}]},
			{"id": "sul", "acoes": [{"acao": "encerrar", "desfecho": "errado"}]},
			{"id": "norte", "acoes": [{"acao": "estado", "papel": "alvo", "estado": "lento", "duracao": 5}],
				"saidas": [{"quando": {"tipo": "etapa_tempo", "etapa": "norte", "apos": 0.5}, "desfecho": "certo"}]},
			{"id": "paralela", "acoes": [{"acao": "modificar", "papel": "alvo", "chave": "resistencia", "op": "somar", "valor": 30}]}],
		"desfechos": [{"id": "certo", "nome": "Certo", "texto": "ok"}, {"id": "errado", "nome": "Errado"}]}
	var heard := []
	w.bus.narrative.connect(func(k: String, d: Dictionary) -> void: heard.append(k))
	var inst := w.events.start(ev)
	var target: EntityState = w.events.members(inst, "alvo")[0]
	run_for(w, 0.1)
	check(target.statuses.has("lento"), "ramo 'norte' aplicou o estado")
	near(target.props.num("resistencia"), 30.0, 0.01, "etapa paralela rodou junto")
	run_for(w, 1.0)
	eq(str(inst.desfecho), "certo", "ramificação por variável escolhe o caminho certo")
	check("anuncio" in heard and "etapa" in heard and "evento_fim" in heard, "apresentação recebe anúncio, etapas e fim (%s)" % [heard])
	eq(w.events.state.concluded("teste:ramos"), "certo", "desfecho registrado no estado do universo")
	w.dispose()


func test_gatilhos_morte_e_encadeamento() -> void:
	var w := make_world()
	w.events.state = _state("gatilhos")
	var victim := w.spawn(_victim_def(), Vector3(3, 0, 0), 1)
	var follow := {"id": "teste:seguinte", "nome": "Consequência", "gatilho": {"tipo": "evento", "evento": "teste:luto"},
		"inicio": ["x"], "etapas": [{"id": "x", "saidas": [{"quando": {"tipo": "sempre"}, "desfecho": "fim"}]}], "desfechos": [{"id": "fim"}]}
	var mourning := {"id": "teste:luto", "nome": "Luto", "gatilho": {"tipo": "morte", "entidade": "base:entidade.teste_unico"},
		"inicio": ["x"], "etapas": [{"id": "x", "saidas": [{"quando": {"tipo": "sempre"}, "desfecho": "fim"}]}], "desfechos": [{"id": "fim"}]}
	w.events.watch(mourning)
	w.events.watch(follow)
	run_for(w, 0.5)
	check(w.events.finished.is_empty(), "nada dispara antes da morte")
	w.combat.damage(victim, 1000.0, null, "energia", "teste")
	run_for(w, 0.6)
	var names := w.events.finished.map(func(s: Dictionary) -> String: return str(s.evento))
	check("teste:luto" in names, "gatilho de morte inicia o evento (%s)" % [names])
	check("teste:seguinte" in names, "evento consequente encadeado (%s)" % [names])
	w.dispose()


func test_consequencias_persistem_entre_sessoes() -> void:
	var st := _state("persiste")
	var ev := {"id": "teste:queda", "nome": "A queda", "escala": "local", "local": {"nome": "Vila Teste"},
		"participantes": [{"papel": "vitima", "entidade": _victim_def(), "equipe": 1, "controle": "nenhum", "posicao": {"tipo": "ponto", "valor": [0, 0, 0]}},
			{"papel": "testemunha", "entidade": "base:entidade.jhon_black", "equipe": 0, "controle": "nenhum", "posicao": {"tipo": "ponto", "valor": [8, 0, 0]}}],
		"inicio": ["golpe"],
		"etapas": [{"id": "golpe", "acoes": [{"acao": "dano_area", "papel": "vitima", "raio": 2.0, "dano": 5000}],
			"saidas": [{"quando": {"tipo": "papel_derrotado", "papel": "vitima"}, "desfecho": "tragedia"}]}],
		"desfechos": [{"id": "tragedia", "nome": "Tragédia", "texto": "A vila nunca esqueceu.", "sentimentos": {"testemunha": "luto"},
			"consequencias": [{"tipo": "destruir_local", "fracao": 0.4}, {"tipo": "variavel", "nome": "medo", "somar": 0.3},
				{"tipo": "relacao", "a": "testemunha", "b": "vitima", "valor": "luto"}, {"tipo": "evento_seguinte", "evento": "base:evento.chegada_do_devorador", "apos_dias": 7}]}]}
	var w := make_world()
	w.events.state = st
	w.events.start(ev)
	run_for(w, 0.3)
	w.dispose()
	# Nova sessão: carrega do disco.
	var st2 := UniverseState.new(st.path).load_or_new()
	eq((st2.data.cronologia as Array).size(), 1, "cronologia automática gravada")
	check(st2.is_dead("base:entidade.teste_unico"), "morte permanente registrada")
	var mem := st2.memories_of("base:entidade.jhon_black")
	check(not mem.is_empty() and str(mem[0].sentimento) == "luto", "testemunha guarda memória do evento (%s)" % [mem])
	near(float(st2.data.locais["Vila Teste"].destruicao), 0.4, 0.001, "local destruído")
	near(float(st2.variable("medo")), 0.3, 0.001, "variável social alterada")
	eq(st2.relation("base:entidade.jhon_black", "base:entidade.teste_unico"), "luto", "relação nova entre personagens")
	eq((st2.data.agendados as Array).size(), 1, "evento seguinte agendado")
	st2.advance_days(4)
	check(float(st2.data.locais["Vila Teste"].destruicao) < 0.4, "reconstrução avança com os dias")
	eq(st2.due(st2.data.dia).size(), 0, "agendado ainda não venceu no dia 5")
	st2.advance_days(3)
	eq(st2.due(st2.data.dia).size(), 1, "agendado vence no dia 8")
	# Quem morreu não volta em eventos seguintes da mesma cronologia.
	var w2 := make_world()
	w2.events.state = st2
	var inst := w2.events.start(ev)
	check(w2.events.members(inst, "vitima").is_empty(), "personagem morto não reaparece")
	w2.dispose()


func test_nivel_resumido_para_escala_grande() -> void:
	var w := make_world()
	w.events.state = _state("resumo")
	var ev := {"id": "teste:guerra", "nome": "Guerra entre mundos", "escala": "interplanetario",
		"participantes": [{"papel": "defensores", "entidade": "base:entidade.jhon_black", "equipe": 0, "quantidade": 30},
			{"papel": "invasores", "entidade": "base:entidade.devorador", "equipe": 1, "quantidade": 2}],
		"resolucao_resumida": {"vitoria_a": "mundo_resiste", "vitoria_b": "mundo_cai"},
		"desfechos": [{"id": "mundo_resiste", "consequencias": [{"tipo": "variavel", "nome": "guerra", "valor": "vencida"}]},
			{"id": "mundo_cai", "consequencias": [{"tipo": "variavel", "nome": "guerra", "valor": "perdida"}]}]}
	var n0 := w.entities.size()
	var inst := w.events.start(ev)
	eq(str(inst.nivel), "resumido", "escala interplanetária usa o nível resumido")
	eq(w.entities.size(), n0, "nada é simulado corpo a corpo")
	check(str(inst.desfecho) in ["mundo_resiste", "mundo_cai"], "desfecho resolvido (%s)" % inst.desfecho)
	check(str(w.events.state.variable("guerra", "")) in ["vencida", "perdida"], "consequência aplicada mesmo resumido")
	w.dispose()


## Cenário de validação pedido: uma entidade extremamente poderosa chega a um lugar habitado,
## os personagens reagem sozinhos e o resultado deixa consequências persistentes.
func test_cenario_validacao_chegada_do_devorador() -> void:
	var reg := make_registry("ev_val")
	var def := reg.get_def("base:evento.chegada_do_devorador")
	var gen := EncounterGenerator.new(reg)
	var st := _state("devorador")
	var enc := gen.event_encounter(def, {"estado_path": st.path})
	check(gen.validate(enc).is_empty(), "palco do evento válido: %s" % [gen.validate(enc)])
	check(str(enc.arena.bioma) == "cidade" and not EncounterGenerator.shelters_for(enc.arena).is_empty(), "cidade com abrigos")
	var w := SimWorld.new(reg)
	w.ai = CombatAI.new(11)
	var runner := EncounterRunner.new()
	var log_kinds := {}
	w.bus.logged.connect(func(e: Dictionary) -> void: log_kinds[str(e.tipo)] = int(log_kinds.get(str(e.tipo), 0)) + 1)
	var narrative := {}
	w.bus.narrative.connect(func(k: String, _d: Dictionary) -> void: narrative[k] = int(narrative.get(k, 0)) + 1)
	runner.setup(w, enc, "ia")
	var civ0 := {}
	for e in w.entities:
		if "civil" in e.tags:
			civ0[e.uid] = e.position
	check(civ0.size() == 10, "dez habitantes na cidade")
	var landed := [false]
	var t0 := Time.get_ticks_msec()
	# O relógio de simulação desacelera nos impactos (hitstop): corre até 260 s simulados.
	for i in 12000:
		if w.clock.time > 260.0:
			break
		w.step(w.clock.step(1.0 / 30.0))
		runner.tick(1.0 / 30.0)
		var dv := w.events.members(runner.event_inst, "chegante")
		if not dv.is_empty() and (dv[0] as EntityState).on_ground:
			landed[0] = true
		if runner.status != "em_andamento":
			break
	var ms := Time.get_ticks_msec() - t0
	var sumr := runner.summary()
	var ev: Dictionary = sumr.evento
	check(landed[0], "o Devorador desceu do céu")
	check(int(narrative.get("fenomeno", 0)) >= 1 and int(narrative.get("fala", 0)) >= 1 and int(narrative.get("clima", 0)) >= 1, "apresentação: fenômeno, fala e clima (%s)" % [narrative])
	check(int(log_kinds.get("decisao", 0)) >= 2, "heróis decidem sozinhos como intervir (%s)" % [log_kinds])
	check(int(log_kinds.get("reacao", 0)) >= 2, "civis reagem: pedem ajuda ou se abrigam (%s)" % [log_kinds])
	var moved := 0
	for e in w.entities:
		if civ0.has(e.uid) and e.position.distance_to(civ0[e.uid]) > 3.0:
			moved += 1
	check(moved >= 4, "civis se deslocam diante da ameaça (%d)" % moved)
	check(not ev.is_empty() and str(ev.desfecho) in ["devorador_derrotado", "cidade_devastada", "devorador_saciado"], "o evento termina num desfecho (%s)" % ev.get("desfecho", "?"))
	var etapas := (ev.get("etapas", []) as Array).map(func(x: Dictionary) -> String: return str(x.etapa))
	check("impacto" in etapas and "oportunista" in etapas, "etapas percorridas (%s)" % [etapas])
	var st2 := UniverseState.new(st.path).load_or_new()
	check(not (st2.data.cronologia as Array).is_empty(), "cronologia gravada em disco")
	check(st2.data.locais.has("Varn"), "Varn registra destruição")
	check(not st2.memories_of("base:entidade.jhon_black").is_empty(), "sobreviventes lembram do evento")
	print("    cenário do Devorador: desfecho %s em %.0f s simulados (%d ms reais); etapas %s; papéis %s; registros %s" % [ev.get("desfecho", "?"), float(ev.get("duracao", 0.0)), ms, etapas, ev.get("papeis", {}), log_kinds])
	runner.dispose()
	w.dispose()


## "Quero ser surpreendido": eventos gerados são válidos, reproduzíveis e rodam no motor.
func test_eventos_gerados() -> void:
	var reg := make_registry("ev_gen")
	var g := EventGenerator.new(reg)
	var kinds := {}
	for i in 8:
		var d := g.generate(600 + i, {"tipo": ["chegada", "invasao"][i % 2]})
		check(g.validate(d).is_empty(), "evento gerado %d válido: %s" % [i, g.validate(d)])
		kinds[str(d.gerado_por.tipo)] = true
	eq(kinds.size(), 2, "tipos de evento variados")
	eq(JSON.stringify(g.generate(42)), JSON.stringify(g.generate(42)), "mesma seed → mesmo evento")
	# Roda um evento gerado até o fim, com a surpresa ligada pelo diretor.
	var w := SimWorld.new(reg)
	w.events.state = _state("gerado")
	w.events.generator = func(s: int) -> Dictionary: return g.generate(s, {"tipo": "invasao"})
	w.events.surprise = {"ativo": true, "intervalo": 1.0, "chance": 1.0, "t": 0.0}
	for i in 60:
		w.step(w.clock.step(1.0 / 30.0))
	check(w.events.active.size() == 1, "evento surpresa começou sozinho")
	var inst: Dictionary = w.events.active[0] if not w.events.active.is_empty() else {}
	for i in 30 * 40:
		w.step(w.clock.step(1.0 / 30.0))
	var et: Dictionary = inst.get("etapas", {})
	check(et.has("virada") or et.has("furia") or inst.get("fim", false), "evento gerado avança pelas etapas (%s)" % [et.keys()])
	check(not w.events.members(inst, "invasores").is_empty(), "invasores surgiram")
	w.dispose()
