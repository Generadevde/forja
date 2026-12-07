extends ForjaTest
## Oficina de Evolução: o modelo edita o campo "evolucao" e a bancada simula numa cópia.

func test_modelo_e_validacao() -> void:
	var reg := make_registry()
	var m := EvolutionModel.from_def(reg.get_raw("base:entidade.habitante"))
	eq(str(m.evo().modalidade), "fixa", "sem evolução: começa fixa (nada imposto)")
	m.set_evolving("forca", true)
	check(m.is_evolving("forca"), "força evolui")
	eq(str(m.evo().modalidade), "hibrida", "ligar uma propriedade sai do 'fixa'")
	m.set_curve_type("forca", "pontos")
	check(m.validate(reg).is_empty(), "curva por pontos padrão é válida: %s" % [m.validate(reg)])
	m.evo().propriedades.forca.curva.pontos = [[50, 1], [10, 2]]
	check(not m.validate(reg).is_empty(), "pontos fora de ordem são apontados")
	m.set_curve_type("forca", "retornos_decrescentes")
	m.set_prop_field("forca", "potencial", 90.0)
	var prev := m.curve_preview("forca", 30.0)
	check(prev.size() > 10, "prévia da curva")
	check(prev[prev.size() - 1].y <= 90.0 + 0.001, "prévia respeita o potencial")
	var i := m.simple_rule("ao_sobreviver", "fogo", "resistencia", 0.5, true, 90.0, 10.0, true)
	var r: Dictionary = m.rules()[i]
	eq(str(r.filtro.tipo_dano), "fogo", "regra simples: filtro")
	eq(str(r.resultados[0].modo), "percentual", "regra simples: percentual")
	eq(float(r.intervalo_min), 10.0, "regra simples: intervalo")
	check(m.validate(reg).is_empty(), "regra simples é válida: %s" % [m.validate(reg)])
	m.rules().append(r.duplicate(true))
	check(Array(m.validate(reg)).any(func(x: String) -> bool: return x.contains("repetido")), "id repetido apontado")
	m.remove_rule(1)
	m.set_mastery("base:poder.nao_existe", true)
	check(Array(m.validate(reg)).any(func(x: String) -> bool: return x.contains("não existe")), "maestria de poder inexistente apontada")
	m.set_mastery("base:poder.nao_existe", false)
	check(m.undo(), "desfaz")
	check(m.evo().maestria.has("base:poder.nao_existe"), "desfazer devolve o passo anterior")


## O exemplo da seção 24 montado na oficina funciona no jogo, sem código do personagem.
func test_regra_da_oficina_vale_no_jogo() -> void:
	var reg := make_registry()
	var m := EvolutionModel.from_def(reg.get_raw("base:entidade.habitante"))
	m.simple_rule("ao_sobreviver", "fogo", "resistencia_fogo", 5.0, false, 30.0, 10.0, true)
	m.set_evolving("resistencia_fogo", true)
	m.set_curve_type("resistencia_fogo", "linear")
	check(m.validate(reg).is_empty(), "válido: %s" % [m.validate(reg)])
	var w := make_world(reg)
	var c := w.spawn(m.to_def(), Vector3.ZERO, 0, "nenhum")
	w.combat.damage(c, 30.0, null, "fogo", "teste")
	near(c.props.num("resistencia_fogo"), 5.0, 0.001, "sobreviveu ao fogo: +5")
	w.combat.damage(c, 30.0, null, "fogo", "teste")
	near(c.props.num("resistencia_fogo"), 5.0, 0.001, "intervalo mínimo de 10 s respeitado")
	w.clock.time += 11.0
	w.combat.damage(c, 30.0, null, "gelo", "teste")
	near(c.props.num("resistencia_fogo"), 5.0, 0.001, "gelo não conta para fogo")
	for k in 20:
		w.clock.time += 11.0
		w.combat.damage(c, 10.0, null, "fogo", "teste")
		c.props.set_base("integridade", c.props.max_value("integridade"))
	check(c.props.num("resistencia_fogo") <= 30.0 + 0.001, "limite 30 respeitado (%.2f)" % c.props.num("resistencia_fogo"))
	w.dispose()


func test_bancada_simula_sem_mudar_nada() -> void:
	var reg := make_registry()
	var before := JSON.stringify(reg.get_raw("base:entidade.aprendiz"))
	var m := EvolutionModel.from_def(reg.get_raw("base:entidade.aprendiz"))
	var routine := [{"atividade": "musculacao", "horas": 2.0}, {"atividade": "controle_energetico", "horas": 1.0}, {"atividade": "descanso", "horas": 8.0}]
	var a := m.simulate(reg, 3650, routine, 7)
	check((a.dias as Array).size() > 10, "pontos da série")
	var f: Array = a.series.forca
	check(float(f[-1]) > float(f[0]) * 4.0, "dez anos de treino: muito mais forte (%.0f → %.0f)" % [f[0], f[-1]])
	check(float(f[-1]) <= 220.0 + 0.001, "potencial respeitado")
	var mt: Array = a.maestria["base:poder.telecinese"]
	check(float(mt[-1]) > 30.0, "maestria cresceu com controle energético (%.1f)" % mt[-1])
	var b := m.simulate(reg, 3650, [{"atividade": "descanso", "horas": 8.0}], 7)
	check(float(b.series.forca[-1]) <= float(b.series.forca[0]) + 0.001, "só descansando: não cresce")
	eq(JSON.stringify(reg.get_raw("base:entidade.aprendiz")), before, "a definição não mudou")
	var c := m.simulate(reg, 36500, routine, 7, 12)
	check(float(c.series.forca[-1]) <= 220.0 + 0.001, "cem anos: continua finito e no potencial")
