extends ForjaTest


func test_catalog_every_node_has_real_implementation() -> void:
	var f := FileAccess.open("res://runtime/powers/power_vm.gd", FileAccess.READ)
	var src := f.get_as_text()
	f.close()
	for t in NodeCatalog.all_types():
		check(src.contains('"%s"' % t), "nó '%s' do catálogo sem implementação na VM" % t)
	for t in NodeCatalog.all_types():
		var n := NodeCatalog.get_node_type(t)
		check(not str(n.doc).is_empty() and not str(n.rotulo).is_empty(), "nó '%s' documentado" % t)


func test_all_base_graphs_compile() -> void:
	var reg := make_registry()
	for g in reg.list("grafo"):
		var prog := PowerCompiler.new().compile(g)
		check(prog.erros.is_empty(), "grafo %s compila: %s" % [g.id, prog.erros])
		check(not prog.entradas.is_empty(), "grafo %s tem entradas" % g.id)


func _g(nodes: Array) -> Dictionary:
	return {"nos": nodes}


func _has_error(prog: Dictionary, frag: String) -> bool:
	for e in prog.erros:
		if str(e.msg).contains(frag):
			return true
	return false


func test_compiler_rejects_invalid_graphs() -> void:
	var c := PowerCompiler.new()
	var p := c.compile(_g([{"id": "a", "tipo": "evento.pressionar", "proximo": "b"}, {"id": "b", "tipo": "op.inexistente"}]))
	check(_has_error(p, "desconhecido"), "tipo desconhecido")
	p = c.compile(_g([
		{"id": "a", "tipo": "evento.pressionar", "proximo": "b"},
		{"id": "x", "tipo": "ctx.conjurador"},
		{"id": "b", "tipo": "op.lancar", "entradas": {"velocidade": "x.saida"}}]))
	check(_has_error(p, "incompatível"), "porta entidade → número rejeitada")
	p = c.compile(_g([{"id": "a", "tipo": "evento.pressionar", "proximo": "b"}, {"id": "b", "tipo": "op.lancar", "entradas": {"massa": "zz.saida"}}]))
	check(_has_error(p, "inexistente"), "ligação para nó inexistente")
	p = c.compile(_g([{"id": "a", "tipo": "evento.pressionar", "proximo": "x"}, {"id": "x", "tipo": "ctx.conjurador"}]))
	check(_has_error(p, "nó de dados"), "fluxo para nó de dados")
	p = c.compile(_g([
		{"id": "a", "tipo": "evento.pressionar", "proximo": "b"},
		{"id": "b", "tipo": "op.lancar", "entradas": {"massa": "c.massa"}, "proximo": "c"},
		{"id": "c", "tipo": "op.criar_massa"}]))
	check(_has_error(p, "antes de ele executar"), "uso antes de definir")
	p = c.compile(_g([{"id": "a", "tipo": "evento.pressionar"}, {"id": "b", "tipo": "evento.pressionar"}]))
	check(_has_error(p, "mais de uma vez"), "evento duplicado")
	p = c.compile(_g([
		{"id": "a", "tipo": "evento.pressionar", "proximo": "b"},
		{"id": "b", "tipo": "op.alterar_propriedade", "entradas": {"delta": "m1.saida"}},
		{"id": "m1", "tipo": "mat.soma", "entradas": {"a": "m2.saida"}},
		{"id": "m2", "tipo": "mat.soma", "entradas": {"a": "m1.saida"}}]))
	check(_has_error(p, "ciclo de dados"), "ciclo de dados")
	p = c.compile(_g([
		{"id": "a", "tipo": "evento.pressionar", "proximo": "b"},
		{"id": "b", "tipo": "op.alterar_propriedade", "proximo": "c"},
		{"id": "c", "tipo": "op.alterar_propriedade", "proximo": "b"}]))
	check(_has_error(p, "ciclo de fluxo"), "ciclo de fluxo")
	p = c.compile(_g([{"id": "a", "tipo": "evento.pressionar", "proximo": "b"}, {"id": "b", "tipo": "op.detonar"}]), ["op.criar_massa"])
	check(_has_error(p, "não é permitida"), "permissões do poder")
	check(p.entradas.is_empty(), "programa com erro não tem código executável")


func _world_with_jhon() -> Array:
	var w := make_world()
	var e := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0, "nenhum")
	return [w, e]


func test_condense_conserves_energy() -> void:
	var a := _world_with_jhon()
	var w: SimWorld = a[0]
	var e: EntityState = a[1]
	var p := e.power()
	check(p.report.is_empty(), "energia vermelha compila sem problemas: %s" % [p.report])
	e.props.add_modifier({"chave": "energia@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	var before := e.props.num("energia")
	p.intensity = 1.0
	e.intent.channel_pressed = true
	e.intent.channel_held = true
	run_for(w, 1.0, func(_i): e.intent.channel_held = true)
	check(p.held_mass != null, "massa na mão após segurar")
	var held := p.held_mass.amount
	near(held, 8.0 + 120.0, 6.0, "8 inicial + 120/s × 1 s")
	near(before - e.props.num("energia"), held, 0.01, "energia conservada (reserva → massa)")
	e.intent.channel_held = false
	run_for(w, 0.1)
	check(p.held_mass != null, "soltar condensar mantém a massa na mão")
	# Sem energia não cria massa.
	var b := w.spawn("base:entidade.jhon_black", Vector3(10, 0, 0), 0)
	b.props.set_base("energia", 0.5)
	b.props.add_modifier({"chave": "energia@regen", "op": "sobrescrever", "valor": 0, "fonte": "teste"})
	b.intent.channel_pressed = true
	b.intent.channel_held = true
	run_for(w, 0.2, func(_i): b.intent.channel_held = true)
	check(b.power().held_mass == null, "sem energia: falha parcial sem criar massa")


func test_same_power_three_applications() -> void:
	# Critério 2: o mesmo poder produz aplicações distintas em tempo real, sem abrir editor.
	var a := _world_with_jhon()
	var w: SimWorld = a[0]
	var e: EntityState = a[1]
	var p := e.power()
	p.intensity = 1.0
	# 1) Esfera carregada lançada.
	e.intent.app_slot = 0
	e.intent.app_pressed = true
	run_for(w, 0.5, func(_i): e.intent.app_held = true)
	e.intent.app_held = false
	run_for(w, 1.0 / 60.0)
	var proj := w.masses_of(p, ["projetil"])
	check(proj.size() == 1 and proj[0].shape == "esfera", "aplicação 1: esfera projetada")
	# 2) Revestir: força sobe proporcional ao revestimento.
	var f0 := e.props.num("forca")
	e.intent.app_slot = 2
	e.intent.app_pressed = true
	run_for(w, 0.6, func(_i): e.intent.app_held = true)
	e.intent.app_held = false
	run_for(w, 1.0 / 60.0)
	check(e.props.num("revestimento") > 30.0, "aplicação 2: corpo revestido")
	check(e.props.num("forca") > f0 + 20.0, "revestimento aumenta força (%.1f → %.1f)" % [f0, e.props.num("forca")])
	# 3) Muralha sustentada à frente.
	e.intent.app_slot = 3
	e.intent.app_pressed = true
	run_for(w, 0.4, func(_i): e.intent.app_held = true)
	e.intent.app_held = false
	run_for(w, 1.0 / 60.0)
	var walls := w.masses_of(p, ["ancorada"])
	check(walls.size() == 1 and walls[0].shape == "muralha" and walls[0].blocks(), "aplicação 3: muralha ancorada que bloqueia")
	# 4) Verbo direto pelo menu radial: moldar alterna formas.
	e.intent.select_verb = "condensar"
	e.intent.channel_pressed = true
	run_for(w, 0.2, func(_i): e.intent.channel_held = true)
	e.intent.channel_held = false
	run_for(w, 1.0 / 60.0)
	e.intent.select_verb = "moldar"
	e.intent.channel_pressed = true
	run_for(w, 1.0 / 60.0)
	check(p.held_mass != null and p.held_mass.shape == "lanca", "moldar alterna esfera → lança")
	# 5) Detonar tudo.
	e.intent.app_slot = 4
	e.intent.app_pressed = true
	run_for(w, 1.0 / 60.0)
	check(w.masses_of(p, ["na_mao", "projetil", "ancorada"]).is_empty(), "detonar consome todas as massas")


func test_vm_budget_and_trace() -> void:
	var w := make_world()
	w.trace_powers = true
	var e := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0)
	var p := e.power()
	e.intent.channel_pressed = true
	run_for(w, 0.1, func(_i): e.intent.channel_held = true)
	check(not p.trace.is_empty(), "trace registra execução")
	var any_create := false
	for t in p.trace:
		for s in t.passos:
			if s.op == "op.criar_massa":
				any_create = true
	check(any_create, "trace mostra o nó criar_massa")
	# Orçamento: um programa de 1000 instruções é abortado sem travar.
	var big := {"entradas": {"pressionar": []}, "n_regs": 1}
	for i in 1000:
		big.entradas.pressionar.append({"op": "estado.definir", "no": "n%d" % i, "a": {"valor": [0, 1]}, "p": {"nome": [0, "x"]}, "o": {}})
	var ctx := PowerContext.new()
	ctx.world = w
	ctx.power = p
	ctx.caster = e
	var r := w.vm.run(big, "pressionar", ctx)
	check(not r.ok and str(r.erro).contains("orçamento"), "orçamento de instruções aplicado")
