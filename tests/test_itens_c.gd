extends ForjaTest
## Etapa C (cap. 32): poderes concedidos por itens (com a reserva do PRÓPRIO item), gatilhos de
## item sobre as ações dos acontecimentos, vínculos, indestrutível, retorno ao dono.

func _actor(w: SimWorld, id: String, pos: Vector3 = Vector3.ZERO, team: int = 0) -> EntityState:
	return w.spawn(id, pos, team, "nenhum")


func _give(w: SimWorld, actor: EntityState, item_id: String) -> ItemInstance:
	var it := w.items.create(item_id, actor.position + Vector3(0.5, 0, 0.5))
	var err := w.items.pick_up(actor, it)
	check(err.is_empty(), "pegou %s: %s" % [item_id, err])
	return it


func test_poder_do_item_usa_a_reserva_do_item() -> void:
	var w := make_world()
	var c := _actor(w, "base:entidade.habitante")
	var n0 := c.powers.size()
	var staff := _give(w, c, "base:item.cajado_chamas")
	eq(c.powers.size(), n0 + 1, "na mão: ganha o poder do cajado")
	check(c.power() != null and c.power().item_uid == staff.uid, "poder do cajado fica ativo ao empunhar")
	var mine0 := c.props.num("energia") if c.props.has("energia") else -1.0
	var e0 := staff.props.num("energia")
	c.power().press_verb("condensar")
	for k in 10:
		c.power().hold(0.1)
		w.step(w.clock.step(0.1))
	c.power().release()
	check(staff.props.num("energia") < e0, "condensar gastou a energia DO CAJADO (%.0f → %.0f)" % [e0, staff.props.num("energia")])
	eq(c.props.num("energia") if c.props.has("energia") else -1.0, mine0, "a energia de quem segura não mudou")
	# Guardar na bolsa tira o poder; o exemplar guarda a reserva.
	var spent := staff.props.num("energia")
	w.items.stow(c, staff)
	eq(c.powers.size(), n0, "na bolsa: perde o poder")
	run_for(w, 2.0)
	check(staff.props.num("energia") > spent, "a reserva do cajado recarrega mesmo guardado")
	# Entregar: o MESMO poder passa ao outro (mesma instância, mesma reserva).
	w.items.hold(c, staff)
	var pi := w.items.power_of(staff)
	var j := _actor(w, "base:entidade.jhon_black", Vector3(1, 0, 0))
	j.props.set_base("forca", 200.0)
	eq(w.items.give(c, staff, j), "", "entrega o cajado")
	check(pi in j.powers and not pi in c.powers, "o poder foi junto com o cajado")
	eq(pi.owner, j, "novo dono do poder")
	# 30 ciclos de pegar/guardar: nunca duplica o poder.
	for k in 30:
		w.items.stow(j, staff)
		w.items.hold(j, staff)
	var count := 0
	for p in j.powers:
		if p.item_uid == staff.uid:
			count += 1
	eq(count, 1, "um poder só depois de 30 ciclos")
	w.dispose()


func test_poder_de_item_salva_e_carrega() -> void:
	var w := make_world()
	var c := _actor(w, "base:entidade.habitante")
	var staff := _give(w, c, "base:item.cajado_chamas")
	c.power().select_verb("gelo")
	staff.props.set_base("energia", 37.0)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(w.to_snapshot()))
	var w2 := make_world()
	check(w2.from_snapshot(snap).is_empty(), "carrega")
	var c2: EntityState = null
	for e in w2.entities:
		if e.def_id == "base:entidade.habitante":
			c2 = e
	var n := 0
	for p in c2.powers:
		if p.item_uid == staff.uid:
			n += 1
	eq(n, 1, "poder do item volta uma vez só")
	var s2 := w2.items.get_item(staff.uid)
	near(s2.props.num("energia"), 37.0, 0.5, "reserva do cajado preservada")
	eq(w2.items.power_of(s2).active_verb, "gelo", "verbo ativo preservado")
	w.dispose()
	w2.dispose()


func test_amuleto_salva_uma_vez() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	var am := _give(w, j, "base:item.amuleto_fenix")
	w.items.stow(j, am)
	w.combat.damage(j, 1.0e6, null, "teste", "teste")
	eq(j.state, "ativo", "o amuleto (na bolsa) impede a queda")
	check(j.props.num("integridade") > j.props.max_value("integridade") * 0.5, "volta com 60%")
	eq(am.estado, "destruido", "o amuleto se desfaz")
	w.combat.damage(j, 1.0e6, null, "teste", "teste")
	eq(j.state, "incapacitado", "segunda queda: sem amuleto")
	w.dispose()


func test_martelo_vinculo_indestrutivel_e_retorno() -> void:
	var w := make_world()
	var vilg := _actor(w, "base:entidade.vilg_bronze", Vector3(-4, 0, 0), 1)
	var j := _actor(w, "base:entidade.jhon_black")
	var ham := w.items.create("base:item.martelo_trovao", Vector3(-3.5, 0, 0.3))
	var refused := w.items.pick_up(vilg, ham)
	check(refused.contains("rejeita"), "vilão não ergue o martelo (%s)" % refused)
	eq(ham.estado, "mundo", "recusa não muda nada")
	ham.entidade.position = j.position + Vector3(0.4, 0, 0.4)
	eq(w.items.pick_up(j, ham), "", "herói ergue")
	eq(ham.dono_def, "base:entidade.jhon_black", "dono registrado")
	# Indestrutível.
	w.items.drop(j, ham)
	w.combat.damage(ham.entidade, 1.0e6, null, "impacto", "teste")
	eq(ham.estado, "mundo", "indestrutível no chão")
	w.items.break_item(ham, "teste")
	eq(ham.estado, "mundo", "break_item também não quebra")
	# Arremessa longe: volta ao dono.
	j.position = ham.entidade.position + Vector3(0.4, 0, 0)
	eq(w.items.pick_up(j, ham), "", "pega de novo")
	eq(w.items.throw(j, ham, Vector3(1, 0.2, 0)), "", "arremessa")
	run_for(w, 4.0)
	eq(ham.portador, j, "voltou para a mão do dono")
	check(ham.historia.any(func(h: Dictionary) -> bool: return str(h.evento) == "voltou ao dono"), "história registra o retorno")
	w.dispose()


func test_gatilhos_de_combate() -> void:
	var w := make_world()
	var j := _actor(w, "base:entidade.jhon_black")
	var ham := _give(w, j, "base:item.martelo_trovao")
	ham.mao = "mao_d"
	var a := _actor(w, "base:entidade.boneco", Vector3(0, 0, -1.6), 1)
	var b := _actor(w, "base:entidade.boneco", Vector3(1.6, 0, -2.8), 1)
	run_for(w, 1.0 / 60.0)
	j.facing = Vector3.FORWARD
	var b0 := b.props.num("integridade")
	w.combat.resolve_strike(j)
	check(b.props.num("integridade") < b0, "golpe do martelo: onda de choque atinge o vizinho (ao_acertar)")
	var b1 := b.props.num("integridade")
	w.combat.resolve_strike(j)
	near(b.props.num("integridade"), b1, 0.01, "recarga de 3 s: segundo golpe não repete a onda")
	# Escudo-espelho acumula carga ao bloquear e libera ao usar.
	var d := _actor(w, "base:entidade.habitante", Vector3(6, 0, 0))
	d.props.set_base("forca", 200.0)
	var sh := _give(w, d, "base:item.escudo_espelho")
	d.facing = Vector3.FORWARD
	var att := _actor(w, "base:entidade.jhon_black", Vector3(6, 0, -3), 1)
	check(w.items.use(d, sh) != "", "sem carga: usar é recusado")
	for k in 4:
		w.combat.damage(d, 40.0, att, "impacto", "teste")
	check(sh.props.num("carga") >= 40.0, "bloqueios viraram carga (%.0f)" % sh.props.num("carga"))
	var h0 := att.props.num("integridade")
	eq(w.items.use(d, sh), "", "libera a carga")
	check(att.props.num("integridade") < h0, "explosão atinge quem está perto")
	near(sh.props.num("carga"), 0.0, 0.01, "carga zerada")
	w.dispose()


func test_lamina_fere_quem_nao_e_vilao() -> void:
	var w := make_world()
	var c := _actor(w, "base:entidade.habitante")
	var bl := _give(w, c, "base:item.lamina_sombria")
	var h0 := c.props.num("integridade")
	run_for(w, 2.2)
	check(c.props.num("integridade") < h0 - 30.0, "civil se fere segurando a lâmina (%.0f → %.0f)" % [h0, c.props.num("integridade")])
	var v := _actor(w, "base:entidade.vilg_bronze", Vector3(1, 0, 0), 1)
	eq(w.items.give(c, bl, v), "", "entrega ao vilão")
	var v0 := v.props.num("integridade")
	run_for(w, 2.2)
	check(v.props.num("integridade") >= v0 - 0.01, "vilão não se fere")
	w.dispose()


func test_gatilhos_basicos_e_vocabulario() -> void:
	var w := make_world()
	var d := {"id": "", "tipo": "item", "nome": "Sino", "corpo": {"forma": "item", "altura": 0.2, "largura": 0.2},
		"propriedades": {"massa": {"base": 0.5}, "integridade_max": {"base": 50}, "integridade": {"base": 50},
			"toques": {"tipo": "float", "base": 0, "min": 0, "max": 9999}},
		"gatilhos": [
			{"quando": "ao_criar", "acoes": [{"acao": "ajustar", "alvo": "item", "chave": "toques", "somar": 1}]},
			{"quando": "ao_pegar", "acoes": [{"acao": "ajustar", "alvo": "item", "chave": "toques", "somar": 10}]},
			{"quando": "ao_soltar", "acoes": [{"acao": "ajustar", "alvo": "item", "chave": "toques", "somar": 100}]},
			{"quando": "intervalo", "segundos": 1.0, "condicao": {"tipo": "item_estado", "estado": "mundo"},
				"acoes": [{"acao": "ajustar", "alvo": "item", "chave": "toques", "somar": 0.001}]},
			{"quando": "ao_aproximar", "tag": "vilao", "raio": 3.0, "acoes": [{"acao": "ajustar", "alvo": "item", "chave": "toques", "valor": 77}]}]}
	var it := w.items.create(d, Vector3.ZERO)
	near(it.props.num("toques"), 1.0, 0.001, "ao_criar")
	var j := _actor(w, "base:entidade.jhon_black", Vector3(0.5, 0, 0))
	w.items.pick_up(j, it)
	near(it.props.num("toques"), 11.0, 0.001, "ao_pegar")
	w.items.drop(j, it)
	near(it.props.num("toques"), 111.0, 0.001, "ao_soltar")
	run_for(w, 2.1)
	check(it.props.num("toques") > 111.0, "intervalo com condição E estado do item")
	_actor(w, "base:entidade.vilg_bronze", it.entidade.position + Vector3(1, 0, 0), 1)
	run_for(w, 0.2)
	near(it.props.num("toques"), 77.0, 0.01, "ao_aproximar de um vilão")
	for g in ItemSystem.TRIGGERS:
		check(g is String, "gatilho %s" % g)
	for a in ["acionar_poder", "ajustar", "reviver", "quebrar_item"]:
		check(a in EventDirector.ACTIONS, "ação %s no vocabulário" % a)
	for c in ["item_estado", "item_propriedade", "perto", "papel_tem"]:
		check(c in EventDirector.CONDITIONS, "condição %s no vocabulário" % c)
	w.dispose()


## Todo item base com poderes, gatilhos ou regras é válido: referências existem e o vocabulário é conhecido.
func test_artefatos_base_validos() -> void:
	var reg := make_registry()
	for entry in reg.list("item"):
		var id := str(entry.get("id", ""))
		var d := reg.get_def(id)
		for p in d.get("poderes", []):
			check(reg.has(str(p.get("poder", ""))), "%s: poder %s existe" % [id, p.get("poder", "")])
			check(str(p.get("quando", "mao")) in ItemSystem.GRANT_WHEN, "%s: 'quando' válido" % id)
		for g in d.get("gatilhos", []):
			check(str(g.get("quando", "")) in ItemSystem.TRIGGERS, "%s: gatilho %s conhecido" % [id, g.get("quando", "")])
			for a in g.get("acoes", []):
				check(str(a.get("acao", "")) in EventDirector.ACTIONS, "%s: ação %s conhecida" % [id, a.get("acao", "")])
		var c: Dictionary = d.get("corpo", {})
		if str(c.get("forma", "")) == "pecas":
			check(not c.get("pecas", []).is_empty(), "%s: tem peças" % id)
			for pc in c.pecas:
				check(str(pc.get("forma", "cubo")) in PieceBuilder.SHAPES, "%s: forma de peça conhecida" % id)
