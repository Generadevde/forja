extends ForjaTest
## Oficina de Objetos (cap. 32, seções 03–07): o modelo edita o mesmo JSON do ItemSystem.
## Tudo que a tela faz passa por aqui; o item criado funciona no mundo sem código.

func test_pecas_desfazer_e_corpo() -> void:
	var m := ObjectModel.blank("Lanterna")
	eq(m.pieces().size(), 1, "começa com uma peça")
	var i := m.add_piece("cilindro", Vector3(0, 0.3, 0))
	m.set_piece(i, "escala", Vector3(0.1, 0.4, 0.1), 0.05)
	var sc: Array = m.pieces()[i].escala
	near(float(sc[0]), 0.1, 0.0001, "encaixe arredonda o tamanho")
	m.set_piece(i, "escala", Vector3(-5, 0, 0))
	check(float(m.pieces()[i].escala[0]) > 0.0, "tamanho nunca zero ou negativo")
	var j := m.duplicate_piece(i)
	eq(m.pieces().size(), 3, "duplicou")
	m.set_piece(j, "espelhar_x", true)
	m.remove_piece(0)
	eq(m.pieces().size(), 2, "removeu")
	for k in 2:
		check(m.undo(), "desfaz %d" % k)
	eq(m.pieces().size(), 3, "desfazer volta exatamente (remoção e espelho desfeitos)")
	check(not bool(m.pieces()[2].get("espelhar_x", false)), "espelho desfeito")
	check(m.undo(), "desfaz a duplicação")
	eq(m.pieces().size(), 2, "duplicação desfeita")
	check(m.redo(), "refaz a duplicação")
	check(m.redo(), "refaz")
	m.rest_on_ground()
	var b := PieceBuilder.bounds(m.pieces())
	near(b.position.y, 0.0, 0.0001, "apoiar no chão: base em y = 0")
	var d := m.to_def()
	near(float(d.corpo.altura), b.size.y, 0.002, "altura do corpo vem das peças")
	check(float(d.corpo.largura) > 0.0, "largura do corpo vem das peças")
	m.add_point("empunhadura", Vector3(0, 0.1, 0))
	eq(m.points().size(), 1, "ponto funcional")
	m.move_piece_order(0, 1)
	m.set_piece(0, "grupo", "cabo")
	m.set_piece(1, "grupo", "cabo")
	var p0 := PieceBuilder.v3(m.pieces()[0].pos, Vector3.ZERO)
	m.move_group("cabo", Vector3(0, 0.2, 0))
	near(PieceBuilder.v3(m.pieces()[0].pos, Vector3.ZERO).y, p0.y + 0.2, 0.0001, "grupo move junto")


func test_propriedades_inventadas_e_validacao() -> void:
	var reg := make_registry()
	var m := ObjectModel.blank("Urna das almas")
	var key := m.add_custom_prop("Almas guardadas", "int", 0, 0, 666, "almas")
	eq(key, "almas_guardadas", "chave limpa, sem acento nem espaço")
	eq(int(m.prop_value(key)), 0, "valor inicial")
	eq(m.add_custom_prop("  ", "float", 1), "", "sem nome: recusado")
	check(m.validate(reg).is_empty(), "item simples é válido: %s" % [m.validate(reg)])
	m.set_prop_field("massa", "base", 0.0)
	check(m.validate(reg).size() > 0 and m.validate(reg)[0].contains("Massa"), "massa zero é apontada")
	m.set_prop_field("massa", "base", 1.0)
	m.def.poderes = [{"poder": "base:poder.nao_existe", "quando": "mao"}]
	check(Array(m.validate(reg)).any(func(x: String) -> bool: return x.contains("não existe")), "poder inexistente é apontado")
	m.def.poderes = []
	var t := m.add_trigger("ao_aproximar")
	m.def.gatilhos[t].erase("tag")
	check(Array(m.validate(reg)).any(func(x: String) -> bool: return x.contains("aproximar")), "aproximar sem alvo é apontado")
	m.def.gatilhos[t].tag = "heroi"
	m.def.gatilhos[t].condicao = {"tipo": "e", "condicoes": [{"tipo": "inexistente"}]}
	check(Array(m.validate(reg)).any(func(x: String) -> bool: return x.contains("inexistente")), "condição aninhada desconhecida é apontada")
	m.def.gatilhos[t].condicao = ActionForms.new_condition("e")
	check(m.validate(reg).is_empty(), "condição E padrão é válida: %s" % [m.validate(reg)])


## Todos os itens da biblioteca abrem na oficina e voltam sem perder nada além da normalização.
func test_ida_e_volta_dos_itens_base() -> void:
	var reg := make_registry()
	for entry in reg.list("item"):
		var d := reg.get_def(str(entry.id))
		var m := ObjectModel.from_def(d)
		var back := m.to_def()
		for k in ["poderes", "gatilhos", "regras", "equipavel", "recipiente", "escudo", "ao_consumir", "propriedades"]:
			if d.has(k):
				eq(JSON.stringify(back[k]), JSON.stringify(d[k]), "%s: '%s' intacto" % [entry.id, k])
		check(str(back.corpo.forma) == "pecas" and not back.corpo.pecas.is_empty(), "%s: vira peças editáveis" % entry.id)
		check(m.validate(reg).is_empty(), "%s: válido na oficina (%s)" % [entry.id, m.validate(reg)])


func test_modelo_vira_copia_nova() -> void:
	var reg := make_registry()
	var src := reg.get_def("base:item.martelo_trovao")
	var m := ObjectModel.from_template(src)
	check(str(m.def.id) != str(src.id), "id novo")
	eq(str(m.def.copiado_de), "base:item.martelo_trovao", "lembra de onde veio")
	check(not "exemplo" in m.def.get("tags", []), "cópia não é exemplo")
	eq(str(reg.get_def("base:item.martelo_trovao").nome), "Martelo do trovão", "o exemplo original não mudou")


## Item feito só pela oficina (sem JSON escrito à mão) funciona no mundo: poder, gatilho, regra.
func test_item_da_oficina_funciona_no_jogo() -> void:
	var reg := make_registry()
	var m := ObjectModel.blank("Varinha de gelo")
	m.add_piece("cilindro", Vector3(0, 0.2, 0))
	m.add_power("base:poder.elemental")
	m.set_section("arma", true)
	m.set_prop_field("dano", "base", 12.0)
	m.set_section("equipavel", true)
	m.set_field("equipavel.regioes", ["cintura"])
	var t := m.add_trigger("ao_pegar")
	m.def.gatilhos[t].acoes = [ActionForms.new_action("ajustar")]
	m.def.gatilhos[t].acoes[0].chave = "energia"
	m.def.gatilhos[t].acoes[0].somar = -10.0
	m.rules().vinculo = {"tag": "heroi"}
	m.rules().rejeicao = "recusar"
	check(m.validate(reg).is_empty(), "válido: %s" % [m.validate(reg)])
	var w := make_world(reg)
	var it := w.items.create(m.to_def(), Vector3.ZERO)
	check(it != null, "o ItemSystem aceita o item da oficina")
	var civ := w.spawn("base:entidade.habitante", Vector3(0.5, 0, 0), 0, "nenhum")
	check(w.items.pick_up(civ, it).contains("rejeita"), "vínculo da aba Regras vale")
	var j := w.spawn("base:entidade.jhon_black", Vector3(-0.5, 0, 0), 0, "nenhum")
	var e0 := it.props.num("energia")
	eq(w.items.pick_up(j, it), "", "herói pega")
	near(it.props.num("energia"), e0 - 10.0, 0.01, "gatilho ao_pegar da aba Gatilhos vale")
	check(w.items.power_of(it) in j.powers, "poder da aba Poderes vale")
	eq(w.items.equip(j, it), "", "equipa na cintura (aba Uso)")
	w.dispose()


func test_formularios_de_acao_cobrem_o_vocabulario() -> void:
	for k in ActionForms.ACTION_FIELDS:
		check(k in EventDirector.ACTIONS, "formulário de ação '%s' é do motor" % k)
		var a := ActionForms.new_action(k)
		eq(str(a.acao), k, "ação nova '%s' tem o tipo" % k)
	for k in ActionForms.CONDITION_FIELDS:
		check(k in EventDirector.CONDITIONS, "formulário de condição '%s' é do motor" % k)
	var nested := ActionForms.new_condition("nao")
	eq(str(nested.condicao.tipo), "sempre", "NÃO começa com uma condição dentro")
	check(ActionForms.ACTION_FIELDS.size() >= 14, "ações principais têm formulário (%d)" % ActionForms.ACTION_FIELDS.size())


func test_caixa_considera_rotacao() -> void:
	var b := PieceBuilder.piece_aabb({"forma": "cilindro", "pos": [0, 0.4, 0], "rot": [90, 0, 0], "escala": [0.8, 0.05, 0.8]})
	near(b.size.z, 0.05, 0.01, "disco em pé: fino em Z (%.3f)" % b.size.z)
	near(b.size.y, 0.8, 0.01, "disco em pé: alto em Y")
	var all := PieceBuilder.bounds([{"pos": [0.3, 0.1, 0], "escala": [0.1, 0.1, 0.1], "espelhar_x": true}])
	near(all.size.x, 0.7, 0.001, "espelho conta nos limites")
