extends ForjaTest
## Regras do universo e formulário de acontecimentos: modelos que editam o mesmo JSON do jogo.

func test_universo_regras_estados_e_validacao() -> void:
	var reg := make_registry("ed_uni")
	var m := UniverseModel.from_def(reg.get_def("base:universo.exemplos"))
	check(m.validate().is_empty(), "universo base válido: %s" % [m.validate()])
	m.set_rule("gravidade", 9.0)
	m.set_rule("dano.k_resistencia", 60.0)
	eq(float(m.get_rule("dano.k_resistencia")), 60.0, "regra aninhada")
	var id := m.add_state("Eletrizado")
	eq(id, "eletrizado", "id do estado novo")
	m.add_modifier(id, "velocidade", "multiplicar", 0.8)
	m.set_dps(id, 6.0, "raio", 0.4)
	m.toggle_list(id, "impede", "poder", true)
	m.set_state_field(id, "max_pilhas", 2)
	m.set_state_field(id, "ao_atingir_pilhas", {"2": "atordoado"})
	m.toggle_list(id, "cancela", "resfriado", true)
	check(m.validate().is_empty(), "estado novo válido: %s" % [m.validate()])
	m.add_modifier(id, "inexistente", "multiplicar", 2.0)
	m.set_state_field(id, "ao_atingir_pilhas", {"5": "nada"})
	var probs := m.validate()
	check(probs.size() >= 3, "erros: propriedade, alvo e pilhas (%s)" % [probs])
	m.remove_modifier(id, 1)
	m.set_state_field(id, "ao_atingir_pilhas", {"2": "atordoado"})
	m.remove_state("resfriado")
	check(not "resfriado" in m.state("queimando").get("cancela", []), "remover estado limpa referências")
	check(m.validate().is_empty(), "válido depois de limpar: %s" % [m.validate()])
	# O jogo usa o universo editado: gravidade e estado novo funcionando.
	var d := m.to_def()
	d.id = ForjaUUID.v4()
	d.nome = "Universo de teste"
	check(reg.save_def(d).ok, "universo salvo como cópia")
	var w := SimWorld.new(reg, str(d.id))
	near(float(w.rules.gravidade), 9.0, 0.001, "regra nova vale no mundo")
	var e := w.spawn("base:entidade.jhon_black", Vector3.ZERO, 0)
	w.status.apply(e, "eletrizado", 3.0, 1.0, null)
	check(w.status.blocks(e, "poder"), "estado novo impede poder")
	var i0 := e.props.num("integridade")
	run_for(w, 1.5)
	check(e.props.num("integridade") < i0, "estado novo causa dano contínuo")
	w.dispose()


func test_formulario_de_evento_valida_referencias() -> void:
	var reg := make_registry("ed_ev")
	var base := EventModel.from_def(reg.get_def("base:evento.chegada_do_devorador"))
	check(base.validate(reg).is_empty(), "evento de exemplo passa na validação: %s" % [base.validate(reg)])
	var m := EventModel.blank("Teste do formulário")
	check(m.validate(reg).is_empty(), "modelo em branco já é jogável: %s" % [m.validate(reg)])
	var i := m.add_participant()
	m.set_item("participantes", i, "papel", "testemunha")
	m.set_item("participantes", i, "entidade", "base:entidade.nao_existe")
	check(m.validate(reg).size() == 1, "entidade inexistente apontada (%s)" % [m.validate(reg)])
	m.set_item("participantes", i, "entidade", "base:entidade.habitante")
	eq(m.set_json("etapas", 1, "acoes", "[{\"acao\": \"fala\", \"quem\": \"fantasma\", \"texto\": \"oi\"}, {\"acao\": \"voar\"}]"), "", "JSON lido")
	var probs := m.validate(reg)
	check(probs.size() == 2, "papel sem participante e ação desconhecida (%s)" % [probs])
	check(m.set_json("etapas", 1, "acoes", "[{oops") != "", "JSON quebrado é recusado com o erro")
	m.set_json("etapas", 1, "acoes", "[{\"acao\": \"surgir\", \"papel\": \"ameaca\"}]")
	check(m.add_stage("Final") and not m.add_stage("final"), "etapa nova; repetida recusada")
	m.set_json("etapas", 1, "saidas", "[{\"quando\": {\"tipo\": \"etapa_tempo\", \"etapa\": \"confronto\", \"apos\": 5}, \"para\": \"final\"}]")
	check(m.validate(reg).is_empty(), "saída para etapa nova válida: %s" % [m.validate(reg)])
	m.remove_stage("final")
	check(m.validate(reg).is_empty() and (m.def.etapas[1].saidas as Array).is_empty(), "remover etapa leva junto as saídas para ela")
	m.set_field("desfecho_tempo", "nao_existe")
	check(not m.validate(reg).is_empty(), "desfecho do tempo inexistente apontado")
	m.set_field("desfecho_tempo", "fim")
	# Roda no motor.
	var w := SimWorld.new(reg)
	w.events.state = UniverseState.new()
	var inst := w.events.start(m.to_def())
	run_for(w, 4.0)
	check(inst.etapas.has("confronto") and not w.events.members(inst, "ameaca").is_empty(), "evento do formulário roda (etapas %s)" % [inst.etapas.keys()])
	w.dispose()


## Cada ação e condição do vocabulário tem implementação no diretor (nada anunciado sem existir).
func test_vocabulario_do_motor_implementado() -> void:
	var w := make_world()
	w.events.state = UniverseState.new()
	var ev := {"id": "teste:vocab", "nome": "Vocabulário", "participantes": [{"papel": "x", "entidade": "base:entidade.boneco", "equipe": 1, "controle": "nenhum"}],
		"etapas": [{"id": "a"}], "desfechos": [{"id": "fim"}]}
	var inst := w.events.start(ev)
	var src := FileAccess.get_file_as_string("res://runtime/events/event_director.gd")
	for a in EventDirector.ACTIONS:
		check(src.contains("\"%s\"" % a), "ação '%s' citada no diretor" % a)
	for c in EventDirector.CONDITIONS:
		check(src.contains("\"%s\":" % c) or src.contains("\"%s\"," % c), "condição '%s' tratada no eval" % c)
		w.events.eval({"tipo": c, "papel": "x", "condicoes": [], "etapa": "a"}, inst)
	check(true, "eval aceita todas as condições sem quebrar")
	w.dispose()
