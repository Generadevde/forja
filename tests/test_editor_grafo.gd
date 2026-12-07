extends ForjaTest
## Editor de grafo avançado: o modelo edita o mesmo JSON que o compilador lê, sem perder nada.

func test_ida_e_volta_de_todos_os_grafos_base() -> void:
	var reg := make_registry("eg1")
	var n := 0
	for g in reg.list("grafo"):
		var m := GraphModel.from_def(g)
		var a := PowerCompiler.new().compile(g)
		var b := PowerCompiler.new().compile(m.to_def())
		eq(JSON.stringify(b.entradas), JSON.stringify(a.entradas), "%s: mesma IR depois de abrir no editor" % g.id)
		for node in m.nodes():
			check(node.has("editor"), "%s/%s ganhou posição" % [g.id, node.id])
		n += 1
	check(n >= 28, "todos os grafos base abrem (%d)" % n)


func test_editar_ligar_desligar_e_desfazer() -> void:
	var m := GraphModel.blank("Meu verbo")
	var me := m.add_node("ctx.socket", Vector2(40, 300))
	var make := m.add_node("op.criar_massa", Vector2(340, 120))
	eq(m.link("ini", "proximo", make, "fluxo"), "", "liga fluxo do evento ao criar massa")
	eq(m.link(me, "saida", make, "posicao"), "", "liga posição")
	check(m.link(me, "saida", make, "quantidade") != "", "recusa posição numa entrada de número")
	check(m.link(make, "massa", "ini", "fluxo") != "", "recusa dados em porta de fluxo")
	m.set_literal(make, "quantidade", "25")
	eq(m.node(make).entradas.quantidade, 25.0, "valor fixo numa entrada")
	m.set_graph_param("tamanho", {"padrao": 30, "rotulo": "Tamanho"})
	m.set_literal(make, "quantidade", "@tamanho")
	eq(JSON.stringify(m.node(make).entradas.quantidade), JSON.stringify({"param": "tamanho"}), "@ vira referência a parâmetro do grafo")
	m.set_param(make, "forma", "lanca")
	check(m.is_valid() or not m.compile().erros.is_empty(), "compila")
	m.compile()
	check(m.is_valid(), "grafo válido: %s" % [m.last_compile.erros])
	var prog := m.last_compile
	check(prog.entradas.has("pressionar"), "programa tem a entrada 'pressionar'")
	eq(m.edges().size(), 2, "duas ligações")
	check(m.unlink(me, "saida", make, "posicao"), "desliga")
	eq(m.edges().size(), 1, "uma ligação")
	check(m.undo(), "desfaz")
	eq(m.edges().size(), 2, "ligação voltou")
	check(m.redo(), "refaz")
	eq(m.edges().size(), 1, "desligada de novo")
	# Remover nó limpa as ligações que apontavam para ele.
	m.undo()
	check(m.remove_node(me), "remove nó")
	check(not m.node(make).get("entradas", {}).has("posicao"), "entrada órfã removida junto")
	var dup := m.duplicate_node(make)
	check(m.has_node(dup) and not m.node(dup).has("proximo"), "duplicar copia parâmetros, não ligações de fluxo")


func test_erros_aparecem_no_no() -> void:
	var m := GraphModel.blank("Com erro")
	var l := m.add_node("op.lancar", Vector2(300, 100))
	m.link("ini", "proximo", l, "fluxo")
	m.compile()
	var by := m.problems_by_node()
	check(by.has(l), "erro atribuído ao nó op.lancar (%s)" % [by])
	var ghost := m.add_node("tipo.inexistente", Vector2.ZERO)
	eq(ghost, "", "tipo desconhecido não entra")


func test_bancada_roda_o_grafo_e_mostra_o_trace() -> void:
	var reg := make_registry("eg_bench")
	var bench := GraphBench.new(reg)
	var r := bench.run(reg.get_def("base:grafo.estado_projetil"), 0.1, 1.2)
	check((r.erros_compilacao as Array).is_empty(), "compila na bancada")
	check(int(r.passos) > 0, "trace com passos (%d)" % r.passos)
	var ops := bench.steps.map(func(s: Dictionary) -> String: return s.op)
	check("op.criar_massa" in ops and "op.lancar" in ops, "trace mostra criar e lançar (%s)" % [ops])
	check(float(r.dano_no_alvo) > 0.0, "projétil acertou o alvo de teste (%s)" % r.dano_no_alvo)
	check("queimando" in r.estados_no_alvo, "estado aplicado aparece no relatório (%s)" % [r.estados_no_alvo])
	# Grafo editado: muda o estado aplicado para 'lento' e roda de novo.
	var m := GraphModel.from_def(reg.get_def("base:grafo.estado_projetil"))
	m.set_graph_param("estado", {"padrao": "lento", "rotulo": "Estado aplicado"})
	var r2 := bench.run(m.to_def(), 0.1, 1.2)
	check("lento" in r2.estados_no_alvo, "edição muda o efeito na hora (%s)" % [r2.estados_no_alvo])
	var r3 := bench.run(reg.get_def("base:grafo.campo"), 0.0, 0.8)
	eq(int(r3.campos), 1, "campo criado na bancada")
	bench.dispose()


func test_salvar_copia_de_grafo_base() -> void:
	var reg := make_registry("eg_save")
	var m := GraphModel.from_def(reg.get_def("base:grafo.investida"))
	m.set_graph_param("distancia", {"padrao": 18, "min": 1, "max": 200, "rotulo": "Distância (m)"})
	var d := m.to_def()
	var r := reg.save_def(d)
	check(not r.ok, "conteúdo base é somente leitura")
	d.copiado_de = d.id
	d.id = ForjaUUID.v4()
	d.nome = "Investida longa"
	var r2 := reg.save_def(d)
	check(r2.ok, "cópia salva na biblioteca (%s)" % r2.get("erro", ""))
	var back := GraphModel.from_def(reg.get_def(d.id))
	eq(float(back.def.parametros.distancia.padrao), 18.0, "edição preservada ao reabrir")
	check(back.node("vai").has("editor"), "posições salvas junto")
